# shellcheck shell=bash
# Which compositor this session runs, asked in the shell's own order (services/Compositor.qml, `backend`), so a script
# never talks to one compositor while the shell talks to another: niri first, since a niri nested in Hyprland keeps
# Hyprland's name, then Hyprland, then any other Wayland compositor through the standard protocols
_silere_compositor() {
    if [ -n "${NIRI_SOCKET:-}" ]; then echo niri
    elif [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then echo hyprland
    elif [ -n "${WAYLAND_DISPLAY:-}" ]; then echo wayland
    else echo none
    fi
}
