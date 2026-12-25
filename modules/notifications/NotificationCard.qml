pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "../../config"
import "../../services"
import "../common"

Item {
    id: card

    required property var notification
    required property int notifId
    required property var createdAt
    property var timeoutStartedAt: createdAt

    signal dismissRequested(int notifId, var notification, bool expired)
    signal leaving()
    signal replyFocusRequested(var owner, bool active)

    // leaving cards briefly pause the rim while the stack closes its gaps
    property bool quietPaint: false

    // the stack's shared tick: cards on timers of their own each land on their own frame, and the
    // window redrew once per card per tick. Without one, as in a standalone card, the card keeps its own
    property QtObject countdownClock: null

    property bool _expired: false
    property bool _leaving: false
    readonly property bool _canInteract: card.enabled && card.visible
        && (!card.Window.window || card.Window.window.visible)
    on_CanInteractChanged: if (!card._canInteract) {
        card.cancelReply()
        card._endSwipe(false)
    }
    // null while opaque or gone: an empty region still overrides compositor blur rules
    readonly property Rectangle blurItem: Theme.frosted && cardRect.color.a < 1 && cardRect.opacity > 0
        ? cardRect : null
    // dismiss-all clears this: every card is leaving, so collapsing heights only drags the lower ones through their own exit
    property bool collapseOnDismiss: true

    function _completeDismiss(): void {
        if (!card._leaving) return
        _exitTimer.stop()
        _collapseAnim.stop()
        card._leaving = false
        card.dismissRequested(card.notifId, card.notification, card._expired)
    }

    readonly property var _defaultAction: {
        const acts = notification.actions ?? []
        for (let i = 0; i < acts.length && i < 64; i++)
            if (acts[i] && acts[i].identifier === "default") return acts[i]
        return null
    }
    readonly property var actionList: {
        const acts = notification.actions ?? []
        const out = []
        for (let i = 0; i < acts.length && i < 64 && out.length < 4; i++) {
            const a = acts[i]
            if (!a) continue
            if (a.identifier === "default" || Notifications.isWebSettingsAction(notification, a)) continue
            if (card._actionText(a).length === 0) continue
            out.push(a)
        }
        return out
    }

    readonly property string appIconSource: {
        void Notifications.entriesTick
        return Notifications.appIconSource(
            notification.appIcon, notification.desktopEntry, card.appNameText)
    }
    readonly property string entryIconSource: {
        void Notifications.entriesTick
        return Notifications.entryIconSource(notification.desktopEntry, card.appNameText)
    }
    readonly property string notificationImageSource:
        Notifications.notificationImageSource(notification.image, notification.id)
    readonly property bool hasNotificationImage: notificationImageSource.length > 0

    readonly property string contentImageSource: notificationImageSource
    readonly property bool hasContentImage: contentImageSource.length > 0
    readonly property bool showContentImage: hasContentImage
        && _previewImg.status === Image.Ready
        && _previewImg.implicitWidth >= 200
        && _previewImg.implicitWidth !== _previewImg.implicitHeight
    readonly property bool _previewSettled: !hasContentImage
        || _previewImg.status === Image.Ready || _previewImg.status === Image.Error
    // keep every header on the same text grid. Invalid or absent app icons get an initial instead of collapsing the slot and shifting the whole card
    readonly property bool showIconSlot: _previewSettled
    // the app icon and the close disc grow with the type above 100%, as the menu's rows do; fixed at 24 they shrank beside an 18 px title
    readonly property int _iconSide: Metrics.rowHeightFor(24)

    Accessible.role: Accessible.Notification
    Accessible.name: card.appNameText.length > 0
        ? card.appNameText + ": " + card.titleText : card.titleText
    Accessible.description: {
        const parts = card.hasBody ? [card.bodyText] : []
        if (card.earlierCount > 0) parts.push(card.earlierCount + " earlier")
        return parts.join(". ")
    }
    Accessible.focusable: card._canInteract
    Accessible.onPressAction: card.activatePrimary()
    KeyboardFocus { onActivated: card.activatePrimary() }
    Keys.onPressed: event => {
        if (!card._canInteract || card._replyOpen
                || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return
        if (event.key === Qt.Key_Delete) {
            event.accepted = true
            if (!event.isAutoRepeat) card.dismiss(false)
        }
    }

    readonly property string summaryText: Notifications.shownSummary(
        Notifications.plainText(notification.summary, 2048), card.bodyText, card.appNameText)
    readonly property string bodyText:    Notifications.plainText(notification.body)
    readonly property string appNameText: Notifications.senderName(notification)
    readonly property string captionText: [Notifications.appLabel(card.appNameText), Notifications.webOrigin(notification)]
        .filter(part => part.length > 0).join(" · ")
    readonly property string fallbackInitial: SafeText.initial(
        card.appNameText || card.summaryText, "N")
    // with no summary the body takes the title line, which otherwise drew blank above it
    readonly property string titleText:   summaryText.trim() || bodyText.trim() || "Notification"
    // a body of spaces or a lone <br> reads as none, or the summary gave up its second line to a blank one
    readonly property bool hasBody:       bodyText.trim().length > 0 && summaryText.trim().length > 0
    // messages this card folded in from the same app and sender, oldest first
    // dismiss() pins it: the service forgets a thread as soon as its notification closes, mid-exit for a withdrawn card
    property var           _thread:       Notifications.threadFor(card.notifId)
    readonly property int  earlierCount:  card._thread ? card._thread.count - 1 : 0
    readonly property var  earlierLines:  card._thread ? card._thread.lines : []
    readonly property bool isCritical: Notifications.urgencyOf(notification) === NotificationUrgency.Critical
    readonly property bool hasInlineReply: notification.hasInlineReply === true
    // kde apps name the chat in a hint ("Reply to Bob…"), where the action's own label only says Reply
    readonly property string replyPlaceholder: Notifications.plainText(
        notification.hints?.["x-kde-reply-placeholder-text"] ?? notification.inlineReplyPlaceholder, 128).trim() || "Reply"
    property bool _replyOpen: false

    readonly property real _cardRadius: Theme.surfaceRadius
    readonly property real _borderWidth: card.isCritical ? 2.5 : 1.5

    function dismiss(expired): void {
        if (!card.enabled) return
        card.cancelReply()
        card._expired = expired === true
        card._sweptOut = card._swiping
        const inPlace = card._swiping && Math.sign(cardRect.x) !== card.slideDir
        card._swiping = false
        card._leaving = true
        // dismissed before its window's first frame: the deferred entry must not slide it back in
        card._entryPending = false
        card._thread = card._thread
        card._rimHeld = card._showCountdown
        card.leaving()
        card._collapseBasis = cardRect.height
        _autoClose.stop()
        cardRect.opacity = 0
        if (!inPlace) cardRect.x = card._hiddenX
        card.enabled = false
        if (!Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
                || !card.visible) {
            card._completeDismiss()
            return
        }
        _openAnim.stop()
        _foldAnim.stop()
        _unfoldAnim.stop()
        card._folding = false
        if (card.collapseOnDismiss) _collapseAnim.restart()
        _exitTimer.start()
        // a dismiss-all batch closes together at its end
        if (card.collapseOnDismiss) Notifications.closeLeaving(card.notifId, card.notification, card._expired)
    }

    // pushed past the stack's visible limit by newer cards: it folds and fades where it stands, then its slot lets it go.
    // False when it cannot play that, and the slot lets it go at once
    signal foldFinished()
    property bool _folding: false
    function foldAway(): bool {
        if (card._leaving || card._folding || !card.visible
                || !Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) return false
        card._folding = true
        _openAnim.stop()
        _unfoldAnim.stop()
        cardRect.opacity = 0
        _foldAnim.restart()
        return true
    }
    // back inside the limit before the fold ended, as when a card above it leaves
    function unfold(): void {
        if (!card._folding || card._leaving) return
        card._folding = false
        _foldAnim.stop()
        cardRect.opacity = 1
        _unfoldAnim.restart()
    }

    // the sender closed it, or an action did: it leaves the way a dismissal does. True when dismissRequested follows
    function withdraw(): bool {
        if (card._leaving) return true
        if (!card.enabled || !card.visible
                || !Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) return false
        card.dismiss(false)
        return card._leaving
    }

    property bool _swiping: false
    property bool _sweptOut: false
    property real _swipeOrigin: 0
    property real _swipeDx: 0
    property real _swipeVelocity: 0
    property real _swipeStamp: 0
    property real _swipeStampDx: 0

    // the stack clips a card past its inner edge, so only the outward way travels freely
    function swipeOffset(dx: real, outward: int): real {
        if (outward !== 0 && Math.sign(dx) === outward) return dx
        return Math.sign(dx) * 16 * (1 - Math.exp(-Math.abs(dx) / 48))
    }

    function swipeDismisses(dx: real, velocity: real, width: real): bool {
        if (Math.abs(dx) >= width / 3) return true
        return Math.abs(dx) >= 24 && Math.abs(velocity) >= 0.9
            && Math.sign(velocity) === Math.sign(dx)
    }

    function _beginSwipe(x: real): void {
        if (!card._canInteract) return
        card._swiping = true
        card._swipeOrigin = x
        card._swipeDx = 0
        card._swipeVelocity = 0
        card._swipeStamp = Date.now()
        card._swipeStampDx = 0
    }

    function _moveSwipe(x: real): void {
        if (!card._swiping) return
        const now = Date.now()
        const dx = x - card._swipeOrigin
        const dt = now - card._swipeStamp
        if (dt > 0) {
            card._swipeVelocity = 0.6 * (dx - card._swipeStampDx) / dt + 0.4 * card._swipeVelocity
            card._swipeStamp = now
            card._swipeStampDx = dx
        }
        card._swipeDx = dx
        cardRect.x = card.swipeOffset(dx, card.slideDir)
        cardRect.opacity = 1 - 0.4 * Math.min(1, Math.abs(dx) / Math.max(1, card.width / 3))
    }

    function _endSwipe(release: bool): void {
        if (!card._swiping) return
        const velocity = Date.now() - card._swipeStamp > 80 ? 0 : card._swipeVelocity
        if (release && card.swipeDismisses(card._swipeDx, velocity, card.width)) {
            card.dismiss()
            return
        }
        card._swiping = false
        cardRect.x = 0
        cardRect.opacity = 1
    }

    // two fingers sideways on a touchpad dismiss the card as a drag does; a mouse wheel, or a gesture that starts
    // upright, goes on to the stack, which scrolls when it overflows. Answers whether the card took the event
    property string _wheelAxis: ""
    property real _wheelX: 0
    // a phased gesture is this card's only from its begin: one begun on a card the stack moved away reaches whatever
    // slid under the fingers, and a flick's end there dismissed a card nobody swiped
    property bool _wheelBegun: false
    function wheelSwipe(touchpad: bool, phase: int, dx: real, dy: real, inverted: bool): bool {
        if (phase === Qt.ScrollBegin || !touchpad) card._wheelAxis = ""
        if (phase === Qt.ScrollBegin || phase === Qt.ScrollEnd) card._wheelBegun = phase === Qt.ScrollBegin
        if (!touchpad || !card._canInteract || phase === Qt.ScrollMomentum) return false
        if (phase === Qt.ScrollUpdate && !card._wheelBegun) return false
        if (card._wheelAxis === "" && (dx !== 0 || dy !== 0)) card._wheelAxis = Math.abs(dx) > Math.abs(dy) ? "x" : "y"
        if (card._wheelAxis !== "x") return false
        // the end carries no delta: moving on it again halved a flick's speed below what lets the card go
        if (phase === Qt.ScrollEnd) {
            card._settleWheelSwipe()
            return true
        }
        if (!card._swiping) {
            card._wheelX = 0
            card._beginSwipe(0)
        }
        // the fingers' direction whichever way scrolling is set
        card._wheelX += inverted ? dx : -dx
        card._moveSwipe(card._wheelX)
        // with phases, a pause with the fingers down is no release
        if (phase === Qt.NoScrollPhase) _wheelSettle.restart()
        return true
    }
    function _settleWheelSwipe(): void {
        _wheelSettle.stop()
        card._wheelAxis = ""
        card._wheelBegun = false
        card._endSwipe(true)
    }
    // the stack moved the card out from under the fingers: the rest of the gesture goes elsewhere and nothing would
    // settle it, so it snaps back instead of staying half swiped
    function _wheelLeft(): void {
        card._wheelBegun = false
        if (card._wheelAxis !== "x") return
        _wheelSettle.stop()
        card._wheelAxis = ""
        card._endSwipe(false)
    }
    // a compositor that sends no phases: the fingers lifted once the deltas stop
    Timer { id: _wheelSettle; interval: 150; onTriggered: card._settleWheelSwipe() }

    // invoke() closes a non-resident notification, and with reduced motion no exit holds it, so it is read first.
    // snapshot focus and urgency before invoking, since the app cannot answer before this returns
    function activatePrimary(): void {
        if (!card._canInteract) return
        // a click on the text with a reply half typed goes back to the reply: opening the app dismissed the card and the draft
        if (card._replyOpen && _replyInput.text.length > 0) {
            card.focusReplyInput()
            return
        }
        const click = SystemAlerts.clickOf(card.notification)
        if (click.length > 0) {
            card.dismiss()
            // files changed under a running shell: only a new engine compiles the panel against them
            if (click === "reload") MenuState.reloadShell()
            else if (click === "updates") {
                ShellUpdate.notesWanted = true
                MenuState.setSettingsSection("updates")
                MenuState.showTabUnanchored(MenuState.settingsTab)
            }
            else if (click === "signin") Network.openSignIn()
            else MenuState.showTabUnanchored(MenuState.homeTab)
            return
        }
        const action = card._defaultAction
        const resident = !!card.notification?.resident
        if (action) {
            WindowActions.focusNotificationSourceAfterAction(card.notification)
            action.invoke()
        } else {
            WindowActions.focusNotificationSource(card.notification)
        }
        if (!action || !resident) card.dismiss()
    }

    function invokeAction(action): void {
        if (!card._canInteract || !action) return
        const resident = !!card.notification?.resident
        WindowActions.followRaise(card.notification)
        action.invoke()
        if (!resident) card.dismiss()
    }

    function _actionText(action): string {
        return Notifications.plainText(action?.text, 256).trim()
    }

    function actionColumns(availableWidth: real, preferredWidth: real, count: int): int {
        if (count <= 0) return 1
        const fit = Math.max(1, Math.min(count,
            Math.floor((Math.max(0, availableWidth) + 7) / (Math.max(1, preferredWidth) + 7))))
        return Math.ceil(count / Math.ceil(count / fit))
    }

    // the last row stretches its buttons instead of leaving a gap
    function actionsInRow(index: int, count: int, columns: int): int {
        const lastStart = Math.floor((count - 1) / columns) * columns
        return index >= lastStart ? count - lastStart : columns
    }

    function beginReply(): void {
        if (!card._canInteract || !card.hasInlineReply || card._replyOpen) return
        card._replyOpen = true
        card._expanded = true
        card.replyFocusRequested(card, true)
    }

    function focusReplyInput(): void {
        if (!card._canInteract || !card._replyOpen) return
        _replyInput.forceActiveFocus()
    }

    function cancelReply(): void {
        if (!card._replyOpen) return
        card._replyOpen = false
        _replyInput.text = ""
        card.replyFocusRequested(card, false)
    }

    function _sendInlineReply(text): bool {
        const reply = String(text || "").trim()
        if (!card._canInteract || !card.hasInlineReply || reply.length === 0
                || typeof card.notification.sendInlineReply !== "function") return false
        card.notification.sendInlineReply(reply)
        return true
    }

    function submitReply(): void {
        if (!card._sendInlineReply(_replyInput.text)) return
        card._replyOpen = false
        _replyInput.text = ""
        card.replyFocusRequested(card, false)
    }

    onHasInlineReplyChanged: if (!hasInlineReply) card.cancelReply()
    onNotificationChanged: {
        if (card._replyOpen) card.cancelReply()
        else _replyInput.text = ""
    }
    Component.onDestruction: {
        if (Notifications.replyingId === card.notifId) Notifications.replyingId = -1
        card.replyFocusRequested(card, false)
        Idle.watchHandsOff(card, false)
    }

    // the arrival's curve and length: the cards pushing this one out grow on it, so the stack's height moves one way
    NumberAnimation {
        id: _foldAnim
        target: card; property: "collapseRatio"
        to: 0; duration: Motion.ms(200); easing.type: Easing.OutCubic
        onFinished: if (card._folding) card.foldFinished()
    }
    NumberAnimation {
        id: _unfoldAnim
        target: card; property: "collapseRatio"
        to: 1; duration: Motion.ms(200); easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: _collapseAnim
        target: card; property: "collapseRatio"
        to: 0; duration: Motion.ms(190); easing.type: Easing.InOutCubic
    }
    // an arrival opens its slot the way a dismissal closes one: taking it whole in one frame dropped every card
    // below it a card's height before the new one had faded in
    NumberAnimation {
        id: _openAnim
        target: card; property: "collapseRatio"
        from: 0; to: 1; duration: Motion.ms(200); easing.type: Easing.OutCubic
    }

    Timer { id: _exitTimer; interval: Motion.ms(210) + 10; onTriggered: card._completeDismiss() }

    readonly property var   _rawProgress: notification.hints ? notification.hints["value"] : undefined
    readonly property real  _progressNumber: Number(_rawProgress)
    readonly property bool  hasProgress:  _rawProgress !== undefined && _rawProgress !== null && _progressNumber >= 0
    // the spec's value hint is a 0-100 percentage, not a 0-1 fraction
    readonly property real  progressValue: hasProgress
        ? Math.max(0, Math.min(1, _progressNumber / 100.0))
        : 0

    readonly property real _createdAt: card.createdAt
    on_CreatedAtChanged: { card._timeLive = true; card._updateTime() }
    property string _timeLabel: "just now"
    property bool   _timeLive:  true
    property int _timeUpdateMs: 60000

    function _updateTime(): void {
        const secs = (Date.now() - card._createdAt) / 1000
        if (secs < 60)        _timeLabel = "just now"
        else if (secs < 3600) _timeLabel = Math.floor(secs / 60) + " min ago"
        else {
            _timeLabel = DateTime.clockText(new Date(card._createdAt))
            _timeLive = false
        }
        if (_timeLive) card._timeUpdateMs = Math.max(1000,
            Math.ceil((60 - Math.max(0, secs) % 60) * 1000))
    }

    Component.onCompleted: {
        _updateTime()
        if (card._paused) card._hoverStartMs = Date.now()
        card._arrivedAway = Idle.isQuiet && !card._browserPlaying
        Idle.watchHandsOff(card, card._wantsHandsOff)
    }
    property bool _entryPending: false
    // false while the popup window the card arrived in has not drawn yet: built with it, the card's slide
    // began before the window's first frame, which showed it already half faded in and halfway along
    property bool windowPresented: true
    function _enterIfPending(): void {
        // a turn later: the motion gates read visible too, and a handler can run before their bindings do
        if (card._entryPending) Qt.callLater(() => {
            if (!card._entryPending || !card.visible || !card.windowPresented) return
            card._entryPending = false
            cardRect.enter()
        })
    }
    onWindowPresentedChanged: if (windowPresented && visible) card._enterIfPending()
    onVisibleChanged: {
        if (!visible && card._leaving) card._completeDismiss()
        else if (visible) {
            card._updateTime()
            if (card.windowPresented) card._enterIfPending()
        }
    }

    Timer {
        interval: card._timeUpdateMs
        running:  card.visible && ShellSettings.notifPopupEnabled
            && card.enabled && card._timeLive && !Idle.isIdle
        repeat:   true
        onTriggered: card._updateTime()
    }

    implicitWidth:  320
    property real collapseRatio: 1
    // the opening slot shows the arrival unfolding rather than drawing it, faint, over the card it pushes down
    clip: _openAnim.running || _unfoldAnim.running || card._folding

    property real _collapseBasis: cardRect.height
    implicitHeight: _collapseBasis * collapseRatio
    property int slideDir: 1
    // arrival is flung to cross a full card width in reasonable time; the exit still travels the whole way
    readonly property real _enterX:  slideDir * 44
    readonly property real _hiddenX: slideDir * (width + 16)

    // reading one card holds the whole stack: cards expiring out from under the pointer reflow what is being read
    property bool stackHovered: false
    readonly property bool _keyboardFocused: {
        const window = card.Window.window
        if (!card.enabled || !card.visible || !window || !window.active) return false
        for (let item = window.activeFocusItem; item; item = item.parent)
            if (item === card) return true
        return false
    }
    // an abandoned empty reply lets the card go; one being typed or holding text keeps it. A card also waits while a
    // panel is open: the calendar and a menu opened from the bar's right cover the stack's corner, actions included.
    // A browser's video is not quiet, whatever the idle monitors say (see _browserPlaying)
    readonly property bool _paused: _cardHover.hovered || card.stackHovered || card._keyboardFocused
        || (Idle.isQuiet && !card._browserPlaying) || card._handsOff || OverlayCoordinator.anyOpen
        || (card._replyOpen && (_replyInput.activeFocus || _replyInput.text.length > 0))

    property real _hoverPausedMs: 0
    property real _hoverStartMs:  0

    on_PausedChanged: {
        if (card._paused) {
            card._hoverStartMs = Date.now()
        } else if (card._hoverStartMs > 0) {
            const waitedMs = Math.max(0, Date.now() - card._hoverStartMs)
            card._hoverPausedMs += waitedMs
            card._hoverStartMs = 0
            card._hoverPausedMs += card._returnTopUp(_autoClose.fullInterval, card._shownMs(), card._hoverPausedMs,
                card._waitedForReturn, waitedMs)
            card._waitedForReturn = false
        }
    }

    // arrived while nobody touched the keyboard or pointer (GNOME's banners do the same): the card waits for the next
    // input, then stays at least two seconds, so it is seen rather than gone by the time someone looks up. Eight after
    // a longer absence: that first input can be a key on the lock screen, with a password still to type
    // not while a browser plays: its video holds a wake lock Silere cannot see (Media.browserPlaying), and a card would
    // otherwise sit over the video until the pointer moved
    property bool _browserPlaying: Media.browserPlaying
    readonly property bool _wantsHandsOff: card.enabled && _autoClose.shouldRun && !card._browserPlaying
    on_WantsHandsOffChanged: Idle.watchHandsOff(card, card._wantsHandsOff)
    property bool _waitedForReturn: false
    readonly property bool _handsOff: Idle.handsOff && card._wantsHandsOff
    on_HandsOffChanged: if (card._handsOff) card._waitedForReturn = true
    function _returnTopUp(full: real, shown: real, paused: real, waited: bool, waitedMs: real): real {
        return waited ? Math.max(0, (waitedMs > 30000 ? 8000 : 2000) - (full - shown + paused)) : 0
    }

    Timer {
        id: _autoClose
        readonly property bool shouldRun: card.isCritical
            ? card.notification.expireTimeout > 0
            : (card.notification.expireTimeout !== 0)
        readonly property real fullInterval: {
            const t = card.notification.expireTimeout
            // a sender's own request is capped at 30 s, not discarded
            return t > 0 ? Math.min(t, 30000) : ShellSettings.notifDefaultTimeout
        }
        // read again when a fold ends, or the countdown restarts from its full length
        interval: { void card._folding; return Math.max(400, fullInterval - card._shownMs() + card._hoverPausedMs) }
        running: card.enabled && shouldRun && !card._paused && !card._folding
        // past the quiet stage only a playing browser keeps this running (it may be music with nobody there): what
        // runs out then was not read either, and the bell says so
        onTriggered: {
            if (Idle.isQuiet) Notifications.noteMissedAway(card.notification.id)
            card.dismiss(true)
        }
    }

    // a start stamped before the wall clock stepped back reads as just shown, not hours away
    function _shownMs(): real { return Math.max(0, Date.now() - card.timeoutStartedAt) }

    property real _timeoutProgress: 1.0
    // a leaving card is disabled first: the rim stays, frozen, and fades out with the card instead of snapping off
    property bool _rimHeld: false
    readonly property bool _showCountdown: card.visible && card.enabled
        && _autoClose.shouldRun
        && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)

    function _syncCountdown(): void {
        const full = _autoClose.fullInterval
        if (full <= 0) { card._timeoutProgress = 0; return }
        const left = full - card._shownMs() + card._hoverPausedMs
        card._timeoutProgress = Math.max(0, Math.min(1, left / full))
    }

    // measured: a 60fps NumberAnimation here cost ~15% of a core per card, re-running the arc colours, pulse gate and path every vsync
    readonly property bool _countdownRunning: card._showCountdown && !card._paused && !card.quietPaint
    on_CountdownRunningChanged: if (card._countdownRunning) card._syncCountdown()
    readonly property Timer _ownCountdown: Timer {
        interval: 50
        repeat:  true
        running: card._countdownRunning && card.countdownClock === null
        onTriggered: card._syncCountdown()
    }
    Connections {
        target: card.countdownClock
        enabled: card._countdownRunning
        function onTick() { card._syncCountdown() }
    }

    HoverHandler { id: _cardHover }
    // the swipe's wheel half on the card, which stays put: on the body that slides with it, the fingers' events went
    // elsewhere once the card moved out from under the pointer, and it snapped back
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => wheel.accepted = card.wheelSwipe(Scroll.isTouchpad(wheel), wheel.phase,
            wheel.pixelDelta.x, wheel.pixelDelta.y, wheel.inverted)
    }

    // expanding grows the card, and the popup's implicitHeight is quantized, so each step
    // reconfigures the layer surface and can drop the pointer for a frame. Collapsing on
    // that reading shrinks straight back under the cursor and the card oscillates. Plain
    // ms, not a Motion token: those return 0 under reduce motion and re-open the trap
    property bool _expanded: false
    Timer {
        id: _collapseHold
        interval: 260
        // nor while the pointer stays on the stack: a card folding as it moves to the next one slid that one away
        onTriggered: if (!card._replyOpen && !card._keyboardFocused && !_cardHover.hovered && !card.stackHovered)
            card._expanded = false
    }
    onStackHoveredChanged: if (!card.stackHovered && !_cardHover.hovered && !card._keyboardFocused) _collapseHold.restart()
    on_KeyboardFocusedChanged: {
        if (card._keyboardFocused) { _collapseHold.stop(); card._expanded = true }
        else if (!_cardHover.hovered) _collapseHold.restart()
    }
    Connections {
        target: _cardHover
        function onHoveredChanged() {
            if (_cardHover.hovered) { _collapseHold.stop(); card._expanded = true }
            else { _collapseHold.restart(); card._wheelLeft() }
        }
    }
    // closing the reply from the keyboard leaves no hover edge to collapse the card on
    on_ReplyOpenChanged: {
        if (card._replyOpen) Notifications.replyingId = card.notifId
        else if (Notifications.replyingId === card.notifId) Notifications.replyingId = -1
        if (!card._replyOpen && !_cardHover.hovered) _collapseHold.restart()
    }

    onTimeoutStartedAtChanged: {
        card._hoverPausedMs = 0
        card._hoverStartMs = card._paused ? Date.now() : 0
        card._syncCountdown()
        // a replacement can keep the same interval, which leaves the timer's elapsed time running
        if (card.enabled && _autoClose.shouldRun && !card._paused)
            _autoClose.restart()
    }

    // arrived after you stepped away, so idle files it unread: the bell counts it as missed, as a held-back arrival.
    // So does one still waiting for your return that came after the last input (shown for less than the idle time)
    property bool _arrivedAway: false
    function unseenAtIdle(arrivedAway: bool, waiting: bool, shownMs: real): bool {
        return arrivedAway || (waiting && shownMs < Idle.idleSeconds * 1000)
    }

    function _handleIdle(idle: bool): void {
        if (idle) {
            card.cancelReply()
            if (_autoClose.shouldRun && card.unseenAtIdle(card._arrivedAway, card._handsOff, card._shownMs()))
                Notifications.noteMissedAway(card.notification.id)
            // this can remove the delegate synchronously: keep it last
            if (_autoClose.shouldRun) card.dismiss(true)
            return
        }
        card._updateTime()
        card._syncCountdown()
    }

    Connections {
        target: Idle
        function onIsIdleChanged() { card._handleIdle(Idle.isIdle) }
    }

    Connections {
        target: ShellSettings
        function onReduceMotionChanged() {
            if (!ShellSettings.reduceMotion) return
            if (_openAnim.running) _openAnim.complete()
            card._completeDismiss()
        }
    }

    Loader {
        active: card.visible && ShellSettings.barShadow
        anchors.fill: cardRect
        opacity: cardRect.opacity
        z: -1
        sourceComponent: FloatingShadow {
            hollow: cardRect.color.a < 0.999
            radius: card._cardRadius
            atBottom: Metrics.barAtBottom
        }
    }

    Rectangle {
        id: cardRect
        width:  card.width
        height: Metrics.snap4Up(contentCol.implicitHeight + 26)
        radius: card._cardRadius
        clip:   true
        antialiasing: true

        opacity: 0
        x:       card._enterX

        property bool _behaviorEnabled: false
        // abs: a top-left stack slides to negative x, and a layer toggling off mid-slide flashes the card
        layer.enabled: card.visible
            && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
            && (Math.abs(x) > 0.5 || opacity < 0.999)

        function enter(): void {
            if (card.visible && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) _openAnim.start()
            _behaviorEnabled = true
            opacity = 1.0
            x = 0
        }

        Component.onCompleted: {
            const isNew = !Notifications.isSeen(card.notifId)
            if (isNew) {
                Notifications.markSeen(card.notifId)
                // the stack still reads empty while its first card builds, so that card is hidden for a moment and
                // entering now drew it in place with no motion: it enters when it is first shown instead
                if (!card.visible || !card.windowPresented) card._entryPending = true
                else cardRect.enter()
            } else {
                x = 0
                opacity = 1.0
                Qt.callLater(() => { if (cardRect) cardRect._behaviorEnabled = true })
            }
        }

        MotionBehavior on x       { gate: card.visible && cardRect._behaviorEnabled && !card._swiping; NumberAnimation { duration: card._leaving ? Motion.ms(200) : Motion.ms(280); easing.type: card._leaving && !card._sweptOut ? Easing.InCubic : Easing.OutCubic } }
        // the fade must outlast the slide both ways: a 140ms fade against the 200ms exit is spent a third of the way out
        MotionBehavior on opacity { gate: card.visible && cardRect._behaviorEnabled && !card._swiping; NumberAnimation { duration: Motion.ms(200); easing.type: card._leaving ? Easing.InCubic : Easing.OutCubic } }
        MotionBehavior on height  { gate: card.visible && cardRect._behaviorEnabled; NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic } }

        // urgency rides the outline, glyph and ring only: tinting the whole fill red drowns the text it is warning about
        // mix() returns alpha 1, so a translucent popup would snap opaque under the cursor
        color: _bodyArea.pressed && !card._swiping
            ? Theme.withAlpha(Theme.mix(Theme.popup, Theme.subtext, 0.11), Theme.popup.a)
            : card._expanded
            ? Theme.withAlpha(Theme.mix(Theme.popup, Theme.subtext, 0.06), Theme.popup.a)
            : Theme.popup

        ColorFade on color {}

        ClippingRectangle {
            id: _headerTile
            visible: card.showIconSlot
            width: card._iconSide; height: card._iconSide
            radius: Theme.radiusField
            // not while loading: a first decode takes a frame or two, and the initial flashed in before the icon
            readonly property bool _initialShown: _headerIcon.status === Image.Null || _headerIcon.status === Image.Error
            // the initial gets a tile of its own; bare, a lone dim letter reads as a missing glyph
            color: _initialShown ? Theme.withAlpha(Theme.subtext, 0.12) : "transparent"
            anchors.top:        parent.top
            anchors.left:       parent.left
            anchors.topMargin:  13
            anchors.leftMargin: 14

            ShellText {
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                objectName: "notification-initial"
                visible: _headerTile._initialShown
                text: card.fallbackInitial
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontCaption
                font.weight: Font.DemiBold
            }

            ShellIcon {
                id: _headerIcon
                anchors.fill: parent
                side: card._iconSide
                // a deleted temp icon is still a valid path, so only the load failing reveals it
                property bool _fellBack: false
                readonly property string _primary: card.hasNotificationImage
                    && !card.showContentImage && _previewImg.status === Image.Ready
                    ? card.notificationImageSource : card.appIconSource
                on_PrimaryChanged: _fellBack = false
                asyncSource: _fellBack ? card.entryIconSource : _primary
                onStatusChanged: if (status === Image.Error
                        && card.entryIconSource.length > 0
                        && card.entryIconSource !== _primary)
                    _fellBack = true
            }
        }

        Column {
            id: contentCol
            z: 2
            anchors {
                top:         parent.top
                left:        parent.left
                right:       parent.right
                topMargin:   13
                leftMargin:  card.showIconSlot ? 22 + card._iconSide : 16
                rightMargin: 16
            }
            spacing: 5

            Item {
                width:  parent.width
                height: _summary.implicitHeight

                ShellText {
                    id: _critIcon
                    visible: card.isCritical
                    anchors.left: parent.left
                    // an expanded summary wraps, so centre on its first line rather than the block
                    anchors.top: _summary.top
                    anchors.topMargin: Math.round((_summary.contentHeight
                        / Math.max(1, _summary.lineCount) - height) / 2)
                    text:           "󰀦"
                    color:          Theme.error
                    font.pixelSize: Settings.fontSize + 1
                }

                ShellText {
                    id: _summary
                    anchors.left:       card.isCritical ? _critIcon.right : parent.left
                    anchors.leftMargin: card.isCritical ? 6 : 0
                    anchors.right:      parent.right
                    anchors.rightMargin: card._iconSide + 6
                    text:             card.titleText
                    // a message in Hebrew or Arabic reads from the right, as its body does; the labels around it keep to the start
                    horizontalAlignment: SafeText.startsRightToLeft(text) ? Text.AlignRight : Text.AlignLeft
                    // glyph, rim and ring already carry urgency; red text on the red-tinted fill only costs contrast
                    color:            Theme.text
                    font.pixelSize:   Settings.fontSize + 1
                    font.weight:      Font.DemiBold
                    wrapMode:         Text.Wrap
                    // a sender that puts its whole message in the summary gets the lines a body would have had
                    maximumLineCount: card._expanded ? Notifications.maxSummaryChars : card.hasBody ? 1 : 3
                    elide:            card._expanded ? Text.ElideNone : Text.ElideRight
                    ColorFade on color {}
                }
            }

            // the conversation reads downward to the newest message; hovering shows every line the card kept
            Column {
                id: _earlier
                visible: card.earlierLines.length > 0
                width: parent.width
                spacing: 2

                Repeater {
                    model: card._expanded ? card.earlierLines : card.earlierLines.slice(-2)
                    delegate: ShellText {
                        required property string modelData
                        width: _earlier.width
                        text: modelData
                        horizontalAlignment: SafeText.startsRightToLeft(text) ? Text.AlignRight : Text.AlignLeft
                        color: Theme.menuTextQuiet
                        font.pixelSize: Settings.fontLabel
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }
                }
            }

            ShellText {
                visible:          card.hasBody
                width:            parent.width
                text:             card.bodyText
                horizontalAlignment: SafeText.startsRightToLeft(text) ? Text.AlignRight : Text.AlignLeft
                color:            Theme.withAlpha(Theme.menuTextMuted, 0.82)
                font.pixelSize:   Settings.fontLabel
                wrapMode:         Text.Wrap
                maximumLineCount: card._expanded ? Notifications.maxBodyChars : 3
                elide:            card._expanded ? Text.ElideNone : Text.ElideRight
            }

            Item {
                visible: card.hasProgress
                width:   parent.width
                height:  card.hasProgress ? 10 : 0

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width:  parent.width
                    height: 3; radius: 1.5
                    color:  Theme.menuTrack

                    Rectangle {
                        width: {
                            const v = Math.max(0, Math.min(1, card.progressValue))
                            return v <= 0 ? 0 : Math.max(parent.radius * 2, parent.width * v)
                        }
                        height: parent.height; radius: parent.radius
                        color:  Theme.accent
                        MotionBehavior on width {
                            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }

            ClippingRectangle {
                id: _previewClip
                visible: card.showContentImage
                width:  parent.width
                height: Math.round(Math.min(150, parent.width * 0.5))
                radius: Theme.radiusInline
                color:  "transparent"
                antialiasing: true

                Image {
                    id: _previewImg
                    anchors.fill: parent
                    source: card.hasContentImage ? card.contentImageSource : ""
                    // height bound too: width alone lets a tall portrait decode at full height
                    sourceSize.width: 640
                    sourceSize.height: 640
                    fillMode: Image.PreserveAspectCrop
                    // its own source, read as it changes and before the load: a sender's pixmap stays off qt's image thread
                    asynchronous: !IconResolver.isMemoryImage(source)
                    // one-shot content, keep it out of the pixmap cache
                    cache: false
                }

                OutlineBorder {
                    radius: _previewClip.radius
                    outlineColor: Theme.menuControlLine
                }
            }

            Flow {
                id: _actionsFlow
                visible: card.actionList.length > 0
                width: parent.width
                topPadding: 4
                bottomPadding: 2
                spacing: 8
                readonly property real _preferredButtonWidth: {
                    let widest = 64
                    for (const child of _actionsFlow.children)
                        if (child.preferredWidth !== undefined)
                            widest = Math.max(widest, child.preferredWidth)
                    return widest
                }
                readonly property int columns: card.actionColumns(
                    width, _preferredButtonWidth, card.actionList.length)

                Repeater {
                    model: card.actionList
                    delegate: Rectangle {
                        id: _actBtn
                        required property var modelData
                        required property int index
                        readonly property color _tint: card.isCritical ? Theme.error : Theme.accent
                        readonly property real preferredWidth: Math.ceil(_actionMetrics.advanceWidth) + 24
                        readonly property int _inRow: card.actionsInRow(
                            index, card.actionList.length, _actionsFlow.columns)

                        // whole device pixels, rounded down so a row never outgrows the flow and wraps
                        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                        transform: PixelSnap { item: _actBtn; dpr: _actBtn._dpr }
                        width: Math.max(0, Math.floor((_actionsFlow.width
                            - _actionsFlow.spacing * (_inRow - 1)) / _inRow * _dpr) / _dpr)
                        height: Metrics.rowHeightFor(30)
                        radius: Theme.radiusInline
                        antialiasing: true
                        color: _actMa.pressed       ? Theme.withAlpha(_tint, 0.24)
                             : _actMa.containsMouse ? Theme.withAlpha(_tint, 0.13)
                             :                        Theme.menuControl
                        ColorFade on color {}

                        TextMetrics {
                            id: _actionMetrics
                            font.family: Settings.font
                            font.pixelSize: Settings.fontLabel
                            font.weight: Font.Medium
                            text: card._actionText(_actBtn.modelData)
                        }

                        OutlineBorder {
                            radius: _actBtn.radius
                            outlineColor: (_actMa.containsMouse || _actMa.pressed)
                                ? Theme.withAlpha(_actBtn._tint, 0.50)
                                : Theme.withAlpha(_actBtn._tint, 0.22)
                            ColorFade on outlineColor {}
                        }

                        ShellText {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, _actBtn.width - 16)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: card._actionText(_actBtn.modelData)
                            color: _actMa.containsMouse ? _actBtn._tint : Theme.withAlpha(Theme.text, 0.85)
                            font.pixelSize: Settings.fontLabel
                            font.weight: Font.Medium
                            ColorFade on color {}
                        }

                        Accessible.role: Accessible.Button
                        Accessible.name: card._actionText(_actBtn.modelData)
                        Accessible.focusable: true
                        Accessible.onPressAction: card.invokeAction(_actBtn.modelData)
                        KeyboardFocus { onActivated: card.invokeAction(_actBtn.modelData) }

                        MouseArea {
                            id: _actMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.invokeAction(_actBtn.modelData)
                        }
                    }
                }
            }

            ActionButton {
                visible: card.hasInlineReply && !card._replyOpen
                width: parent.width
                label: "Reply"
                accessibleName: "Reply to " + (card.appNameText || "notification")
                accentColor: card.isCritical ? Theme.error : Theme.accent
                onTriggered: card.beginReply()
            }

            Rectangle {
                id: _replyField
                visible: card.hasInlineReply && card._replyOpen
                width: parent.width
                height: Metrics.rowHeightFor(36)
                radius: Theme.radiusField
                antialiasing: true
                color: Theme.menuControl

                OutlineBorder {
                    radius: _replyField.radius
                    outlineColor: _replyInput.activeFocus
                        ? Theme.withAlpha(card.isCritical ? Theme.error : Theme.accent,
                            Theme.focusRingSoftAlpha)
                        : Theme.menuControlLine
                    ColorFade on outlineColor {}
                }

                TextInput {
                    id: _replyInput
                    activeFocusOnTab: true
                    anchors.left: parent.left
                    anchors.leftMargin: 11
                    anchors.right: _replyCancel.left
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                    font.family: Settings.font
                    font.pixelSize: Settings.fontSize
                    clip: true
                    maximumLength: 2048
                    onAccepted: card.submitReply()
                    Keys.onEscapePressed: event => {
                        card.cancelReply()
                        event.accepted = true
                    }

                    Accessible.name: "Reply to " + (card.appNameText || "notification")
                    FocusScroll { revealTarget: _replyField }

                    ShellText {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: _replyInput.text.length === 0
                        text: card.replyPlaceholder
                        color: Theme.menuTextDetail
                        font.pixelSize: Settings.fontSize
                        elide: Text.ElideRight
                    }
                }

                IconButton {
                    id: _replyCancel
                    anchors.right: _replySend.left
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Metrics.rowHeightFor(28)
                    glyph: "󰅖"
                    accessibleName: "Cancel reply"
                    onTriggered: card.cancelReply()
                }

                IconButton {
                    id: _replySend
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Metrics.rowHeightFor(28)
                    glyph: "󰒊"
                    accessibleName: "Send reply"
                    enabled: _replyInput.text.trim().length > 0
                    accentColor: card.isCritical ? Theme.error : Theme.accent
                    onTriggered: card.submitReply()
                }
            }

            Row {
                width: parent.width
                spacing: 6

                ShellText {
                    id: _appCap
                    anchors.verticalCenter: parent.verticalCenter
                    visible:        text.length > 0
                    text:           card.captionText
                    color:          Theme.withAlpha(Theme.menuTextMuted, card.isCritical ? 0.92 : 0.82)
                    font.pixelSize: Settings.fontMicro
                    font.weight:    Font.Medium
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing:  0.6
                    elide:          Text.ElideRight
                    width: Math.min(implicitWidth, Math.max(0, parent.width - _capDot.implicitWidth - _capTime.implicitWidth - parent.spacing * 2
                        - (card.earlierCount > 0 ? _capThreadDot.implicitWidth + _capThread.implicitWidth + parent.spacing * 2 : 0)))
                }

                ShellText {
                    id: _capDot
                    anchors.verticalCenter: parent.verticalCenter
                    visible: _appCap.visible
                    text:  "·"
                    color: Theme.withAlpha(Theme.menuTextFaint, 0.62)
                    font.pixelSize: Settings.fontMicro
                }

                ShellText {
                    id: _capTime
                    anchors.verticalCenter: parent.verticalCenter
                    text:           card._timeLabel
                    color:          Theme.withAlpha(Theme.menuTextFaint, 0.82)
                    font.pixelSize: Settings.fontMicro
                }

                ShellText {
                    id: _capThreadDot
                    anchors.verticalCenter: parent.verticalCenter
                    visible: _capThread.visible
                    text:  "·"
                    color: Theme.withAlpha(Theme.menuTextFaint, 0.62)
                    font.pixelSize: Settings.fontMicro
                }

                ShellText {
                    id: _capThread
                    anchors.verticalCenter: parent.verticalCenter
                    visible:        card.earlierCount > 0
                    text:           card.earlierCount + " earlier"
                    color:          Theme.withAlpha(Theme.menuTextFaint, 0.82)
                    font.pixelSize: Settings.fontMicro
                }
            }
        }

        MouseArea {
            id: _bodyArea
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            preventStealing: card._swiping
            property point _press
            property bool _swiped: false
            onPressed: (mouse) => {
                _swiped = false
                _press = mapToItem(card, mouse.x, mouse.y)
            }
            onPositionChanged: (mouse) => {
                if (!(pressedButtons & Qt.LeftButton)) return
                const p = mapToItem(card, mouse.x, mouse.y)
                if (!card._swiping) {
                    const dx = Math.abs(p.x - _press.x)
                    if (dx < Qt.styleHints.startDragDistance || dx < Math.abs(p.y - _press.y)) return
                    _swiped = true
                    card._beginSwipe(p.x)
                }
                card._moveSwipe(p.x)
            }
            onReleased: card._endSwipe(true)
            onCanceled: card._endSwipe(false)
            onClicked: (mouse) => {
                if (_swiped) return
                if (mouse.button === Qt.RightButton) { card.dismiss(); return }
                if (mouse.button === Qt.MiddleButton)
                    WindowActions.focusNotificationSource(card.notification)
                else
                    card.activatePrimary()
            }
        }

        Item {
            id: _closeDisc
            anchors.top:         parent.top
            anchors.right:       parent.right
            // the disc rides the content grid and centres on the summary's first line
            anchors.topMargin:   13 + (_summary.contentHeight
                / Math.max(1, _summary.lineCount) - height) / 2
            anchors.rightMargin: 16
            width: card._iconSide; height: card._iconSide
            readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
            transform: PixelSnap { item: _closeDisc; dpr: _closeDisc._dpr }
            opacity: card._expanded ? 1.0 : 0.48

            Rectangle {
                anchors.fill: parent
                radius: Theme.capsuleRadius(height)
                antialiasing: true
                color: _closeTap.pressed ? Theme.withAlpha(Theme.error, 0.24)
                    : _closeHover.hovered ? Theme.withAlpha(Theme.error, 0.18) : Theme.menuControl
                scale: _closeTap.pressed ? 0.94 : 1.0
                MotionBehavior on scale {
                    NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
                }
                ColorFade on color {}
                OutlineBorder {
                    radius: parent.radius
                    outlineColor: _closeHover.hovered ? Theme.withAlpha(Theme.error, 0.32) : Theme.menuControlLine
                    ColorFade on outlineColor {}
                }
            }
            z: 2
            MotionBehavior on opacity      {NumberAnimation { duration: Motion.fast } }
            Accessible.role: Accessible.Button
            Accessible.name: "Dismiss notification"
            Accessible.focusable: true
            Accessible.onPressAction: card.dismiss()
            KeyboardFocus { onActivated: card.dismiss() }

            HoverHandler { id: _closeHover; cursorShape: Qt.PointingHandCursor }
            TapHandler   { id: _closeTap; onTapped: card.dismiss() }
            ShellText {
                anchors.centerIn: parent
                text:  "󰅖"
                color: _closeHover.hovered ? Theme.error : Theme.withAlpha(Theme.menuTextMuted, 0.78)
                font.pixelSize: Settings.fontCaption
                ColorFade on color {}
            }
        }
    }

    Item {
        anchors.fill: cardRect
        opacity: cardRect.opacity

        OutlineBorder {
            radius: cardRect.radius
            // two device pixels at 1.25: one reads as a broken hairline over whatever is behind a floating card
            outlineWidth: card._borderWidth
            outlineColor: card.isCritical
                ? Theme.withAlpha(Theme.error,  0.62)
                : Theme.outline
            ColorFade on outlineColor { duration: Motion.medium }
        }
    }

    Loader {
        anchors.fill: cardRect
        active: card._showCountdown || card._rimHeld
        opacity: cardRect.opacity
        sourceComponent: PerimeterProgress {
            paused: card.quietPaint
            // follow the outline instead of drawing a second ring inside it
            inset: card._borderWidth / 2
            arcWidth: card._borderWidth
            cornerRadius: cardRect.radius
            progress: card._timeoutProgress
            arcColor: Theme.withAlpha(card.isCritical ? Theme.error
                : (card._timeoutProgress < 0.30 ? Theme.warning : Theme.accent), 0.80)
        }
    }
}
