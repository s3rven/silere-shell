pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"

// the content of a popup over its surface: the surface is a sibling drawn under it, so it can grow out of the
// clicked widget while the content waits, and the content never scales
Item {
    id: root

    property color color: Theme.popup
    property real radius: Theme.surfaceRadius
    readonly property Item surface: _surface
    // what a popup declares inside the card lands here, clipped to the surface while it grows or shrinks
    default property alias content: _inner.data
    readonly property Item contentItem: _inner
    required property var win
    required property bool open
    required property real anchorX
    // the clicked widget's width; 0 for a keybind or IPC open, which keeps the scale and slide
    property real anchorWidth: 0
    // clamp against the width the card is headed for, not the live one, or an animating width fights the x Behavior every frame
    property real targetWidth: width
    // the open page's own width, for a card whose pages differ in it: targetWidth is then the widest page's, which the
    // window keeps room for, so it never resizes under a page change
    property real placeWidth: targetWidth
    // once open such a card keeps its left edge from page to page, where the menu has its rail, and gives way to the left
    // only where the screen ends
    property bool keepsLeft: false
    property bool animateScale: true
    property bool scaleUniform: true
    property bool animatePlacement: true
    // a card whose width glides takes its x from that width each frame: an x glide of its own eased on another curve,
    // and the far edge of a widening tray menu swung back before it went out
    property bool placeFollowsWidth: false
    // a surface of its own, such as Settings: in the middle of the screen whatever edge the bar is on, clear of a
    // side bar, and it rises into place instead of leaving the bar. Its y is its own to set
    property bool centered: false

    signal closeFinished()

    property bool _transitionReady: false
    property bool _placementSettled: false
    property bool _hardClamping: false
    property bool _closing: false
    readonly property bool fullyShown: root.open && root._transitionReady
        && !_enterAnimation.running && !_morphIn.running && root.opacity >= 0.999
    // the content, or the surface still growing in or shrinking back into its widget
    readonly property bool drawn: root.opacity > 0.001 || _surface.opacity > 0.001
    // null while opaque: an empty region still overrides compositor blur rules
    readonly property Item blurItem: Theme.frosted && root.color.a < 1 && _surface.opacity > 0 ? _blurBox : null
    // a card that resizes while open gates its height motion on this: placed, revealed, and past
    // the settle, so the open itself is never animated as a resize
    readonly property bool geometryMotionReady: root.open && root._transitionReady
        && root._placementSettled
    // beside a side bar the card stands next to it: anchorX is then where the widget sits along the bar, a y
    readonly property bool barBottom: Metrics.barAtBottom
    readonly property bool _vertical: Metrics.barVertical
    readonly property bool _rightBar: Metrics.barOnRight
    readonly property real _originX: _vertical ? (_rightBar ? targetWidth : 0) : Math.max(0, Math.min(targetWidth, anchorX - x))
    readonly property real _originY: _vertical ? Math.max(0, Math.min(height, anchorX - y)) : barBottom ? height : 0
    // the card's slide and scale, for a sibling that mirrors them (its shadow)
    readonly property real motionOriginX: _originX
    readonly property real motionOriginY: _originY
    readonly property real motionTranslateX: _vertical && !centered ? edgeOffset : 0
    readonly property real motionTranslateY: _vertical && !centered ? 0 : edgeOffset
    // a card that does not scale uniformly scales only away from the bar
    readonly property real motionScaleX: _vertical || scaleUniform ? scaleAmt : 1
    readonly property real motionScaleY: !_vertical || scaleUniform ? scaleAmt : 1

    // an unmapped layer surface reports Qt's placeholder size — 100 while hidden, 500 for the
    // turn after show — so clamping against the window collapses the card while it is closed and
    // animates it back out on the next open. The screen stays correct the whole time
    readonly property real winW: win.screen ? win.screen.width : win.width
    readonly property real winH: win.screen ? win.screen.height : win.height

    property real _barInset: Metrics.barEdgeInset
    MotionBehavior on _barInset {
        NumberAnimation { duration: Motion.barMorph; easing.type: Easing.OutCubic }
    }
    readonly property real _edgeY: _barInset + Metrics.barHeight + 8
    readonly property real _minX: Metrics.snap4Up(radius + 4)

    // a card as tall as its content says it that, and scrolls past what the screen leaves beside the bar; one with rules
    // of its own sets height instead
    property real naturalHeight: 0
    readonly property int heightLimit: Math.max(1, Metrics.snap4Down(winH - Metrics.snap4Up(_edgeY) - 8))
    height: Math.min(_heightGlide.value, heightLimit)
    // from the first frame drawn, sooner than the width: the Wi-Fi list lands while its dropdown is still opening, and the
    // card grew by half in one frame. Not after a reopen mid-fade, which may be another kind of card
    property bool _opening: false
    onDrawnChanged: if (root.drawn) root._opening = root.open
    SmoothGlide {
        id: _heightGlide
        // a fold moves the content every frame already: a glide after it trailed behind and cut the last row, and stepped
        // by fours it shook. On the grid again once the fold rests
        target: Math.min(root.heightLimit, Motion.folding ? root.naturalHeight : Metrics.snap4Up(root.naturalHeight))
        gate: (root.geometryMotionReady || (root.open && root._opening)) && !Motion.folding
        duration: Motion.normal
    }

    // the card holds the focus as it opens, so Up and Down reach the first or last row from here. A row that takes no
    // arrows hands them up to here as well, and they step on from that row
    function stepFocus(event): void {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (event.key !== Qt.Key_Down && event.key !== Qt.Key_Up) return
        event.accepted = true
        FocusWalk.step(root.Window.activeFocusItem ?? root, event.key)
    }
    // a control that turns itself off under the focus leaves it on the window root, where no keys are handled
    property bool holdsFocus: true
    Connections {
        target: root.Window.window
        enabled: root.open && root.holdsFocus
        function onActiveFocusItemChanged() { if (root.Window.activeFocusItem === root.Window.contentItem) root.forceActiveFocus() }
    }

    property real scaleAmt: 1
    property real edgeOffset: 0
    opacity: 0

    // 0 is a strip under the widget, 1 the card; only an open from a widget runs it
    property real morph: 1
    property bool _morphing: false
    // the widget's span along the bar, taken as the card opens and as it closes
    property real _srcAlong: 0
    property real _srcSpan: 0
    function _captureSource(): void {
        if (root.anchorWidth <= 0) return
        root._srcSpan = root.anchorWidth
        root._srcAlong = root.anchorX - root.anchorWidth / 2
    }
    // it starts at the bar's edge, in the gap the card leaves there: from inside the bar it covered the widget just clicked
    readonly property real _srcThick: 8
    readonly property real _srcX: !_vertical ? root._srcAlong
        : _rightBar ? winW - root._barInset - Metrics.barHeight - root._srcThick : root._barInset + Metrics.barHeight
    readonly property real _srcW: _vertical ? root._srcThick : root._srcSpan
    readonly property real _srcY: _vertical ? root._srcAlong
        : root.barBottom ? winH - root._barInset - Metrics.barHeight - root._srcThick : root._barInset + Metrics.barHeight
    readonly property real _srcH: _vertical ? root._srcSpan : root._srcThick
    // another widget's rows took the card over: still drawn, it moves there from the box it had. Told, not read from the
    // anchors: the bar closes up as one widget folds, and the next one then stands where the last did
    property bool _swapped: false
    function contentSwapped(): void { root._swapped = true }
    property bool _fromCard: false
    property rect _from: Qt.rect(0, 0, 0, 0)
    // how far to each side such a move may go. The window has that room from the start: one that resizes under a drawn card
    // shows it stretched for a frame. The next widget further off gets an opening of its own
    property real swapRoom: 0
    property point _room: Qt.point(Infinity, -Infinity)
    function _inRoom(): bool {
        const slack = 48, left = Math.min(root.x - slack, root.anchorX - root.anchorWidth / 2)
        const right = Math.max(root.x + root.targetWidth + slack, root.anchorX + root.anchorWidth / 2)
        return root._vertical || (Math.max(0, left) >= root._room.x && Math.min(winW, right) <= root._room.y)
    }
    function _takeBox(): void { root._from = Qt.rect(_surface.x, _surface.y, _surface.width, _surface.height) }
    // the widget's span across the screen's width, which the card's window must also cover while the card grows from it
    readonly property point sourceSpanX: root.anchorWidth <= 0 ? root._room
        : _vertical ? Qt.point(root._srcX, root._srcX + root._srcW)
        : Qt.point(Math.min(root._room.x, root.anchorX - root.anchorWidth / 2),
            Math.max(root._room.y, root.anchorX + root.anchorWidth / 2))
    function _lerp(a: real, b: real, t: real): real { return a + (b - a) * t }

    function _hiddenScale(): real {
        return root.animateScale ? Motion.popScaleFrom : 1.0
    }

    function _hiddenEdge(): real {
        if (root.centered) return Motion.popEdgeOffset
        return (root._vertical ? root._rightBar : root.barBottom) ? Motion.popEdgeOffset : -Motion.popEdgeOffset
    }

    function _snapOpen(): void {
        _enterAnimation.stop()
        _exitAnimation.stop()
        _morphIn.stop()
        _morphOut.stop()
        root._morphing = false
        root.morph = 1
        root._closing = false
        root.scaleAmt = 1.0
        root.edgeOffset = 0.0
        root.opacity = 1.0
    }

    function _snapClosed(notify: bool): void {
        const shouldNotify = notify && (root._closing || root.drawn)
        _enterAnimation.stop()
        _exitAnimation.stop()
        _morphIn.stop()
        _morphOut.stop()
        root._morphing = false
        root.morph = 1
        root.scaleAmt = root._hiddenScale()
        root.edgeOffset = root._hiddenEdge()
        root.opacity = 0.0
        root._closing = false
        if (shouldNotify) root.closeFinished()
    }

    function _startOpen(): void {
        _exitAnimation.stop()
        _morphOut.stop()
        root._closing = false
        if (!Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) {
            root._snapOpen()
            return
        }
        // the way it opens is chosen only from fully closed; a reopen mid-exit reverses the motion it is in
        const swap = root._swapped && root.drawn && root.anchorWidth > 0
        root._swapped = false
        if (swap && root._inRoom()) {
            _enterAnimation.stop()
            root._fromCard = true
            root._captureSource()
            root._morphing = true
            root.morph = 0
            root.scaleAmt = 1
            root.edgeOffset = 0
            root.opacity = 0
        } else if (swap || !root.drawn) {
            root._fromCard = false
            root._room = root.swapRoom > 0 && !root._vertical
                ? Qt.point(Math.max(0, root.x - root.swapRoom), Math.min(winW, root.x + root.targetWidth + root.swapRoom))
                : Qt.point(Infinity, -Infinity)
            root.opacity = 0
            root._morphing = root.anchorWidth > 0
            if (root._morphing) {
                root._captureSource()
                // never quite nothing in a window still up: a blur region taken away there did not come back
                root.morph = swap ? 0.001 : 0
                root.scaleAmt = 1
                root.edgeOffset = 0
            }
        }
        if (root._morphing) _morphIn.restart()
        else _enterAnimation.restart()
    }

    function _startClose(): void {
        _enterAnimation.stop()
        _morphIn.stop()
        if (!root.drawn && !_exitAnimation.running && !_morphOut.running) {
            root._snapClosed(false)
            return
        }
        root._closing = true
        root._takeBox()
        if (root._fromCard) {
            root._fromCard = false
            root.morph = 1
        }
        if (!Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) {
            root._snapClosed(true)
        } else if (root._morphing) {
            // back into the widget where it stands now: the bar may have reflowed while the card was open
            root._captureSource()
            _morphOut.restart()
        } else {
            _exitAnimation.restart()
        }
    }

    // a floating bar stops short of the screen, and a card hanging past its end reads as detached from it.
    // A card wider than the bar has only the screen to keep to. Applied when placing, never live:
    // a card that chases the bar's ends slides away from the width slider being dragged
    readonly property int _barSide: Metrics.barPresent(win.screen) ? Metrics.barSideGapOn(win.screen, winW) : 0

    // bounds come from the width being placed, never a binding on targetWidth: onTargetWidthChanged runs before
    // such a binding catches up, and a widened card was placed against its old width, on the screen's edge
    function _screenClampedX(px: real, w: real, snapped: bool): real {
        const room = winW - w - _minX
        return Math.max(_minX, Math.min(px, snapped ? Metrics.snap4Down(room) : room))
    }
    function _clampedX(px: real, w: real, snapped: bool): real {
        if (winW - _barSide * 2 < w) return root._screenClampedX(px, w, snapped)
        const low = Math.max(_minX, _barSide)
        return Math.max(low, Math.min(root._screenClampedX(px, w, snapped), winW - _barSide - w))
    }
    // against a right side bar the card keeps its right edge on the bar and widens to the left, as it is now
    readonly property bool _pinnedRight: _vertical && _rightBar && !centered
    function _xAt(w: real, snapped: bool): real {
        if (root.centered) {
            const left = root._vertical && !root._rightBar ? root._edgeY : root._minX
            const right = root._vertical && root._rightBar ? root._edgeY : root._minX
            return Math.max(left, Math.min((winW - w) / 2, winW - right - w))
        }
        if (root._pinnedRight) return snapped ? Metrics.snap4Down(winW - root._edgeY - w) : winW - root._edgeY - w
        if (root._vertical) return Metrics.snap4Up(root._edgeY)
        if (root._holdsLeft) return Math.min(root.x, root._clampedX(Infinity, w, snapped))
        return root._clampedX(anchorX - w / 2, w, snapped)
    }
    readonly property bool _holdsLeft: keepsLeft && open && _placementSettled
    function _targetX(): real {
        return Metrics.snap4(root._xAt(root._pinnedRight ? width : placeWidth, true))
    }
    // what a window fitted around the card must cover: the whole glide while one runs, else where it sits, and how far
    // left the widest page can push it; set here, as a binding on x re-entered when that window resized mid-glide
    property point placementSpan: Qt.point(0, 0)
    function _spanTo(from: real, to: real, moving: bool): void {
        const low = Math.min(to, _vertical ? _xAt(targetWidth, true) : _clampedX(Infinity, targetWidth, true))
        const was = _holdsLeft ? placementSpan : Qt.point(moving ? from : to, moving ? from : to)
        placementSpan = Qt.point(Math.min(was.x, low), Math.max(was.y, to))
    }
    function place(): void {
        const from = x, to = _targetX(), behind = _followsWidth && !_widthArrived()
        x = behind ? _xAt(width, false) : to
        // the fitted window covers the whole move up front, as it does for a glide
        _spanTo(from, to, behind || _xGlide.running)
    }
    readonly property bool _followsWidth: (placeFollowsWidth || keepsLeft) && open && _placementSettled
    // asked, not bound: placeWidth's own handler runs before a binding on it catches up, and the card jumped ahead of its width
    function _widthArrived(): bool { return Math.abs(width - placeWidth) <= 0.5 }
    // unsnapped, so x moves with the glided width frame by frame; the glide's end lands on the snapped placement
    onWidthChanged: {
        if (_followsWidth && _widthArrived()) place()
        else if (_followsWidth || _pinnedRight) x = _xAt(width, false)
    }
    // only keeps the card on screen; the bar's ends were met when it was placed
    function reclamp(): void {
        const nx = Metrics.snap4(_screenClampedX(x, _pinnedRight ? width : placeWidth, true))
        if (Math.abs(nx - x) <= 0.5) return
        // clamp corrections are geometry invariants, not placement motion. Snapping also avoids retargeting x on every radius-animation frame
        _hardClamping = true
        x = nx
        _hardClamping = false
        _spanTo(x, nx, _xGlide.running)
    }

    onRadiusChanged: {
        if (ShellSettings.reduceMotion) root.reclamp()
        else _radiusReclamp.restart()
    }
    // place() not reclamp(): clamping the old x makes a widening card grow from its left edge
    onPlaceWidthChanged: if (open) place()
    // the anchor moves with the bar it sits in; once the card has settled it holds still, so a
    // bar edited from inside the menu does not drag the control being edited out from under the pointer. A closing
    // card holds still too: its state lets go of the widget as it closes, and the anchor falls back to the click's x
    onAnchorXChanged: if (open ? !_placementSettled : !_closing) place()
    onOpenChanged: {
        _opening = false
        if (open) {
            // part of the way back already, before place() moves it
            if (root.morph < 1) root._takeBox()
            _placementSettled = false
            place()
            _placementSettle.restart()
        } else {
            _placementSettle.stop()
            _placementSettled = false
        }
        if (!_transitionReady) {
            if (!open) {
                _startupFrame.stop()
            } else if (ShellSettings.reduceMotion) {
                _transitionReady = true
                root._snapOpen()
            } else {
                root._beginWarmup()
            }
            return
        }
        if (open) root._startOpen()
        else root._startClose()
    }

    onBarBottomChanged: if (!root.open && !_exitAnimation.running && !_morphOut.running)
        root.edgeOffset = root._hiddenEdge()

    // hold the widget's top once settled, but still let a growing card rise to stay on screen
    property real _sideTop: 0
    Binding {
        target: root
        property: "_sideTop"
        when: root.open ? !root._placementSettled : !root._closing
        value: root.anchorX - Math.max(root.anchorWidth, Metrics.barRowHeight) / 2
        restoreMode: Binding.RestoreNone
    }
    y: _vertical ? Metrics.snap4(Math.max(_minX, Math.min(_sideTop, winH - height - _minX)))
        : Metrics.popupY(winH, height, barBottom, _edgeY)

    // the card's fill and outline: the card's own box once it has grown, with the card's scale and slide otherwise
    Rectangle {
        id: _surface
        parent: root.parent
        z: root.z - 0.5
        readonly property real _m: root._morphing ? root.morph : 1
        x: root._lerp(root._fromCard ? root._from.x : root._srcX, root.x, _m)
        y: root._lerp(root._fromCard ? root._from.y : root._srcY, root.y, _m)
        width: root._lerp(root._fromCard ? root._from.width : root._srcW, root.width, _m)
        height: root._lerp(root._fromCard ? root._from.height : root._srcH, root.height, _m)
        radius: root._lerp(root._fromCard ? root.radius : root._srcThick / 2, root.radius, _m)
        antialiasing: true
        color: root.color
        // in over the first quarter of the growth, so a filled strip never blinks onto the screen
        opacity: root._fromCard ? 1 : root._morphing ? Math.min(1, root.morph * 4) : root.opacity
        visible: opacity > 0.001
        transform: [
            Translate { x: root.motionTranslateX; y: root.motionTranslateY },
            Scale {
                origin.x: root._originX
                origin.y: root._originY
                xScale: root.motionScaleX
                yScale: root.motionScaleY
            }
        ]

        PanelLight {
            anchors.fill: parent
            radius: _surface.radius
            from: root.centered ? Qt.point(width / 2, 0) : Qt.point(root._originX, root._originY)
        }
        OutlineBorder {
            radius: _surface.radius
            outlineColor: Theme.outline
        }
    }

    // the surface's box in the card's own coordinates while it is smaller than the card; the content inside it stays
    // where it rests, so it shows early without spilling past the growing surface. Only while morphing: a standing clip
    // node costs batching
    Item {
        id: _clipBox
        readonly property bool _active: root._morphing && root.morph < 0.999
        readonly property real _dx: _active ? _surface.x - root.x : 0
        readonly property real _dy: _active ? _surface.y - root.y : 0
        width: _active ? _surface.width : root.width
        height: _active ? _surface.height : root.height
        clip: _active
        // moved by transforms: every PixelSnap in the content reads its ancestors' x and y, and measured itself again on
        // each frame of an open for two offsets that cancel out
        transform: Translate { x: _clipBox._dx; y: _clipBox._dy }

        Item {
            id: _inner
            width: root.width
            height: root.height
            transform: Translate { x: -_clipBox._dx; y: -_clipBox._dy }
        }
    }

    // a transform never refreshes a blur region, so the region follows this box around the drawn surface
    Item {
        id: _blurBox
        parent: root.parent
        x: _surface.x + root._originX * (1 - root.motionScaleX) + root.motionTranslateX * root.motionScaleX
        y: _surface.y + root._originY * (1 - root.motionScaleY) + root.motionTranslateY * root.motionScaleY
        width: _surface.width * root.motionScaleX
        height: _surface.height * root.motionScaleY
    }

    transform: [
        Translate { x: root.motionTranslateX; y: root.motionTranslateY },
        Scale {
            origin.x: root._originX
            origin.y: root._originY
            xScale: root.motionScaleX
            yScale: root.motionScaleY
        }
    ]

    MotionBehavior on x {
        gate: root.animatePlacement && root.open && root._transitionReady
            && root._placementSettled && !root._hardClamping && !root._followsWidth && !root._pinnedRight
        NumberAnimation {
            id: _xGlide
            duration: Motion.medium
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.standard
            onRunningChanged: if (!running) root.placementSpan = Qt.point(root.x, root.x)
        }
    }

    Timer {
        id: _placementSettle
        interval: Motion.popSettle
        onTriggered: root._placementSettled = true
    }

    Timer {
        id: _radiusReclamp
        interval: 40
        onTriggered: root.reclamp()
    }

    Connections {
        target: ShellSettings
        function onReduceMotionChanged() {
            if (!ShellSettings.reduceMotion) return
            if (!root._transitionReady) {
                _startupFrame.stop()
                root._transitionReady = true
            }
            if (root.open) root._snapOpen()
            else root._snapClosed(true)
            _radiusReclamp.stop()
            root.reclamp()
        }
    }

    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (!Idle.isIdle) return
            _startupFrame.stop()
            root._transitionReady = true
            if (root.open) root._snapOpen()
            else root._snapClosed(true)
            _radiusReclamp.stop()
            root.reclamp()
        }
    }

    onWinWChanged: {
        if (!root.open) return
        const nx = root._targetX()
        if (Math.abs(nx - root.x) <= 0.5) return
        root._hardClamping = root.x + root.width > root.winW - root._minX
        root.place()
        root._hardClamping = false
    }

    Component.onCompleted: {
        place()
        if (root.open) _placementSettle.restart()
        root._snapClosed(false)
        if (!Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) {
            root._transitionReady = true
            if (root.open) root._startOpen()
        } else if (root.open) {
            root._beginWarmup()
        }
    }

    // let the new scene graph synchronize before revealing the card. A popup is a
    // lazily-created window; starting its entrance in Component.onCompleted makes
    // construction and the first visible animation frame compete on the GUI thread.
    // Measured: construction lands a ~22ms frame and the next two still pace at 3-9ms
    // while the graph uploads, so one frame of slack leaves the stutter inside the motion
    property int _warmupFrames: 0
    function _beginWarmup(): void {
        root._warmupFrames = 0
        _startupFrame.start()
    }
    FrameAnimation {
        id: _startupFrame
        onTriggered: {
            if (++root._warmupFrames < 3) return
            stop()
            root._transitionReady = true
            if (root.open) root._startOpen()
        }
    }

    ParallelAnimation {
        id: _enterAnimation
        NumberAnimation { target: root; property: "scaleAmt";  to: 1.0; duration: root.animateScale ? Motion.popIn : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        NumberAnimation { target: root; property: "edgeOffset"; to: 0.0; duration: Motion.popIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        // OutQuad, not standardDecel: that curve is 12% opaque in the first 1% of the fade, so the card blinks into existence instead of resolving
        NumberAnimation { target: root; property: "opacity";   to: 1.0; duration: Motion.popInFade; easing.type: Easing.OutQuad }
    }

    // the surface grows out of the widget and uncovers the content as it fades in, so text never scales
    ParallelAnimation {
        id: _morphIn
        NumberAnimation { target: root; property: "morph"; to: 1.0; duration: Motion.popIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        onFinished: root._fromCard = false
        SequentialAnimation {
            PauseAnimation { duration: root._fromCard ? 0 : Math.round(Motion.popIn * 0.15) }
            NumberAnimation { target: root; property: "opacity"; to: 1.0; duration: Math.round(Motion.popIn * 0.55); easing.type: Easing.OutQuad }
        }
    }

    // the content leaves first, then the surface closes to the widget; an accelerating curve held the card still for the
    // first 60 ms after the click
    ParallelAnimation {
        id: _morphOut
        NumberAnimation { target: root; property: "opacity"; to: 0.0; duration: Motion.ms(90); easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "morph"; to: 0.0; duration: Motion.popOutFade; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standard }
        onFinished: {
            if (root.open || !root._closing) return
            root._snapClosed(true)
        }
    }

    ParallelAnimation {
        id: _exitAnimation
        NumberAnimation { target: root; property: "scaleAmt"; to: root._hiddenScale(); duration: root.animateScale ? Motion.popOut : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedAccel }
        NumberAnimation { target: root; property: "edgeOffset"; to: root._hiddenEdge(); duration: Motion.popOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedAccel }
        NumberAnimation { target: root; property: "opacity"; to: 0.0; duration: Motion.popOutFade; easing.type: Easing.InQuad }
        onFinished: {
            if (root.open || !root._closing) return
            // target inputs (notably bar edge) can change mid-exit. Normalize to today's hidden state before the next open reverses from it
            root.scaleAmt = root._hiddenScale()
            root.edgeOffset = root._hiddenEdge()
            root.opacity = 0.0
            root._closing = false
            root.closeFinished()
        }
    }
}
