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
    readonly property bool _typed: root.query.trim().length > 0
    // the search asked for from elsewhere, and nothing typed yet: what it can do stands in for results
    readonly property bool offering: MenuState.searchOffers && !root._typed
    // not through `offering`, which is a step behind as the last letter goes
    readonly property bool searching: root.expanded && (root._typed || MenuState.searchOffers)
    readonly property bool _canSearch: root.shown && root.enabled && root.visible
    // every setting that matches, each page's best first and its others under it, and what is not a setting but is
    // looked for here. That one leads when the search began in the menu, or when it is asked for by name and no setting is
    readonly property var results: {
        const rows = []
        if (!root.searching) return rows
        const place = place => ({ section: "", glyph: place.glyph, label: place.label,
            description: place.where ?? "", key: "", keyLabel: "", place: "", go: place.go, act: place.act ?? "Open", does: place.does ?? "" })
        if (root.offering) return MenuState.offeredPlaces().map(place)
        for (const page of MenuState.searchSettings(root.query))
            for (const hit of [page].concat(page.more ?? []))
                rows.push({ section: page.section, glyph: page.glyph, label: page.label, description: page.description,
                    key: hit.key, keyLabel: hit.keyLabel, place: hit.place ?? "", go: "" })
        const places = MenuState.searchPlaces(root.query)
        const titled = row => MenuState.searchNames(row, root.query)
        const lead = MenuState.searchFromMenu ? places.some(place => place.meant) || !rows.some(titled)
            : places.some(place => place.named) && !(rows.length > 0 && titled(rows[0]))
        const elsewhere = places.map(place)
        const found = lead ? elsewhere.concat(rows) : rows.concat(elsewhere)
        const binds = root._shortcuts(found.length > 0 ? 3 : 8)
        // "move window" is what a shortcut is called, and only words that a page has somewhere
        const called = binds.length > 0 && found.length > 0 && found[0].go.length === 0 && /\S\s+\S/.test(root.query)
            && !MenuState.searchNames(found[0], root.query)
        return called ? binds.concat(found) : found.concat(binds)
    }
    // the compositor's shortcuts for the words typed, so "close window" answers with its keys; the page has them all
    function _shortcuts(most: int): var {
        const binds = Keybinds.search(root.query)
        const row = (label, description, keys) => ({ section: "keybinds", glyph: "󰌌", label: label, description: description,
            key: "", keyLabel: "", place: "", go: "", binds: true, keys: keys })
        const rows = binds.slice(0, most).map(bind => row(bind.action, "Keyboard shortcut", bind.keys))
        return binds.length <= most ? rows : rows.concat([row("More shortcuts", (binds.length - most) + " more for “" + root.query.trim() + "”", "")])
    }
    // the result last opened, which the next look at the same words starts from
    property int _opened: 0
    // how tall the page can let the list be; four rows without a page around it
    property real roomForResults: 0
    readonly property int fieldHeight: Metrics.rowHeightFor(36)
    // a quick action is switched where it stands, so its row says what it stands at
    function _switches(row): bool { return row.go.startsWith("toggle:") }
    function _isOn(row): bool { return QuickActionsState.stateOf(row.go.slice(7)) === "on" }
    readonly property bool _done: root.results.length > 0 && root._switches(root.results[0])
        && MenuState.asksFor(root.query) === (root._isOn(root.results[0]) ? "on" : "off")
    readonly property string resultSummary: root._done ? root.results[0].label + " is " + MenuState.asksFor(root.query) + " already"
        : root.offering ? "Type a setting, a place or something to do"
        : root.results.length === 0 ? "No matching settings. Try a feature name."
        : root._switches(root.results[0]) ? "Enter turns " + root.results[0].label + (root._isOn(root.results[0]) ? " off" : " on")
        : root.results[0].does ? "Enter " + root.results[0].does
        : root.results.every(row => row.binds === true) ? "On your keyboard already · Enter opens Keybinds"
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
    // letters typed with no field focused start a query, or go on with the one whose results are up
    function _takeTyped(): void {
        const typed = MenuState.settingsTyped
        if (!root._canSearch || typed.length === 0) return
        MenuState.settingsTyped = ""
        MenuState.settingsFieldRequested(root.expanded ? root.query + typed : typed)
    }
    // the results again, or what it can do
    function _return(): void {
        if (root._canSearch && (root._typed || root.offering)) root._expand()
    }
    function _catchUp(): void {
        root._takeTyped()
        if (root.offering) root._return()
    }
    on_CanSearchChanged: root._catchUp()
    Component.onCompleted: root._catchUp()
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
        if (root._switches(row)) {
            MenuState.openPlace(row.go)
            return
        }
        const key = row.key || ""
        root._leaveResults()
        root._opened = index
        if (row.binds) Keybinds.wanted = root.query.trim()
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
        // Enter in an empty field switches nothing
        if (root._canSearch && root._typed && !root._done && root.results.length > 0) root.choose(0, true)
    }
    readonly property bool _over: !(root.shown && root.enabled) && !MenuState.settingsDrawn
    on_OverChanged: if (root._over) root.closeSearch()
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
        if (root.query.trim().length > 0) Keybinds.loadOnce()
        if (root.query.trim().length > 0 && root._canSearch) root._expand()
    }
    Connections {
        target: MenuState
        function onSettingsSectionRequested() { root._leaveResults() }
        function onSettingsTypedChanged() { root._takeTyped() }
        function onSettingsQueryChanged() {
            if (root.query === MenuState.settingsQuery) return
            root.query = MenuState.settingsQuery
            if (!root._typed && !MenuState.searchOffers) root.expanded = false
        }
        function onSettingsResultsRequested(open) {
            if (open) root.submit()
            else root._focusResult(Math.min(root._opened, _results.count - 1))
        }
        function onSettingsResultsReturned() { root._return() }
    }

    // with the field elsewhere the page needs a heading of its own, on the lines a page's name and description have
    Column {
        visible: root.searching
        x: Metrics.amplePad
        width: root.width - 2 * x
        bottomPadding: 8
        spacing: 2

        ShellText {
            width: parent.width
            height: Metrics.rowHeightFor(32)
            verticalAlignment: Text.AlignVCenter
            text: root.offering ? "Search" : "Results for “" + root.query.trim() + "”"
            elide: Text.ElideRight
            color: Theme.text
            font.pixelSize: Settings.fontSize + 12
            font.weight: Font.DemiBold
        }
        ShellText {
            width: parent.width
            text: root.resultSummary
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontSize + 1
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }
    }

    Item {
        width: parent.width
        // whole rows as drawn: a result's caption line grows with the type, which the 48px grid step does not count
        readonly property real _rowH: _results.count > 0 ? _results.contentHeight / _results.count : 0
        height: Math.min(_results.count, Math.max(4, Math.floor(root.roomForResults / Math.max(1, _rowH)))) * _rowH
        visible: root.searching && _results.count > 0
        ShellListView {
            id: _results
            anchors.fill: parent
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
                topRadius: Theme.radiusCard
                bottomRadius: Theme.radiusCard
                cardInset: 0
                glyph: modelData.glyph
                // the setting looked for leads, the page it is on follows, and what it stands at now is where the page
                // has its control. A row folded away behind its switch has nothing to say yet
                title: modelData.keyLabel.length > 0 ? modelData.keyLabel : modelData.label
                // a night light that could not start says why
                status: modelData.go === "toggle:nightLight" ? NightLight.statusText
                    : root._switches(modelData) ? (root._isOn(modelData) ? "On" : "Off")
                    : modelData.keyLabel.length === 0 ? modelData.description
                    : modelData.label + (modelData.place.length > 0 ? " › " + modelData.place : "")
                valueText: root._switches(modelData) ? (root._isOn(modelData) ? "Turn off" : "Turn on")
                    : modelData.binds ? modelData.keys
                    : modelData.go.length > 0 ? modelData.act : modelData.key.length === 0
                    || ShellSettings.keyFolded(modelData.section, modelData.key) ? "" : SettingValues.text(modelData.key)
                valueIsAction: modelData.go.length > 0
                compact: true
                enabled: root._canSearch
                onActivated: root.choose(index, _results.activeFocus)
            }
        }
        ListEdgeLines { x: Metrics.amplePad; width: Math.max(0, parent.width - 2 * x); height: parent.height; list: _results }
    }
}
