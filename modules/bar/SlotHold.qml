import QtQuick
import "../../config"

// whether a bar slot shows its widget, and how much room that takes along the bar. Nothing slides under the pointer:
// while the zone is held, a widget that arrives waits outside and one that leaves keeps its room, empty, with nothing
// left there to click. Both glide once the pointer has gone
QtObject {
    id: root

    required property bool holding
    // the widget has something to show, and how long it is
    required property bool present
    required property real length
    // shows at once even so
    property bool urgent: false
    // what a zone is built with is there from the first frame
    property bool live: false
    property bool barActive: true

    property bool shown: false
    readonly property bool waiting: root.present && !root.shown
    readonly property bool emptied: !root.present && root.shown
    readonly property bool moving: _share.running
    readonly property real room: root.present ? root.length * _share.value
        : Math.max(root.length, root._last * _share.value)

    // a widget can drop its length before it says it is gone, as every fold does with Reduce motion on
    property real _last: 0
    function _note(): void { if (root.present && root.length > 0) root._last = root.length }
    // a switch in Settings is the user's own word: it shows on the bar at once, under any hold
    function apply(): void { root.shown = root.present }
    function _sync(): void { if (!root.holding || !root.live || (root.urgent && root.present)) root.apply() }
    onLengthChanged: root._note()
    onPresentChanged: {
        root._note()
        root._sync()
    }
    onHoldingChanged: root._sync()

    readonly property SmoothGlide _share: SmoothGlide {
        target: root.shown ? 1 : 0
        duration: Motion.width
        precision: 0.004
        gate: root.live && root.barActive
    }
}
