import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

// a level under the hand: value, input and springs, with nothing drawn. SliderTrack draws it slim, LevelBar tall.
// The number is always the real one; the springs move only where the handle is seen
Item {
    id: root

    property real value: 0
    property real min:   0
    property real max:   1
    property real step:  0.05
    // a continuous track can use a useful key/wheel increment without snapping pointer drags
    property real nudgeStep: 0
    // a value worth finding again, such as a setting's default: a drag passing close lands on it. NaN for none
    property real detent: NaN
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
    property bool animate: true
    property string accessibleName: ""
    property string accessibleValueText: ""
    property real hitPad: 10
    // past the ends too: a handle at 0 or 100% is as easy to pick up as one in the middle
    property real hitSide: 6
    // from the start of the track up to here a click is not a level but a press on what stands there, as LevelBar's
    // glyph; a drag begun there moves the level from where it is
    property real tapZone: 0
    // half of what is drawn at the level, so that at an end it stays inside the track
    property real endInset: 0
    property real corner: Theme.radiusControl
    // it stands on its end, turned there by what draws it: 100% is up, and Up and Down are its own
    property bool upright: false
    readonly property bool ownArrows: root.upright

    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    readonly property real dpr: root._dpr
    readonly property bool hovered: _ma.containsMouse
    readonly property real _railWidth: Math.max(1, Metrics.devicePx(root.width, root._dpr) - root.endInset * 2)
    readonly property real _thumbCenter: root.endInset + root._railWidth * root._ratio
    // where on the handle the press landed, so grabbing it off centre does not jump the value
    property real _grab: 0

    // what a drawing reads: where the level is seen, how far each end of the track has been pulled, and the hand on it
    readonly property real at: root._inTrack(root._place + _slip.value) + root._stretch
    readonly property real trackStart: root._pulledEnd < 0 ? root._stretch : 0
    readonly property real trackEnd: Metrics.devicePx(root.width, root._dpr) + (root._pulledEnd > 0 ? root._stretch : 0)
    // thinner by this much on each side while longer
    readonly property real thinned: Metrics.devicePx(Math.min(0.8, Math.abs(root._stretch) * 0.15), root._dpr)
    property real held: root.dragging ? 1 : 0
    MotionBehavior on held {
        id: _heldMotion
        gate: root.animate
        NumberAnimation { duration: _heldMotion.targetValue > 0.5 ? Motion.press : Motion.hoverOut; easing.type: Easing.OutCubic }
    }
    // a drag holds the handle at the pointer, between the value's steps; NaN leaves it where the value is
    property real _hold: NaN
    readonly property real _place: isNaN(root._hold) ? root._thumbCenter : root._hold
    function _inTrack(p: real): real { return Math.max(root.endInset, Math.min(root.endInset + root._railWidth, p)) }
    readonly property real _past: root._place + _slip.value - root._inTrack(root._place + _slip.value)
    readonly property bool _springs: root.animate && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
    // a track gives up to 12 px, less for every pixel more: 4 for the first 10, 8 by 40
    readonly property real _stretch: _recoil.value + (root._springs && root._past !== 0
        ? Math.sign(root._past) * 12 * (1 - 1 / (Math.abs(root._past) * 0.55 / 12 + 1)) : 0)
    property int _pulledEnd: 1
    on_PastChanged: if (root._past !== 0) root._pulledEnd = root._past > 0 ? 1 : -1

    // every change that is not the hand's own is travelled: the handle keeps its place on screen and springs to the new one
    SpringGlide { id: _slip; target: 0; gate: root.animate; precision: 0.25; spring: Motion.springTravel.spring; damping: Motion.springTravel.damping }
    SpringGlide { id: _recoil; target: 0; gate: root.animate; precision: 0.25; spring: Motion.springRecoil.spring; damping: Motion.springRecoil.damping }
    property real _lastRatio: 0
    property bool _built: false
    // under a pixel or two there is nothing to see: a playing track's second-by-second creep starts no spring
    function _travel(by: real): void {
        if (root._built && (_slip.running || Math.abs(by) >= 1.5)) _slip.displace(by, 0)
    }
    on_RatioChanged: {
        // worked out here: _thumbCenter may not have heard of the change yet
        const by = root._railWidth * (root._lastRatio - root._ratio)
        root._lastRatio = root._ratio
        if (isNaN(root._hold)) root._travel(by)
    }
    function _holdAt(p: real): void {
        const from = root._inTrack(root._place)
        const pulled = root._stretch
        root._hold = p
        root._travel(from - root._inTrack(root._place))
        if (isNaN(p) && pulled !== 0) _recoil.displace(pulled - root._stretch, 0)
    }
    // a step that has nowhere left to go is felt once, not on every notch of the wheel
    property bool _endFelt: false
    on_ShownValueChanged: root._endFelt = false
    function _feelEnd(direction: int): void {
        if (root._endFelt) return
        root._endFelt = true
        root._pulledEnd = direction
        _recoil.displace(0, direction * 145)
    }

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
    signal zoneTapped()

    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.description: root.accessibleValueText
    Accessible.focusable: root._canInteract
    Accessible.onIncreaseAction: root.nudge(1, 1)
    Accessible.onDecreaseAction: root.nudge(-1, 1)
    KeyboardFocus {
        interactive: root._canInteract
        radius: root.corner
        upright: root.upright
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
    Component.onCompleted: {
        root._previousWheelKey = root.wheelKey
        root._lastRatio = root._ratio
        root._built = true
    }

    function cancelInteraction(): void {
        Scroll.resetControl(root.wheelKey)
        if (!root.dragging && !root._stepPending) return
        root._letGo()
        root._stepPending = false
        root._shownValue = root.value
    }

    readonly property real _ratio: max > min
        ? Math.max(0, Math.min(1, (_shownValue - min) / (max - min))) : 0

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
        if (v === root.detent) return v
        return step > 0 ? Math.round((min + Math.round((v - min) / step) * step) * 1e6) / 1e6 : v
    }
    function _posToVal(px: real): real {
        if (width <= 0) return min
        const ratio = Math.max(0, Math.min(1,
            (px - root.endInset) / root._railWidth))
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
    // where across the track, for a tap zone with two things in it
    property real _pressY: 0
    // where across it the hand is, from 0 to 1; the middle for a key, or a change from elsewhere
    readonly property real across: _ma.containsMouse || root.dragging
        ? Math.max(0, Math.min(1, (_ma.mouseY + _ma.y) / Math.max(1, root.height))) : 0.5
    property bool _heldStill: false
    function _press(px: real): void {
        if (!root._canInteract) return
        root._gestureActive = true
        root._gestureChanged = root._stepPending
        root._stepPending = false
        const off = px - root._thumbCenter
        const onHandle = Math.abs(off) <= 9 || px < root.tapZone
        root._grab = onHandle ? off : 0
        root._pressX = px
        root._heldStill = onHandle
        if (onHandle) return
        root._holdAt(px)
        root._valueFrom(px)
    }
    function _valueFrom(p: real): void {
        const near = isFinite(root.detent) && root.max > root.min
            && Math.abs(p - root.endInset - root._railWidth * (root.detent - root.min) / (root.max - root.min)) <= 6
        root._setFromUser(near ? root.detent : root._posToVal(p))
    }
    function _drag(px: real): void {
        if (!root.dragging || !root._canInteract) return
        // a hand resting on the handle wobbles a pixel or two without meaning to move it
        if (root._heldStill && Math.abs(px - root._pressX) < 3) return
        root._heldStill = false
        // no spring between them: the handle is where the hand is
        root._hold = px - root._grab
        root._valueFrom(root._hold)
    }
    function _letGo(): void {
        if (!isNaN(root._hold)) root._holdAt(NaN)
        root._gestureActive = false
        root._gestureChanged = false
        root._heldStill = false
        root._grab = 0
    }
    function _release(): void {
        if (!root.dragging) return
        const commit = root._gestureChanged && root.commitOnRelease && root._canInteract
        const tapped = root._heldStill && root._pressX < root.tapZone
        root._letGo()
        if (commit) root.changed(root._shownValue)
        // the backing value can stay put after a rejected or clamped request, so there may be no change signal
        root._shownValue = root.value
        if (tapped) root.zoneTapped()
    }
    function nudge(dir: int, mult: int): void {
        if (!root._canInteract || root.dragging) return
        const steps = dir * mult
        if (steps === 0) return
        if (steps > 0 ? root._shownValue >= root.max : root._shownValue <= root.min) { root._feelEnd(steps > 0 ? 1 : -1); return }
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

    MouseArea {
        id: _ma
        enabled: root._canInteract
        anchors.fill: parent
        anchors.topMargin:    -root.hitPad
        anchors.bottomMargin: -root.hitPad
        anchors.leftMargin:   -root.hitSide
        anchors.rightMargin:  -root.hitSide
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // hold the grab or the Flickable steals a quick press and snaps the value to the edge
        preventStealing: true
        onPressed: (mouse) => { root._pressY = mouse.y + y; root._press(mouse.x + x) }
        onPositionChanged: (mouse) => { if (pressed) root._drag(mouse.x + x) }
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
