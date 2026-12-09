import QtQuick
import "../../services"

// whether a bar widget is wanted: switched on, and its device or reading there. One answer for both bar layouts
QtObject {
    function enabled(key: string): bool {
        if (key.length === 0) return false
        const meta = ShellSettings.barWidgetMeta[key]
        if (!meta) return false
        if (!ShellSettings.barWidgetConfiguredVisible(key)) return false
        if (key === "battery" && !Battery.available && !Battery.lowPeripheral) return false
        if (key === "bluetooth" && !Bluetooth.available) return false
        if (key === "keyboard" && !InputState.available) return false
        if (key === "system" && !SysInfo.monitorHasReadings) return false
        if (key === "brightness" && !Brightness.controllable && !DisplayBrightness.hasControl) return false
        if (key === "media" && !Media.shown) return false
        if (key === "indicators" && Indicators.items.length === 0) return false
        if (key === "shellUpdate"
                && !ShellUpdate.pending && !ShellUpdate.checking && !ShellUpdate.applying) return false
        return true
    }
}
