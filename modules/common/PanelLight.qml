import QtQuick
import Quickshell
import "../../config"

// the accent's light on a surface, from the point it opened at: widest along that edge and gone within `reach`.
// Drawn once and still after that. The pattern of the panels lies in it, clearest where the light is
ShaderEffect {
    id: root

    property real radius: 0
    property point from: Qt.point(0, 0)
    property color light: Theme.panelLight
    property size reach: Qt.size(560, 300)
    readonly property size extent: Qt.size(root.width, root.height)
    readonly property real pattern: Theme.panelPattern
    readonly property color ink: Theme.panelPatternInk
    readonly property color second: Theme.panelLights[0]
    readonly property color third: Theme.panelLights[1]
    readonly property real dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    visible: (root.light.a > 0 || root.pattern > 0) && root.width > 0 && root.height > 0
    fragmentShader: Qt.resolvedUrl("shaders/panel.frag.qsb")
}
