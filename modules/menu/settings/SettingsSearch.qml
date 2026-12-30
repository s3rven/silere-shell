pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Column {
    id: root

    property bool shown: true
    property bool expanded: false
    property string query: ""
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
    readonly property string resultSummary: root.results.length === 0 ? "No matching settings"
        : root.results.every(row => row.go.length > 0) ? "Not a setting, but it is here · Enter to open"
        : root.results.length === 1 ? "1 result · Enter to open"
        : root.results.length + " results · Enter opens " + (root.results[0].keyLabel || root.results[0].label)
            + (_results.interactive ? " · Scroll for more" : "")
    signal expanding()
    signal sectionChosen(string section, string key, bool keyed)

    width: parent ? parent.width : 0
    spacing: root.searching ? 8 : 0

    function focusSearch(): void {
        if (root._canSearch) MenuState.settingsFieldRequested("")
    }
    // a letter typed with no field focused starts the query
    function typeAhead(text: string): void {
        if (root._canSearch) MenuState.settingsFieldRequested(text)
    }
    function _expand(): void {
        if (root.expanded) return
        root.expanding()
        // before the page gives way, so its place is not lost to the shorter list
        MenuState.settingsSearching = true
        root.expanded = true
    }
    function closeSearch(): void {
        root.expanded = false
        root.query = ""
    }
    // off the results to a page. The words stay in a field that stays in view, so there is a way back to them
    function _leaveResults(): void {
        root.expanded = false
    }
    function dismissInline(): bool {
        if (!root.expanded) return false
        root.closeSearch()
        if (root._canSearch) root.focusSearch()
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
    onSearchingChanged: {
        if (!root.searching) MenuState.settingsSearching = false
        if (root.searching && root._opened > 0) Qt.callLater(root._showOpened)
    }
    function _showOpened(): void {
        if (root._opened < _results.count) _results.positionViewAtIndex(root._opened, ListView.Center)
    }
    onQueryChanged: {
        root._opened = 0
        _results.cancelFlick()
        MenuState.settingsQuery = root.query
        if (root.query.trim().length > 0 && root._canSearch) root._expand()
    }
    Connections {
        target: MenuState
        function onSettingsSectionRequested() { root._leaveResults() }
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

    // with the field elsewhere the page needs a heading of its own, on the line its title had
    ShellText {
        visible: root.searching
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
        x: 4
        width: parent.width - x
        text: root.resultSummary
        color: Theme.menuTextDetail
        font.pixelSize: Settings.fontSize + 1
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
            font.pixelSize: Settings.fontSize + 1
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
                    if (event.accepted) root.focusSearch()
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
                compact: true
                ample: true
                enabled: root._canSearch
                onActivated: root.choose(index, _results.activeFocus)
            }
        }
        ListEdgeLines { x: 14; y: _results.y; width: Math.max(0, parent.width - 28); height: _results.height; list: _results }
    }
}
