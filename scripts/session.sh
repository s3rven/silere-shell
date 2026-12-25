#!/usr/bin/env bash
# Read session lock state, wait for the compositor to confirm a secure lock, or find and stop a tool of this session.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/compositor.sh"

# pgrep and pkill by name, limited to this session: a name alone also reaches the same tool in another one, such as the
# desktop a nested shell runs inside. Only a process naming another display or runtime dir is foreign, so a tool that
# names neither is still found, as a bare pkill would. Exits 0 for a match and 1 for none, like both of them
session_tools() {
    local action="$1" name="$2" pids pid entry display runtime found=1
    pids="$(pgrep -x -- "$name")" || return $?
    for pid in $pids; do
        display=
        runtime=
        { while IFS= read -r -d '' entry; do
            case "$entry" in
                WAYLAND_DISPLAY=*) display="${entry#*=}" ;;
                XDG_RUNTIME_DIR=*) runtime="${entry#*=}" ;;
            esac
        done < "/proc/$pid/environ"; } 2>/dev/null || continue
        [ -z "$display" ] || [ "$display" = "${WAYLAND_DISPLAY:-}" ] || continue
        [ -z "$runtime" ] || [ "$runtime" = "${XDG_RUNTIME_DIR:-}" ] || continue
        found=0
        [ "$action" = find ] || kill "$pid" 2>/dev/null || true
    done
    return "$found"
}

case "${1:-}" in
    tool-find) session_tools find "${2:?}"; exit $? ;;
    tool-stop) session_tools stop "${2:?}"; exit $? ;;
esac

if [ "${1:-}" = wait-locked ] && [ "$#" -gt 1 ]; then
    session_id="$2"
else
    session_id="${XDG_SESSION_ID:-self}"
    case "$session_id" in
        self|auto) session_id="$(timeout 2 loginctl show-session "$session_id" -p Id --value 2>/dev/null || true)" ;;
    esac
fi
case "$session_id" in
    ''|self|auto|-*|*[!a-zA-Z0-9_.-]*) echo 'No local login session could be identified.' >&2; exit 1 ;;
esac

locked_state() {
    timeout 2 loginctl show-session "$session_id" -p LockedHint --value 2>/dev/null
}

# Hyprland's own word on its session lock: hyprlock never sets LockedHint, nor does hypridle locking through it, so on
# Hyprland the hint alone waited out every lock and cancelled the sleep. Elsewhere this is no and the hint decides
hyprland_locked() {
    local reply
    [ "$(_silere_compositor)" = hyprland ] && command -v hyprctl >/dev/null 2>&1 || return 1
    reply="$(timeout 2 hyprctl -j locked 2>/dev/null)" || return 1
    [[ "$reply" =~ \"locked\":[[:space:]]*true ]]
}

# logind's own answer, so a swap too small or no resume device leaves Hibernate out instead of failing when pressed
logind_can() { # $1 = CanHibernate, CanSuspendThenHibernate
    local reply=""
    if command -v busctl >/dev/null 2>&1; then
        reply="$(timeout 2 busctl --system --no-pager call org.freedesktop.login1 /org/freedesktop/login1 \
            org.freedesktop.login1.Manager "$1" 2>/dev/null)" || return 1
    elif command -v dbus-send >/dev/null 2>&1; then
        reply="$(timeout 2 dbus-send --system --print-reply=literal --dest=org.freedesktop.login1 /org/freedesktop/login1 \
            "org.freedesktop.login1.Manager.$1" 2>/dev/null)" || return 1
    fi
    [[ "$reply" =~ (^|[[:space:]\"])yes(\"|[[:space:]]|$) ]]
}

# a laptop whose lid sleeps first and hibernates later wants the same of the menu's Sleep
lid_hibernates_later() {
    local reply
    command -v busctl >/dev/null 2>&1 || return 1
    reply="$(timeout 2 busctl --system --no-pager get-property org.freedesktop.login1 /org/freedesktop/login1 \
        org.freedesktop.login1.Manager HandleLidSwitch 2>/dev/null)" || return 1
    [ "$reply" = 's "suspend-then-hibernate"' ] && logind_can CanSuspendThenHibernate
}

case "${1:-status}" in
    status)
        locked="$(locked_state)" || exit 1
        case "$locked" in yes|no) ;; *) exit 1 ;; esac
        hibernate=no
        ! logind_can CanHibernate || hibernate=yes
        sleep=suspend
        ! lid_hibernates_later || sleep=suspend-then-hibernate
        printf 'session=%s\nlocked=%s\nhibernate=%s\nsleep=%s\n' "$session_id" "$locked" "$hibernate" "$sleep"
        ;;
    wait-locked)
        for ((attempt=0; attempt<100; attempt++)); do
            [ "$(locked_state || true)" != yes ] || exit 0
            ! hyprland_locked || exit 0
            sleep 0.1
        done
        echo 'The session did not confirm a secure lock; sleep was cancelled.' >&2
        exit 1
        ;;
    *) echo 'Usage: session.sh status|wait-locked [SESSION_ID]|tool-find NAME|tool-stop NAME' >&2; exit 2 ;;
esac
