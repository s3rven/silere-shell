import QtQuick
import "../../config"
import "../../services"

// the machine's four readings, their words and how worried each one is, for the system dropdown's rows and Home's strip
QtObject {
    id: root

    property bool active: true

    component Reading: QtObject {
        property string glyph: ""
        property string label: ""
        property string value: ""
        property string sub: ""
        property real progress: 0
        // 0 fine, 1 worth a look, 2 wrong
        property int status: 0
        property real pulse: 0
    }

    Component.onCompleted: root._ask(root.active)
    onActiveChanged: root._ask(root.active)
    Component.onDestruction: root._ask(false)
    function _ask(wanted: bool): void {
        SysInfo.requestTopProcess(root, wanted)
        SysInfo.requestReadings(root, wanted)
    }

    function batteryDetail(): string {
        const status = Battery.statusLabel
        return Battery.estimateLabel || status.charAt(0).toUpperCase() + status.slice(1)
    }

    readonly property Reading cpu: Reading {
        // the bar's CPU glyph; the temperature it alerts on rides in the caption and tint
        glyph: "󰍛"
        label: "CPU"
        value: SysInfo.cpuReady ? Math.round(SysInfo.cpuPct * 100) + "%" : "—"
        sub: {
            const temp = CpuTemp.available ? Math.round(CpuTemp.reading) + "°" : ""
            const busiest = SysInfo.topShown ? SysInfo.topName : ""
            return temp.length > 0 && busiest.length > 0 ? temp + " · " + busiest : temp + busiest
        }
        progress: SysInfo.cpuReady ? SysInfo.cpuPct : 0
        status: CpuTemp.critical ? 2 : (CpuTemp.hot || (SysInfo.cpuReady && SysInfo.cpuHigh) ? 1 : 0)
        pulse: CpuTemp.alertPulse
    }
    readonly property Reading memory: Reading {
        glyph: "󰘚"
        label: "Memory"
        value: SysInfo.memTotalKb > 0 ? Math.round(SysInfo.memPct * 100) + "%" : "—"
        // swap only joins the line while memory is actually stalling work, so a healthy machine stays quiet
        sub: SysInfo.memTotalKb > 0
            ? SysInfo.sizeText(SysInfo.memTotalKb - SysInfo.memAvailKb) + " used"
                + (SysInfo.swapActive ? " · " + SysInfo.sizeText(SysInfo.swapUsedKb) + " swap" : "")
            : ""
        progress: SysInfo.memPct
        status: SysInfo.memLevel
    }
    readonly property Reading disk: Reading {
        glyph: "󰋊"
        label: "Disk"
        value: SysInfo.diskTotalKb > 0 ? Math.round(SysInfo.diskPct * 100) + "%" : "—"
        // a full disk is when the caption matters most, so it says so rather than going blank
        sub: SysInfo.diskTotalKb <= 0 ? "" : (SysInfo.diskAvailKb > 0 ? SysInfo.sizeText(SysInfo.diskAvailKb) + " free" : "Full")
            + (SysInfo.diskMount !== "/" ? " · " + SysInfo.diskMount : "")
        progress: SysInfo.diskPct
        status: SysInfo.diskLevel
    }
    // a desktop has no battery, but a mouse or keyboard on its own receiver does: the reading is the lowest of those,
    // and its list has them all, where the bar shows one only once it runs low
    readonly property var _device: Battery.available ? null : Battery.lowPeripheralOf(Battery.peripherals, 100)
    readonly property bool batteryShown: Battery.available || root._device !== null
    readonly property Reading battery: Reading {
        glyph: root._device ? root._device.glyph : Battery.icon
        label: root._device ? "Devices" : "Battery"
        value: Battery.available ? Battery.label : root._device ? root._device.pct + "%" : "—"
        sub: root._device ? root._device.name : root.batteryDetail()
        progress: Battery.available ? Math.min(Battery.pct / 100, 1.0) : root._device ? root._device.pct / 100 : 0
        status: root._device ? (root._device.pct <= SystemAlerts.btLowPct ? 1 : 0)
            : Battery.critical ? 2 : (Battery.low ? 1 : 0)
        pulse: Battery.alertPulse
    }

    function openMonitor(): void {
        if (Settings.systemMonitorCommand.length === 0) return
        SystemAlerts.runOrNotify(Settings.systemMonitorCommand, "System monitor failed to start")
        MenuState.close()
        ControlPopupState.close()
    }
}
