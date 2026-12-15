# shellcheck shell=bash
# Shared by install.sh, check.sh, and CI: one module list, one import-root
# lookup, one version floor, instead of three diverging copies. Quickshell
# packages may split service plugins even when the `qs` binary exists, so check
# actual QML import paths rather than assuming one distro layout.

# The floor the README and the AUR PKGBUILD both promise. Lint keeps those two in
# step with this value; check.sh compares it against the Quickshell actually installed.
# shellcheck disable=SC2034
SILERE_MIN_QUICKSHELL="0.3.2"
# Quickshell builds on older Qt, but PerimeterProgress trims its ShapePath, which is 6.10+,
# and the menu, notification cards and confirm buttons all fail to load without it.
# shellcheck disable=SC2034
SILERE_MIN_QT="6.10"

# Reads the version out of `qs --version`, e.g. "Quickshell 0.3.2 (revision ...)".
# Prints nothing when the binary is missing or the format is one we don't know.
_silere_quickshell_version() {
    command -v qs >/dev/null 2>&1 || return 1
    # under LC_ALL=C, Qt logs a locale warning (to the journal unless stderr is a terminal); match the line, not line one
    env -u LC_ALL qs --version 2>&1 | sed -n '/^[[:space:]]*[Qq]uickshell[[:space:]]/{s/.*[Qq]uickshell[[:space:]]\+v\?\([0-9]\+\(\.[0-9]\+\)*\).*/\1/p;q;}'
}

# "<built> <running>" Qt versions when the shell at $1 logged that its Quickshell
# was built against another Qt; empty otherwise. Quickshell uses Qt's private API,
# so a build left over from before a Qt upgrade still starts but is prone to crashing.
_silere_quickshell_qt_drift() {
    command -v qs >/dev/null 2>&1 || return 1
    env -u LC_ALL qs log -p "$1" 2>/dev/null | sed -n '/built against Qt/{s/.*built against Qt \([0-9][0-9.]*\) but the system has updated to Qt \([0-9][0-9.]*\) .*/\1 \2/p;q;}'
}

# 0 when $1 is at least $2, comparing dot-separated numbers left to right.
# Pure bash rather than `sort -V`: that flag is a GNU extension, and on a host
# without it the comparison fails silently instead of erroring.
_silere_version_at_least() {
    local -a _svr_have _svr_want
    IFS=. read -r -a _svr_have <<< "$1"
    IFS=. read -r -a _svr_want <<< "$2"
    local _svr_i _svr_n=${#_svr_want[@]} _svr_h _svr_w
    [ "${#_svr_have[@]}" -gt "$_svr_n" ] && _svr_n=${#_svr_have[@]}
    for ((_svr_i = 0; _svr_i < _svr_n; _svr_i++)); do
        _svr_h="${_svr_have[_svr_i]:-0}"; _svr_w="${_svr_want[_svr_i]:-0}"
        [[ "$_svr_h" =~ ^[0-9]+$ ]] || _svr_h=0
        [[ "$_svr_w" =~ ^[0-9]+$ ]] || _svr_w=0
        ((10#$_svr_h > 10#$_svr_w)) && return 0
        ((10#$_svr_h < 10#$_svr_w)) && return 1
    done
    return 0
}

# BusyBox ships its own `timeout` applet without --kill-after; probe the flag
# directly rather than trusting the binary's name.
_silere_timeout_kill_after_ok() {
    command -v timeout >/dev/null 2>&1 || return 1
    timeout --kill-after=0 0 true >/dev/null 2>&1
}

# The array is consumed by the scripts that source this library; checking this
# file by itself cannot see those references.
# shellcheck disable=SC2034
SILERE_REQUIRED_QML_MODULES=(
    QtQuick
    QtQuick.Effects
    QtQuick.Shapes
    Quickshell
    Quickshell.Bluetooth
    Quickshell.Hyprland
    Quickshell.Io
    Quickshell.Networking
    Quickshell.Services.Mpris
    Quickshell.Services.Notifications
    Quickshell.Services.Pipewire
    Quickshell.Services.SystemTray
    Quickshell.Services.UPower
    Quickshell.Wayland
    Quickshell.Widgets
    Quickshell.WindowManager
)

# loaded by file name where installed: a Quickshell built without one loses that feature alone
# shellcheck disable=SC2034
SILERE_OPTIONAL_QML_MODULES=(
    Quickshell.Services.Polkit
)

_silere_qml_import_roots=()
# the Nix package's launcher names its Quickshell and Qt QML folders here, which no other Qt app reads
for _silere_qml_list in "${SILERE_QML_IMPORT_PATH:-}" "${QML2_IMPORT_PATH:-}" "${QML_IMPORT_PATH:-}"; do
    [ -n "$_silere_qml_list" ] || continue
    IFS=: read -r -a _silere_qml_extra_roots <<< "$_silere_qml_list"
    _silere_qml_import_roots+=("${_silere_qml_extra_roots[@]}")
done
unset _silere_qml_list _silere_qml_extra_roots
for _silere_qtpaths in qtpaths6 qtpaths; do
    if command -v "$_silere_qtpaths" >/dev/null 2>&1; then
        # a plain qtpaths can be qt 5's, whose QtQuick.Shapes would fail the qt 6 floor
        [ "$_silere_qtpaths" = qtpaths6 ] || [[ "$("$_silere_qtpaths" --query QT_VERSION 2>/dev/null)" == 6.* ]] || break
        _silere_qml_qt_root="$("$_silere_qtpaths" --query QT_INSTALL_QML 2>/dev/null || true)"
        [ -n "$_silere_qml_qt_root" ] && _silere_qml_import_roots+=("$_silere_qml_qt_root")
        unset _silere_qml_qt_root
        break
    fi
done
unset _silere_qtpaths
_silere_qml_import_roots+=(/usr/lib/qt6/qml /usr/lib64/qt6/qml /usr/local/lib/qt6/qml)
# debian hides qml under a multiarch triplet and ships qtpaths6 in a dev package
for _silere_qml_multiarch in /usr/lib/*-linux-gnu*/qt6/qml; do
    [ -d "$_silere_qml_multiarch" ] && _silere_qml_import_roots+=("$_silere_qml_multiarch")
done
unset _silere_qml_multiarch

_qml_module_available() {
    local module_path="${1//./\/}" root
    for root in "${_silere_qml_import_roots[@]}"; do
        [ -n "$root" ] || continue
        [ -r "$root/$module_path/qmldir" ] && return 0
    done
    return 1
}

# 0 when the module Qt would load exports the type, 1 when it does not, 2 when there is
# no module or no qmltypes to tell. Only the first root holding the module counts.
_qml_type_exported() { # $1 = module, $2 = type
    _qml_types_mention "$1" "\"$1/$2 "
}

# the trim group has no QML name of its own to look up, so match the type Qt registers for it
_qt_floor_met() {
    _qml_types_mention QtQuick.Shapes '"QQuickShapeTrim"'
}

_qml_types_mention() { # $1 = module, $2 = text
    local module_path="${1//./\/}" root file seen=0
    for root in "${_silere_qml_import_roots[@]}"; do
        [ -n "$root" ] && [ -r "$root/$module_path/qmldir" ] || continue
        for file in "$root/$module_path"/*.qmltypes; do
            [ -r "$file" ] || continue
            seen=1
            grep -qF "$2" "$file" && return 0
        done
        [ "$seen" -eq 1 ] && return 1
        return 2
    done
    return 2
}
