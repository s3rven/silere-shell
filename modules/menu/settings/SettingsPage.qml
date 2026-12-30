pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../../services/BarControls.js" as BarControls
import "../../common"
import "../controls"

PageShell {
    id: root

    implicitHeight: _search.searching ? _search.height : _detail.height
    // a page on its own has no page list beside it either
    readonly property bool compactNavigation: root._pageLoader?.compactNavigation ?? true
    signal sectionsRequested()

    function focusSectionsButton(): void {
        if (_sectionsButton.visible && _sectionsButton.enabled)
            _sectionsButton.forceActiveFocus(Qt.TabFocusReason)
    }
    // the outer SettingsPage can be Loader.Ready while its asynchronous section
    // body is still incubating. MenuWindow uses this to avoid sizing to that
    // short-lived header-only state during a tab transition
    readonly property bool contentReady: _detailBody.status === Loader.Ready
        || _detailBody.status === Loader.Error
    readonly property bool contentError: _detailBody.status === Loader.Error
    revealReady: contentReady

    // the arranger scrolls this while a row is dragged past the viewport edge
    property Flickable scroller: root._pageLoader?.scroller ?? null
    // keep the search field in view while results own scrolling. Restore the scroller's original binding when the query clears or this page leaves
    Binding {
        target: root.scroller
        property: "interactive"
        value: false
        when: root.active && _search.searching && root.scroller !== null
        restoreMode: Binding.RestoreBindingOrValue
    }

    // the header holds its place while the body scrolls under it; the loader's y carries a departing page's scroll
    readonly property real _pin: root.scroller && !_search.searching
        ? Math.max(0, root.scroller.contentY - root.scroller.originY - (root._pageLoader ? root._pageLoader.y : 0))
        : 0
    readonly property real pinnedHeight: _detailHeader.height + _detail._bodyGap / 2

    property string _shownSection: MenuState.settingsSection
    // assigned once to drop the binding: live, it swaps the section the instant MenuState changes,
    // so the first transition fades out content that was already replaced
    Component.onCompleted: root._shownSection = MenuState.settingsSection
    property bool _awaitingSectionEnter: false
    property int _sectionDirection: 1
    signal sectionSwapped()

    function dismissInline(): bool {
        if (MenuState.settingsSelectOpen) {
            MenuState.closeSettingsSelect()
            return true
        }
        return _search.dismissInline()
    }

    function typeAhead(text: string): void {
        if (!_search.expanded) _search.typeAhead(text)
    }

    SettingsSearch {
        id: _search
        readonly property bool pinnedToViewport: true
        width: root.width
        docked: !root.compactNavigation
        // what is left of the viewport under the field and the line that counts the results
        roomForResults: root.scroller ? root.scroller.height - (root._pageLoader?.y ?? 0) - fieldHeight - 56 : 0
        y: root._pin + (expanded ? 0 : Math.max(0, (_detailHeader._mainH - toggleHeight) / 2))
        // centred on the title, so its outline lands wherever the title's line height puts it
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        // the closed button snaps itself, and a second snap here would move it off again
        transform: PixelSnap { item: _search.expanded ? _search : null; dpr: _search._dpr }
        z: 10
        shown: root.active && root.enabled && MenuState.settingsActive && !root.powerOpen
        onExpanding: MenuState.closeSettingsSelect()
        onSearchingChanged: if (searching) {
            MenuState.closeSettingsSelect()
            if (root.scroller) {
                root.scroller.cancelFlick()
                root.scroller.contentY = root.scroller.originY
            }
        }
        onSectionChosen: (section, key, keyed) => {
            root._revealSection = section
            root._revealKey = key
            root._revealKeyed = keyed
            const stay = section === root._shownSection && key !== ""
            MenuState.setSettingsSection(section)
            if (root.scroller && !stay) {
                root.scroller.cancelFlick()
                root.scroller.contentY = root.scroller.originY
            }
            _revealDelay.restart()
        }
    }
    Shortcut {
        sequence: "Ctrl+F"
        context: Qt.ApplicationShortcut
        enabled: _search.shown
        // the field is pinned, so the page keeps its place until a query replaces it
        onActivated: {
            if (root.scroller) root.scroller.cancelFlick()
            _search.focusSearch()
        }
    }

    property string _revealSection: ""
    property string _revealKey: ""
    property bool _revealKeyed: false
    readonly property bool _revealDue: root._revealKey !== "" || root._revealKeyed
    function _dropReveal(): void {
        root._revealKey = ""
        root._revealKeyed = false
    }

    // the loader reports Ready before its columns have laid out, so rows still read y 0
    Timer {
        id: _revealDelay
        interval: 60
        onTriggered: root._revealPending()
    }

    function _shownWithin(item, top): bool {
        for (let it = item; it && it !== top; it = it.parent)
            if (!it.visible || it.height < 1 || it.opacity < 0.01) return false
        return true
    }

    function _keyRow(top, key: string): var {
        const stack = [top]
        while (stack.length > 0) {
            const it = stack.pop()
            if (it !== top && (it.key === key || it.searchKey === key) && it.topRadius !== undefined
                    && root._shownWithin(it, top)) return it
            const kids = it.children || []
            for (let i = kids.length - 1; i >= 0; i--) stack.push(kids[i])
        }
        return null
    }

    // a key can sit behind two gates (Match bar shape: OSD on, and Show in bar off), so the one folded now
    // wins over the first listed
    function revealRowFor(section: string, key: string): string {
        const gates = (ShellSettings.sectionGates[section] || []).filter(rule => rule.hides.indexOf(key) >= 0)
        const gate = gates.find(rule => ShellSettings.gateFolded(rule)) ?? gates[0]
        return gate ? gate.master ?? gate.any[0].master : ""
    }

    // a revealed row sits a third of the way down, and never under the header pinned over the viewport's top:
    // the settings-file error banner can make that header taller than a third at the smallest panel
    function revealOffset(viewHeight: real, topInset: real): real {
        return Math.max(viewHeight / 3, Math.max(0, topInset))
    }

    // the keys start at the page's first stop; a page without one (Keybinds outside Hyprland and niri) takes none, or
    // the next stop in line was in the rail
    function _focusFirst(top): void {
        const first = top.nextItemInFocusChain(true)
        for (let it = first; it; it = it.parent)
            if (it === top) { first.forceActiveFocus(Qt.TabFocusReason); return }
    }

    function _revealPending(): void {
        const top = _detailBody.item
        if (!root._revealDue || root._revealSection !== root._shownSection
                || !root.contentReady || !top || !root.scroller) return
        // the new section's controls stay disabled until it starts to enter; a focus handed then skipped them all and
        // wrapped to the rail's Home tab. While the panel resizes both timers can land on the same frame
        if (root._awaitingSectionEnter) {
            _revealDelay.restart()
            return
        }
        let key = root._revealKey
        const keyed = root._revealKeyed
        root._dropReveal()
        // a page found by a word none of its rows has
        if (key === "") { root._focusFirst(top); return }
        // an option inside a widget's row in Widgets unfolds that row first
        if (typeof top.revealOptions === "function") top.revealOptions(key)
        let row = root._keyRow(top, key)
        for (let hops = 0; hops < 3 && (!row || !root._shownWithin(row, top)); hops++) {
            key = root.revealRowFor(root._revealSection, key)
            row = key.length > 0 ? root._keyRow(top, key) : null
        }
        // or by a row this computer does not show, such as a battery's on a desktop
        if (!row || !root._shownWithin(row, top)) { root._focusFirst(top); return }
        root.scroller.cancelFlick()
        root._revealY = row.mapToItem(root.scroller.contentItem, 0, 0).y
            - root.revealOffset(root.scroller.height, Number(root.scroller.revealTopInset) || 0)
        _revealHold.restart()
        root._applyRevealY()
        const flash = _revealFlash.createObject(row, {
            topRadius: row.topRadius, bottomRadius: row.bottomRadius, cardInset: row.cardInset
        })
        if (flash) flash.light()
        // widget results name the switch; the move grip and tray disclosure come first in tab order
        const target = !keyed ? null : row.toggleControl
            ?? (row.activeFocusOnTab ? row : row.nextItemInFocusChain(true))
        // a dimmed row's next stop can be another setting, which Space would then change
        let inside = false
        for (let it = target; it && !inside; it = it.parent) inside = it === row
        if (inside && target.enabled && target.visible) target.forceActiveFocus(Qt.TabFocusReason)
    }

    // the pane is still growing into the new section, so a target clamped now falls short
    property real _revealY: -1
    function _applyRevealY(): void {
        const s = root.scroller
        if (root._revealY < 0 || !s) return
        if (s.dragging || s.flicking) {
            root._revealY = -1
            return
        }
        const maxY = Math.max(s.originY, s.originY + s.contentHeight - s.height)
        s.contentY = Math.max(s.originY, Math.min(maxY, root._revealY))
    }
    Timer { id: _revealHold; interval: 500; onTriggered: root._revealY = -1 }
    Connections {
        target: root._revealY >= 0 ? root.scroller : null
        function onContentHeightChanged() { root._applyRevealY() }
        function onHeightChanged() { root._applyRevealY() }
        function onDraggingChanged() { root._revealY = -1 }
    }

    Component {
        id: _revealFlash
        RowHoverBg {
            id: _flash
            anchors.fill: parent
            z: -1
            fillColor: Theme.accent
            fillOpacity: 0.14
            function light(): void {
                _flash.active = true
                _hold.start()
            }
            Timer { id: _hold; interval: 1100; onTriggered: { _flash.active = false; _drop.start() } }
            Timer { id: _drop; interval: Motion.hoverOut + 200; onTriggered: _flash.destroy() }
        }
    }

    function _holdBodyHeight(): void {
        _detailBody._heldH = _detailBody.height
    }

    function _settleSection(): void {
        _detailSwap.stop()
        _detailEnter.stop()
        _sectionEnterDefer.stop()
        root._awaitingSectionEnter = false
        const changed = root._shownSection !== MenuState.settingsSection
        if (changed) root._holdBodyHeight()
        root._shownSection = MenuState.settingsSection
        _detail._fade = 1
        _detail._shift = 0
        _detail._lift = 0
        if (changed) root.sectionSwapped()
    }

    function _pauseSectionVisual(): void {
        _detailSwap.stop()
        _detailEnter.stop()
        _sectionEnterDefer.stop()
        root._awaitingSectionEnter = false
        // keep the current opacity/offset while PageShell fades the whole page; restoring full opacity here produces a flash during a fast tab switch
    }

    onPageHidden: {
        root._dropReveal()
        root._pauseSectionVisual()
    }
    onPageShown: root._settleSection()
    onPowerOpenChanged: {
        if (root.powerOpen) root._settleSection()
    }

    Connections {
        target: root
        function on_MotionAllowedChanged() {
            if (!root._motionAllowed) root._settleSection()
        }
    }

    readonly property var _sectionComponents: ({
        theme: _secTheme, surface: _secSurface, clock: _secClock,
        workspaces: _secWorkspaces, media: _secMedia, widgets: _secWidgets,
        popups: _secPopups, warnings: _secWarnings,
        interface: _secInterface, devices: _secDevices, updates: _secUpdates, keybinds: _secKeybinds
    })

    readonly property var _sectionMeta: {
        const m = ({})
        const tree = MenuState.settingsTree
        for (let i = 0; i < tree.length; i++) {
            const it = tree[i]
            if (it.children) {
                for (let j = 0; j < it.children.length; j++) {
                    const c = it.children[j]
                    m[c.section] = {
                        glyph: c.glyph,
                        label: c.label,
                        description: c.description ?? ""
                    }
                }
            } else {
                m[it.section] = {
                    glyph: it.glyph,
                    label: it.label,
                    description: it.description ?? ""
                }
            }
        }
        return m
    }

    Item {
        id: _detail
        width:  root.width
        visible: !_search.searching
        height: _detailHeader.height + _bodyGap + _detailBody.height
        // a section change moves the body alone: the header frame and the search beside it are the same on every
        // page, so they hold still while the title, mark and description fade through with the body
        property real _fade: 1
        property real _shift: 0
        property real _lift: 0
        // shorter than a tab's exit: the panel stays put, and the next page still has to build before it can enter
        readonly property int _exitMs: Motion.ms(90)
        // the outgoing controls stay painted for the exit, but must not change settings after the sidebar has selected a different section
        enabled: !_search.searching && root._shownSection === MenuState.settingsSection
            && root.contentReady && !root._awaitingSectionEnter

        readonly property int _bodyGap: 8

        Connections {
            target: MenuState
            function onSettingsSectionChanged() {
                if (MenuState.settingsSection !== root._revealSection) root._dropReveal()
                if (!root.active || !MenuState.open || root.powerOpen || !root._motionAllowed) {
                    root._settleSection()
                    return
                }
                const sections = MenuState.flatSections
                const from = sections.indexOf(root._shownSection)
                const to = sections.indexOf(MenuState.settingsSection)
                root._sectionDirection = from >= 0 && to >= 0 && to < from ? -1 : 1
                root._awaitingSectionEnter = false
                _sectionEnterDefer.stop()
                _detailEnter.stop()
                // returning before the fade-out completed keeps the existing body and reverses its reveal instead of unloading it again
                if (root._shownSection === MenuState.settingsSection) {
                    _detailSwap.stop()
                    _detailEnter.restart()
                } else if (!_detailSwap.running) {
                    // the swap reads the latest destination when the exit ends. Keep its clock running through successive sidebar clicks
                    _detailSwap.start()
                }
            }
        }

        SequentialAnimation {
            id: _detailSwap
            ParallelAnimation {
                NumberAnimation { target: _detail; property: "_fade"; to: 0.0; duration: _detail._exitMs; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
                NumberAnimation { target: _detail; property: "_shift"; to: -Motion.pageOffset * root._sectionDirection; duration: _detail._exitMs; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
                NumberAnimation { target: _detail; property: "_lift"; to: -Motion.pageLift; duration: _detail._exitMs; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
            }
            ScriptAction {
                script: {
                    root._awaitingSectionEnter = true
                    root._holdBodyHeight()
                    root._shownSection = MenuState.settingsSection
                    _detail._shift = Motion.pageOffset * root._sectionDirection
                    _detail._lift = Motion.pageLift
                    root.sectionSwapped()
                    _sectionEnterDefer.restart()
                }
            }
        }

        function _startSectionEnter(): void {
            if (!root._awaitingSectionEnter || !root.contentReady) return
            root._awaitingSectionEnter = false
            _sectionEnterDefer.stop()
            if (!root.active || !MenuState.open || root.powerOpen || !root._motionAllowed) {
                _detail._fade = 1
                _detail._shift = 0
                _detail._lift = 0
                return
            }
            _detailEnter.restart()
        }

        // the incubating section still reports the outgoing height, so starting the enter before it is Ready slides content the panel is still resizing under
        Connections {
            target: _detailBody
            function onStatusChanged() {
                if (!root.contentReady) return
                // a turn later, so a panel resize the new height starts is already counted
                Qt.callLater(() => _sectionEnterDefer.restart())
                if (root._revealDue) _revealDelay.restart()
            }
        }

        // the panel gets a head start only when it is actually resizing: keyed off the body's height, this
        // held every page an extra 55 ms on an empty pane while the panel sat still at the nav's height
        Timer {
            id: _sectionEnterDefer
            interval: Motion.layoutGliding ? Motion.ms(55) : 0
            onTriggered: _detail._startSectionEnter()
        }

        ParallelAnimation {
            id: _detailEnter
            NumberAnimation { target: _detail; property: "_fade"; to: 1.0; duration: Motion.pageIn; easing.type: Easing.OutQuad }
            NumberAnimation { target: _detail; property: "_shift"; to: 0.0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
            NumberAnimation { target: _detail; property: "_lift"; to: 0.0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        }

        Item {
            id: _detailHeader
            readonly property bool pinnedToViewport: true
            y: root._pin
            z: 1
            width: parent.width
            readonly property bool _sectionsShown: root.compactNavigation && !_search.expanded
            readonly property real _mainH: _search.expanded ? _search.fieldHeight
                : Math.max(Metrics.rowHeightFor(32), _hdrText.implicitHeight, _search.toggleHeight)
            readonly property real _textBottom: _hdrDesc.visible && root.compactNavigation
                ? _hdrDesc.y + _hdrDesc.height : _mainH
            readonly property real _contentBottom: _hdrError.visible
                ? _hdrError.y + _hdrError.height
                : _textBottom
            height: 4 * Math.ceil((_contentBottom + 4) / 4)
            readonly property var _meta: root._sectionMeta[root._shownSection]
                ?? ({ glyph: "", label: "", description: "" })

            Column {
                id: _hdrText
                visible: !_search.expanded
                anchors.left: parent.left
                anchors.leftMargin: root.compactNavigation ? 0 : 4
                width: Math.max(1, Math.min(_hdrTitle.implicitWidth, parent.width - anchors.leftMargin
                    - (root.compactNavigation ? _search.toggleWidth + 8 : 0)
                    - (_detailHeader._sectionsShown ? _sectionsButton.width + 8 : 0)))
                y: Math.round((_detailHeader._mainH - implicitHeight) / 2)
                height: implicitHeight
                spacing: 1
                opacity: _detail._fade

                ShellText {
                    id: _hdrTitle
                    width: parent.width
                    text: _detailHeader._meta.label
                    color: Theme.text
                    font.pixelSize: Settings.fontSize + 4
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            ActionButton {
                id: _sectionsButton
                visible: _detailHeader._sectionsShown
                anchors.right: parent.right
                anchors.rightMargin: _search.toggleWidth + 8
                y: Math.round((_detailHeader._mainH - height) / 2)
                glyph: "󰍜"
                label: _detailHeader.width >= 288 ? "Sections" : ""
                accessibleName: "Settings sections"
                onTriggered: root.sectionsRequested()
            }

            ShellText {
                id: _hdrDesc
                visible: !_search.expanded && text.length > 0
                // after the title on its line; a narrow panel has buttons there, so it hangs below
                anchors.left: root.compactNavigation ? _hdrText.left : _hdrText.right
                anchors.leftMargin: root.compactNavigation ? 0 : 12
                anchors.right: parent.right
                y: root.compactNavigation ? _detailHeader._mainH
                    : Math.round(_hdrText.y + _hdrTitle.baselineOffset - baselineOffset)
                opacity: _detail._fade
                text: _detailHeader._meta.description
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontCaption
                elide: Text.ElideRight
            }

            Rectangle {
                id: _hdrError
                visible: ShellSettings.settingsError.length > 0
                x: 0
                y: Metrics.snap4(_detailHeader._textBottom + 8)
                width: parent.width
                height: Metrics.snap4Up(_errorText.implicitHeight + 16)
                radius: Theme.radiusInline
                color: Theme.withAlpha(Theme.warning, 0.08)

                OutlineBorder {
                    radius: _hdrError.radius
                    outlineColor: Theme.withAlpha(Theme.warning, 0.24)
                }

                ShellText {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    text: "󰀦"
                    color: Theme.warning
                    font.pixelSize: Settings.fontCaption
                }

                ShellText {
                    id: _errorText
                    anchors.left: parent.left
                    anchors.leftMargin: 30
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    text: ShellSettings.settingsError
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    color: Theme.warning
                    font.pixelSize: Settings.fontCaption
                }
            }
        }

        // cut only while pinned, and wider than the body so focus rings and bleeds at its sides survive
        Item {
            id: _bodyClip
            readonly property int _bleed: 16
            x: -_bleed
            y: root._pin + root.pinnedHeight
            width: parent.width + _bleed * 2
            height: Math.max(0, _detailHeader.height + _detail._bodyGap + _detailBody.height - y) + _bleed
            clip: root._pin > 0
            opacity: _detail._fade

            Loader {
                id: _detailBody
                property real _heldH: 0
                x:      _bodyClip._bleed
                y:      _detailHeader.height + _detail._bodyGap - _bodyClip.y
                width:  _detail.width
                // the first section built in a session costs ~47ms of shared-control
                // compilation; hold the outgoing height so the pane cannot collapse to 0
                // while the replacement incubates
                height: item ? item.implicitHeight : _heldH
                // inside the cut, so the line under a pinned header stays where it is while the body moves
                transform: Translate { x: _detail._shift; y: _detail._lift }
                // yield while building sections even with reduced motion, so input stays responsive
                asynchronous: true
                sourceComponent: root._sectionComponents[root._shownSection] ?? _secTheme
                // opening a section is the refresh: rows that name a missing tool see one installed since the last look
                onLoaded: SystemTools.refreshIfStale(60000)
            }
        }

        Component {
            id: _secTheme
            SettingsThemeSection {}
        }

        Component {
            id: _secSurface
            CardColumns {
                SettingsSurfaceSection {}
                SettingsSeparatorsSection {}
                SettingsUnderlineSection {}
            }
        }

        Component {
            id: _secClock
            SettingsClockSection {}
        }

        Component {
            id: _secWorkspaces
            SettingsWorkspacesSection {}
        }

        Component {
            id: _secMedia
            SettingsMediaSection {}
        }

        Component {
            id: _secWidgets
            CardColumns {
                id: _widgetsPage
                function revealOptions(key: string): void { _widgetList.revealOptions(key) }

                DraggableWidgetList { id: _widgetList; width: parent.width; scroller: root.scroller }

                // the bar shows no hints of its own, so what each widget's clicks do is listed here
                SettingsCard {
                    id: _clicks
                    title: "What clicks do"
                    summary: _widgetsPage.wide ? ShellSettings.barWidgetMeta[_widgetList.pointedKey].label : ""
                    column: 1
                    // beside the list: the widget pointed at, kept in view. Under it: all of them, behind a click
                    transform: Translate {
                        y: _widgetsPage.wide ? Math.min(root._pin, Math.max(0, _widgetsPage.height - _clicks.height)) : 0
                    }
                    Repeater {
                        model: _widgetsPage.wide ? BarControls.parts(_widgetList.pointedKey) : []
                        Item {
                            id: _part
                            required property var modelData
                            width: parent ? parent.width : 0
                            height: Metrics.snap4Up(Math.max(Metrics.rowHeightFor(36), _does.implicitHeight + 16))
                            ShellText {
                                x: 14
                                anchors.top: _does.top
                                text: _part.modelData.verb
                                color: Theme.menuTextDetail
                                font.pixelSize: Settings.fontLabel
                            }
                            ShellText {
                                id: _does
                                x: 116
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x - 14
                                text: _part.modelData.does
                                wrapMode: Text.WordWrap
                                color: Theme.withAlpha(Theme.text, 0.88)
                                font.pixelSize: Settings.fontLabel
                            }
                        }
                    }
                    ControlRow {
                        id: _controlsRow
                        visible: !_widgetsPage.wide
                        property bool open: false
                        glyph: "󰍽"
                        title: "What clicks do"
                        status: "Click, right-click, middle-click and scroll"
                        expandable: true
                        expanded: _controlsRow.open
                        onExpandToggled: _controlsRow.open = !_controlsRow.open
                        onActivated: _controlsRow.open = !_controlsRow.open
                    }
                    CollapsibleSection {
                        id: _controlsFold
                        expanded: !_widgetsPage.wide && _controlsRow.open
                        Repeater {
                            model: _controlsFold.expanded || _controlsFold.layoutPresent ? BarControls.shown() : []
                            ControlRow {
                                required property var modelData
                                glyph: ShellSettings.barWidgetMeta[modelData[0]].glyph
                                title: ShellSettings.barWidgetMeta[modelData[0]].label
                                status: BarControls.lines(modelData)
                                passive: true
                            }
                        }
                    }
                }
            }
        }

        Component {
            id: _secPopups
            CardColumns {
                SettingsPopupsSection {}
                SettingsHistorySection {}
            }
        }

        Component {
            id: _secWarnings
            CardColumns {
                SettingsOsdSection {}
                SettingsWarningsSection {}
            }
        }

        Component {
            id: _secInterface
            SettingsInterfaceSection {}
        }

        Component {
            id: _secDevices
            SettingsDevicesSection {}
        }

        Component {
            id: _secKeybinds
            SettingsKeybindsSection {}
        }

        Component {
            id: _secUpdates
            CardColumns {
                SettingsUpdatesSection {
                    animationActive: root.active && root._shownSection === "updates"
                        && !root.powerOpen && !Idle.isIdle
                }
                SettingsMaintenanceSection {
                    animationActive: root.active && root._shownSection === "updates"
                        && !root.powerOpen && !Idle.isIdle
                }
            }
        }
    }
}
