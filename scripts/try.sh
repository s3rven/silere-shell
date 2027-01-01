#!/usr/bin/env bash
# The whole shell in a window, for someone deciding whether to switch: a nested compositor on a private bus and private
# config, state, cache and runtime dirs, so the bar, notifications and settings already on this desktop are not touched.
# Closing the window removes all of it. Sound, network and Bluetooth stay real, so its controls show real things
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/xdg.sh"
source "$ROOT/scripts/lib/ui.sh"
source "$ROOT/scripts/lib/compositor.sh"

_die() {
    printf '%ssilere:%s %s\n' "$ERED" "$ER" "$*" >&2
    exit 1
}

_stop() { # $1 = pid
    [ -n "${1:-}" ] || return 0
    kill -0 "$1" 2>/dev/null || return 0
    kill "$1" 2>/dev/null || true
    local _
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$1" 2>/dev/null || return 0
        sleep 0.1
    done
    kill -KILL "$1" 2>/dev/null || true
}

_terminal() {
    local candidate
    for candidate in "${TERMINAL:-}" foot kitty alacritty ghostty wezterm konsole gnome-terminal xterm; do
        [ -n "$candidate" ] && command -v "$candidate" >/dev/null 2>&1 && { printf '%s\n' "$candidate"; return 0; }
    done
    printf 'true\n'
}

# a checkout path may hold quotes or backslashes: one shell word, and a double-quoted Lua or KDL string
_sh_word() { printf "'%s'" "${1//\'/\'\\\'\'}"; }
_quoted_text() { local s="${1//\\/\\\\}"; printf '"%s"' "${s//\"/\\\"}"; }

# the nested session types with Hyprland's default US keymap, so a password typed in the preview came out wrong:
# carry the running session's layout over (from Hyprland only; elsewhere the default stands)
_host_kb() { [ "$(_silere_compositor)" = hyprland ] && hyprctl getoption "input:$1" 2>/dev/null | sed -n 's/^str: //p' | head -n 1; }

# Lua configs arrived in 0.55 and 0.57 dropped hyprlang; a rejected config still starts, in emergency mode
_write_hyprland_config() { # $1 = scratch, $2 = terminal; prints the path
    local version major minor toggle terminal_cmd n layout variant options
    layout="$(_host_kb kb_layout || true)" variant="$(_host_kb kb_variant || true)" options="$(_host_kb kb_options || true)"
    version="$(Hyprland --version 2>/dev/null | sed -n 's/^Hyprland \([0-9][0-9]*\)\.\([0-9][0-9]*\).*/\1 \2/p' | head -n 1)"
    read -r major minor <<< "${version:-0 0}"
    toggle="qs ipc -p $(_sh_word "$ROOT/shell.qml") call menu toggle"
    terminal_cmd="$(_sh_word "$2")"
    if [ "$major" -gt 0 ] || [ "$minor" -ge 55 ]; then
        {
            printf 'hl.monitor({ output = "", mode = "1600x1000@60", position = "auto", scale = 1 })\n'
            printf 'hl.config({ misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true } })\n'
            [ -z "$layout" ] || printf 'hl.config({ input = { kb_layout = %s, kb_variant = %s, kb_options = %s } })\n' \
                "$(_quoted_text "$layout")" "$(_quoted_text "$variant")" "$(_quoted_text "$options")"
            for n in 1 2 3 4 5; do
                printf 'hl.bind("ALT + %s", hl.dsp.focus({ workspace = %s }))\n' "$n" "$n"
            done
            printf 'hl.bind("ALT + Return", hl.dsp.exec_cmd(%s))\n' "$(_quoted_text "$terminal_cmd")"
            printf 'hl.bind("ALT + Q", hl.dsp.window.close())\n'
            printf 'hl.bind("ALT + M", hl.dsp.exec_cmd(%s))\n' "$(_quoted_text "$toggle")"
        } > "$1/hyprland.lua"
        printf '%s/hyprland.lua\n' "$1"
    else
        {
            printf 'monitor = ,1600x1000@60,auto,1\n'
            printf 'misc {\n    disable_hyprland_logo = true\n    disable_splash_rendering = true\n}\n'
            [ -z "$layout" ] || printf 'input {\n    kb_layout = %s\n    kb_variant = %s\n    kb_options = %s\n}\n' "$layout" "$variant" "$options"
            for n in 1 2 3 4 5; do
                printf 'bind = ALT, %s, workspace, %s\n' "$n" "$n"
            done
            printf 'bind = ALT, Return, exec, %s\n' "$terminal_cmd"
            printf 'bind = ALT, Q, killactive\n'
            printf 'bind = ALT, M, exec, %s\n' "$toggle"
        } > "$1/hyprland.conf"
        printf '%s/hyprland.conf\n' "$1"
    fi
}

_write_niri_config() { # $1 = scratch, $2 = terminal; prints the path
    local n
    {
        printf 'hotkey-overlay { skip-at-startup; }\n'
        printf 'prefer-no-csd\n'
        printf 'binds {\n'
        for n in 1 2 3 4 5; do
            printf '    Alt+%s { focus-workspace %s; }\n' "$n" "$n"
        done
        printf '    Alt+Return { spawn %s; }\n' "$(_quoted_text "$2")"
        printf '    Alt+Q { close-window; }\n'
        printf '    Alt+M { spawn "qs" "ipc" "-p" %s "call" "menu" "toggle"; }\n' "$(_quoted_text "$ROOT/shell.qml")"
        printf '}\n'
    } > "$1/niri.kdl"
    printf '%s/niri.kdl\n' "$1"
}

# closing a nested Hyprland's window leaves it running on a fallback output with nothing to show on
_window_closed() {
    [ "$COMPOSITOR" = Hyprland ] || return 1
    local monitors line
    monitors="$(hyprctl monitors 2>/dev/null)" || return 1
    while IFS= read -r line; do
        case "$line" in
            "Monitor FALLBACK"*) ;;
            "Monitor "*) return 1 ;;
        esac
    done <<< "$monitors"
    return 0
}

# globals: the EXIT trap runs after _inner has returned, when its locals are gone, and under set -u reading one there
# failed the preview with an unbound-variable error as its window closed
child_pid="" shell_pid=""
_inner() {
    local scratch="$1" config="$2" socket="" instance
    trap '_stop "$shell_pid"; _stop "$child_pid"' EXIT
    if [ "$COMPOSITOR" = Hyprland ]; then
        AQ_BACKEND=wayland Hyprland --config "$config" > "$scratch/compositor.log" 2>&1 &
    else
        niri --config "$config" > "$scratch/compositor.log" 2>&1 &
    fi
    child_pid=$!
    local _
    for _ in $(seq 1 200); do
        socket="$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' ! -name '*-restricted' -print -quit)"
        [ -z "$socket" ] || break
        kill -0 "$child_pid" 2>/dev/null || break
        sleep 0.1
    done
    [ -n "$socket" ] || { tail -n 8 "$scratch/compositor.log" >&2; _die "$COMPOSITOR would not start in a window"; }
    export WAYLAND_DISPLAY="${socket##*/}" QT_QPA_PLATFORM=wayland
    if [ "$COMPOSITOR" = Hyprland ]; then
        for _ in $(seq 1 100); do
            for instance in "$XDG_RUNTIME_DIR"/hypr/*; do
                [ -S "$instance/.socket.sock" ] && [ -S "$instance/.socket2.sock" ] \
                    && export HYPRLAND_INSTANCE_SIGNATURE="${instance##*/}"
            done
            [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || break
            kill -0 "$child_pid" 2>/dev/null || break
            sleep 0.1
        done
        [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] \
            || { tail -n 8 "$scratch/compositor.log" >&2; _die "Hyprland did not expose its command and event sockets"; }
    else
        for _ in $(seq 1 100); do
            NIRI_SOCKET="$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'niri.*.sock' -print -quit)"
            [ -z "$NIRI_SOCKET" ] || break
            kill -0 "$child_pid" 2>/dev/null || break
            sleep 0.1
        done
        [ -n "$NIRI_SOCKET" ] \
            || { tail -n 8 "$scratch/compositor.log" >&2; _die "niri did not expose its IPC socket"; }
        export NIRI_SOCKET
    fi

    qs -p "$ROOT/shell.qml" --no-duplicate --no-color > "$scratch/shell.log" 2>&1 &
    shell_pid=$!
    local ready=0
    for _ in $(seq 1 200); do
        case "$(qs ipc -p "$ROOT/shell.qml" show 2>/dev/null || true)" in *"target menu"*) ready=1; break ;; esac
        kill -0 "$shell_pid" 2>/dev/null || break
        sleep 0.1
    done
    [ "$ready" = 1 ] || { tail -n 12 "$scratch/shell.log" >&2; _die "the shell would not start; bash $(_sh_word "$ROOT/scripts/silere") doctor shows what is missing"; }

    if command -v notify-send >/dev/null 2>&1; then
        notify-send --app-name="Silere preview" --expire-time=45000 "Have a look around" \
            "Click the active workspace for the menu, or right-click it for quick actions. Click the clock for the calendar." || true
        notify-send --app-name="Silere preview" --expire-time=45000 "This is a private preview" \
            "Your own bar, notifications and settings are not touched. Close this window to end it." || true
    fi
    printf 'Silere is running in a window. Close it, or press Ctrl+C here, to end the preview.\n'
    printf 'Inside it: Alt+1 to Alt+5 change workspace, Alt+Return opens a terminal, Alt+M opens the menu.\n'

    local shell_exited=0
    while kill -0 "$child_pid" 2>/dev/null; do
        _window_closed && return 0
        if ! kill -0 "$shell_pid" 2>/dev/null; then
            # closing the nested display can disconnect the shell before the compositor exits
            if [ "$shell_exited" = 1 ]; then
                tail -n 12 "$scratch/shell.log" >&2
                _die "the shell stopped unexpectedly"
            fi
            shell_exited=1
        fi
        sleep 1
    done
    if ! wait "$child_pid"; then
        tail -n 8 "$scratch/compositor.log" >&2
        _die "$COMPOSITOR stopped unexpectedly"
    fi
}

if [ "${SILERE_SCRIPT_LIB_ONLY:-0}" = "1" ]; then
    return 0 2>/dev/null || exit 0
fi

if [ "${1:-}" = --inner ]; then
    COMPOSITOR="$2"
    _inner "$3" "$4"
    exit 0
fi

[ "$#" -eq 0 ] || { printf 'Usage: silere try\n' >&2; exit 2; }
command -v qs >/dev/null 2>&1 || _die "Quickshell is not installed: $(_silere_quickshell_install_hint)"
# the preview window would open with no bar in it, and the reason only in a log the preview deletes
source "$ROOT/scripts/lib/qml-modules.sh"
qs_version="$(_silere_quickshell_version || true)"
[ -z "$qs_version" ] || _silere_version_at_least "$qs_version" "$SILERE_MIN_QUICKSHELL" \
    || _die "Quickshell $qs_version is older than the $SILERE_MIN_QUICKSHELL Silere needs: $(_silere_quickshell_install_hint)"
for module in "${SILERE_REQUIRED_QML_MODULES[@]}"; do
    _qml_module_available "$module" && continue
    package="$(_silere_qml_module_package "$module")" || package=""
    _die "the QML module $module is missing${package:+; install it: sudo apt install $package}"
done
_qt_floor_met || [ "$?" -ne 1 ] || _die "Qt is older than the $SILERE_MIN_QT Silere needs"
for tool in dbus-run-session setsid; do
    command -v "$tool" >/dev/null 2>&1 || _die "the preview needs $tool"
done
[ -n "${WAYLAND_DISPLAY:-}" ] || _die "run this from inside a Wayland session; the preview opens as a window"
[ -n "${XDG_RUNTIME_DIR:-}" ] || _die "XDG_RUNTIME_DIR is not set"

# the session's own compositor first: it is the one the person would run Silere on
COMPOSITOR=""
if [ "$(_silere_compositor)" = niri ] && command -v niri >/dev/null 2>&1; then COMPOSITOR=niri
elif command -v Hyprland >/dev/null 2>&1; then COMPOSITOR=Hyprland
elif command -v niri >/dev/null 2>&1; then COMPOSITOR=niri
else _die "the preview runs in a Hyprland or niri window, and neither is installed. To see Silere on this desktop instead: bash $(_sh_word "$ROOT/scripts/silere") run (Ctrl+C ends it)"
fi

if command -v fc-list >/dev/null 2>&1; then
    fonts="$(fc-list : family 2>/dev/null || true)"
    case "${fonts,,}" in
        *nerd*) ;;
        *)  font_hint="On Arch: sudo pacman -S ttf-jetbrains-mono-nerd"
            [ "$(_silere_package_family)" = pacman ] || font_hint="To download one: bash $(_sh_word "$ROOT/scripts/install.sh") --font"
            printf '%snote:%s no Nerd Font found, so icons will show as boxes. %s\n' "$YELLOW" "$R" "$font_hint" ;;
    esac
fi

case "$WAYLAND_DISPLAY" in
    /*) parent="$WAYLAND_DISPLAY" ;;
    *) parent="$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ;;
esac
real_runtime="$XDG_RUNTIME_DIR"

# leave room for Hyprland's instance signature and .socket2.sock within the Unix socket path limit
scratch="$(mktemp -d /tmp/slt.XXXXXX)"
inner_pid=""
cleanup() {
    if [ -n "$inner_pid" ]; then
        kill -TERM -- "-$inner_pid" 2>/dev/null || true
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            kill -0 -- "-$inner_pid" 2>/dev/null || break
            sleep 0.1
        done
        kill -KILL -- "-$inner_pid" 2>/dev/null || true
    fi
    rm -rf -- "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
mkdir -p "$scratch/config" "$scratch/state" "$scratch/cache" "$scratch/run"
chmod 0700 "$scratch" "$scratch/run"
# read the host keymap while its IPC environment still points to the host
terminal="$(_terminal)"
if [ "$COMPOSITOR" = Hyprland ]; then
    config="$(_write_hyprland_config "$scratch" "$terminal")"
else
    config="$(_write_niri_config "$scratch" "$terminal")"
fi
# no servicedir: a notification daemon on this desktop must not be activated on this bus and take the shell's place
cat > "$scratch/bus.conf" <<'EOF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-BUS Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
 <type>session</type><listen>unix:tmpdir=/tmp</listen><auth>EXTERNAL</auth>
 <policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy>
</busconfig>
EOF
printf 'Starting a private preview of Silere with %s.\n' "$COMPOSITOR"
# its settings are private, but PipeWire, NetworkManager and BlueZ are this computer's
printf 'Its settings are its own; its sound, network, Bluetooth, brightness and power mode controls change this computer.\n'
printf 'Apps on your desktop do not reach it: start one from its terminal (Alt+Return) to see the tray and media.\n'
printf 'Session files: %s\n' "$scratch"

# the preview's own settings dir hides the icon theme from it
icon_theme="$(_silere_icon_theme)" && export QS_ICON_THEME="$icon_theme"
# fonts and icons live in the real data dir, so that one stays; SILERE_SANDBOX keeps it from locking or suspending this desktop
env -u XDG_SESSION_ID -u HYPRLAND_INSTANCE_SIGNATURE -u NIRI_SOCKET -u UMBRIEL_SOCKET -u DISPLAY -u PIPEWIRE_REMOTE -u SILERE_GLOBAL_SHORTCUTS \
    XDG_CONFIG_HOME="$scratch/config" XDG_STATE_HOME="$scratch/state" XDG_CACHE_HOME="$scratch/cache" \
    XDG_RUNTIME_DIR="$scratch/run" PIPEWIRE_RUNTIME_DIR="$real_runtime" WAYLAND_DISPLAY="$parent" \
    SILERE_SANDBOX=1 SILERE_PREVIEW=1 SILERE_WATCH_FILES=0 QS_PIPEWIRE_IMMEDIATE_RECONNECT=1 \
    setsid dbus-run-session --config-file="$scratch/bus.conf" -- bash "$ROOT/scripts/try.sh" --inner "$COMPOSITOR" "$scratch" "$config" &
inner_pid=$!
status=0
wait "$inner_pid" || status=$?
[ "$status" = 0 ] || exit "$status"
printf 'Preview ended and its files are gone. Your Silere settings and compositor config are as they were.\n'
if [ ! -x "$(command -v silere 2>/dev/null || true)" ]; then
    printf 'To install it: bash %s\n' "$(_sh_word "$ROOT/scripts/install.sh")"
fi
