import QtQuick
import "../../config"
import "controls"

// put inside a row: it stays lit, with a bar at its edge, while its list is out beside it
RowHoverBg {
    id: root

    required property Item row

    anchors.fill: parent
    z: -1
    topRadius: root.row.topRadius
    bottomRadius: root.row.bottomRadius

    Rectangle {
        x: root.cardInset
        y: 10
        width: 3
        height: Math.max(0, parent.height - 20)
        radius: 1.5
        antialiasing: true
        color: Theme.accent
        opacity: root.active ? 1 : 0
        visible: opacity > 0.01
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
}
