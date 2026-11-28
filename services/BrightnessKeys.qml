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
    // the first call with the widget hidden starts the monitor search, which takes a few seconds; true when it did
    function _ask(): bool {
        if (DisplayBrightness.keysWanted) return false
        DisplayBrightness.keysWanted = true
        return DisplayBrightness.available
    }
    function _none(asked: bool): string {
        if (DisplayBrightness.available && (asked || DisplayBrightness.scanning))
            return "error: still looking for monitors over DDC/CI; try again in a moment"
        if (!ShellSettings.ddcBrightnessEnabled)
            return "error: no brightness control: no backlight, and External brightness is off"
        return DisplayBrightness.supported
            ? "error: no brightness control: no backlight, and External brightness found no monitor"
            : "error: no brightness control: no backlight, and External brightness needs ddcutil"
    }

    // the panel's level, or the first monitor's on a desktop
    function level(): string {
        const asked = root._ask()
        if (Brightness.controllable) return String(Brightness.pendingPercent)
        const display = DisplayBrightness.controllableDisplays[0]
        return display ? String(Math.round(DisplayBrightness.levelFor(display.key))) : root._none(asked)
    }
    function step(notches: int): string {
        const asked = root._ask()
        if (!root._any) return root._none(asked)
        Brightness.stepAll(notches)
        root._monitorOsd()
        return root.level()
    }
    // the backlight shows its own OSD as it moves; a desktop's monitors, a beat behind, had none, and a key looked
    // dead until it was pressed again
    function _monitorOsd(): void {
        const display = Brightness.controllable ? null : DisplayBrightness.controllableDisplays[0]
        if (!display) return
        const v = Math.round(DisplayBrightness.levelFor(display.key))
        OsdBarState.show("brightness", Brightness.iconFor(v / 100), v / 100, v + "%", false)
    }
    function setAll(percent: int): string {
        const asked = root._ask()
        if (!root._any) return root._none(asked)
        if (percent < 1 || percent > 100) return "error: give a level from 1 to 100"
        Brightness.setPercent(percent)
        // a monitor brightnessctl already drives through the kernel's ddcci backlight takes one write, not two
        const backlight = Brightness.controllable ? Brightness.deviceName : ""
        for (const display of DisplayBrightness.controllableDisplays)
            if (backlight !== "ddcci" + display.bus) DisplayBrightness.setPercent(display.key, percent)
        root._monitorOsd()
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
