pragma Singleton

import QtQuick
import Quickshell

// which window each of this session's notifications came from, found as it arrives: later its program may be gone or its
// window renamed. History goes back to that window
Singleton {
    id: root

    // newest last: { id, ref, pid, cls }
    property var _sources: []

    function remember(notification): void {
        const c = WindowActions.certainSource(notification)
        const rest = root._sources.filter(s => s.id !== notification.id)
        root._sources = c ? rest.concat([{ id: notification.id, ref: c.ref, pid: c.pid, cls: c.cls }]).slice(-200) : rest
    }

    function _windowOf(id: int, windows): var {
        const s = root._sources.find(e => e.id === id)
        // a compositor can hand a closed window's reference to a new one
        return s ? (windows || []).find(c => c.ref === s.ref && c.pid === s.pid && c.cls === s.cls) ?? null : null
    }
    function windowOf(id: int): var { return root._windowOf(id, Compositor.toplevels) }
}
