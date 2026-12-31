pragma Singleton

import QtQuick
import Quickshell

// which window each of this session's notifications came from, found as it arrives: later its program may be gone or its
// window renamed. History goes back to that window, and its workspace stays marked in the bar until someone looks there
Singleton {
    id: root

    // newest last: { id, ref, pid, cls, summary }
    property var _sources: []
    // the ids among them nobody has gone to see yet
    property var _waiting: []

    function remember(notification): void {
        const c = WindowActions.certainSource(notification)
        // without a pid the reference is only a place in the compositor's list, which another window takes over
        const rest = root._sources.filter(s => s.id !== notification.id)
        root._sources = c && c.pid > 0 ? rest.concat([{ id: notification.id, ref: c.ref, pid: c.pid, cls: c.cls,
            summary: String(notification.summary ?? "") }]).slice(-200) : rest
    }

    function _windowOf(id: int, windows): var {
        const s = root._sources.find(e => e.id === id)
        // a compositor can hand a closed window's reference to a new one
        return s ? (windows || []).find(c => c.ref === s.ref && c.pid === s.pid && c.cls === s.cls) ?? null : null
    }
    function windowOf(id: int, windows = Compositor.toplevels): var { return root._windowOf(id, windows) }

    function mark(id: int): void {
        root._waiting = root._waiting.filter(w => w !== id).concat([id])
        Qt.callLater(root._settle)
    }
    function unmark(id: int): void {
        if (root._waiting.indexOf(id) >= 0) root._waiting = root._waiting.filter(w => w !== id)
    }

    // a player can name its next track here before it announces it, and that is not waiting for anyone
    Connections {
        target: Media
        function onTitleChanged() {
            for (const s of root._sources) if (Media.title.length > 0 && s.summary === Media.title) {
                root.unmark(s.id)
                Notifications.forgetMissed(s.id)
            }
        }
    }

    // with nothing waiting, neither follows the compositor
    readonly property var _shown: root._waiting.length === 0 ? []
        : Quickshell.screens.map(s => Compositor.activeWorkspace(Compositor.monitorName(s))?.ref ?? null)
    readonly property var workspaceRefs: root.marked(root._waiting, Compositor.workspaceToplevels, root._shown)

    function marked(waiting, windows, shown): var {
        const out = []
        for (const id of waiting) {
            const ref = root._windowOf(id, windows)?.wsRef
            if (ref !== undefined && shown.indexOf(ref) < 0 && out.indexOf(ref) < 0) out.push(ref)
        }
        return out
    }

    // a visit or a closed window ends the wait, so the mark does not come back on leaving again
    on_ShownChanged: Qt.callLater(root._settle)
    onWorkspaceRefsChanged: Qt.callLater(root._settle)
    function _settle(): void {
        const keep = root._waiting.filter(id => root.marked([id], Compositor.workspaceToplevels, root._shown).length > 0)
        if (keep.length !== root._waiting.length) root._waiting = keep
    }
}
