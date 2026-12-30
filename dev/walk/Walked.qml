pragma Singleton

import QtQuick

// what the walked shell's timers and processes did since the last clear
QtObject {
    id: root

    property var timers: new Set()
    property var _fired: ({})
    property var _ran: ({})
    readonly property var ran: Object.keys(root._ran)

    function fired(timer): void { root._fired[timer.walkAt] = (root._fired[timer.walkAt] ?? 0) + 1 }
    function started(process): void {
        const ran = Object.assign({}, root._ran)
        ran[process.walkAt + " " + (process.command || []).join(" ").replace(/\s+/g, " ").slice(0, 100)] = true
        root._ran = ran
    }
    function clear(): void {
        root._fired = {}
        root._ran = {}
    }
    // one shot is no poll, unless it set itself again; nor is anything a minute apart or more
    function polls(): var {
        const out = []
        for (const t of root.timers)
            if (t.interval < 60000 && ((t.repeat && t.running) || root._fired[t.walkAt] > 1))
                out.push(t.walkAt + ", every " + t.interval + " ms")
        return out.filter((at, i) => out.indexOf(at) === i).sort()
    }
}
