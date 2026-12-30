import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

// off and on differ in shape as well as colour: a small knob in a hollow track, a large one in a filled track. The knob
// is one rectangle between two edges; the one in front runs ahead on the quicker spring, so it stretches on its way
Item {
    id: root

    property bool checked: false
    property bool highlighted: false
    property bool pressed: false
    property color accentColor: Theme.accent
    implicitWidth:  36
    implicitHeight: 20
    transform: PixelSnap { item: root; dpr: root._dpr }

    // the track, knob and insets on whole device pixels: at 1.25 a 14px knob fringes on all four edges
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    readonly property real _w: Metrics.devicePx(width, _dpr)
    readonly property real _h: Metrics.devicePx(height, _dpr)
    readonly property real _insetOff: Metrics.devicePx(5, _dpr)
    readonly property real _insetOn: Metrics.devicePx(3, _dpr)
    readonly property real _offRight: root._h - root._insetOff
    readonly property real _onLeft: root._w - root._h + root._insetOn
    readonly property real _reach: Metrics.devicePx(5, _dpr)

    // arm only for direct input, so a page that builds or a pooled row that changes hands does not replay the slide. It
    // waits until the flip comes: a radio says it is on a second after the click
    property bool _expected: false
    function armFlipAnimation(): void { root._expected = true; _disarm.restart() }
    Timer { id: _disarm; interval: 2000; onTriggered: root._expected = false }

    // where the knob's two edges belong: held, it reaches towards the other side; dragged, it is under the pointer
    property real _dragged: NaN
    readonly property bool _dragging: !isNaN(root._dragged)
    readonly property real _leftTo: root._dragging ? root._insetOff + (root._onLeft - root._reach - root._insetOff) * root._dragged
        : root.checked ? root._onLeft - (root.pressed ? root._reach : 0) : root._insetOff
    readonly property real _rightTo: root._dragging ? root._offRight + root._reach + (root._w - root._insetOn - root._offRight - root._reach) * root._dragged
        : root.checked ? root._w - root._insetOn : root._offRight + (root.pressed ? root._reach : 0)
    property real _lastLeft: 0
    property real _lastRight: 0
    property bool _built: false
    Component.onCompleted: { root._lastLeft = root._leftTo; root._lastRight = root._rightTo; root._built = true }
    // reads what was set, not what is worked out from it: that may not have caught up when these run
    function _slide(edge: SpringGlide, by: real): void {
        if (root._built && isNaN(root._dragged) && (root._expected || root.pressed || root.highlighted)) edge.displace(by, 0)
    }
    on_LeftToChanged: { root._slide(_left, root._lastLeft - root._leftTo); root._lastLeft = root._leftTo }
    on_RightToChanged: { root._slide(_right, root._lastRight - root._rightTo); root._lastRight = root._rightTo }
    SpringGlide {
        id: _left
        readonly property var law: root.checked ? Motion.springTrail : Motion.springLead
        target: 0; precision: 0.2; spring: law.spring; damping: law.damping
    }
    SpringGlide {
        id: _right
        readonly property var law: root.checked ? Motion.springLead : Motion.springTrail
        target: 0; precision: 0.2; spring: law.spring; damping: law.damping
    }

    readonly property bool _lit: root._dragging ? root._dragged > 0.5 : root.checked
    // a light knob on the filled track, on either palette; solved where the accent leaves too little between them
    readonly property bool _pale: Theme.luminance(Theme.background) > 0.4
    readonly property real _depth: root._pale || ShellSettings.highContrast ? 0.82 : 0.56
    readonly property color _litKnob: Theme.readableText(root._pale ? Theme.background : Theme.mix(root.accentColor, Theme.text, 0.55),
        Theme.mix(Theme.menuControlSolid, root.accentColor, root._depth), 3.0)

    // the row does the switching, as it does for a click or a screen reader; this only asks it
    function _flip(): void {
        for (let row = root.parent; row; row = row.parent) {
            if (!row.Accessible.checkable) continue
            if (row.Accessible.focusable) row.Accessible.toggleAction()
            return
        }
    }
    DragHandler {
        id: _drag
        target: null
        yAxis.enabled: false
        margin: 6
        dragThreshold: 4
        property real _from: 0
        onActiveChanged: {
            if (active) {
                _from = root.checked ? 1 : 0
                root._dragged = _from
                return
            }
            const flip = root._dragging && root._lit !== root.checked
            root.armFlipAnimation()
            root._dragged = NaN
            if (flip) root._flip()
        }
        onActiveTranslationChanged: if (active) root._dragged = Math.max(0, Math.min(1,
            _from + activeTranslation.x / (root._w - root._h)))
    }

    Rectangle {
        id: _track
        anchors.fill: parent
        radius: Theme.capsuleRadius(height)
        antialiasing: true
        color: root._lit ? Theme.blend(Theme.menuControl, root.accentColor,
                root._depth + (root.pressed || root._dragging ? 0.12 : root.highlighted ? 0.06 : 0)) : Theme.blend(Theme.menuControl, Theme.text,
            root.pressed || root._dragging ? 0.14 : root.highlighted ? 0.085 : 0.035)
        ColorFade on color {}

        OutlineBorder {
            radius: _track.radius
            outlineWidth: 1
            outlineColor: root._lit ? "transparent" : Theme.withAlpha(Theme.text, root.highlighted ? 0.34 : 0.24)
            ColorFade on outlineColor {}
        }

        Rectangle {
            id: _knob
            readonly property real _l: root._leftTo + _left.value
            readonly property real _r: root._rightTo + _right.value
            // as far across as the knob's middle is, so its height grows on the way and not at the end of it
            readonly property real _across: Math.max(0, Math.min(1,
                ((_l + _r) / 2 - root._h / 2) / Math.max(1, root._w - root._h)))
            readonly property real _inset: Metrics.devicePx(root._insetOff + (root._insetOn - root._insetOff) * _across, root._dpr)
            x: Metrics.devicePx(Math.max(1, _l), root._dpr)
            y: _inset
            width: Math.max(height, Metrics.devicePx(Math.min(root._w - 1, _r), root._dpr) - x)
            height: root._h - _inset * 2
            radius: Theme.capsuleRadius(height)
            antialiasing: true
            color: root._lit ? root._litKnob
                : Theme.blend(Theme.menuControl, Theme.text, root.pressed || root.highlighted ? 0.62 : 0.48)
            ColorFade on color {}
        }
    }
}
