import QtQuick

MotionBehavior {
    id: root

    property real closedValue: 0
    property int enterEasing: Easing.BezierSpline
    property int exitEasing: Easing.BezierSpline
    property var enterCurve: Motion.emphasizedDecel
    // what is left on screen moves in a collapse too: an accelerating curve landed it at full speed, 37% of the travel in its last 60 Hz frame
    property var exitCurve: Motion.emphasizedDecel
    // a mutually-exclusive pair must share one curve in both directions, or the expanding sibling outruns the collapsing one and their summed height bulges
    property bool symmetric: false
    // false for one in a window of its own, such as the cards' chips: an open dropdown follows folds frame by frame, and
    // those fold as it opens, so it took its height in one step
    property bool counts: true
    readonly property bool running: _animation.running
    readonly property bool _enter: root.symmetric || Math.abs(root.targetValue - root.closedValue) > 1e-6
    property bool _geometryReady: false
    property Timer _geometrySettle: Timer {
        interval: 0
        onTriggered: root._geometryReady = true
    }

    // a fresh Column/Loader reports 0 before its first implicitHeight; arm a pass later or first use plays a fake reveal
    gate: root._geometryReady
    Component.onCompleted: root._geometrySettle?.start()
    Component.onDestruction: {
        root._geometrySettle?.stop()
        if (!root._counted) return
        root._counted = false
        Motion.folds--
    }
    property bool _counted: false

    NumberAnimation {
        id: _animation
        onRunningChanged: if (root.counts && running !== root._counted) {
            root._counted = running
            Motion.folds += running ? 1 : -1
        }
        duration: root._enter ? Motion.medium : Motion.fast
        easing.type: root._enter ? root.enterEasing : root.exitEasing
        easing.bezierCurve: root._enter ? (root.enterCurve ?? []) : (root.exitCurve ?? [])
    }
}
