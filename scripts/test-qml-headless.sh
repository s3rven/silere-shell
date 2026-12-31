#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

on_interrupt() {
    exit 130
}
trap on_interrupt INT TERM

# qmlcachegen AOT-compiles each file to bytecode, which requires fully
# resolving every import and type — a thorough type-check with no Wayland
# display needed. It's part of qt6-declarative, a quickshell dependency, but
# isn't on PATH on most distros.
#
# Earlier attempt used `qs -p scripts/<probe>.qml` with a synthetic file that
# instantiated every exported component. That broke unpredictably: Quickshell
# derives its own project root from the entry file's directory, and probing
# from scripts/ (one level below files importing two levels up, e.g.
# modules/common/Pill.qml's `../../config`) made some otherwise-fine types
# fail to resolve. Per-file qmlcachegen with explicit -I roots has no such
# scoping and needs no component list to maintain.
is_qt6_tool() {
    local version
    version="$("$1" --version 2>&1 || true)"
    [[ "$version" =~ (^|[[:space:]])6\. ]]
}

# Qt 5 ships same-named tools, so PATH alone is not enough — every candidate has
# to answer with a 6.x version before it is accepted.
find_qt6_tool() { # $1 = name, $@ = fallback paths distros hide it under
    local name="$1" candidate
    shift
    candidate="$(command -v "$name" 2>/dev/null || true)"
    if [ -n "$candidate" ] && is_qt6_tool "$candidate"; then
        printf '%s\n' "$candidate"
        return 0
    fi
    for candidate in "$@"; do
        if [ -x "$candidate" ] && is_qt6_tool "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

find_qmlcachegen() {
    find_qt6_tool qmlcachegen \
        /usr/lib/qt6/qmlcachegen \
        /usr/lib64/qt6/qmlcachegen \
        /usr/lib64/qt6/libexec/qmlcachegen \
        /usr/lib/x86_64-linux-gnu/qt6/libexec/qmlcachegen \
        /usr/lib/qt6/libexec/qmlcachegen \
        /usr/local/lib/qt6/qmlcachegen
}

find_qmllint() {
    find_qt6_tool qmllint \
        /usr/lib/qt6/bin/qmllint \
        /usr/lib64/qt6/bin/qmllint \
        /usr/lib/x86_64-linux-gnu/qt6/bin/qmllint \
        /usr/lib/qt6/qmllint \
        /usr/local/lib/qt6/bin/qmllint
}

# Shared with install.sh/check.sh/CI: same QML2_IMPORT_PATH/qtpaths6-aware root
# list, instead of a fourth hardcoded copy of just the distro fallback paths.
source "$ROOT/scripts/lib/qml-modules.sh"

QMLCACHEGEN="$(find_qmlcachegen || true)"
if [ -z "$QMLCACHEGEN" ]; then
    if [ "${SILERE_REQUIRE_QML_TOOLS:-0}" = "1" ]; then
        echo "FAIL: Qt 6 qmlcachegen not found" >&2
        exit 1
    fi
    echo "SKIP: Qt 6 qmlcachegen not found; headless QML type-check unavailable"
    exit 0
fi
qml_import_args=()
for qml_import_root in "${_silere_qml_import_roots[@]}"; do
    [ -d "$qml_import_root" ] && qml_import_args+=(-I "$qml_import_root")
done
unset qml_import_root
if [ "${#qml_import_args[@]}" -eq 0 ]; then
    if [ "${SILERE_REQUIRE_QML_TOOLS:-0}" = "1" ]; then
        echo "FAIL: Quickshell QML module directory not found" >&2
        exit 1
    fi
    echo "SKIP: Quickshell QML module directory not found; headless QML type-check unavailable"
    exit 0
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/silere-qmlcache.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

CHECK_ROOT="$tmp/source"
mkdir -p "$CHECK_ROOT"
cp -R "$ROOT/assets" "$ROOT/config" "$ROOT/modules" "$ROOT/services" "$CHECK_ROOT/"
# a read-only source (the Nix store) copies read-only, and the exit trap could not remove the copy
chmod -R u+w "$CHECK_ROOT"
cp "$ROOT/shell.qml" "$CHECK_ROOT/shell.qml"
had_failure=0
jobs_n="$(nproc 2>/dev/null || echo 4)"
# A high CPU count in a memory-limited container can launch enough Qt tools to
# exhaust its memory before any file has been checked.
if (( jobs_n > 16 )); then jobs_n=16; fi

# paths never contain newlines here, so one per line round-trips into the workers
printf '%s\n' "${qml_import_args[@]}" > "$tmp/import-args"
mapfile -d '' -t QML_FILES < <(find "$CHECK_ROOT" -name "*.qml" -not -path "*/.git/*" -print0)

cat > "$tmp/cachegen-one.sh" <<EOS
#!/usr/bin/env bash
set -u
mapfile -t args < "$tmp/import-args"
out="\$(printf '%s' "\$1" | cksum | tr -d ' ')"
if err="\$("$QMLCACHEGEN" --only-bytecode -I "$CHECK_ROOT" "\${args[@]}" -o "$tmp/\$out.qmlc" "\$1" 2>&1)"; then
    exit 0
fi
printf '\nFAIL: %s\n%s\n' "\${1#$CHECK_ROOT/}" "\$err" >&2
exit 1
EOS
chmod +x "$tmp/cachegen-one.sh"

printf 'checking QML bytecode (%s files, %s jobs)\n' "${#QML_FILES[@]}" "$jobs_n"
# the helpers run through bash: a build sandbox (Nix's) has no /usr/bin/env for their shebang
rc=0
printf '%s\0' "${QML_FILES[@]}" \
    | xargs -0 -P "$jobs_n" -n 1 bash "$tmp/cachegen-one.sh" || rc=$?
[ "$rc" -eq 130 ] && exit 130
[ "$rc" -ne 0 ] && had_failure=1

# qmllint catches unresolved and unused imports that qmlcachegen accepts
QMLLINT="$(find_qmllint || true)"
if [ -z "$QMLLINT" ]; then
    if [ "${SILERE_REQUIRE_QML_TOOLS:-0}" = "1" ]; then
        echo "FAIL: Qt 6 qmllint not found" >&2
        had_failure=1
    else
        echo "note: Qt 6 qmllint not found; missing-import check skipped"
    fi
else
    # Promote high-signal diagnostics that have a clean baseline. Categories
    # dominated by third-party qmltypes noise stay warnings until that metadata
    # can describe the Quickshell APIs accurately.
    qmllint_args=(
        --import error
        --unused-imports error
        --alias-cycle error
        --assignment-in-condition error
        --deprecated error
        --duplicate-enum-entries error
        --duplicate-inline-component error
        --duplicate-property-binding error
        --duplicated-name error
        --eval error
        --inheritance-cycle error
        --invalid-lint-directive error
        --missing-enum-entry error
        --missing-type error
        --non-list-property error
        --property-override error
        --read-only-property error
        --required error
        --unreachable-code error
        --unterminated-case error
        --unintentional-empty-block error
        --unresolved-alias error
        --access-singleton-via-object error
        --comma error
        --component-children-count error
        --confusing-expression-statement error
        --duplicate-import error
        --enum-entry-matches-enum error
        --equality-type-coercion error
        --literal-constructor error
        --multiline-strings error
        --non-root-enum error
        --prefer-non-var-properties error
        --redundant-optional-chaining error
        --stale-property-read error
        --top-level-component error
        --var-used-before-declaration error
        --with error
    )
    qmllint_help="$("$QMLLINT" --help 2>&1 || true)"
    unsupported_lint_args=()
    for ((i = 0; i < ${#qmllint_args[@]}; i += 2)); do
        # up to its value: a short name like --with also sits inside longer options
        if ! grep -Fq -- "${qmllint_args[i]} <" <<< "$qmllint_help"; then
            unsupported_lint_args+=("${qmllint_args[i]}")
        fi
    done
    # the minimum-runtime job runs the floor's own tools, whose qmllint has no error level at all. Required tools
    # (CI) fail on an old one, which would quietly weaken the check. Otherwise it is skipped as a missing one is: the
    # updater runs the next release's copy of this check, and with an older qmllint (Fedora's, the floor's) every
    # update was refused
    if [ "${#unsupported_lint_args[@]}" -gt 0 ] && { [ "${SILERE_ALLOW_OLD_QMLLINT:-0}" = 1 ] \
            || [ "${SILERE_REQUIRE_QML_TOOLS:-0}" != 1 ]; }; then
        echo "note: this qmllint is too old for the import check; skipped"
    elif [ "${#unsupported_lint_args[@]}" -gt 0 ]; then
        printf 'FAIL: installed qmllint is too old for required diagnostics: %s\n' \
            "${unsupported_lint_args[*]}" >&2
        echo "      update the Qt declarative tooling, or remove this older qmllint from PATH" >&2
        had_failure=1
    else
        printf '%s\n' "${qmllint_args[@]}" > "$tmp/lint-args"
        printf '%s\n' "${QML_FILES[@]}" | sed 's|.*/||; s|\.qml$||' > "$tmp/own-types"
        # the tree carries a clean baseline of qmltypes warnings; a non-zero batch is news, and so is a name asked of one
        # of our own components that it does not have, which QML answers with undefined and no word in the log. A file's
        # inline components may name the file itself, which qmllint cannot follow
        cat > "$tmp/qmllint-batch.sh" <<EOS
#!/usr/bin/env bash
set -u
mapfile -t args < "$tmp/import-args"
mapfile -t largs < "$tmp/lint-args"
if err="\$("$QMLLINT" "\${largs[@]}" -I "$CHECK_ROOT" "\${args[@]}" "\$@" 2>&1)"; then
    awk -F'"' 'NR == FNR { own[\$0]; next }
        /\[missing-property\]/ && (\$4 in own) && !index(\$1, "/" \$4 ".qml:")' "$tmp/own-types" - <<< "\$err" >> "$tmp/own-names"
    exit 0
fi
printf '\n%s\n' "\$err" >&2
exit 1
EOS
        chmod +x "$tmp/qmllint-batch.sh"

        # Qt 6.12.1's qmllint cannot read Quickshell 0.3.2's Quickshell.Hyprland umbrella module, though each of its
        # _ submodules reads fine, and so calls every file importing it broken. While a probe shows that, those files
        # keep the bytecode check above and skip this one; a Qt or Quickshell that reads it again brings them back.
        # A module that is not installed at all still fails here
        lint_files=("${QML_FILES[@]}")
        printf 'import QtQuick\nimport Quickshell.Hyprland\nItem {}\n' > "$tmp/hyprland-probe.qml"
        hyprland_installed=false
        for ((i = 1; i < ${#qml_import_args[@]}; i += 2)); do
            [ -f "${qml_import_args[i]}/Quickshell/Hyprland/qmldir" ] && hyprland_installed=true
        done
        if $hyprland_installed && ! "$QMLLINT" --import error "${qml_import_args[@]}" "$tmp/hyprland-probe.qml" >/dev/null 2>&1; then
            lint_files=()
            for f in "${QML_FILES[@]}"; do grep -q '^import Quickshell\.Hyprland *$' "$f" || lint_files+=("$f"); done
            printf 'note: this qmllint cannot read Quickshell.Hyprland; %s files importing it keep the bytecode check only\n' \
                "$(( ${#QML_FILES[@]} - ${#lint_files[@]} ))"
        fi
        printf 'checking QML imports (%s files, %s jobs)\n' "${#lint_files[@]}" "$jobs_n"
        # qmllint takes a batch per process, so the run costs jobs × startup, not files × startup
        rc=0
        printf '%s\0' "${lint_files[@]}" \
            | xargs -0 -P "$jobs_n" -n 8 bash "$tmp/qmllint-batch.sh" || rc=$?
        [ "$rc" -eq 130 ] && exit 130
        [ "$rc" -ne 0 ] && had_failure=1
        # the updater runs the next release's copy of this check, where another Qt's guess must not refuse an update
        if [ -s "$tmp/own-names" ]; then
            sed "s|$CHECK_ROOT/||" "$tmp/own-names" >&2
            if [ "${SILERE_STRICT_QML:-${SILERE_REQUIRE_QML_TOOLS:-0}}" = 1 ]; then
                had_failure=1
            else
                echo "note: names that do not exist, above; SILERE_STRICT_QML=1 fails on them"
            fi
        fi
    fi
fi

if [ "$had_failure" -ne 0 ]; then
    echo "FAIL: headless QML type-check found broken imports/types" >&2
    exit 1
fi
echo "headless QML type-check passed (${#QML_FILES[@]} files)"
