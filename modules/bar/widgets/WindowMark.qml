pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

// the focused window on a side bar: its app's icon, where a top bar has room for the title
Pill {
    id: root

    required property ShellScreen screen
    readonly property ActiveWindow _window: ActiveWindow {
        screen: root.screen
        menuOpen: ControlPopupState.open && ControlPopupState.anchorSource === root
    }
    readonly property var _app: root._window.app.length > 0 ? IconResolver.appMeta(root._window.app) : null
    readonly property string _icon: root._app?.icon ?? ""

    show: ShellSettings.showWindowTitle && root._window.present
    glyph: "󰖯"
    glyphColor: Theme.barSubtext
    glyphPixelSize: root._icon.length > 0 ? Settings.iconSize + 4 : Settings.iconSize + 2
    glyphItem: root._icon.length > 0 ? _appIcon : null
    Component {
        id: _appIcon
        Item {
            ShellIcon {
                anchors.centerIn: parent
                side: parent.width
                source: root._icon
                asynchronous: true
            }
        }
    }
    sideName: SafeText.singleLineText(root._window.title)
    sideDetail: SafeText.singleLineText(root._app?.name ?? "")
    sideValue: ""
    accessibleName: "Active window, " + (root.sideName || root.sideDetail)

    interactive: root.show
    pressed: _tap.pressed
    onActivated: if (root.canActivate) root._window.openMenu(root)
    TapHandler {
        id: _tap
        enabled: root.canActivate
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.activated()
    }
}
