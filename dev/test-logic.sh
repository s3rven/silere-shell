#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
source "$ROOT/dev/probe-lib.sh"
_probe_private_bus "$@"
PROBE_SOURCE="dev/probe-logic.qml"

_probe_require_qs

log="$(mktemp "${TMPDIR:-/tmp}/silere-logic.XXXXXX.log")"
cfg="$(mktemp -d "${TMPDIR:-/tmp}/silere-logic-cfg.XXXXXX")"
runtime="$(mktemp -d "${TMPDIR:-/tmp}/silere-logic-runtime.XXXXXX")"
probe_project="$(mktemp -d "${TMPDIR:-/tmp}/silere-logic-project.XXXXXX")"
chmod 0700 "$runtime"
_probe_project "$ROOT" "$PROBE_SOURCE" "$probe_project"
probe_pid=""
cleanup() {
    _probe_stop "$probe_pid"
    rm -f "$log"
    rm -rf "$cfg" "$runtime" "$probe_project"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir -p "$cfg/silere-shell"
# a clean profile at the current schema: an older number migrates, and a migration may pin a setting the probe reads as changed
schema="$(sed -n 's/^[[:space:]]*"settingsSchema"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$ROOT/release.json")"
printf '{"__version":%s}\n' "${schema:?release.json has no settingsSchema}" > "$cfg/silere-shell/settings.json"

XDG_CONFIG_HOME="$cfg" XDG_STATE_HOME="$cfg" XDG_CACHE_HOME="$cfg/cache" XDG_RUNTIME_DIR="$runtime" \
    QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen \
    ${SILERE_PROBE_WRAP:-} qs -p "$probe_project/probe-logic.qml" --no-color >"$log" 2>&1 &
probe_pid=$!

# Focus/expiry and animation checks need real settle time, including while check.sh
# runs the other probes alongside them: alone the probe takes ~38 s, so 45 s timed out under load.
_probe_wait "$log" "$probe_pid" 'PROBE-LOGIC' 300 0.25 || true

if ! grep -q 'PROBE-LOGIC passed' "$log" 2>/dev/null; then
    cat "$log" >&2
    echo "FAIL: behavioral logic probe did not pass" >&2
    exit 1
fi

failed=0
if grep -q 'PROBE-FAIL' "$log"; then
    grep 'PROBE-FAIL' "$log" | sed 's/^.*PROBE-FAIL/  /' | sort -u | head -20 >&2
    failed=1
fi
errs="$(_probe_errors "$log")"
if [ -n "$errs" ]; then
    printf '%s\n' "$errs" | sed 's/^/  /' >&2
    failed=1
fi
if [ "$failed" -ne 0 ]; then
    echo "FAIL: behavioral logic probe logged a runtime error" >&2
    exit 1
fi

grep -oE 'PROBE-LOGIC passed [0-9]+ checks' "$log" | tail -1
_probe_stop "$probe_pid"
probe_pid=""
