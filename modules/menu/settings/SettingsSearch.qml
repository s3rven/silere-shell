pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Column {
    id: root

    property bool shown: true
    property bool expanded: false
    // the field sits above the page list instead, and types into MenuState.settingsQuery
    property bool docked: false
    property alias query: _input.text
    readonly property bool searching: root.expanded && root.query.trim().length > 0
    readonly property bool _canSearch: root.shown && root.enabled && root.visible
    // every setting that matches, each page's best first and its others under it, and what is not a setting but is
    // looked for here. That one leads only when it is asked for by name and no setting is
    readonly property var results: {
        const rows = []
        if (!root.searching || !root._canSearch) return rows
        for (const page of MenuState.searchSettings(root.query))
            for (const hit of [page].concat(page.more ?? []))
                rows.push({ section: page.section, glyph: page.glyph, label: page.label, description: page.description,
                    key: hit.key, keyLabel: hit.keyLabel, go: "" })
        const places = MenuState.searchPlaces(root.query)
        const lead = places.some(place => place.named) && !(rows.length > 0 && MenuState.searchNames(rows[0], root.query))
        const elsewhere = places.map(place => ({ section: "", glyph: place.glyph, label: place.label,
            description: place.where, key: "", keyLabel: "", go: place.go }))
        return lead ? elsewhere.concat(rows) : rows.concat(elsewhere)
    }
    // the result last opened, which the next look at the same words starts from
    property int _opened: 0
    // how tall the page can let the list be; four rows without a page around it
    property real roomForResults: 0
    readonly property int fieldHeight: Metrics.rowHeightFor(36)
    readonly property int toggleHeight: Metrics.rowHeightFor(28)
    readonly property int toggleWidth: root.docked ? 0 : root.toggleHeight
    readonly property string resultSummary: root.results.length === 0 ? "No matching settings"
        : root.results.every(row => row.go.length > 0) ? "Not a setting, but it is here · Enter to open"
        : root.results.length === 1 ? "1 result · Enter to open"
        : root.results.length + " results · Enter opens " + (root.results[0].keyLabel || root.results[0].label)
            + (_results.interactive ? " · Scroll for more" : "")
    property bool _hintReady: false
    signal expanding()
    signal sectionChosen(string section, string key, bool keyed)

    width: parent ? parent.width : 0
    spacing: root.searching ? 8 : 0

    function clearQuery(): void {
        root.query = ""
        _input.focus = false
    }
    function focusSearch(): void {
        if (!root._canSearch) return
        if (root.docked) { MenuState.settingsFieldRequested(""); return }
        root._expand()
        _input.forceActiveFocus()
        _input.selectAll()
    }
    // a letter typed with no field focused starts the query
    function typeAhead(text: string): void {
        if (root.docked) {
            if (root._canSearch) MenuState.settingsFieldRequested(text)
            return
        }
        root.focusSearch()
        if (!_input.activeFocus) return
        root.query = text
        _input.cursorPosition = text.length
    }
    function _expand(): void {
        if (root.expanded) return
        root.expanding()
        // before the page gives way, so its place is not lost to the shorter list
        if (root.docked) MenuState.settingsSearching = true
        root.expanded = true
    }
    function closeSearch(): void {
        root.expanded = false
        root.clearQuery()
    }
    // off the results to a page. The words stay in a field that stays in view, so there is a way back to them
    function _leaveResults(): void {
        if (root.docked) root.expanded = false
        else root.closeSearch()
    }
    function dismissInline(): bool {
        if (!root.expanded) return false
        root.closeSearch()
        if (root._canSearch && root.docked) root.focusSearch()
        else if (root._canSearch) _toggle.forceActiveFocus(Qt.BacktabFocusReason)
        return true
    }
    // keyed: Enter or a focused result, so the keys follow to the row found; a click leaves them where they were
    function choose(index: int, keyed: bool): void {
        const row = root._canSearch ? root.results[index] : undefined
        if (!row) return
        const key = row.key || ""
        root._leaveResults()
        root._opened = index
        if (row.go.length > 0) MenuState.openPlace(row.go)
        else root.sectionChosen(row.section, key, keyed === true)
    }
    // the Down key in the field lands on the first result; Up from the first result comes back
    function _focusResult(index: int): bool {
        if (!root._canSearch || !root.searching || index < 0 || index >= _results.count) return false
        _results.currentIndex = index
        _results.positionViewAtIndex(index, ListView.Contain)
        _results.forceLayout()
        const row = _results.itemAtIndex(index)
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
        return row !== null
    }
    function submit(): void {
        if (root._canSearch && root.results.length > 0) root.choose(0, true)
    }
    onShownChanged: if (!shown) root.closeSearch()
    onEnabledChanged: if (!enabled) root.closeSearch()
    onVisibleChanged: if (!visible) root.closeSearch()
    onExpandedChanged: if (!expanded && !root.docked) root.clearQuery()
    onSearchingChanged: {
        if (root.docked && !root.searching) MenuState.settingsSearching = false
        if (root.searching && root._opened > 0) Qt.callLater(root._showOpened)
    }
    function _showOpened(): void {
        if (root._opened < _results.count) _results.positionViewAtIndex(root._opened, ListView.Center)
    }
    onQueryChanged: {
        root._opened = 0
        _results.cancelFlick()
        if (root.docked) MenuState.settingsQuery = root.query
        if (root.query.trim().length > 0 && root._canSearch) root._expand()
    }
    Connections {
        target: MenuState
        function onSettingsSectionRequested() { root._leaveResults() }
    }
    Connections {
        target: MenuState
        enabled: root.docked
        function onSettingsQueryChanged() {
            if (root.query === MenuState.settingsQuery) return
            root.query = MenuState.settingsQuery
            if (root.query.trim().length === 0) root.expanded = false
        }
        function onSettingsResultsRequested(open) {
            if (open) root.submit()
            else root._focusResult(Math.min(root._opened, _results.count - 1))
        }
        function onSettingsResultsReturned() { if (root._canSearch && root.query.trim().length > 0) root._expand() }
    }

    Item {
        visible: !root.docked
        width: root.width
        height: root.expanded ? root.fieldHeight : root.toggleHeight
        ActionButton {
            id: _toggle
            z: 2
            anchors.right: parent.right
            visible: !root.expanded
            enabled: root._canSearch
            width: root.toggleWidth
            height: root.toggleHeight
            glyph: "󰍉"
            accessibleName: "Search settings"
            Accessible.description: "Open settings search (Ctrl+F)"
            onTriggered: root.focusSearch()
            HoverHandler {
                id: _hintHover
                enabled: root._canSearch && !root.expanded
                onHoveredChanged: {
                    root._hintReady = false
                    if (hovered) _hintDelay.restart()
                    else _hintDelay.stop()
                }
            }
            Timer { id: _hintDelay; interval: 500; onTriggered: root._hintReady = _hintHover.hovered }
            // the rail's label pill, dropped below instead of beside
            Rectangle {
                id: _hint
                readonly property bool _show: root._hintReady && _hintHover.hovered && root._canSearch && !root.expanded
                anchors.top: parent.bottom
                anchors.topMargin: 5
                anchors.right: parent.right
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                width: Metrics.devicePx(Math.min(root.width, _hintLabel.implicitWidth + 18), _dpr)
                height: Metrics.devicePx(Math.max(22, Settings.fontLabel + 8), _dpr)
                radius: Theme.radiusInline
                antialiasing: true
                color: Theme.menuCardSolid
                opacity: _show ? 1.0 : 0.0
                scale: _show ? 1.0 : 0.96
                transformOrigin: Item.TopRight
                property real _slide: _show ? 0 : -3
                transform: [
                    Translate { y: _hint._slide },
                    PixelSnap { item: _hint; dpr: _hint._dpr }
                ]
                visible: opacity > 0.01
                z: 20
                MotionBehavior on opacity {
                    id: _hintFade
                    NumberAnimation { duration: _hintFade.targetValue > 0.5 ? Motion.fast : Motion.instant; easing.type: Easing.OutCubic }
                }
                MotionBehavior on scale {
                    id: _hintScale
                    NumberAnimation { duration: _hintScale.targetValue >= 1 ? Motion.fast : Motion.instant; easing.type: Easing.OutCubic }
                }
                MotionBehavior on _slide {
                    id: _hintSlide
                    NumberAnimation { duration: _hintSlide.targetValue >= 0 ? Motion.fast : Motion.instant; easing.type: Easing.OutCubic }
                }
                OutlineBorder { radius: _hint.radius; outlineColor: Theme.menuCardBorder }
                ShellText {
                    id: _hintLabel
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(0, parent.width - 18))
                    text: "Search settings · Ctrl+F"
                    color: Theme.withAlpha(Theme.text, 0.78)
                    font.pixelSize: Settings.fontLabel
                    elide: Text.ElideRight
                }
            }
        }
        Item {
            id: _fieldViewport
            anchors.right: parent.right
            width: root.expanded ? root.width : root.toggleWidth
            height: parent.height
            visible: root.expanded || width > root.toggleWidth + 0.5
            enabled: root.expanded
            MotionBehavior on width {
                gate: root.shown && root.visible
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }
            // the field grows out of the button and settles on the corners the cards and controls around it share,
            // so Roundness reaches it as it does them
            Rectangle {
                id: _fieldFace
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: root.expanded ? root.fieldHeight : root.toggleHeight
                radius: root.expanded ? Math.min(Theme.radiusControl, height / 2) : _toggle.radius
                antialiasing: true
                color: Theme.menuControl
                MotionBehavior on height {
                    gate: root.shown && root.visible
                    NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
                }
                MotionBehavior on radius {
                    gate: root.shown && root.visible
                    NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
                }
                OutlineBorder {
                    radius: _fieldFace.radius
                    outlineWidth: 1
                    outlineColor: _input.activeFocus
                        ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha) : Theme.menuControlLine
                    ColorFade on outlineColor {}
                }
            }
            // rides the leading edge: the toggle's glyph slides into place instead of being uncovered
            ShellText {
                x: (Math.min(parent.width, root.fieldHeight) - implicitWidth) / 2
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍉"
                color: _input.activeFocus ? Theme.accentInk : Theme.menuTextDetail
                font.pixelSize: Settings.fontSize + 2
                ColorFade on color {}
            }
            Item {
                id: _fieldClip
                // starts past the glyph so the text slides out from behind it
                x: Math.min(parent.width, root.fieldHeight) - 4
                width: Math.max(0, parent.width - x)
                height: parent.height
                clip: true
                Item {
                    // input and actions keep their full geometry from the first frame, including rapid typing after opening; only the reveal moves
                    x: _fieldViewport.width - width - _fieldClip.x
                    width: root.width
                    height: parent.height
                    ShellTextInput {
                        id: _input
                        x: root.fieldHeight - 2
                        width: Math.max(0, (root.searching ? _clear.x : _close.x) - x - 4)
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.expanded
                        enabled: root._canSearch && root.expanded
                        maximumLength: 256
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        Accessible.name: "Search settings"
                        revealTarget: root
                        Accessible.description: root.searching ? root.resultSummary : "Search by feature name or setting key"
                        onAccepted: root.submit()
                        Keys.onDownPressed: event => { event.accepted = root._focusResult(0) }
                        Keys.onEscapePressed: event => {
                            event.accepted = root.dismissInline()
                            if (!event.accepted) _input.focus = false
                        }
                        placeholder: "Find a setting"
                    }
                    IconButton {
                        id: _clear
                        anchors.right: _close.left
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.searching
                        enabled: root._canSearch
                        buttonSize: root.toggleHeight
                        glyph: "󰅖"
                        accessibleName: "Clear settings query"
                        onTriggered: { root.clearQuery(); root.focusSearch() }
                    }
                    IconButton {
                        id: _close
                        anchors.right: parent.right
                        anchors.rightMargin: (root.fieldHeight - root.toggleHeight) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.expanded
                        buttonSize: root.toggleHeight
                        glyph: "󰅃"
                        accessibleName: "Close settings search"
                        // clicked, the field still holds the focus, and handing it to the search button drew that
                        // button's keyboard ring under the mouse; only a key press on this button hands it back
                        onTriggered: {
                            if (_close.activeFocus) root.dismissInline()
                            else root.closeSearch()
                        }
                    }
                }
            }
        }
    }

    // with the field elsewhere the page needs a heading of its own, on the line its title had
    ShellText {
        visible: root.docked && root.searching
        x: 4
        width: root.width - 8
        height: Metrics.rowHeightFor(32)
        verticalAlignment: Text.AlignVCenter
        text: "Results for “" + root.query.trim() + "”"
        elide: Text.ElideRight
        color: Theme.text
        // the size of the page title it stands in for
        font.pixelSize: Settings.fontSize + 12
        font.weight: Font.DemiBold
    }

    ShellText {
        visible: root.searching && root.results.length > 0
        x: root.docked ? 4 : 0
        width: parent.width - x
        text: root.resultSummary
        color: Theme.menuTextDetail
        font.pixelSize: root.docked ? Settings.fontSize + 1 : Settings.fontCaption
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
    }

    Rectangle {
        visible: root.searching && root.results.length === 0
        width: parent.width
        height: _emptyHint.implicitHeight + 28
        radius: Theme.radiusCard
        color: Theme.menuCard
        OutlineBorder { radius: parent.radius; outlineColor: Theme.menuCardBorder }
        ShellText {
            id: _emptyHint
            x: 14; y: 14
            width: Math.max(0, parent.width - 28)
            text: "No matching settings. Try a feature name."
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            color: Theme.menuTextDetail
            font.pixelSize: root.docked ? Settings.fontSize + 1 : Settings.fontCaption
        }
    }

    Rectangle {
        width: parent.width
        // whole rows as drawn: a result's caption line grows with the type, which the 48px grid step does not count
        readonly property real _rowH: _results.count > 0 ? _results.contentHeight / _results.count : 0
        height: Math.min(_results.count, Math.max(4, Math.floor((root.roomForResults - 8) / Math.max(1, _rowH)))) * _rowH + 8
        visible: root.searching && _results.count > 0
        radius: Theme.radiusCard
        color: Theme.menuCard
        OutlineBorder { radius: parent.radius; outlineColor: Theme.menuCardBorder; z: 2 }
        // inset by the gap between card and row radius so each hover pill sits concentric in the card
        ShellListView {
            id: _results
            x: 4; y: 4
            width: Math.max(0, parent.width - 8)
            height: Math.max(0, parent.height - 8)
            model: root.results
            interactive: contentHeight > height
            // follows interactive by default, which would leave a short list without arrow keys
            keyNavigationEnabled: true
            delegate: ControlRow {
                required property var modelData
                required property int index
                Keys.onUpPressed: event => {
                    event.accepted = index === 0
                    if (event.accepted && root.docked) root.focusSearch()
                    else if (event.accepted) _input.forceActiveFocus(Qt.BacktabFocusReason)
                }
                width: _results.width
                topRadius: Theme.radiusInline
                bottomRadius: Theme.radiusInline
                cardInset: 0
                glyph: modelData.glyph
                // the setting looked for leads, the page it is on follows, and what it stands at now is where the page
                // has its control. A row folded away behind its switch has nothing to say yet
                title: modelData.keyLabel.length > 0 ? modelData.keyLabel : modelData.label
                status: modelData.keyLabel.length > 0 ? modelData.label : modelData.description
                valueText: modelData.go.length > 0 ? "Open" : modelData.key.length === 0
                    || ShellSettings.keyFolded(modelData.section, modelData.key) ? "" : SettingValues.text(modelData.key)
                valueIsAction: modelData.go.length > 0
                compact: root.docked
                ample: root.docked
                enabled: root._canSearch
                onActivated: root.choose(index, _results.activeFocus)
            }
        }
        ListEdgeLines { x: 14; y: _results.y; width: Math.max(0, parent.width - 28); height: _results.height; list: _results }
    }
}
