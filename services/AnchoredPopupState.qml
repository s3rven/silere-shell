import QtQuick
import Quickshell
import "../config"

Singleton {
    id: root

    property bool open: false
    property real anchorX: 0
    // the clicked widget's width at open, for a popup that grows out of it; 0 for a keybind or IPC open
    property real anchorWidth: 0
    property QtObject anchorSource: null
    property ShellScreen triggerScreen: null
    // rows that services key off live in the menu and quick actions; calendar and tray do not host them
    property bool controlSurface: false
    // false for a surface that stands apart from the bar: it outlives the widget it was opened from
    property bool anchored: true

    // registration is what lets the coordinator own exclusivity without naming each popup
    Component.onCompleted: OverlayCoordinator.registerPopup(root)

    // a Connections object, not onOpenChanged: a derived state's own handler on the same signal would replace a handler declared here
    Connections {
        target: root
        function onOpenChanged() {
            if (root.open) OverlayCoordinator.popupOpened(root)
            else OverlayCoordinator.popupClosed()
        }
    }

    // the live x of whichever widget holds the anchor, but only for a popup opened from one that has it (the workspace
    // strip, the clock) or from a keybind. Opened from an icon, a bar rebuild handed the anchor to the strip, and the
    // menu's next resize carried it across the screen to the strip's x
    property bool _followsSource: true
    readonly property real effectiveAnchorX: {
        const live = root._followsSource ? Number(root.anchorSource?.menuAnchorX) : NaN
        return isFinite(live) ? live : root.anchorX
    }
    readonly property real effectiveAnchorWidth: {
        if (root.anchorWidth === 0) return 0
        const s = root._followsSource ? root.anchorSource : null
        const live = Number(s?.menuAnchorWidth ?? Metrics.barSpanOf(s))
        return isFinite(live) && live > 0 ? live : root.anchorWidth
    }

    // a destroyed widget nulls this with no assignment behind it. Reordering bar widgets
    // hands the zone's Repeater a new array, which rebuilds every delegate, so the anchor
    // drops for a turn and comes straight back; only a bar that really went never returns
    property bool _anchorWriting: false
    function _setAnchor(source): void {
        _anchorRegrab.stop()
        root._anchorWriting = true
        root.anchorSource = source ?? null
        root._anchorWriting = false
    }
    // claimed by whichever live widget asks first, not by the one being rebuilt: a zone's
    // Repeater creates the replacements before it destroys the originals, and the
    // destruction is deferred, so an edge-triggered handover lands on a dying instance
    function adoptAnchor(source): void {
        if (!root.open || !source) return
        if (root._anchorWriting || root.anchorSource !== null) return
        root._setAnchor(source)
    }
    onAnchorSourceChanged: {
        if (anchorSource !== null) { _anchorRegrab.stop(); return }
        if (root._anchorWriting || !root.open) return
        _anchorRegrab.restart()
    }
    // never expose this timer's state: a consumer that reacts by taking the anchor stops the very timer it is bound to, which is a binding loop
    Timer {
        id: _anchorRegrab
        interval: 150
        onTriggered: if (root.open && root.anchored && root.anchorSource === null) root.close()
    }

    // keybind and IPC opens have no widget to anchor to; a live one adopts on the next turn
    function _unanchor(): void {
        root.anchorWidth = 0
        root.triggerScreen = null
        root._setAnchor(null)
    }
    function openUnanchored(): void {
        root._followsSource = true
        root._unanchor()
        root.open = true
    }

    function openAt(x: real, screen, source, keyboard = false): void {
        root.anchorX = x
        root.anchorWidth = keyboard ? 0 : Math.max(0, Number(source?.menuAnchorWidth ?? Metrics.barSpanOf(source)) || 0)
        root._followsSource = !source || isFinite(Number(source.menuAnchorX))
        root._setAnchor(source)
        root.triggerScreen = screen ?? null
        root.open = true
    }
    function close(): void {
        // open first: clearing anchorSource while open re-enters close() through its handler
        if (root.open) root.open = false
        root.triggerScreen = null
        root._setAnchor(null)
    }
}
