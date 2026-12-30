pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool armed: true
    readonly property var popups: root._popups
    property var _popups: []
    property int _openCount: 0
    readonly property bool anyOpen: root._openCount > 0
    property int _openSerial: 0

    // every bar, which a popup lets clicks through to: a click on another pill opens its popup in that one click,
    // where it only closed the open one before (Hyprland's grab took it, as the full-screen catcher does elsewhere)
    property var bars: []
    function addBar(bar): void { if (root.bars.indexOf(bar) < 0) root.bars = root.bars.concat([bar]) }
    function removeBar(bar): void { root.bars = root.bars.filter(b => b !== bar) }
    // and a click there that opens nothing (the title, empty bar, a workspace) closes what was open, as any outside
    // click does. A press arms it with the open count so far; the release checks after the widget under it has acted.
    // Not the second click of a double click, which the clock and media keep from closing what their first opened
    property int _barPressSerial: -1
    property real _openedAt: 0
    function barPressed(): void {
        const repeat = Date.now() - root._openedAt < Qt.styleHints.mouseDoubleClickInterval
        root._barPressSerial = root.anyOpen && !repeat ? root._openSerial : -1
    }
    function barReleased(): void {
        const serial = root._barPressSerial
        root._barPressSerial = -1
        if (serial >= 0) Qt.callLater(() => { if (root.anyOpen && root._openSerial === serial) root.closeAll() })
    }

    function _environmentBlocksControls(idle: bool, overview: bool): bool {
        return idle || overview
    }

    // the open card's window and its live box on the screen (FittedPopupWindow.cardBox), for what makes room beside it.
    // Kept until nothing is open: notifications that moved for one dropdown would start back while the next one loads
    property QtObject cardOwner: null
    readonly property rect cardRect: root.cardOwner?.cardBox ?? Qt.rect(0, 0, 0, 0)
    readonly property var cardScreen: root.cardOwner?.targetScreen ?? null
    onAnyOpenChanged: root._dropCard()
    function _dropCard(): void { if (!root.anyOpen && !root._swapping) root.cardOwner = null }
    // a popup closing and reopening in one call (the tray stepping to the next app) keeps the room it had
    property bool _swapping: false
    function swap(step): void {
        root._swapping = root.anyOpen
        try { step() } finally { root._swapping = false }
        root._dropCard()
    }

    function registerPopup(state): void {
        if (!state || root._popups.indexOf(state) >= 0) return
        root._popups = root._popups.concat([state])
    }

    function popupOpened(state): void {
        root._openCount++
        root._openSerial++
        root._openedAt = Date.now()
        // IPC and keybind requests can arrive after the environment edge that closed the surfaces, so reject re-entry until it becomes interactive
        if (root._environmentBlocksControls(Idle.isIdle, OverviewState.active)) {
            root.closeAll()
            return
        }
        root._closeOthers(state)
    }

    function popupClosed(): void {
        root._openCount = Math.max(0, root._openCount - 1)
    }

    function closeAll(): void {
        // close() re-enters popupClosed, so iterate a copy that cannot shift underneath
        const list = root._popups.slice()
        for (let i = 0; i < list.length; i++) list[i].close()
    }

    function _closeOthers(opener): void {
        const list = root._popups.slice()
        for (let i = 0; i < list.length; i++) {
            if (list[i] === opener) continue
            if (list[i].open) root._handOver()
            list[i].close()
        }
    }

    // true for a moment after an open popup gave way to another (a keybind for the calendar over the menu). The one
    // leaving drops its surface from under the pointer, and Hyprland reads that as a click outside the new one's focus
    // grab, so the new one closed as it opened. Set on the edge, read only when a grab clears, so nothing binds a timer
    property bool handingOver: false
    // one state changing surfaces while open counts as an opening too: a press on the bar that asked for it closes nothing
    function handOver(): void {
        root._openSerial++
        root._handOver()
    }
    function _handOver(): void {
        root.handingOver = true
        _handoverEnd.restart()
    }
    // past the leaving card's fade, when its surface unmaps
    Timer {
        id: _handoverEnd
        interval: 600
        onTriggered: root.handingOver = false
    }

    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (root._environmentBlocksControls(Idle.isIdle, OverviewState.active))
                root.closeAll()
        }
    }
    Connections {
        target: OverviewState
        function onActiveChanged() {
            if (root._environmentBlocksControls(Idle.isIdle, OverviewState.active))
                root.closeAll()
        }
    }
}
