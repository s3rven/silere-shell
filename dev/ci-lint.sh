#!/usr/bin/env bash
# Structural lint — runs anywhere, no Qt/Quickshell or compositor needed.
# Deeper QML type-checking needs Quickshell installed (not feasible on stock
# CI runners), so this catches the common, cheap-to-detect breakages:
#   - merge conflict markers left in code
#   - a declaration inserted into the middle of a multi-line binding
#   - broken shell scripts
#   - GitHub Actions workflow files that will not run
#   - qmldir entries pointing at files that don't exist
#   - required Quickshell service imports and local module packaging
#   - non-portable Keys attached handlers rejected by the live QML engine
#   - ShellSettings properties and schema drifting apart
#   - settings navigation entries and detail components drifting apart
#   - installer/updater portability regressions
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
source "$ROOT/scripts/lib/qml-modules.sh"
beside="$(mktemp -d "${TMPDIR:-/tmp}/silere-lint.XXXXXX")"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf -- "$beside"; rm -f "${aur_srcinfo:-}"; [ -z "${aur_srcdir:-}" ] || rm -rf -- "$aur_srcdir"' EXIT
status=0
seen_section=0
section() {
  [ "$seen_section" -eq 0 ] || printf '\n'
  seen_section=1
  printf '== %s ==\n' "$1"
}
ok() {
  if [ "$#" -gt 1 ] && [ -n "$2" ]; then printf 'ok   %-15s %s\n' "$1" "$2"
  else printf 'ok   %s\n' "$1"
  fi
}
skip() {
  if [ "$#" -gt 1 ] && [ -n "$2" ]; then printf 'skip %-15s %s\n' "$1" "$2"
  else printf 'skip %s\n' "$1"
  fi
}
# CI installs these tools on purpose, so a checker missing there is a gate hole
# rather than a pass; SILERE_REQUIRE_TOOLS turns the skips into failures
require_tools="${SILERE_REQUIRE_TOOLS:-0}"
structural_skip() {
  if [ "$require_tools" = 1 ]; then
    printf 'fail %-15s %s\n' "$1" "$2" >&2
    status=1
  else
    printf 'skip %-15s %s\n' "$1" "$2"
  fi
}
fail() { printf 'fail %s\n' "$*" >&2; status=1; }
script_files=(scripts/*.sh dev/*.sh scripts/silere scripts/lib/*.sh scripts/completions/silere.bash)

# the slow parts touch only folders of their own, so they run beside every check below and report at the end
declare -A beside_pid=()
run_beside() { # name command...
  local name="$1"
  shift
  "$@" >"$beside/$name" 2>&1 &
  beside_pid["$name"]=$!
}
# prints what it said; its exit status is the command's
join_beside() { # name
  local code=0
  wait "${beside_pid[$1]}" || code=$?
  cat "$beside/$1"
  return "$code"
}
run_shellcheck() {
  # per-file needs -x, or a sourced library's variables read as unassigned
  printf '%s\0' "${script_files[@]}" | xargs -0 -n1 -P2 shellcheck -x --severity=warning
}
run_beside portability bash dev/test-portability.sh
run_beside update bash dev/test-update.sh
run_beside daily-driver bash dev/test-daily-driver.sh
! command -v shellcheck >/dev/null 2>&1 || run_beside shellcheck run_shellcheck

section "merge conflict markers"
# grep, not git grep: this lint is also meant to work from a release archive or
# any other plain source tree without repository metadata.
# hidden directories other than .github hold local tooling and parked checkouts, not project files
if grep -rn -I -E '^(<<<<<<< |=======$|>>>>>>> )' --exclude-dir=.git --exclude-dir='.[!g]*' . ; then
  fail "conflict markers found"
else
  ok "markers" "none"
fi

section "tracked file listing"
# git ls-files backs the packaged-payload and qmldir checks below. When git refuses to
# read the repository — a container running as another uid trips safe.directory — it
# returns nothing, and both of those pass over an empty list instead of failing.
# That refusal fails rev-parse too, so a tree carrying no repository has to be told apart
# from a repository git declines to open: only the first has nothing to read. A checkout
# still on disk, and anything running under SILERE_REQUIRE_GIT_TESTS, is the second.
tracked_err=""
if ! command -v git >/dev/null 2>&1; then
  tracked_err="git is not installed"
elif ! tracked_err="$(git rev-parse --is-inside-work-tree 2>&1 >/dev/null)"; then
  tracked_err="${tracked_err:-git cannot open this repository}"
elif tracked_probe="$(git ls-files -- '*.qml' 2>&1)" && [ -n "$tracked_probe" ]; then
  tracked_err=""
else
  tracked_err="${tracked_probe:-git listed no tracked file}"
fi
if [ -z "$tracked_err" ]; then
  ok "tracked" "git lists tracked files"
elif [ -e .git ] || [ "${SILERE_REQUIRE_GIT_TESTS:-0}" = 1 ]; then
  fail "git cannot list tracked files, so index-backed checks would pass on an empty list: ${tracked_err%%$'\n'*}"
else
  skip "tracked" "not a git checkout; index-backed checks have nothing to read"
fi

section "settings rail label width"
# Settings' page list is 232px wide at the base type and the UI font is monospace, so a
# label is either inside the budget or it elides. test-layout-fit covers the page,
# not the list, so "Order & visibility" once sat truncated as "Order & visib…" without failing
# anything. 13 is the longest label in use ("Notifications"): 109px of text at 14px against
# the 158px a row leaves beside its icon. The list grows with the type above 100%, and gives way
# to the page on a screen too narrow for both, which is where a longer label would be cut.
rail_over="$(grep -oE 'label: "[^"]{14,}"' services/SettingsTree.js || true)"
if [ -n "$rail_over" ]; then
  fail "these settings nav labels are too long for the rail and will elide:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$rail_over"
else
  ok "rail labels" "every settings nav label fits the rail without eliding"
fi

section "settings row description width"
# A row description is one sentence under the row's name, in a monospace font. Beside a switch a Settings page gives
# it about 85 characters a line, beside a slider or a row of choices about 48, and it may wrap once: past 80 it runs
# to a third line beside a slider and reads as a paragraph. No probe catches that.
# 80 is the budget at 100%; raising uiScale shrinks it and some descriptions do
# reflow there. That is the accepted cost of larger type, not a second budget to enforce.
# Every branch of the binding counts, so this scans literals, not just `description: "…"`.
# A binding continues onto the next line only when that line opens with an operator;
# anything else ends it, or the scan swallows the `key:` below and reports it as a
# description.
desc_over="$(find modules -name '*.qml' -exec awk '
  function flush(   lit) {
    while (match(buf, /"[^"]*"/)) {
      lit = substr(buf, RSTART + 1, RLENGTH - 2)
      if (length(lit) > budget) printf "  %s:%d  (%d chars, budget %d) %s\n", file, line, length(lit), budget, lit
      buf = substr(buf, RSTART + RLENGTH)
    }
    buf = ""
  }
  FNR == 1 { if (collecting) flush(); collecting = 0 }
  collecting && $0 ~ /^[[:space:]]*[+?:]/ { buf = buf $0; next }
  collecting { flush(); collecting = 0 }
  /description:/ { collecting = 1; buf = $0; line = FNR; file = FILENAME; budget = 80 }
  END { if (collecting) flush() }
' {} + || true)"
if [ -n "$desc_over" ]; then
  fail "these row descriptions exceed their budget of 80 characters and will run to a third line:"
  printf '%s\n' "$desc_over"
else
  ok "row descriptions" "every settings row description fits in two lines"
fi

section "invisible characters in source"
# Silere strips bidi controls out of every string another program hands it. The same
# characters in Silere's own source are the Trojan Source problem: they reorder how a
# line renders in a review without changing what the engine runs. The tree accepts
# outside pull requests, so the source has to hold the rule it applies to everyone else.
# in the C locale grep -P rejects \x{} above 0xff with exit 2, which read as a clean tree
bidi_pattern='[\x{061C}\x{200B}\x{200E}\x{200F}\x{202A}-\x{202E}\x{2066}-\x{206F}]'
if printf 'a\342\200\256b\n' | LC_ALL=C.UTF-8 grep -qP "$bidi_pattern" 2>/dev/null; then
  bidi_rc=0
  bidi_hits="$(LC_ALL=C.UTF-8 grep -rlP "$bidi_pattern" \
    --include='*.qml' --include='*.sh' --include='*.md' --include='*.json' \
    --include='*.yml' --include='*.toml' --include='*.js' --include='*.py' \
    --include='*.fish' --include='PKGBUILD' --include='silere' \
    --exclude-dir=.git --exclude-dir='.[!g]*' . 2>/dev/null)" || bidi_rc=$?
  if [ "$bidi_rc" -gt 1 ]; then
    fail "invisible character scan could not read the tree (grep exit $bidi_rc)"
  elif [ -n "$bidi_hits" ]; then
    fail "these files carry bidi or zero-width characters; write them as \\uXXXX escapes:"
    while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$bidi_hits"
  else
    ok "source text" "no bidi or zero-width characters in tracked sources"
  fi
else
  skip "source text" "grep -P or a UTF-8 locale unavailable; invisible character scan skipped"
fi

section "names older Qt reserves"
# Qt 6.10's JavaScript parser still reserves Java's words, so `const short` or a parameter named `native` refuses
# the whole file there; Qt 6.12 takes them, so no local gate sees it. Both shipped, and broke Fedora and the
# minimum-runtime job after a push
reserved='abstract|boolean|byte|char|double|final|float|goto|int|long|native|short|synchronized|throws|transient|volatile'
reserved_rc=0
reserved_hits="$(git grep -nE \
  "\\b(const|let|var)\\s+($reserved)\\b|\\bfunction\\s*[A-Za-z_0-9]*\\s*\\((\\s*|[^)]*,\\s*)($reserved)\\s*[:,)=]|(^|[(,=]\\s*)($reserved)\\s*=>|\\(\\s*(($reserved)\\s*,|[A-Za-z_0-9]+\\s*,\\s*($reserved)\\b)[^=]*\\)\\s*=>|\\bproperty\\s+[A-Za-z_.<>]+\\s+($reserved)\\b|^\\s*id:\\s*($reserved)\\s*\$" -- '*.qml' '*.js')" \
  || reserved_rc=$?
if [ "$reserved_rc" -gt 1 ]; then
  fail "reserved name scan could not read the tree (grep exit $reserved_rc)"
elif [ -n "$reserved_hits" ]; then
  fail "Qt 6.10 refuses these names; rename them:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$reserved_hits"
else
  ok "reserved names" "no variable, parameter, property or id uses a word Qt 6.10 reserves"
fi

section "orphaned binding continuations"
# Inserting a declaration between a binding's first line and its `&&` continuation moves
# the guard onto the new property, and both halves still compile: `"" && x` is a valid
# expression that yields "". This shipped once, silently dropping brightness's device and
# range guards onto an unrelated error string.
orphans="$(find config modules services -name '*.qml' -print0 \
  | xargs -0 -r awk '
  FNR == 1 { prev = "" }
  {
    line = $0
    sub(/^[ \t]+/, "", line)
    sub(/[ \t]+$/, "", line)
    if (line == "" || line ~ /^\/\//) next
    if (prev != "" && line ~ /^(&&|\|\|)/)
      printf "  %s:%d: %s\n", FILENAME, FNR, line
    prev = (line ~ /:[ \t]*(""|'"''"'|true|false|null|\[\]|-?[0-9]+(\.[0-9]+)?)$/) ? line : ""
  }
' || true)"
if [ -n "$orphans" ]; then
  fail "these lines continue a binding that already ended on the line above:"
  printf '%s\n' "$orphans"
else
  ok "bindings" "no declaration splits a multi-line binding"
fi

section "singleton name shadowing"
# A Quickshell module import outranks the services directory, so a file that imports both
# gets the external type under the local singleton's name. Nothing errors: every read comes
# back undefined and the widget just renders empty. services/Network.qml is the one name
# that collides today — it imports Quickshell.Networking itself and stays safe by going
# through `root.`. Add a pair here when a new singleton takes an external type's name.
shadow_pairs="Network:Quickshell.Networking"
shadowed=""
for pair in $shadow_pairs; do
  local_name="${pair%%:*}"
  module="${pair#*:}"
  while IFS= read -r f; do
    [ "$f" = "./services/$local_name.qml" ] && continue
    # an aliased import cannot shadow the local singleton
    awk -v module="$module" '
      $1 == "import" && $2 == module && $3 != "as" && $4 != "as" { found=1 }
      END { exit !found }
    ' "$f" || continue
    grep -qE '^import "(\.\./)*services"' "$f" \
      && shadowed="$shadowed  $f imports $module beside the services directory, shadowing $local_name"$'\n'
  done < <(grep -rlF "import $module" --include='*.qml' --exclude-dir='.?*' . || true)
done
if [ -n "$shadowed" ]; then
  fail "an external type would take a local singleton's name:"
  printf '%s' "$shadowed"
else
  ok "singletons" "no external import shadows a local singleton"
fi

section "required service modules"
check_service_module() {
  local service="$1" module="$2"
  if [ ! -f "services/$service.qml" ]; then
    fail "services/$service.qml is missing"
  elif ! grep -qE "^import[[:space:]]+$module([[:space:]]|$)" "services/$service.qml"; then
    fail "services/$service.qml must import $module"
  elif ! awk -v name="$service" '$1 == "singleton" && $2 == name && $NF == name ".qml" { found=1 } END { exit !found }' services/qmldir; then
    fail "services/qmldir must package singleton $service"
  else
    ok "$service" "$module"
  fi
}
check_service_module Audio Quickshell.Services.Pipewire
check_service_module Battery Quickshell.Services.UPower
check_service_module Media Quickshell.Services.Mpris
check_service_module Notifications Quickshell.Services.Notifications
check_service_module Bluetooth Quickshell.Bluetooth
check_service_module Network Quickshell.Networking

section "external QML module inventory"
imported_modules="$(
  # Matugen output is JSON outside the source tree, so only shipped QML belongs
  # in the unconditional module inventory.
  grep -RhE --include='*.qml' \
    '^[[:space:]]*import[[:space:]]+[A-Za-z][A-Za-z0-9_.]*([[:space:]]|$)' \
    shell.qml modules config services \
    | awk '$1 == "import" { print $2 }' | sort -u \
    | comm -23 - <(printf '%s\n' "${SILERE_OPTIONAL_QML_MODULES[@]}" | sort -u)
)"
required_modules="$(printf '%s\n' "${SILERE_REQUIRED_QML_MODULES[@]}" | sort -u)"
unlisted_modules="$(comm -23 <(printf '%s\n' "$imported_modules") \
  <(printf '%s\n' "$required_modules"))"
unused_modules="$(comm -13 <(printf '%s\n' "$imported_modules") \
  <(printf '%s\n' "$required_modules"))"
if [ -n "$unlisted_modules" ] || [ -n "$unused_modules" ]; then
  [ -z "$unlisted_modules" ] || fail "unlisted unconditional QML modules: $unlisted_modules"
  [ -z "$unused_modules" ] || fail "required QML modules no longer imported: $unused_modules"
else
  ok "modules" "inventory covers every unconditional external import"
fi

section "bar controls"
# Settings › Widgets lists what each widget's clicks do in the words of the usage guide's table
doc_controls="$(awk -F'|' '/^\| Widget \| Click \|/{on=1; getline; next} on && !/^\|/{exit} on {
    for (i = 3; i <= 6; i++) { gsub(/^ +| +$/, "", $i) }; print $3 "|" $4 "|" $5 "|" $6 }' docs/usage.md)"
code_controls="$(sed -n 's/^    \["[A-Za-z]*", "\(.*\)"\],\{0,1\}$/\1/p' services/BarControls.js | sed 's/", "/|/g')"
if [ -z "$doc_controls" ] || [ "$doc_controls" != "$code_controls" ]; then
  fail "the bar's controls in services/BarControls.js and docs/usage.md differ: $(diff <(printf '%s\n' "$code_controls") <(printf '%s\n' "$doc_controls") | grep '^[<>]' | head -n 4 | tr '\n' ' ')"
else
  ok "bar controls" "$(printf '%s\n' "$code_controls" | wc -l) widgets, as the usage guide has them"
fi

section "hook events"
# the scan probes exactly these names, so a hook the docs promise but the list lacks would never run
code_hooks="$(awk '/readonly property var events: \[/{on=1; next} on && /\]/{exit} on' services/Hooks.qml \
  | grep -oE '"[a-z-]+"' | tr -d '"' | sort)"
doc_hooks="$(awk '/^\| hook \| arguments \|/{on=1; next} on && !/^\|/{exit} on' docs/scripting.md \
  | grep -oE '^\| `[a-z-]+`' | tr -d '|` ' | sort)"
if [ -z "$code_hooks" ] || [ "$code_hooks" != "$doc_hooks" ]; then
  fail "hook events in services/Hooks.qml and docs/scripting.md differ: $(comm -3 <(printf '%s\n' "$code_hooks") <(printf '%s\n' "$doc_hooks") | tr -s '\t\n' '  ')"
else
  ok "hooks" "$(printf '%s\n' "$code_hooks" | wc -l) events, documented one for one"
fi

# docs/scripting.md promises these through 2.x, so a command or call it names that the shell stops answering is a break
if ! command -v python3 >/dev/null 2>&1; then
  structural_skip "scripting" "python3 missing"
elif scripting_surface="$(python3 dev/check-scripting-surface.py)"; then
  ok "scripting" "$scripting_surface"
else
  fail "the docs name commands or IPC calls the shell does not answer:"
  printf '%s\n' "$scripting_surface"
fi

section "local singleton imports"
missing_singleton_import=0
singleton_consumer_count=0
while IFS= read -r f; do
  singleton_consumer_count=$((singleton_consumer_count + 1))
  if ! grep -qE '^import[[:space:]]+"([^"]*/)?services"[[:space:]]*$' "$f"; then
    fail "$f uses a local singleton without importing the services module"
    missing_singleton_import=1
  fi
done < <(
  while IFS= read -r singleton; do
    grep -RIl --include='*.qml' -E "(^|[^A-Za-z0-9_])${singleton}\." shell.qml modules config || true
  done < <(awk '$1 == "singleton" { print $2 }' services/qmldir) | sort -u
)
if [ "$missing_singleton_import" -eq 0 ]; then
  ok "singletons" "$singleton_consumer_count consumers import services"
else
  status=1
fi

# Quickshell resolves any other relative name to a file:// URL, and the text's implicit import of its folder then
# compiles that folder and every singleton it reaches a second time (services/ and config/: 51 ms of each start)
section "inline object urls"
mapfile -t inline_files < <(git ls-files 'modules/*.qml' 'services/*.qml' 'config/*.qml')
inline_report="$(awk '
  /Qt\.createQmlObject\(/ { calls++; open = FILENAME ":" FNR; left = 4 }
  open != "" { if ($0 ~ /\.qml"\)/) { open = ""; next } if (--left == 0) { print open; open = "" } }
  END { print "calls " calls + 0 }' shell.qml "${inline_files[@]}")"
inline_bad="$(grep -v '^calls ' <<<"$inline_report" || true)"
if [ -z "$inline_bad" ]; then
  ok "names" "$(sed -n 's/^calls //p' <<<"$inline_report") Qt.createQmlObject calls name a .qml URL"
else
  while IFS= read -r at; do fail "$at: Qt.createQmlObject needs a name ending in .qml as its third argument"; done <<<"$inline_bad"
  status=1
fi

section "shell script syntax"
for f in "${script_files[@]}"; do
  if err=$(bash -n "$f" 2>&1); then ok "$f"; else fail "syntax error in $f"; printf '%s\n' "$err"; fi
done

section "lua syntax"
# a user's hyprland.lua loads these with dofile, so a parse error an update ships reaches their compositor config
if command -v luac >/dev/null 2>&1; then
  for f in hyprland/*.lua; do
    if err=$(luac -p -- "$f" 2>&1); then ok "$f"; else fail "syntax error in $f"; printf '%s\n' "$err"; fi
  done
else
  structural_skip "lua syntax" "luac not installed"
fi

section "tools outside base"
# cmp lives in diffutils, which neither Arch's base nor CI's containers carry: a missing cmp reads as "different".
# Compare with "$(cat -- a; printf x)" = "$(cat -- b; printf x)" instead
cmp_uses="$(grep -rnE '(^|[[:space:];&|(!])cmp[[:space:]]' scripts dev --include='*.sh' --include=silere 2>/dev/null \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' || true)"
if [ -n "$cmp_uses" ]; then
  fail "cmp is not in every base install: ${cmp_uses//$'\n'/; }"
else
  ok "cmp" "no script relies on diffutils' cmp"
fi

section "early-exit greps under pipefail"
# grep -q exits at its first match, and bash's printf writes a line per write(), so the writer can die of SIGPIPE
# on a later line and pipefail fails the check that matched; the 1.4.3 release run lost its updater test this way
early_exit_hits=""
for f in "${script_files[@]}"; do
  grep -Eq '^[[:space:]]*set [^#]*pipefail' "$f" || continue
  early_exit_hits="$early_exit_hits$(awk '
    { line = cont ? buf " " $0 : $0 }
    /\\$/ { buf = substr(line, 1, length(line) - 1); cont = 1; next }
    { cont = 0 }
    line ~ /(printf \047%s\\n\047|echo) "\$[A-Za-z_]+"[[:space:]]*\|[[:space:]]*grep[[:space:]]+-[A-Za-z]*q/ { printf " %s:%d", FILENAME, FNR }
  ' "$f" </dev/null)"
done
if [ -n "$early_exit_hits" ]; then
  fail "pipe a variable into grep -q under pipefail and a match can still fail; use grep -q ... <<<\"\$var\":$early_exit_hits"
else
  ok "early exit" "no variable is piped into grep -q under pipefail"
fi
# a function of the script's own writes each printf on its own, so head or grep -q can close between two of them
early_exit_hits=""
for f in "${script_files[@]}"; do
  grep -Eq '^[[:space:]]*set [^#]*pipefail' "$f" || continue
  early_exit_hits="$early_exit_hits$(awk '
    NR == FNR {
      if ($0 ~ /^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{/) {
        name = $0; sub(/^[[:space:]]*/, "", name); sub(/\(.*/, "", name); fns[name] = 1
      }
      next
    }
    { line = cont ? buf " " $0 : $0 }
    /\\$/ { buf = substr(line, 1, length(line) - 1); cont = 1; next }
    { cont = 0 }
    line !~ /[|][|][[:space:]]*true[[:space:]]*\)?"?[[:space:]]*$/ \
        && line ~ /\|[[:space:]]*(head([[:space:]]|$)|grep[[:space:]]+-[A-Za-z]*q)/ {
      for (n in fns)
        if (line ~ ("(^[[:space:]]*|[$][(][[:space:]]*)" n "([[:space:]][^|]*)?\\|[[:space:]]*(head([[:space:]]|$)|grep[[:space:]]+-[A-Za-z]*q)")) {
          printf " %s:%d", FILENAME, FNR; break
        }
    }
  ' "$f" "$f" </dev/null)"
done
if [ -n "$early_exit_hits" ]; then
  fail "a function of the script's own piped into head or grep -q can die of SIGPIPE under pipefail; take the line by expansion:$early_exit_hits"
else
  ok "early exit" "no function of a script's own is piped into head or grep -q under pipefail"
fi

section "locale-stable parsers"
for f in dev/check.sh scripts/doctor.sh scripts/install.sh scripts/update.sh scripts/uninstall.sh; do
  if grep -q '^export LC_ALL=C$' "$f"; then ok "$f"; else fail "$f must set LC_ALL=C"; fi
done
if grep -qF '_silere_xdg_home "${XDG_DATA_HOME:-}" .local/share' dev/check.sh \
    && ! grep -qF '${XDG_DATA_HOME:-$HOME' dev/check.sh; then
  ok "dev/check.sh" "XDG data path uses the shared absolute-path fallback"
else
  fail "dev/check.sh must resolve XDG_DATA_HOME through scripts/lib/xdg.sh"
fi
check_qml_locale_count() {
  local file="$1" expected="$2" actual
  actual="$(grep -Ec 'environment: \(\{ "LC_ALL": "C"[[:space:]]*[,}]' "$file" || true)"
  if [ "$actual" -ge "$expected" ]; then
    ok "$file" "$actual parser process(es)"
  else
    fail "$file has $actual locale-stable parser process(es), expected at least $expected"
  fi
}
check_qml_locale_count services/CpuTemp.qml 1
check_qml_locale_count services/Network.qml 1
check_qml_locale_count services/PowerProfiles.qml 1
check_qml_locale_count services/SysInfo.qml 1
check_qml_locale_count services/Updates.qml 1

section "signed shell updates"
if awk 'NF == 0 || /^#/ { next } \
        NF == 4 && $1 == "silere-release" && $2 == "namespaces=\"git\"" \
        && $3 == "ssh-ed25519" && $4 ~ /^AAA[A-Za-z0-9+\/=]+$/ { valid++; next } \
        { bad=1 } END { exit bad || valid < 1 }' security/update-signers \
        && grep -qF 'verify-tag "$release_tag"' scripts/update.sh \
        && grep -qF 'tag --merged refs/remotes/origin/main' scripts/update.sh \
        && grep -qF -e "--prune origin main '+refs/tags/v*:refs/tags/v*'" scripts/update.sh \
        && grep -qF '_start_apply_transaction "$local_rev" "$remote_rev" "$release_tag"' scripts/update.sh \
        && grep -qF '_recover_interrupted_apply' scripts/update.sh \
        && grep -qF 'gpg.ssh.allowedSignersFile="$APPLY_TRUSTED_SIGNERS"' scripts/update.sh \
        && grep -qF 'verify-tag "$GITHUB_REF_NAME"' .github/workflows/validate.yml \
        && grep -qF 'uses: ./.github/workflows/validate.yml' .github/workflows/release.yml \
        && ! grep -qF 'ShellUpdate.apply()' modules/bar/widgets/ShellUpdateWidget.qml; then
  ok "shell updater" "trust gates, durable apply recovery, and review-only bar action"
else
  fail "shell updater must verify releases and journal an apply before the UI can install it"
fi

section "release compatibility manifest"
manifest_version="$(sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' release.json 2>/dev/null)"
manifest_qs="$(sed -n 's/^[[:space:]]*"quickshellMin"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' release.json 2>/dev/null)"
manifest_schema="$(sed -n 's/^[[:space:]]*"settingsSchema"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' release.json 2>/dev/null)"
settings_schema="$(sed -n 's/.*readonly property int _settingsVersion:[[:space:]]*\([0-9][0-9]*\).*/\1/p' services/ShellSettings.qml)"
if [[ "$manifest_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-dev)?$ ]] \
    && [ "$manifest_qs" = "$SILERE_MIN_QUICKSHELL" ] \
    && [ -n "$manifest_schema" ] && [ "$manifest_schema" = "$settings_schema" ] \
    && grep -qE '^[[:space:]]*"compositors"[[:space:]]*:[[:space:]]*\[[[:space:]]*"hyprland"[[:space:]]*,[[:space:]]*"niri"[[:space:]]*,[[:space:]]*"wayland"[[:space:]]*\]' release.json \
    && grep -qF '_check_release_manifest "$mode"' scripts/update.sh; then
  ok "manifest" "$manifest_version; settings schema $manifest_schema; Quickshell $manifest_qs"
else
  fail "release.json must match the settings schema, Quickshell floor, supported compositors, and updater gate"
fi

# The schema number is a promise made to users too: the usage guide tells them which __version a
# hand-written settings.json needs. Nothing else ties that prose to the number above.
if [ -z "$settings_schema" ]; then
  fail "could not read _settingsVersion from services/ShellSettings.qml"
elif grep -qF "{ \"__version\": $settings_schema }" docs/usage.md; then
  ok "schema prose" "usage guide states the __version $settings_schema reset file"
else
  fail "docs/usage.md must state '{ \"__version\": $settings_schema }' for the settings reset file"
fi

# an older release keeps keys it cannot read only from a file marked newer than itself, so a release adding settings bumps the schema
last_tag="$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
tag_settings=""
[ -z "$last_tag" ] || tag_settings="$(git show "$last_tag:services/ShellSettings.qml" 2>/dev/null || true)"
if [ -z "$tag_settings" ]; then
  skip "schema bump" "no release tag in this checkout"
else
  tag_schema="$(sed -n 's/.*readonly property int _settingsVersion:[[:space:]]*\([0-9][0-9]*\).*/\1/p' <<<"$tag_settings")"
  added_keys="$(comm -13 <(grep -oE '\{ k: "[A-Za-z0-9]+"' <<<"$tag_settings" | sort -u) \
      <(grep -oE '\{ k: "[A-Za-z0-9]+"' services/ShellSettings.qml | sort -u) | sed 's/.*"\(.*\)"/\1/' | tr '\n' ' ')"
  if [ -n "$added_keys" ] && [ "$tag_schema" = "$settings_schema" ]; then
    fail "settings added since $last_tag need a schema bump, or a rollback to $last_tag drops them: ${added_keys% }"
  else
    ok "schema bump" "since $last_tag: schema $tag_schema -> $settings_schema"
  fi
  # a key the release had must still be a setting or have a legacy row: the row carries a file's value across and keeps
  # silere get/set answering the old name, which docs/scripting.md promises through 2.x
  lost_keys=""
  for key in $(comm -23 <(grep -oE '\{ k: "[A-Za-z0-9]+"' <<<"$tag_settings" | sort -u) \
      <(grep -oE '\{ k: "[A-Za-z0-9]+"' services/ShellSettings.qml | sort -u) | sed 's/.*"\(.*\)"/\1/'); do
    grep -qE "\{ old: \"$key\", key: \"[A-Za-z0-9]*\", v: [0-9]+ \}" services/SettingsMigrations.js || lost_keys+="$key "
  done
  if [ -n "$lost_keys" ]; then
    fail "settings of $last_tag gone without a row in SettingsMigrations.js's legacy table: ${lost_keys% }"
  else
    ok "old names" "every setting of $last_tag is still one or has a legacy row"
  fi
fi

section "optional tool detection"
# The status of the final command in a shell `for` loop becomes the loop's
# status. Since fc-list is optional and currently last, an explicit success is
# required or its absence makes SystemTools discard every earlier match.
if grep -qF '"done; exit 0"]' services/SystemTools.qml; then
  ok "SystemTools" "optional final lookup cannot fail the completed probe"
else
  fail "SystemTools tool probe must exit successfully after scanning optional tools"
fi

section "credential handling"
if grep -qF 'cmd.push("password")' services/Network.qml; then
  fail "Wi-Fi credentials must not be passed in process argv"
else
  ok "Wi-Fi" "credentials stay out of argv"
fi

section "Bluetooth battery normalization"
if ! grep -qF 'function batteryPercent(device)' services/Bluetooth.qml; then
  fail "Bluetooth battery conversion must have one validated service helper"
elif grep -qF 'Math.round(modelData.battery' modules/menu/controls/BluetoothList.qml; then
  fail "Bluetooth menu must use the shared battery conversion"
else
  ok "Bluetooth" "battery labels use a validated shared conversion"
fi

section "live backend collection fallbacks"
if grep -qF 'const all = Pipewire.nodes.values' services/Audio.qml; then
  fail "PipeWire node model must tolerate a reconnecting backend"
elif grep -qF '? adapter.devices.values : []' services/Bluetooth.qml; then
  fail "Bluetooth device model must tolerate backend re-enumeration"
else
  ok "collections" "live backend models have empty-state fallbacks"
fi

section "public Quickshell imports"
if grep -R -n -F 'import Quickshell.Wayland._' --include='*.qml' --exclude-dir='.?*' .; then
  fail "QML files must not import private Quickshell Wayland modules"
else
  ok "Wayland" "public module only"
fi

section "compositor event stream lifecycle"
# Quickshell Socket buffers writes until flush(), so the subscription otherwise never reaches the compositor. A dropped
# compositor socket also changes connected to false and needs an explicit retry. niri and Umbriel share the one socket.
if ! awk '
    /write\(root\.greeting \+ "\\n"\)/ { line = NR }
    line && NR <= line + 2 && /flush\(\)/ { flushed = 1 }
    END { exit !flushed }
' services/CompositorEventSocket.qml; then
  fail "the compositor's event subscription must flush the socket write"
elif ! grep -qF 'id: _reconnect' services/CompositorEventSocket.qml \
    || ! grep -qE 'running: .*![[:space:]]*root\.connected' services/CompositorEventSocket.qml; then
  fail "the compositor's event socket must retry after a dropped connection"
else
  ok "event socket" "event stream flushes and reconnects"
fi

section "compositor backend contract"
# The facade reads every model and action off Loader.item. A member the adapter does not
# define comes back undefined rather than failing, so a backend silently renders empty.
# A name the facade lacks fails too: skipping it let "specialOutput" check nothing for months
compositor_contract_missing=""
# an adapter is services/Compositor<One word>.qml (its helpers take two), so a new backend is checked without
# editing a list here, and one the Loader does not name fails rather than going unloaded
compositor_adapters="$(find services -maxdepth 1 -regex 'services/Compositor[A-Z][a-z]+\.qml' | sort)"
[ -n "$compositor_adapters" ] || compositor_contract_missing=" services/ holds no adapter"
for adapter in $compositor_adapters; do
  grep -qF "\"${adapter#services/}\"" services/Compositor.qml \
    || compositor_contract_missing="$compositor_contract_missing services/Compositor.qml:loads-${adapter#services/}"
done
for member in workspaces toplevels workspaceToplevels activeToplevel focusedMonitor \
              focusedWorkspaceRef overviewActive specialOutputs monitorName focusWorkspace \
              moveActiveToWorkspace hideSpecial focusToplevel refreshToplevels syncTitles popupGrab \
              windowState windowAction \
              launch exitCommand activeFullscreen caps; do
  grep -qE "^[[:space:]]*(readonly[[:space:]]+)?(property[[:space:]]+[A-Za-z<>]+[[:space:]]+|function[[:space:]]+)${member}\b" \
    services/Compositor.qml || { compositor_contract_missing="$compositor_contract_missing services/Compositor.qml:$member"; continue; }
  for adapter in $compositor_adapters; do
    grep -qE "^[[:space:]]*(readonly[[:space:]]+)?(property[[:space:]]+[A-Za-z<>]+[[:space:]]+|function[[:space:]]+)${member}\b" \
      "$adapter" || compositor_contract_missing="$compositor_contract_missing $adapter:$member"
  done
done
for sig in workspaceActivated overviewRaw; do
  for adapter in $compositor_adapters; do
    grep -qE "^[[:space:]]*signal[[:space:]]+${sig}\b" "$adapter" \
      || compositor_contract_missing="$compositor_contract_missing $adapter:$sig"
  done
done
# a key no backend declares reads false everywhere, so a misspelled one would switch its feature off unnoticed
compositor_caps="$(for adapter in $compositor_adapters; do
  perl -0ne 'print "$1\n" while /property var caps: \(\{(.*?)\}\)/sg' "$adapter"; done \
  | grep -oE '[A-Za-z]+:' | tr -d ':' | sort -u)"
for key in $(grep -rhoE 'Compositor\.caps\.[A-Za-z]+' services config modules shell.qml dev/*.qml dev/*/*.qml | sed 's/.*\.//' | sort -u) \
           $(grep -oE '!!caps\.[A-Za-z]+' services/Compositor.qml | sed 's/.*\.//'); do
  grep -xF "$key" <<< "$compositor_caps" > /dev/null \
    || compositor_contract_missing="$compositor_contract_missing caps.$key"
done
if [ -n "$compositor_contract_missing" ]; then
  fail "compositor adapter does not implement the facade contract:$compositor_contract_missing"
else
  ok "compositor" "every backend adapter implements the facade contract"
fi

section "loader lifetime bindings"
# Loader.item only exists while Loader.active is true. Feeding item visibility
# or status back into active creates a runtime binding loop that qmlcachegen
# does not diagnose, so keep lifetime state outside the Loader instead.
loader_item_cycles="$(grep -RInE --include='*.qml' \
  '^[[:space:]]*(active:|\|\||&&).*(^|[^A-Za-z0-9_.])item(\?)?\.(opacity|visible|status)([^A-Za-z0-9_]|$)' \
  shell.qml modules config services || true)"
if [ -n "$loader_item_cycles" ]; then
  fail "Loader.active must not depend on its own item:"
  printf '%s\n' "$loader_item_cycles"
else
  ok "Loaders" "lifetime does not depend on Loader.item"
fi

section "layout and effective visibility"
# In a binding, visible is effective visibility: it drops whenever any ancestor hides, and a menu page hides as its
# fade ends (PageShell's visible: opacity > 0.001). A size, margin or anchor chosen by it relaid every row out at
# each fade's end and start, once into a binding loop. Bind layout to the condition the item declares instead.
layout_visible="$(grep -RInE --include='*.qml' \
  '^[[:space:]]*(height|width|implicitHeight|implicitWidth|(left|right|top|bottom)Padding|maximumLineCount|anchors\.(top|bottom|left|right)(Margin)?|spacing)[[:space:]]*:.*(^|[^A-Za-z0-9_])visible([^A-Za-z0-9_]|$)' \
  shell.qml modules config | grep -v visibleArea || true)"
if [ -n "$layout_visible" ]; then
  fail "layout must not read effective visibility (bind to the item's own condition):"
  printf '%s\n' "$layout_visible"
else
  ok "layout" "no size, margin or anchor reads effective visibility"
fi

section "accent ink"
# the accent as a word or a glyph reads only at its ink: over a see-through menu most accents sat near 2.4:1.
# A ShellText's colour, continuation lines included, takes Theme.accentInk or its control's _ink; fills keep Theme.accent
accent_text="$(find modules/menu modules/calendar modules/notifications modules/quickactions modules/traymenu \
  modules/common modules/osd -name '*.qml' -print0 | sort -z | xargs -0 -r awk '
function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
FNR == 1 { depth = 0; n = 0; inColor = 0 }
{
    line = $0
    code = line; sub(/\/\/.*/, "", code)
    if (inColor) {
        if (indent(line) > colorIndent && code !~ /^[ \t]*$/) {
            if (code ~ /Theme\.accent([^A-Za-z0-9_]|$)/ || code ~ /(^|[^A-Za-z0-9_])accentColor([^A-Za-z0-9_]|$)/) hit = 1
        } else {
            if (hit) print FILENAME ":" colorLine
            inColor = 0
        }
    }
    if (n > 0 && depth == stack[n] + 1 && code ~ /^[ \t]*color[ \t]*:/) {
        inColor = 1; colorIndent = indent(line); colorLine = FNR
        hit = (code ~ /Theme\.accent([^A-Za-z0-9_]|$)/ || code ~ /(^|[^A-Za-z0-9_])accentColor([^A-Za-z0-9_]|$)/)
    }
    opens = gsub(/\{/, "{", code); closes = gsub(/\}/, "}", code)
    if (code ~ /(^|[^A-Za-z0-9_.])ShellText[ \t]*\{/) { n++; stack[n] = depth }
    depth += opens - closes
    while (n > 0 && depth <= stack[n]) n--
}
END { if (inColor && hit) print FILENAME ":" colorLine }
' || true)"
if [ -n "$accent_text" ]; then
  fail "a word or a glyph draws the raw accent (use Theme.accentInk, or the control's _ink):"
  printf '%s\n' "$accent_text"
else
  ok "accent ink" "words and glyphs draw the accent's ink, fills keep the accent"
fi

section "probed geometry is the geometry drawn"
# these probe checks test a helper; they only mean something while the surface still reads it
probed_missing=""
grep -qF 'x: OsdBarState.pillX(' modules/osd/OsdWindow.qml || probed_missing+=$'\n  OsdWindow.qml no longer places its pills with OsdBarState.pillX'
grep -qF 'StackLayout.columnSpacing' modules/notifications/NotificationPopups.qml || probed_missing+=$'\n  NotificationPopups.qml no longer spaces its stack by StackLayout.columnSpacing'
grep -qF 'Metrics.rowHeightFor(32)' modules/notifications/NotificationPopups.qml || probed_missing+=$'\n  NotificationPopups.qml no longer sizes its chips with Metrics.rowHeightFor(32)'
grep -qE '^[[:space:]]*y: root\._rowY$' modules/bar/widgets/Workspaces.qml || probed_missing+=$'\n  Workspaces.qml no longer places its strip at root._rowY'
grep -qF 'textTop: _content.y + textClip.y' modules/bar/widgets/MediaWidget.qml || probed_missing+=$'\n  MediaWidget.qml no longer tells its visualizer where the title sits'
if [ -n "$probed_missing" ]; then
  fail "a probe checks geometry its surface no longer uses:$probed_missing"
else
  ok "probed geometry" "the OSD pills, popup stack, workspace strip and media wave read the helpers their checks test"
fi

section "coordinate mapping in bindings"
# mapToItem()/mapFromItem() read ancestor geometry in C++, so a binding that
# calls them captures no dependency and keeps its first, pre-layout answer
# forever. Call them from a function when the position is needed instead.
mapped_bindings="$(grep -RInE --include='*.qml' \
  '^[[:space:]]*(readonly[[:space:]]+)?(property[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]+)?[A-Za-z_][A-Za-z0-9_.]*:.*map(To|From)Item\(' \
  shell.qml modules config services | grep -vE ':[[:space:]]*on[A-Z][A-Za-z0-9_]*:' || true)"
if [ -n "$mapped_bindings" ]; then
  fail "mapToItem()/mapFromItem() must not be used in a property binding:"
  printf '%s\n' "$mapped_bindings"
else
  ok "mapping" "coordinate mapping stays out of bindings"
fi

section "colour fades"
# Text keeps 8 bits a channel, so a computed colour written again never reads back equal and restarts its fade.
# Bound straight to a delegate's per-tick object, every reading redrew the bar (system monitor: idle CPU about 6x)
faded_delegate_colours="$(grep -rnE -A3 --include='*.qml' '^[[:space:]]*color:.*(modelData\.|\.seg\.)' modules \
  | grep -E 'ColorFade on color' || true)"
if [ -n "$faded_delegate_colours" ]; then
  fail "a faded colour reads a delegate object directly; hold it in a typed color property first:"
  printf '%s\n' "$faded_delegate_colours"
else
  ok "fades" "no faded colour is bound straight to a delegate's per-tick object"
fi

section "pooled delegate motion"
# Inspect delegate scopes and their component files; a view's header and disclosure
# animations are never pooled and must not be required to carry a reuse gate.
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-pooled-motion.py ]; then
  if pooled_errors="$(python3 dev/check-pooled-motion.py)"; then
    ok "pooling" "every animation in a pooled delegate is gated"
  else
    fail "pooled delegate motion checks failed:"
    printf '%s\n' "$pooled_errors"
  fi
else
  structural_skip "pooling" "python3 or dev/check-pooled-motion.py missing"
fi

section "pooled view transitions"
# A view transition animates the delegate item itself, so it leaves the item holding
# whatever value it ended on. Where the list also pools rows that item comes back for a
# different subject still carrying it, and the row renders faded out or offset. Every
# property a transition writes has to be put back in onReused; the view owns y itself.
transition_residue=""
while IFS= read -r _f; do
  [ -n "$_f" ] && [ -f "$_f" ] || continue
  _miss="$(awk '
    { raw[FNR] = $0; n = FNR }
    END {
      for (i = 1; i <= n; i++) {
        line = raw[i]; sub(/\/\/.*/, "", line)
        if (line !~ /^[[:space:]]*(add|remove|move|populate)[[:space:]]*:[[:space:]]*Transition/)
          continue
        depth = 0; opened = 0
        for (j = i; j <= n; j++) {
          l = raw[j]; sub(/\/\/.*/, "", l)
          rest = l
          while (match(rest, /property[[:space:]]*:[[:space:]]*"[^"]+"/)) {
            s = substr(rest, RSTART, RLENGTH)
            rest = substr(rest, RSTART + RLENGTH)
            sub(/^property[[:space:]]*:[[:space:]]*"/, "", s)
            sub(/"$/, "", s)
            if (s != "y") animated[s] = 1
          }
          o = gsub(/\{/, "{", l); depth += o - gsub(/\}/, "}", l)
          if (o > 0) opened = 1
          if (opened && depth <= 0) break
        }
      }
      body = ""
      for (i = 1; i <= n; i++) {
        line = raw[i]; sub(/\/\/.*/, "", line)
        if (line !~ /ListView\.onReused[[:space:]]*:/) continue
        depth = 0; opened = 0
        for (j = i; j <= n; j++) {
          l = raw[j]; sub(/\/\/.*/, "", l)
          body = body " " l
          o = gsub(/\{/, "{", l); depth += o - gsub(/\}/, "}", l)
          if (o > 0) opened = 1
          if (opened && depth <= 0) break
        }
      }
      for (p in animated)
        if (body !~ ("[^A-Za-z0-9_]" p "[[:space:]]*=[^=]"))
          print "  " FILENAME ": " p
    }
  ' "$_f" || true)"
  [ -n "$_miss" ] && transition_residue="$transition_residue$_miss"$'\n'
done <<EOF
$(grep -rlE 'reuseItems:[[:space:]]*true' --include='*.qml' \
  shell.qml modules config services 2>/dev/null)
EOF

if [ -n "$transition_residue" ]; then
  fail "a pooled delegate must restore what a view transition animated, in ListView.onReused:"
  printf '%s' "$transition_residue"
else
  ok "transitions" "pooled rows come back with their transition values reset"
fi

section "reduce-motion gating"
# MotionBehavior carries the global reduce-motion and blanked-screen gates. A
# bare Behavior silently animates for users who asked for no motion, so route
# every one through it and put any extra condition on `gate:` instead of
# `enabled:`.
bare_behaviors="$(grep -RInE --include='*.qml' '^[[:space:]]*Behavior[[:space:]]+on[[:space:]]' \
  shell.qml modules config services || true)"
if [ -n "$bare_behaviors" ]; then
  fail "use MotionBehavior instead of a bare Behavior:"
  printf '%s\n' "$bare_behaviors"
else
  ok "motion" "every Behavior carries the reduce-motion gate"
fi
if grep -qF 'enabled: gate && !ShellSettings.reduceMotion && !Idle.isIdle' \
    config/MotionBehavior.qml; then
  ok "motion" "shared Behaviors settle while the display is blanked"
else
  fail "MotionBehavior must suppress one-shot background motion while Idle.isIdle"
fi
# PulseLoop derives running from `active` so the gate cannot be bypassed. Setting
# running: directly reintroduces an infinite loop that spins at zero duration.
# -print0/xargs: an unquoted $(find) word-splits on a path containing a space,
# which would feed awk bogus filenames and let `|| true` swallow the failure —
# the check would then pass by reporting nothing.
pulse_running="$(find modules config services -name '*.qml' -print0 \
  | xargs -0 -r awk '
  {
    line = $0
    sub(/\/\/.*/, "", line)
    if (!inpulse && line ~ /PulseLoop[[:space:]]*\{/) { inpulse = 1; depth = 0 }
    if (inpulse) {
      if (line ~ /running:/) print FILENAME ":" FNR ":" $0
      depth += gsub(/\{/, "{", line) - gsub(/\}/, "}", line)
      if (depth <= 0) inpulse = 0
    }
  }
' || true)"
if [ -n "$pulse_running" ]; then
  fail "set active: on PulseLoop, not running::"
  printf '%s\n' "$pulse_running"
else
  ok "motion" "PulseLoop gating stays on active"
fi
if grep -qF 'if (duration <= 0 || ShellSettings.reduceMotion)' config/PulseLoop.qml \
    && grep -qF 'if (running) stop()' config/PulseLoop.qml; then
  ok "motion" "infinite pulses stop before a zero-duration restart"
else
  fail "PulseLoop must stop when its live duration collapses to zero"
fi

# A rise-then-settle on one property is the shell's tactile acknowledgement, and it
# drifted to five timings across seven copies before BumpAnimation owned it. Asymmetric
# durations are what separate a bump from a symmetric one-shot breathe, which is a
# different gesture and stays hand-rolled.
hand_bump="$(find modules services -name '*.qml' -print0 \
  | xargs -0 -r awk '
  {
    line = $0
    sub(/\/\/.*/, "", line)
    if (!inseq && line ~ /SequentialAnimation[[:space:]]*\{/) {
      inseq = 1; depth = 0; n = 0; bad = 0
    }
    if (inseq) {
      if (line ~ /NumberAnimation[[:space:]]*\{.*\}/) {
        prop = line; dur = line
        if (sub(/.*property:[[:space:]]*/, "", prop)) sub(/[;}].*/, "", prop); else prop = "?" n
        if (sub(/.*duration:[[:space:]]*/, "", dur))  sub(/[;}].*/, "", dur);  else dur  = "?" n
        n++
        if (n == 1) { p1 = prop; d1 = dur; first = FNR }
        else if (n == 2) { p2 = prop; d2 = dur }
      } else if (line ~ /(Pause|Script|Color|Property|Parallel)[A-Za-z]*[[:space:]]*\{/) {
        bad = 1
      }
      depth += gsub(/\{/, "{", line) - gsub(/\}/, "}", line)
      if (depth <= 0) {
        if (!bad && n == 2 && p1 == p2 && d1 != d2)
          print FILENAME ":" first ": " p1
        inseq = 0
      }
    }
  }
' || true)"
if [ -n "$hand_bump" ]; then
  fail "use BumpAnimation instead of a hand-rolled rise-then-settle:"
  printf '%s\n' "$hand_bump"
else
  ok "motion" "every rise-then-settle routes through BumpAnimation"
fi
if grep -qF 'target[targetProperty] = rest' config/BumpAnimation.qml; then
  ok "motion" "a stopped bump lands on rest"
else
  fail "BumpAnimation must return its target to rest when it stops"
fi

# .stop() resets to rest and skips the settle; retire() exists precisely so a caller can
# let a bump finish. A call site that reaches for .stop() reintroduces the parked-value bug.
bump_stop=""
while IFS= read -r _f; do
  [ -n "$_f" ] && [ -f "$_f" ] || continue
  _ids="$(awk '
    /BumpAnimation[[:space:]]*\{/ { armed = 1; next }
    armed && /id:[[:space:]]*[A-Za-z_][A-Za-z0-9_]*/ {
      s = $0
      sub(/.*id:[[:space:]]*/, "", s)
      sub(/[^A-Za-z0-9_].*/, "", s)
      print s
      armed = 0
    }
  ' "$_f")"
  while IFS= read -r _id; do
    [ -n "$_id" ] || continue
    _hit="$(grep -nE "\\b${_id}\\.stop\\(" "$_f" || true)"
    [ -n "$_hit" ] && bump_stop="$bump_stop$_f:$_hit
"
  done <<EOF
$_ids
EOF
done <<EOF
$(grep -rlE 'BumpAnimation[[:space:]]*\{' --include='*.qml' modules services config 2>/dev/null)
EOF
if [ -n "$bump_stop" ]; then
  fail "BumpAnimation call sites must use .retire(), not .stop() directly:"
  printf '%s\n' "$bump_stop"
else
  ok "motion" "every BumpAnimation call site retires instead of stopping"
fi

section "bar widget sleep state"
# A widget that never learns the bar slept keeps rolling its text and swapping its
# glyphs behind the overview and through a blanked screen. Every entry in the map
# takes barActive, whether or not it animates today.
unsleeping_widgets="$(grep -nE '^[[:space:]]*Component \{ id: _c' modules/bar/BarContent.qml \
  | grep -v 'barActive:' || true)"
if [ -n "$unsleeping_widgets" ]; then
  fail "every bar widget component must be passed barActive:"
  printf '%s\n' "$unsleeping_widgets"
else
  ok "motion" "every bar widget receives the bar's active state"
fi

section "portable QML key handlers"
# qmlcachegen accepts arbitrary Keys.onFooPressed names, but the live engine
# rejects handlers that are not signals on QtQuick.Keys. Keep this allowlist
# explicit so a typo cannot make the entire shell fail at startup again.
key_handlers="$(grep -RhoE 'Keys\.on[A-Za-z0-9_]+' --include='*.qml' shell.qml modules config services \
    | sed 's/^Keys\.//' | sort -u)"
unsupported_key_handlers="$(printf '%s\n' "$key_handlers" \
    | grep -vE '^(onPressed|onReleased|onShortcutOverride|onUpPressed|onDownPressed|onLeftPressed|onRightPressed|onSpacePressed|onReturnPressed|onEnterPressed|onEscapePressed|onMenuPressed)$' \
    || true)"
if [ -n "$unsupported_key_handlers" ]; then
  fail "unsupported Keys attached handlers:"
  while IFS= read -r handler; do printf '  Keys.%s\n' "$handler"; done <<< "$unsupported_key_handlers"
else
  ok "Keys" "attached handlers are runtime-portable"
fi

# A held activation key produces auto-repeat release events on Qt. Triggering
# from those releases activates early (and can repeat) instead of waiting for
# the user's real key-up event. The shared helper that used to own the guard was
# removed with the keyboard layer, so every handler now has to spell it out.
release_without_repeat=""
while IFS=: read -r file line _; do
  [ -n "$file" ] || continue
  end=$((line + 14))
  sed -n "${line},${end}p" "$file" | grep -q 'isAutoRepeat' && continue
  release_without_repeat="${release_without_repeat}${file}:${line}"$'\n'
done < <(grep -RInE --include='*.qml' 'Keys\.onReleased' shell.qml modules config services || true)
release_without_repeat="${release_without_repeat%$'\n'}"
if [ -n "$release_without_repeat" ]; then
  fail "release-based key activation must ignore auto-repeat releases:"
  printf '%s\n' "$release_without_repeat"
else
  ok "Keys" "release-based activation waits for the real key-up event"
fi

section "reduce-motion durations"
# The Behavior check above cannot see a NumberAnimation sitting inside a
# Sequential/Parallel block or a states transition. Motion.* collapses to 0 under
# reduce motion; a literal duration keeps animating for users who asked for none.
# the exclusion must match only the declaration form: animation one-liners carry
# `property: "_op"` on the same line and a bare `grep -v property` hides every real hit
raw_durations="$(grep -RInE 'duration:[[:space:]]*[0-9]' --include='*.qml' \
  shell.qml modules config services \
  | grep -vE 'property[[:space:]]+(int|real|var)[[:space:]]+duration' || true)"
if [ -n "$raw_durations" ]; then
  fail "animation durations must route through Motion.* so reduce motion can zero them:"
  printf '%s\n' "$raw_durations"
else
  ok "motion" "every animation duration routes through Motion"
fi

section "colour motion"
# A colour read from Theme moves on its own while the palette eases, so a fade of it
# restarts on every frame of the shift and lands late; ColorFade stands down for that.
# The palette's own fade is the only other place a colour may animate.
raw_colour="$(grep -RInE '\bColorAnimation\b' --include='*.qml' shell.qml modules config services \
  | grep -vE '^config/(ColorFade|PaletteFade)\.qml:' || true)"
if [ -n "$raw_colour" ]; then
  fail "colour animations belong to ColorFade, which waits out a palette shift:"
  printf '%s\n' "$raw_colour"
else
  ok "motion" "every colour fade waits out a palette shift"
fi

section "motion timing direction"
# A duration or easing that branches on the flag moving the value runs one flip late:
# Qt starts the Behavior's job before a binding on that flag re-evaluates, so every
# press, hover and reveal after the first played on the other direction's timing.
# targetValue is written before the job starts, so a branch must read it instead.
# NotificationCard's _leaving is set in code before x moves, CollapsibleSection's
# symmetric never flips with the value, and Disclosure's _enter is read from targetValue.
mapfile -t motion_files < <(find shell.qml modules config -name '*.qml')
stale_timing="$(awk '
  function check(   e) {
    e = expr
    gsub(/\?\?|\?\./, "", e)
    if (index(e, "?") == 0 || e ~ /targetValue/) return
    if (file ~ /NotificationCard\.qml$/ && e ~ /_leaving/) return
    if (file ~ /CollapsibleSection\.qml$/ && e ~ /^[[:space:]]*root\.symmetric[[:space:]]*\?/) return
    if (enter_ok[file] && e ~ /^[[:space:]]*root\._enter[[:space:]]*\?/) return
    printf "%s:%d:%s\n", file, at, expr
  }
  FNR == 1 { if (pending) check(); depth = 0; inb = 0; pending = 0 }
  /readonly property bool _enter:.*targetValue/ { enter_ok[FILENAME] = 1 }
  {
    if (pending && $0 ~ /^[[:space:]]*[?:]/) { expr = expr " " $0; next }
    if (pending) { check(); pending = 0 }
    if (!inb && ($0 ~ /(MotionBehavior|ColorFade|Disclosure)[[:space:]]+on[[:space:]]+[A-Za-z_.]+[[:space:]]*\{/ \
        || $0 ~ /^(MotionBehavior|Behavior)[[:space:]]*\{/)) {
      inb = 1; base = depth
    }
    if (inb) {
      rest = $0
      while (match(rest, /(duration|easing\.type|easing\.bezierCurve)[[:space:]]*:/)) {
        rest = substr(rest, RSTART + RLENGTH)
        cut = match(rest, /[;}]/)
        if (pending) check()
        expr = cut ? substr(rest, 1, RSTART - 1) : rest
        file = FILENAME; at = FNR; pending = 1
        if (cut) { check(); pending = 0 }
      }
    }
    line = $0
    opens = gsub(/\{/, "{", line); closes = gsub(/\}/, "}", line)
    depth += opens - closes
    if (inb && depth <= base) inb = 0
  }
  END { if (pending) check() }
' "${motion_files[@]}" </dev/null)"
if [ -n "$stale_timing" ]; then
  fail "a Behavior timing that branches must read its targetValue, not the flag moving the value:"
  printf '%s\n' "$stale_timing"
else
  ok "motion" "branching Behavior timings follow the value's destination"
fi

section "multi-window animation pacing"
if grep -qF '//@ pragma DefaultEnv QSG_USE_SIMPLE_ANIMATION_DRIVER = 1' shell.qml; then
  ok "motion driver" "elapsed-time pacing is the overrideable default"
else
  fail "shell.qml must default QSG_USE_SIMPLE_ANIMATION_DRIVER=1 so popups do not fall back to the 16 ms multi-window timer"
fi

section "gl driver threads"
if grep -qF '//@ pragma DefaultEnv QV4_GC_TIMELIMIT = 0' shell.qml; then
  ok "collector" "Qt's collector runs in one go, never paused halfway through a page being built"
else
  fail "shell.qml must default QV4_GC_TIMELIMIT=0: a sliced collection empties objects still in use"
fi
if grep -qF '//@ pragma DefaultEnv mesa_glthread_app_profile = 0' shell.qml && grep -qF '//@ pragma DefaultEnv MESA_DEBUG = silent' shell.qml \
    && grep -qF '//@ pragma DefaultEnv GALLIUM_THREAD = 0' shell.qml && ! grep -qE '^//@ pragma DefaultEnv mesa_glthread = ' shell.qml; then
  ok "gl threads" "Mesa's GL and driver threads are off by an overrideable default"
else
  fail "shell.qml must default mesa_glthread_app_profile=0, MESA_DEBUG=silent and GALLIUM_THREAD=0: Mesa's helper threads cost the shell's small frames more than they save, and mesa_glthread=false prints a journal notice for every window"
fi

section "arm-then-confirm guards"
# TapHandler fires once per tap, so the second half of a double-click confirms the
# action the first half armed. Every destructive row must reject that second tap.
# -print0/xargs: an unquoted $(find) word-splits on a path containing a space.
unguarded_confirm="$(find modules -name '*.qml' -print0 \
  | xargs -0 -r grep -lE '[Aa]rmed[A-Za-z]* = ' \
  | while read -r f; do
      grep -q 'Metrics\.confirmGuardMs' "$f" || printf '%s\n' "$f"
    done)"
if [ -n "$unguarded_confirm" ]; then
  fail "an armed confirm state must reject a double-click with Metrics.confirmGuardMs:"
  printf '%s\n' "$unguarded_confirm"
else
  ok "confirm" "every armed confirm state guards against a double-click"
fi

section "underscore property handlers"
# Qt strips leading underscores before capitalising a handler name, so property
# `_foo` is served by on_FooChanged. on_fooChanged type-checks, loads, and never
# fires — there is no runtime warning for it either. Connections spells the same
# handler as a function, where the mistake is just as quiet.
lower_underscore_handlers="$(grep -RInE --include='*.qml' \
  -e '^[[:space:]]*on_[a-z][A-Za-z0-9_]*[[:space:]]*:' \
  -e 'function[[:space:]]+on_[a-z][A-Za-z0-9_]*[[:space:]]*\(' \
  shell.qml modules config services || true)"
if [ -n "$lower_underscore_handlers" ]; then
  fail "underscore handlers must capitalise the property name (on_FooChanged):"
  printf '%s\n' "$lower_underscore_handlers"
else
  ok "handlers" "underscore property handlers are spelled so they fire"
fi

# A Connections handler naming a signal its target does not have is the same
# silence one step further out: no type error, no runtime warning, and the
# effect the handler was written for simply never happens. A misspelt singleton
# member is the same again, read as undefined. Only targets whose whole chain is
# local files ending at Singleton are checked; anything rooted in an external
# type inherits members this cannot see.
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-connections.py ]; then
  if orphan_handlers="$(python3 dev/check-connections.py)"; then
    ok "handlers" "every Connections handler and singleton member resolves"
  else
    fail "these name nothing on their singleton:"
    printf '%s\n' "$orphan_handlers"
  fi
else
  structural_skip "handlers" "python3 or dev/check-connections.py missing; Connections check skipped"
fi

# A component that decides its own visibility from one setting, but is only ever
# built inside a Loader gated on a different one, silently inherits that gate: its
# own setting is offered in Settings and does nothing in every state the host gate
# excludes. The underline audio visualizer shipped this way - it drew only while the
# underline was in Reactive mode, a switch on another page entirely.
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-gate-inheritance.py ]; then
  if borrowed_gates="$(python3 dev/check-gate-inheritance.py)"; then
    ok "gates" "no component inherits a gate stricter than its own setting"
  else
    fail "these components are unreachable in states their own setting allows:"
    printf '%s\n' "$borrowed_gates"
  fi
else
  structural_skip "gates" "python3 or dev/check-gate-inheritance.py missing; gate check skipped"
fi

section "lazy compile"
# a parent naming one of these compiles its whole tree at shell start, opened or not: ~15 bytes of heap per source byte
if grep -qE '(^|[^A-Za-z0-9_])(MenuWindow|SettingsWindow|NotificationPopups|CalendarPopup|TrayMenuPopup|QuickActionsPopup|ControlPopup)[[:space:]]*\{' shell.qml \
    || grep -qE '(^|[^A-Za-z0-9_])(SettingsPage|RecentPage|MediaPage)[[:space:]]*\{' modules/menu/{MenuWindow,SettingsWindow}.qml \
    || grep -qE 'setSource\(' modules/menu/{MenuWindow,SettingsWindow}.qml; then
  fail "popups and large menu pages must load from files, and without setSource(), which leaks per open"
else
  ok "lazy compile" "popups and large menu pages compile when first wanted"
fi

section "compiled code"
# silere run loads the shell by its file URL, so that Qt keeps its compiled code between starts. A file reached over one of
# Quickshell's own URLs compiles at every start again and brings a second copy of each singleton it names
if ! grep -qE '^    //@ if env\("SILERE_WATCH_FILES"\) !== "0"$' shell.qml; then
  fail "shell.qml lost the //@ if marks that leave Quickshell only its loader"
elif ! grep -qF 'Qt.exit(255)' shell.qml; then
  fail "shell.qml's loader must exit as Quickshell does when the shell does not compile: a shell without a bar passes for a running one"
elif own_urls="$(grep -RnE '^import qs([. ]|$)|["'"'"'](root:|qs:@)' --include='*.qml' shell.qml modules services config)"; then
  printf '%s\n' "$own_urls"
  fail "import and load by relative path: qs and root: URLs miss the compiled code and double the singletons"
else
  ok "compiled code" "every file loads by relative path"
fi

section "start-up size"
# shell.qml's type-name reach compiles before the bar shows (~600 ms of a start). Reported, not capped: a size is no
# reason to drop an improvement; a large or rare surface still belongs in a file loaded when first wanted
if ! command -v python3 >/dev/null 2>&1; then
  structural_skip "start-up size" "python3 missing"
elif [ -z "$last_tag" ]; then
  skip "start-up size" "no release tag in this checkout"
elif ! start_now="$(python3 dev/startup-set.py)" || ! start_tag="$(python3 dev/startup-set.py "$last_tag")"; then
  fail "dev/startup-set.py could not read the start-up set"
else
  ok "start-up size" "${start_now%% *} bytes in ${start_now##* } files; $last_tag ${start_tag%% *} ($(( (${start_now%% *} - ${start_tag%% *}) * 1000 / ${start_tag%% *} )) per mille)"
fi

section "service layers"
if ! command -v python3 >/dev/null 2>&1; then
  structural_skip "layers" "python3 missing"
elif service_layers="$(python3 dev/check-layers.py)"; then
  ok "layers" "$service_layers"
else
  fail "a base service reads one above it:"
  printf '%s\n' "$service_layers"
fi

section "compiled shaders"
if ! command -v python3 >/dev/null 2>&1; then
  structural_skip "shaders" "python3 missing"
elif shader_state="$(python3 dev/check-shaders.py)"; then
  ok "shaders" "$shader_state"
else
  fail "compiled shaders are out of step:"
  printf '%s\n' "$shader_state"
fi

section "private members"
if ! command -v python3 >/dev/null 2>&1; then
  structural_skip "private reads" "python3 missing"
elif private_reads="$(python3 dev/check-private-reads.py)"; then
  ok "private reads" "$private_reads"
else
  fail "these read a singleton's underscore member from another file; make it public or move the logic next to it:"
  printf '%s\n' "$private_reads"
fi

section "grapheme walk"
# a binding records a dependency per id lookup, from a pool Qt never shrinks: walking a long string through root held ~30 MB for good
if grep -qF '.pragma library' services/Grapheme.js && ! grep -qE '(^|[^a-zA-Z_])root\.' services/Grapheme.js \
    && grep -qF 'return Grapheme.clip(text, cap)' services/SafeText.qml; then
  ok "grapheme walk" "SafeText clips outside QML, where a binding cannot capture the walk"
else
  fail "services/SafeText.qml must clip through the Grapheme.js library, not a loop over root"
fi

section "lazy loader cancel"
# Quickshell deletes a running LazyLoader incubator without clearing it, and Qt can then resume a freed parent (11-06 core dump)
if ! grep -qE 'Loader\.loading[[:space:]]*=[[:space:]]*false' shell.qml \
    && grep -qF 'if (_plLoader.loading) _plLoader.active = true' shell.qml; then
  ok "lazy loader" "a popup load in flight is finished and dropped, never cancelled mid-incubation"
else
  fail "shell.qml must not set a LazyLoader's loading to false; finish the load with active = true, then drop it"
fi

section "icon fallbacks"
# an icon's first decode is Loading for a frame or two: a fallback shown for "not Ready" flashes in before the icon
if fallback_hits="$(grep -rnE 'visible:[^/]*status[[:space:]]*!==?[[:space:]]*Image\.Ready' --include='*.qml' \
    services modules config shell.qml </dev/null)"; then
  fail "show an icon's fallback for Image.Null or Image.Error, not while it loads: $fallback_hits"
else
  ok "icon fallbacks" "no letter or glyph stands in for an icon that is still loading"
fi

section "reference watch"
# Qt watches a map property that JS keeps in a variable, and can free that watch inside a grouped update (11-06 cores)
mapfile -t ref_files < <(find services modules config -name '*.qml'; printf '%s\n' shell.qml)
# a whole map handed to a function or held by a var property is kept the same way; JSON.stringify's copy is the safe read
ref_hits="$({
  grep -nE '(const|let|var)[[:space:]]+[A-Za-z_$][A-Za-z0-9_$]*[[:space:]]*=.*\.(metadata|hints|lastIpcObject)[[:space:]]*(\?\?[[:space:]]*\{\}|:[[:space:]]*null)?[[:space:]]*$' \
    "${ref_files[@]}"
  grep -nE '[(,][[:space:]]*[A-Za-z_$][A-Za-z0-9_$?.]*\.(metadata|hints|lastIpcObject)[[:space:]]*[,)]' "${ref_files[@]}" \
    | grep -vE 'JSON\.stringify\([A-Za-z0-9_$?.]*\.(metadata|hints|lastIpcObject)\)'
  grep -nE 'property[[:space:]]+var[[:space:]]+[A-Za-z_$][A-Za-z0-9_$]*[[:space:]]*:[^/]*\.(metadata|hints|lastIpcObject)[[:space:]]*$' \
    "${ref_files[@]}"
} </dev/null)"
if [ -n "$ref_hits" ]; then
  fail "read metadata, hints and lastIpcObject in one expression or copy them, never keep the map: $ref_hits"
else
  ok "reference watch" "Quickshell's map properties are never kept as a live reference in JS"
fi

section "installer environment defaults"
# the allocator default must yield to any value the user set, an empty one included: `-`, never `:-`
if grep -qF 'export MALLOC_CONF="${MALLOC_CONF-narenas:1' scripts/silere \
    && ! grep -qF '${MALLOC_CONF:-' scripts/silere \
    && grep -qF 'unset QSG_TRANSIENT_IMAGES' scripts/silere \
    && ! grep -qE 'QSG_TRANSIENT_IMAGES[[:space:]]*=' scripts/silere scripts/install.sh \
    && grep -qF 'exec "$shell_bin" --no-duplicate "${detail[@]}" -p "$ROOT/shell.qml"' scripts/silere \
    && grep -qF 'LAUNCH_CMD="exec $ROOT_EXEC/scripts/silere\" run --startup"' scripts/install.sh \
    && grep -qF 'set -- run "$@"' scripts/silere \
    && [ "$(grep -Fc 'ln -s "/usr/share/$_pkgname/scripts/silere"' packaging/aur/PKGBUILD)" -eq 2 ]; then
  ok "launcher" "shared exec path sets a yielding allocator default, clears transient images and refuses duplicates"
else
  fail "source, compositor, and packaged launchers must share silere run"
fi

section "terminal detection"
# `[ -r /dev/tty ]` only stats the device node — it succeeds in a session with no
# controlling terminal, where the following read fails with ENXIO and leaves the
# reply unset, so `set -u` aborts with a cryptic error instead of the intended
# "needs a terminal" message. Open the device to test it.
tty_readability_tests="$(grep -nE '^[^#]*\[[[:space:]]+-r[[:space:]]+/dev/tty[[:space:]]+\]' "${script_files[@]}" || true)"
if [ -n "$tty_readability_tests" ]; then
  fail "test /dev/tty by opening it ({ : </dev/tty; } 2>/dev/null), not with -r:"
  printf '%s\n' "$tty_readability_tests"
else
  ok "tty" "terminal checks open /dev/tty instead of stat-ing it"
fi

section "workflow lint"
# A workflow file with a bad key or a broken reusable-workflow reference never
# reaches the CI run it configures, so nothing inside CI can report it.
if ! compgen -G '.github/workflows/*.yml' >/dev/null; then
  skip "actions" "no workflow files in this tree"
elif ! command -v actionlint >/dev/null 2>&1; then
  structural_skip "actions" "actionlint not installed; workflow lint skipped"
elif actionlint .github/workflows/*.yml; then
  ok "actions" "actionlint found no workflow errors"
else
  fail "actionlint reported workflow errors"
fi

section "quickshell version floor"
# The floor is a promise made in three places at once. scripts/lib/qml-modules.sh owns the
# number and check.sh compares it against the installed runtime; this keeps the prose honest.
floor_prose_missing=""
for doc in README.md docs/install.md; do
  [ -f "$doc" ] || continue
  # prose wraps, so match against the text with its line breaks folded into spaces
  doc_text="$(tr -s '[:space:]' ' ' < "$doc")"
  if ! grep -qF "Quickshell $SILERE_MIN_QUICKSHELL or newer" <<<"$doc_text" \
      || ! grep -qF "at least Qt $SILERE_MIN_QT" <<<"$doc_text"; then
    floor_prose_missing="$floor_prose_missing $doc"
  fi
done
if [ -n "$floor_prose_missing" ]; then
  fail "these must state \"Quickshell $SILERE_MIN_QUICKSHELL or newer\" and \"at least Qt $SILERE_MIN_QT\":$floor_prose_missing"
else
  ok "qs floor" "docs state the $SILERE_MIN_QUICKSHELL and Qt $SILERE_MIN_QT minimums from qml-modules.sh"
fi

section "aur metadata"
aur_dir="packaging/aur"
if [ ! -f "$aur_dir/PKGBUILD" ] || [ ! -f "$aur_dir/.SRCINFO" ]; then
  fail "AUR packaging must include PKGBUILD and .SRCINFO"
elif ! grep -qF "depends=('quickshell>=$SILERE_MIN_QUICKSHELL'" "$aur_dir/PKGBUILD" \
    || ! grep -qF "$(printf '\tdepends = quickshell>=%s' "$SILERE_MIN_QUICKSHELL")" "$aur_dir/.SRCINFO"; then
  fail "AUR package must enforce the documented Quickshell $SILERE_MIN_QUICKSHELL minimum"
elif command -v makepkg >/dev/null 2>&1; then
  aur_srcinfo="$(mktemp "${TMPDIR:-/tmp}/silere-srcinfo.XXXXXX")"
  aur_check_ok=0
  if [ "$(id -u)" -eq 0 ]; then
    if command -v runuser >/dev/null 2>&1; then
      # nobody must reach and write the build dir (/tmp, not TMPDIR) and read the .install file too
      aur_srcdir="$(mktemp -d /tmp/silere-aur-src.XXXXXX)"
      cp -- "$aur_dir"/* "$aur_srcdir/"
      chown -R nobody "$aur_srcdir"
      (cd "$aur_srcdir" && runuser -u nobody -- env HOME=/tmp \
        makepkg --printsrcinfo -p PKGBUILD) >"$aur_srcinfo" 2>/dev/null \
        && aur_check_ok=1
    fi
  else
    (cd "$aur_dir" && makepkg --printsrcinfo -p PKGBUILD) >"$aur_srcinfo" 2>/dev/null \
      && aur_check_ok=1
  fi
  if [ "$aur_check_ok" -ne 1 ] || [ ! -s "$aur_srcinfo" ]; then
    structural_skip "AUR" "makepkg could not verify .SRCINFO"
  elif [ "$(cat "$aur_srcinfo")" = "$(cat "$aur_dir/.SRCINFO")" ]; then
    ok "AUR" ".SRCINFO matches PKGBUILD"
  else
    fail "packaging/aur/.SRCINFO is stale; regenerate it with makepkg --printsrcinfo"
  fi
  rm -f "$aur_srcinfo"
  [ -z "${aur_srcdir:-}" ] || { rm -rf -- "$aur_srcdir"; aur_srcdir=""; }
else
  structural_skip "AUR" "makepkg unavailable; .SRCINFO cannot be verified"
fi

# PKGBUILD and .SRCINFO can agree while both predate the latest release.
if [ -f "$aur_dir/PKGBUILD" ] && command -v git >/dev/null 2>&1 \
    && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  aur_release_tag="$(git tag --merged HEAD --list 'v[0-9]*' --sort=-v:refname 2>/dev/null | head -n 1)"
  if [ -n "$aur_release_tag" ]; then
    aur_pkgver="$(sed -n 's/^pkgver=//p' "$aur_dir/PKGBUILD" | head -n 1)"
    aur_base_version="${aur_pkgver%%.r*}"
    aur_release_version="${aur_release_tag#v}"
    aur_oldest="$(printf '%s\n%s\n' "$aur_base_version" "$aur_release_version" | sort -V | head -n 1)"
    if [ "$aur_oldest" = "$aur_release_version" ]; then
      ok "AUR" "pkgver covers $aur_release_tag"
    else
      fail "AUR pkgver $aur_pkgver predates $aur_release_tag"
    fi
  fi
fi

section "rpm metadata"
rpm_spec="packaging/rpm/silere-shell.spec"
if grep -qxE "Requires:[[:space:]]+quickshell >= ${SILERE_MIN_QUICKSHELL//./\\.}" "$rpm_spec" 2>/dev/null \
    && grep -qF 'packaging/rpm/silere-shell.spec' .copr/Makefile 2>/dev/null; then
  ok "RPM" "the spec requires Quickshell $SILERE_MIN_QUICKSHELL and .copr/Makefile builds it"
else
  fail "the RPM spec must require the documented Quickshell $SILERE_MIN_QUICKSHELL minimum and be built by .copr/Makefile"
fi

section "packaged payload"
# The package ships a curated subset, so every drift here is invisible in a checkout and
# only breaks users who installed from the AUR. Both directions have already bitten:
# package() once copied all of scripts/, shipping ~193 KB of linters and probes plus an
# uninstall.sh that would tear down a pacman-owned install, and the assets/ trim that
# followed nearly dropped the one file the packaged installer reads.
# The Nix package copies the same list in its installPhase and the RPM in its %install, so each body gets the same checks.
for pkg_file in "$aur_dir/PKGBUILD" nix/package.nix "$rpm_spec"; do
  if [ ! -f "$pkg_file" ]; then
    skip "package" "no $pkg_file to check"
  else
    # comments in the copy step name the very files these checks look for, so scan the code only
    case "$pkg_file" in
      *.nix) pkg_body="$(awk "/installPhase = ''/ { inside = 1 } inside { print } inside && /^  '';/ { exit }" "$pkg_file" \
        | sed 's/#.*//')" ;;
      *.spec) pkg_body="$(awk '/^%install/ { inside = 1; next } /^%files/ { inside = 0 } inside' "$pkg_file" \
        | sed 's/#.*//')" ;;
      *) pkg_body="$(awk '/^package\(\)/ { inside = 1 } inside' "$pkg_file" | sed 's/#.*//')" ;;
    esac

    # only the invocation form counts: the shell also names repair.sh in guidance strings,
    # and a mentioned script is not a script the packaged shell has to be able to run
    payload_missing=""
    while IFS= read -r invoked; do
      [ -n "$invoked" ] || continue
      printf '%s\n' "$pkg_body" | grep -qF "scripts/$invoked" \
        || payload_missing="$payload_missing $invoked"
    done <<< "$(grep -rhoE 'shellDir \+ "/scripts/[A-Za-z0-9._-]+"' \
      --include='*.qml' modules services config shell.qml 2>/dev/null \
      | sed 's|.*/scripts/||; s|"$||' | sort -u)"

    # allowlist, not a denylist of known dev tools: a new dev script only this check
    # doesn't yet know the name of must still fail, not pass silently
    allowed_scripts="install.sh update.sh repair.sh reset.sh try.sh doctor.sh doctor-json.sh session.sh display-brightness.sh keyboard-brightness.sh battery-limit.sh iwd.sh service.sh silere bluetooth-unblock.sh silere-update.service silere-update.timer silere-shell.service lib completions"
    payload_extra=""
    while IFS= read -r ref; do
      [ -n "$ref" ] || continue
      case " $allowed_scripts " in
        *" $ref "*) ;;
        *) payload_extra="$payload_extra $ref" ;;
      esac
    done <<< "$(printf '%s\n' "$pkg_body" | grep -oE 'scripts/[A-Za-z0-9._-]+' \
      | sed 's|^scripts/||' | sort -u)"
    # the wholesale copy that shipped all of the above in the first place
    printf '%s\n' "$pkg_body" | grep -qE '(^|[^A-Za-z0-9._/-])scripts([^A-Za-z0-9._/-]|$)' \
      && payload_extra="$payload_extra scripts/(whole directory)"

    # scripts/lib is copied wholesale by name, so its own tracked contents are the allowlist:
    # anything landing there ships, which is why the probe harness lives in dev/ instead
    lib_extra="$(git ls-files scripts/lib | sed 's|^scripts/lib/||' \
      | grep -vxE 'xdg\.sh|qml-modules\.sh|ui\.sh|unit\.sh|completions\.sh|instances\.sh|network\.sh|crash\.sh|compositor\.sh')"
    [ -n "$lib_extra" ] && payload_extra="$payload_extra scripts/lib/{$(printf '%s' "$lib_extra" | tr '\n' ',')}"

    # the packaged installer still reads this one out of the pruned assets/ tree
    payload_asset=""
    if grep -qF 'assets/matugen-theme.json' scripts/install.sh \
      && ! printf '%s\n' "$pkg_body" | grep -qF 'assets/matugen-theme.json'; then
      payload_asset="assets/matugen-theme.json"
    fi

    if [ -z "$pkg_body" ]; then
      fail "$pkg_file: its copy step was not found"
    elif [ -n "$payload_missing" ]; then
      fail "the shell runs these scripts but $pkg_file does not ship them:$payload_missing"
    elif [ -n "$payload_extra" ]; then
      fail "$pkg_file ships developer tooling:$payload_extra"
    elif [ -n "$payload_asset" ]; then
      fail "$pkg_file must ship $payload_asset; the packaged installer reads it"
    else
      ok "package" "$pkg_file ships every script the shell runs and no developer tooling"
    fi
  fi
done

section "qmldir integrity"
missing=""
while IFS= read -r qd; do
  dir="$(dirname "$qd")"
  while read -r f; do
    [ -f "$dir/$f" ] && continue
    missing="$missing $dir/$f"
  done < <(awk 'NF>=2 && $NF ~ /\.qml$/ {print $NF}' "$qd")
done < <(find . -path './.*' -prune -o -name qmldir -print)
if [ -n "$missing" ]; then
  fail "qmldir references missing files:"
  for m in $missing; do printf '  %s\n' "$m"; done
else
  ok "qmldir" "all referenced files exist"
fi


# The other direction, which only fails at runtime as "X is not a type": a component
# that exists but is not packaged. Tracked files only — Matugen's legacy generated
# theme still sits untracked in config/ on upgraded checkouts.
packaged=" $(find . -path './.*' -prune -o -name qmldir -exec awk '
  FNR == 1 { dir = FILENAME; sub(/^\.\//, "", dir); sub(/qmldir$/, "", dir) } $NF ~ /\.qml$/ { printf "%s%s ", dir, $NF }' {} +)"
unpackaged=""
while IFS= read -r f; do
  # the index still lists a file deleted in the worktree, and a component that is gone
  # cannot fail to resolve; the qmldir-references-missing-files check above owns that case
  [ -f "$f" ] || continue
  # a probe is run by its path, from a copy
  case "$f" in dev/logic/*) continue ;; dev/*/*) ;; dev/*) continue ;; */*) ;; *) continue ;; esac
  case "$packaged" in *" $f "*) ;; *) unpackaged="$unpackaged $f" ;; esac
done < <(git ls-files '*.qml' 2>/dev/null)
if [ -n "$unpackaged" ]; then
  fail "these components are not packaged in their qmldir, so they resolve only at runtime:"
  for m in $unpackaged; do printf '  %s\n' "$m"; done
else
  ok "qmldir" "every tracked component is packaged"
fi

# qmlcachegen resolves an internal type from anywhere, so a cross-module use of one
# type-checks clean and fails only when the surface loads, as "X is not a type"
leaked=""
while IFS= read -r qd; do
  dir="$(dirname "$qd")"
  while read -r name; do
    [ -n "$name" ] || continue
    while IFS= read -r user; do
      [ -n "$user" ] || continue
      # a path string naming the file is not a use of the type
      grep -E "\\b$name\\b" "$user" | grep -qvE "$name\\.qml" || continue
      leaked="$leaked $name:$user"
    done < <(grep -rlE "\\b$name\\b" --include='*.qml' . 2>/dev/null \
      | grep -vE '^\./\.' \
      | grep -vE "^$dir/[^/]*\\.qml$" || true)
  done < <(awk '$1 == "internal" { print $2 }' "$qd")
done < <(find . -path './.*' -prune -o -name qmldir -print)
if [ -n "$leaked" ]; then
  fail "internal types are used outside their own module, which only fails at runtime:"
  for l in $leaked; do printf '  %s\n' "$l"; done
else
  ok "qmldir" "internal types stay inside their module"
fi

section "menu module boundaries"
menu_root_public="$(awk 'NF && $1 !~ /^#/ && $1 != "internal" {print $1}' modules/menu/qmldir)"
settings_public="$(awk 'NF && $1 !~ /^#/ && $1 != "internal" {print $1}' modules/menu/settings/qmldir)"
stray_settings="$(find modules/menu -maxdepth 1 -type f \
  \( -name 'Settings*Section.qml' -o -name 'SettingsPage.qml' \
     -o -name 'DraggableWidgetList.qml' \) -print)"
back_imports="$(grep -RInE --include='*.qml' \
  '^import[[:space:]]+"\.\."[[:space:]]*$|^import[[:space:]]+"\.\./settings"' \
  modules/menu/controls modules/menu/settings || true)"
if [ "$menu_root_public" != "MenuWindow"$'\n'"SettingsWindow" ]; then
  fail "modules/menu must expose only MenuWindow and SettingsWindow; found: $menu_root_public"
elif [ "$settings_public" != "SettingsPage" ]; then
  fail "modules/menu/settings must expose only SettingsPage; found: $settings_public"
elif [ -n "$stray_settings" ]; then
  fail "settings implementation files belong in modules/menu/settings:"
  printf '%s\n' "$stray_settings"
elif [ -n "$back_imports" ]; then
  fail "controls/settings must not import app-level menu code:"
  printf '%s\n' "$back_imports"
else
  ok "menu modules" "root → settings → controls dependency stays one-way"
fi

section "settings schema coverage"
settings="services/ShellSettings.qml"
if [ -f "$settings" ]; then
    # public (non-underscore) mutable properties — these must all be in the schema
    declared=$(grep -v 'readonly' "$settings" \
               | grep -oE 'property (bool|int|real|string) +[a-zA-Z][a-zA-Z0-9]*' \
               | awk '{print $NF}' | sort)
    schema=$(grep -oE '\{ k: "[^"]*"' "$settings" | grep -oE '"[^"]*"$' | tr -d '"' | sort)
    missing=$(comm -23 <(echo "$declared") <(echo "$schema"))
    extra=$(comm -13 <(echo "$declared") <(echo "$schema"))
    if [ -n "$missing" ]; then
        fail "ShellSettings properties missing from schema:"
        echo "$missing" | while read -r m; do printf '  %s\n' "$m"; done
    fi
    if [ -n "$extra" ]; then
        fail "ShellSettings schema keys without properties:"
        echo "$extra" | while read -r m; do printf '  %s\n' "$m"; done
    fi
    if [ -z "$missing" ] && [ -z "$extra" ]; then
        ok "settings" "properties match the schema"
    else
        :
    fi
else
    skip "settings" "ShellSettings.qml not found"
fi

section "slider range coverage"
# A slider narrower than its schema entry hides part of the range from the UI;
# a wider one lets the row show values the setting clamps straight back off.
# Bounds are compared as sets, because the strength row drives two different keys
# off one slider and swaps its own max between their two schema maxima. Matching
# only the first key seen would skip that row entirely, which is the one row
# where the bounds are written out by hand twice and can drift apart.
mapfile -t slider_files < <(find modules -name '*.qml' | sort)
slider_drift=$(awk '
function braces(s, c,   n, i) {
    n = 0
    for (i = 1; i <= length(s); i++) if (substr(s, i, 1) == c) n++
    return n
}
function canon(v) { return sprintf("%.6g", v + 0) }
# numeric literals of one field, cut at the statement separator so a trailing
# step: on the same line is not read as part of the bound
function bounds(line, name, out,   seg, v) {
    if (!match(line, name ": *")) return
    seg = substr(line, RSTART + RLENGTH)
    if (index(seg, ";") > 0) seg = substr(seg, 1, index(seg, ";") - 1)
    gsub(/[A-Za-z_][A-Za-z0-9_.]*/, " ", seg)
    while (match(seg, /-?[0-9]+(\.[0-9]+)?/)) {
        v = substr(seg, RSTART, RLENGTH)
        out[canon(v)] = 1
        seg = substr(seg, RSTART + RLENGTH)
    }
}
function join(set,   k, s) {
    for (k in set) s = s == "" ? k : s "/" k
    return s == "" ? "-" : s
}
function mismatch(rowset, schemaset,   k) {
    for (k in rowset)    if (!(k in schemaset)) return 1
    for (k in schemaset) if (!(k in rowset))    return 1
    return 0
}
FILENAME ~ /ShellSettings\.qml$/ {
    if (!match($0, /k: "[A-Za-z0-9_]+"/)) next
    key = substr($0, RSTART + 4, RLENGTH - 5)
    if (!match($0, /min: *[-0-9.]+/)) next
    lo = substr($0, RSTART + 4, RLENGTH - 4) + 0
    if (!match($0, /max: *[-0-9.]+/)) next
    smin[key] = lo
    smax[key] = substr($0, RSTART + 4, RLENGTH - 4) + 0
    next
}
!inrow && /SliderRow[ \t]*\{/ {
    inrow = 1; depth = 1; hardware = 0
    delete keys; delete rmin; delete rmax
    next
}
inrow {
    if ($0 ~ /interactionKey:|paint:/) hardware = 1
    depth += braces($0, "{") - braces($0, "}")
    if (match($0, /key: *"[A-Za-z0-9_]+"/)) {
        k = substr($0, RSTART + 6, RLENGTH - 7)
        if (k in smin) keys[k] = 1
    }
    line = $0
    while (match(line, /ShellSettings\.[A-Za-z0-9_]+/)) {
        k = substr(line, RSTART + 14, RLENGTH - 14)
        if (k in smin) keys[k] = 1
        line = substr(line, RSTART + RLENGTH)
    }
    bounds($0, "min", rmin)
    bounds($0, "max", rmax)
    if (depth > 0) next
    inrow = 0
    n = 0
    for (k in rmin) n++
    for (k in rmax) n++
    if (n == 0) next
    nk = 0
    for (k in keys) { nk++; wmin[canon(smin[k])] = 1; wmax[canon(smax[k])] = 1 }
    if (nk == 0) {
        # hardware sliders have their own bounds and identify the device they write; one that mixes a colour paints its rail
        if (hardware) next
        printf "  row with hand-written bounds %s..%s matches no schema key (%s)\n",
            join(rmin), join(rmax), FILENAME
    } else if (mismatch(rmin, wmin) || mismatch(rmax, wmax)) {
        printf "  %s: row %s..%s, schema %s..%s (%s)\n",
            join(keys), join(rmin), join(rmax), join(wmin), join(wmax), FILENAME
    }
    delete wmin; delete wmax
}
' services/ShellSettings.qml "${slider_files[@]}")
if [ -n "$slider_drift" ]; then
    fail "slider ranges do not match their settings schema:"
    printf '%s\n' "$slider_drift"
else
    ok "settings" "slider ranges match the schema"
fi

section "slider default grid"
# A slider snaps to min + k * step, so a default between two steps can never be dragged back to.
slider_grid=$(awk '
function braces(s, c,   n, i) {
    n = 0
    for (i = 1; i <= length(s); i++) if (substr(s, i, 1) == c) n++
    return n
}
function literal(line, name,   seg) {
    if (!match(line, "(^|[ \t;{])" name ": *-?[0-9]+(\\.[0-9]+)? *(;|$)")) return ""
    seg = substr(line, RSTART, RLENGTH)
    sub(".*" name ": *", "", seg)
    sub(/ *;?$/, "", seg)
    return seg
}
FILENAME ~ /ShellSettings\.qml$/ {
    if (match($0, /^ *property +(real|int) +[A-Za-z0-9_]+: *-?[0-9]+(\.[0-9]+)? *$/)) {
        line = $0
        sub(/^ *property +(real|int) +/, "", line)
        name = line; sub(/:.*/, "", name)
        sub(/^[^:]*: */, "", line)
        def[name] = line + 0
        next
    }
    if (!match($0, /k: "[A-Za-z0-9_]+"/)) next
    key = substr($0, RSTART + 4, RLENGTH - 5)
    if (!match($0, /min: *[-0-9.]+/)) next
    smin[key] = substr($0, RSTART + 4, RLENGTH - 4) + 0
    sint[key] = ($0 ~ /t: "int"/)
    next
}
!inrow && /SliderRow[ \t]*\{/ {
    inrow = 1; depth = 1; rstep = ""; rmin = ""
    delete keys
    next
}
inrow {
    depth += braces($0, "{") - braces($0, "}")
    if (match($0, /key: *"[A-Za-z0-9_]+"/)) keys[substr($0, RSTART + 6, RLENGTH - 7)] = 1
    line = $0
    while (match(line, /ShellSettings\.[A-Za-z0-9_]+/)) {
        keys[substr(line, RSTART + 14, RLENGTH - 14)] = 1
        line = substr(line, RSTART + RLENGTH)
    }
    v = literal($0, "step"); if (v != "") rstep = v + 0
    v = literal($0, "min");  if (v != "") rmin = v + 0
    if (depth > 0) next
    inrow = 0
    for (k in keys) {
        if (!(k in smin) || !(k in def)) continue
        step = rstep != "" ? rstep : (sint[k] ? 1 : 0.05)
        lo = rmin != "" ? rmin : smin[k]
        r = (def[k] - lo) / step
        if (r - int(r + 0.5) > 1e-6 || int(r + 0.5) - r > 1e-6)
            printf "  %s: default %s is not on %s + k * %s (%s)\n", k, def[k], lo, step, FILENAME
    }
}
' services/ShellSettings.qml "${slider_files[@]}")
if [ -n "$slider_grid" ]; then
    fail "slider defaults a slider can never return to:"
    printf '%s\n' "$slider_grid"
else
    ok "settings" "every slider default sits on its step grid"
fi

section "glow strength travel"
# The slider-vs-schema check above compares two declared numbers, so it cannot see a
# range the renderer clamps away. Every glow layer is Math.min(cap, coef * glowStrength),
# so the last cap/coef is where the underline stops changing; a schema max above that
# is slider travel that renders identically. glowStrength sat at 2.0 against 1.75 once.
glow_sat="$(grep -oE 'Math\.min\(([0-9.]+),[[:space:]]*([0-9.]+) \* ShellSettings\.glowStrength\)' \
  modules/bar/BarUnderline.qml \
  | sed -E 's/Math\.min\(([0-9.]+),[[:space:]]*([0-9.]+).*/\1 \2/' \
  | awk 'NF == 2 && $2 > 0 { r = $1 / $2; if (r > m) m = r } END { if (m) printf "%.4f\n", m }')"
glow_max="$(grep -oE '\{ k: "glowStrength".*max: [0-9.]+' services/ShellSettings.qml \
  | grep -oE 'max: [0-9.]+' | awk '{print $2}')"
if [ -z "$glow_sat" ] || [ -z "$glow_max" ]; then
  fail "cannot read the glow strength clamps or its schema max"
elif awk -v a="$glow_max" -v b="$glow_sat" 'BEGIN { exit !(a > b + 0.0001) }'; then
  fail "glowStrength max $glow_max exceeds the last layer clamp $glow_sat; the travel above it renders identically"
else
  ok "glow travel" "glowStrength max $glow_max stops at the last layer clamp $glow_sat"
fi

section "bar radius travel"
# Same class as the glow check above: every surface that takes barRadius clamps it to half
# its own thickness, so the setting stops doing anything at half the largest Thickness
# preset. A schema max above that is slider travel that renders identically.
radius_cap="$(awk '/key: "barHeight"/{take=1} take{print; if ($0 ~ /\]/) exit}' \
  modules/menu/settings/SettingsSurfaceSection.qml \
  | grep -oE 'value: [0-9]+' | awk '{ if ($2 > m) m = $2 } END { if (m) print m / 2 }')"
radius_max="$(grep -oE '\{ k: "barRadius".*max: [0-9]+' services/ShellSettings.qml \
  | grep -oE 'max: [0-9]+' | awk '{print $2}')"
if [ -z "$radius_cap" ] || [ -z "$radius_max" ]; then
  fail "cannot read the bar thickness presets or the barRadius schema max"
elif awk -v a="$radius_max" -v b="$radius_cap" 'BEGIN { exit !(a > b) }'; then
  fail "barRadius max $radius_max exceeds half the tallest bar $radius_cap; the travel above it renders identically"
else
  ok "radius travel" "barRadius max $radius_max stops at half the tallest bar $radius_cap"
fi

section "bar widget layout API"
# barWidgetMeta is the widget catalog (keys, defaults, labels) and _widgetComponents
# is the bar's runtime view of it. A widget is incomplete if the two drift.
widget_meta_block="$(awk '/barWidgetMeta:[[:space:]]*\(\{/{take=1; next} \
  take && /^[[:space:]]*\}\)/{exit} take{print}' services/ShellSettings.qml)"
widget_meta="$(printf '%s\n' "$widget_meta_block" \
  | sed -nE 's/^[[:space:]]*([A-Za-z][A-Za-z0-9]*):.*/\1/p' | sort)"
# a missing or misspelled zone quietly falls back to the right end of the bar
widget_unzoned="$(printf '%s\n' "$widget_meta_block" \
  | grep -E '^[[:space:]]*[A-Za-z][A-Za-z0-9]*:' \
  | grep -vE 'zone: "(left|center|right)"' \
  | sed -nE 's/^[[:space:]]*([A-Za-z][A-Za-z0-9]*):.*/\1/p' | tr '\n' ' ' || true)"
widget_components="$(awk '/_widgetComponents:[[:space:]]*\(\{/{take=1; next} \
  take && /^[[:space:]]*\}\)/{exit} take{print}' modules/bar/BarContent.qml \
  | grep -oE '[A-Za-z][A-Za-z0-9]*[[:space:]]*:' | tr -d ': ' | sort)"
# a renamed toggle leaves the row bound to a key the schema no longer has, which reads
# as a widget that cannot be hidden rather than as an error
widget_orphan=""
widget_unattributed=""
while IFS= read -r wsetting; do
  [ -n "$wsetting" ] || continue
  grep -qE "\{ k: \"$wsetting\"," services/ShellSettings.qml \
    || widget_orphan="$widget_orphan $wsetting"
  grep -E "\{ k: \"$wsetting\"," services/ShellSettings.qml \
    | grep -qE 'sec: "[^"]*widgets' \
    || widget_unattributed="$widget_unattributed $wsetting"
done <<< "$(printf '%s\n' "$widget_meta_block" \
  | sed -nE 's/.*setting: "([A-Za-z][A-Za-z0-9]*)".*/\1/p')"
if [ -z "$widget_meta" ] || [ "$widget_meta" != "$widget_components" ]; then
    fail "barWidgetMeta and _widgetComponents must be nonempty and name the same widgets"
    printf 'meta:\n%s\ncomponents:\n%s\n' "$widget_meta" "$widget_components"
elif [ -n "$widget_unzoned" ]; then
    fail "bar widget metadata needs zone: \"left\", \"center\" or \"right\": $widget_unzoned"
elif [ -n "$widget_orphan" ]; then
    fail "bar widget metadata names settings the schema does not have:$widget_orphan"
elif [ -n "$widget_unattributed" ]; then
    fail "bar widget settings must attribute changes to the widgets page:$widget_unattributed"
else
    ok "bar widgets" "catalog and components agree"
fi

# The three persisted order strings form one logical layout. Let ShellSettings
# validate and update them together so arranger/bar callers cannot drift.
direct_layout_writes="$(grep -RInE --include='*.qml' \
  'ShellSettings\.barWidgetOrder(Left|Center|Right)[[:space:]]*=' \
  shell.qml modules config || true)"
if [ -n "$direct_layout_writes" ]; then
    fail "bar widget order must be changed through ShellSettings layout methods:"
    printf '%s\n' "$direct_layout_writes"
else
    ok "bar layout" "writes stay behind the settings API"
fi

section "config storage boundary"
private_config_access="$(grep -RInE --include='*.qml' \
  'ShellSettings\._(configDir|configDirReady|ensureConfigDir)' \
  shell.qml modules services config || true)"
if [ -n "$private_config_access" ]; then
    fail "config consumers must use ConfigStore instead of ShellSettings internals:"
    printf '%s\n' "$private_config_access"
else
    ok "config store" "paths and directory readiness have one owner"
fi

if grep -qF 'root._pendingForDir || _debounce.running || _retry.running' config/PersistedFile.qml \
    && grep -qF 'ConfigStore.ensureDirectory(true)' config/PersistedFile.qml \
    && grep -qF 'mkdir -m 0700 -p -- \"$1\" || exit 2' services/ConfigStore.qml \
    && grep -qF 'chmod 0700 -- \"$1\" || exit 3' services/ConfigStore.qml; then
    ok "config recovery" "waiting writes and failed directory setup stay failed until repaired"
else
    fail "config writes must track directory waits, recheck failures, and preserve setup exit status"
fi

# Choice-chip sizing is exercised by the responsive layout fixture in probe-fit:
# measured labels determine wrapping instead of a fixed, font-scaled width cap.

if grep -qF 'function onScanRevisionChanged() { root._syncSourceBackend() }' services/Updates.qml; then
    ok "update backend" "package checks follow coherent optional-tool rescans"
else
    fail "Updates must resynchronise its package backend after optional-tool rescans"
fi

update_discard_line="$(grep -nF 'if (root._discardResult)' services/Updates.qml | head -n1 | cut -d: -f1)"
update_timeout_line="$(grep -nF 'if (_proc.timedOut) return' services/Updates.qml | head -n1 | cut -d: -f1)"
if [ -n "$update_discard_line" ] && [ -n "$update_timeout_line" ] \
    && [ "$update_discard_line" -lt "$update_timeout_line" ]; then
    ok "update cancellation" "backend replacement wins over a timed-out old result"
else
    fail "Updates must consume backend discard requests before returning from timed-out results"
fi

aur_empty_guards="$(grep -Fc ' -ne 1 ]' services/Updates.qml || true)"
if grep -qF '|| root._discardResult) return' services/Updates.qml \
    && grep -qF 'root._discardResult = true' services/Updates.qml \
    && grep -qF 'aurrc=$?' services/Updates.qml \
    && [ "$aur_empty_guards" -ge 2 ]; then
    ok "update stability" "canceled checks stay stale and AUR helper failures preserve the last result"
else
    fail "Updates must gate canceled restarts and distinguish empty AUR results from helper failures"
fi

if grep -qF 'ERROR_FLAG="$CACHE_DIR/update-error"' scripts/update.sh \
    && grep -qF '_record_update_error "$1"' scripts/update.sh \
    && grep -qF 'systemctl --user --no-block restart silere-shell.service' scripts/update.sh \
    && grep -qF '_silere_unit_runs_checkout "$ROOT"' scripts/update.sh \
    && grep -qF '"$root/scripts/silere"' scripts/lib/unit.sh \
    && grep -qF 'root._reloadOperationState()' services/ShellUpdate.qml \
    && grep -qF 'id: _error' services/ShellUpdate.qml; then
    ok "shell updater" "timer failures persist and operation exits reload authoritative state"
else
    fail "the shell updater must persist unattended failures, avoid blocking its own restart, and reload state after exits"
fi

if grep -qF '_detectProc._generation = root._detectGeneration' services/CpuTemp.qml \
    && grep -qF '!root._detectionIsCurrent(_detectProc._generation)' services/CpuTemp.qml; then
    ok "temperature probe" "canceled sensor discovery results are generation-guarded"
else
    fail "CpuTemp must reject sensor-discovery results from canceled generations"
fi

section "installer optional tools"
# Every binary SystemTools probes lights up one feature, and the installer's optional
# tools table is where a user finds out which one they are missing. hyprctl is the
# exception: it ships with Hyprland, which the compositor section already requires.
# match the table, not the whole file: fc-list drifted out of the table while the
# font check still named it, so a plain file-wide grep passes on the broken tree.
# Strip the quoted label and description; the bare words left are the binaries.
# a row may be gated to the systems its tools exist on, as the AUR helpers are to the pacman family
optdep_tools="$(grep -E '^(\[ [^]]* \] \|\| )?_optdep(_any)? ' scripts/install.sh \
    | sed -E 's/^\[ [^]]* \] \|\| //; s/^_optdep(_any)? //; s/"[^"]*"//g' | tr -s ' ' '\n' | sed '/^$/d' | sort -u)"
unlisted_tools=""
while read -r _tool; do
    [ -z "$_tool" ] && continue
    # matugen is a named dependency, hyprctl ships with the required compositor, and silere is this shell's own
    # command, which the installer offers on its own
    case "$_tool" in matugen|hyprctl|silere) continue ;; esac
    printf '%s\n' "$optdep_tools" | grep -qxF -- "$_tool" \
        || unlisted_tools="$unlisted_tools $_tool"
done < <(grep -oE '_tools\.[a-z0-9]+|_tools\["[a-z0-9-]+"\]' services/SystemTools.qml \
    | sed -E 's/_tools\.//; s/_tools\["//; s/"\]//' | sort -u)
if [ -n "$unlisted_tools" ]; then
    fail "installer never mentions optional tools SystemTools probes:$unlisted_tools"
else
    ok "installer" "every probed optional tool is named in install.sh"
fi

# `install.sh --check` execs the doctor, so the doctor is the only report a user
# sees after the install and has to cover the same table. Read the doctor's own
# check calls and command guards, not the whole file: a name left in a comment
# would otherwise pass for a check that is no longer made.
doctor_tools="$({
    grep -oE '(optional_tool|optional_any|required_tool) .*' scripts/doctor.sh \
        | sed -E 's/^(optional_tool|optional_any|required_tool) //; s/"[^"]*"//g'
    grep -oE 'command -v [a-z0-9-]+' scripts/doctor.sh | sed 's/command -v //'
} | tr -s ' ' '\n' | sed '/^$/d' | sort -u)"
undoctored_tools=""
while read -r _tool; do
    [ -z "$_tool" ] && continue
    # procps and coreutils ship on every system Silere runs on; a doctor line for
    # them reports nothing a user can act on
    case "$_tool" in pgrep|pkill|timeout) continue ;; esac
    printf '%s\n' "$doctor_tools" | grep -qxF -- "$_tool" \
        || undoctored_tools="$undoctored_tools $_tool"
done < <(printf '%s\n' "$optdep_tools")
if [ -n "$undoctored_tools" ]; then
    fail "silere doctor never checks optional tools install.sh names:$undoctored_tools"
else
    ok "doctor" "every optional tool the installer names is checked by the doctor"
fi

# a tool the doctor or the installer reports missing goes into the install suggestion only through
# _silere_package_for; systemd's own tools have no package to name on a system without it
doctor_unnamed=""
while read -r _tool; do
    [ -z "$_tool" ] && continue
    case "$_tool" in busctl|systemctl|loginctl|paru|yay) continue ;; esac
    bash -c '. "$1"; _silere_package_for pacman "$2" >/dev/null' bash \
        scripts/lib/ui.sh "$_tool" || doctor_unnamed="$doctor_unnamed $_tool"
done < <({
    grep -oE '^ *(else )?(optional_tool|required_tool) [a-z0-9-]+' scripts/doctor.sh | awk '{print $NF}'
    grep -oE '^ *(else |\|\| )?optional_any "[^"]*" "[^"]*" [a-z0-9-]+' scripts/doctor.sh | awk '{print $NF}'
    grep -oE '_remember_package [a-z0-9-]+' scripts/doctor.sh | awk '{print $2}'
} | sort -u)
if [ -n "$doctor_unnamed" ]; then
    fail "silere doctor reports these missing with no Arch package to suggest:$doctor_unnamed"
else
    ok "doctor" "every tool the doctor reports missing has an Arch package in its install suggestions"
fi

xdg_path_bypass="$(grep -RInE --include='*.qml' \
  'Quickshell\.env\("(XDG_(CONFIG|CACHE|STATE)_HOME|XDG_RUNTIME_DIR)"\)' \
  shell.qml modules services config \
  | grep -v '^services/XdgPaths.qml:' || true)"
if [ -n "$xdg_path_bypass" ]; then
    fail "QML consumers must resolve XDG homes through XdgPaths:"
    printf '%s\n' "$xdg_path_bypass"
else
    ok "XDG paths" "all shipped QML uses the shared absolute-path resolver"
fi

section "portable disk usage"
# -P keeps each filesystem on one line, which dfRows relies on; the parse itself is pinned by the probe, not by its text
if grep -qF '"df", "-Pk"' services/SysInfo.qml && grep -qF '"df", "-Pk"' services/SystemAlerts.qml; then
    ok "disk probe" "both disk readers ask df for its POSIX layout"
else
    fail "SysInfo and SystemAlerts must run df -Pk: without -P a long device name wraps its row"
fi

section "widget theme tokens"
# A literal colour in a widget cannot follow the palette. config/ owns the literal
# definitions; everything under modules/ consumes a token.
widget_hex="$(grep -RInE --include='*.qml' \
  '"#[0-9A-Fa-f]{3}([0-9A-Fa-f]{3}|[0-9A-Fa-f]{5})?"' modules || true)"
if [ -n "$widget_hex" ]; then
  fail "widget colours must come from Theme tokens:"
  printf '%s\n' "$widget_hex"
else
  ok "theme tokens" "widgets carry no literal hex colours"
fi

section "solid structural surfaces"
# Structural lines, progress fills, and readability scrims are intentionally
# uniform. Gradients remain available to data visualisations and opt-in glows.
solid_surface_files=(
  modules/bar/Bar.qml
  modules/common/BarDivider.qml
  modules/menu/controls/RowDividers.qml
  modules/common/ListEdgeLines.qml
  modules/bar/widgets/MediaWidget.qml
  modules/bar/widgets/OsdBarWidget.qml
  modules/osd/OsdWindow.qml
  modules/notifications/NotificationCard.qml
  modules/menu/HomePage.qml
)
for surface_file in "${solid_surface_files[@]}"; do
  [ -f "$surface_file" ] || fail "required structural surface is missing: $surface_file"
done
surface_gradients="$(grep -nHE 'Gradient|GradientStop|create(Linear|Radial)Gradient' \
  "${solid_surface_files[@]}" || true)"
if [ -n "$surface_gradients" ]; then
    fail "structural surfaces must use uniform fills:"
    printf '%s\n' "$surface_gradients"
else
    ok "solid fills" "structural surfaces contain no gradients"
fi

section "settings navigation coverage"
settings_nav="services/SettingsTree.js"
settings_page="modules/menu/settings/SettingsPage.qml"
if [ -f "$settings_nav" ] && [ -f "$settings_page" ]; then
    nav_sections=$(grep -oE 'section: "[^"]+"' "$settings_nav" \
                   | sed -E 's/.*"([^"]+)"/\1/' | sort -u)
    mapped_sections=$(sed -n '/readonly property var _sectionComponents: ({/,/^[[:space:]]*})/p' "$settings_page" \
                      | grep -oE '[a-zA-Z][a-zA-Z0-9]*:' | tr -d ':' \
                      | grep -v '^sectionComponents$' | sort -u)
    missing=$(comm -23 <(printf '%s\n' "$nav_sections") <(printf '%s\n' "$mapped_sections"))
    extra=$(comm -13 <(printf '%s\n' "$nav_sections") <(printf '%s\n' "$mapped_sections"))
    if [ -n "$missing" ]; then
        fail "settings navigation entries without detail components:"
        while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$missing"
    fi
    if [ -n "$extra" ]; then
        fail "settings detail components missing from navigation:"
        while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$extra"
    fi
    if [ -z "$missing" ] && [ -z "$extra" ]; then
        ok "navigation" "entries match detail components"
    fi
else
    skip "navigation" "settings navigation files not found"
fi

section "settings section attribution"
shell_settings="services/ShellSettings.qml"
if [ -f "$shell_settings" ] && [ -f "$settings_nav" ]; then
    attr_nav=$(grep -oE 'section: "[^"]+"' "$settings_nav" \
               | sed -E 's/.*"([^"]+)"/\1/' | sort -u)
    schema_block=$(sed -n '/readonly property var schema: \[/,/^[[:space:]]*\]/p' "$shell_settings")
    schema_keys=$(printf '%s\n' "$schema_block" | grep -cE '\{ k: "')
    schema_secs=$(printf '%s\n' "$schema_block" | grep -cE 'sec: "')
    if [ "$schema_keys" -ne "$schema_secs" ]; then
        fail "settings schema entries missing a sec: attribution ($schema_secs of $schema_keys):"
        printf '%s\n' "$schema_block" | grep -E '\{ k: "' | grep -v 'sec: "' \
            | sed -E 's/^[[:space:]]*/  /'
    else
        used_secs=$(printf '%s\n' "$schema_block" | grep -oE 'sec: "[^"]*"' \
                    | sed -E 's/.*"([^"]*)"/\1/' | tr ',' '\n' \
                    | grep -vx '-' | grep -v '^$' | sort -u)
        unknown=$(comm -23 <(printf '%s\n' "$used_secs") <(printf '%s\n' "$attr_nav"))
        if [ -n "$unknown" ]; then
            fail "settings schema attributed to unknown pages:"
            while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$unknown"
        else
            ok "attribution" "$schema_keys schema keys map to known settings pages"
        fi
    fi

    # a key can name a real page and still miss the page it is edited on
    own_bad=""
    own_seen=0
    for sec_file in modules/menu/settings/Settings*Section.qml; do
        [ -f "$sec_file" ] || continue
        own_page=$(basename "$sec_file" .qml)
        own_page=${own_page#Settings}
        own_page=${own_page%Section}
        own_page=$(printf '%s' "$own_page" | tr 'A-Z' 'a-z')
        # a section folded into another page is edited there; SettingsTree's former names say where
        own_now=$(sed -n '/^var _formerNames = {/,/^}/p' "$settings_nav" | grep -oE "\b$own_page: \"[a-z]+\"" | sed -E 's/.*"([^"]+)"/\1/')
        own_page=${own_now:-$own_page}
        own_keys=$( { grep -oE 'key: "[a-zA-Z0-9_]+"' "$sec_file" \
                        | sed -E 's/.*"([^"]+)"/\1/'
                      grep -oE 'ShellSettings\.[a-zA-Z0-9_]+[[:space:]]*=[^=]' "$sec_file" \
                        | sed -E 's/ShellSettings\.([a-zA-Z0-9_]+).*/\1/'; } | sort -u)
        for own_key in $own_keys; do
            own_sec=$(printf '%s\n' "$schema_block" | grep -E "\{ k: \"$own_key\"," \
                      | grep -oE 'sec: "[^"]*"' | sed -E 's/.*"([^"]*)"/\1/')
            [ -z "$own_sec" ] && continue
            [ "$own_sec" = "-" ] && continue
            own_seen=$((own_seen + 1))
            case ",$own_sec," in
                *",$own_page,"*) ;;
                *) own_bad="$own_bad  $own_key edited on $own_page but attributed to $own_sec"$'\n' ;;
            esac
        done
    done
    if [ -n "$own_bad" ]; then
        fail "settings rows not attributed to the page they are edited on:"
        printf '%s' "$own_bad"
    elif [ "$own_seen" -lt 60 ]; then
        fail "settings attribution scan matched only $own_seen rows; the harvest is broken"
    else
        ok "attribution" "$own_seen rows are attributed to the page that edits them"
    fi
else
    skip "attribution" "settings schema files not found"
fi

section "theme palette coverage"
theme_tmpl="assets/matugen-theme.json"
theme_loader="config/MatugenPalette.qml"
if [ -f "$theme_tmpl" ] && [ -f "$theme_loader" ]; then
    # Palette roles have a template key. Load state and reload controls do not.
    used=$(grep -rhoE 'MatugenTheme\.[a-zA-Z_][a-zA-Z0-9_]*' --include='*.qml' --exclude-dir='.?*' . \
           | sed 's/^MatugenTheme\.//' \
           | grep -vE '^(_|(qml|usingFallback|paletteStale|loadState|palettePath|reload)$)' | sort -u)
    theme_gap=0
    for f in "$theme_tmpl" "$theme_loader"; do
        declared=$(grep -oE '^[[:space:]]+[a-zA-Z]+:[[:space:]]+"?#[0-9a-fA-F{]' "$f" \
            | sed -E 's/^[[:space:]]*([a-zA-Z]+):.*/\1/' | sort -u)
        # The generated JSON template quotes keys; include those as well.
        quoted=$(grep -oE '"[a-zA-Z]+"[[:space:]]*:' "$f" \
            | tr -d '": ' | sort -u)
        gap=$(comm -23 <(printf '%s\n' "$used") \
            <(printf '%s\n%s\n' "$declared" "$quoted" | grep -v '^$' | sort -u))
        if [ -n "$gap" ]; then
            theme_gap=1
            fail "$f is missing palette roles the shell reads:"
            while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$gap"
        fi
    done
    if [ "$theme_gap" -eq 0 ]; then
        ok "theme" "matugen template and fallback loader cover every palette role"
    fi
else
    skip "theme" "matugen template or palette loader not found"
fi

# The accent picker marks a swatch active by string-matching neutralAccent against
# the shared Theme preset list, so a default with no matching swatch opens with nothing
# selected on a fresh config.
section "accent preset coverage"
accent_section="config/Theme.qml"
accent_default="$(sed -n 's/^[[:space:]]*property string neutralAccent:[[:space:]]*"\(#[0-9a-fA-F]\{3,8\}\)".*/\1/p' services/ShellSettings.qml)"
if [ -z "$accent_default" ]; then
  fail "could not read the neutralAccent default from services/ShellSettings.qml"
elif grep -qiF "\"$accent_default\"" "$accent_section"; then
  ok "accent" "default $accent_default has a preset swatch"
else
  fail "neutralAccent default $accent_default has no shared preset in $accent_section"
fi

# With no palette written, the fallback accent is what the shell actually paints,
# so it has to be the colour a fresh install already shows.
fallback_accent="$(sed -n 's/^[[:space:]]*accent:[[:space:]]*"\(#[0-9a-fA-F]\{3,8\}\)".*/\1/p' config/MatugenPalette.qml)"
if [ -z "$fallback_accent" ]; then
  fail "could not read the fallback accent from config/MatugenPalette.qml"
elif [ "$(printf '%s' "$fallback_accent" | tr 'A-F' 'a-f')" \
     != "$(printf '%s' "$accent_default" | tr 'A-F' 'a-f')" ]; then
  fail "palette fallback accent $fallback_accent differs from the neutralAccent default $accent_default"
else
  ok "accent" "palette fallback matches the default accent"
fi

section "release note archive"
release_count=0
release_archive_failed=0
indexed_release_paths="$(sed -nE \
  's#^- \[([0-9]+\.[0-9]+\.[0-9]+)\]\((docs/releases/[^)]+)\).*#\2#p' \
  CHANGELOG.md | sort -u)"
while IFS='|' read -r version archive; do
  [ -n "$version" ] || continue
  release_count=$((release_count + 1))
  if [ ! -f "$archive" ]; then
    fail "CHANGELOG.md links missing release notes: $archive"
    release_archive_failed=1
  elif [ "$(sed -n '1p' "$archive")" != "# Silere Shell $version" ]; then
    fail "$archive has the wrong release heading"
    release_archive_failed=1
  elif ! notes="$(bash dev/release-notes.sh "$version")" || [ -z "$notes" ]; then
    fail "$archive cannot produce publishable release notes"
    release_archive_failed=1
  fi
  if [ -f "$archive" ] && ! grep -q '^\*\*Upgrading:\*\*' "$archive"; then
    fail "$archive is missing its Upgrading line"
    release_archive_failed=1
  fi
  # Benchmarks began with 0.9.0, and only a minor release takes one: a patch ships a few fixes on the minor's numbers
  if [[ "$version" == *.0 ]] && [ "$(printf '%s\n' 0.9.0 "$version" | sort -V | head -1)" = 0.9.0 ]; then
    for perf_state in cold warm; do
      if ! awk -F '|' -v wanted="$version" -v state="$perf_state" '
        {
          version = $2; mode = $5
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", version)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", mode)
          if (version == wanted && mode == state) {
            if ($6 ~ /[0-9]/ && $7 ~ /[0-9]/ && $8 ~ /[0-9]/ && $9 ~ /[0-9]/ && $10 ~ /[0-9]/) found = 1
          }
        }
        END { exit !found }
      ' docs/perf-history.md; then
        fail "docs/perf-history.md needs measured $version $perf_state data"
        release_archive_failed=1
      fi
    done
  fi
done < <(sed -nE \
  's#^- \[([0-9]+\.[0-9]+\.[0-9]+)\]\((docs/releases/[^)]+)\).*#\1|\2#p' \
  CHANGELOG.md)
# the bench step writes only the history, so the summary table was left a release behind once
for perf_state in cold warm; do
  perf_pss="$(awk -F '|' -v wanted="$manifest_version" -v state="$perf_state" '
    { v = $2; m = $5; p = $6
      gsub(/[[:space:]]/, "", v); gsub(/[[:space:]]/, "", m); gsub(/[^0-9]/, "", p)
      if (v == wanted && m == state && p != "") print p }' docs/perf-history.md </dev/null)"
  [ -n "$perf_pss" ] || continue
  if ! grep -qF "These are the $manifest_version release measurements" docs/performance.md \
      || ! grep -qF "| $perf_state | ~$perf_pss MB |" docs/performance.md; then
    fail "docs/performance.md must quote the $manifest_version $perf_state reference (~$perf_pss MB)"
  fi
done

archive_paths="$(find docs/releases -maxdepth 1 -type f -name '*.md' | sort)"
orphaned_release_paths="$(comm -13 \
  <(printf '%s\n' "$indexed_release_paths") \
  <(printf '%s\n' "$archive_paths"))"
if [ "$release_count" -eq 0 ]; then
  fail "CHANGELOG.md has no archived releases"
  release_archive_failed=1
elif [ -n "$orphaned_release_paths" ]; then
  fail "release notes missing from CHANGELOG.md: $orphaned_release_paths"
  release_archive_failed=1
fi
# Every archive but the first release ends with its compare link. Nothing else proves
# it: release-notes.sh publishes a body that is missing one just as happily.
oldest_release="$(sed -nE 's#^- \[([0-9]+\.[0-9]+\.[0-9]+)\]\(docs/releases/[^)]+\).*#\1#p' \
  CHANGELOG.md | tail -1)"
missing_compare=""
while IFS='|' read -r version archive; do
  [ -n "$version" ] || continue
  [ "$version" = "$oldest_release" ] && continue
  [ -f "$archive" ] || continue
  case "$(grep -v '^[[:space:]]*$' "$archive" | tail -1)" in
    "[Compare with "*"](http"*"/compare/v"*"...v$version)") ;;
    *) missing_compare="$missing_compare $archive" ;;
  esac
done < <(sed -nE \
  's#^- \[([0-9]+\.[0-9]+\.[0-9]+)\]\((docs/releases/[^)]+)\).*#\1|\2#p' \
  CHANGELOG.md)
if [ -n "$missing_compare" ]; then
  fail "a release archive must end with its compare link:$missing_compare"
  release_archive_failed=1
fi
if bash dev/release-notes.sh Unreleased >/dev/null 2>&1 \
    || bash dev/release-notes.sh 999.999.999 >/dev/null 2>&1; then
  fail "release notes must reject Unreleased and unknown versions"
  release_archive_failed=1
fi
# GitHub turns a release body's single newlines into line breaks: wrapped paragraphs and bullets must arrive joined
notes_fixture="$(mktemp -d)"
printf '# Silere Shell 9.9.9\n\nOne paragraph\nwrapped here.\n\n## Fixed\n\n- A bullet\n  wrapped here.\n- Another.\n' \
  > "$notes_fixture/9.9.9.md"
printf '## [Unreleased]\n' > "$notes_fixture/CHANGELOG.md"
notes_joined="$(SILERE_CHANGELOG="$notes_fixture/CHANGELOG.md" SILERE_RELEASE_DIR="$notes_fixture" \
  bash dev/release-notes.sh 9.9.9 2>/dev/null || true)"
rm -rf -- "$notes_fixture"
if [ "$notes_joined" != "$(printf 'One paragraph wrapped here.\n\n## Fixed\n\n- A bullet wrapped here.\n- Another.')" ]; then
  fail "release notes must join wrapped lines, or the release page breaks them mid-sentence"
  release_archive_failed=1
fi
[ "$release_archive_failed" -ne 0 ] \
  || ok "release notes" "$release_count indexed archives are publishable"

section "unpublished AUR package"
# releasing.md is where the package goes live; until it says so, no user-facing doc may send anyone to it
if grep -qF 'The package is not on the AUR yet' docs/releasing.md 2>/dev/null; then
  aur_refs="$(git ls-files -- README.md CONTRIBUTING.md 'docs/*.md' \
    | grep -vE '^docs/(releasing\.md|releases/)' \
    | xargs -r grep -lE 'silere-shell-git|from the AUR|the AUR package' 2>/dev/null || true)"
  if [ -n "$aur_refs" ]; then
    fail "user docs point at an AUR package that is not published:" $aur_refs
  else
    ok "AUR" "no user doc points at the unpublished package"
  fi
else
  skip "AUR" "releasing.md no longer says the package is unpublished"
fi

section "Markdown heading anchors"
mapfile -d '' markdown_files < <(find README.md CHANGELOG.md CONTRIBUTING.md SECURITY.md docs \
  -name '*.md' -print0)
duplicate_headings="$(awk '
  /^#{1,6}[[:space:]]/ {
    heading = tolower($0)
    sub(/^#{1,6}[[:space:]]+/, "", heading)
    key = FILENAME SUBSEP heading
    if (++seen[key] == 2) print FILENAME ": " heading
  }
' "${markdown_files[@]}")"
if [ -n "$duplicate_headings" ]; then
  fail "Markdown files contain duplicate heading anchors:"
  printf '%s\n' "$duplicate_headings"
else
  ok "Markdown" "heading names are unique within each file"
fi

section "high-contrast alpha coverage"
# every other Theme token re-bases onto white text under high contrast. An alpha that
# ignores _hc silently keeps its normal-mode weight there, which is how the focus ring
# ended up as the one affordance high contrast did not touch.
flat_alphas="$(grep -nE '^[[:space:]]*readonly property real [a-zA-Z]*Alpha:' config/Theme.qml \
  | grep -v '_hc' || true)"
if [ -n "$flat_alphas" ]; then
  fail "Theme alpha tokens must branch on _hc:"
  printf '%s\n' "$flat_alphas"
else
  ok "contrast" "every Theme alpha token participates in high contrast"
fi

section "capability reporting coverage"
# diagnostics must use the same availability as the delivery service
if ! grep -qF 'SystemAlerts.canAlert' modules/menu/settings/SettingsMaintenanceSection.qml; then
  fail "health card must report the alert service's availability"
else
  ok "health" "alert-delivery capabilities are reported when missing"
fi

section "shared spacing derivation"
# two independent formulas over one setting drift apart: the tray gap grew wider than the
# widget gap it sits inside, at both ends of the range, while each formula was fine alone
if grep -qE 'spacing:.*ShellSettings\.barSpacing' modules/bar/widgets/TrayWidget.qml; then
  fail "tray spacing must derive from Metrics.widgetGapFor, not re-derive from barSpacing"
elif ! grep -qF 'Metrics.widgetGapFor' modules/bar/widgets/TrayWidget.qml; then
  fail "tray spacing must derive from Metrics.widgetGapFor"
else
  ok "spacing" "tray gap derives from the shared widget gap"
fi

section "process timeout derivation"
# A Timer gated on a Process's own running flag is a hand-rolled BoundedProcess: it has
# to reset its flag, stop itself on exit and kill the process by hand, and three copies
# had drifted into three different shapes.
hand_rolled="$(grep -rln 'running: _[A-Za-z0-9_]*\.running' --include='*.qml' services || true)"
if [ -n "$hand_rolled" ]; then
  fail "process timeouts belong to BoundedProcess.timeoutMs, not a Timer on Process.running:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$hand_rolled"
else
  ok "process" "every process timeout derives from BoundedProcess"
fi

section "unbounded process opt-out"
# A killed process exits nonzero, and every one-shot handler already reads that as failure,
# so a plain Process is only right for something meant to outlive the call that starts it.
# Anchoring on Process at the line start is what keeps BoundedProcess from matching here.
unbounded=""
while IFS= read -r qml; do
  case "$qml" in */BoundedProcess.qml|*/SupervisedProcess.qml) continue ;; esac
  hit="$(awk -v F="$qml" '
    marked { id = $0; sub(/^[ \t]*id:[ \t]*/, "", id); marked = 0
             if (id != "_sunsetProc" && id != "_recorder") printf "%s:%d %s\n", F, NR - 1, id }
    /^[ \t]*Process[ \t]*\{[ \t]*$/ { marked = 1 }
  ' "$qml")"
  [ -n "$hit" ] && unbounded="$unbounded$hit"$'\n'
done < <(find services modules config -name '*.qml' 2>/dev/null | sort)
if [ -n "$unbounded" ]; then
  fail "a one-shot command needs BoundedProcess.timeoutMs; only a long-running process stays plain:"
  while IFS= read -r m; do [ -n "$m" ] && printf '  %s\n' "$m"; done <<< "$unbounded"
else
  ok "process" "only the hyprsunset daemon and the screen recorder run unbounded"
fi

section "shared scroll feel"
# ShellListView and ShellFlickable already set this. Ten consumers restated it, so the
# primitives' own value was the one thing a scroll-feel change could not reach.
scroll_restated="$(grep -rln 'boundsMovement:' --include='*.qml' modules \
  | grep -vE 'modules/common/Shell(ListView|Flickable)\.qml$' || true)"
if [ -n "$scroll_restated" ]; then
  fail "scroll bounds belong to ShellListView/ShellFlickable, not their consumers:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$scroll_restated"
else
  ok "scroll" "every list and flickable inherits one scroll feel"
fi

section "atlas textures"
# mipmap moves an image out of the texture atlas, and on Qt 6.11 that path SEGV'd the
# render thread (QSGRhiAtlasTexture::removedFromAtlas) while a tray tile was hidden.
# Load icons at their device size instead. A layer's own texture is never in the atlas.
mipmapped="$(grep -rn -E '(^|[^A-Za-z_.])mipmap:[[:space:]]*true' --include='*.qml' services modules config || true)"
if [ -n "$mipmapped" ]; then
  fail "load the image at its device size instead of mipmapping it:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$mipmapped"
else
  ok "atlas" "no image leaves the texture atlas"
fi

section "static text"
# Transforms apply to surfaces, never to text. A scaled Text node is rasterised at its
# own size and then resampled, so a hover scale softens a label for as long as the
# pointer rests on it and a fractional resting scale softens it permanently. These
# outputs already resample every buffer once on the way to a fractional scale; a second
# pass on top of that is what made button labels look wrong.
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-text-scale.py ]; then
  if text_scaled="$(python3 dev/check-text-scale.py)"; then
    ok "static text" "no visible text sits inside a scale transform"
  else
    fail "these transforms resample text; scale the surface instead:"
    printf '%s\n' "$text_scaled"
  fi
else
  structural_skip "static text" "python3 or dev/check-text-scale.py missing; text scale check skipped"
fi

if command -v python3 >/dev/null 2>&1 && [ -f dev/check-snap-centering.py ]; then
  if snap_centred="$(python3 dev/check-snap-centering.py)"; then
    ok "snap centring" "pixel-snapped items centre on device pixels, not logical ones"
  else
    fail "these pixel-snapped items round to logical pixels before PixelSnap rounds to device ones:"
    printf '%s\n' "$snap_centred"
  fi
else
  structural_skip "snap centring" "python3 or dev/check-snap-centering.py missing; centring check skipped"
fi


section "inert compositor events"
# Every Hyprland event that is not denylisted bumps the layout tick, which rebuilds the
# workspace and toplevel models. The list is load-bearing for idle CPU and its entries
# are each backed by a measurement, so losing one to a refactor is an invisible
# regression: openlayer/closelayer fire from the shell's own popups, and
# changefloatingmode fired 420 times in two hours while carrying nothing the models read.
inert_events="openlayer closelayer submap activelayout screencast changefloatingmode"
missing_inert=""
for ev in $inert_events; do
  grep -q "\"$ev\"" services/CompositorHyprland.qml || missing_inert="$missing_inert $ev"
done
if [ -n "$missing_inert" ]; then
  fail "these compositor events must stay denylisted in CompositorHyprland.qml:$missing_inert"
else
  ok "inert events" "the event denylist still covers every measured no-op"
fi

# quickshell #1268 resurrects a window closed while a client snapshot is in flight; every
# model must read toplevels through the filter that drops them, or a ghost icon stays
# the copy watcher alone takes quickshell's model itself, unfiltered: it copies ghosts too, as the eviction needs
toplevel_reads="$(grep 'Hyprland\.toplevels' services/CompositorHyprland.qml | grep -cv '^        model: Hyprland\.toplevels$' || true)"
if [ "$toplevel_reads" != "1" ] || ! grep -qE '_withoutClosed\(Hyprland\.toplevels' services/CompositorHyprland.qml; then
  fail "services/CompositorHyprland.qml must read Hyprland.toplevels only in _liveToplevels(), which drops closed windows"
else
  ok "closed windows" "toplevel models skip windows hyprland already closed"
fi

# every client reply rewrites each window's IPC map and signals its address again, so a model that
# copies the map, or reads a toplevel's address, reruns once per window: window-count-squared per reply
model_copies="$(awk '/^    readonly property var (workspaces|workspaceToplevels|toplevels|activeToplevel): \{/ { inside = 1 }
  inside && (/_ipcOf\(|lastIpcObject/ || (/\.address/ && !/\<c\.address/)) { print FILENAME ":" FNR ": " $0 }
  /^    readonly property var urgentRefs:/ && /[a-z]\.address/ { print FILENAME ":" FNR ": " $0 }
  inside && /^    \}$/ { inside = 0 }' services/CompositorHyprland.qml </dev/null)"
if [ -n "$model_copies" ]; then
  fail "the Hyprland window models must read _ipcCopies and _addr(t), never a window's IPC map or address:"
  printf '%s\n' "$model_copies"
else
  ok "window copies" "the window models share one IPC copy per window per reply"
fi

# The menu's status colours are solved for a card. The bar sits over the wallpaper, see-through,
# and has its own (barError, barWarning, barSuccess, barAccentMark), solved over a white wallpaper
# and a black one. The underline glows instead of drawing a glyph, and the tray's attention tile
# is a fill, so both keep the menu's.
bar_status="$(grep -rnE 'Theme\.(error|warning|success)\b' --include='*.qml' modules/bar modules/common/Pill.qml 2>/dev/null \
  | grep -vE '^modules/bar/BarUnderline\.qml:' || true)"
# an alert's tint reaches the in-bar OSD as a value, so it is lifted where it is drawn
osd_tint="$(grep -nE 'OsdBarState\.fillColor' modules/bar/widgets/OsdBarWidget.qml | grep -v 'Theme\.barInk(OsdBarState\.fillColor' || true)"
if [ -n "$osd_tint" ]; then
  fail "the in-bar OSD draws an alert's tint through Theme.barInk:"
  printf '%s\n' "$osd_tint"
elif [ -n "$bar_status" ]; then
  fail "bar widgets take status colours from Theme.barError, barWarning and barSuccess, not the menu's:"
  printf '%s\n' "$bar_status"
else
  ok "bar status" "bar widgets use the status colours solved for the bar"
fi

# Quickshell's Hyprland bindings do not always mirror the compositor: hyprland reports
# unfocus as an empty activewindowv2 address, quickshell's parser bails on it, and
# Hyprland.activeToplevel then keeps the last focused window forever. The Hyprland
# adapter is the only place that compensates, so a direct read from any other file
# silently gets stale focus back.
facade_leaks="$(grep -rln 'import Quickshell\.Hyprland' --include='*.qml' \
  modules config services shell.qml 2>/dev/null \
  | grep -vE '^services/CompositorHyprland(Grab|Shortcuts)?\.qml$' || true)"
# focus grabbing is an optional Quickshell plugin: declared in the adapter itself, a build
# without it would fail the whole adapter instead of only popup dismissal
inline_grab="$(grep -lE 'HyprlandFocusGrab[[:space:]]*\{' services/CompositorHyprland.qml || true)"
if [ -n "$facade_leaks" ]; then
  fail "only services/CompositorHyprland.qml and its grab and shortcuts may import Quickshell.Hyprland:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$facade_leaks"
elif [ -n "$inline_grab" ]; then
  fail "HyprlandFocusGrab belongs in services/CompositorHyprlandGrab.qml, loaded by Qt.createComponent, so a Quickshell built without it still loads the adapter"
else
  ok "compositor facade" "Quickshell.Hyprland stays behind the Hyprland adapter"
fi

# A Lua config reads every `hyprctl dispatch` argument as Lua, so the classic text fails
# there (the first Log out row sent `dispatch exit` and could never log out). HyprDispatch
# is the one place that picks the syntax, so a dispatch written anywhere else skips it.
raw_dispatch="$(grep -rnE 'hyprctl"?,? *"?dispatch' --include='*.qml' \
  modules config services shell.qml 2>/dev/null \
  | grep -v '^services/HyprDispatch\.qml:' || true)"
if [ -n "$raw_dispatch" ]; then
  fail "only services/HyprDispatch.qml may run hyprctl dispatch:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$raw_dispatch"
else
  ok "dispatch" "every Hyprland dispatch picks its syntax in HyprDispatch"
fi

section "control surface gating"
# The power profile row shipped stuck on "..." inside quick actions because PowerProfiles
# gated its reads on the menu alone. ControlSurfaces is the one place that enumerates the
# panels hosting shared rows, so a service naming two of them is that regression returning.
surface_state_singletons="MenuState QuickActionsState TrayMenuState ControlPopupState"
multi_surface_services=""
for f in services/*.qml; do
  case "$f" in
    services/ControlSurfaces.qml|services/OverlayCoordinator.qml) continue ;;
  esac
  surfaces_named=0
  for st in $surface_state_singletons; do
    if grep -qE "(^|[^A-Za-z0-9_])${st}\." "$f"; then
      surfaces_named=$((surfaces_named + 1))
    fi
  done
  if [ "$surfaces_named" -gt 1 ]; then
    multi_surface_services="$multi_surface_services $(basename "$f")"
  fi
done
if [ -n "$multi_surface_services" ]; then
  fail "these services enumerate panels instead of gating on ControlSurfaces:$multi_surface_services"
else
  ok "surfaces" "no service enumerates panel state singletons"
fi

section "menu step-back"
# README promises Escape steps back before it closes. Every tab page is a PageShell, so
# each one owes a dismissInline() and a branch in its window's Escape chain; a page missing
# either makes Escape close the whole menu over whatever the user had open.
no_step_back=""
for f in $(grep -rl '^PageShell {' --include='*.qml' modules); do
  grep -qF 'function dismissInline' "$f" || no_step_back="$no_step_back $(basename "$f")"
done
page_count="$(grep -rl '^PageShell {' --include='*.qml' modules | wc -l)"
branch_count="$(grep -h 'dismissInline()' modules/menu/{MenuWindow,SettingsWindow}.qml | wc -l || true)"
if [ -n "$no_step_back" ]; then
  fail "these menu pages have no dismissInline() for Escape to step back through:$no_step_back"
elif [ "$branch_count" -ne "$page_count" ]; then
  fail "MenuWindow and SettingsWindow call dismissInline() $branch_count time(s) for $page_count menu page(s)"
else
  ok "step back" "every menu page folds its inline state before Escape closes the menu"
fi

section "sender name fallback"
# The app rail, the clear-by-app filter and history search all resolve a nameless sender
# through identityOf. A row that spells its own fallback drifts from them, and search then
# misses the very name the row is showing.
own_fallback=""
for f in modules/menu/*.qml; do
  grep -qE 'appName[[:space:]]*\|\|[[:space:]]*"[^"]' "$f" || continue
  own_fallback="$own_fallback $(basename "$f")"
done
if [ -n "$own_fallback" ]; then
  fail "these files spell their own sender-name fallback instead of identityOf:$own_fallback"
else
  ok "sender name" "history rows resolve a nameless sender through identityOf"
fi

section "supervised give-up path"
# SupervisedProcess retries with a backoff that caps, so a command failing permanently
# respawns for as long as its gate is true. giveUpCodes is the only brake, and it was
# already found unset once on a watcher whose permanent failure was live in the tree.
ungoverned_supervised=""
for f in $(grep -rl 'SupervisedProcess {' --include='*.qml' services modules); do
  starts="$(grep -c 'SupervisedProcess {' "$f")"
  codes="$(grep -c 'giveUpCodes' "$f")"
  [ "$starts" -eq "$codes" ] || ungoverned_supervised="$ungoverned_supervised $(basename "$f")"
done
if [ -n "$ungoverned_supervised" ]; then
  fail "these supervised processes never give up on a permanent failure:$ungoverned_supervised"
else
  ok "give up" "every supervised process declares the exits it will not retry"
fi

section "monitor lifetime"
# Quickshell kills only the process it started, and a signal to qs skips even that. A
# monitor piped into a loop outlived every reload, and one left behind by a killed qs
# waits for an event that may never come.
monitor_lines="$(grep -rn 'inotifywait -m' --include='*.qml' services modules || true)"
unexeced_monitors="$(printf '%s\n' "$monitor_lines" \
  | grep -vE 'exec (\\"\$@\\" )?inotifywait -m' | sed '/^$/d' || true)"
untied_monitors=""
for f in $(printf '%s\n' "$monitor_lines" | cut -d: -f1 | sort -u); do
  grep -q -- '--pdeathsig' "$f" || untied_monitors="$untied_monitors $f"
done
if [ -n "$unexeced_monitors" ]; then
  fail "these monitors are not exec'd, so a reload leaves them running:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$unexeced_monitors"
elif [ -n "$untied_monitors" ]; then
  fail "these monitors outlive a killed shell; exec them through setpriv --pdeathsig:$untied_monitors"
else
  ok "monitor lifetime" "every long-running monitor is exec'd and ends with the shell"
fi

section "touch taps"
# a finger has no button, so a TapHandler for the right or middle one alone takes its taps too, over the left one's
touch_taps="$(git ls-files 'modules/*.qml' | xargs awk '
    FNR == 1 { open = 0 }
    /TapHandler[[:space:]]*\{/ { open = 1; line = FNR; buttons = ""; devices = 0; depth = 0 }
    open {
        if (/acceptedButtons:/) buttons = $0
        if (/acceptedDevices:/) devices = 1
        depth += gsub(/\{/, "{") - gsub(/\}/, "}")
        if (depth > 0) next
        open = 0
        if (buttons ~ /(Right|Middle)Button/ && buttons !~ /(Left|All)Button/ && !devices) print FILENAME ":" line
    }
' | grep -v ContextMenuGuard || true)"
if [ -n "$touch_taps" ]; then
  fail "a right- or middle-click TapHandler needs acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad:"
  printf '%s\n' "$touch_taps" | sed 's/^/  /'
else
  ok "touch taps" "a finger's tap never counts as a right or middle click"
fi

section "comment style"
# comments drifted back to capitalised, full-stop prose after every cleanup that nothing checked
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-comment-style.py ]; then
  if comment_drift="$(python3 dev/check-comment-style.py)"; then
    ok "comments" "lowercase openers, no closing period"
  else
    fail "comments must open lowercase and end without a period:"
    printf '%s\n' "$comment_drift"
  fi
else
  structural_skip "comments" "python3 or the comment style check is unavailable"
fi

section "settings paths"
# docs, changelog, install notes and messages name pages by their place in the Settings rail
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-settings-paths.py ]; then
  if path_drift="$(python3 dev/check-settings-paths.py)"; then
    ok "settings paths" "every Settings › group › page named outside the rail exists"
  else
    fail "a Settings path names a group or page the rail does not have:"
    printf '%s\n' "$path_drift"
  fi
else
  structural_skip "settings paths" "python3 or the settings path check is unavailable"
fi

section "settings search labels"
# search reads each schema entry's l: without building a page, so it must match the row's label
if command -v python3 >/dev/null 2>&1 && [ -f dev/check-setting-labels.py ]; then
  if label_drift="$(python3 dev/check-setting-labels.py)"; then
    ok "search labels" "every labelled settings row is searchable by the label it shows"
  else
    fail "settings search labels drifted from the rows they name:"
    printf '%s\n' "$label_drift"
  fi
else
  structural_skip "search labels" "python3 or the search label check is unavailable"
fi

section "origin right click"
# an unclaimed right press at a window's (0,0) segfaults inside Qt 6.11+, and a layer
# surface has no focus item to save it. A window with input needs the guard at its root.
unguarded_windows=""
for f in modules/*/*.qml; do
  grep -qE '^[[:space:]]*PanelWindow[[:space:]]*\{' "$f" || continue
  [ "$(basename "$f")" = ScreenDismiss.qml ] && continue
  grep -qE '^[[:space:]]*mask:[[:space:]]*Region[[:space:]]*\{\}' "$f" && continue
  grep -qF 'ContextMenuGuard {}' "$f" || unguarded_windows="$unguarded_windows $(basename "$f")"
done
if [ -n "$unguarded_windows" ]; then
  fail "windows with input need ContextMenuGuard at their root:$unguarded_windows"
else
  ok "origin right click" "every input window claims unhandled right presses"
fi

section "popup dismissal"
# Hyprland routes every click to the layer holding exclusive keyboard focus: outside a fitted
# card it lands on the card's own window, and on another monitor it arrives offset by the
# layout. Pointer handlers drop points outside their window, so an oversized MouseArea has to.
undismissable_popups=""
for f in modules/*/*.qml; do
  grep -qF 'OutsideTapGuard' "$f" && grep -qF 'WlrKeyboardFocus.Exclusive' "$f" || continue
  if [ "$(grep -cE '^[[:space:]]*PanelWindow[[:space:]]*\{' "$f")" -ge 2 ] &&
     ! grep -qE 'onPressed:.*mouse\.accepted = win\._outsideCard\(' "$f"; then
    undismissable_popups="$undismissable_popups $(basename "$f")"
  elif ! grep -qE '^[[:space:]]*anchors\.margins:[[:space:]]*-16384$' "$f"; then
    undismissable_popups="$undismissable_popups $(basename "$f")"
  fi
done
# where the compositor routes pointer events normally (niri, hyprland 0.57 without its
# popup grab), only a catcher on the other monitors sees that click, and it has to know
# every popup's screen
open_screen_binding="$(awk '/readonly property ShellScreen openPopupScreen:/{take=1} take{print} take && /: null[[:space:]]*$/{exit}' shell.qml)"
unscreened_popups=""
for popup_state in MenuState CalendarState TrayMenuState QuickActionsState ControlPopupState; do
  grep -qE "${popup_state}\.open \?" <<< "$open_screen_binding" \
    || unscreened_popups="$unscreened_popups $popup_state"
done
if [ -n "$undismissable_popups" ]; then
  fail "these popups take exclusive focus but miss an outside or other-monitor click:$undismissable_popups"
elif [ -n "$unscreened_popups" ] || ! grep -qE 'component: ScreenDismiss \{' shell.qml; then
  fail "a click on another monitor must close every popup; openPopupScreen or its ScreenDismiss misses:${unscreened_popups:- the catcher}"
else
  ok "popup dismissal" "every exclusive-focus popup closes on a click outside it, on any monitor"
fi

section "boot arming"
# A singleton is only created once something reads a member of it, so a watcher nothing
# else references never starts and its events are silently lost. The armed marker is how
# a service declares it needs that read, and shell.qml is the only place it happens.
unarmed_services=""
for f in services/*.qml; do
  grep -qE '^[[:space:]]*readonly property bool armed' "$f" || continue
  svc="$(basename "$f" .qml)"
  if ! grep -qE "(^|[^A-Za-z0-9_])${svc}\.armed" shell.qml; then
    unarmed_services="$unarmed_services $svc"
  fi
done
# an IPC target only registers once its singleton exists, so a service holding one cannot
# wait to be read; ShellSettings is exempt because every surface reads it at startup
unmarked_ipc=""
for f in services/*.qml; do
  grep -q 'IpcHandler' "$f" || continue
  [ "$f" = services/ShellSettings.qml ] && continue
  grep -qE '^[[:space:]]*readonly property bool armed' "$f" \
    || unmarked_ipc="$unmarked_ipc $(basename "$f" .qml)"
done
# a bare read of any other member arms a service this rule cannot see
stray_arming="$(grep -nE 'void[[:space:]]+[A-Z][A-Za-z0-9_]*\.[A-Za-z_]' shell.qml \
  | grep -vE 'void[[:space:]]+[A-Z][A-Za-z0-9_]*\.armed([^A-Za-z0-9_]|$)' || true)"
if [ -n "$unarmed_services" ]; then
  fail "these services declare an armed marker shell.qml never reads:$unarmed_services"
elif [ -n "$stray_arming" ]; then
  fail "shell.qml arms a service through a member other than armed:"
  printf '%s\n' "$stray_arming"
elif [ -n "$unmarked_ipc" ]; then
  fail "these services hold an IPC target but declare no armed marker:$unmarked_ipc"
else
  ok "arming" "every armed service and IPC target is read at startup"
fi

# the Keybinds page names a bind by the `silere ipc` call it runs, and offers some to bind: each must be one the shell
# answers, or a renamed call would read as a Silere action that does nothing
missing_calls=""
while read -r target fn; do
  [ -n "$target" ] || continue
  holder="$(grep -lE "target: \"$target\"" services/*.qml shell.qml 2>/dev/null | head -1)"
  if [ -z "$holder" ] || ! grep -qE "function $fn\(" "$holder"; then missing_calls="$missing_calls $target.$fn"; fi
done < <(sed -n '/^var silereCalls = {/,/^}/p' services/KeybindList.js | grep -oE '^ +"[A-Za-z]+ [A-Za-z]+"' | tr -d '"')
if [ -n "$missing_calls" ]; then
  fail "the Keybinds page names IPC calls the shell does not answer:$missing_calls"
else
  ok "keybind calls" "every Silere call the Keybinds page names is one the shell answers"
fi

# `silere menu <page>` completes Settings pages from a list in each completion; a page added or renamed in MenuState
# would complete to a word that opens Theme instead
nav_ids="$(grep -oE 'section: "[^"]+"' services/SettingsTree.js | sed -E 's/.*"([^"]+)"/\1/' | sort -u | paste -sd ' ')"
bash_pages="$(sed -n '/^_silere_pages=(/,/)$/p' scripts/completions/silere.bash | sed 's/^_silere_pages=//' | tr -d '()' \
  | tr -s ' ' '\n' | sed '/^$/d' | sort | paste -sd ' ')"
fish_pages="$(sed -n '/^set -l pages /,/[^\\]$/p' scripts/completions/silere.fish | sed 's/^set -l pages //' | tr -d '\\' \
  | tr -s ' ' '\n' | sed '/^$/d' | sort | paste -sd ' ')"
if [ -z "$nav_ids" ] || [ "$bash_pages" != "$nav_ids" ] || [ "$fish_pages" != "$nav_ids" ]; then
  fail "the completions' Settings pages differ from MenuState's ($nav_ids): bash '$bash_pages', fish '$fish_pages'"
else
  ok "completion pages" "both completions offer MenuState's Settings pages"
fi

# QuickActionsState.stateNames is the one list of quick actions; the CLI, its toggle listing, both completions, the
# Keybinds page and the docs each spell it out again, and a name dropped from one is a word that silently does nothing
qa_names="$(sed -n '/readonly property var stateNames:/,/\]/p' services/QuickActionsState.qml | grep -oE '"[A-Za-z]+"' \
  | tr -d '"')"
qa_missing=""
for qa in $qa_names; do
  kebab="$(printf '%s' "$qa" | sed -E 's/([A-Z])/-\L\1/g')"
  folded="$(printf '%s' "$qa" | tr '[:upper:]' '[:lower:]')"
  grep -qF "printf $qa ;;" scripts/silere || qa_missing="$qa_missing silere:$qa"
  grep -qF "$folded: \"$qa\"" services/KeybindList.js || qa_missing="$qa_missing KeybindList:$qa"
  for f in scripts/silere scripts/completions/silere.bash scripts/completions/silere.fish; do
    grep -qw -- "$kebab" "$f" || qa_missing="$qa_missing ${f##*/}:$kebab"
  done
  grep -qF "\`$kebab\`" docs/scripting.md || qa_missing="$qa_missing scripting.md:$kebab"
done
if [ -z "$qa_names" ] || [ -n "$qa_missing" ]; then
  fail "a quick action named in QuickActionsState.stateNames is missing from:$qa_missing"
else
  ok "quick actions" "$(printf '%s\n' "$qa_names" | wc -l) names, in the CLI, both completions, Keybinds and the docs"
fi

section "keyboard interaction"
# Focus, key activation, and its visual belong to the same shared helper.
if [ -f modules/common/KeyboardFocus.qml ] \
   && grep -q 'activeFocusOnTab' modules/common/KeyboardFocus.qml \
   && grep -q 'isAutoRepeat' modules/common/KeyboardFocus.qml; then
  ok "keyboard" "shared traversal and activation ignore held-key repeats"
else
  fail "shared keyboard focus helper or repeat guard is missing"
fi

section "spoken value names"
# A bar pill hides its reading until hover (valuesOnHover, or an expanded-only text).
# Deriving accessibleName from that same text takes the value away from everyone who
# cannot hover for it: the default bar announced a bare "Volume" with no level at all.
mapfile -t a11y_files < <(find modules -name '*.qml' | sort)
a11y_names="$(awk '
function flush() {
  if (buf ~ /\.text([^A-Za-z_0-9]|$)/ || buf ~ /(^|[^A-Za-z_0-9])expanded([^A-Za-z_0-9]|$)/)
    printf "%s:%d: %s\n", FILENAME, start, buf
  buf = ""
}
FNR == 1 && inblk { flush(); inblk = 0 }
{
  if (inblk) {
    if ($0 ~ /^[[:space:]]*[A-Za-z_][A-Za-z_0-9.]*:/ || $0 ~ /^[[:space:]]*\}/) {
      flush(); inblk = 0
    } else { buf = buf " " $0; next }
  }
  if ($0 ~ /^[[:space:]]*accessibleName:/) { inblk = 1; start = FNR; buf = $0 }
}
END { if (inblk) flush() }
' "${a11y_files[@]}" </dev/null || true)"
a11y_unnamed=""
for f in $(grep -lE 'valuesOnHover|valueShown' modules/bar/widgets/*.qml 2>/dev/null || true); do
  grep -q 'accessibleName' "$f" || a11y_unnamed="$a11y_unnamed$f"$'\n'
done
if [ -n "$(printf '%s' "$a11y_names" | grep . || true)" ]; then
  fail "an accessible name must read the value, not the text a hover reveals:"
  while IFS= read -r m; do [ -n "$m" ] && printf '  %s\n' "$m"; done <<< "$a11y_names"
elif [ -n "$(printf '%s' "$a11y_unnamed" | grep . || true)" ]; then
  fail "these widgets hide their reading until hover and never name it:"
  while IFS= read -r m; do [ -n "$m" ] && printf '  %s\n' "$m"; done <<< "$a11y_unnamed"
else
  ok "spoken names" "every hover-gated reading is named independently of its text"
fi

section "row height derivation"
# Metrics.rowHeightFor already snaps a design height to the 4px grid using the measured
# base cap height. Hand-rolled "capHeight + 12" hardcodes a base of 20; the real one is
# 16, so every copy came out 4px short of its neighbours above uiScale 1.0.
row_formulas="$(grep -rln 'capHeight + 12' --include='*.qml' --exclude-dir='.?*' . || true)"
if [ -n "$row_formulas" ]; then
  fail "row heights must come from Metrics.rowHeightFor(design), not a hand-rolled cap height:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$row_formulas"
else
  ok "row height" "every design row height derives from the shared grid"
fi
# a literal on an ActionButton freezes it while the text inside grows with uiScale
mapfile -t button_files < <(grep -rl 'ActionButton' --include='*.qml' modules || true)
button_literals="$(awk '
FNR == 1 { depth = 0; inbtn = 0 }
{
  line = $0; sub(/\/\/.*/, "", line)
  if (!inbtn && line ~ /(^|[^A-Za-z_])ActionButton[[:space:]]*\{/) { inbtn = 1; btndepth = depth }
  if (inbtn && depth == btndepth + 1 && line ~ /^[[:space:]]*(implicitHeight|height):[[:space:]]*[0-9]+[[:space:]]*$/)
    print FILENAME ":" FNR ":" $0
  n = gsub(/\{/, "{", line); m = gsub(/\}/, "}", line); depth += n - m
  if (inbtn && depth <= btndepth) inbtn = 0
}' "${button_files[@]}" </dev/null || true)"
if [ -n "$button_literals" ]; then
  fail "size an ActionButton with Metrics.rowHeightFor(design), not a literal:"
  while IFS= read -r m; do printf '  %s\n' "$m"; done <<< "$button_literals"
else
  ok "button height" "every ActionButton height stays on the shared grid"
fi

section "popup surface pixel grid"
# 4 logical px is exactly 5 output px at the 1.25 fractional scale, so a span off that grid
# puts a surface's two opposite edges on different sub-pixel phases and one outline stroke
# rasterizes heavier than its partner. Metrics.snap4* is the only way onto it. This has
# regressed three times on different surfaces, each time on a card that sizes itself from
# its content — a leaf control does not need the grid, the card carrying the outline does.
# Anchors match literally so a rename fails here rather than passing vacuously: when one of
# these bindings moves, retarget its anchor instead of deleting the entry.
grid_re='snap4|4 \* Math\.(ceil|round|floor)'
grid_bad=0
check_grid() {
  local file="$1" anchor="$2" label="$3" window="${4:-1}" hit
  if [ ! -f "$file" ]; then
    fail "popup grid: $file is gone; retarget the $label check"
    grid_bad=1
    return
  fi
  # a binding may wrap onto the next lines, so the declaration carries a window with it
  hit="$(grep -A"$window" -E "$anchor" "$file" 2>/dev/null || true)"
  if [ -z "$hit" ]; then
    fail "popup grid: nothing matches '$anchor' in $file; retarget the $label check"
    grid_bad=1
  elif ! printf '%s\n' "$hit" | grep -qE "$grid_re"; then
    fail "popup grid: $label ($file) must take its span from Metrics.snap4*"
    grid_bad=1
  fi
}
check_grid modules/menu/MenuWindow.qml 'readonly property int targetH' "menu content height" 5
check_grid modules/menu/MenuWindow.qml 'readonly property int _availablePanelH' "menu screen cap"
check_grid modules/calendar/CalendarPopup.qml '_col\.implicitHeight \+ card\.pad \* 2' "calendar card height"
check_grid modules/calendar/CalendarPopup.qml 'readonly property int  panelW' "calendar card width"
check_grid modules/common/FloatingPopupCard.qml 'target: Math\.min\(root\.heightLimit' "quick actions and dropdown card height"
check_grid modules/traymenu/TrayMenuPopup.qml '_col\.implicitHeight, card\._maxContentH' "tray menu card height"
check_grid modules/traymenu/TrayMenuPopup.qml 'readonly property real _panelH' "tray submenu flyout height"
check_grid modules/notifications/NotificationCard.qml 'height:.*contentCol\.implicitHeight' "notification card height"
check_grid modules/osd/OsdWindow.qml 'readonly property int pillW' "floating OSD pill width"
if [ "$grid_bad" -eq 0 ]; then
  ok "pixel grid" "every content-sized popup surface lands on the 4px grid"
fi

section "test side effects"
# the smoke shells share the live display: a mapped bar reserves its exclusive zone on the user's
# screen, and an unmapped one stalls under qt's elapsed-time animation driver
if grep -qF 'export SILERE_UNMAPPED_BARS=1 QSG_USE_SIMPLE_ANIMATION_DRIVER=0' dev/check.sh \
    && grep -qF 'visible: !root.unmappedBars' shell.qml; then
  ok "smoke bars" "check.sh's smoke shells build their bars unmapped"
else
  fail "check.sh's smoke shells must build their bars unmapped (SILERE_UNMAPPED_BARS) under the default animation driver"
fi
# probes load fresh temp copies, so their compiled units could only pile up in ~/.cache
if grep -qx 'export QML_DISABLE_DISK_CACHE=1' dev/probe-lib.sh; then
  ok "qml cache" "probes from temp copies leave no compiled QML behind"
else
  fail "dev/probe-lib.sh must export QML_DISABLE_DISK_CACHE=1, or every probe run leaves its compiled QML in ~/.cache/quickshell"
fi
# probes flip settings whose handlers clear caches, and an unset cache home is the live shell's
cache_leaks=""
for _probe_script in dev/test-*.sh; do
  grep -qF 'dev/probe-lib.sh' "$_probe_script" || continue
  grep -qF 'XDG_CACHE_HOME=' "$_probe_script" || cache_leaks="$cache_leaks $_probe_script"
done
if [ -z "$cache_leaks" ]; then
  ok "probe cache" "probes keep their caches out of ~/.cache"
else
  fail "these probe scripts must set XDG_CACHE_HOME, or a setting flipped in a probe clears the live shell's cache:$cache_leaks"
fi
# notification history lives in the state home, and a probe that leaves it unset writes over the user's
state_leaks=""
for _probe_script in dev/test-*.sh; do
  grep -qF 'dev/probe-lib.sh' "$_probe_script" || continue
  grep -qF 'XDG_STATE_HOME=' "$_probe_script" || state_leaks="$state_leaks $_probe_script"
done
if [ -z "$state_leaks" ]; then
  ok "probe state" "probes keep notification history out of ~/.local/state"
else
  fail "these probe scripts must set XDG_STATE_HOME, or a probe writes over the user's notification history:$state_leaks"
fi
# a test copy of this checkout matches the unit as well, and the unit probe arms both restart paths
if grep -qF '|| Quickshell.env("SILERE_SANDBOX") === "1") return' services/CompositorHyprland.qml; then
  ok "unit restarts" "sandboxed shells never restart the live one"
else
  fail "services/CompositorHyprland.qml must skip its unit probe under SILERE_SANDBOX=1, or a test shell can restart the live one"
fi
# tests run sandboxed too; only the preview's own flag lets its sound and network controls act
if grep -qE '^ +SILERE_SANDBOX=1 SILERE_PREVIEW=1 ' scripts/try.sh; then
  ok "preview flag" "the preview tells the shell it is a preview, not a test"
else
  fail "scripts/try.sh must start its shell with SILERE_PREVIEW=1 beside SILERE_SANDBOX=1, or its headset and VPN controls do nothing"
fi
# probes share the real system bus and backlight: a writer that skips the guard lets a test toggle the desk's Wi-Fi.
# A test cannot prove the guard by tripping it, since tripping it is the harm, so each writer is read for it instead.
# Bluetooth's device writers all go through _act, which is read itself
unguarded=""
for pair in services/Network.qml:toggleWifi services/Network.qml:connectWifi services/Network.qml:forgetWifi \
    services/Network.qml:disconnectWifi services/Bluetooth.qml:toggle services/Bluetooth.qml:connectDevice \
    services/Bluetooth.qml:disconnectDevice services/Bluetooth.qml:pairDevice services/Bluetooth.qml:cancelPair \
    services/Bluetooth.qml:forgetDevice services/Bluetooth.qml:_act services/PowerProfiles.qml:_apply; do
  file="${pair%%:*}"; fn="${pair#*:}"
  awk -v fn="$fn" '$0 ~ "^    function " fn "\\(" { found = 1; n = 0; if (/\{ root\._act\(/) ok = 1; next }
    found && ++n <= 2 && /SystemTools\.writesDevices/ { ok = 1 }
    END { exit !(found && ok) }' "$file" || unguarded="$unguarded $file:$fn"
done
awk '/id: _applyDebounce/ { f = 1 } f && /SystemTools\.writesDevices/ { ok = 1 } f && /_setProc\.exec/ { done = 1; exit }
  END { exit !(done && ok) }' services/Brightness.qml \
  || unguarded="$unguarded services/Brightness.qml:_applyDebounce"
if [ -n "$unguarded" ]; then
  fail "these device writers must return first while SystemTools.writesDevices is false, or a sandboxed test changes real hardware:$unguarded"
else
  ok "device writes" "sandboxed shells change no brightness, Wi-Fi, Bluetooth or power mode"
fi

section "shellcheck"
if [ -z "${beside_pid[shellcheck]:-}" ]; then
  structural_skip "shellcheck" "not installed"
elif join_beside shellcheck; then
  ok "shellcheck"
else
  fail "shellcheck reported warnings"
fi

section "portability regressions"
regressions_ok=1
for suite in portability update; do join_beside "$suite" || regressions_ok=0; done
if [ "$regressions_ok" -ne 1 ]; then
  fail "portability regression tests failed"
elif grep -q '^SKIP' "$beside/portability" "$beside/update"; then
  skip "portability" "$(sed -n 's/^SKIP: //p' "$beside/portability" "$beside/update" | head -1)"
else
  ok "portability"
fi

section "daily-driver helper fixtures"
if join_beside daily-driver; then
  ok "daily driver" "lock confirmation, DDC identity, and service ownership passed"
else
  fail "daily-driver helper fixtures failed"
fi

if [ "$status" -eq 0 ]; then
  printf '\nlint passed\n'
else
  printf '\nlint failed\n'
fi
exit "$status"
