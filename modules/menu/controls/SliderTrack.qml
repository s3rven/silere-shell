import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property real value: 0
    property real min:   0
    property real max:   1
    property real step:  0.05
    // a continuous track can use a useful key/wheel increment without snapping pointer drags
    property real nudgeStep: 0
    // qt's accessible value interface reads these exact names
    readonly property real minimumValue: root.min
    readonly property real maximumValue: root.max
    readonly property real stepSize: root.step > 0
        ? root.step : root.nudgeStep > 0 && isFinite(root.nudgeStep)
            ? root.nudgeStep : Math.max(0.01, (root.max - root.min) / 100)
    property string wheelKey: ""
    property string _previousWheelKey: ""
    property bool wheelNeedsRest: false
    property bool commitOnRelease: false
    // changing the device or track invalidates an unfinished gesture
    property string interactionKey: ""
    property bool interactive: true
    property bool showThumb: true
    property bool hoverGrow: true
    property bool animate: true
    property bool wavy: false
    property bool waveFlowing: false
    property real waveAmplitude: 2.5
    property var waveSwellSource: null
    property color trackColor: Theme.controlTrackFill(Theme.accent, false,
        _ma.containsMouse, _ma.pressed)
    property color trackOutlineColor: Theme.controlTrackLine(Theme.accent, false,
        _ma.containsMouse, _ma.pressed)
    property string accessibleName: ""
    property string accessibleValueText: ""
    property real hitPad: 10

    property real thumbWidth: 14
    property real thumbHeight: 14
    property real railHeight: 6

    // rail and handle on whole device pixels: at 1.25 a 14px handle and a 6px rail land on half pixels and fringe
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    readonly property real _thumbW: Metrics.devicePx(root.thumbWidth, _dpr)
    readonly property real _thumbH: Metrics.devicePx(root.thumbHeight, _dpr)
    readonly property real _railH: Metrics.devicePx(root.railHeight, _dpr)
    readonly property real _railInset: root.showThumb ? Metrics.devicePx(root._thumbW / 2, _dpr) : 0
    readonly property real _railWidth: Math.max(1, Metrics.devicePx(root.width, _dpr) - root._railInset * 2)
    readonly property real _thumbCenter: root._railInset + root._railWidth * root._ratio
    // where on the handle the press landed, so grabbing it off centre does not jump the value
    property real _grab: 0

    implicitHeight: Math.max(root._railH, root._thumbH)
    transform: PixelSnap { item: root; dpr: root._dpr }

    readonly property real shownValue: _shownValue
    readonly property bool dragging: root._gestureActive
    readonly property bool previewing: root.dragging || root._stepPending
    property bool _gestureActive: false
    property bool _gestureChanged: false
    readonly property bool _canInteract: root.enabled && root.visible && root.interactive
    property real _shownValue: value
    property real _hoveredSince: 0

    signal changed(real value)

    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.description: root.accessibleValueText
    Accessible.focusable: root._canInteract
    Accessible.onIncreaseAction: root.nudge(1, 1)
    Accessible.onDecreaseAction: root.nudge(-1, 1)
    KeyboardFocus {
        interactive: root._canInteract
        adjustable: true
        // on the way down a page, Down once lowered the volume it had only come to pass
        listNavigation: true
        onStepped: (direction, multiplier) => { root._keyHeld = true; root.nudge(direction, multiplier) }
        onBounded: maximum => { root._keyHeld = true; if (root._canInteract && !root.dragging) root._setFromUser(maximum ? root.max : root.min) }
    }
    Keys.onReleased: event => { if (!event.isAutoRepeat) { root._keyHeld = false; _stepRest.restart() } }
    onActiveFocusChanged: if (!root.activeFocus) { root._keyHeld = false; _stepRest.restart() }

    // committing on release, a step applies once steps rest with no key held: a held key pauses before it repeats
    property bool _stepPending: false
    property bool _keyHeld: false
    Timer { id: _stepRest; interval: Scroll.sliderRestMs; onTriggered: root._settleSteps() }
    function _settleSteps(): void {
        if (!root._stepPending || root._keyHeld) return
        root._stepPending = false
        root.changed(root._shownValue)
        root._shownValue = root.value
    }

    onValueChanged: if (!root.dragging && !root._stepPending) _shownValue = value
    onInteractionKeyChanged: root.cancelInteraction()
    onWheelKeyChanged: {
        Scroll.resetControl(root._previousWheelKey)
        root._previousWheelKey = root.wheelKey
        root.cancelInteraction()
    }
    onMinChanged: root.cancelInteraction()
    onMaxChanged: root.cancelInteraction()
    onStepChanged: root.cancelInteraction()
    // a key or wheel step already taken still lands: Escape or a closing fold inside the rest otherwise dropped it
    on_CanInteractChanged: if (!root._canInteract) {
        _stepRest.stop()
        root._keyHeld = false
        root._settleSteps()
        root.cancelInteraction()
    }
    Component.onCompleted: root._previousWheelKey = root.wheelKey

    function cancelInteraction(): void {
        Scroll.resetControl(root.wheelKey)
        if (!root.dragging && !root._stepPending) return
        root._gestureActive = false
        root._gestureChanged = false
        root._stepPending = false
        root._grab = 0
        root._shownValue = root.value
    }

    readonly property real _ratio: max > min
        ? Math.max(0, Math.min(1, (_shownValue - min) / (max - min))) : 0

    readonly property int _stopCount: {
        if (root.wavy || !(root.step > 0) || !(root.max > root.min)) return 0
        const n = (root.max - root.min) / root.step
        return n <= 12 ? Math.max(0, Math.ceil(n - 0.000001) - 1) : 0
    }
    // same parity as the rail in device px, or the dot lands half a pixel off its centre line
    readonly property real _stopSize: {
        const rail = Math.round(root.railHeight * root._dpr)
        let d = Math.max(2, Math.round(2 * root._dpr))
        if ((rail - d) % 2 !== 0) d = d > 2 ? d - 1 : d + 1
        return d / root._dpr
    }

    function _clamp(v: real): real {
        const number = Number(v)
        return isFinite(number) ? Math.max(min, Math.min(max, number)) : min
    }
    // 0.5 + 28 * 0.05 is 1.9000000000000001; round off the float residue or it lands in settings.json
    function _snap(v: real): real {
        if (!isFinite(v)) return v
        // the bounds stay reachable when the range ends between grid steps
        if (v <= min) return min
        if (v >= max) return max
        return step > 0 ? Math.round((min + Math.round((v - min) / step) * step) * 1e6) / 1e6 : v
    }
    function _posToVal(px: real): real {
        if (width <= 0) return min
        const ratio = Math.max(0, Math.min(1,
            (px - root._railInset) / root._railWidth))
        return _clamp(_snap(min + ratio * (max - min)))
    }
    function _setFromUser(v: real): void {
        const next = _clamp(_snap(v))
        if (Math.abs(next - _shownValue) < 0.000001) return
        _shownValue = next
        if (root.dragging) root._gestureChanged = true
        if (!commitOnRelease) changed(next)
        else if (!root.dragging) {
            root._stepPending = true
            _stepRest.restart()
        }
    }
    // grabbing the handle only picks it up: the value moves once the pointer does. A reading off the step grid,
    // such as a volume another app set to 67%, otherwise snapped to 65% on a plain click of the handle
    property real _pressX: 0
    property bool _heldStill: false
    function _press(px: real): void {
        if (!root._canInteract) return
        root._gestureActive = true
        root._gestureChanged = root._stepPending
        root._stepPending = false
        const off = px - root._thumbCenter
        const onHandle = root.showThumb && Math.abs(off) <= root._thumbW / 2 + 2
        root._grab = onHandle ? off : 0
        root._pressX = px
        root._heldStill = onHandle
        if (!onHandle) root._setFromUser(root._posToVal(px))
    }
    function _drag(px: real): void {
        if (!root.dragging || !root._canInteract) return
        // a hand resting on the handle wobbles a pixel or two without meaning to move it
        if (root._heldStill && Math.abs(px - root._pressX) < 3) return
        root._heldStill = false
        root._setFromUser(root._posToVal(px - root._grab))
    }
    function _release(): void {
        if (!root.dragging) return
        const commit = root._gestureChanged && root.commitOnRelease && root._canInteract
        root._gestureActive = false
        root._gestureChanged = false
        if (commit) root.changed(root._shownValue)
        // the backing value can stay put after a rejected or clamped request, so there may be no change signal
        root._shownValue = root.value
    }
    function nudge(dir: int, mult: int): void {
        if (!root._canInteract || root.dragging) return
        const steps = dir * mult
        if (steps === 0) return
        let next = _shownValue + steps * root.stepSize
        if (root.step > 0) {
            // an uneven endpoint is one stop beyond the grid, not a full step
            // beyond it: 1 -> 0.9 -> 0.6 when the increment is 0.3
            const at = (_shownValue - root.min) / root.step
            const base = steps > 0 ? Math.floor(at + 0.000001) : Math.ceil(at - 0.000001)
            next = root.min + (base + steps) * root.step
        }
        _setFromUser(next)
    }

    // a dimmed row fades each piece on its own, so the rail's outline and the fill's round end showed through the
    // handle; drawn as one layer, the handle stays solid. Only while it cannot be used, so a live track costs nothing.
    // The layer sits on this child, not the track: on the snapped track its texture took the unsnapped fraction of a
    // pixel and drew a row taller at 1.25
    Item {
        width: Metrics.devicePx(root.width, root._dpr)
        height: Metrics.devicePx(root.height, root._dpr)
        layer.enabled: root.visible && root.showThumb && !root._canInteract

        WaveLine {
            visible: root.wavy
            x: root._railInset
            width: root._railWidth
            // fixed, so the amplitude easing to flat never resizes the faded layer
            height: Metrics.snap4Up(root._railH + 7)
            y: Math.round((root.height - height) / 2)
            value: root._ratio
            endInset: root.showThumb ? root._thumbW / 2 + 3 : 0
            thickness: root._railH
            amplitude: root.waveAmplitude
            swellSource: root.waveSwellSource
            wavelength: 16
            waveOpacity: 0.85
            flowing: root.waveFlowing
            color: Theme.controlTrackFill(Theme.accent, true, _ma.containsMouse, _ma.pressed)
            trackColor: root.trackColor
        }

        Rectangle {
            id: _rail
            visible: !root.wavy
            x: root._railInset
            y: Metrics.devicePx((root.height - root._railH) / 2, root._dpr)
            width: root._railWidth
            height: root._railH
            radius: Theme.capsuleRadius(height); antialiasing: true
            color: root.trackColor
            ColorFade on color { gate: root.animate }

            Rectangle {
                id: _fill
                // whole device px, or the fill edge slides out from under the rounded handle x
                width: Metrics.devicePx(parent.width * root._ratio, root._dpr)
                height: parent.height
                radius: parent.radius
                antialiasing: true
                color: Theme.controlTrackFill(Theme.accent, true,
                    _ma.containsMouse, _ma.pressed)
                ColorFade on color { gate: root.animate }
                MotionBehavior on width {
                    gate: root.animate && !_ma.pressed
                    NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
                }
            }

            Repeater {
                model: root._stopCount
                Rectangle {
                    required property int index
                    readonly property real _at: _rail.width * (index + 1) * root.step / (root.max - root.min)
                    width: root._stopSize
                    height: root._stopSize
                    x: Metrics.devicePx(_at - width / 2, root._dpr)
                    y: Metrics.devicePx((_rail.height - height) / 2, root._dpr)
                    radius: width / 2
                    antialiasing: true
                    // read off the fill's animated edge, so a stop changes tone as the fill reaches it
                    color: _at <= _fill.width
                        ? Theme.withAlpha(Theme.menuControlSolid, 0.55)
                        : Theme.swatchEdge
                }
            }

            OutlineBorder {
                radius: _rail.radius
                outlineWidth: 1
                outlineColor: root.trackOutlineColor
                ColorFade on outlineColor { gate: root.animate }
            }
        }

        SliderHandle {
            visible: root.showThumb
            width: root._thumbW; height: root._thumbH
            y: Metrics.devicePx((root.height - height) / 2, root._dpr)
            x: Metrics.devicePx(root._thumbCenter - width / 2, root._dpr)
            hovered: _ma.containsMouse
            pressed: _ma.pressed
            hoverGrow: root.hoverGrow
            animate: root.animate
            fillColor: Theme.sliderKnobFill(Theme.accent,
                root.hoverGrow && _ma.containsMouse, _ma.pressed)
            MotionBehavior on x {
                gate: root.animate && !_ma.pressed
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }
        }
    }

    MouseArea {
        id: _ma
        enabled: root._canInteract
        anchors.fill: parent
        anchors.topMargin:    -root.hitPad
        anchors.bottomMargin: -root.hitPad
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // hold the grab or the Flickable steals a quick press and snaps the value to the edge
        preventStealing: true
        onPressed: (mouse) => root._press(mouse.x)
        onPositionChanged: (mouse) => { if (pressed) root._drag(mouse.x) }
        onReleased:        root._release()
        onCanceled:        root.cancelInteraction()
        onContainsMouseChanged: if (containsMouse) root._hoveredSince = Date.now()
        onWheel: (wheel) => {
            const since = !root.wheelNeedsRest ? 0
                : containsMouse ? root._hoveredSince : Date.now()
            if (root.wheelKey === "" || Scroll.wheelBelongsToPage(since)) {
                wheel.accepted = false; return
            }
            const n = Scroll.processLevelWheel(wheel, root.wheelKey)
            if (n !== 0) root.nudge(n, 1)
        }
    }
}
