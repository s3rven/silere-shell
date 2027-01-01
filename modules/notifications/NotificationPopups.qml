pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../../config"
import "../../services"
import "../common"
import "StackLayout.js" as StackLayout

PanelWindow {
    id: win

    property ShellScreen targetScreen: Notifications.surfaceScreen

    WlrLayershell.namespace: "silere-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    // a reply starts exclusive, then drops to on demand: a mapped layer turning on demand gets no keys until the pointer moves, and exclusive alone takes every key and click in the session
    WlrLayershell.keyboardFocus: !win._replyOwner ? WlrKeyboardFocus.None
        : _replyGrab.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    screen:         targetScreen
    // with no room beside an open card and nothing critical it comes down, so a critical one maps over that card; one that
    // was there first maps once more, or the card opened after it covers it and every critical one that follows
    visible: !Notifications.screenShareSilenced && !win._lifting && (!win._tight || win._holdsCard)
    property bool _lifting: false
    readonly property bool _covered: win._tight && OverlayCoordinator.cardOwner?.popupCard?.drawn === true
    on_CoveredChanged: {
        if (!win._covered || !win.visible) return
        win._lifting = true
        Qt.callLater(() => win._lifting = false)
    }
    color:          "transparent"
    exclusiveZone:  -1

    property var _replyOwner: null
    // a card held back from a screen share starts its countdown when it is first shown, not when it arrived
    readonly property real _createdAt: Date.now()

    function _setReplyFocus(owner, active: bool): void {
        if (!active) {
            if (win._replyOwner !== owner) return
            _replyGrab.stop()
            win._replyOwner = null
            return
        }
        // the keys go to the reply: an open panel would keep them
        OverlayCoordinator.closeAll()
        const previous = win._replyOwner
        if (previous && previous !== owner) previous.cancelReply()
        _replyGrab.restart()
        win._replyOwner = owner
        // a PanelWindow has no requestActivate(); the keyboard focus above hands the layer the keys
        Qt.callLater(function() {
            if (win._replyOwner !== owner) return
            owner.focusReplyInput()
        })
    }

    // long enough for a frame to commit the exclusive state before on demand replaces it
    Timer { id: _replyGrab; interval: 200 }

    readonly property int _shadowPad: ShellSettings.barShadow ? 16 : 0
    // the body wraps at 3 lines collapsed, so a card pinned at one width elides sooner as type grows
    readonly property int _cardW: Math.max(1, Math.min(
        Metrics.snap4(420 * Settings.fontSize / 12),
        targetScreen ? targetScreen.width - 24 - _shadowPad : 420))
    readonly property bool _hasBar: Metrics.barPresent(targetScreen)
    readonly property real _barSideGap: _hasBar && targetScreen ? Metrics.barSideGapOn(targetScreen, targetScreen.width) : 0
    // under a floating top bar the stack lines up with the bar's end; beside a side bar it stands as far off it as the menu
    readonly property real _edgeMargin: ShellSettings.barFloating && _hasBar && !Metrics.barVertical ? Math.max(0, _barSideGap) : 10
    readonly property real _sideRoom: Metrics.barSideClearanceOn(targetScreen, !_left, 8)
    readonly property real _sideMargin: _sideRoom > 0 ? Metrics.snap4Up(_sideRoom) - _outPad : Math.max(0, _edgeMargin - _outPad)
    readonly property int _barClearance: Metrics.popupClearanceOn(targetScreen, 6)
    readonly property int _availableH: targetScreen
        ? Math.max(64, Math.floor(targetScreen.height - _barClearance - 12)) : 640
    readonly property int _availableContentH: Math.max(48,
        _availableH - 12 - _shadowPad)

    // the stack makes room for a card open on its screen by moving inside this window, which stays as it is
    readonly property real _columnX: !targetScreen ? 0
        : _left ? margins.left + _outPad
        : _center ? Math.round((targetScreen.width - _cardW) / 2)
        : targetScreen.width - margins.right - _outPad - _cardW
    readonly property real _columnStart: (_barBottom ? margins.bottom : margins.top) + 8
    readonly property var _beside: StackLayout.besideCard(
        targetScreen && OverlayCoordinator.cardScreen === targetScreen ? OverlayCoordinator.cardRect : null,
        { x: _columnX, width: _cardW, start: _columnStart, room: _availableContentH },
        targetScreen ? targetScreen.height : 0, _barBottom)
    readonly property bool _tight: _beside.tight
    // with nothing critical in it a stack with no room folds away where it stands
    readonly property var _place: _tight && _pinnedOlder === 0 ? { shift: 0, room: _availableContentH } : _beside
    // a strip above Settings holds a card or two and no button of the stack's own
    readonly property bool _chipRoom: !win._tight && win._place.room >= 240
    readonly property bool _holdsCard: {
        void win._slotsRevision
        for (let i = 0; i < stack.count; i++) if (stack.itemAt(i)?.shouldLoad) return true
        return false
    }
    readonly property real _shift: _shiftGlide.value
    SmoothGlide {
        id: _shiftGlide
        target: win._place.shift
        gate: win.presented
        duration: Motion.medium
    }
    // where the stack takes clicks on the screen, for a popup's catcher to leave alone
    readonly property rect inputRect: Qt.rect(_columnX, _barBottom
            ? (targetScreen ? targetScreen.height : 0) - _columnStart - _shift - outerCol.height : _columnStart + _shift,
        _cardW, visible ? outerCol.height : 0)

    // the strip out to the screen's edge is part of the window, or a card leaving was sliced off before it got there
    readonly property real _outPad: _center ? 0 : Math.max(_shadowPad, Math.min(_edgeMargin, _cardW + 16))
    implicitWidth:  _cardW + 24 + Math.max(_shadowPad, _outPad)
    // constant: every implicitHeight change reconfigures the layer surface and drops the pointer mid-hover; the mask keeps input on the column
    implicitHeight: _availableH

    readonly property string _pos:     ShellSettings.notifPosition
    readonly property bool   _left:     _pos === "top-left"
    readonly property bool   _center:   _pos === "top-center"
    readonly property int    _slideDir: _center ? 0 : (_left ? -1 : 1)
    readonly property bool   _barBottom: Metrics.barAtBottom
    // the stack reads outward from the bar: newest card first, older ones behind the more chip
    readonly property bool   _newestFirst: !_barBottom
    readonly property int    _lastVisualIndex: {
        if (!_newestFirst) return stack.count - 1
        const older = win._olderThanShown
        for (let i = 0; i < older; i++)
            if (win._isPinned(Notifications.popupModel.values[i])) return i
        return stack.count - _visibleCards
    }

    // share one layout pass across all cards; count moves before delegates exist,
    // so re-read on their arrival as well as on height and visibility changes
    property int _slotsRevision: 0
    readonly property var _slotLayout: {
        void win._slotsRevision
        return StackLayout.measure(stack, win._newestFirst)
    }
    function _slotTop(index: int): real {
        // removed delegates briefly have index -1 while their gap closes
        if (index < 0) return win._newestFirst ? win._slotLayout.height : 0
        if (index >= win._slotLayout.tops.length)
            return win._newestFirst ? 0 : win._slotLayout.height
        return win._slotLayout.tops[index] ?? 0
    }
    readonly property real _stackHeight: win._slotLayout.height

    function _alignedX(containerWidth: real, itemWidth: real): real {
        if (win._left) return 0
        if (win._center) return Math.round((containerWidth - itemWidth) / 2)
        return containerWidth - itemWidth
    }

    // inline components can't reach the enclosing file's ids, so alignment arrives as flags
    component NotifChip: Item {
        id: chip

        property bool shown: false
        property bool alignLeft: false
        property bool alignCenter: false
        property string glyph: ""
        property string label: ""
        property color tint: Theme.accent
        readonly property bool pressed: _tap.pressed
        readonly property Item surface: _surface

        signal triggered()

        width:   parent ? parent.width : 0
        height:  shown ? Metrics.rowHeightFor(32) : 0
        clip:    true
        enabled: shown
        visible: height > 0.5

        Disclosure on height { counts: false }

        // glass needs the popup fill under the control tint, as a card has; the chip is not inside one
        Rectangle {
            anchors.fill: _surface
            radius: _surface.radius
            antialiasing: true
            color: Theme.popup
        }

        Rectangle {
            id: _surface
            x: chip.alignLeft ? 0
                : chip.alignCenter ? Math.round((parent.width - width) / 2)
                : parent.width - width
            anchors.verticalCenter: parent.verticalCenter
            width:  _row.implicitWidth + 24
            height: Metrics.rowHeightFor(32)
            radius: Theme.capsuleRadius(height)
            antialiasing: true
            // the popup window is transparent, so an alpha tint would let the desktop through - blend into the base
            color: chip.pressed ? Theme.blend(Theme.menuControl, chip.tint, 0.26)
                : _hover.hovered ? Theme.blend(Theme.menuControl, chip.tint, 0.15) : Theme.menuControl

            ColorFade on color {}

            OutlineBorder {
                radius: _surface.radius
                outlineWidth: 1
                outlineColor: _hover.hovered
                    ? Theme.withAlpha(chip.tint, 0.42) : Theme.menuControlLine
                ColorFade on outlineColor {}
            }

            Accessible.role: Accessible.Button
            Accessible.name: chip.label
            Accessible.focusable: chip.shown
            Accessible.onPressAction: chip.triggered()
            KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

            HoverHandler { id: _hover; cursorShape: Qt.PointingHandCursor }
            TapHandler   { id: _tap; onTapped: chip.triggered() }

            Row {
                id: _row
                anchors.centerIn: parent
                spacing: 6

                ShellText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.glyph
                    color: _hover.hovered ? Theme.inkFor(chip.tint)
                        : Theme.withAlpha(Theme.menuTextMuted, 0.76)
                    font.pixelSize: Settings.fontSize
                    ColorFade on color {}
                }

                ShellText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.label
                    color: _hover.hovered ? Theme.withAlpha(Theme.text, 0.90)
                        : Theme.withAlpha(Theme.menuTextMuted, 0.86)
                    font.pixelSize: Settings.fontSize + 1
                    font.weight: Font.Medium
                    ColorFade on color {}
                }
            }
        }
    }

    anchors {
        top:    !win._barBottom
        bottom: win._barBottom
        left:   win._left
        right:  !win._left && !win._center
    }

    margins {
        top:    win._barBottom ? 6 : Metrics.popupClearanceOn(win.targetScreen, 2)
        bottom: win._barBottom ? Metrics.popupClearanceOn(win.targetScreen, 2) : 0
        right: win._pos === "top-right" ? win._sideMargin : 0
        left:  win._left ? win._sideMargin : 0
    }
    mask: Region { item: outerCol }
    // the mask spans the whole column, so the window's empty top corner takes clicks too
    ContextMenuGuard {}
    BackgroundEffect.blurRegion: Region {
        regions: [_cardsBlur, _clearBlur, _moreBlur]
    }
    Region { id: _cardsBlur; regions: win._blurShapes.concat([_movesClip, _viewportClip]) }
    // a region only re-reads its own item's geometry, so each chip nests in its moving slot and the column
    Region {
        id: _clearBlur
        item: _clearChip.visible ? _clearChip : null
        Region { item: _clearButton; radius: Math.round(_clearButton.radius); intersection: Intersection.Intersect }
        Region { item: outerCol; intersection: Intersection.Intersect }
    }
    Region {
        id: _moreBlur
        item: _moreChip.visible ? _moreChip : null
        Region { item: _moreChip.surface; radius: Math.round(_moreChip.surface.radius); intersection: Intersection.Intersect }
        Region { item: outerCol; intersection: Intersection.Intersect }
    }
    property var _blurShapes: []
    property real _stir: 0
    // an item region only follows its own geometry: this one, of no width, re-places the cards when the stack scrolls,
    // shifts or resizes, or a card leans
    Item { id: _stackMoves; x: _cardScroll.contentItem.y + win._stir; y: outerCol.y; height: _cardViewport.y + outerCol.height + _cardScroll.contentItem.height }
    Region { id: _movesClip; item: _stackMoves }
    // only a stack that scrolls cuts its cards
    Item { id: _wholeWindow; anchors.fill: parent }
    Region { id: _viewportClip; item: _cardScroll.clip ? _cardScroll : _wholeWindow; intersection: Intersection.Intersect }

    property var _pendingDismissItems: []
    readonly property int _pendingDismissAll: _pendingDismissItems.length
    property bool _showAll: false
    property int _batchExits: 0
    readonly property bool _dismissing: win._pendingDismissAll > 0 || _cascadeTimer.running

    property bool _quietPaint: false

    QtObject {
        id: _countdownClock
        signal tick()
    }
    // one frame per tick for the whole stack, and no wakeups at all while every card on screen is persistent or paused
    readonly property bool _countdownWanted: {
        void win._slotsRevision
        for (let i = 0; i < stack.count; i++) {
            const slot = stack.itemAt(i)
            if (slot && slot.cardItem && slot.cardItem._countdownRunning) return true
        }
        return false
    }
    Timer {
        interval: 50
        repeat: true
        running: win.visible && win._countdownWanted && !Idle.isIdle
        onTriggered: _countdownClock.tick()
    }

    // loaded past the limit: a critical card until dismissed, and one with a reply being typed
    function _isPinned(n): bool {
        return Notifications.urgencyOf(n) === NotificationUrgency.Critical || (!!n && n.id === Notifications.replyingId)
    }
    // a critical card stays until dismissed, so newer ones must not fold it behind the more chip
    readonly property int _olderThanShown: win._tight ? Notifications.popupModel.values.length
        : win._showAll || ShellSettings.notifMaxVisible <= 0 ? 0
        : Math.max(0, Notifications.popupModel.values.length - ShellSettings.notifMaxVisible)
    readonly property int _pinnedOlder: {
        const values = Notifications.popupModel.values
        let n = 0
        for (let i = 0; i < win._olderThanShown; i++) if (win._isPinned(values[i])) n++
        return n
    }
    readonly property int _visibleCards: win._tight ? win._pinnedOlder
        : win._showAll || ShellSettings.notifMaxVisible <= 0 ? stack.count
        : Math.min(stack.count, ShellSettings.notifMaxVisible + win._pinnedOlder)

    function _noteLeaving(): void {
        win._quietPaint = true
        _quietPaintHold.restart()
    }

    Timer {
        id: _quietPaintHold
        interval: Motion.ms(290) + 90
        onTriggered: win._quietPaint = false
    }

    function revealAll(): void {
        if (Notifications.activeCount > 0) win._showAll = true
    }

    // the keyboard's verbs (NotificationKeys). The newest card still on screen is what dunst and mako mean by the last one;
    // the model is in arrival order whichever way the bar stacks it, so the newest is the last slot
    function newestCard(): var {
        for (let i = stack.count - 1; i >= 0; i--) {
            const slot = stack.itemAt(i)
            const card = slot ? slot.cardItem : null
            if (card && !card._leaving && card._canInteract) return card
        }
        return null
    }
    function keyDismissNewest(): bool {
        const card = win.newestCard()
        if (!card) return false
        card.dismiss()
        return true
    }
    function keyInvokeNewest(): bool {
        const card = win.newestCard()
        if (!card) return false
        card.activatePrimary()
        return true
    }
    function keyDismissAll(): bool {
        if (win._dismissing || !win.newestCard()) return false
        win.dismissAll()
        return true
    }
    Component.onCompleted: NotificationKeys.surface = win
    Component.onDestruction: if (NotificationKeys.surface === win) NotificationKeys.surface = null

    function dismissAll(): void {
        if (win._dismissing) return

        const pending = []
        const inSnapshot = ({})
        const live = Notifications.list || []
        for (let n = 0; n < live.length; n++) {
            const entry = live[n]
            if (!entry || !entry.notification) continue
            pending.push({ id: entry.id, notification: entry.notification })
            inSnapshot[entry.id] = true
        }
        if (pending.length === 0) return

        // a card outside the snapshot can never report its exit, so counting it leaves the batch one short
        const items = []
        for (let i = 0; i < stack.count; i++) {
            const slot = stack.itemAt(i)
            if (!slot || !slot.cardItem || inSnapshot[slot.modelData.id] !== true) continue
            slot.cardItem.collapseOnDismiss = false
            items.push(slot.cardItem)
        }

        if (win._newestFirst) items.reverse()
        win._pendingDismissItems = pending
        win._batchExits = items.length
        if (items.length === 0) { win._dismissPendingSnapshot(); return }
        if (ShellSettings.reduceMotion) {
            for (const card of items) {
                if (typeof card?.dismiss === "function") card.dismiss()
            }
            _cascadeSafety.restart()
            return
        }
        win._cascadeItems = items
        win._cascadeIdx = 0
        _cascadeTimer.restart()
    }

    Connections {
        target: Notifications
        function onActiveCountChanged(): void {
            if (ShellSettings.notifMaxVisible > 0
                    && Notifications.activeCount <= ShellSettings.notifMaxVisible)
                win._showAll = false
        }
    }

    Connections {
        target: ShellSettings
        function onNotifMaxVisibleChanged(): void { win._showAll = false }
    }

    // the newest message replaces its own thread's top card, so the stack below keeps its
    // place instead of holding the old card's gap open under the taller replacement
    Connections {
        target: Notifications
        function onThreadFoldedInPlace(ids): void {
            for (let i = 0; i < stack.count; i++) {
                const slot = stack.itemAt(i)
                if (slot && slot.cardItem && ids.indexOf(String(slot.modelData.id)) >= 0)
                    slot.cardItem.collapseOnDismiss = false
            }
        }
    }

    // a card its sender closed is still in the stack, closed: it plays its exit, and the stack keeps it until then
    Connections {
        target: Notifications
        function onWithdrawn(notification): void {
            for (let i = 0; i < stack.count; i++) {
                const slot = stack.itemAt(i)
                if (!slot || slot.modelData !== notification || !slot.cardItem) continue
                if (slot.cardItem.withdraw()) Notifications.holdWithdrawn(notification)
            }
        }
    }

    // removing a card the moment its own exit ends snaps the still-animating cards below it upward
    function _noteBatchExit(): void {
        if (win._batchExits <= 0) return
        win._batchExits--
        if (win._batchExits > 0) return
        _cascadeSafety.stop()
        win._dismissPendingSnapshot()
    }

    // a sender can withdraw a card mid-stack with no exit of its own; a neighbour holds its space and lets it close
    function _closeGap(index: int, slot): void {
        const card = slot ? slot.cardItem : null
        const h = slot ? slot.height : 0
        if (!card || h < 1 || !card.collapseOnDismiss || !slot.visible
                || !Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) return
        const newer = stack.itemAt(index)
        const older = index > 0 ? stack.itemAt(index - 1) : null
        const below = win._newestFirst ? older : newer
        const above = win._newestFirst ? newer : older
        if (below && below.visible) below.holdGap(h, true)
        else if (above && above.visible) above.holdGap(h, false)
    }

    function _dismissPendingSnapshot(): void {
        const items = win._pendingDismissItems
        win._pendingDismissItems = []
        win._batchExits = 0
        Notifications.dismissObjects(items, false)
    }

    property var _cascadeItems: []
    property int _cascadeIdx:   0
    Timer {
        id: _cascadeTimer
        interval: 45
        repeat:   true
        triggeredOnStart: true
        onTriggered: {
            if (win._cascadeIdx >= win._cascadeItems.length) {
                running = false
                win._cascadeItems = []
                // don't clear the model here — each card finishes its own peel
                if (win._pendingDismissAll > 0) _cascadeSafety.restart()
                return
            }
            const card = win._cascadeItems[win._cascadeIdx]
            win._cascadeIdx++
            // a delegate unloaded during the cascade can leave a truthy wrapper without a dismiss method
            if (typeof card?.dismiss === "function") card.dismiss()
        }
    }

    Timer {
        id: _cascadeSafety
        interval: Math.max(400, Motion.ms(280) + 150)
        onTriggered: {
            if (win._pendingDismissAll > 0) win._dismissPendingSnapshot()
        }
    }

    // the window is built when a notification arrives, and draws only once the compositor has configured it:
    // its cards wait for that first frame to slide in (NotificationCard.windowPresented)
    property bool presented: false
    // hidden for a screen share and shown again, the window waits on the compositor once more
    onVisibleChanged: if (!visible) win.presented = false
    Connections {
        target: win.presented ? null : outerCol.Window.window
        function onFrameSwapped() { win.presented = true }
    }

    Item {
        id: outerCol
        // the chips too: on them the cards went on counting down, and one expiring moved a chip under the pointer
        HoverHandler { id: _stackHover }
        // while the pointer rests on the stack, a new message in a thread gets its own card rather than taking the
        // place of the one about to be clicked
        Binding { target: Notifications; property: "stackHeld"; value: _stackHover.hovered }
        // by y, not by an anchor for each edge: as the bar changed edge both held for a moment, which left the column, and
        // the mask over it, the window's full height
        // a multiple of 4, as StackLayout's gap: at 6 every card's top and bottom line blurred at 1.25
        y: win._barBottom ? parent.height - height - 8 - win._shift : 8 + win._shift
        anchors {
            right:  parent.right
            left:   parent.left
            rightMargin: win._left ? 0 : win._outPad
            leftMargin:  win._left ? win._outPad : 0
        }
        readonly property int spacing: StackLayout.columnSpacing
        // the stack reads outward from the bar, so clear-all stays nearest it and the more chip farthest
        readonly property var _order: win._barBottom
            ? [_moreChip, _cardViewport, _clearChip] : [_clearChip, _cardViewport, _moreChip]
        // a chip's gap folds with the chip: dropped whole as it hid, the cards closed their last 8 px in one frame
        readonly property real _chipH: Metrics.rowHeightFor(32)
        function _share(item): real {
            return item === _cardViewport ? 1 : Math.max(0, Math.min(1, item.height / outerCol._chipH))
        }
        function _gap(a, b): real {
            return outerCol.spacing * outerCol._share(a) * outerCol._share(b)
        }
        function _topOf(item): real {
            let y = 0
            let prev = null
            for (let i = 0; i < outerCol._order.length && outerCol._order[i] !== item; i++) {
                const it = outerCol._order[i]
                if (!it.visible) continue
                if (prev) y += outerCol._gap(prev, it)
                y += it.height
                prev = it
            }
            return prev && item.visible ? y + outerCol._gap(prev, item) : y
        }
        height: {
            let h = 0
            let prev = null
            for (let i = 0; i < outerCol._order.length; i++) {
                const it = outerCol._order[i]
                if (!it.visible) continue
                if (prev) h += outerCol._gap(prev, it)
                h += it.height
                prev = it
            }
            return h
        }

        Item {
            id: _clearChip
            y: outerCol._topOf(_clearChip)
            // held while a stack leaves; a lone card dismissed from a key never had it, and it pushed that card down
            readonly property bool shown: win._chipRoom && (Notifications.activeCount > 1
                || (win._dismissing && win._pendingDismissItems.length > 1))

            width:   parent.width
            height:  shown ? Metrics.rowHeightFor(32) : 0
            clip:    true
            enabled: shown
            visible: height > 0.5

            Disclosure on height { counts: false }

            Rectangle {
                x: _clearButton.x
                y: _clearButton.y
                width: _clearButton.width
                height: _clearButton.height
                radius: _clearButton.radius
                antialiasing: true
                opacity: _clearButton.opacity
                visible: _clearButton.visible
                color: Theme.popup
            }

            ConfirmButton {
                id: _clearButton
                anchors.verticalCenter: parent.verticalCenter
                x: win._alignedX(parent.width, width)
                glyph: "󰅖"
                label: "Dismiss all"
                // dismissed cards stay in history, so there is nothing to confirm; History's Clear all deletes
                needsConfirm: false
                tint: Theme.accent
                // the size and corner of Show more under the stack
                designHeight: 32
                radius: Theme.capsuleRadius(height)
                onConfirmed: win.dismissAll()
            }
        }

        Item {
            id: _cardViewport
            y: outerCol._topOf(_cardViewport)
            width: parent.width
            // not height: each card gates its own motion on visibility, and the height is their sum
            visible: stack.count > 0
            readonly property real _room: Math.max(48, win._place.room - _clearChip.height - _moreChip.height
                - outerCol.spacing * ((_clearChip.visible ? 1 : 0) + (_moreChip.visible ? 1 : 0)))
            height: Math.min(cardCol.implicitHeight, _roomGlide.value)
            // cut short by an open card it ends on a whole one; the rest wait, and still scroll
            SmoothGlide {
                id: _roomGlide
                target: win._place.room < win._availableContentH && !win._showAll
                    ? StackLayout.wholeCards(win._slotLayout, _cardViewport._room, win._barBottom) : _cardViewport._room
                gate: win.presented
                duration: Motion.medium
            }

            ShellFlickable {
                id: _cardScroll
                anchors.fill: parent
                anchors.rightMargin: win._left ? 0 : -win._outPad
                anchors.leftMargin: win._left ? -win._outPad : 0
                clip: interactive
                contentWidth: width
                contentHeight: cardCol.implicitHeight
                interactive: contentHeight > height + 1
                // with the bar below, the newest card is the last one, so an overflowing stack follows it
                onContentHeightChanged: if (win._barBottom && !moving)
                    contentY = Math.max(0, contentHeight - height)
                onHeightChanged: if (win._barBottom && !moving)
                    contentY = Math.max(0, contentHeight - height)

                Item {
                    id: cardCol
                    x: win._left ? win._outPad : 0
                    width: _cardViewport.width
                    implicitHeight: win._stackHeight
                    height: implicitHeight

                    Repeater {
                        id: stack
                        model: Notifications.popupModel
                        onItemAdded: (index, item) => {
                            win._blurShapes = win._blurShapes.concat([item.blurShape])
                            win._slotsRevision++
                            // with the bar above, a new card is drawn first: a stack scrolled down follows it up
                            if (win._newestFirst && !_cardScroll.moving) _cardScroll.contentY = 0
                        }
                        onItemRemoved: (index, item) => {
                            win._slotsRevision++
                            win._blurShapes = win._blurShapes.filter(s => s !== item.blurShape)
                            win._closeGap(index, item)
                        }

                        Item {
                            id: _slot
                            required property var modelData
                            required property int index

                            // a slot being removed reads index -1; it has to keep its card for the gap to close over
                            property bool exitHeld: false
                            // captured while the index is valid: reading the loader or its fold here makes
                            // the decision depend on the card that the decision itself creates and folds
                            property bool _keepRemovedCard: false
                            readonly property bool _inLimit: StackLayout.slotInLimit(index, stack.count,
                                ShellSettings.notifMaxVisible, win._showAll,
                                Notifications.urgencyOf(modelData) === NotificationUrgency.Critical, exitHeld,
                                // the service's id, not the card's own flag: the card exists only while this is true
                                Notifications.replyingId === modelData.id,
                                index < 0 && _keepRemovedCard, win._tight)
                            // set while its card is in view, so a card that newer ones push past the limit stays loaded
                            // through its fold instead of vanishing in one frame; the card lets go when the fold ends
                            property bool _foldHold: false
                            readonly property bool _folding: _foldHold && !_inLimit
                            readonly property bool shouldLoad: _inLimit || _foldHold
                            on_InLimitChanged: {
                                if (index >= 0) _keepRemovedCard = _inLimit && cardItem !== null
                                if (_inLimit) {
                                    if (cardItem) cardItem.unfold()
                                } else if (!cardItem || !cardItem.foldAway()) _foldHold = false
                            }
                            onCardItemChanged: {
                                if (index >= 0) _keepRemovedCard = cardItem !== null && _inLimit
                                _foldHold = cardItem !== null && _inLimit
                            }
                            Connections {
                                target: _slot.cardItem
                                function onFoldFinished() { _slot._foldHold = false }
                            }
                            readonly property var cardItem: _cardLoader.item
                            // a card leaves its slot sideways, and stands past its closing end: the slot bounds the blur
                            // only while it cuts the card too
                            Item {
                                id: _blurBounds
                                x: -win.width
                                width: _slot.width + 2 * win.width
                                height: _slot.height + (_slot.cardItem && !_slot.cardItem.clip ? win.height : 0)
                            }
                            readonly property Region blurShape: Region {
                                item: _blurBounds
                                Region {
                                    item: _slot.cardItem ? _slot.cardItem.blurItem : null
                                    radius: _slot.cardItem && _slot.cardItem.blurItem
                                        ? Math.round(_slot.cardItem.blurItem.radius) : 0
                                    intersection: Intersection.Intersect
                                }
                            }
                            property real timeoutStartedAt: 0
                            // a multiple of 4, or every card below the first lands half an output pixel off the grid at 1.25
                            readonly property real _gap: index !== win._lastVisualIndex && !(_folding && win._newestFirst) ? StackLayout.slotGap : 0
                            // newest first, a folding card sits under the new last card, which drops its gap at once: the
                            // folding card takes that gap above itself and folds it away with its own height. Only as much
                            // as the card above has grown in, or a card arriving above it opened a gap from nothing
                            readonly property real _foldGap: {
                                if (!_folding || !win._newestFirst || !cardItem) return 0
                                void win._slotsRevision
                                const above = stack.itemAt(index + 1)
                                return StackLayout.slotGap * cardItem.collapseRatio
                                    * (above && above.cardItem ? above.cardItem.collapseRatio : 0)
                            }

                            readonly property real pull: cardItem ? cardItem.pull : 0
                            SpringGlide {
                                id: _lean
                                spring: Motion.springRecoil.spring
                                damping: Motion.springRecoil.damping
                                precision: 0.2
                                target: {
                                    void win._slotsRevision
                                    if (_slot.index < 0 || ShellSettings.reduceMotion) return 0
                                    return (stack.itemAt(_slot.index - 1)?.pull ?? 0) + (stack.itemAt(_slot.index + 1)?.pull ?? 0)
                                }
                                onValueChanged: win._stir = value
                            }

                            property real _heldAbove: 0
                            property real _heldBelow: 0
                            function holdGap(h: real, aboveCard: bool): void {
                                if (aboveCard) { _heldAbove += h; _heldAboveAnim.restart() }
                                else { _heldBelow += h; _heldBelowAnim.restart() }
                            }
                            NumberAnimation {
                                id: _heldAboveAnim
                                target: _slot; property: "_heldAbove"; to: 0
                                duration: Motion.ms(190); easing.type: Easing.InOutCubic
                            }
                            NumberAnimation {
                                id: _heldBelowAnim
                                target: _slot; property: "_heldBelow"; to: 0
                                duration: Motion.ms(190); easing.type: Easing.InOutCubic
                            }

                            width: win._cardW
                            height: (cardItem
                                ? cardItem.implicitHeight + _gap * cardItem.collapseRatio : 0)
                                + _heldAbove + _heldBelow + _foldGap
                            visible: shouldLoad

                            x: win._alignedX(parent.width, width)
                            y: win._slotTop(index)

                            // a toast says when its content came: an update in place, or one back after its card closed, is new
                            property real contentAt: 0
                            Component.onCompleted: {
                                contentAt = Notifications.updateTimeFor(modelData.id)
                                if (shouldLoad) timeoutStartedAt = Math.max(contentAt, win._createdAt)
                            }
                            onShouldLoadChanged: timeoutStartedAt = shouldLoad ? Date.now() : 0

                            Connections {
                                target: Notifications
                                function onContentUpdated(notifId: int): void {
                                    if (notifId !== _slot.modelData.id) return
                                    _slot.contentAt = Date.now()
                                    if (_slot.shouldLoad) _slot.timeoutStartedAt = Date.now()
                                }
                            }

                            Loader {
                                id: _cardLoader
                                anchors.top: parent.top
                                anchors.topMargin: _slot._heldAbove + _slot._foldGap
                                x: Metrics.devicePx(_lean.value, win.devicePixelRatio)
                                width: parent.width
                                height: _slot.cardItem ? _slot.cardItem.implicitHeight : 0
                                active: _slot.shouldLoad && _slot.timeoutStartedAt > 0

                                sourceComponent: NotificationCard {
                                    notification: _slot.modelData
                                    notifId: _slot.modelData.id
                                    createdAt: _slot.contentAt
                                    timeoutStartedAt: _slot.timeoutStartedAt
                                    slideDir: win._slideDir
                                    alone: stack.count === 1
                                    windowPresented: win.presented
                                    quietPaint: win._quietPaint
                                    countdownClock: _countdownClock
                                    stackHovered: _stackHover.hovered
                                    outOfView: _slot.y + 24 > _cardScroll.contentY + _cardScroll.height
                                        || _slot.y + _slot.height - 24 < _cardScroll.contentY

                                    onLeaving: {
                                        _slot.exitHeld = true
                                        win._noteLeaving()
                                    }
                                    onReplyFocusRequested: (owner, active) =>
                                        win._setReplyFocus(owner, active)

                                    onDismissRequested: (id, notification, expired) => {
                                        if (win._batchExits > 0
                                                && win._pendingDismissItems.some(it => it.id === id)) {
                                            win._noteBatchExit()
                                            return
                                        }
                                        Notifications.dismissObject(id, notification, expired)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ListEdgeLines {
                anchors.fill: parent
                visible: _cardScroll.interactive
                list: _cardScroll
            }
        }

        NotifChip {
            id: _moreChip
            y: outerCol._topOf(_moreChip)
            readonly property int _extra: !win._showAll && ShellSettings.notifMaxVisible > 0
                ? Math.max(0, Notifications.activeCount - ShellSettings.notifMaxVisible
                    - win._pinnedOlder) : 0
            // the chip collapses after the count reaches zero, so it keeps the last count it showed
            property int _label: 1
            on_ExtraChanged: if (_extra > 0) _label = _extra
            Component.onCompleted: if (_extra > 0) _label = _extra
            shown:          _extra > 0 && win._chipRoom
            alignLeft:      win._left
            alignCenter:    win._center
            glyph:          "󰂚"
            label:          "Show " + _label + " more"
            onTriggered:    win.revealAll()
        }
    }
}
