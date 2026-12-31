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
    status: NightLight.lastError.length > 0 ? NightLight.lastError
          : NightLight.enabled ? (ShellSettings.nightLightAuto ? "Auto · " : "")
              + (NightLight.whiteUntilSunset ? "Sunset " + NightLight.sunsetLabel : NightLight.temperature + "K")
          // a tile shows no switch, so what comes next does not say that it is off
          : (tile && NightLight.offStatus.length > 0 ? "Off · " : "") + NightLight.offStatus
    accentColor: NightLight.lastError.length > 0 ? Theme.error : Theme.warning
    statusColor: NightLight.lastError.length > 0 ? Theme.error : "transparent"
    showSwitch: true
    expandable: NightLight.enabled
    onActivated: NightLight.toggle()
}
