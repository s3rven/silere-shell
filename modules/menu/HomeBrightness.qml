import QtQuick
import "../../services"
import "controls"

// the light people look at, as a tall bar on Home: the backlight, without one the first external display, and without
// that the keyboard's. The others are in the list behind its arrow, with whatever went wrong
LevelBar {
    id: root

    readonly property bool _backlight: Brightness.controllable
    readonly property var _displays: root._backlight ? DisplayBrightness.besideBacklight(Brightness.deviceName) : DisplayBrightness.controllableDisplays
    readonly property var _display: root._backlight ? null : root._displays[0] ?? null
    readonly property string _displayKey: root._display ? root._display.key : ""
    readonly property bool _keyboard: !root._backlight && !root._display && KeyboardBrightness.ready
    readonly property int _levels: Math.max(1, KeyboardBrightness.maximum)
    readonly property string _error: (root._backlight ? Brightness.lastError : "") || KeyboardBrightness.lastError
        || (ShellSettings.ddcBrightnessEnabled ? DisplayBrightness.lastError : "")
    // a light or display that stopped answering keeps its place, or its error has nowhere to show
    readonly property bool wanted: root.interactive || root._error.length > 0

    upright: true
    interactive: root._backlight || root._display !== null || root._keyboard
    opens: Brightness.devices.length > 1 || root._error.length > 0
        || (root._backlight ? 1 : 0) + root._displays.length + (KeyboardBrightness.ready ? 1 : 0) > 1
    glyph: root._error.length > 0 ? "󰀦" : root._keyboard ? "󰌌" : Brightness.iconFor(root.value)
    accessibleName: root._display ? root._display.label + " brightness" : root._keyboard ? "Keyboard light" : "Brightness"
    wheelKey: "home:brightness:" + root.interactionKey
    interactionKey: root._backlight ? Brightness.deviceName : root._keyboard ? KeyboardBrightness.key : root._displayKey
    step: root._keyboard ? 1 / root._levels : 0.05
    // a monitor takes its time over each write
    commitOnRelease: root._display !== null
    value: root._backlight ? Brightness.pendingPercent / 100 : root._display ? DisplayBrightness.levelFor(root._displayKey) / 100
        : root._keyboard ? KeyboardBrightness.currentLevel / root._levels : 0
    valueText: !root.interactive ? "" : root._keyboard && root.shownValue <= 0 ? "Off" : Math.round(root.shownValue * 100) + "%"
    onChanged: value => {
        if (root._backlight) Brightness.setPercent(Math.round(value * 100))
        else if (root._display) DisplayBrightness.setPercent(root._displayKey, Math.max(1, Math.round(value * 100)))
        else KeyboardBrightness.setLevel(Math.round(value * root._levels))
    }
}
