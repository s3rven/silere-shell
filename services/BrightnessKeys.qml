pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// brightness keys for every display at once, as the bar's wheel moves them: brightnessctl reaches the panel only,
// and a desktop whose monitors answer over DDC had no key at all. Arming builds Brightness and DisplayBrightness,
// which costs nothing: the OSD builds Brightness anyway, and DisplayBrightness searches for monitors only when asked
Singleton {
    id: root

    readonly property bool armed: true
    readonly property bool _any: Brightness.controllable || DisplayBrightness.hasControl
    function _none(asked: bool): string {
        if (DisplayBrightness.available && (asked || DisplayBrightness.scanning))
            return "error: still looking for monitors over DDC/CI; try again in a moment"
        if (!ShellSettings.ddcBrightnessEnabled && Brightness.panelOff)
            return "error: the built-in display is off, and External brightness is too: Settings › System › Devices turns it on"
        if (!ShellSettings.ddcBrightnessEnabled)
            return "error: no brightness control: no backlight, and External brightness is off"
        return DisplayBrightness.supported
            ? "error: no brightness control: no backlight, and External brightness found no monitor"
            : "error: no brightness control: no backlight, and External brightness needs ddcutil"
    }

    // the panel's level, or the first monitor's on a desktop
    function level(): string {
        const asked = DisplayBrightness.requestForKeys()
        if (Brightness.controllable) return String(Brightness.pendingPercent)
        const display = DisplayBrightness.controllableDisplays[0]
        return display ? String(Math.round(DisplayBrightness.levelFor(display.key))) : root._none(asked)
    }
    function step(notches: int): string {
        const asked = DisplayBrightness.requestForKeys()
        if (!root._any) return root._none(asked)
        Brightness.stepAll(notches)
        root._showLevel()
        return root.level()
    }
    // shown for the key, not for a change: at the end of the range nothing moves, and a desktop's monitors answer a beat
    // behind, so a key looked dead until it was pressed again
    function _showLevel(): void {
        OsdBarState.forgetEcho("brightness")
        if (Brightness.controllable) {
            OsdBarState.show("brightness", Brightness.icon, Brightness.pct, Brightness.label, false)
            return
        }
        const v = Math.round(DisplayBrightness.levelFor(DisplayBrightness.controllableDisplays[0].key))
        OsdBarState.show("brightness", Brightness.iconFor(v / 100), v / 100, v + "%", false)
    }
    function setAll(percent: int): string {
        const asked = DisplayBrightness.requestForKeys()
        if (!root._any) return root._none(asked)
        if (percent < 1 || percent > 100) return "error: give a level from 1 to 100"
        Brightness.setPercent(percent)
        const backlight = Brightness.controllable ? Brightness.deviceName : ""
        for (const display of DisplayBrightness.besideBacklight(backlight)) DisplayBrightness.setPercent(display.key, percent)
        root._showLevel()
        return String(percent)
    }

    IpcHandler {
        target: "brightness"

        function up(): string { return root.step(1) }
        function down(): string { return root.step(-1) }
        function set(percent: int): string { return root.setAll(percent) }
        function status(): string { return root.level() }
    }
}
