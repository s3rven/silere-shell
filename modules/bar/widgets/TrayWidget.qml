pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property var screen: null
    property bool compact: ShellSettings.barCompact
    property bool barActive: true
    // the pointer is still over the tray's bar zone, so a revealed app name waits for it to leave, as the pills do
    property bool holdOpen: false
    // as across the bar: the hold keeps the last icon rested on named, and resting on the next one closes it
    property Item _heldTile: null
    readonly property Item sideDetailItem: root._heldTile?.hovered ? root._heldTile : null
    readonly property string sideDetail: root.sideDetailItem?.label ?? ""
    onHoldOpenChanged: if (!root.holdOpen) {
        root._heldTile = null
        if (!root._focusInside) root._opened = false
    }

    // folded behind an arrow until the pointer settles on it, as a pill's detail opens, and held open while the pointer
    // stays in the zone, a menu from it is up, or the keyboard is inside it
    readonly property bool folds: ShellSettings.trayCollapsed
    // the arrow clicked or pressed: open until the pointer and the keyboard have both left
    property bool _opened: false
    readonly property bool _menuHere: TrayMenuState.open
        && (TrayMenuState.anchorSource?.parent === _row || TrayMenuState.anchorSource?.parent === _pinnedRow)
    readonly property bool _focusInside: {
        for (let i = root.Window.activeFocusItem; i; i = i.parent) if (i === root) return true
        return false
    }
    on_FocusInsideChanged: if (!root._focusInside && !root.holdOpen) root._opened = false
    readonly property bool unfolded: !root.folds || root.holdOpen || root._opened || root._menuHere || root._focusInside
    property real _unfold: root.unfolded ? 1 : 0
    MotionBehavior on _unfold {NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }
    // the arrow eases in and out with the setting, on the icons' curve, so turning the collapse off unfolds instead of
    // snapping the whole tray open in one frame
    property real _foldIn: root.folds ? 1 : 0
    MotionBehavior on _foldIn {NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }
    function _folded(item): bool {
        const key = ShellSettings.trayKey(item)
        return !ShellSettings.trayItemHidden(key) && !ShellSettings.trayItemPinned(key)
    }
    // with every app pinned there is nothing behind the arrow, and no arrow
    readonly property bool _anyFoldable: root._trayItems.some(i => i && root._folded(i))
    readonly property bool _anyFolded: root.folds && root._anyFoldable
    // an app asking for attention behind the fold lights the arrow instead
    readonly property bool _attentionFolded: root.folds && !root.unfolded
        && root._trayItems.some(i => i && i.status === Status.NeedsAttention && root._folded(i))
    // and, as in a bar zone, a name whose fold would slide the icon now rested on stays out until the hold ends:
    // hung from the right, folding a name moves the icons left of it; from the left, those right of it; centred, all
    readonly property bool _centred: ShellSettings.barWidgetOrderCenterKeys.indexOf("tray") >= 0
    function _foldMoves(tile: Item, held: Item): bool {
        if (!held || !root.holdOpen) return false
        if (root._centred) return true
        let at = -1, heldAt = -1
        for (let i = 0; i < _items.count; i++) {
            const t = _items.itemAt(i)
            if (t === tile) at = i
            if (t === held) heldAt = i
        }
        return root.labelLeads ? heldAt < at : heldAt > at
    }
    property var trayModel: SystemTray.items
    Component.onCompleted: {
        TrayMenuState.recoverOrphanItems()
        Qt.callLater(root._goLive)
    }
    // the tiles a bar starts with land whole; an app that joins later opens its cell
    property bool _tilesLive: false
    function _goLive(): void { root._tilesLive = true }
    readonly property var _trayItems: root.trayModel
        ? (Array.isArray(root.trayModel) ? root.trayModel : (root.trayModel.values ?? [])) : []
    readonly property bool show: ShellSettings.trayWidget
        && root._trayItems.some(i => i && !ShellSettings.trayItemHidden(ShellSettings.trayKey(i)))
    readonly property bool contentVisible: root.show
    readonly property bool _canInteract: root.enabled && root.visible && root.show && root.barActive && !Idle.isIdle
    readonly property bool layoutVisible: show || implicitWidth > 0.5
    // the bar height is a ceiling, not the source: the old barHeight*0.44 ignored uiScale
    // entirely, so tray icons were the one thing that could not follow the interface scale
    readonly property int iconSize: Math.max(12,
        // capped by the pill row too, as workspace icons are: the bar height alone drew Large and XL the same at 125%
        Math.min(Math.max(Math.round(Metrics.barHeight * 0.62), Metrics.barRowHeight - 4),
            Math.round(ShellSettings.barIconSize * ShellSettings.uiScale) + 4))
    readonly property int _pad: Metrics.pillPadFor(compact)
    readonly property int _labelGap: Metrics.pillGapFor(compact)
    // each icon owns a pill's padding, so the hover cap fills its cell, as on a glyph pill
    readonly property int cellWidth: root.iconSize + root._pad * 2
    // icons sit two thirds as far apart as the widgets around them, edge to edge, so the tray reads as one group at every gap setting
    readonly property int itemGap: Math.max(0, Math.round(
        2 * (2 * root._pad + Metrics.widgetGapFor(root.compact)) / 3) - 2 * root._pad)
    // the right zone is pinned to its right edge: a label grown to the right there carries the hovered icon out from under the pointer
    readonly property bool labelLeads: ShellSettings.barWidgetOrderRightKeys.indexOf("tray") >= 0

    readonly property string accessibleName: "System tray"
    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName

    // only appearing/leaving eases; hover growth is already eased by the label, and a second ease on top lags the slot behind its own content
    property real _showProgress: show ? 1.0 : 0.0
    // the last icon leaves with its tile, so the fold works from the width the row last had
    property real _foldWidth: 0
    // the chevron's ink is a quarter of an icon's: in a whole cell it stood 26 px from the divider where an icon stands 19
    readonly property real _arrowW: root._anyFoldable ? (Math.round(root.iconSize / 2) + root._pad * 2) * root._foldIn : 0
    readonly property real _arrowGap: root.itemGap * root._unfold * (root._arrowW > 0 ? root._foldIn : 0)
    readonly property real _rowW: _row.implicitWidth > 0 ? _row.implicitWidth : _foldWidth
    readonly property real _iconsW: root.folds && !root._anyFolded ? 0 : root._rowW * root._unfold
    // pinned apps stay on the bar, on the arrow's outer side
    readonly property real _pinnedW: root.folds ? _pinnedRow.implicitWidth : 0
    readonly property real _pinGap: root._pinnedW > 0 && root._arrowW > 0 ? root.itemGap : 0
    implicitWidth:  (root._pinnedW + root._pinGap + root._arrowW + root._arrowGap + root._iconsW) * _showProgress
    implicitHeight: parent ? parent.height : 24
    visible: layoutVisible
    clip: _showProgress < 0.999 || (root._unfold > 0.001 && root._unfold < 0.999)
        || (root._foldIn > 0.001 && root._foldIn < 0.999)

    MotionBehavior on _showProgress {NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }

    function _syncMenuAnchors(): void {
        for (let i = 0; i < _items.count; i++) {
            const tile = _items.itemAt(i)
            if (tile) tile.syncMenuAnchor()
        }
    }

    // a name peek folds as the menu opens, and a resize is read before the zone lays out around it:
    // under reduced motion the menu stayed the name's width off its icon. So while one is open only
    // afterAnimating measures, once the frame is laid out
    onXChanged: if (!TrayMenuState.open) root._syncMenuAnchors()
    onYChanged: if (!TrayMenuState.open) root._syncMenuAnchors()
    onImplicitWidthChanged: if (!TrayMenuState.open) root._syncMenuAnchors()
    Connections {
        target: root.Window.window
        enabled: TrayMenuState.open
        function onAfterAnimating() { root._syncMenuAnchors() }
    }

    // an item without its own menu still opens one, holding only the hide entry
    function _openMenu(item, tile, keyboard): void {
        if (!root._canInteract || !item || ShellSettings.trayItemHidden(ShellSettings.trayKey(item))) return
        tile.syncMenuAnchor()
        TrayMenuState.toggleAt(
            tile.menuAnchorX,
            root.screen,
            item.hasMenu ? item.menu : null,
            tile,
            item,
            keyboard === true
        )
    }

    // in the order they show: pinned icons sit apart from the folded ones
    function _tiles(): var {
        const tiles = []
        for (let i = 0; i < _items.count; i++) if (_items.itemAt(i)) tiles.push(_items.itemAt(i))
        return tiles.sort((a, b) => a.mapToItem(root, 0, 0).x - b.mapToItem(root, 0, 0).x)
    }
    // into the pinned row or back to the fold, in the apps' own order there: a new parent appends, so the row's
    // later icons are appended again after it
    function _place(tile): void {
        const row = tile.pinned ? _pinnedRow : _row
        if (tile.parent === row) return
        tile.parent = row
        let after = false
        for (let i = 0; i < _items.count; i++) {
            const t = _items.itemAt(i)
            if (t === tile) after = true
            else if (after && t && t.parent === row) {
                t.parent = root
                t.parent = row
            }
        }
    }
    function _stepMenu(tile, direction: int): bool {
        const next = TrayMenuState.stepStop(root._tiles(), tile, direction)
        if (next && next !== tile) root._openMenu(next.modelData, next, true)
        return next !== null
    }
    Connections {
        target: TrayMenuState
        function onKeyboardOpenRequested(screenName) {
            if (TrayMenuState.open || !root._canInteract
                    || (screenName.length > 0 && root.screen?.name !== screenName)) return
            const first = TrayMenuState.stepStop(root._tiles(), null, 1)
            if (first) root._openMenu(first.modelData, first, true)
        }
    }

    function _activateItem(item, tile): void {
        if (!root._canInteract || !item || ShellSettings.trayItemHidden(ShellSettings.trayKey(item))) return
        if (item.onlyMenu) root._openMenu(item, tile)
        else if (!WindowActions.focusTrayItem(item.id, item.title, item.tooltipTitle))
            TrayMenuState.activate(item, () => { if (tile) root._openMenu(item, tile) })
    }

    // the arrow keeps the zone's outer side, so unfolding never moves it from under the pointer
    Item {
        id: _arrow
        readonly property bool _canActivate: root._canInteract && root.folds
        visible: root._arrowW > 0
        opacity: root._foldIn
        x: root.labelLeads ? _pinnedRow.x - root._pinGap - width : root._pinnedW + root._pinGap
        width: root._arrowW
        height: root.height

        Accessible.role: Accessible.Button
        Accessible.name: root.unfolded ? "Fold the tray" : "Show tray icons"
        Accessible.focusable: _arrow._canActivate
        Accessible.onPressAction: if (_arrow._canActivate) root._opened = !root._opened
        KeyboardFocus { ringY: Metrics.barWidgetReach; ringHeight: height - 2 * Metrics.barWidgetReach; interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

        HoverCap {
            implicitHeight: Metrics.barVertical ? Metrics.barHeight : Metrics.barRowHeight
            hot: _arrowHover.hovered && _arrow._canActivate && ShellSettings.barHoverHighlight
            pressed: _arrowTap.pressed
        }
        ShellText {
            anchors.centerIn: parent
            // closed it points where the icons will open, open back the way they fold
            text: root.labelLeads ? "󰅁" : "󰅂"
            rotation: 180 * root._unfold
            color: root._attentionFolded ? Theme.barAccentMark : Theme.barSubtext
            font.pixelSize: Settings.iconSize + 2
            ColorFade on color {}
        }
        HoverHandler { id: _arrowHover; enabled: _arrow._canActivate; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: _arrowTap; enabled: _arrow._canActivate; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: _arrow.Accessible.pressAction() }
    }

    Row {
        id: _pinnedRow
        x: root.labelLeads ? root.width - width : 0
        visible: root.folds
        anchors.verticalCenter: parent.verticalCenter
        height: root.height
        spacing: root.itemGap
    }

    Row {
        id: _row
        // beside the arrow, the icons nearest it first; what the fold has not reached is clipped
        x: root._arrowW + root._pinnedW <= 0 ? 0
            : root.labelLeads ? _arrow.x - root._arrowGap - width : _arrow.x + root._arrowW + root._arrowGap
        visible: !root.folds || root._unfold > 0.001
        // folding fades the icons as the clip reaches them, so they go behind the arrow rather than being cut off
        opacity: root._unfold
        anchors.verticalCenter: parent.verticalCenter
        height: root.height
        spacing: root.itemGap
        onImplicitWidthChanged: if (implicitWidth > 0) root._foldWidth = implicitWidth

        Repeater {
            id: _items
            // a quick off/on keeps each item's image and event handlers intact
            model: root.trayModel

            delegate: Item {
                id: _tile
                required property var modelData
                readonly property string _wheelKey: "tray:" + _tile
                readonly property bool _canScroll: root._canInteract && !_tile.hidden
                on_CanScrollChanged: if (!_tile._canScroll) Scroll.resetTray(_tile._wheelKey)
                Component.onDestruction: Scroll.resetTray(_tile._wheelKey)
                readonly property string label: SafeText.singleLineText(
                    String(modelData.tooltipTitle || "").length > 0 ? modelData.tooltipTitle
                    : String(modelData.title || "").length > 0 ? modelData.title
                    : modelData.id, 128)
                readonly property string _providedIconSource: IconResolver.trayIconSource(modelData.icon)
                property bool _providedIconFailed: false
                readonly property string iconSource: IconResolver.trayAppIconSource(_tile._providedIconFailed ? "" : _tile._providedIconSource, modelData.id)
                readonly property bool fallbackVisible: !_icon.shown
                    && (_tile.iconSource.length === 0 || _icon.status === Image.Error || _tile._fallbackDue)
                on_ProvidedIconSourceChanged: _tile._providedIconFailed = false
                readonly property bool needsAttention: modelData.status === Status.NeedsAttention
                readonly property bool hidden: ShellSettings.trayItemHidden(ShellSettings.trayKey(modelData))
                readonly property bool pinned: root.folds && ShellSettings.trayItemPinned(ShellSettings.trayKey(modelData))
                onPinnedChanged: root._place(_tile)
                // this bar's icon only, as the clock lights only the bar its calendar opened from
                readonly property bool _menuOpen: TrayMenuState.open && TrayMenuState.sourceItem === modelData
                    && TrayMenuState.anchorSource === _tile
                onHiddenChanged: if (!_tile.hidden) _tile._providedIconFailed = false
                // hidden, not filtered out: a filtered model recreates the icon on every un-hide
                visible: !hidden
                readonly property bool keyboardStop: !_tile.hidden
                function stepMenu(direction: int): bool { return root._stepMenu(_tile, direction) }
                property real menuAnchorX: 0
                readonly property real menuAnchorWidth: root.cellWidth
                property real attnPulse: 1.0
                property bool _attentionSettled: false
                property bool _dwelled: false
                readonly property bool hovered: _iconHover.hovered
                Connections {
                    target: root
                    function onHoldOpenChanged() { if (!root.holdOpen && !_iconHover.hovered) _tile._dwelled = false }
                    function on_HeldTileChanged() {
                        if (root._heldTile !== _tile && !_iconHover.hovered && !root._foldMoves(_tile, root._heldTile)) _tile._dwelled = false
                    }
                }

                onNeedsAttentionChanged: _attentionSettled = false
                onModelDataChanged: {
                    Scroll.resetTray(_tile._wheelKey)
                    _tile._providedIconFailed = false
                    _tile._fallbackDue = false
                    _tile._dwelled = false
                    // another app's last frame is not this one's to hold
                    _icon._hadImage = false
                    if (!_icon.shown) _fallbackTimer.restart()
                }

                Accessible.role: Accessible.Button
                Accessible.name: _tile.label
                Accessible.description: SafeText.singleLineText(modelData.tooltipDescription, 256)
                Accessible.focusable: root._canInteract && !_tile.hidden
                Accessible.onPressAction: root._activateItem(_tile.modelData, _tile)
                KeyboardFocus { ringY: Metrics.barWidgetReach; ringHeight: height - 2 * Metrics.barWidgetReach; interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

                // the gap opens with the label's first pixels, so the cell never jumps by it
                readonly property real _labelSpan: _hoverLabel.width > 0
                    ? _hoverLabel.width + Math.min(root._labelGap, _hoverLabel.width) : 0
                readonly property real _iconX: root.labelLeads
                    ? _tile.width - root._pad - root.iconSize : root._pad
                // the first app rides the tray's own unfold; one that joins a tray already showing, or unfolding at a login burst, opens its cell
                property bool _arriving: false
                SmoothGlide {
                    id: _cellGlide
                    target: root.cellWidth
                    gate: _tile._arriving
                    duration: Motion.normal
                    onRunningChanged: if (!running) _tile._arriving = false
                }
                width: _cellGlide.value + _tile._labelSpan
                clip: _tile._arriving
                // the full bar is a click target; the icon and its highlight keep their centred row size
                height: root.height
                anchors.verticalCenter: parent.verticalCenter

                function syncMenuAnchor(): void {
                    // the popup belongs to the icon, so its anchor must not wander with the label width
                    const along = Metrics.barAlong(_tile, _tile._iconX + root.iconSize / 2, _tile.height / 2)
                    if (isFinite(along)) _tile.menuAnchorX = along
                }

                function _arrive(): void {
                    _tile._arriving = true
                    _cellGlide.glideFrom(0)
                    if (!_cellGlide.running) _tile._arriving = false
                }
                // a turn later: the glide snaps to its target as it completes
                Component.onCompleted: {
                    if (root._tilesLive && root.show && root._showProgress > 0.001) Qt.callLater(_tile._arrive)
                    root._place(_tile)
                    _tile.syncMenuAnchor()
                }
                onXChanged: if (!TrayMenuState.open) _tile.syncMenuAnchor()
                onYChanged: if (!TrayMenuState.open) _tile.syncMenuAnchor()
                on_IconXChanged: if (!TrayMenuState.open) _tile.syncMenuAnchor()

                Timer {
                    id: _labelDwell
                    interval: 80
                    onTriggered: {
                        _tile._dwelled = true
                        root._heldTile = _tile
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Metrics.barRowHeight
                    radius: Metrics.hoverRadiusFor(height)
                    color: _tile.needsAttention ? Theme.withAlpha(Theme.accent, 0.20)
                         : _ma.pressed           ? Theme.barPressed
                         : _tile._menuOpen       ? Theme.barSelected
                         : Theme.barHover
                    opacity: _tile.needsAttention ? _tile.attnPulse
                           : _ma.pressed || _tile._menuOpen ? 1.0
                           : (_iconHover.hovered && ShellSettings.barHoverHighlight) ? 1.0
                           : 0.0
                    visible: opacity > 0.001

                    // attention already has a pulse driver; easing every pulse sample again makes its highlight trail the icon
                    MotionBehavior on opacity {
                        id: _attentionFade
                        gate: !_tile.needsAttention
                        NumberAnimation {
                            duration: _attentionFade.targetValue > 0.5 ? Motion.hoverIn : Motion.hoverOut
                            easing.type: Easing.OutCubic
                        }
                    }
                    ColorFade on color {}
                }

                PulseLoop {
                    active: root.barActive && _tile.visible && _tile.needsAttention && !_tile._attentionSettled
                        && !Idle.isIdle
                    target: _tile; targetProperty: "attnPulse"
                    peak: 0.4; floor: 1.0; restValue: 1.0
                    duration: Motion.ms(900)
                }

                Timer {
                    interval: 15000
                    running: root.barActive && _tile.needsAttention
                        && !_tile._attentionSettled
                        && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
                    onTriggered: _tile._attentionSettled = true
                }

                property bool _fallbackDue: false
                Timer {
                    id: _fallbackTimer
                    interval: 300
                    running: root.show && !_tile.hidden && _icon.status === Image.Loading
                    onTriggered: _tile._fallbackDue = true
                }

                Rectangle {
                    x: _tile._iconX
                    width: root.iconSize
                    height: root.iconSize
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Math.min(width, height) / 2
                    color: Theme.withAlpha(Theme.barSubtext, 0.12)
                    visible: _tile.fallbackVisible
                    rotation: _icon.rotation

                    ShellText {
                        anchors.centerIn: parent
                        anchors.alignWhenCentered: false
                        text: SafeText.initial(_tile.label, "?")
                        color: Theme.barSubtext
                        font.pixelSize: Math.max(9, Math.round(root.iconSize * 0.68))
                    }
                }

                CollapsingText {
                    id: _hoverLabel
                    x: root.labelLeads ? root._pad : root._pad + root.iconSize + Math.min(root._labelGap, width)
                    color: Theme.barSubtext
                    text: SafeText.boundedText(_tile.label, 22)
                    // a name peek, like the clock's date and the workspace names: none of them while hover reveals are off
                    expanded: _tile._dwelled && !root.compact && ShellSettings.valuesOnHover && !Metrics.barVertical
                        && _tile.label.length > 0 && !TrayMenuState.open
                }

                ShellIcon {
                    id: _icon
                    rotation: Metrics.barVertical ? -90 : 0
                    readonly property bool ready: status === Image.Ready
                    // an app that redraws its icon (an unread count, a sync spinner) sends a new
                    // pixmap url each time; the last frame stays up instead of dipping to nothing
                    property bool _hadImage: false
                    readonly property bool shown: ready || (status === Image.Loading && _hadImage)
                    onStatusChanged: {
                        if (status !== Image.Loading) _hadImage = status === Image.Ready
                        if (status === Image.Error && !_tile._providedIconFailed
                                && _tile._providedIconSource.length > 0)
                            _tile._providedIconFailed = true
                    }
                    side: root.iconSize
                    ink: Theme.barText
                    x: _tile._iconX + (root.iconSize - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    // a hidden app can keep animating its icon, and each frame goes through the icon theme loader
                    asyncSource: _tile.hidden ? "" : _tile.iconSource
                    // apps reuse an icon url across restarts and updates; a reload must not keep an earlier failed image
                    backer.cache: false
                    backer.retainWhileLoading: true
                    visible: opacity > 0.01
                    opacity: shown ? 1.0 : 0.0
                    transformOrigin: Item.Center
                    scale: _ma.pressed ? 0.94 : 1.0
                    MotionBehavior on opacity {NumberAnimation { duration: Motion.fast } }
                    MotionBehavior on scale   {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                }

                HoverHandler {
                    id: _iconHover
                    enabled: root._canInteract && !_tile.hidden
                    onHoveredChanged: {
                        if (hovered) {
                            _labelDwell.restart()
                        } else {
                            _labelDwell.stop()
                            if (!root.holdOpen || !root._canInteract) _tile._dwelled = false
                        }
                    }
                }

                MouseArea {
                    id: _ma
                    anchors.fill: parent
                    enabled: root._canInteract && !_tile.hidden
                    // MouseArea overrides the cursor beneath it, so the pointer shape must live here not on the HoverHandler
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: (mouse) => {
                        if (!root._canInteract || _tile.hidden) return
                        const it = _tile.modelData
                        if (mouse.button === Qt.RightButton)
                            root._openMenu(it, _tile)
                        else if (mouse.button === Qt.MiddleButton)
                            it.secondaryActivate()
                        else root._activateItem(it, _tile)
                    }
                    onWheel: (wheel) => {
                        if (!root._canInteract || _tile.hidden) { wheel.accepted = false; return }
                        wheel.accepted = true
                        const r = Scroll.processTrayWheel(wheel, _tile._wheelKey)
                        if (r.steps !== 0) _tile.modelData.scroll(r.steps * Scroll.notch, r.horizontal)
                    }
                }

            }
        }
    }
}
