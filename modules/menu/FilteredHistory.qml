pragma ComponentBehavior: Bound

import QtQuick
import "../../services/NotificationHistory.js" as NotificationHistory

Item {
    id: root

    // the history list model, and the counter it bumps when its contents move
    property var source: null
    property int revision: 0
    property string filter: ""
    property string query: ""
    property bool active: true

    readonly property alias model: _rows
    readonly property int count: _rows.count
    signal reconciled()

    // the reconcile edits only the rows that differ, and these count the edits it made: an arrival the filter excludes has to leave the drawn rows untouched
    property int inserts: 0
    property int removes: 0

    // indexed by source row for the current revision, and kept only while a search uses it
    property var _searchRows: []

    width: 0
    height: 0
    visible: false

    ListModel { id: _rows }

    // history normalizes a name on the way in, so the rail's key is this trim
    function identityOf(name): string { return NotificationHistory.appKey(name) }

    function _searchText(text: string): string {
        return text.normalize("NFD").toLowerCase().replace(/[\u0300-\u036F]/g, "")
    }

    // keyed by content, not position: an id and a time both survive an in-place update,
    // so a row whose text changed has to miss the match and be rebuilt on its own
    function _key(e): string {
        // stored rows are replaced, never edited in place, so their key stays valid
        if (e && typeof e.contentKey === "string") return e.contentKey
        return e ? [e.id, e.time, e.urgency, e.appName, e.appIcon,
                    e.desktopEntry, e.webOrigin, e.summary, e.body, e.sessionCurrent === true].join("\u0001") : ""
    }

    function _copy(e): var {
        return { id: e.id, appName: e.appName, appIcon: e.appIcon,
                 desktopEntry: e.desktopEntry, webOrigin: e.webOrigin ?? "", summary: e.summary,
                 body: e.body, urgency: e.urgency, time: e.time,
                 // whether the id names anything: its window, and whether it was missed
                 sessionCurrent: e.sessionCurrent === true }
    }

    // on the row, not the delegate: a neighbour read through get() never reports its changes
    function _row(e, key: string): var {
        const r = root._copy(e)
        r.contentKey = key
        r.first = false
        r.showSection = false
        r.groupStart = false
        r.groupEnd = false
        return r
    }

    function _dayKey(ms): int {
        const d = new Date(Number(ms))
        return d.getFullYear() * 10000 + d.getMonth() * 100 + d.getDate()
    }

    function _flag(row, i: int, role: string, value: bool): void {
        if (row[role] !== value) _rows.setProperty(i, role, value)
    }

    // a critical row stands alone so its red outline is never shared with a run
    function _syncFlags(): void {
        const n = _rows.count
        let prev = null
        let prevDay = 0
        let prevSender = ""
        let prevCritical = false
        for (let i = 0; i < n; i++) {
            const e = _rows.get(i)
            const day = root._dayKey(e.time)
            const sender = root.identityOf(e.appName) + "\u0001" + e.webOrigin
            const critical = Number(e.urgency) === 2
            const section = !prev || prevDay !== day
            const start = section || prevSender !== sender || critical || prevCritical
            root._flag(e, i, "first", i === 0)
            root._flag(e, i, "showSection", section)
            root._flag(e, i, "groupStart", start)
            if (prev) root._flag(prev, i - 1, "groupEnd", start)
            prev = e
            prevDay = day
            prevSender = sender
            prevCritical = critical
        }
        if (prev) root._flag(prev, n - 1, "groupEnd", true)
    }

    function snapshot(): var {
        const entries = []
        for (let i = 0; i < _rows.count; i++) entries.push(root._copy(_rows.get(i)))
        return entries
    }

    function sync(): void {
        root._searchRows = []
        root._reconcile()
    }

    function _reconcile(): void {
        if (!root.active) return
        const src = root.source
        const want = root.filter
        const terms = root._searchText(root.query).trim().split(/\s+/).filter(t => t.length > 0)
        const searching = terms.length > 0
        if (!searching && root._searchRows.length > 0) root._searchRows = []
        const searchRows = root._searchRows
        const rows = []
        for (let i = 0; src && i < src.count; i++) {
            const e = src.get(i)
            if (!e) continue
            const name = searching || want.length > 0 ? root.identityOf(e.appName) : ""
            if (want.length > 0 && name !== want) continue
            if (searching) {
                if (searchRows[i] === undefined)
                    searchRows[i] = root._searchText([name, e.webOrigin, e.summary, e.body].join(" "))
                if (!terms.every(term => searchRows[i].indexOf(term) >= 0)) continue
            }
            rows.push(e)
        }
        const keys = rows.map(e => root._key(e))
        const live = Object.create(null)
        for (let i = 0; i < keys.length; i++) live[keys[i]] = true

        let changed = false
        const retained = Object.create(null)
        // removing a contiguous run in one operation avoids notifying the view once per row when a search or Clear hides most of the history
        let end = _rows.count - 1
        while (end >= 0) {
            const key = root._key(_rows.get(end))
            if (live[key]) {
                retained[key] = true
                end--
                continue
            }
            let start = end
            while (start > 0 && !live[root._key(_rows.get(start - 1))]) start--
            const count = end - start + 1
            _rows.remove(start, count)
            root.removes += count
            changed = true
            end = start - 1
        }
        for (let i = 0; i < rows.length; i++) {
            if (i < _rows.count && root._key(_rows.get(i)) === keys[i]) continue
            // a reordered source can reuse the existing row and its delegate. New arrivals skip the scan because their key was never retained
            let at = -1
            if (retained[keys[i]]) {
                for (let j = i + 1; j < _rows.count; j++) {
                    if (root._key(_rows.get(j)) !== keys[i]) continue
                    at = j
                    break
                }
            }
            if (at >= 0) _rows.move(at, i, 1)
            else {
                const additions = [root._row(rows[i], keys[i])]
                // restoring a cleared query often brings back an entire run
                while (i + additions.length < rows.length
                        && !retained[keys[i + additions.length]]) {
                    const next = i + additions.length
                    additions.push(root._row(rows[next], keys[next]))
                }
                _rows.insert(i, additions)
                root.inserts += additions.length
                i += additions.length - 1
            }
            changed = true
        }
        // identical entries may share a key; trim any surplus copies together
        if (_rows.count > rows.length) {
            const excess = _rows.count - rows.length
            _rows.remove(rows.length, excess)
            root.removes += excess
            changed = true
        }
        // excluded arrivals and an unchanged query leave every grouping flag valid
        if (changed) {
            root._syncFlags()
            root.reconciled()
        }
    }

    onSourceChanged: root.sync()
    onRevisionChanged: root.sync()
    onFilterChanged: root._reconcile()
    onQueryChanged: root._reconcile()
    onActiveChanged: root.sync()
    Component.onCompleted: root.sync()
}
