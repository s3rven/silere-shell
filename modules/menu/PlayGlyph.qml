import QtQuick
import QtQuick.Shapes
import "../../config"

// play and pause as one shape: the triangle is two halves that part into the bars, so the button answers with what it
// became instead of a swapped icon
Shape {
    id: root

    property bool playing: false
    property color color: Theme.text
    property bool animate: true
    property real side: 16

    // 0 the triangle, 1 the bars
    property real _bars: root.playing ? 1 : 0
    MotionBehavior on _bars { gate: root.animate; NumberAnimation { duration: Motion.normal; easing.type: Easing.InOutCubic } }
    function _at(play: real, pause: real): real { return root.side * (play + (pause - play) * root._bars) }

    width: root.side
    height: root.side
    preferredRendererType: Shape.CurveRenderer

    component Half: ShapePath {
        fillColor: root.color
        strokeColor: root.color
        strokeWidth: root.side / 9
        joinStyle: ShapePath.RoundJoin
    }
    Half {
        startX: root._at(0.24, 0.20); startY: root._at(0.14, 0.14)
        PathLine { x: root._at(0.56, 0.38); y: root._at(0.33, 0.14) }
        PathLine { x: root._at(0.56, 0.38); y: root._at(0.67, 0.86) }
        PathLine { x: root._at(0.24, 0.20); y: root._at(0.86, 0.86) }
        PathLine { x: root._at(0.24, 0.20); y: root._at(0.14, 0.14) }
    }
    Half {
        startX: root._at(0.56, 0.62); startY: root._at(0.33, 0.14)
        PathLine { x: root._at(0.85, 0.80); y: root._at(0.50, 0.14) }
        PathLine { x: root._at(0.85, 0.80); y: root._at(0.50, 0.86) }
        PathLine { x: root._at(0.56, 0.62); y: root._at(0.67, 0.86) }
        PathLine { x: root._at(0.56, 0.62); y: root._at(0.33, 0.14) }
    }
}
