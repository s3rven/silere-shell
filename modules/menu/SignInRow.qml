import QtQuick
import "../../services"
import "controls"

// a captive portal's sign-in page, shared by Home and the network dropdown
ControlRow {
    readonly property bool wanted: Network.signInNeeded && Network.canOpenSignIn
    visible: wanted
    glyph: "󰖟"
    title: tile ? "Sign in" : "Sign in to this network"
    status: tile ? "Network login page" : ""
    onActivated: {
        OverlayCoordinator.closeAll()
        Network.openSignIn()
    }
}
