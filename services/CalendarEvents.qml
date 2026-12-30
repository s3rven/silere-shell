pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "CalendarEvents.js" as Khal

Singleton {
    id: root

    readonly property bool available: SystemTools.hasKhal
    property var byDay: ({})
    property var _pattern: null
    property var _pending: null
    property var _reading: null
    property bool _discard: false
    property bool _retryOnOpen: false

    function keyOf(date: date): string { return Qt.formatDate(date, "yyyy-MM-dd") }
    function eventsOn(date: date): var { return root.byDay[root.keyOf(date)] ?? [] }
    // the next day with something on it once this one has nothing left by that minute, or the day itself
    function busyFrom(date: date, minute: int): date {
        const next = root.eventsOn(date).some(event => !Khal.isOver(event, minute)) ? "" : Khal.dayAfter(root.byDay, root.keyOf(date))
        return next.length > 0 ? new Date(Number(next.slice(0, 4)), Number(next.slice(5, 7)) - 1, Number(next.slice(8))) : date
    }
    function nextThree(events, minute: int): var { return Khal.nextThree(events, minute) }

    // the calendar, or Home with what is left of today
    readonly property bool _read: CalendarState.open || MenuState.homeActive
    property real _todayMs: 0
    // every open of Home would otherwise start khal
    function requestToday(): void {
        const now = new Date()
        const age = now.getTime() - root._todayMs
        if (age < 0 || age > 600000 || root.keyOf(new Date(root._todayMs)) !== root.keyOf(now)) root.request(now, now)
    }

    function request(first: date, last: date): void {
        if (!root.available || !root._read || root._retryOnOpen) return
        root._pending = { first, last }
        Qt.callLater(root._start)
    }

    function _dateArg(day: date): string {
        return Khal.formatDate(root._pattern, day.getFullYear(), day.getMonth() + 1, day.getDate())
    }

    function _start(): void {
        if (!root._pending || _khal.running || !root.available || !root._read) return
        root._discard = false
        if (!root._pattern) {
            _khal.exec(["khal", "printformats"])
            return
        }
        const range = root._pending
        root._pending = null
        root._reading = range
        _khal.exec(["khal", "--no-color", "list", "--day-format", "\x1e{date-long}",
            "--format", "{start-end-time-style}\x1f{title}\x1f{all-day}",
            root._dateArg(range.first), root._dateArg(range.last)])
    }

    // the last reading stays for the next open, so its dots are there before khal answers
    function _cancel(): void {
        root._pending = null
        root._discard = true
        root._retryOnOpen = false
        _khal.running = false
    }

    on_ReadChanged: if (!root._read) root._cancel()
    onAvailableChanged: if (!available) { root._cancel(); root.byDay = {} }

    component LimitedOutput: StdioCollector {
        waitForEnd: false
        readonly property bool overflow: text.length > 262144
        onOverflowChanged: if (overflow) _khal.running = false
    }

    BoundedProcess {
        id: _khal
        timeoutMs: 5000
        stdout: LimitedOutput { id: _out }
        stderr: LimitedOutput { id: _err }
        onExited: code => {
            if (root._discard) {
                Qt.callLater(root._start)
                return
            }
            // khal reports a missing config or a stale date format even on a successful exit
            const critical = /^critical:/m.test(_out.text) || /^critical:/m.test(_err.text)
            const ok = _khal.completedSuccessfully(code) && !_out.overflow && !_err.overflow && !critical
            if (root._pattern && !critical) {
                if (root._pending) {
                    Qt.callLater(root._start)
                    return
                }
                root.byDay = !ok ? {} : Khal.merged(root.byDay, root.keyOf(root._reading.first), root.keyOf(root._reading.last),
                    Khal.parseList(_out.text, root._pattern))
                const today = root.keyOf(new Date())
                if (ok && root.keyOf(root._reading.first) <= today && today <= root.keyOf(root._reading.last)) root._todayMs = Date.now()
                return
            }
            root._pattern = ok ? Khal.datePattern(_out.text) : null
            if (root._pattern) Qt.callLater(root._start)
            else {
                root._retryOnOpen = true
                root._pending = null
                root.byDay = {}
            }
        }
    }
}
