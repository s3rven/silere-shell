pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// brightness keys for every display at once, as the bar's wheel moves them: brightnessctl reaches the panel only,
// and a desktop whose monitors answer over DDC had no key at all. Brightness is built on the first call
Singleton {
    id: root

    readonly property bool armed: true
    readonly property bool _any: Brightness.controllable || DisplayBrightness.hasControl
    readonly property string _none: "error: no brightness control: no backlight, and External brightness found no display"

    // the panel's level, or the first monitor's on a desktop
    function level(): string {
        if (Brightness.controllable) return String(Brightness.pendingPercent)
        const display = DisplayBrightness.controllableDisplays[0]
        return display ? String(Math.round(DisplayBrightness.levelFor(display.key))) : root._none
    }
    function step(notches: int): string {
        if (!root._any) return root._none
        Brightness.stepAll(notches)
        return root.level()
    }
    function setAll(percent: int): string {
        if (!root._any) return root._none
        if (percent < 1 || percent > 100) return "error: give a level from 1 to 100"
        Brightness.setPercent(percent)
        for (const display of DisplayBrightness.controllableDisplays) DisplayBrightness.setPercent(display.key, percent)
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
