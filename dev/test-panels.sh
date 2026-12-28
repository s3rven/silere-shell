#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
source "$ROOT/dev/probe-lib.sh"
_probe_private_bus "$@"

trap 'exit 130' INT TERM

PROBE="dev/probe-panels.qml"

_probe_require_qs

# told by its runtime folder: a shell under a user unit has no XDG_SESSION_ID, and there the popups opened on the
# desktop in use, took its keyboard and lost Hyprland's grab to whoever was working on it. So it runs again in a virtual
# KWin of its own. test-compositors.sh brings a session, and a folder, of its own
live=0
case "${XDG_RUNTIME_DIR:-}" in /run/user/*) live=1 ;; esac
if [ "$live" = 1 ] && command -v kwin_wayland >/dev/null 2>&1; then
    own="$(mktemp -d /tmp/sp.XXXXXX)"
    kwin_pid=""
    trap '_probe_stop "$kwin_pid"; rm -rf -- "$own"' EXIT
    unset XDG_SESSION_ID HYPRLAND_INSTANCE_SIGNATURE NIRI_SOCKET DISPLAY WAYLAND_DISPLAY
    mkdir -p "$own/run" && chmod 0700 "$own/run"
    export XDG_RUNTIME_DIR="$own/run" XDG_CONFIG_HOME="$own/config" XDG_STATE_HOME="$own/state" XDG_CACHE_HOME="$own/cache" \
        LIBGL_ALWAYS_SOFTWARE=1
    kwin_wayland --virtual --no-lockscreen --no-global-shortcuts --width 1280 --height 900 --socket silere-panels > "$own/kwin.log" 2>&1 &
    kwin_pid=$!
    for _ in $(seq 1 150); do [ -S "$XDG_RUNTIME_DIR/silere-panels" ] && break; sleep 0.1; done
    [ -S "$XDG_RUNTIME_DIR/silere-panels" ] || { cat "$own/kwin.log" >&2; exit 1; }
    status=0
    WAYLAND_DISPLAY=silere-panels QT_QPA_PLATFORM=wayland bash "$0" "$@" || status=$?
    exit "$status"
fi

# A PanelWindow needs a real layer-shell backend, so unlike the other probes this
# one cannot fall back to the offscreen platform plugin. Skip rather than fail:
# the same container that runs test-surfaces.sh has no compositor.
if [ -z "${WAYLAND_DISPLAY:-}" ]; then
    echo "SKIP: no Wayland display; layer-shell surfaces cannot be built" >&2
    exit 0
fi
case "$WAYLAND_DISPLAY" in
    /*) wayland_socket="$WAYLAND_DISPLAY" ;;
    *)  wayland_socket="${XDG_RUNTIME_DIR:-}/$WAYLAND_DISPLAY" ;;
esac
if [ ! -S "$wayland_socket" ]; then
    echo "SKIP: Wayland socket unavailable; layer-shell surfaces cannot be built" >&2
    exit 0
fi

# Every surface requiring a targetScreen, itself or through FittedPopupWindow, so a
# new one is covered without editing this list.
if [ "$#" -gt 0 ]; then
    list="$(printf '%s\n' "$@")"
else
    list="$(grep -rlE '^ {0,4}required property ShellScreen targetScreen|^FittedPopupWindow \{' \
        --include='*.qml' modules | sort -u)"
    list="$list
dev/probe-popup-interactions.qml"
fi
count="$(printf '%s\n' "$list" | grep -c . || true)"
if [ "$count" -eq 0 ]; then
    echo "FAIL: no panel surfaces to probe" >&2
    exit 1
fi

log="$(mktemp "${TMPDIR:-/tmp}/silere-panels.XXXXXX.log")"
probe_cfg="$(mktemp -d "${TMPDIR:-/tmp}/silere-panels-cfg.XXXXXX")"
probe_pid=""
cleanup() {
    _probe_stop "${probe_pid:-}"
    rm -f "$log"
    rm -rf "$probe_cfg"
}
trap cleanup EXIT

# An empty config dir is the default state, and it keeps the probe off the live
# settings.json — these surfaces write through the same singletons the shell does.
mkdir -p "$probe_cfg/silere-shell"

# without KWin the desktop in use has to do, but not with its backend: the popup checks would take the keyboard
if [ "$live" = 1 ]; then unset HYPRLAND_INSTANCE_SIGNATURE NIRI_SOCKET UMBRIEL_SOCKET; fi

# XDG_RUNTIME_DIR is deliberately inherited: it is where the Wayland socket lives.
# Never pkill — a name match would take down the user's shell.
XDG_CONFIG_HOME="$probe_cfg" XDG_STATE_HOME="$probe_cfg" XDG_CACHE_HOME="$probe_cfg/cache" \
    SILERE_PROBE_ROOT="$ROOT" SILERE_PROBE_LIST="$list" \
    QT_FORCE_STDERR_LOGGING=1 \
    ${SILERE_PROBE_WRAP:-} qs -p "$PROBE" --no-color >"$log" 2>&1 &
probe_pid=$!
_probe_wait "$log" "$probe_pid" 'PROBE-PANELS' 120 0.5 || true

if grep -q 'PROBE-PANELS: no screen' "$log" 2>/dev/null; then
    echo "SKIP: compositor exposed no screen to the probe" >&2
    exit 0
fi
if grep -qE 'Failed to create wl_display|Failed to connect to Wayland display' "$log" 2>/dev/null; then
    echo "SKIP: Wayland display inaccessible; layer-shell surfaces cannot be built" >&2
    exit 0
fi
if ! grep -q 'PROBE-PANELS built' "$log" 2>/dev/null; then
    cat "$log" >&2
    # the stack lives only in the report, which a helper writes just after the crash, and
    # the cleanup above takes it with the config
    for _ in $(seq 60); do
        report="$(find "$probe_cfg" -name report.txt -print -quit 2>/dev/null)"
        [ -z "$report" ] || break
        sleep 0.1
    done
    [ -z "$report" ] || sed -n '/===== Stacktrace/,$p' "$report" | head -40 >&2
    echo "FAIL: panel probe did not finish" >&2
    exit 1
fi

if [[ "$list" == *"dev/probe-popup-interactions.qml"* ]] \
    && ! grep -q 'PROBE-POPUP-INTERACTIONS checked' "$log"; then
    cat "$log" >&2
    echo "FAIL: popup interaction checks did not run" >&2
    exit 1
fi

failed=0
if grep -q 'PROBE-FAIL' "$log"; then
    grep 'PROBE-FAIL' "$log" | sed 's/^.*PROBE-FAIL/  /' >&2
    failed=1
fi
errs="$(_probe_errors "$log")"
if [ -n "$errs" ]; then
    printf '%s\n' "$errs" | sed 's/^/  /' >&2
    failed=1
fi
if [ "$failed" -ne 0 ]; then
    echo "FAIL: a layer-shell surface failed to build cleanly" >&2
    exit 1
fi

printf 'panel probe passed (%s)\n' \
    "$(grep -oE 'PROBE-PANELS built [0-9]+/[0-9]+' "$log" | tail -1 | sed 's/PROBE-PANELS built //')"
grep -oE 'PROBE-POPUP-INTERACTIONS checked [0-9]+ behaviors' "$log" || true
