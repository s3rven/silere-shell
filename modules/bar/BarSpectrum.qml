pragma ComponentBehavior: Bound

import QtQuick
import "widgets"

Item {
    id: root

    property var  screen: null
    // the desktop-facing corners the spectrum follows
    property real rimRadius: 0
    // event glows own the line while they run; the spectrum steps back instead of stacking under them
    property real duck: 0

    anchors.left:        parent.left
    anchors.right:       parent.right
    anchors.bottom:      parent.bottom
    height: Math.max(10, Math.min(20, Math.round((parent ? parent.height : 0) * 0.32)))

    // the duck source is already animated; a second Behavior here would trail it
    opacity: Math.max(0, 1.0 - root.duck)

    VisualizerLoader {
        screen: root.screen
        placement: "underline"
        lowPower: root.width < 520
        rimRadius: root.rimRadius
        rimInset: Math.max(0, (width - root.width) / 2)
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        // snapped up to an 8px grid: the Canvas backing this width drops and reallocates its
        // texture on every resize, and surfaceWidth animates through a MotionBehavior
        width: 8 * Math.ceil(parent.width / 8)
    }
}
