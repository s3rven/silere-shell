# shellcheck shell=bash
# Which compositor this session runs, asked in the shell's own order (services/Compositor.qml, `backend`), so a script
# never talks to one compositor while the shell talks to another: Umbriel and niri first, since one nested in Hyprland
# keeps Hyprland's name, then Hyprland, then any other Wayland compositor through the standard protocols
_silere_compositor() {
    if [ -n "${UMBRIEL_SOCKET:-}" ]; then echo umbriel
    elif [ -n "${NIRI_SOCKET:-}" ]; then echo niri
    elif [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then echo hyprland
    elif [ -n "${WAYLAND_DISPLAY:-}" ]; then echo wayland
    else echo none
    fi
}

# GNOME draws no layer-shell surfaces, so nothing of Silere can show there. Ubuntu and others put a name of their own first
_silere_gnome() {
    case ":${XDG_CURRENT_DESKTOP:-}:" in *:GNOME:*) return 0 ;; esac
    return 1
}
