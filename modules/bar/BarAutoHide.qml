import QtQuick
import "../../config"
import "../../services"

// hides its bar until the pointer rests against the screen edge there or something opens from the bar, and again once
// neither is so. The bar's window then takes the pointer along that edge alone
Item {
    id: root

    // the pointer over the bar's window. Its handler sits on the window: over the widgets, it took their hovers
    property bool hovered: false
    readonly property bool hidden: ShellSettings.barAutoHide && !root._out
    // it comes out over windows then, whose text would show between its own
    readonly property color surfaceColor: ShellSettings.barAutoHide
        ? Theme.withAlpha(Theme.background, Math.max(Theme.panelOpacity, 0.94)) : Theme.panel
    // how much of the edge a hidden bar listens on
    readonly property int strip: 2
    property bool _out: true
    readonly property bool _wanted: root.hovered || OverlayCoordinator.anyOpen

    function _update(): void {
        if (!ShellSettings.barAutoHide) {
            _show.stop()
            _hide.stop()
            root._out = true
        } else if (root._wanted) {
            _hide.stop()
            if (OverlayCoordinator.anyOpen) root._out = true
            else if (!root._out) _show.restart()
        } else {
            _show.stop()
            if (root._out) _hide.restart()
        }
    }
    on_WantedChanged: root._update()
    Component.onCompleted: root._update()
    Connections {
        target: ShellSettings
        function onBarAutoHideChanged() { root._update() }
    }
    // a pointer thrown at the edge on its way elsewhere opens nothing
    Timer { id: _show; interval: 140; onTriggered: root._out = true }
    Timer { id: _hide; interval: 700; onTriggered: root._out = false }
}
