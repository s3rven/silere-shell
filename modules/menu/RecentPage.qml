pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../config"
import "../../services"
import "../common"
import "controls"

PageShell {
    id: root

    property int viewportHeight: root._pageLoader?.viewportHeight ?? 0
    // the page padding beside the list; the thumb rides there, clear of the cards
    property int thumbOutset: root._pageLoader?.thumbOutset ?? 0

    implicitHeight: viewportHeight
    // grouped runs, day sections and expanded rows all change a row's height, so only the laid-out list knows
    readonly property real _fullListHeight: _searchBox.y + _searchBox.height + 8
        + (root.rowCount > 0 ? _historyList.contentHeight : 0) + 10
    // a filter or search holds the height it opened with, or every keystroke would resize the panel
    readonly property bool _narrowed: root._appliedFilter.length > 0 || root.searching || root._swapping
    property real _heldHeight: 0
    readonly property real wantedHeight: _narrowed && _heldHeight > 0 ? _heldHeight : _fullListHeight
    on_FullListHeightChanged: if (!_narrowed) _heldHeight = _fullListHeight
    // rows that came or went under a filter relaid out the list while it was narrowed
    on_NarrowedChanged: if (!_narrowed) _heldHeight = _fullListHeight
    // rows land a frame before the list lays them out; the menu holds its height until then
    readonly property bool contentReady: _filtered.active && (root.rowCount === 0
        || (_historyList.count === root.rowCount && _historyList.contentHeight > 0))
    revealReady: contentReady
    onPageShown: {
        root._touchNow()
        Compositor.syncTitles()
    }

    readonly property string filter: MenuState.recentFilter
    // the app a rule applies to: the rail's pick, or the only app in history, which gets no rail to pick from
    readonly property string _ruleApp: filter.length > 0 ? filter
        : Notifications.historyApps.length === 1 ? Notifications.historyApps[0].appName : ""
    readonly property int rowCount: _filtered.count
    readonly property int newCount: {
        void _filtered.count
        return Notifications.newRows.length > 0 ? _filtered.snapshot().filter(e => Notifications.isNew(e)).length : 0
    }
    readonly property bool hasHistory: Notifications.historyCount > 0
    property alias searchText: _searchInput.text
    readonly property bool searching: searchText.trim().length > 0
    readonly property bool _showAppsButton: (root._pageLoader?.compactNavigation ?? false)
        && Notifications.historyApps.length > 1
    signal appsRequested()

    // the windows an entry can lead to
    property var windows: Compositor.toplevels
    // where an entry leads: the window it came from, else its app's; with none open, the command that starts the app
    function sourceOf(entry): var {
        // a shot or a recording Silere saved leads to the file, as its card did
        const saved = Capture.savedFile(entry)
        if (saved.length > 0) return { command: ["xdg-open", saved], file: true }
        const c = (entry.sessionCurrent ? NotificationSources.windowOf(entry.id, root.windows) : null)
            ?? WindowActions.likelySource({ appName: entry.appName, desktopEntry: entry.desktopEntry,
                summary: entry.summary }, root.windows)
        if (c) return { window: c }
        // closed to the tray: a second start is how such an app is asked for its window
        const app = DesktopEntries.byId(String(entry.desktopEntry || "").replace(/\.desktop$/i, ""))
        return app && !app.runInTerminal && app.command.length > 0 ? { command: app.command } : null
    }
    // the last entry was deleted from the keyboard and nothing on the page can take the keys
    signal railFocusRequested()

    function focusAppsButton(): void {
        if (_appsButton.visible && _appsButton.enabled) _appsButton.forceActiveFocus(Qt.TabFocusReason)
        else if (_searchBox.visible && _searchBox.enabled) _searchInput.forceActiveFocus(Qt.TabFocusReason)
    }

    // letters typed on the page go on with what is searched for
    function typeAhead(text: string): void {
        if (!_searchBox.visible || !_searchBox.enabled) return
        _searchInput.forceActiveFocus(Qt.TabFocusReason)
        _searchInput.insert(_searchInput.length, text)
    }

    onHasHistoryChanged: if (!hasHistory) root.searchText = ""

    Shortcut {
        sequence: "Ctrl+F"
        context: Qt.ApplicationShortcut
        enabled: root.active && MenuState.open && _searchBox.enabled
        onActivated: {
            _searchInput.forceActiveFocus()
            _searchInput.selectAll()
        }
    }

    // a keystroke reconciles many rows at once, and per-row transitions interrupted by the next one leave removed rows drawn over the new ones
    property bool _querying: false
    Timer { id: _queryHold; interval: 180; onTriggered: root._querying = false }

    onSearchTextChanged: {
        _focusRestore.stop()
        root._querying = true
        _queryHold.restart()
        _clearButton.disarm()
        _historyList.positionViewAtBeginning()
    }

    function dismissInline(): bool {
        if (root.searchText.length === 0) return false
        root.searchText = ""
        return true
    }

    function _focusRow(index: int): bool {
        if (!root.active || !root.enabled || !root.visible || !MenuState.open || root._clearing || root._swapping
                || index < 0 || index >= root.rowCount) return false
        _historyList.cancelFlick()
        _historyList.currentIndex = index
        _historyList.positionViewAtIndex(index, ListView.Contain)
        _historyList.forceLayout()
        const row = _historyList.itemAtIndex(index)
        if (row) row.focusCard()
        return row !== null
    }

    function _removeEntry(entry, index: int, restoreFocus: bool): void {
        Notifications.removeFromHistory(entry)
        if (restoreFocus) {
            _focusRestore.index = index
            _focusRestore.restart()
        }
    }

    // the page owns this handoff, so removing a delegate cannot cancel its successor's focus
    Timer {
        id: _focusRestore
        property int index: 0
        interval: 0
        onTriggered: {
            if (!root.active || !root.enabled || !root.visible || !MenuState.open) return
            if (root.rowCount > 0 && root._focusRow(Math.min(index, root.rowCount - 1))) return
            if (root.hasHistory) _searchInput.forceActiveFocus(Qt.TabFocusReason)
            else root.railFocusRequested()
        }
    }

    onFilterChanged: {
        _focusRestore.stop()
        _clearButton.disarm()
        // the clear fade already owns the list opacity; ride it rather than starting a second one
        if (root._clearing || ShellSettings.reduceMotion) {
            root._appliedFilter = root.filter
            _historyList.positionViewAtBeginning()
            return
        }
        root._swapping = true
        _filterSwapAnimation.restart()
    }

    // a reassigned list model resets the view, so the rail filters through a mirror that
    // is reconciled row by row and leaves an untouched row's delegate alone
    FilteredHistory {
        id: _filtered
        source: Notifications.historyModel
        revision: Notifications.historyRevision
        filter: root._appliedFilter
        query: root.searchText
        active: root.active && MenuState.open
        // asking again keeps the confirmation tied to the rows it was shown for
        onReconciled: if (_clearButton.armed) _clearButton.disarm()
    }

    property bool _clearing: false
    // the row folding away after a removal, which takes up its neighbour's header change (see _carry)
    property var _foldingRow: null
    property var _clearEntries: []
    // a row scrolled past the cache buffer is destroyed, so expansion has to live on the page
    property var _openRows: ({})
    // a filter change replaces every row at once, so the reconcile waits out a fade
    property bool _swapping: false
    property string _appliedFilter: ""
    property int _timeTick: 0
    property real _nowMs: 0
    property real _todayStartMs: 0

    function rowKey(e): string {
        return e ? String(e.id) + "\u0001" + String(e.time) : ""
    }

    function setRowOpen(key: string, open: bool): void {
        if (key.length === 0) return
        if (open) root._openRows[key] = true
        else delete root._openRows[key]
    }

    function _touchNow(): void {
        const nowMs = Date.now()
        const now = new Date(nowMs)
        root._nowMs = nowMs
        root._todayStartMs = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        root._timeTick++
    }

    Component.onCompleted: {
        root._appliedFilter = root.filter
        root._touchNow()
    }

    Connections {
        target: ShellSettings
        function onClock12hChanged() { root._touchNow() }
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.active && MenuState.open && root.rowCount > 0 && !Idle.isIdle
        // back from idle, "3m" may be an hour old
        onRunningChanged: if (running) root._touchNow()
        onTriggered: root._touchNow()
    }

    onPageHidden: {
        _focusRestore.stop()
        _clearButton.disarm()
        _searchInput.focus = false
        root.searchText = ""
    }

    function formatTime(ms): string {
        const nowMs = root._nowMs > 0 ? root._nowMs : Date.now()
        const value = Number(ms || nowMs)
        const diff = Math.max(0, nowMs - value)
        if (diff < 60000)   return "now"
        if (diff < 3600000) return Math.floor(diff / 60000) + "m"

        const d = new Date(value)
        const today = root._todayStartMs > 0 ? root._todayStartMs : nowMs
        const day = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
        // whole days, not milliseconds: a DST day is 23 or 25 hours long, and the raw gap then lands one bucket early — two sections both headed Yesterday
        const days = Math.round((today - day) / 86400000)
        if (days <= 0 && diff < 86400000) return Math.floor(diff / 3600000) + "h"
        // the section header already carries the day, so an older entry only owes a clock, written as the bar's
        return DateTime.clockText(d)
    }

    function sectionLabel(ms): string {
        const nowMs = root._nowMs > 0 ? root._nowMs : Date.now()
        const value = Number(ms || nowMs)
        const d = new Date(value)
        const today = root._todayStartMs > 0 ? root._todayStartMs : nowMs
        const day = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
        const days = Math.round((today - day) / 86400000)
        if (days <= 0) return "Today"
        if (days === 1) return "Yesterday"
        if (days < 7) return DateTime.formatDate(d, "dddd")
        return DateTime.formatDate(d, DateTime.fullDateShortFormat)
    }

    function clearAll(): void {
        if (_clearing || _swapping || root.rowCount === 0) return
        const entries = _filtered.snapshot()
        if (ShellSettings.reduceMotion) {
            Notifications.clearHistoryEntries(entries)
            root._openRows = ({})
            return
        }
        _clearEntries = entries
        // unfiltered, this empties the history, and the search row goes with it
        _clearTakesSearch = !root.searching && root.filter.length === 0
        _clearing = true
        _clearAllAnimation.restart()
    }
    property bool _clearTakesSearch: false

    // the search row and the empty state change with the last rows: they vanished and appeared the frame the list ended its fade
    SequentialAnimation {
        id: _clearAllAnimation
        ParallelAnimation {
            NumberAnimation {
                target: _historyList
                property: "opacity"
                to: 0
                duration: Motion.fast
                easing.type: Easing.InCubic
            }
            NumberAnimation {
                target: _searchBox
                property: "opacity"
                to: root._clearTakesSearch ? 0 : 1
                duration: Motion.fast
                easing.type: Easing.InCubic
            }
        }
        ScriptAction {
            script: {
                Notifications.clearHistoryEntries(root._clearEntries)
                root._clearEntries = []
                root._openRows = ({})
                _historyList.opacity = 1
                _searchBox.opacity = 1
                if (root.rowCount === 0) _emptyState.opacity = 0
                root._clearing = false
            }
        }
        NumberAnimation {
            target: _emptyState
            property: "opacity"
            to: 1
            duration: Motion.normal
            easing.type: Easing.OutCubic
        }
        onStopped: _emptyState.opacity = 1
    }

    SequentialAnimation {
        id: _filterSwapAnimation
        NumberAnimation {
            target: _historyList
            property: "opacity"
            to: 0
            duration: Motion.fast
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                root._appliedFilter = root.filter
                _historyList.positionViewAtBeginning()
            }
        }
        NumberAnimation {
            target: _historyList
            property: "opacity"
            to: 1
            duration: Motion.fast
            easing.type: Easing.OutCubic
        }
        ScriptAction { script: root._swapping = false }
    }

    Item {
        width: parent.width
        height: root.viewportHeight

        Item {
            id: _header
            width: parent.width
            readonly property int lineHeight: Metrics.rowHeightFor(32)
            height: lineHeight

            ShellText {
                id: _headerTitle
                y: (_header.lineHeight - height) / 2
                width: Math.max(1, Math.min(implicitWidth,
                    (_clearButton.revealed ? _clearButton.x - 10 : _header.width)
                    - (root.rowCount > 0 ? _countChip.width + 9 : 0)))
                text: root._ruleApp.length > 0 ? Notifications.appLabel(root._ruleApp) : "Notifications"
                color: Theme.text
                font.pixelSize: Settings.fontSize + 6
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Rectangle {
                id: _countChip
                anchors.left: _headerTitle.right
                anchors.leftMargin: 9
                anchors.verticalCenter: _headerTitle.verticalCenter
                visible: root.rowCount > 0
                width:  Math.max(height, _countTxt.implicitWidth + 12)
                height: Math.max(20, Settings.fontLabel + 8)
                radius: height / 2
                antialiasing: true
                color: Theme.withAlpha(Theme.subtext, 0.12)

                ShellText {
                    id: _countTxt
                    anchors.centerIn: parent
                    anchors.alignWhenCentered: false
                    text: String(root.rowCount)
                    color: Theme.withAlpha(Theme.text, 0.82)
                    font.pixelSize: Settings.fontLabel
                    font.weight: Font.DemiBold
                }
            }

            ConfirmButton {
                id: _clearButton
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: (_header.lineHeight - height) / 2
                shown: root.rowCount > 0
                glyph: "󰆴"
                label: root.searching ? "Clear matches"
                    : root.filter.length > 0 ? "Clear app" : "Clear all"
                property int _clearCount: 0
                armedLabel: "Clear " + _clearCount + "?"
                busy:  root._clearing || root._swapping
                onArmedChanged: if (armed) _clearCount = root.rowCount
                onConfirmed: root.clearAll()
            }
        }

        CollapsibleSection {
            id: _silenceNote
            readonly property string reason: Notifications.dnd ? "Do Not Disturb"
                : Notifications.effectiveDnd ? "Quiet hours"
                : Notifications.fullscreenSilenced ? "Fullscreen"
                : Notifications.callSilenced ? "In a call"
                : Notifications.presentationMode ? "Presentation Mode"
                : Notifications.screenShareSilenced ? "Sharing screen" : ""
            // the text stays put while the band folds away
            property string _shown: reason
            onReasonChanged: if (reason.length > 0) _shown = reason
            readonly property bool endable: _shown === "Do Not Disturb" || _shown === "Presentation Mode" || _shown === "Quiet hours"
            anchors.top: _header.bottom
            expanded: reason.length > 0

            // quiet hours pause until they end, as Quick actions does; the schedule itself stays
            function end(): void {
                if (Notifications.dnd) Notifications.setDnd(false, 0)
                else if (_shown === "Quiet hours" && Notifications.effectiveDnd) Notifications.toggleQuietHoursPause()
                else if (Notifications.presentationMode) Notifications.presentationMode = false
            }

            Item {
                width: parent.width
                height: _silenceBand.height + 8

                Rectangle {
                    id: _silenceBand
                    y: 8
                    width: parent.width
                    height: Metrics.snap4Up(Math.max(Metrics.rowHeightFor(32), _silenceEnd.height) + 8)
                    radius: Theme.radiusControl
                    antialiasing: true
                    color: Theme.withAlpha(Theme.accent, 0.08)

                    OutlineBorder {
                        radius: _silenceBand.radius
                        outlineColor: Theme.withAlpha(Theme.accent, 0.24)
                    }

                    ShellText {
                        id: _silenceGlyph
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰂛"
                        color: Theme.accentInk
                        font.pixelSize: Settings.fontSize + 2
                    }

                    ShellText {
                        id: _silenceLabel
                        anchors.left: _silenceGlyph.right
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(0, _silenceEnd.x - x - 8))
                        text: _silenceNote._shown
                        elide: Text.ElideRight
                        color: Theme.withAlpha(Theme.text, 0.88)
                        font.pixelSize: Settings.fontSize + 1
                    }

                    ShellText {
                        anchors.left: _silenceLabel.right
                        anchors.leftMargin: 8
                        anchors.right: _silenceEnd.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: Notifications.dnd && Notifications.dndUntil > 0 ? Notifications.dndUntilText
                            : _silenceNote._shown === "Quiet hours" ? "Until " + DateTime.hourText(ShellSettings.dndTo)
                            : "Popups held"
                        elide: Text.ElideRight
                        color: Theme.menuTextDetail
                        font.pixelSize: Settings.fontSize
                    }

                    ActionButton {
                        id: _silenceEnd
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        visible: _silenceNote.endable
                        width: _silenceNote.endable ? implicitWidth : 0
                        radius: Theme.radiusControl
                        labelSize: Settings.fontSize + 1
                        label: _silenceNote._shown === "Quiet hours" ? "Pause" : "Turn off"
                        accessibleName: (_silenceNote._shown === "Quiet hours" ? "Pause " : "Turn off ") + _silenceNote._shown
                        onTriggered: _silenceNote.end()
                    }
                }
            }
        }

        // how this app's popups behave; held while it folds, so the chips do not flip to the next page's app
        CollapsibleSection {
            id: _ruleNote
            property string _app: ""
            readonly property string _rule: ShellSettings.notifAppRule(_ruleNote._app)
            readonly property string _picked: root._ruleApp
            on_PickedChanged: if (_picked.length > 0) _app = _picked
            anchors.top: _silenceNote.bottom
            expanded: root._ruleApp.length > 0

            Item {
                width: parent.width
                height: _ruleCard.height + 8

                SettingsCard {
                    id: _ruleCard
                    y: 8
                    wells: true
                    ChoiceChipRow {
                        glyph: _ruleNote._rule === "muted" ? "󰪑" : _ruleNote._rule === "always" ? "󰂞" : "󰂜"
                        label: "Popups"
                        currentValue: _ruleNote._rule
                        model: [
                            { value: "",       label: "Normal" },
                            { value: "always", label: "Always" },
                            { value: "muted",  label: "Muted" }
                        ]
                        onChosen: rule => ShellSettings.setNotifAppRule(_ruleNote._app, rule)
                    }
                    HintText {
                        visible: _ruleNote._rule.length > 0
                        text: _ruleNote._rule === "muted" ? "Straight to history, without a popup."
                            : "Shown through Do Not Disturb, quiet hours, fullscreen and calls."
                    }
                }
            }
        }

        Rectangle {
            id: _searchBox
            width: Math.max(1, parent.width - (root._showAppsButton ? _appsButton.width + 8 : 0))
            anchors.top: _ruleNote.bottom
            anchors.topMargin: root.hasHistory ? 8 : 0
            visible: root.hasHistory
            height: root.hasHistory ? Metrics.rowHeightFor(36) : 0
            // the controls' corners, as settings search settles on, so Roundness reaches it with the cards below
            radius: Math.min(Theme.radiusControl, height / 2)
            antialiasing: true
            color: Theme.menuControl
            enabled: visible && !root._clearing

            OutlineBorder {
                radius: _searchBox.radius
                outlineColor: _searchInput.activeFocus
                    ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha)
                    : Theme.menuControlLine
                ColorFade on outlineColor { gate: root.active && MenuState.open }
            }

            ShellText {
                x: (_searchBox.height - implicitWidth) / 2
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍉"
                color: _searchInput.activeFocus ? Theme.accentInk : Theme.menuTextDetail
                font.pixelSize: Settings.fontSize + 2
                ColorFade on color { gate: root.active && MenuState.open }
            }

            ShellTextInput {
                id: _searchInput
                anchors.left: parent.left
                anchors.leftMargin: _searchBox.height - 2
                anchors.right: _resetSearch.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: Settings.fontSize + 1
                maximumLength: 256
                inputMethodHints: Qt.ImhNoAutoUppercase
                Accessible.name: "Search notifications"
                Accessible.description: "Enter or Down reads the results"
                revealTarget: _searchBox
                onAccepted: root._focusRow(0)
                Keys.onDownPressed: event => { event.accepted = root._focusRow(0) }

                placeholder: root.filter.length > 0 ? "Search this app" : "Search notifications"
            }

            IconButton {
                id: _resetSearch
                anchors.right: parent.right
                anchors.rightMargin: (_searchBox.height - buttonSize) / 2
                anchors.verticalCenter: parent.verticalCenter
                visible: root.searchText.length > 0
                buttonSize: Metrics.rowHeightFor(28)
                glyph: "󰅖"
                accessibleName: "Clear search"
                onTriggered: {
                    root.searchText = ""
                    _searchInput.forceActiveFocus()
                }
            }
        }

        ActionButton {
            id: _appsButton
            anchors.right: parent.right
            anchors.top: _searchBox.top
            height: _searchBox.height
            visible: root._showAppsButton
            radius: _searchBox.radius
            labelSize: Settings.fontSize + 1
            glyph: "󰀻"
            label: parent.width >= 224 ? "Apps" : ""
            accessibleName: "Filter history by app"
            onTriggered: {
                _clearButton.disarm()
                _historyList.cancelFlick()
                root.appsRequested()
            }
        }

        Item {
            id: _emptyState
            width: parent.width
            anchors.top: _searchBox.bottom
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            visible: root.rowCount === 0

            Column {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - 24)
                spacing: 7

                Rectangle {
                    id: _emptyDisc
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48
                    height: 48
                    radius: 24
                    // the empty state centres in whatever height the panel has
                    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                    transform: PixelSnap { item: _emptyDisc; dpr: _emptyDisc._dpr }
                    antialiasing: true
                    color: Theme.withAlpha(Theme.subtext, 0.07)

                    OutlineBorder {
                        radius: 24
                        outlineColor: Theme.menuCardBorder
                    }

                    ShellText {
                        anchors.centerIn: parent
                        text: "󱇦"
                        color: Theme.withAlpha(Theme.subtext, 0.34)
                        font.pixelSize: 24
                    }
                }

                Item { width: 1; height: 2 }

                ShellText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    // a popup joins history when it closes, so with one on screen the list is not all there is
                    text: root.searching ? (root.filter.length > 0 ? "No matches in this app" : "No matches")
                        : root.filter.length === 0 && Notifications.activeCount > 0 ? "Nothing earlier"
                        : "All caught up"
                    color: Theme.withAlpha(Theme.text, 0.78)
                    font.pixelSize: Settings.fontSize + 2
                    font.weight: Font.Medium
                }

                ShellText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    visible: !root.searching || root.filter.length === 0
                    text: root.searching ? "Try different search terms"
                        : root.filter.length > 0 ? "No notifications from this app"
                        : Notifications.activeCount === 1 ? "The one still open moves here when it closes"
                        : Notifications.activeCount > 1 ? "The " + Notifications.activeCount + " still open move here when they close"
                        : NotifWatch.conflict.length > 0 ? NotifWatch.conflict + " receives notifications instead; silere doctor shows how to stop it"
                        : "New notifications will appear here"
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                }

                ActionButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.hasHistory && (root.searching || root.filter.length > 0)
                    radius: Theme.radiusControl
                    labelSize: Settings.fontSize + 1
                    label: root.filter.length === 0 ? "Clear search"
                        : root.searching ? "Search all apps" : "Show all notifications"
                    onTriggered: {
                        if (root.filter.length > 0) MenuState.setRecentFilter("")
                        else root.searchText = ""
                        _searchInput.forceActiveFocus()
                    }
                }
            }
        }

        ShellListView {
            id: _historyList
            anchors.top: _searchBox.bottom
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            width: parent.width
            // runs of one app close up and days pull apart, so every gap is carried by the delegate
            visible: root.rowCount > 0
            cacheBuffer: 240
            // no reuseItems: a pooled row stays painted after a search removes it
            model: _filtered.model

            // rows grow and shrink in place instead of view transitions: a displaced row slides to a position measured before its neighbours' headers changed, and lands on top of them

            delegate: Item {
                    id: _entry
                    // a ListModel delegate gets roles, not modelData; alias so the rest of the entry reads the same
                    required property var model
                    required property int index
                    readonly property var modelData: model
                    readonly property bool _canInteract: root.active && root.enabled && root.visible
                        && MenuState.open && _entry.enabled && _entry.visible
                        && !root._clearing && !root._swapping && !_entry._removing

                    readonly property bool _critical: Number(modelData.urgency) === 2
                    readonly property bool _showSection: modelData.showSection === true
                    // a run of one app or site shares one card and carries its name once
                    readonly property bool _showHeader: modelData.groupStart === true
                    readonly property bool _groupEnd: modelData.groupEnd === true

                    readonly property string _appIconSource: {
                        void Notifications.entriesTick
                        return _entry._showHeader ? Notifications.appIconSource(
                            modelData.appIcon, modelData.desktopEntry, modelData.appName) : ""
                    }
                    readonly property string _appIconFallback: {
                        void Notifications.entriesTick
                        return _entry._showHeader ? Notifications.entryIconSource(
                            modelData.desktopEntry, modelData.appName) : ""
                    }

                    readonly property int _topPad: 12
                    readonly property int _sidePad: 16
                    // layout reads what the row holds, never effective visibility: the page goes invisible as its fade
                    // ends, and every row relaid itself out then and again on the first frame back (once in a binding loop)
                    readonly property bool _hasBody: _body.text.trim().length > 0
                    readonly property string _title: Notifications.shownSummary(
                        _entry.modelData.summary, _entry.modelData.body, _entry.modelData.appName)
                    function copyText(): string {
                        return [_entry._title, _entry.modelData.body].map(t => String(t || "").trim())
                            .filter(t => t.length > 0).join("\n")
                    }
                    // a lone line has no bottom corner clear of the remove button, so the chevron joins that line
                    readonly property bool _chevronInline: !_showHeader && !_hasBody
                    readonly property int _rightGutter: _rightSlot.width + 10
                        + (_chevronInline ? _chevron.implicitWidth + 10 : 0)
                    readonly property int _firstLineHeight: _showHeader ? _metaRow.height
                        : Math.round(_summary.contentHeight / Math.max(1, _summary.lineCount))
                    readonly property int _sectionHeight: _showSection ? 24 : 0
                    // a flag, not index: a row sized by its index is never released when removed
                    readonly property int _gapAbove: modelData.first === true ? 0
                        : _showSection ? 12 : _showHeader ? 8 : 0
                    readonly property real _radius: Theme.radiusControl
                    readonly property int _cardHeight: Metrics.snap4Up(
                        _entryContent.implicitHeight + 2 * _entry._topPad)
                    readonly property int _fullHeight: _gapAbove + _sectionHeight + _cardHeight
                    property bool _removing: false
                    property bool _expanded: false
                    readonly property bool _expandable: _summary.truncated || _body.truncated
                    readonly property string _rowKey: root.rowKey(modelData)

                    function _restoreExpanded(): void {
                        _entry._expanded = root._openRows[_entry._rowKey] === true
                    }

                    function _toggleExpand(): void {
                        if (!_entry._canInteract) return
                        const open = _expanded ? false : _entry._expandable
                        if (open === _expanded) return
                        _entry._resizing = true
                        _resizeSettle.restart()
                        _entry._expanded = open
                        root.setRowOpen(_entry._rowKey, open)
                    }

                    width: _historyList.width
                    height: _fullHeight * _presence + _carry * (_adding ? 1 - _presence : _presence)
                    // carrying the header it took over, the row stands in place for it: a fade would blink that header
                    opacity: _adding && _carry > 0 ? 1 : _presence
                    clip: true

                    // a neighbour's header or section lands at once when this row arrives above it or leaves from above it.
                    // The row growing in or folding away takes up that change, so the rows below glide one way and the
                    // neighbour's own text holds still: dropped at once, every row stepped up 27-44 px and slid back down
                    property real _carry: 0
                    property bool _adding: false
                    property int _formerIndex: -1
                    property real _lastFull: 0
                    // a row removed from here is named before the model changes; an arrival sits just above
                    function _carrierAbove(): var {
                        const fold = root._foldingRow
                        if (fold && fold !== _entry && fold._formerIndex === _entry.index) return fold
                        const above = _entry.index > 0 ? _historyList.itemAtIndex(_entry.index - 1) : null
                        return above && above !== _entry && above._adding ? above : null
                    }
                    on_FullHeightChanged: {
                        const grew = _fullHeight - _lastFull
                        _lastFull = _fullHeight
                        if (!_heightReady || _resizing || _adding || _removing || grew === 0) return
                        const carrier = _carrierAbove()
                        if (carrier) carrier._carry -= grew
                    }

                    // clearAll and a filter swap each fade the whole list, so per-row motion there would animate every delegate at once behind an already-invisible list
                    readonly property bool _animateRows: Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
                        && !root._clearing && !root._swapping && !root._querying
                    property real _presence: 1
                    NumberAnimation {
                        id: _presenceAnim
                        target: _entry; property: "_presence"
                        duration: Motion.normal; easing.type: Easing.OutCubic
                        onRunningChanged: {
                            if (running) return
                            _entry._adding = false
                            _entry._carry = 0
                            if (root._foldingRow === _entry) root._foldingRow = null
                            if (_entry.ListView.delayRemove) _entry.ListView.delayRemove = false
                        }
                    }
                    ListView.onAdd: {
                        if (!_entry._animateRows) return
                        _presenceAnim.stop()
                        _entry._carry = 0
                        _entry._adding = true
                        _entry._presence = 0
                        _presenceAnim.to = 1
                        _presenceAnim.start()
                    }
                    ListView.onRemove: {
                        if (!_entry._animateRows) return
                        // stop first: a stopped grow-in releases delayRemove on its way out. The carry stays: a neighbour
                        // can hand it over before the view gets here
                        _presenceAnim.stop()
                        _entry._adding = false
                        _entry._formerIndex = _entry.index
                        root._foldingRow = _entry
                        _entry.ListView.delayRemove = true
                        _presenceAnim.to = 0
                        _presenceAnim.start()
                    }

                    // text lays out a frame after the delegate completes, so an ungated behaviour animates every row as it scrolls into view
                    property bool _heightReady: false
                    Timer { id: _heightArm; interval: 0; onTriggered: _entry._heightReady = true }
                    Component.onCompleted: {
                        _entry._restoreExpanded()
                        _entry._lastFull = _entry._fullHeight
                        _heightArm.start()
                    }
                    Component.onDestruction: {
                        _heightArm.stop()
                        if (root._foldingRow === _entry) root._foldingRow = null
                    }
                    // only an expand eases: a header or section that moves with an insert or removal has to land at once
                    property bool _resizing: false
                    Timer { id: _resizeSettle; interval: Motion.normal + 40; onTriggered: _entry._resizing = false }
                    MotionBehavior on height {
                        gate: _entry._heightReady && _entry._resizing && !root._querying
                        NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
                    }

                    // asked only under the pointer: every row matching every window on each title change is not worth a cursor
                    readonly property bool _leads: _entryHover.hovered && _entry._canInteract && root.sourceOf(modelData) !== null
                    // an open one says so in a button, for the click on it folds it back
                    readonly property var _way: _entry._expanded ? root.sourceOf(modelData) : null
                    function jumpToSource(): void {
                        // which window it is can hang on their titles, and those are only read when asked for
                        if (_entry._canInteract) Compositor.syncTitles()
                        const lead = _entry._canInteract ? root.sourceOf(modelData) : null
                        if (!lead) return
                        MenuState.close()
                        if (lead.window) Compositor.focusToplevel(lead.window)
                        else Compositor.launch(lead.command)
                    }
                    // a click or Enter: more to read opens and folds back, a whole entry goes to its app as a popup card does
                    function activate(): void {
                        if (_entry._expandable || _entry._expanded) _entry._toggleExpand()
                        else _entry.jumpToSource()
                    }

                    function removeSelf(): void {
                        if (!_entry._canInteract) return
                        const restoreFocus = _card.activeFocus || _removeButton.activeFocus
                        // persist immediately. A delegate-owned delay is lost if the user changes pages before its timer fires
                        _removing = true
                        // named before the model changes: its neighbour's header flips inside the removal, ahead of onRemove
                        _entry._formerIndex = _entry.index
                        if (_entry._animateRows) root._foldingRow = _entry
                        root.setRowOpen(_entry._rowKey, false)
                        root._removeEntry(modelData, _entry.index, restoreFocus)
                    }

                    function focusCard(): void {
                        if (_entry._canInteract) _card.forceActiveFocus(Qt.TabFocusReason)
                    }

                    Item {
                        visible: _entry._showSection
                        anchors.left:  parent.left
                        anchors.right: parent.right
                        y: _entry._gapAbove
                        height: _entry._sectionHeight

                        ShellText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: { void root._timeTick; return root.sectionLabel(_entry.modelData.time)
                                + (_entry.index === 0 && root.newCount > 0 ? " · " + root.newCount + " new" : "") }
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize
                            font.weight: Font.DemiBold
                        }
                    }

                    Rectangle {
                        id: _card
                        x: 0
                        y: _entry._gapAbove + _entry._sectionHeight
                        width: parent.width
                        height: _entry._cardHeight
                        topLeftRadius: _entry._showHeader ? _entry._radius : 0
                        topRightRadius: _entry._showHeader ? _entry._radius : 0
                        bottomLeftRadius: _entry._groupEnd ? _entry._radius : 0
                        bottomRightRadius: _entry._groupEnd ? _entry._radius : 0
                        antialiasing: true
                        color: Theme.rowFill(_entryHover.hovered, _entryTap.pressed)

                        // one outline per run: each row draws its slice of the whole card's border
                        Item {
                            anchors.fill: parent
                            clip: true

                            Item {
                                readonly property real _reach: _entry._radius + 4
                                y: _entry._showHeader ? 0 : -_reach
                                width: parent.width
                                height: parent.height + (_entry._showHeader ? 0 : _reach)
                                    + (_entry._groupEnd ? 0 : _reach)

                                OutlineBorder {
                                    radius: _entry._radius
                                    outlineWidth: 1
                                    outlineColor: _entry._critical ? Theme.withAlpha(Theme.error, 0.50)
                                        : ShellSettings.highContrast ? Theme.menuCardBorder : "transparent"
                                    ColorFade on outlineColor { gate: _entry._heightReady }
                                }
                            }
                        }

                        Divider {
                            visible: !_entry._showHeader
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.leftMargin: _entry._sidePad
                            anchors.right: parent.right
                            anchors.rightMargin: _entry._sidePad
                        }

                        ColorFade on color { gate: _entry._heightReady }

                        // came while popups were held back or you were away
                        Rectangle {
                            objectName: "recent-new-dot"
                            visible: Notifications.isNew(_entry.modelData)
                            width: 5
                            height: 5
                            radius: 2.5
                            x: Math.round((_entry._sidePad - width) / 2)
                            y: _entryContent.y + _summary.y + Math.round((_summary.font.pixelSize * 1.35 - height) / 2)
                            color: Theme.accent
                        }

                        Accessible.role: Accessible.Notification
                        Accessible.name: [Notifications.isNew(_entry.modelData) ? "New" : "", _entry.modelData.appName, _entry.modelData.webOrigin, _summary.text]
                            .filter(part => part).join(": ")
                        Accessible.description: _body.text
                        Accessible.focusable: _entry._canInteract
                        Accessible.onPressAction: _entry.activate()
                        KeyboardFocus {
                            id: _cardFocus
                            interactive: _entry._canInteract
                            listNavigation: true
                            customNavigation: true
                            onActivated: _entry.activate()
                            onNavigated: direction => {
                                if (direction < 0 && _entry.index === 0)
                                    _searchInput.forceActiveFocus(Qt.BacktabFocusReason)
                                else _cardFocus.moveFocus(direction)
                            }
                        }
                        Keys.onPressed: event => {
                            // the entry as plain text: a sign-in code or an error message to paste elsewhere
                            if (event.matches(StandardKey.Copy) && _entry._canInteract) {
                                event.accepted = true
                                Quickshell.clipboardText = _entry.copyText()
                                return
                            }
                            // the ends of a long history, and a page of it at a time, as the docs promise for lists
                            const jumps = { [Qt.Key_Home]: 0, [Qt.Key_End]: root.rowCount - 1,
                                [Qt.Key_PageUp]: Math.max(0, _entry.index - 5),
                                [Qt.Key_PageDown]: Math.min(root.rowCount - 1, _entry.index + 5) }
                            if (event.key in jumps && _entry._canInteract && !(event.modifiers
                                    & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                                event.accepted = true
                                root._focusRow(jumps[event.key])
                                return
                            }
                            if (event.key !== Qt.Key_Delete) return
                            if (!_entry._canInteract || (event.modifiers
                                    & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                                event.accepted = false
                                return
                            }
                            event.accepted = true
                            if (!event.isAutoRepeat) _entry.removeSelf()
                        }

                        HoverHandler {
                            id: _entryHover
                            cursorShape: _entry._expandable || _entry._expanded || _entry._leads ? Qt.PointingHandCursor : Qt.ArrowCursor
                        }
                        TapHandler {
                            id: _entryTap
                            enabled: _entry._canInteract
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onTapped: (eventPoint, button) => {
                                const p = _rightSlot.mapFromItem(_card, eventPoint.position.x, eventPoint.position.y)
                                // the button takes its own taps, and only while it is up: hidden, it still has a place
                                if (_rightSlot.contains(p) || (_go.visible && _go.contains(_go.mapFromItem(_card, eventPoint.position)))) return
                                if (button === Qt.RightButton) _entry.removeSelf()
                                else if (button === Qt.MiddleButton) _entry.jumpToSource()
                                else _entry.activate()
                            }
                        }

                        Column {
                            id: _entryContent
                            anchors.left: parent.left
                            anchors.leftMargin: _entry._sidePad
                            anchors.right: parent.right
                            anchors.rightMargin: _entry._sidePad
                            anchors.top: parent.top
                            anchors.topMargin: _entry._topPad
                            spacing: 3

                            Row {
                                id: _metaRow
                                width: parent.width
                                height: _entry._showHeader ? Math.max(16, _appName.implicitHeight) : 0
                                visible: _entry._showHeader
                                spacing: 7

                                SenderIcon {
                                    id: _appIconSlot
                                    anchors.verticalCenter: parent.verticalCenter
                                    primary: _entry._appIconSource
                                    fallback: _entry._appIconFallback
                                    initial: SafeText.initial(String(
                                        _entry.modelData.appName || _entry.modelData.summary || "N").trim(), "N")
                                }

                                ShellText {
                                    id: _appName
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(0, parent.width - _appIconSlot.width
                                        - parent.spacing - _entry._rightGutter)
                                    text: [Notifications.appLabel(_filtered.identityOf(_entry.modelData.appName)),
                                        _entry.modelData.webOrigin].filter(part => part).join(" · ")
                                    color: _entry._critical ? Theme.error : Theme.menuTextDetail
                                    font.pixelSize: Settings.fontSize
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            ShellText {
                                id: _summary
                                width: Math.max(0, parent.width
                                    - (_entry._showHeader ? 0 : _entry._rightGutter))
                                text: _entry._title || (_entry.modelData.body || "").trim() || "Notification"
                                // a message in Hebrew or Arabic reads from the right, as in its popup
                                horizontalAlignment: SafeText.startsRightToLeft(text) ? Text.AlignRight : Text.AlignLeft
                                color: Theme.text
                                // bottom-most text owes the chevron its corner; set from the right, the summary keeps the
                                // body's gutter too, so the two share an edge
                                rightPadding: !(_entry._hasBody || _entry._chevronInline) ? 16
                                    : _entry._showHeader && _entry._hasBody && horizontalAlignment === Text.AlignRight ? 16 : 0
                                font.pixelSize: Settings.fontSize + 2
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                                // a line per stored character can never truncate the bounded title
                                maximumLineCount: _entry._expanded ? Notifications.maxSummaryChars : _entry._hasBody ? 1 : 2
                                elide: _entry._expanded ? Text.ElideNone : Text.ElideRight
                            }

                            ShellText {
                                id: _body
                                width: parent.width
                                rightPadding: 16
                                visible: _entry._hasBody
                                text: _entry._title.length > 0 ? _entry.modelData.body || "" : ""
                                horizontalAlignment: SafeText.startsRightToLeft(text) ? Text.AlignRight : Text.AlignLeft
                                color: Theme.withAlpha(Theme.text, 0.78)
                                font.pixelSize: Settings.fontSize + 1
                                wrapMode: Text.Wrap
                                maximumLineCount: _entry._expanded ? Notifications.maxBodyChars : 2
                                elide: _entry._expanded ? Text.ElideNone : Text.ElideRight
                            }

                            Item {
                                visible: _entry._way !== null
                                width: parent.width
                                height: _go.height + 6
                                ActionButton {
                                    id: _go
                                    y: 6
                                    enabled: _entry._canInteract
                                    radius: Theme.radiusControl
                                    labelSize: Settings.fontSize + 1
                                    label: _entry._way?.file ? "Open file" : _entry._way?.command ? "Open app" : "Go to window"
                                    onTriggered: _entry.jumpToSource()
                                }
                                // which one, where an app has several
                                ShellText {
                                    anchors.left: _go.right
                                    anchors.leftMargin: 10
                                    anchors.right: parent.right
                                    anchors.rightMargin: 16
                                    anchors.verticalCenter: _go.verticalCenter
                                    text: SafeText.singleLineText(_entry._way?.window?.title ?? "", 200)
                                    color: Theme.menuTextDetail
                                    font.pixelSize: Settings.fontSize
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Item {
                            id: _rightSlot
                            anchors.right: parent.right
                            anchors.rightMargin: _entry._sidePad
                            anchors.top: parent.top
                            anchors.topMargin: _entry._topPad
                                + Math.round((_entry._firstLineHeight - height) / 2)
                            width: Math.max(_removeButton.width, _entryTime.implicitWidth)
                            height: _removeButton.height
                            z: 2

                            ShellText {
                                id: _entryTime
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: { void root._timeTick; return root.formatTime(_entry.modelData.time) }
                                color: Theme.menuTextDetail
                                font.pixelSize: Settings.fontSize
                                font.features: ({ "case": 1 })
                                opacity: _entryHover.hovered || _card.activeFocus || _removeButton.activeFocus ? 0 : 1
                                MotionBehavior on opacity { gate: _entry._heightReady; NumberAnimation { duration: Motion.fast } }
                            }

                            Rectangle {
                                id: _removeButton
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                // its glyph over the end of the time it takes the place of
                                anchors.rightMargin: -8
                                width: Metrics.rowHeightFor(28)
                                height: width
                                radius: Theme.radiusControl
                                antialiasing: true

                                color: _removeTap.pressed
                                    ? Theme.withAlpha(Theme.error, 0.24)
                                    : _removeHover.hovered ? Theme.withAlpha(Theme.error, 0.17) : Theme.withAlpha(Theme.error, 0)
                                opacity: _entryHover.hovered || _card.activeFocus || _removeButton.activeFocus ? 1.0 : 0.0
                                // keep the tab stop present while focus moves from the card to this button
                                visible: _entry._canInteract || opacity > 0.001
                                scale: _removeTap.pressed ? 0.94 : 1.0

                                ColorFade on color { gate: _entry._heightReady }
                                MotionBehavior on opacity { gate: _entry._heightReady; NumberAnimation { duration: Motion.fast } }

                                OutlineBorder {
                                    radius: _removeButton.radius
                                    outlineWidth: 1
                                    outlineColor: Theme.withAlpha(Theme.error, _removeHover.hovered ? 0.36 : 0)
                                    ColorFade on outlineColor { gate: _entry._heightReady }
                                }
                                MotionBehavior on scale { gate: _entry._heightReady; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                                Accessible.role: Accessible.Button
                                Accessible.name: "Remove notification"
                                Accessible.focusable: _entry._canInteract
                                Accessible.onPressAction: if (_removeButton.Accessible.focusable) _entry.removeSelf()
                                KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

                                HoverHandler { id: _removeHover; margin: 5; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    id: _removeTap
                                    margin: 5
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    enabled: _entry._canInteract && (_entryHover.hovered
                                        || _card.activeFocus || _removeButton.activeFocus)
                                    onTapped: _entry.removeSelf()
                                }

                                ShellText {
                                    anchors.centerIn: parent
                                    text: "󰅖"
                                    color: _removeHover.hovered ? Theme.error : Theme.menuTextDetail
                                    font.pixelSize: Settings.fontSize + 2
                                }
                            }
                        }

                        ShellText {
                            id: _chevron
                            anchors.right: _entry._chevronInline ? _rightSlot.left : parent.right
                            anchors.rightMargin: _entry._chevronInline ? 10 : _entry._sidePad - 2
                            // on the last line, whose end is kept free for it
                            readonly property Item _lastText: _entry._hasBody ? _body : _summary
                            anchors.verticalCenter: _entry._chevronInline ? _rightSlot.verticalCenter : _entryContent.bottom
                            anchors.verticalCenterOffset: _entry._chevronInline ? 0
                                : -Math.round(_entry._way ? _go.height / 2 : _lastText.contentHeight / Math.max(1, _lastText.lineCount) / 2)
                            visible: _entry._expanded || _entry._expandable
                            text: "󰅀"
                            color: _entryHover.hovered ? Theme.subtext : Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize
                            rotation: _entry._expanded ? 180 : 0
                            transformOrigin: Item.Center
                            ColorFade on color { gate: _entry._heightReady }
                            MotionBehavior on rotation { gate: _entry._heightReady; NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
                        }
                    }
            }
        }

        ListEdgeLines {
            anchors.fill: _historyList
            visible: root.rowCount > 0
            opacity: _historyList.opacity
            z: 2
            list: _historyList
            maxOpacity: 0.72
        }

        MenuScrollThumb {
            list: _historyList
            contextKey: root._appliedFilter + "\u0001" + root.searchText
            fadeMultiplier: _historyList.opacity
            trackInset: 4
            rightInset: 3 - root.thumbOutset
            shown: root.rowCount > 0
            z: 3
        }
    }
}
