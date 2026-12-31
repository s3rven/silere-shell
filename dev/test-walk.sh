#!/usr/bin/env bash
# The whole shell in a virtual KWin with dev/walk inside it, which says what each walk looks at.
# test-walk.sh [WALK:WIDTHxHEIGHT[@TYPE]...] takes only those, TYPE being the interface size
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/dev/probe-lib.sh"
trap 'exit 130' INT TERM

# side by side, each with a KWin and a bus of its own: they mostly wait
if [ "$#" -ne 1 ]; then
    [ "$#" -gt 0 ] || set -- places:1280x720 places:1920x1080@1.5 motion:1920x1080 rest:1280x720
    out="$(mktemp -d "${TMPDIR:-/tmp}/silere-walks.XXXXXX")"
    declare -A walks=()
    trap 'for pid in "${walks[@]}"; do kill "$pid" 2>/dev/null || true; done; wait; rm -rf "$out"' EXIT
    for walk in "$@"; do
        bash "$ROOT/dev/test-walk.sh" "$walk" > "$out/$walk" 2>&1 &
        walks["$walk"]=$!
    done
    status=0
    again=()
    for walk in "$@"; do
        if ! wait "${walks[$walk]}"; then
            case "$walk" in motion:*) again+=("$walk") ;; *) status=1 ;; esac
        fi
        unset "walks[$walk]"
        cat "$out/$walk"
    done
    # on a busy machine a stall can look like a jump, which a real one repeats: a second try, on its own
    for walk in "${again[@]}"; do
        echo "once more on its own: $walk"
        bash "$ROOT/dev/test-walk.sh" "$walk" || status=1
    done
    exit "$status"
fi

_probe_private_bus "$@"
_probe_require_qs
for tool in kwin_wayland python3 notify-send; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        [ "${SILERE_REQUIRE_TOOLS:-0}" = 1 ] && { echo "FAIL: $tool is not installed, so no surface was opened" >&2; exit 1; }
        echo "SKIP: $tool not installed; opening every surface needs a nested KWin" >&2
        exit 0
    fi
done
part="${1%%:*}"
size="${1#*:}"
type="${size#*@}"
[ "$type" != "$size" ] || type=1
size="${size%@*}"

own="$(mktemp -d /tmp/sw.XXXXXX)"
kwin="" shell=""
trap '_probe_stop "$shell"; _probe_stop "$kwin"; rm -rf "$own"' EXIT
mkdir -p "$own/copy" "$own/run" "$own/config/silere-shell"
chmod 0700 "$own/run"
python3 -I "$ROOT/dev/walk-copy.py" "$ROOT" "$own/copy"
# places looks at where a card ends up, so it takes the short way there
schema="$(sed -n 's/^[[:space:]]*"settingsSchema"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$ROOT/release.json")"
printf '{"__version":%s,"uiScale":%s,"reduceMotion":%s}\n' "${schema:?release.json has no settingsSchema}" "$type" \
    "$([ "$part" = places ] && echo true || echo false)" > "$own/config/silere-shell/settings.json"

unset XDG_SESSION_ID HYPRLAND_INSTANCE_SIGNATURE NIRI_SOCKET UMBRIEL_SOCKET DISPLAY WAYLAND_DISPLAY
export XDG_RUNTIME_DIR="$own/run" XDG_CONFIG_HOME="$own/config" XDG_STATE_HOME="$own/state" XDG_CACHE_HOME="$own/cache" \
    XDG_DATA_HOME="$own/data" LC_ALL=C.UTF-8 LIBGL_ALWAYS_SOFTWARE=1 QT_FORCE_STDERR_LOGGING=1 SILERE_WATCH_FILES=0
kwin_wayland --virtual --no-lockscreen --no-global-shortcuts --width "${size%x*}" --height "${size#*x}" --socket walk \
    > "$own/kwin.log" 2>&1 &
kwin=$!
for _ in $(seq 1 200); do [ -S "$XDG_RUNTIME_DIR/walk" ] && break; sleep 0.05; done
[ -S "$XDG_RUNTIME_DIR/walk" ] || { echo "FAIL: KWin did not start: $(tail -n 1 "$own/kwin.log")" >&2; exit 1; }

# without a render device, as in CI's container, KWin draws no frame: there is no motion to look at, and the shell's own
# animation clock, which only drawn frames advance, would stop every Timer with it
if _probe_wait "$own/kwin.log" "$kwin" 'requires compositing' 4 0.25; then
    if [ "$part" = motion ]; then
        echo "SKIP: walk $1: KWin has no render device, so nothing moves on its screen"
        exit 0
    fi
    export QSG_USE_SIMPLE_ANIMATION_DRIVER=0
fi

start=$SECONDS
SILERE_WALK="$part" WAYLAND_DISPLAY=walk QT_QPA_PLATFORM=wayland \
    ${SILERE_PROBE_WRAP:-} qs -p "$own/copy/shell.qml" --no-color > "$own/log" 2>&1 &
shell=$!
_probe_wait "$own/log" "$shell" 'PROBE-WALK' 480 0.25 || true

status=0
grep -q 'PROBE-WALK passed' "$own/log" || status=1
grep -q 'PROBE-WALK' "$own/log" || tail -n 30 "$own/log"
grep -o 'PROBE-FAIL.*' "$own/log" | sort -u | head -n 40 || true
errs="$(_probe_errors "$own/log")"
[ -z "$errs" ] || { printf '%s\n' "$errs"; status=1; }
[ -z "${SILERE_KEEP_LOGS:-}" ] || cp "$own/log" "$SILERE_KEEP_LOGS/walk-$part-$size.log"
[ "$status" -eq 0 ] || { echo "FAIL: walk $1, $((SECONDS - start)) s"; exit 1; }
echo "walk $1 $(grep -o 'passed [0-9]* checks' "$own/log" | tail -n 1), $((SECONDS - start)) s"
