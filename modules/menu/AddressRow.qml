import QtQuick
import Quickshell
import "../../services"
import "controls"

// this machine's address on the network in use, in the network dropdown: a click copies it, as the VPN's row does
ControlRow {
    id: root

    // `live` while the dropdown is open: the address is read then, not kept current behind a closed one
    readonly property bool wanted: Network.connected && (Iwd.running || SystemTools.hasNmcli) && !Network.localAddressMissing
    property bool copied: false
    visible: wanted
    glyph: "󰩠"
    title: "IP address"
    status: root.compact ? "" : copied ? "Address copied" : Network.deviceName
    valueText: root.compact && copied ? "Copied" : Network.localAddress
    passive: Network.localAddress.length === 0
    onLiveChanged: Network.requestLocalAddress(root, root.live)
    Component.onCompleted: Network.requestLocalAddress(root, root.live)
    Component.onDestruction: Network.requestLocalAddress(root, false)
    onActivated: {
        Quickshell.clipboardText = Network.localAddress
        root.copied = true
        _copiedHold.restart()
    }
    Timer { id: _copiedHold; interval: 1600; onTriggered: root.copied = false }
}
