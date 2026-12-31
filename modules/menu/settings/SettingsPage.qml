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
    onSettingsSurface: true
    // the outer SettingsPage can be Loader.Ready while its asynchronous section
    // body is still incubating
    readonly property bool contentReady: _body.settled
    readonly property bool contentError: _body.status === Loader.Error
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

    // two bodies take turns: the next page is built in the one out of sight while the last still fades, or the pane
    // stood empty for as long as the build took
    property bool _onSecond: false
    readonly property Loader _body: root._onSecond ? _secondBody : _firstBody
    readonly property Loader _spare: root._onSecond ? _firstBody : _secondBody
    readonly property string _shownSection: _body.wanted
    function _prepare(section: string): void {
        root._spare.wanted = section === root._shownSection ? "" : section
    }
    function _show(section: string): void {
        if (section === root._shownSection) return
        root._prepare(section)
        root._spare._heldH = root._body.height
        root._onSecond = !root._onSecond
        root._spare.wanted = ""
    }
    // assigned once to drop the binding: live, it swaps the section the instant MenuState changes,
    // so the first transition fades out content that was already replaced
    Component.onCompleted: _firstBody.wanted = MenuState.settingsSection
    property bool _awaitingSectionEnter: false
    property int _sectionDirection: 1
    signal sectionSwapped()
    // the page shown stands built, at its turn or a moment after it
    signal sectionBuilt()
    onContentReadyChanged: root._noteBuilt()
    function _noteBuilt(): void {
        if (!root.contentReady) return
        root.sectionBuilt()
        // a turn later, so a panel resize the new height starts is already counted
        Qt.callLater(() => _sectionEnterDefer.restart())
        if (root._revealDue) _revealDelay.restart()
    }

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
        // what is left of the viewport under the field and the line that counts the results
        roomForResults: root.scroller ? root.scroller.height - (root._pageLoader?.y ?? 0) - fieldHeight - 56 : 0
        y: root._pin
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        transform: PixelSnap { item: _search.expanded ? _search : null; dpr: _search._dpr }
        z: 10
        shown: root.active && root.enabled && MenuState.settingsActive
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
        const top = root._body.item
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
        // a row near the page's top would want it above its start, and below 0 stands for no row at all
        root._revealY = Math.max(0, row.mapToItem(root.scroller.contentItem, 0, 0).y
            - root.revealOffset(root.scroller.height, Number(root.scroller.revealTopInset) || 0))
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

    function _settleSection(): void {
        _detailSwap.stop()
        _detailEnter.stop()
        _sectionEnterDefer.stop()
        root._awaitingSectionEnter = false
        const changed = root._shownSection !== MenuState.settingsSection
        root._show(MenuState.settingsSection)
        _detail._fade = 1
        _detail._shift = 0
        _detail._lift = 0
        if (!changed) return
        root.sectionSwapped()
        root._noteBuilt()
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
        height: _detailHeader.height + _bodyGap + root._body.height
        // a section change moves the body alone: the header frame and the search beside it are the same on every
        // page, so they hold still while the title, mark and description fade through with the body
        property real _fade: 1
        property real _shift: 0
        property real _lift: 0
        // shorter than a tab's exit: the panel stays put
        readonly property int _exitMs: Motion.ms(90)
        // the outgoing controls stay painted for the exit, but must not change settings after the sidebar has selected a different section
        enabled: !_search.searching && root._shownSection === MenuState.settingsSection
            && root.contentReady && !root._awaitingSectionEnter

        // beside the page list the title is large and has its line under it, and the page starts a clear step below
        readonly property int _bodyGap: 20

        Connections {
            target: MenuState
            // a press is all but a click, and the page behind it gets that head start; let go elsewhere, it goes again
            function onSettingsPagePressed(section) {
                if (root.active) root._prepare(section || MenuState.settingsSection)
            }
            function onSettingsSectionChanged() {
                if (MenuState.settingsSection !== root._revealSection) root._dropReveal()
                if (!root.active || !MenuState.open || !root._motionAllowed) {
                    root._settleSection()
                    return
                }
                const sections = MenuState.flatSections
                const from = sections.indexOf(root._shownSection)
                const to = sections.indexOf(MenuState.settingsSection)
                root._sectionDirection = from >= 0 && to >= 0 && to < from ? -1 : 1
                root._awaitingSectionEnter = false
                root._prepare(MenuState.settingsSection)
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
                    root._show(MenuState.settingsSection)
                    _detail._shift = Motion.pageOffset * root._sectionDirection
                    _detail._lift = Motion.pageLift
                    root.sectionSwapped()
                    root._noteBuilt()
                }
            }
        }

        function _startSectionEnter(): void {
            if (!root._awaitingSectionEnter || !root.contentReady) return
            root._awaitingSectionEnter = false
            _sectionEnterDefer.stop()
            if (!root.active || !MenuState.open || !root._motionAllowed) {
                _detail._fade = 1
                _detail._shift = 0
                _detail._lift = 0
                return
            }
            _detailEnter.restart()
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
            readonly property real _mainH: _search.expanded ? _search.fieldHeight
                : Math.max(Metrics.rowHeightFor(32), _hdrText.implicitHeight)
            readonly property real _textBottom: _hdrDesc.visible ? _hdrDesc.y + _hdrDesc.height : _mainH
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
                // the line every group and row on the page starts on
                anchors.leftMargin: Metrics.amplePad
                width: Math.max(1, Math.min(_hdrTitle.implicitWidth, parent.width - 2 * anchors.leftMargin))
                y: Math.round((_detailHeader._mainH - implicitHeight) / 2)
                height: implicitHeight
                spacing: 1
                opacity: _detail._fade

                ShellText {
                    id: _hdrTitle
                    width: parent.width
                    text: _detailHeader._meta.label
                    color: Theme.text
                    font.pixelSize: Settings.fontSize + 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            ShellText {
                id: _hdrDesc
                visible: !_search.expanded && text.length > 0
                // the one line that says what the page is for, under its name
                anchors.left: _hdrText.left
                anchors.right: parent.right
                anchors.rightMargin: Metrics.amplePad
                y: _detailHeader._mainH + 2
                opacity: _detail._fade
                text: _detailHeader._meta.description
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontSize + 1
                elide: Text.ElideRight
            }

            Rectangle {
                id: _hdrError
                visible: ShellSettings.settingsError.length > 0
                x: Metrics.amplePad
                y: Metrics.snap4(_detailHeader._textBottom + 8)
                width: parent.width - 2 * x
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
                    text: "󰀪"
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
            height: Math.max(0, _detailHeader.height + _detail._bodyGap + root._body.height - y) + _bleed
            clip: root._pin > 0
            opacity: _detail._fade

            component Body: Loader {
                id: body
                property string wanted: ""
                // the page it has or is building. One under way is finished before the next is begun: called off halfway,
                // Qt leaves rows behind whose animations are freed, and the next write to such a row took the shell down
                property string section: ""
                readonly property bool settled: body.section === body.wanted && (body.status === Loader.Ready || body.status === Loader.Error)
                property real _heldH: 0
                function _turnOver(): void { if (body.status !== Loader.Loading) body.section = body.wanted }
                onWantedChanged: body._turnOver()
                onStatusChanged: if (body.section !== body.wanted) _afterBuild.restart()
                // not from the loader's own signal, which it is still in the middle of
                Timer { id: _afterBuild; interval: 0; onTriggered: body._turnOver() }
                // unseen but laid out, so it has its height when its turn comes. Not read off enabled, which a page on its way
                // out loses with everything above it: its rows went before it had faded
                readonly property bool _shown: root._body === body
                enabled: body._shown
                opacity: body._shown && body.section === body.wanted ? 1 : 0
                x:      _bodyClip._bleed
                y:      _detailHeader.height + _detail._bodyGap - _bodyClip.y
                width:  _detail.width
                // the first section built in a session costs ~47ms of shared-control
                // compilation; hold the outgoing height so the pane cannot collapse to 0
                // while the replacement incubates
                height: item && body.section === body.wanted ? item.implicitHeight : _heldH
                // inside the cut, so the line under a pinned header stays where it is while the body moves
                transform: Translate { x: _detail._shift; y: _detail._lift }
                // yield while building sections even with reduced motion, so input stays responsive
                asynchronous: true
                sourceComponent: body.section === "" ? null : root._sectionComponents[body.section] ?? _secTheme
                // opening a section is the refresh: rows that name a missing tool see one installed since the last look
                onLoaded: SystemTools.refreshIfStale(60000)
            }
            Body { id: _firstBody; wanted: MenuState.settingsSection }
            Body { id: _secondBody }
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
                function revealOptions(key: string): void { _widgetList.revealOptions(key) }

                DraggableWidgetList { id: _widgetList; width: parent.width; scroller: root.scroller }

                // the bar shows no hints of its own, so what each widget's clicks do is listed here
                SettingsCard {
                    MoreRows {
                        id: _clicks
                        title: "What clicks do"
                        searchKey: "row:clicks"
                        description: "What each mouse button and the wheel do on every widget"
                        Repeater {
                            model: _clicks.rowsWanted ? BarControls.shown(Compositor.caps.windowMove, Iwd.running) : []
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
            SettingsMaintenanceSection {
                id: _overview
                animationActive: root.active && root._shownSection === "updates"
                    && !Idle.isIdle
                SettingsUpdatesSection { animationActive: _overview.animationActive }
            }
        }
    }
}
