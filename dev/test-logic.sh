#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
source "$ROOT/dev/probe-lib.sh"
_probe_private_bus "$@"

_probe_require_qs

# every file in dev/logic but the shared one is a subject with a shell of its own; names given here run only those
parts=("$@")
if [ "${#parts[@]}" -eq 0 ]; then
    for file in dev/logic/*.qml; do
        case "$file" in */LogicProbe.qml) ;; *) parts+=("$(basename "$file" .qml)") ;; esac
    done
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/silere-logic.XXXXXX")"
mkdir "$scratch/project"
_probe_project "$ROOT" dev/logic "$scratch/project"
mv "$scratch"/project/logic/*.qml "$scratch/project/"
declare -A probe_pids=()
cleanup() {
    local pid
    for pid in "${probe_pids[@]}"; do _probe_stop "$pid"; done
    rm -rf "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# a clean profile at the current schema: an older number migrates, and a migration may pin a setting the probe reads as changed
schema="$(sed -n 's/^[[:space:]]*"settingsSchema"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$ROOT/release.json")"

start_part() { # part
    local own="$scratch/$1"
    [ -f "$scratch/project/$1.qml" ] || { echo "FAIL: dev/logic has no $1.qml" >&2; exit 1; }
    mkdir -p "$own/config/silere-shell"
    mkdir -m 0700 "$own/run"
    printf '{"__version":%s}\n' "${schema:?release.json has no settingsSchema}" > "$own/config/silere-shell/settings.json"
    XDG_CONFIG_HOME="$own/config" XDG_STATE_HOME="$own/config" XDG_CACHE_HOME="$own/config/cache" \
        XDG_RUNTIME_DIR="$own/run" QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen \
        ${SILERE_PROBE_WRAP:-} qs -p "$scratch/project/$1.qml" --no-color >"$scratch/$1.log" 2>&1 &
    probe_pids["$1"]=$!
}

failed=0
total=0
finish_part() { # part
    local log="$scratch/$1.log" errs passed
    _probe_stop "${probe_pids[$1]}"
    unset "probe_pids[$1]"
    passed="$(grep -oE 'PROBE-LOGIC passed [0-9]+' "$log" | tail -1 | grep -oE '[0-9]+$' || true)"
    errs="$(_probe_errors "$log")"
    if [ -n "$passed" ] && [ -z "$errs" ] && ! grep -q 'PROBE-FAIL' "$log"; then
        total=$((total + passed))
        return
    fi
    failed=1
    # one that never reached its end may have said why anywhere
    grep -q 'PROBE-LOGIC' "$log" || cat "$log" >&2
    { grep 'PROBE-FAIL' "$log" || true; } | sed 's/^.*PROBE-FAIL/  /' | sort -u | head -20 >&2
    [ -z "$errs" ] || printf '%s\n' "$errs" | sed 's/^/  /' >&2
    echo "FAIL: dev/logic/$1.qml did not pass" >&2
}
# waits for one part to be through. They sit out real expiries and animations, and check.sh runs other probes beside them
finish_one() {
    local part deadline=$((SECONDS + 90))
    while :; do
        for part in "${!probe_pids[@]}"; do
            if grep -q 'PROBE-LOGIC' "$scratch/$part.log" || ! kill -0 "${probe_pids[$part]}" 2>/dev/null \
                    || [ "$SECONDS" -ge "$deadline" ]; then
                finish_part "$part"
                return
            fi
        done
        sleep 0.25
    done
}

# three at a time, so a run beside a desktop leaves cores for it
for part in "${parts[@]}"; do
    [ "${#probe_pids[@]}" -lt 3 ] || finish_one
    start_part "$part"
done
while [ "${#probe_pids[@]}" -gt 0 ]; do finish_one; done
[ "$failed" -eq 0 ] || exit 1
echo "PROBE-LOGIC passed $total checks"
