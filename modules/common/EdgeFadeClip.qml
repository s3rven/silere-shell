import QtQuick
import Quickshell
import "../../config"

// a clip for text that slides inside it: while `active`, a cut edge fades out instead of halving a letter. Each fade
// grows with how much of the content (`contentX`, `contentWidth`) is cut on its side, up to `fadeWidth`, so a first or
// last letter resting at the edge stays whole. At rest it is a plain clip, with no layer
Item {
    id: root

    property bool active: false
    property real contentX: 0
    property real contentWidth: 0
    property real fadeWidth: Math.round(Settings.fontSize * 1.25)

    readonly property real _cutStart: Math.min(root.fadeWidth, Math.max(0, -root.contentX))
    readonly property real _cutEnd: Math.min(root.fadeWidth, Math.max(0, root.contentX + root.contentWidth - root.width))
    // drawn at twice the device pixels or more: a texture at the window's own 1.25 never meets the pixel grid, and its
    // resample softened the text (measured offscreen: mean ink 160-178 against 190 at 2x and 192 drawn directly)
    readonly property real _layerScale: Math.max(2, Math.ceil(QsWindow.window ? QsWindow.window.devicePixelRatio : 1))

    clip: true
    // Qt's software renderer runs no shaders, so there it stays a plain clip
    layer.enabled: root.active && GraphicsInfo.api !== GraphicsInfo.Software
    layer.smooth: true
    layer.textureSize: Qt.size(Math.ceil(root.width * root._layerScale), Math.ceil(root.height * root._layerScale))
    layer.effect: ShaderEffect {
        // the layer hands itself over under this name; undeclared, Qt warns each time
        property var source
        readonly property size cut: Qt.size(root._cutStart / Math.max(1, root.width), root._cutEnd / Math.max(1, root.width))
        fragmentShader: Qt.resolvedUrl("shaders/fade.frag.qsb")
    }
}
