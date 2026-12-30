import QtQuick
import "../../config"
import "../../services"

// hides its bar until the pointer rests against the screen edge there or something opens from the bar, and again once
// neither is so. The bar's window then takes the pointer along that edge alone. It also comes out by itself: for a
// moment when its screen has something to say, and for as long as no window there needs the room. Lies over the whole
// bar window, above the widgets
Item {
    id: root

    property var screen: null
    // the pointer over the bar's window. Its handler sits on the window: over the widgets, it took their hovers
    property bool hovered: false
    readonly property bool hidden: ShellSettings.barAutoHide && !root._out && !root._called
    // it comes out over windows then, whose text would show between its own
    readonly property color surfaceColor: ShellSettings.barAutoHide
        ? Theme.withAlpha(Theme.background, Math.max(Theme.panelOpacity, 0.94)) : Theme.panel
    // how much of the edge a hidden bar listens on
    readonly property int strip: 2
    property bool _out: true

    // neither readonly, so a test can stand in for a screen
    property string _output: ShellSettings.barAutoHide ? Compositor.monitorName(root.screen) : ""
    property var _workspace: root._output.length > 0 ? Compositor.activeWorkspace(root._output) : null
    // no window to make room for. The standard workspace protocol alone never says which windows are where
    readonly property bool _roomy: root._workspace !== null && !root._workspace.occupied && Compositor.backend !== "wayland"
        && Compositor.specialOutputs.indexOf(root._output) < 0
    // a card on another screen is none of this bar's
    readonly property bool _cardHere: OverlayCoordinator.anyOpen
        && (!OverlayCoordinator.cardScreen || !root.screen || OverlayCoordinator.cardScreen === root.screen)
    readonly property bool _wanted: root.hovered || root._roomy || root._cardHere

    function _update(): void {
        if (!ShellSettings.barAutoHide) {
            _show.stop()
            _hide.stop()
            root._out = true
        } else if (root._wanted) {
            _hide.stop()
            if (root._cardHere || !root.hidden) root._out = true
            else _show.restart()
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
    // a pointer thrown at the edge on its way elsewhere opens nothing, nor does an empty workspace passed on the way
    Timer { id: _show; interval: 140; onTriggered: root._out = true }
    Timer { id: _hide; interval: 700; onTriggered: root._out = false }

    // called out, whatever the pointer does. A submap takes the keys, and its name on the bar is all that says so
    readonly property bool _called: root._calling || _finger.active || (root._output.length > 0 && Compositor.submap.length > 0
        && (Compositor.focusedMonitor.length === 0 || Compositor.focusedMonitor === root._output))
    readonly property int attention: 3000
    // not the timer's own state, which drops for a turn as it restarts: the bar began to leave at each new call
    property bool _calling: false
    property real _until: 0
    // the longest of several at once decides, so they bring it out once
    function call(ms: int): void {
        const until = Date.now() + ms
        if (!ShellSettings.barAutoHide || _starting.running || (root._calling && until <= root._until)) return
        root._until = until
        root._calling = true
        _call.interval = ms
        _call.restart()
    }
    Timer { id: _call; onTriggered: root._calling = false }
    // what a starting shell finds already so is no news
    Timer { id: _starting; interval: 3000; running: true }

    readonly property string _urgent: root._output.length === 0 ? ""
        : Compositor.workspaces.filter(ws => ws.urgent && ws.output === root._output).map(ws => ws.ref).join()
    property string _urgentWas: ""
    on_UrgentChanged: {
        const before = root._urgentWas.split(",")
        root._urgentWas = root._urgent
        if (root._urgent.split(",").some(ref => ref.length > 0 && before.indexOf(ref) < 0)) root.call(root.attention)
    }
    // these belong to no screen, so the bar in use says them. A recording of Silere's own is no news
    readonly property bool _micLive: root._output.length > 0 && Audio.micActive && Audio.micHeard
    on_MicLiveChanged: if (root._micLive) root._privacy()
    function _privacy(): void { if (!Capture.recording && Monitors.isActive(root.screen)) root.call(root.attention) }
    Connections {
        target: ShellSettings.barAutoHide ? Compositor : null
        function onScreenSharingChanged() { if (Compositor.screenSharing) root._privacy() }
    }

    // a switch on this screen shows for a moment where it landed. Not with Reduce motion on, where it would blink
    readonly property int glance: 600
    Connections {
        target: ShellSettings.barAutoHide ? Compositor : null
        function onWorkspaceActivated(output) { if (output === root._output && !ShellSettings.reduceMotion) root.call(root.glance) }
    }

    // a finger has no hover: put on the edge it brings the bar out, and lifted off the bar it leaves time for the next tap
    PointHandler {
        id: _finger
        acceptedDevices: PointerDevice.TouchScreen
        onActiveChanged: if (!active) root.call(root.attention)
    }
}
