pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property int  notch: 120
    readonly property int  resetMs: 180
    readonly property int  controlTouchpadNotch: 60
    readonly property real touchpadPixelScale: 8.0
    readonly property int  controlTouchpadMinStepMs: 30
    readonly property real horizontalRejectRatio: 1.25
    readonly property int  pageLatchMs: 400
    readonly property int  sliderRestMs: 300

    property var _accums: Object.create(null)
    property var _expires: Object.create(null)
    property var _lastSteps: Object.create(null)
    property var _directions: Object.create(null)
    // a plain field, so stamping it on every scrolled frame notifies nothing
    readonly property var _page: ({ movedAt: 0 })

    // scrollers call this only while the user moves them: a reveal, a clamp or an animated scroll is no gesture to yield to
    function notePageMoved(): void {
        root._page.movedAt = Date.now()
    }

    // a wheel gesture that is scrolling the page keeps scrolling it when a slider passes under the pointer.
    // Asking renews a latch already held, so wheeling on at the page's end nudges nothing, but a hover that
    // has not rested starts none: the slider takes the gesture as soon as the hover rests
    function wheelBelongsToPage(hoveredSince: real): bool {
        const now = Date.now()
        const pageAge = now - root._page.movedAt
        if (pageAge >= 0 && pageAge < root.pageLatchMs) {
            root._page.movedAt = now
            return true
        }
        const hoverAge = now - hoveredSince
        return hoverAge >= 0 && hoverAge < root.sliderRestMs
    }

    // natural scrolling flips the delta; a level keeps "up means more", as Qt's own sliders do
    function processLevelWheel(event, key: string): int {
        const n = root.processControlWheel(event, key)
        if (n !== 0) root.noteTurned(key.split(":")[0])
        return event && event.inverted ? -n : n
    }
    // the level a wheel last turned or a click muted, by its key's first word: "audio", "brightness" and "microphone" are
    // the bar's pills
    readonly property var _turned: ({ kind: "", at: 0 })
    function noteTurned(kind: string): void {
        root._turned.kind = kind
        root._turned.at = Date.now()
    }
    // long enough for the output to read its new level back, and shorter than a hand takes from the mouse to a key
    function justTurned(kind: string): bool {
        const age = Date.now() - root._turned.at
        return root._turned.kind === kind && age >= 0 && age < 300
    }

    function processControlWheel(event, key: string): int {
        if (!event) return 0
        if (event.phase === Qt.ScrollBegin) _forgetKey(key)
        const finished = event.phase === Qt.ScrollEnd
        const touchpad = isTouchpad(event)
        const axes = _wheelAxes(event, touchpad)
        if (Math.abs(axes.x) > Math.abs(axes.y) * horizontalRejectRatio) {
            _forgetKey(key)
            return 0
        }
        if (!axes.y) {
            if (finished) _forgetKey(key)
            return 0
        }
        const steps = _processDelta(
            axes.y, key,
            touchpad ? controlTouchpadNotch : notch,
            touchpad ? 1 : 2,
            touchpad ? controlTouchpadMinStepMs : 0
        )
        if (finished) _forgetKey(key)
        return steps
    }

    // a tray app steps once per Scroll call, so a touchpad's stream of small deltas has to arrive as whole notches
    function processTrayWheel(event, key: string): var {
        if (!event) return { steps: 0, horizontal: false }
        if (event.phase === Qt.ScrollBegin) root.resetTray(key)
        const touchpad = isTouchpad(event)
        const axes = _wheelAxes(event, touchpad)
        const horizontal = Math.abs(axes.x) > Math.abs(axes.y)
        const result = {
            steps: _processDelta(
                horizontal ? axes.x : axes.y, key + (horizontal ? ":h" : ":v"),
                touchpad ? controlTouchpadNotch : notch,
                touchpad ? 1 : 2,
                touchpad ? controlTouchpadMinStepMs : 0),
            horizontal: horizontal
        }
        // a zero-delta end has no axis of its own; retire both remainders
        if (event.phase === Qt.ScrollEnd) root.resetTray(key)
        return result
    }

    function _processDelta(deltaY: real, key: string, threshold: real, maxSteps: int, minStepMs: int): int {
        if (!deltaY) return 0
        const now = Date.now()
        // a busy event loop can deliver input before the cleanup timer fires. Expired gestures must still start without the previous remainder
        if (_expires[key] !== undefined && root._gestureExpired(_expires[key], now)) _forgetKey(key)
        const previous = _accums[key] || 0
        // a complete notch leaves no remainder, so direction must survive separately
        const reversed = (_directions[key] || 0) * deltaY < 0
        _directions[key] = Math.sign(deltaY)
        if (reversed) delete _lastSteps[key]
        const last = reversed ? 0 : (_lastSteps[key] || 0)
        const cur = (reversed ? 0 : previous) + deltaY

        const notches = Math.trunc(cur / threshold)
        if (notches === 0) {
            _accums[key] = cur
            _restartTimer(key)
            return 0
        }

        if (minStepMs > 0 && last > 0 && now - last < minStepMs) {
            _accums[key] = cur
            _restartTimer(key)
            return 0
        }

        const emitted = Math.max(-maxSteps, Math.min(maxSteps, notches))
        // consume the whole burst even when capped; only a fractional notch carries over
        _accums[key]    = cur - notches * threshold
        _lastSteps[key] = now
        _restartTimer(key)
        return emitted
    }

    function _wheelAxes(event, touchpad: bool): var {
        if (touchpad && event.pixelDelta && (event.pixelDelta.y || event.pixelDelta.x))
            return { x: event.pixelDelta.x * touchpadPixelScale, y: event.pixelDelta.y * touchpadPixelScale }
        return { x: event.angleDelta ? event.angleDelta.x : 0, y: event.angleDelta ? event.angleDelta.y : 0 }
    }

    function isTouchpad(event): bool {
        if (!event || !event.device) return false
        return event.device.type === PointerDevice.TouchPad
    }

    function _restartTimer(key: string): void {
        root._expires[key] = Date.now() + root.resetMs
        if (!_cleanup.running) {
            _cleanup.interval = root.resetMs
            _cleanup.start()
        }
    }

    function resetControl(key: string): void {
        if (key.length > 0) root._forgetKey(key)
    }

    function resetTray(key: string): void {
        root.resetControl(key + ":h")
        root.resetControl(key + ":v")
    }

    function _forgetKey(key: string): void {
        delete root._accums[key]
        delete root._lastSteps[key]
        delete root._directions[key]
        delete root._expires[key]
    }

    function _gestureExpired(expiry: real, now: real): bool {
        // every expiry is one reset interval ahead; anything further came from a clock that went back
        return !isFinite(expiry) || expiry <= now || expiry - now > root.resetMs
    }

    // return the time until the next expiry; zero means there is no work left
    function _expireKeys(now: real): int {
        let next = Infinity
        for (const key in root._expires) {
            const expiry = root._expires[key]
            if (root._gestureExpired(expiry, now)) root._forgetKey(key)
            else next = Math.min(next, expiry)
        }
        return isFinite(next) ? Math.max(1, Math.ceil(next - now)) : 0
    }

    Timer {
        id: _cleanup
        onTriggered: {
            const delay = root._expireKeys(Date.now())
            if (delay > 0) {
                interval = delay
                start()
            }
        }
    }
}
