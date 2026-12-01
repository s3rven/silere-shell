import QtQuick
import "../../services"
import "controls"

// a captive portal's sign-in page, shared by Home and the network dropdown
ControlRow {
    readonly property bool wanted: Network.signInNeeded && Network.canOpenSignIn
    visible: wanted
    glyph: "󰖟"
    title: "Sign in to this network"
    onActivated: {
        OverlayCoordinator.closeAll()
        Network.openSignIn()
    }
}
