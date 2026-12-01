import QtQuick
import "../../config"
import "../../services"
import "controls"

// the wired link's state, shared by Home and the network dropdown; a click opens the network settings tool
ControlRow {
    // a machine with no Wi-Fi keeps its Ethernet row unplugged too: the network icon has nothing else to show
    readonly property bool wanted: Network.deviceType === "ethernet" || (Network.available && !Network.hasWifiDevice)
    visible: wanted
    active: Network.connected
    glyph: Network.connectivityText.length > 0 ? Network.issueGlyph(false, 0) : "󰈀"
    title: "Ethernet"
    status: !Network.connected ? "Disconnected"
        : Network.connectivityText || Network.connectionName || "Connected"
    statusColor: Network.connectivityText.length > 0 ? Theme.warning : "transparent"
    passive: Settings.networkSettingsCommand.length === 0
    onActivated: {
        OverlayCoordinator.closeAll()
        SystemAlerts.runOrNotify(Settings.networkSettingsCommand, "Network settings failed")
    }
}
