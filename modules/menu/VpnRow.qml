import QtQuick
import Quickshell
import "../../services"
import "controls"

// the VPN's state, shared by Home and the network dropdown: a click copies its address, or asks for its profile list. A
// tile shows no address, so its click is the list's
ControlRow {
    id: root

    readonly property bool wanted: Network.hasVpn
        || (Vpn.available && (Vpn.profiles.length > 0 || Vpn.lastError.length > 0))
    property bool copied: false
    visible: wanted
    active: Network.hasVpn
    glyph: "󰦝"
    title: "VPN"
    status: copied ? "Address copied" : Network.hasVpn ? Network.vpnName : "Not connected"
    valueText: Network.vpnAddress
    passive: !expandable && Network.vpnAddress.length === 0
    expandable: Vpn.available
    onActivated: {
        if (root.tile ? root.expandable : Network.vpnAddress.length === 0) {
            root.expandToggled()
            return
        }
        Quickshell.clipboardText = Network.vpnAddress
        root.copied = true
        _copiedHold.restart()
    }
    Timer { id: _copiedHold; interval: 1600; onTriggered: root.copied = false }
}
