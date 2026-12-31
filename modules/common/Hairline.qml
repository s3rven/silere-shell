import QtQuick
import Quickshell
import "../../config/PixelGeometry.js" as PixelGeometry

// one device pixel from the window's own ratio; the screen's rounded ratio made 1/dpr 0.625 of a real pixel
Rectangle {
    id: root

    property bool vertical: false
    // the length over which each end fades out: a line between things, not one that cuts a surface
    property real taper: 0

    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    readonly property real thickness: PixelGeometry.stroke(1, _dpr)

    implicitWidth: vertical ? thickness : 0
    implicitHeight: vertical ? 0 : thickness
    antialiasing: false
    gradient: root.taper > 0 ? _tapered : null

    readonly property real _fade: Math.min(0.5, root.taper / Math.max(1, root.vertical ? root.height : root.width))
    readonly property color _none: Qt.rgba(root.color.r, root.color.g, root.color.b, 0)
    Gradient {
        id: _tapered
        orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
        GradientStop { position: 0; color: root._none }
        GradientStop { position: root._fade; color: root.color }
        GradientStop { position: 1 - root._fade; color: root.color }
        GradientStop { position: 1; color: root._none }
    }
}
