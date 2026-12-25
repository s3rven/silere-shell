import QtQuick
import "../../config"
import "../../services"
import "controls"

// Wi-Fi's switch and state, shared by Home and the Wi-Fi pill's dropdown
ControlRow {
    readonly property string _issue: Network.isWifi ? Network.connectivityText : ""
    active: Network.wifiEnabled
    glyph: Network.wifiEnabled
        ? (!Network.wifiConnected ? "󰤨"
            : _issue.length > 0 ? Network.issueGlyph(true, Network.wifiSignalStrength)
            : Network.signalGlyph(Network.wifiSignalStrength))
        : "󰤭"
    title: "Wi-Fi"
    status: Network.wifiHardBlocked ? "Blocked by the hardware switch"
          : Network.wifiConnecting.length > 0 ? "Connecting to " + SafeText.singleLineText(Network.wifiConnecting, 128)
          : Network.wifiError.length > 0 ? "Could not connect to " + SafeText.singleLineText(Network.wifiError, 128)
          : Network.wifiEnabled && Network.wifiConnected
              // the list right below names it already
              ? [expandable ? Network.wifiConnectionName || "Connected" : "", _issue].filter(s => s.length > 0).join(" · ")
          : Network.wifiEnabled ? "Not connected"
          : ""
    statusColor: Network.wifiHardBlocked ? Theme.warning
        : Network.wifiConnecting.length > 0 ? Theme.accent
        : Network.wifiError.length > 0 ? Theme.error
        : _issue.length > 0 ? Theme.warning
        // the accent is for a live connection: on with nothing joined, the line is a plain detail
        : Network.wifiEnabled && !Network.wifiConnected ? Theme.menuTextDetail
        : "transparent"
    showSwitch: true
    available: !Network.wifiHardBlocked
    expandable: Network.wifiEnabled
    onActivated: Network.toggleWifi()
}
