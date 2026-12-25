pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../config"
import "../../services"
import "../common"

Item {
    id: root

    readonly property int _navTop:  _nav.listTop
    readonly property int _rowH:    Metrics.rowHeightFor(28)
    readonly property int _rowGap:   1
    readonly property bool compact: width < 132
    property bool overlay: false
    readonly property bool _acceptsInput: root.enabled && root.visible && MenuState.recentActive

    signal filterPicked()
    signal dismissRequested()
    // the left arrow from the docked list goes back to the rail, as the right one came in
    signal railRequested()
    function backToRail(): bool {
        if (root.overlay) return false
        root.railRequested()
        return true
    }

    implicitHeight: root._navTop + _rowColumn.implicitHeight + 10

    property var _names: [""]
    // one index per history revision, shared by every row's count and icon bindings
    readonly property var _appsByName: {
        const index = Object.create(null)
        const apps = Notifications.historyApps
        for (let i = 0; i < apps.length; i++) index[apps[i].appName] = apps[i]
        return index
    }

    function _syncNames(apps): void {
        const want = MenuState.recentFilter
        if (want.length > 0 && (apps.length <= 1 || !apps.some(app => app.appName === want)))
            MenuState.setRecentFilter("")
        // one app or none closes the drawer: the rows it held stay for its fade instead of emptying under it
        if (apps.length <= 1 && root._names.length > 1) return
        const names = [""]
        for (let i = 0; i < apps.length; i++) names.push(apps[i].appName)
        if (names.length === root._names.length
                && names.every((name, index) => name === root._names[index])) return
        root._names = names
    }

    Component.onCompleted: root._syncNames(Notifications.historyApps)
    Connections {
        target: Notifications
        function onHistoryAppsChanged() { root._syncNames(Notifications.historyApps) }
    }

    function _appFor(name: string): var {
        return root._appsByName[name] ?? null
    }
    function _labelFor(name: string): string {
        return name.length === 0 ? "All" : Notifications.appLabel(name)
    }
    function _countFor(name: string): int {
        if (name.length === 0) return Notifications.historyCount
        const app = root._appFor(name)
        return app ? app.count : 0
    }

    on_NamesChanged: root._queueReveal()

    function _activate(name: string): void {
        if (!root._acceptsInput) return
        MenuState.setRecentFilter(name)
        root.filterPicked()
    }

    function _rowY(index: real): real {
        return root._navTop + index * (root._rowH + root._rowGap)
    }
    readonly property int _activeIndex: root._names.indexOf(MenuState.recentFilter)

    function _revealActive(): void {
        if (!MenuState.recentActive) return
        const top = root._rowY(Math.max(0, root._activeIndex))
        _nav.reveal(top, top + root._rowH)
    }

    function focusCurrentFilter(): void {
        const row = _appRows.itemAt(Math.max(0, root._activeIndex))
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
        root._revealActive()
    }

    // the outer panel keeps resizing the viewport for the whole open, so height notifications arrive every frame; reveal once they stop
    Timer {
        id: _revealSettle
        interval: ShellSettings.reduceMotion ? 0 : 50
        onTriggered: root._revealActive()
    }
    function _queueReveal(): void { _revealSettle.restart() }

    Connections {
        target: MenuState
        function onRecentActiveChanged() {
            if (MenuState.recentActive) root._queueReveal()
            else _revealSettle.stop()
        }
        function onRecentFilterChanged() { root._queueReveal() }
    }

    NavDrawerScroll {
        id: _nav
        anchors.fill: parent
        title: "Apps"
        closeLabel: root.overlay ? "Close app filters" : ""
        onCloseRequested: root.dismissRequested()
        contentHeight: root.implicitHeight
        onViewportResized: if (MenuState.recentActive) root._queueReveal()

        RailSelection {
            id: _selection
            x: _rowColumn.x
            width: _rowColumn.width
            index: root._activeIndex
            rowHeight: root._rowH
            rowTop: root._rowY(_selection.slot)
        }

        Column {
            id: _rowColumn
            x: 6
            y: root._navTop
            width: Math.max(1, parent.width - 12)
            spacing: root._rowGap

            Repeater {
                id: _appRows
                // the rail follows recency, so an arrival reorders it. A plain array model rebuilds
                // every row for that, flashing icons back to initials and dropping keyboard focus
                model: ScriptModel { values: root._names }

                delegate: Rectangle {
                    id: _row

                    required property string modelData

                    readonly property bool isAll: _row.modelData.length === 0
                    readonly property bool active:
                        MenuState.recentFilter === _row.modelData
                    readonly property string label: root._labelFor(_row.modelData)
                    readonly property int count: root._countFor(_row.modelData)
                    // strings, not the app row: the row object is rebuilt on every revision, and the icon must only re-resolve when it truly changes
                    readonly property string appIcon:
                        _row.isAll ? "" : (root._appFor(_row.modelData)?.appIcon ?? "")
                    readonly property string desktopEntry:
                        _row.isAll ? "" : (root._appFor(_row.modelData)?.desktopEntry ?? "")

                    width: _rowColumn.width
                    height: root._rowH
                    radius: Theme.radiusInline
                    antialiasing: true
                    // the gliding selection underneath carries the resting fill
                    color: _row.active
                        ? Theme.withAlpha(Theme.accent,
                            _rowTap.pressed ? 0.09 : _rowHover.hovered ? 0.04 : 0)
                        : _rowTap.pressed
                            ? Theme.withAlpha(Theme.accent, 0.12)
                        : _rowHover.hovered
                            ? Theme.withAlpha(Theme.text, 0.042)
                            : "transparent"

                    Accessible.role: Accessible.PageTab
                    Accessible.name: _row.label + ", " + _row.count
                        + (_row.count === 1 ? " notification" : " notifications")
                        + (!_rowRule.visible ? "" : _rowRule._rule === "always" ? ", always shown" : ", muted")
                    Accessible.focusable: root._acceptsInput
                    Accessible.selected: _row.active
                    Accessible.onPressAction: root._activate(_row.modelData)
                    KeyboardFocus { listNavigation: true; onActivated: root._activate(_row.modelData) }
                    Keys.onLeftPressed: event => event.accepted = root.backToRail()
                    FocusScroll { enabled: root.overlay }

                    HoverHandler {
                        id: _rowHover
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        id: _rowTap
                        onTapped: root._activate(_row.modelData)
                    }

                    ColorFade on color {}

                    Item {
                        id: _iconSlot
                        visible: !root.compact
                        anchors.left: parent.left
                        anchors.leftMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        width: Metrics.iconCellFor(Settings.fontLabel)
                        height: width

                        // the popup card's initial tile, at the icon's 16 px: a bare dim letter reads as a missing glyph.
                        // Not while loading, or the initial flashes in before the icon's first decode
                        Rectangle {
                            anchors.centerIn: parent
                            anchors.alignWhenCentered: false
                            width: 16; height: 16
                            visible: !_row.isAll && (_rowIcon.status === Image.Null || _rowIcon.status === Image.Error)
                            radius: Math.round(Theme.radiusField * 2 / 3)
                            color: Theme.withAlpha(Theme.subtext, 0.12)
                        }

                        ShellText {
                            anchors.centerIn: parent
                            anchors.alignWhenCentered: false
                            visible: _row.isAll || _rowIcon.status === Image.Null || _rowIcon.status === Image.Error
                            text: _row.isAll ? "󰂚"
                                : SafeText.initial(_row.label, "N")
                            color: _row.active
                                ? Theme.mix(Theme.accentInk, Theme.text, 0.10)
                                : _rowHover.hovered ? Theme.subtext : Theme.menuTextDetail
                            // the initial is held at its 100% size: its tile stays 16 px, as the icon does
                            font.pixelSize: _row.isAll
                                ? Settings.fontLabel : Math.min(Settings.fontMicro, Settings.fontSizeBase - 3)
                            font.weight: _row.isAll ? Font.Normal : Font.DemiBold
                            ColorFade on color {}
                        }

                        ShellIcon {
                            id: _rowIcon
                            anchors.centerIn: parent
                            anchors.alignWhenCentered: false
                            side: 16
                            visible: !_row.isAll && status === Image.Ready
                            asynchronous: true
                            property bool _fellBack: false
                            readonly property string _primary: {
                                void Notifications.entriesTick
                                return _row.isAll ? "" : Notifications.appIconSource(
                                    _row.appIcon, _row.desktopEntry, _row.modelData)
                            }
                            readonly property string _fallback: {
                                void Notifications.entriesTick
                                return _row.isAll ? "" : Notifications.entryIconSource(
                                    _row.desktopEntry, _row.modelData)
                            }
                            on_PrimaryChanged: _fellBack = false
                            source: _fellBack ? _fallback : _primary
                            onStatusChanged: if (status === Image.Error
                                    && _rowIcon._fallback.length > 0
                                    && _rowIcon._fallback !== _rowIcon._primary)
                                _fellBack = true
                        }
                    }

                    ShellText {
                        id: _rowCount
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(_row.count)
                        color: _row.active ? Theme.subtext : Theme.menuTextDetail
                        font.pixelSize: Settings.fontMicro
                        font.weight: Font.DemiBold
                        ColorFade on color {}
                    }

                    ShellText {
                        id: _rowRule
                        readonly property string _rule: _row.isAll ? "" : ShellSettings.notifAppRule(_row.modelData)
                        // what neighbours anchor to: visible also drops whenever the page fades away
                        readonly property bool shown: _rule.length > 0
                        visible: shown
                        anchors.right: _rowCount.left
                        anchors.rightMargin: 5
                        anchors.verticalCenter: parent.verticalCenter
                        text: _rowRule._rule === "always" ? "󰂞" : "󰪑"
                        color: _row.active ? Theme.menuTextDetail : Theme.menuTextQuiet
                        font.pixelSize: Settings.fontMicro
                        ColorFade on color {}
                    }

                    ShellText {
                        anchors.left: !root.compact ? _iconSlot.right : parent.left
                        anchors.leftMargin: !root.compact ? 7 : 12
                        anchors.right: _rowRule.shown ? _rowRule.left : _rowCount.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: _row.label
                        color: _row.active
                            ? Theme.withAlpha(Theme.text, 0.96)
                            : Theme.withAlpha(Theme.text,
                                _rowHover.hovered ? 0.96 : 0.84)
                        font.pixelSize: Settings.fontLabel
                        font.weight: _row.active ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                        ColorFade on color {}
                    }
                }
            }
        }
    }
}
