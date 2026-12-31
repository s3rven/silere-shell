import QtQuick
import "../../config"
import "../../services"
import "controls"

// Night Light's switch and state, shared by Home and the brightness dropdown
ControlRow {
    visible: NightLight.toolAvailable
    active: NightLight.enabled
    glyph: NightLight.enabled ? "󰖔" : "󰖙"
    title: "Night Light"
    // a tile shows no switch, so what comes next does not say that it is off
    status: (tile && !NightLight.enabled && NightLight.lastError.length === 0 && NightLight.offStatus.length > 0 ? "Off · " : "")
        + NightLight.statusText
    accentColor: NightLight.lastError.length > 0 ? Theme.error : Theme.warning
    statusColor: NightLight.lastError.length > 0 ? Theme.error : "transparent"
    showSwitch: true
    expandable: NightLight.enabled
    onActivated: NightLight.toggle()
}
