import QtQuick
import QtQuick.Effects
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
    layer.enabled: root.active
    layer.textureSize: Qt.size(Math.ceil(root.width * root._layerScale), Math.ceil(root.height * root._layerScale))
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: _mask
        // a smooth step over the mask's alpha, so the gradient reads as a ramp, not a cut-out
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    // never drawn (hidden, read as a layer), so its gradient is no fill
    Item {
        id: _mask
        anchors.fill: parent
        visible: false
        layer.enabled: root.active

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: root._cutStart > 0 ? "transparent" : "white" }
                GradientStop { position: root._cutStart / Math.max(1, root.width); color: "white" }
                GradientStop { position: 1 - root._cutEnd / Math.max(1, root.width); color: "white" }
                GradientStop { position: 1; color: root._cutEnd > 0 ? "transparent" : "white" }
            }
        }
    }
}
