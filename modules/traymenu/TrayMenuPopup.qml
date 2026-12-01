pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../config"
import "../../services"
import "../common"

FittedPopupWindow {
    id: win

    targetScreen: TrayMenuState.surfaceScreen
    open: TrayMenuState.open
    layerNamespace: "silere-traymenu"
    popupCard: card
    onDismissed: TrayMenuState.close()
    onEscapePressed: win._escape()

    readonly property int menuWidth: Metrics.snap4Up(220
        + Math.max(0, Settings.capHeight - Settings.capHeightBase) * 6)
    // a menu widens to its longest label, up to half again the base; the monospace type fit about 25 characters in the base
    readonly property int menuMaxWidth: Metrics.snap4Up(win.menuWidth * 1.5)
    // the column a menu's icons and check marks share; its labels start after it
    readonly property int leadWidth: Settings.fontSize + 4

    function fitWidth(rows): int {
        return TrayMenuState.fitWidth(rows, win.menuWidth,
            Math.min(win.menuMaxWidth, Metrics.snap4Down(card.winW - 2 * card._minX) - 2 * card.pad))
    }

    property var _activeMenu: null
    function _trigger(entry): void {
        if (entry === null || entry === undefined) return
        try {
            entry.triggered()
        } catch (error) {
            console.warn("silere-shell: tray menu signal failed:", String(error))
        }
    }
    function _activateEntry(entry, keyboard): void {
        if (!TrayMenuState.open || !entry || !entry.on) return
        if (entry.sub) {
            entry._openFlyout(keyboard === true)
            return
        }
        win._trigger(entry.modelData)
        TrayMenuState.close()
    }
    function _setActiveMenu(handle): void {
        if (win._activeMenu === handle) return
        win._closeFlyouts()
        _scroll.contentY = 0
        win._activeMenu = handle
    }
    function _closeFlyouts(): void {
        const kids = win.stage.children
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i]
            if (k && k.opened === true) k.opened = false
        }
    }
    // the submenu holding keyboard focus; Escape and Left step out of it before they close the menu
    readonly property Item _focusFlyout: TrayMenuState.flyoutOf(card.Window.activeFocusItem)
    function _escape(): void {
        const row = card.Window.activeFocusItem
        const flyout = win._focusFlyout
        // a submenu that sent nothing leaves the focus on its own entry
        if (row && row.flyoutOpen === true) row.closeFlyout()
        else if (flyout && flyout.opened) flyout.ownerRow.closeFlyout()
        else TrayMenuState.close()
    }
    function _stepFocus(from, direction: int): void {
        win._focusFirstPending = false
        const row = TrayMenuState.stepStop(from && from.parent ? from.parent.children : [], from, direction)
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
    }
    // an app's entries can arrive a moment after its menu opens, or never: Hide from bar holds the focus meanwhile, and the first entry to arrive takes it
    property bool _focusFirstPending: false
    function _focusFirst(fallback): void {
        if (!win._focusFirstPending || !TrayMenuState.open) return
        const row = TrayMenuState.stepStop(_col.children, null, 1)
        if (!row) return
        if (row === _hideRow && win._activeMenu !== null) {
            if (fallback === true) _hideRow.forceActiveFocus(Qt.TabFocusReason)
            return
        }
        win._focusFirstPending = false
        row.forceActiveFocus(Qt.TabFocusReason)
    }
    Timer {
        id: _focusFallback
        interval: 250
        onTriggered: win._focusFirst(true)
    }
    function _takeFocus(): void {
        card.forceActiveFocus()
        win._focusFirstPending = TrayMenuState.keyboardEntry
        if (!win._focusFirstPending) return
        Qt.callLater(win._focusFirst)
        _focusFallback.restart()
    }

    function _closeFlyoutBranch(flyout): void {
        const kids = win.stage.children
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i]
            if (k && k.parentFlyout === flyout && k.opened === true)
                win._closeFlyoutBranch(k)
        }
        flyout.opened = false
    }

    onShownChanged: if (!shown) {
        win._focusFirstPending = false
        win._setActiveMenu(null)
        win._heldLeft = 0
        win._heldRight = 0
    }
    // the handle is set before this popup exists, so seed from the current state on creation
    Component.onCompleted: if (TrayMenuState.menuHandle !== null) win._setActiveMenu(TrayMenuState.menuHandle)
    Connections {
        target: TrayMenuState
        function onMenuHandleChanged() {
            if (TrayMenuState.menuHandle !== null) win._setActiveMenu(TrayMenuState.menuHandle)
        }
        function onOpenChanged() {
            if (TrayMenuState.open) win._setActiveMenu(TrayMenuState.menuHandle)
        }
    }

    Connections {
        target: ShellSettings
        function onBarPositionChanged() { if (TrayMenuState.open) TrayMenuState.close() }
    }

    Connections {
        target: TrayMenuState
        function onOpenChanged() {
            if (!TrayMenuState.open) {
                win._closeFlyouts()
            }
        }
    }

    QsMenuOpener {
        id: _opener
        menu: win._activeMenu
    }

    // submenus open beside the card: the strip keeps two levels of them on the side they open to, so opening one never moves it under the card, and grows only for a deeper one
    readonly property real _flyoutStep: win.menuWidth + 2 * 6 + 4
    readonly property bool _opensLeft: card.placementSpan.y + card.targetWidth + 4 + win._flyoutStep > card.winW
    readonly property point _flyoutSpan: {
        let lo = Infinity, hi = -Infinity
        const kids = win.stage.children
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i]
            if (!k || k.opened === undefined || !k.visible) continue
            lo = Math.min(lo, k.x)
            hi = Math.max(hi, k.x + k.width)
        }
        return lo <= hi ? Qt.point(lo, hi) : Qt.point(card.placementSpan.x, card.placementSpan.x)
    }
    readonly property real _needLeft: card.placementSpan.x - win._flyoutSpan.x
    readonly property real _needRight: win._flyoutSpan.y - card.placementSpan.y - card.targetWidth
    // a resize under the pointer drops its hover, so a strip that shrank as a deeper submenu closed could reopen and close it in a loop: it only grows until the menu is gone
    property real _heldLeft: 0
    property real _heldRight: 0
    on_NeedLeftChanged: win._heldLeft = Math.max(win._heldLeft, win._needLeft)
    on_NeedRightChanged: win._heldRight = Math.max(win._heldRight, win._needRight)
    reachLeft: Math.max(win._opensLeft ? 2 * win._flyoutStep : 0, win._heldLeft, win._needLeft)
    reachRight: Math.max(win._opensLeft ? 0 : 2 * win._flyoutStep, win._heldRight, win._needRight)

    Component {
        id: _rowDelegate

        Item {
            id: _entry
            required property var modelData
            required property int index
            // the entry list this row came from, so a separator can see its neighbours
            property var siblings: null
            // flyouts live on the stage so the scroll clip cannot cut them off
            property Item ownerFlyout: null
            property bool ownerOpensLeft: false
            property Flickable ownerScroll: null
            property int menuDepth: 0

            readonly property bool keyboardStop: _entry.on && _entry.visible
            readonly property bool sep:       modelData?.isSeparator ?? false
            readonly property bool hasChildMenu: modelData?.hasChildren ?? false
            readonly property bool sub:       hasChildMenu
                && menuDepth < 8
            // a branch past the depth cap renders nothing, so its row must never send a leaf click
            readonly property bool on:        (modelData?.enabled ?? true) && !sep
                && (!hasChildMenu || sub)
            readonly property int  btnType:   modelData?.buttonType ?? 0
            readonly property bool checkable: btnType !== 0
            readonly property bool checked:   (modelData?.checkState ?? Qt.Unchecked) === Qt.Checked
            readonly property string label: SafeText.singleLineText(modelData?.text, 256)
            readonly property string iconSrc: IconResolver.trayIconSource(modelData?.icon)
            readonly property bool menuHasLead: TrayMenuState.menuHasLead(_entry.siblings?.values ?? [])
            // set by the menu this row sits in, from its widest row
            property real levelWidth: win.menuWidth
            // both side margins, the lead column, the label, and the margin before the arrow, which the label keeps without one
            readonly property real naturalWidth: _entry.sep ? 0
                : 20 + (_entry.menuHasLead ? win.leadWidth + 8 : 0) + Math.ceil(_labelText.implicitWidth)
                    + 8 + (_entry.sub ? Math.ceil(_arrow.implicitWidth) : 0)

            width: _entry.levelWidth
            height: sep ? 11 : Metrics.rowHeightFor(32)
            visible: !_entry.sep || !_entry.siblings
                || !TrayMenuState.strayRule(_entry.siblings.values ?? [], _entry.index)

            readonly property bool flyoutOpen: _flyout.opened
            // a submenu still waiting for its first entry gives up the focus it would take once the keyboard moves on,
            // and lets its close timer run
            onActiveFocusChanged: if (!activeFocus) _flyout._focusPending = false
            function closeFlyout(): void {
                if (!_flyout.opened) return
                const hadFocus = TrayMenuState.branchHolds(_flyout, win._focusFlyout)
                win._closeFlyoutBranch(_flyout)
                if (hadFocus && TrayMenuState.open) _entry.forceActiveFocus(Qt.BacktabFocusReason)
            }
            function _hoverFlyout(): void {
                if (TrayMenuState.siblingFlyoutOpen(
                        _entry.parent ? _entry.parent.children : [], _entry))
                    _openIntent.restart()
                else _entry._openFlyout()
            }
            Timer {
                id: _openIntent
                interval: 150
                onTriggered: if (_rowHover.hovered) _entry._openFlyout()
            }
            function _openFlyout(keyboard): void {
                if (!_entry.on || !_entry.sub) return
                if (!_flyout.opened) {
                    // one visible child branch per menu branch; closing the siblings releases their nested models
                    const sibs = _entry.parent ? _entry.parent.children : []
                    for (let k = 0; k < sibs.length; k++) {
                        const c = sibs[k]
                        if (c !== _entry && c && typeof c.closeFlyout === "function")
                            c.closeFlyout()
                    }
                    _flyout.opened = true
                }
                if (keyboard === true) _flyout.focusFirst()
            }
            Keys.onRightPressed: (event) => {
                if (_entry.sub && _entry.on) _entry._openFlyout(true)
                else event.accepted = false
            }
            Keys.onLeftPressed: (event) => {
                if (_flyout.opened) _entry.closeFlyout()
                else if (_entry.ownerFlyout) _entry.ownerFlyout.ownerRow.closeFlyout()
                else event.accepted = false
            }
            QsMenuOpener {
                id: _subOpener
                menu: _entry.sub && (_flyout.opened || _flyout.opacity > 0.001)
                    ? _entry.modelData : null
            }

            Hairline {
                visible: _entry.sep
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.menuDivider
            }

            HoverFill {
                visible: !_entry.sep
                anchors.fill: parent
                hovered: _entry.on && (_rowHover.hovered || _flyout.opened)
                pressed: _entry.on && _entryTap.pressed
            }

            HoverHandler {
                id: _rowHover
                enabled: _entry.on
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: {
                    if (!hovered) _openIntent.stop()
                    else if (_entry.sub) _entry._hoverFlyout()
                }
            }
            Accessible.role: _entry.sep ? Accessible.Separator
                : _entry.btnType === 2 ? Accessible.RadioButton
                : _entry.checkable ? Accessible.CheckBox : Accessible.MenuItem
            Accessible.name: _entry.label
            Accessible.checked: _entry.checked
            Accessible.focusable: _entry.on
            Accessible.onPressAction: win._activateEntry(_entry)
            KeyboardFocus {
                interactive: _entry.on
                listNavigation: true
                customNavigation: true
                onNavigated: (direction) => win._stepFocus(_entry, direction)
                onActivated: win._activateEntry(_entry, true)
            }

            TapHandler {
                id: _entryTap
                enabled: _entry.on
                // hover may already have opened it, so a tap never toggles it shut
                onTapped: win._activateEntry(_entry)
            }

            Item {
                visible: !_entry.sep
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                opacity: _entry.on ? 1.0 : Theme.disabledOpacity

                Item {
                    id: _lead
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: _entry.menuHasLead ? win.leadWidth : 0
                    height: win.leadWidth
                }

                Item {
                    visible: _entry.checkable
                    anchors.centerIn: _lead
                    width: Settings.fontSize
                    height: Settings.fontSize

                    Rectangle {
                        id: _box
                        // even, so the outline stays on whole device pixels at fractional scale
                        readonly property int side: 2 * Math.round(Settings.fontSize * 0.45)
                        anchors.centerIn: parent
                        visible: _entry.btnType === 1
                        width: side; height: side
                        radius: Math.round(side * 0.28)
                        antialiasing: true
                        color: _entry.checked ? Theme.accentInk : "transparent"
                        OutlineBorder {
                            radius: _box.radius
                            outlineColor: _entry.checked
                                ? "transparent" : Theme.menuTextQuiet
                        }
                        ShellText {
                            anchors.centerIn: parent
                            visible: _entry.checked
                            text: "󰄬"
                            color: Theme.background
                            font.pixelSize: Math.round(_box.side * 0.85)
                        }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        visible: _entry.btnType === 2
                        width: 8; height: 8; radius: 4
                        antialiasing: true
                        color: _entry.checked ? Theme.accentInk : "transparent"
                        OutlineBorder {
                            radius: parent.radius
                            outlineColor: _entry.checked
                                ? "transparent" : Theme.menuTextQuiet
                        }
                    }
                }

                ShellIcon {
                    visible: !_entry.checkable && _entry.iconSrc !== "" && status === Image.Ready
                    anchors.centerIn: _lead
                    side: win.leadWidth
                    asyncSource: _entry.iconSrc
                }

                ShellText {
                    id: _labelText
                    anchors.left: _lead.right
                    anchors.leftMargin: _entry.menuHasLead ? 8 : 0
                    anchors.right: _arrow.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: _entry.label
                    color: Theme.text
                    font.pixelSize: Settings.fontSize
                    elide: Text.ElideRight
                }

                ShellText {
                    id: _arrow
                    visible: _entry.sub
                    width: _entry.sub ? implicitWidth : 0
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰅂"
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                }
            }

            Rectangle {
                id: _flyout
                // reparented to the stage: inside the clipped row Flickable the submenu would be scissored away
                parent: win.stage
                property bool opened: false
                readonly property bool popupSurface: opened
                readonly property Region blurShape: Region {
                    item: Theme.frosted && _flyout.color.a < 1 && _flyout.visible ? _flyoutBlur : null
                    radius: Math.round(_flyout.radius)
                }
                // a region re-reads only its own item's geometry, and the flyout slides in by transform
                Item {
                    id: _flyoutBlur
                    parent: win.stage
                    x: _flyout.x + _flyout._shift
                    y: _flyout.y
                    width: _flyout.width
                    height: _flyout.height
                }
                readonly property Item parentFlyout: _entry.ownerFlyout
                readonly property Item ownerRow: _entry
                readonly property bool hovered: _flyHover.hovered
                // opened from the keyboard: focus goes to the first entry, which the app may still be sending
                property bool _focusPending: false
                function focusFirst(): void {
                    const row = TrayMenuState.stepStop(_subCol.children, null, 1)
                    _flyout._focusPending = row === null && _flyout.opened
                    if (row) row.forceActiveFocus(Qt.TabFocusReason)
                }
                readonly property real _closedShift: _flip ? 5 : -5
                property real _shift: opened ? 0 : _closedShift

                visible: opened || opacity > 0.001
                enabled: opened
                opacity: opened ? 1 : 0
                z: 10
                readonly property int levelWidth: win.fitWidth(_subCol.children)
                readonly property real _w: levelWidth + pad * 2
                readonly property int  pad: 6
                // mapToItem() captures no dependencies, so a binding freezes at the pre-layout position; re-snap off everything that moves the row
                property point _origin: Qt.point(0, 0)
                readonly property real _originTick: card.x + card.y + _entry.y
                    + (_entry.ownerScroll ? _entry.ownerScroll.contentY : 0)
                    + (_entry.ownerFlyout ? _entry.ownerFlyout.x + _entry.ownerFlyout.y : 0)
                on_OriginTickChanged: if (_flyout.visible) _flyout._syncOrigin()
                function _syncOrigin(): void {
                    _flyout._origin = _entry.mapToItem(win.stage, 0, 0)
                }
                readonly property bool  _flip: x < _origin.x
                readonly property real _panelH: Metrics.snap4Up(
                    Math.min(_subCol.implicitHeight + pad * 2, Math.max(48, card.winH - 8)))
                readonly property real _targetY: Math.max(4 - _origin.y, Math.min(-pad, card.winH - 4 - _origin.y - height))
                // on whole output pixels: placed off a row's mapped position, the submenu's outline sat half a pixel off at 1.25
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                x: Metrics.devicePx(Metrics.flyoutX(_origin.x, _entry.width, _w, card.winW, _entry.ownerOpensLeft), _dpr)
                y: Metrics.devicePx(_origin.y + _targetY, _dpr)
                width:  Metrics.devicePx(_w, _dpr)
                height: _flyHeight.value
                // rows an app sends after the submenu shows grow it like the card; the rows it opens with land at once, before the fade starts
                SmoothGlide {
                    id: _flyHeight
                    target: _flyout._panelH
                    gate: _flyout.opened && _flyout.opacity > 0
                    duration: Motion.normal
                }
                radius: Math.min(Theme.surfaceRadius, height / 2)
                antialiasing: true
                color: Theme.popup
                transform: Translate { x: _flyout._shift }

                OutlineBorder {
                    radius: _flyout.radius
                    outlineColor: Theme.outline
                }

                Disclosure on opacity { enterEasing: Easing.OutCubic }
                Disclosure on _shift { closedValue: _flyout._closedShift }

                // _subOpener's reference already tells the app when this submenu opens and closes
                onOpenedChanged: {
                    if (!opened) _flyout._focusPending = false
                    else if (_entry.sub) _flyout._syncOrigin()
                }

                HoverHandler { id: _flyHover }

                Timer {
                    interval: 180
                    running: _flyout.opened && !_rowHover.hovered && !_flyout._focusPending
                        && !TrayMenuState.branchHovered(_flyout, win.stage.children)
                        && !TrayMenuState.branchHolds(_flyout, win._focusFlyout)
                    onTriggered: _entry.closeFlyout()
                }

                ShellFlickable {
                    id: _subScroll
                    x: _flyout.pad; y: _flyout.pad
                    width: _flyout.levelWidth
                    height: Math.max(0, _flyout.height - _flyout.pad * 2)
                    contentWidth: width
                    contentHeight: _subCol.implicitHeight
                    followFocusOnLayout: true
                    // against the height it is headed for: a growing submenu is not a scrolling one
                    interactive: contentHeight > _flyHeight.target - _flyout.pad * 2

                    Column {
                        id: _subCol
                        width: _flyout.levelWidth
                        spacing: 1
                        Repeater {
                            // hold the delegates through the close fade, then release the nested branch while the flyout is hidden
                            model: _flyout.opened || _flyout.opacity > 0.001
                                ? _subOpener.children : []
                            delegate: _rowDelegate
                            onItemAdded: (index, item) => {
                                item.ownerFlyout = _flyout
                                item.ownerOpensLeft = Qt.binding(() => _flyout._flip)
                                item.ownerScroll = _subScroll
                                item.siblings = _subOpener.children
                                item.menuDepth = _entry.menuDepth + 1
                                item.levelWidth = Qt.binding(() => _flyout.levelWidth)
                                if (_flyout._focusPending) Qt.callLater(_flyout.focusFirst)
                            }
                        }
                    }
                }

                ListEdgeLines {
                    anchors.fill: _subScroll
                    visible: _subScroll.interactive
                    list: _subScroll
                }
            }
        }
    }

    PopupShadow { card: card }

    FloatingPopupCard {
        id: card
        win: win
        open: TrayMenuState.open
        anchorX: TrayMenuState.effectiveAnchorX
        anchorWidth: TrayMenuState.effectiveAnchorWidth
        barBottom: TrayMenuState.barBottom

        readonly property int pad: 6
        readonly property real _maxContentH: Math.max(48, winH - _edgeY - pad * 2 - 8)
        readonly property int levelWidth: win.fitWidth(_col.children)
        // a growing card reveals its rows at their final width; a shrinking one keeps its edge on them
        readonly property real rowWidth: Math.max(levelWidth, width - pad * 2)

        // placement clamps against where the width is headed, as the menu panel does
        targetWidth: _widthGlide.target
        placeFollowsWidth: true
        width: _widthGlide.value
        SmoothGlide {
            id: _widthGlide
            target: card.levelWidth + card.pad * 2
            gate: card.geometryMotionReady
            duration: Motion.normal
        }
        height: _heightGlide.value
        SmoothGlide {
            id: _heightGlide
            target: Metrics.snap4Up(Math.min(_col.implicitHeight, card._maxContentH) + card.pad * 2)
            gate: card.geometryMotionReady
            duration: Motion.normal
        }

        Connections {
            target: TrayMenuState
            function onOpenChanged() { if (TrayMenuState.open) win._takeFocus() }
        }
        Component.onCompleted: if (TrayMenuState.open) win._takeFocus()
        // a control that turns itself off under the focus leaves it on the window root, where no keys are handled
        Connections {
            target: card.Window.window
            enabled: card.open
            function onActiveFocusItemChanged() { if (card.Window.activeFocusItem === card.Window.contentItem) card.forceActiveFocus() }
        }
        Keys.onPressed: (event) => {
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                event.accepted = true
                win._focusFirstPending = false
                const row = TrayMenuState.stepStop(_col.children, null, event.key === Qt.Key_Down ? 1 : -1)
                if (row) row.forceActiveFocus(Qt.TabFocusReason)
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                event.accepted = TrayMenuState.stepApp(event.key === Qt.Key_Right ? 1 : -1)
            }
        }

        ShellFlickable {
            id: _scroll
            x: card.pad; y: card.pad
            width: Math.max(0, card.width - card.pad * 2)
            height: Math.max(0, card.height - card.pad * 2)
            contentWidth: width
            contentHeight: _col.implicitHeight
            followFocusOnLayout: true
            interactive: contentHeight > _heightGlide.target - card.pad * 2

            Column {
                id: _col
                width: card.rowWidth
                spacing: 1

                Repeater {
                    model: _opener.children
                    delegate: _rowDelegate
                    onItemAdded: (index, item) => {
                        item.ownerScroll = _scroll
                        item.siblings = _opener.children
                        item.levelWidth = Qt.binding(() => card.rowWidth)
                        if (win._focusFirstPending) Qt.callLater(win._focusFirst)
                    }
                }

                Item {
                    visible: _hideRow.visible
                        && (_opener.children?.values ?? []).some(entry => entry && !entry.isSeparator)
                    width: card.rowWidth
                    height: 11

                    Hairline {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.menuDivider
                    }
                }

                Item {
                    id: _hideRow
                    readonly property string _liveId: ShellSettings.trayKey(TrayMenuState.sourceItem)
                    // latched: the source clears on close, and the row must not drop out during the fade
                    property string trayId: ""
                    on_LiveIdChanged: if (TrayMenuState.sourceItem !== null) trayId = _liveId
                    Component.onCompleted: if (_liveId.length > 0) trayId = _liveId
                    Connections {
                        target: TrayMenuState
                        function onOpenChanged() {
                            if (TrayMenuState.open) _hideRow.trayId = _hideRow._liveId
                        }
                    }
                    visible: trayId.length > 0
                    width: card.rowWidth
                    height: Metrics.rowHeightFor(32)
                    enabled: TrayMenuState.open
                    readonly property bool keyboardStop: _hideRow.visible && _hideRow.enabled

                    function hide(): void {
                        if (!_hideRow.enabled || _hideRow._liveId.length === 0
                                || _hideRow.trayId !== _hideRow._liveId) return
                        const id = _hideRow.trayId
                        TrayMenuState.close()
                        ShellSettings.setTrayItemHidden(id, true)
                    }

                    Accessible.role: Accessible.MenuItem
                    Accessible.name: "Hide from bar"
                    Accessible.focusable: _hideRow.enabled
                    Accessible.onPressAction: _hideRow.hide()
                    KeyboardFocus {
                        listNavigation: true
                        customNavigation: true
                        onNavigated: (direction) => win._stepFocus(_hideRow, direction)
                        onActivated: _hideRow.hide()
                    }

                    HoverFill {
                        anchors.fill: parent
                        hovered: _hideHover.hovered
                        pressed: _hideTap.pressed
                    }

                    HoverHandler { id: _hideHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: _hideTap; onTapped: _hideRow.hide() }

                    ShellText {
                        anchors.left: parent.left
                        // on the app's label column, so the menu reads as one list
                        anchors.leftMargin: 10 + (TrayMenuState.menuHasLead(_opener.children?.values ?? [])
                            ? win.leadWidth + 8 : 0)
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Hide from bar"
                        color: _hideHover.hovered ? Theme.text : Theme.menuTextDetail
                        font.pixelSize: Settings.fontSize
                        elide: Text.ElideRight
                        ColorFade on color {}
                    }
                }

                // a collapsed tray keeps a pinned app beside its arrow; after Hide, which holds the focus while the
                // app's own entries load
                Item {
                    id: _pinRow
                    readonly property bool pinned: ShellSettings.trayItemPinned(_hideRow.trayId)
                    visible: ShellSettings.trayCollapsed && _hideRow.visible
                    width: card.rowWidth
                    height: Metrics.rowHeightFor(32)
                    enabled: TrayMenuState.open
                    readonly property bool keyboardStop: _pinRow.visible && _pinRow.enabled
                    readonly property string label: _pinRow.pinned ? "Unpin from bar" : "Pin to bar"

                    function toggle(): void {
                        if (!_pinRow.enabled || _hideRow._liveId.length === 0
                                || _hideRow.trayId !== _hideRow._liveId) return
                        const id = _hideRow.trayId
                        const pin = !_pinRow.pinned
                        TrayMenuState.close()
                        ShellSettings.setTrayItemPinned(id, pin)
                    }

                    Accessible.role: Accessible.MenuItem
                    Accessible.name: _pinRow.label
                    Accessible.focusable: _pinRow.enabled
                    Accessible.onPressAction: _pinRow.toggle()
                    KeyboardFocus {
                        listNavigation: true
                        customNavigation: true
                        onNavigated: (direction) => win._stepFocus(_pinRow, direction)
                        onActivated: _pinRow.toggle()
                    }

                    HoverFill {
                        anchors.fill: parent
                        hovered: _pinHover.hovered
                        pressed: _pinTap.pressed
                    }
                    HoverHandler { id: _pinHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: _pinTap; onTapped: _pinRow.toggle() }

                    ShellText {
                        anchors.left: parent.left
                        anchors.leftMargin: 10 + (TrayMenuState.menuHasLead(_opener.children?.values ?? [])
                            ? win.leadWidth + 8 : 0)
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: _pinRow.label
                        color: _pinHover.hovered ? Theme.text : Theme.menuTextDetail
                        font.pixelSize: Settings.fontSize
                        elide: Text.ElideRight
                        ColorFade on color {}
                    }
                }
            }
        }

        ListEdgeLines {
            anchors.fill: _scroll
            visible: _scroll.interactive
            list: _scroll
        }
    }
}
