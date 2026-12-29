pragma Singleton

import QtQuick
import Quickshell
import "../config"

// the workspace under a resting pointer, whose windows the bar shows beside it. Nothing here runs until a strip asks
Singleton {
    id: root

    // drawn to scale where the compositor says where windows are and lets them be captured, listed by title elsewhere
    readonly property bool drawn: Compositor.caps.windowCapture
    readonly property bool supported: root.drawn || Compositor.caps.windowMove
    // what it shows is private to whoever holds the pointer: not on a projector, not on a shared screen
    readonly property bool allowed: root.supported && ShellSettings.wsPreview && !OverlayCoordinator.anyOpen
        && !Notifications.presentationMode && !Compositor.screenSharing && !Idle.isIdle && !OverviewState.active

    property QtObject source: null
    property ShellScreen screen: null
    // the screen the card was made on, which its window cannot leave
    property var surfaceScreen: null
    property int wsId: 0
    property var windows: []
    property string name: ""
    // along the bar: the strip's centre, which the card holds to while the pointer moves from cell to cell, and the cell's
    property real stripAt: 0
    property real cellAt: 0
    readonly property bool open: root.allowed && root.wsId > 0 && root.windows.length > 0

    readonly property int dwellMs: 320
    readonly property int swapMs: 70
    property int _askedId: 0
    property real _askedCell: 0

    function hover(source, screen, id: int, stripAt: real, cellAt: real): void {
        if (!root.allowed || id < 1 || !isFinite(stripAt) || !isFinite(cellAt)) return
        _release.stop()
        // a card stays on the screen it was made for, so the next screen's bar starts over
        if (root.screen !== screen) root._clear()
        root.source = source
        root.screen = screen
        root.stripAt = stripAt
        root._askedCell = cellAt
        root._askedId = id
        // a resize or a dragged window sends no event, so the sizes held can be old; the answer lands within the dwell
        if (!root.open) Compositor.refreshToplevels()
        _dwell.interval = root.open ? root.swapMs : root.dwellMs
        _dwell.restart()
    }
    function leave(source): void {
        if (root.source !== source) return
        _dwell.stop()
        root._askedId = 0
        _release.restart()
    }
    function _clear(): void {
        _dwell.stop()
        root._askedId = 0
        root.wsId = 0
        root.windows = []
        root.source = null
    }
    onAllowedChanged: if (!root.allowed) root._clear()
    // a bar rebuilt under the pointer drops its strip without a leave
    onSourceChanged: if (!root.source) root._clear()

    Timer {
        id: _dwell
        onTriggered: {
            const output = Compositor.monitorName(root.screen)
            root.windows = Compositor.workspaceWindows(root._askedId, output)
            root.name = root.nameOf(Compositor.workspaces.find(ws => ws.wsId === root._askedId
                && (!Compositor.perOutputWorkspaceIds || ws.output === output)))
            root.cellAt = root._askedCell
            root.wsId = root._askedId
        }
    }
    // one cell's leave and the next one's hover arrive apart
    Timer {
        id: _release
        interval: 90
        onTriggered: root._clear()
    }

    // what the workspace is called, where that says more than the number on the bar
    function nameOf(ws): string {
        const name = SafeText.singleLineText(ws?.name ?? "", 64)
        return /^[0-9]*$/.test(name) ? "" : name
    }

    // the apps front to back; with only one app there, what its windows are called says more than its name again
    function captionOf(windows, nameOf): string {
        const names = [], titles = []
        for (let i = windows.length - 1; i >= 0; i--) {
            const name = nameOf(windows[i].appId)
            if (name.length > 0 && names.indexOf(name) < 0) names.push(name)
            if (windows[i].title.length > 0 && titles.indexOf(windows[i].title) < 0) titles.push(windows[i].title)
        }
        return (names.length < 2 && titles.length > 0 ? titles : names).join(" · ")
    }

    // where a card of this length starts along the bar: centred on the strip, moved only as far as its cell needs, on screen
    function startFor(length: real, room: real, margin: real): real {
        const reach = Math.min(40, length / 2)
        const held = Math.max(root.cellAt + reach - length, Math.min(root.stripAt - length / 2, root.cellAt - reach))
        return Metrics.snap4(Math.max(margin, Math.min(held, room - length - margin)))
    }
}
