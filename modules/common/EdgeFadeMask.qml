import QtQuick

// an alpha mask for a MultiEffect's maskSource: opaque, clearing over `start` px at the left and `end` px at the right.
// It is never drawn (hidden, read as a layer), so its gradient is no fill
Item {
    id: root

    property real start: 0
    property real end: 0

    visible: false

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.start > 0 ? "transparent" : "white" }
            GradientStop { position: root.start / Math.max(1, root.width); color: "white" }
            GradientStop { position: 1 - root.end / Math.max(1, root.width); color: "white" }
            GradientStop { position: 1; color: root.end > 0 ? "transparent" : "white" }
        }
    }
}
