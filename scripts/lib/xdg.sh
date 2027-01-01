# shellcheck shell=bash
# Shared by install.sh, uninstall.sh, update.sh, and check.sh: one XDG path rule

# the running shell's, inherited by a script it starts: with it set, qs refuses --all, --pid and -c
unset QS_CONFIG_PATH

# the icon theme chosen for GTK apps, for when nothing names one to Qt: it then takes each icon from whichever installed
# theme has it, near-black ones for a dark bar among them. A Qt platform theme brings its own, and so does KDE
_silere_icon_theme() {
    local name dir
    [ -z "${QS_ICON_THEME+x}" ] && [ -z "${QT_QPA_PLATFORMTHEME:-}" ] || return 1
    case ":${XDG_CURRENT_DESKTOP:-}:" in *:KDE:*) return 1 ;; esac
    command -v gsettings >/dev/null 2>&1 || return 1
    name="$(timeout 2 gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null)" || return 1
    name="${name#\'}"
    name="${name%\'}"
    case "$name" in ''|.*|*/*) return 1 ;; esac
    while IFS= read -r -d : dir; do
        [ -f "$dir/$name/index.theme" ] || continue
        printf '%s\n' "$name"
        return 0
    done <<< "${XDG_DATA_HOME:-$HOME/.local/share}/icons:$HOME/.icons:$(
        printf '%s' "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" | tr ':' '\n' | sed 's#/*$#/icons#' | tr '\n' ':'):"
    return 1
}

# how to put a folder on PATH, in the login shell's own words
_silere_path_advice() {
    case "${SHELL##*/}" in
        fish) printf 'run this, then open a new terminal: fish_add_path %s' "$1" ;;
        bash|zsh) printf "run this, then open a new terminal: echo 'export PATH=\"%s:\$PATH\"' >> ~/.%src" "$1" "${SHELL##*/}" ;;
        *) printf 'add it in your shell config' ;;
    esac
}

# a path for a hint to paste: single quotes read the same in bash, zsh and fish, where printf %q under the scripts'
# C locale writes a non-ASCII name as $'\303\251', which fish cannot read
_silere_pasteable() {
    local s="$1"
    printf "'%s'" "${s//\'/\'\\\'\'}"
}

# sudo and doas run a script as root with root's home and user services, none of which the person's session reads, and
# leave root-owned files in their checkout that their own updates then cannot replace. Root without them (CI) is fine
_silere_refuse_elevated() { # $1 = the script's name in its messages
    local from="${SUDO_USER:-${DOAS_USER:-}}"
    [ -n "$from" ] && [ "$from" != root ] && [ "$(id -u)" = 0 ] || return 0
    printf '%s: run this as %s, without sudo or doas; Silere works on your own session and never needs root\n' \
        "$1" "$from" >&2
    exit 1
}

_silere_xdg_home() {
    local configured="${1:-}" fallback="$2"
    case "$configured" in
        /*) printf '%s\n' "$configured" ;;
        *)
            case "${HOME:-}" in
                /*) printf '%s/%s\n' "$HOME" "$fallback" ;;
                *) return 1 ;;
            esac
            ;;
    esac
}
