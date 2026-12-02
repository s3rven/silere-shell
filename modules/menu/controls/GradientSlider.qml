import QtQuick
import QtQuick.Shapes
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property real position: 0
    property color thumbColor: Theme.accent
    property bool interactive: true
    property real displayScale: 360
    // hue is a circle, saturation is not: one wraps past the end, the other stops
    property bool wraps: true
    property string wheelKey: "accent-hue"
    property string _previousWheelKey: ""
    property string accessibleName: ""
    property string accessibleValueText: String(root.value)

    property Gradient trackGradient: null
    // hue as a ring, clockwise from the top: the track is a circle and the handle rides it. A Gradient cannot be bent
    // round a circle, so the ring takes its colour at a position instead
    property bool round: false
    property var ringColor: p => "transparent"

    readonly property real value: root.wraps
        ? Math.round(_wrapped(position) * displayScale) % displayScale
        : Math.round(_clamped(position) * displayScale)
    readonly property real stepSize: 1
    readonly property real minimumValue: 0
    readonly property real maximumValue: root.wraps ? root.displayScale - 1 : root.displayScale
    readonly property bool dragging: _mouse.pressed
    readonly property bool _canInteract: root.enabled && root.visible && root.interactive
    property real _hoveredSince: 0

    signal picked(real position)

    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.description: root.accessibleValueText
    Accessible.focusable: root._canInteract
    Accessible.onIncreaseAction: root._nudge(1, 1)
    Accessible.onDecreaseAction: root._nudge(-1, 1)
    KeyboardFocus {
        radius: root.round ? root.width / 2 : Theme.radiusControl
        interactive: root._canInteract
        adjustable: true
        onStepped: (direction, multiplier) => root._nudge(direction, multiplier)
        onBounded: maximum => {
            if (root._canInteract && !root.dragging) root.picked(maximum ? root.maximumValue / root.displayScale : 0)
        }
    }

    width: parent ? parent.width : 0
    implicitHeight: root.round ? root.width : 20
    height: implicitHeight
    // rail and handle on whole device pixels, like SliderTrack
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    readonly property real _thumbCenter: _track.x + root._clamped(root.position) * _track.width
    // the ring's centre line, so the handle stays inside the box at every angle
    readonly property real _ringR: (root.width - _thumb.width) / 2
    readonly property real _angle: 2 * Math.PI * root._clamped(root.position)
    readonly property point _thumbAt: root.round
        ? Qt.point(root.width / 2 + root._ringR * Math.sin(root._angle), root.height / 2 - root._ringR * Math.cos(root._angle))
        : Qt.point(root._thumbCenter, root.height / 2)
    property real _grab: 0
    property real _pressX: 0
    property real _pressY: 0
    property bool _heldStill: false
    transform: PixelSnap { item: root; dpr: root._dpr }
    opacity: root.enabled && root.interactive ? 1.0 : Theme.disabledOpacity

    function _wrapped(p: real): real {
        return ((p % 1) + 1) % 1
    }
    function _clamped(p: real): real {
        const top = root.wraps ? (root.displayScale - 1) / root.displayScale : 1
        return Math.max(0, Math.min(top, p))
    }
    function _nudge(dir: int, mult: int): void {
        if (!root._canInteract || root.dragging) return
        const next = root.position + dir * root.stepSize * mult / root.displayScale
        root.picked(root.wraps ? root._wrapped(next) : root._clamped(next))
    }
    MotionBehavior on opacity {
        NumberAnimation { duration: Motion.fast }
    }

    on_CanInteractChanged: if (!root._canInteract) {
        root._grab = 0
        Scroll.resetControl(root.wheelKey)
    }
    onWheelKeyChanged: {
        Scroll.resetControl(root._previousWheelKey)
        root._previousWheelKey = root.wheelKey
        Scroll.resetControl(root.wheelKey)
    }
    Component.onCompleted: root._previousWheelKey = root.wheelKey

    function _pickAt(mx: real): void {
        if (!root._canInteract) return
        root.picked(root._clamped((mx - _track.x) / Math.max(1, _track.width)))
    }
    // the position under a point on the ring: 0 at the top, growing clockwise
    function _ringPos(mx: real, my: real): real {
        return root._wrapped(Math.atan2(mx - root.width / 2, root.height / 2 - my) / (2 * Math.PI))
    }

    // as SliderTrack: dimmed piece by piece, the rail showed through the handle, so a strip that cannot be used is
    // one layer, on this child because the snapped root would draw it a row taller at 1.25
    Item {
        width: Metrics.devicePx(root.width, root._dpr)
        height: Metrics.devicePx(root.height, root._dpr)
        layer.enabled: root.visible && !root._canInteract

        Rectangle {
            id: _track
            visible: !root.round
            x: Metrics.devicePx(_thumb.width / 2, root._dpr)
            y: Metrics.devicePx((parent.height - height) / 2, root._dpr)
            width: Math.max(1, Metrics.devicePx(parent.width, root._dpr) - 2 * x)
            height: Metrics.devicePx(6, root._dpr)
            radius: Theme.capsuleRadius(height)
            antialiasing: true
            gradient: root.trackGradient

            // the grey end of the intensity rail would otherwise dissolve into the card
            OutlineBorder {
                radius: _track.radius
                outlineWidth: 1
                outlineColor: Theme.controlTrackLine(Theme.accent, false,
                    _mouse.containsMouse, _mouse.pressed)
                ColorFade on outlineColor {}
            }
        }

        // a band through the handle's centre, a little narrower than it, the way the strip sits under its handle
        Shape {
            id: _ring
            anchors.fill: parent
            visible: root.round
            preferredRendererType: Shape.CurveRenderer
            readonly property real _outer: root._ringR + 5
            readonly property real _inner: root._ringR - 5

            ShapePath {
                strokeWidth: -1
                fillRule: ShapePath.OddEvenFill
                // stops run counter-clockwise from the angle, so each one takes the colour that far back from the top
                fillGradient: ConicalGradient {
                    centerX: root.width / 2
                    centerY: root.height / 2
                    angle: 90
                    GradientStop { position: 0 / 6; color: root.ringColor(0) }
                    GradientStop { position: 1 / 6; color: root.ringColor(5 / 6) }
                    GradientStop { position: 2 / 6; color: root.ringColor(4 / 6) }
                    GradientStop { position: 3 / 6; color: root.ringColor(3 / 6) }
                    GradientStop { position: 4 / 6; color: root.ringColor(2 / 6) }
                    GradientStop { position: 5 / 6; color: root.ringColor(1 / 6) }
                    GradientStop { position: 6 / 6; color: root.ringColor(0) }
                }
                PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: _ring._outer; radiusY: _ring._outer; sweepAngle: 360 }
                PathMove { x: root.width / 2 + _ring._inner; y: root.height / 2 }
                PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: _ring._inner; radiusY: _ring._inner; sweepAngle: 360 }
            }
        }

        SliderHandle {
            id: _thumb
            width: Metrics.devicePx(16, root._dpr)
            height: width
            y: Metrics.devicePx(root._thumbAt.y - height / 2, root._dpr)
            x: Metrics.devicePx(root._thumbAt.x - width / 2, root._dpr)
            fillColor: root.thumbColor
            // the fill is the colour beneath it, so only a solid ring separates the handle from the rail
            outlineWidth: 2
            outlineColor: Theme.withAlpha(Theme.text,
                ShellSettings.highContrast || _mouse.containsMouse || _mouse.pressed ? 0.95 : 0.8)
            hovered: _mouse.containsMouse
            pressed: _mouse.pressed

            // round, x and y would glide along a chord through the middle
            MotionBehavior on x { gate: !_mouse.pressed && !root.round; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        id: _mouse
        enabled: root._canInteract
        anchors.fill: parent
        anchors.topMargin: root.round ? 0 : -8
        anchors.bottomMargin: root.round ? 0 : -8
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        hoverEnabled: true
        onContainsMouseChanged: if (containsMouse) root._hoveredSince = Date.now()
        onWheel: (wheel) => {
            if (Scroll.wheelBelongsToPage(containsMouse ? root._hoveredSince : Date.now())) {
                wheel.accepted = false; return
            }
            const n = Scroll.processLevelWheel(wheel, root.wheelKey)
            if (n !== 0) root._nudge(n, 1)
        }

        // as SliderTrack: grabbing the handle only picks it up, so a click on it does not rewrite the accent
        // with a hue a rounding step away, and a hand resting on it may wobble a pixel or two
        onPressed: mouse => {
            // round, the hole is not the ring: a press there neither picks nor grabs
            if (root.round && Math.abs(Math.hypot(mouse.x - root.width / 2, mouse.y - root.height / 2) - root._ringR)
                    > _thumb.width / 2 + 4) {
                mouse.accepted = false
                return
            }
            const onHandle = Math.hypot(mouse.x - root._thumbAt.x, root.round ? mouse.y - root._thumbAt.y : 0)
                <= _thumb.width / 2 + 2
            // round, the grab is an angle: the pointer's offset from the handle along the ring, the short way round
            const off = !onHandle ? 0
                : root.round ? root._wrapped(root._ringPos(mouse.x, mouse.y) - root.position + 0.5) - 0.5
                : mouse.x - root._thumbCenter
            root._grab = off
            root._pressX = mouse.x
            root._pressY = mouse.y
            root._heldStill = onHandle
            if (!onHandle) {
                if (root.round) root.picked(root._clamped(root._ringPos(mouse.x, mouse.y)))
                else root._pickAt(mouse.x)
            }
        }
        onPositionChanged: mouse => {
            if (!pressed || (root._heldStill
                    && Math.hypot(mouse.x - root._pressX, root.round ? mouse.y - root._pressY : 0) < 3)) return
            root._heldStill = false
            if (root.round) root.picked(root._clamped(root._wrapped(root._ringPos(mouse.x, mouse.y) - root._grab)))
            else root._pickAt(mouse.x - root._grab)
        }
    }
}
