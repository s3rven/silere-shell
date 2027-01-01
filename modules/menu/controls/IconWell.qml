import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

// the square a row's icon stands in: quiet while its control is off, filled with the tint while it is on
Rectangle {
    id: root

    property bool lit: false
    property color tint: Theme.accent
    // unlit: a control's fill on a card, or a card's where it stands on the pane itself
    property color base: Theme.menuControl
    property bool hovered: false
    property bool pressed: false

    // what stands on the fill: the base colour where it reads there, or as much of it as does
    readonly property color ink: Theme.readableText(Theme.background, Theme.mix(Theme.menuControlSolid, root.tint, root._depth), 4.5)
    // the tall sliders' fill, a step under the pure tint; deeper on a light palette, where the ink on it is the light one
    readonly property real _depth: ShellSettings.highContrast || Theme.luminance(Theme.background) > 0.4 ? 0.90 : 0.78

    implicitWidth: Metrics.wellSide
    implicitHeight: Metrics.wellSide
    radius: Theme.radiusControl
    antialiasing: true
    // centred in a 56 px row it starts on an even px, half a device pixel at 1.25
    transform: PixelSnap { item: root; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
    color: root.lit ? Theme.blend(Theme.menuControl, root.tint, Math.min(1, root._depth + (root.pressed ? 0.10 : root.hovered ? 0.05 : 0)))
        : Theme.blend(root.base, Theme.text, root.pressed ? 0.10 : root.hovered ? 0.045 : 0)
    ColorFade on color {}
    // it gives under a press; what stands on it stays put, and sharp
    scale: _give.scale
    readonly property PressSpring _give: PressSpring { pressed: root.pressed; length: root.width }

    LatePart {
        wanted: ShellSettings.highContrast
        visible: wanted && !root.lit
        anchors.fill: parent
        sourceComponent: OutlineBorder {
            radius: root.radius
            shape: root
            outlineColor: Theme.menuControlLine
        }
    }
}
