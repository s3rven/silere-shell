pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"
// loaded from a file, not named below; Quickshell only scans a directory it sees imported
import "settings" // qmllint disable unused-imports

// Settings, a surface of its own in the middle of the screen: the page list, and beside it one page in one column.
// It stands clear of the bar on every edge, so what a setting changes there stays in view, and it never moves when
// the bar does
FittedPopupWindow {
    id: win

    targetScreen: MenuState.settingsScreen
    open: MenuState.settingsActive
    layerNamespace: "silere-settings"
    Component.onCompleted: { MenuState.settingsBuilt = true; MenuState.settingsDrawn = win.shown }
    Component.onDestruction: { MenuState.settingsBuilt = false; MenuState.settingsDrawn = false }
    onShownChanged: MenuState.settingsDrawn = win.shown
    popupCard: card
    onDismissed: MenuState.close()
    onEscapePressed: {
        // a search begun on Home goes back there, from the results or from its emptied field
        const back = MenuState.searchFromMenu && !MenuState.settingsSelectOpen
            && (MenuState.settingsSearching || MenuState.settingsQuery.length === 0)
        if (back) MenuState.showTab(MenuState.menuTab)
        else if (!pageLoader.item || !pageLoader.item.dismissInline()) MenuState.close()
    }

    PopupShadow { card: card }

    FloatingPopupCard {
        id: card

        win: win
        open: MenuState.settingsActive
        // a control closing inside a page parks the focus on that page itself
        holdsFocus: false
        centered: true
        anchorX: 0
        animateScale: false
        animatePlacement: false
        // glass makes the list and pane tints over this, so the blur reads through
        color: Theme.glass ? Theme.popupDense : Theme.background
        clip: true

        // the type sets the size and the screen limits it: a larger interface gets a larger surface where there is room
        readonly property real _grow: 1 + (Math.max(1, Settings.fontSize / Math.max(1, Settings.fontSizeBase)) - 1) * 0.75
        readonly property int _wantW: Metrics.snap4(1152 * _grow)
        readonly property int _wantH: Metrics.snap4(780 * _grow)
        readonly property int _availW: Math.max(4, Metrics.snap4Down(winW - _minX - (Metrics.barVertical ? _edgeY : _minX)))
        // the OSD shows in a strip along the bar's edge, the top one beside a side bar: the surface stays out of it
        readonly property int _osdRoom: Metrics.snap4Up(Metrics.popupClearanceOn(win.screen, 2) + 16
            + Math.max(Metrics.rowHeightFor(36), Metrics.barHeight))
        readonly property int _topRoom: Metrics.barAtBottom ? _minX : _osdRoom
        readonly property int _bottomRoom: Metrics.barAtBottom ? _osdRoom : _minX
        readonly property int _availH: Math.max(4, Metrics.snap4Down(winH - _topRoom - _bottomRoom))

        targetWidth: Math.max(1, Math.min(_wantW, _availW))
        width: targetWidth
        height: Math.max(1, Math.min(_wantH, _availH))
        y: Metrics.snap4(Math.max(_topRoom, Math.min((winH - height) / 2, winH - _bottomRoom - height)))

        readonly property int navW: Metrics.snap4(Math.min(232 * _grow, width * 0.3))
        readonly property real paneW: Math.max(1, width - navW)
        // a line from a label to its switch is only so long before the eye loses the row; the words start
        // amplePad inside it, and so does everything else on a page
        readonly property int contentMaxW: Metrics.snap4(864 * _grow)
        readonly property int _sidePad: paneW >= 560 ? 28 : 0
        readonly property int contentW: Math.max(1, Metrics.snap4Down(Math.min(contentMaxW, paneW - _sidePad * 2)))
        readonly property int contentX: Metrics.snap4((paneW - contentW) / 2)
        readonly property int pageTopInset: 24
        readonly property int pageBottomInset: 32

        function _focusOnOpen(): void {
            if (!MenuState.settingsActive) return
            // opened by typing on Home, the field takes them: it could not while the window was still closed
            if (MenuState.settingsSearching || MenuState.settingsFieldAsked) {
                MenuState.settingsFieldAsked = false
                MenuState.settingsFieldRequested(MenuState.settingsSearching ? MenuState.settingsQuery : "")
                return
            }
            // a keybind starts the keys on the open page's name; a pointer open parks them on the card, and the
            // first arrow moves them there
            if (MenuState.keyboardEntry && MenuState.settingsTyped.length === 0) {
                nav.focusCurrentSection()
                return
            }
            const focused = card.Window.activeFocusItem
            if (!focused || focused === card.Window.contentItem) card.forceActiveFocus()
        }
        Component.onCompleted: if (MenuState.settingsActive) Qt.callLater(card._focusOnOpen)
        Connections {
            target: MenuState
            function onSettingsActiveChanged() { if (MenuState.settingsActive) Qt.callLater(card._focusOnOpen) }
        }

        // the page whose place is being kept: the one shown, once it is built and stands where it was left
        property string _placedSection: ""
        function _restorePlace(): void {
            const page = pageLoader.item
            if (!page || page.contentReady !== true || !MenuState.settingsActive) return
            const section = MenuState.settingsSection
            if (card._placedSection === section) return
            const y = Number(MenuState.settingsPlaces[section]) || 0
            // a row a search or a link asked for is scrolled to after this, and wins
            if (y > 0) flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y))
            card._placedSection = section
        }

        // back from the results to the same page: it stands where it was left
        Connections {
            target: MenuState
            function onSettingsSearchingChanged() { if (!MenuState.settingsSearching) Qt.callLater(card._returnToPlace) }
        }
        function _returnToPlace(): void {
            if (pageLoader.item?._shownSection !== MenuState.settingsSection) return
            card._placedSection = ""
            card._restorePlace()
        }

        Keys.onPressed: (event) => {
            // a letter nothing else took starts a search: a field and an open dropdown's list keep theirs
            const typed = InputState.typed(event)
            if (typed.length > 0) {
                event.accepted = true
                MenuState.typeToSearch(typed)
                return
            }
            if (card.Window.activeFocusItem !== card) {
                card.stepFocus(event)
                return
            }
            if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    || [Qt.Key_Down, Qt.Key_Up, Qt.Key_Left, Qt.Key_Right].indexOf(event.key) < 0) return
            event.accepted = true
            nav.focusCurrentSection()
        }

        // the right arrow from the page list: true once the keys are inside the page
        function focusPage(): bool {
            const page = pageLoader.item
            if (!page || !page.visible || !page.enabled) return false
            const first = page.nextItemInFocusChain(true)
            let inside = false
            for (let it = first; it && !inside; it = it.parent) inside = it === page
            if (inside) first.forceActiveFocus(Qt.TabFocusReason)
            return inside
        }

        Rectangle {
            width: card.navW
            height: parent.height
            topLeftRadius: card.radius
            bottomLeftRadius: card.radius
            antialiasing: true
            color: Theme.menuNavTint
        }
        Rectangle {
            x: card.navW
            width: card.paneW
            height: parent.height
            topRightRadius: card.radius
            bottomRightRadius: card.radius
            antialiasing: true
            color: Theme.menuPaneTint
        }

        Hairline {
            vertical: true
            x: card.navW - thickness
            height: parent.height
            color: Theme.menuDivider
        }

        SettingsNav {
            id: nav
            width: card.navW
            height: parent.height
            onCurrentPageRetapped: flick.scrollToTop()
            onPageRequested: card.focusPage()
        }

        Item {
            id: pane
            x: card.navW
            width: card.paneW
            height: card.height
            clip: true

            ShellFlickable {
                id: flick
                anchors.fill: parent
                contentWidth: width
                contentHeight: pageHost.y + pageHost.height + card.pageBottomInset
                interactive: _settle.overflows
                // the page pins its header over the top of the viewport, so a revealed row has to land below it
                readonly property real revealTopInset: card.pageTopInset + (pageLoader.item?.pinnedHeight ?? 0)
                readonly property string _section: MenuState.settingsActive ? MenuState.settingsSection : ""
                on_SectionChanged: {
                    _toggleReveal.stop()
                    _toggleReveal.row = null
                    _selectReveal.stop()
                    _revealGlide.stop()
                }

                function clampToContent(): void {
                    const maxY = Math.max(0, contentHeight - height)
                    if (contentY > maxY) contentY = maxY
                    else if (contentY < 0) contentY = 0
                }
                onContentHeightChanged: clampToContent()
                onHeightChanged: clampToContent()
                onContentYChanged: if (card._placedSection === flick._section && flick._section.length > 0
                        && !MenuState.settingsSearching)
                    MenuState.settingsPlaces[flick._section] = contentY

                NumberAnimation {
                    id: _revealGlide
                    target: flick; property: "contentY"
                    duration: Motion.normal; easing.type: Easing.OutCubic
                }
                function revealControl(row, choices, glide = false): void {
                    if (!row) return
                    flick.cancelFlick()
                    // a list taller than the viewport keeps its header in view, not its end
                    const rowTop = row.mapToItem(flick.contentItem, 0, 0).y
                    const choicesTop = choices && choices.height > 0
                        ? choices.mapToItem(flick.contentItem, 0, 0).y : rowTop
                    const top = Math.min(rowTop, choicesTop)
                    const bottom = Math.max(rowTop + row.height, choicesTop + (choices ? choices.height : 0))
                    const margin = 12
                    const inset = flick.revealTopInset
                    let target = contentY
                    if (bottom - top + margin * 2 > height - inset)
                        target = rowTop - margin - inset
                    else if (top - margin < target + inset)
                        target = top - margin - inset
                    else if (bottom + margin > target + height)
                        target = bottom + margin - height
                    target = Math.max(0, Math.min(Math.max(0, contentHeight - height), target))
                    _revealGlide.stop()
                    if (glide && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) {
                        _revealGlide.to = target
                        _revealGlide.start()
                    } else contentY = target
                }

                // the rows a switch opens sit right under it, in the same card
                function sectionAfter(row): var {
                    const siblings = row && row.parent ? row.parent.children : []
                    for (let i = 0; i + 1 < siblings.length; i++)
                        if (siblings[i] === row)
                            return siblings[i + 1].isRadiusGroup && siblings[i + 1].expanded ? siblings[i + 1] : null
                    return null
                }

                readonly property Timer _toggleRevealTimer: Timer {
                    id: _toggleReveal
                    property Item row: null
                    interval: Motion.medium + 24
                    onTriggered: {
                        const flipped = row
                        row = null
                        if (flipped && flipped.enabled && flipped.visible && flick._section)
                            flick.revealControl(flipped, flick.sectionAfter(flipped), true)
                    }
                }
                Timer {
                    id: _selectReveal
                    interval: Motion.medium + 24
                    onTriggered: if (flick._section) flick.revealControl(MenuState.settingsSelectOwner, null, true)
                }
                Connections {
                    target: MenuState
                    // a switch flipped by hand: the rows it opens can land under the edge of the page
                    function onSettingsRevealRequested(row) {
                        if (!flick._section) return
                        _toggleReveal.row = row
                        _toggleReveal.restart()
                    }
                    function onSettingsSelectClaimed() { if (flick._section) _selectReveal.restart() }
                    function onSettingsSelectOpenChanged() { if (!MenuState.settingsSelectOpen) _selectReveal.stop() }
                }

                Item {
                    id: pageHost
                    x: card.contentX
                    y: card.pageTopInset
                    width: card.contentW
                    height: pageLoader.item?.implicitHeight ?? _failed.height

                    PageLoader {
                        id: pageLoader
                        layoutWidth: card.contentW
                        shown: MenuState.settingsActive
                        scrollOffset: flick.contentY
                        // the window is built for an open and gone after the close: nothing of a page outlives it
                        active: true
                        asynchronous: true
                        source: "settings/SettingsPage.qml"
                        pageActive: MenuState.settingsActive
                        animateOnCreate: card.fullyShown
                        scroller: flick
                        Connections {
                            target: pageLoader.item
                            function onSectionSwapped() { flick.scrollToTop() }
                            // a turn later, once the page has its height
                            function onSectionBuilt() { Qt.callLater(card._restorePlace) }
                        }
                        onLoaded: Qt.callLater(card._restorePlace)
                    }

                    // a page compiled after its files changed can fail against the types this shell started with
                    Column {
                        id: _failed
                        visible: pageLoader.failed
                        width: parent.width
                        topPadding: 96
                        spacing: 12

                        ShellText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Could not load this page"
                            color: Theme.withAlpha(Theme.text, 0.80)
                            font.pixelSize: Settings.fontSize + 2
                            font.weight: Font.Medium
                        }
                        ShellText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width, 420)
                            horizontalAlignment: Text.AlignHCenter
                            text: "Reloading Silere usually brings it back; silere log has the details"
                            wrapMode: Text.WordWrap
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize
                        }
                        ActionButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            glyph: "󰑐"
                            label: "Reload"
                            accessibleName: "Reload Silere"
                            onTriggered: MenuState.reloadShell()
                        }
                    }
                }
            }

            ScrollSettle {
                id: _settle
                list: flick
                armed: card.open
                contextKey: "settings:" + MenuState.settingsSection
            }

            ListEdgeLines {
                anchors.fill: flick
                // the top line marks where scrolled rows are cut, which is under the pinned header
                anchors.topMargin: Math.max(0, flick.revealTopInset - 1)
                list: flick
                opacity: _settle.ready ? 1 : 0
                visible: opacity > 0
                MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
                z: 4
            }

            MenuScrollThumb {
                list: flick
                contextKey: _settle.contextKey
                shown: card.open
                z: 5
            }
        }

        // Escape and a click beside the surface close it too; this is the one a newcomer looks for
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 12
            z: 6
            glyph: "󰅖"
            accessibleName: "Close settings"
            onTriggered: MenuState.close()
        }

        OutlineBorder {
            radius: card.radius
            outlineColor: Theme.withAlpha(Theme.outline, Math.min(1, Theme.outline.a * 1.35))
            z: 20
        }
    }
}
