import QtQuick
import "../../config"
import "../../services"
import "controls"

// Bluetooth's switch and state, shared by Home and the Bluetooth pill's dropdown
ControlRow {
    // the row stays and says why rather than going missing
    property bool serviceOff: Bluetooth.serviceOff
    active: Bluetooth.enabled
    glyph: !Bluetooth.enabled ? "󰂲"
        : Bluetooth.connectedCount === 1 && Bluetooth.connectedGlyph.length > 0
            ? Bluetooth.connectedGlyph : "󰂯"
    title: "Bluetooth"
    status: serviceOff ? "Bluetooth service off"
        : Bluetooth.hardBlocked ? "Blocked by the hardware switch"
        // the list right below names them already
        : Bluetooth.enabled && (expandable || Bluetooth.connectedCount === 0) ? Bluetooth.statusText : ""
    statusColor: Bluetooth.hardBlocked || serviceOff ? Theme.warning
        : Bluetooth.enabled && Bluetooth.connectedCount === 0 ? Theme.menuTextDetail
        : Bluetooth.enabled && Bluetooth.lowestBattery >= 0
            && Bluetooth.lowestBattery <= SystemAlerts.btLowPct ? Theme.warning : "transparent"
    showSwitch: true
    available: !Bluetooth.hardBlocked && !serviceOff
    expandable: Bluetooth.enabled
    onActivated: Bluetooth.toggle()
}
