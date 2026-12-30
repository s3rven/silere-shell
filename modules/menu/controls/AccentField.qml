import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

// hue across and intensity up, at the one lightness the accent keeps: a click lands on the colour under it, a drag
// follows, and the arrows step each axis
Item {
    id: root

    property real hue: 0
    property real intensity: 0
    property real lightness: 70.8
    property real maxChroma: 38
    property color thumbColor: Theme.accent
    readonly property bool dragging: _mouse.pressed
    readonly property bool _canInteract: root.enabled && root.visible

    signal picked(real hue, real intensity)

    function _hueAt(x: real): real {
        // 360° is 0°: the right edge stops a degree short, as the hue strip did
        return Math.max(0, Math.min(359 / 360, x / Math.max(1, root.width)))
    }
    function _intensityAt(y: real): real {
        return Math.max(0, Math.min(1, 1 - y / Math.max(1, root.height)))
    }
    function _step(dh: int, di: int): void {
        if (!root._canInteract || root.dragging) return
        root.picked(((root.hue * 360 + dh) % 360 + 360) % 360 / 360, Math.max(0, Math.min(1, root.intensity + di / 100)))
    }

    implicitHeight: Metrics.snap4Up(Metrics.rowHeightFor(48) * 2)
    height: implicitHeight
    opacity: root._canInteract || MenuState.powerShown ? 1.0 : Theme.disabledOpacity

    Accessible.role: Accessible.Slider
    Accessible.name: "Hue and intensity"
    Accessible.description: Math.round(root.hue * 360) % 360 + "°, " + Math.round(root.intensity * 100) + "%"
    Accessible.focusable: root._canInteract
    Accessible.onIncreaseAction: root._step(1, 0)
    Accessible.onDecreaseAction: root._step(-1, 0)
    readonly property bool ownArrows: true
    KeyboardFocus { radius: _field.radius; interactive: root._canInteract }
    Keys.onPressed: event => {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        const n = event.modifiers & Qt.ShiftModifier ? 10 : 1
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) root._step(event.key === Qt.Key_Right ? n : -n, 0)
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) root._step(0, event.key === Qt.Key_Up ? n : -n)
        else return
        event.accepted = true
    }

    Rectangle {
        id: _field
        anchors.fill: parent
        radius: Theme.radiusControl
        antialiasing: true
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 0) }
            GradientStop { position: 1 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 30) }
            GradientStop { position: 2 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 60) }
            GradientStop { position: 3 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 90) }
            GradientStop { position: 4 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 120) }
            GradientStop { position: 5 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 150) }
            GradientStop { position: 6 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 180) }
            GradientStop { position: 7 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 210) }
            GradientStop { position: 8 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 240) }
            GradientStop { position: 9 / 12;  color: Theme.lchColor(root.lightness, root.maxChroma, 270) }
            GradientStop { position: 10 / 12; color: Theme.lchColor(root.lightness, root.maxChroma, 300) }
            GradientStop { position: 11 / 12; color: Theme.lchColor(root.lightness, root.maxChroma, 330) }
            GradientStop { position: 12 / 12; color: Theme.lchColor(root.lightness, root.maxChroma, 360) }
        }

        // fading to the grey of the same lightness reads as intensity falling; the handle shows the exact colour
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.withAlpha(Theme.lchColor(root.lightness, 0, 0), 0) }
                GradientStop { position: 1; color: Theme.lchColor(root.lightness, 0, 0) }
            }
        }
        OutlineBorder {
            radius: _field.radius
            outlineWidth: 1
            outlineColor: Theme.controlTrackLine(Theme.accent, false, _mouse.containsMouse, _mouse.pressed)
            ColorFade on outlineColor {}
        }
    }

    SliderHandle {
        width: Metrics.devicePx(16, _dpr)
        height: width
        x: Metrics.devicePx(root.hue * root.width - width / 2, _dpr)
        y: Metrics.devicePx((1 - root.intensity) * root.height - height / 2, _dpr)
        fillColor: root.thumbColor
        outlineWidth: 2
        outlineColor: Theme.withAlpha(Theme.text,
            ShellSettings.highContrast || _mouse.containsMouse || _mouse.pressed ? 0.95 : 0.8)
        hovered: _mouse.containsMouse
        pressed: _mouse.pressed
    }

    MouseArea {
        id: _mouse
        enabled: root._canInteract
        anchors.fill: parent
        cursorShape: Qt.CrossCursor
        preventStealing: true
        hoverEnabled: true
        // a press on the handle only picks it up: a click there would rewrite the accent a rounding step away
        property bool _held: false
        property point _pressAt: Qt.point(0, 0)
        onPressed: mouse => {
            _pressAt = Qt.point(mouse.x, mouse.y)
            _held = Math.hypot(mouse.x - root.hue * root.width, mouse.y - (1 - root.intensity) * root.height) <= 10
            if (!_held) root.picked(root._hueAt(mouse.x), root._intensityAt(mouse.y))
        }
        onPositionChanged: mouse => {
            if (!pressed || (_held && Math.hypot(mouse.x - _pressAt.x, mouse.y - _pressAt.y) < 3)) return
            _held = false
            root.picked(root._hueAt(mouse.x), root._intensityAt(mouse.y))
        }
    }
}
