pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// what is on each output and input. One sound card can show a node for each of its ports (most Intel laptops list three
// HDMI outputs with no monitor on any), and WirePlumber skips the empty ones, so picking one changed nothing
Singleton {
    id: root

    // by node name, which a card keeps across a replug
    property var dead: ({})
    // the monitor or TV on an output, by node name: the node itself is named for the graphics chip
    property var monitors: ({})

    // the cards that show several nodes of one direction, or a monitor's: any other card with one output has it only
    // while it can play
    function cardsOf(nodes): var {
        const seen = {}
        for (const n of nodes) {
            const id = String((n && n.properties || {})["device.id"] ?? "")
            const key = id + (n.isSink ? ">" : "<")
            if (/^[0-9]+$/.test(id)) seen[key] = (seen[key] ?? 0) + (/hdmi/i.test(n.name) ? 2 : 1)
        }
        const cards = Object.keys(seen).filter(key => seen[key] > 1).map(key => key.slice(0, -1))
        return cards.filter((id, i) => cards.indexOf(id) === i).sort()
    }
    // pw-dump prints a port's details as a list: how many, then each name and its value
    function _detail(port, name: string): string {
        const info = port.info || {}
        return String((Array.isArray(info) ? info[info.indexOf(name) + 1 || info.length] : info[name]) ?? "").trim()
    }
    // WirePlumber's own rule: the port in use decides, else the node is dead once every port it can use says so
    function read(devices, nodes): var {
        const out = { dead: {}, monitors: {} }
        for (const n of nodes) {
            const props = n && n.properties || {}
            const params = devices.find(d => d && String(d.id) === String(props["device.id"]))?.info?.params
            const slot = Number(props["card.profile.device"] ?? NaN)
            if (!params || !Number.isInteger(slot)) continue
            const using = (params.Route || []).filter(r => r && r.device === slot)
            const ports = using.length > 0 ? using : (params.EnumRoute || []).filter(r => r && (r.devices || []).indexOf(slot) >= 0)
            const open = ports.filter(r => r.available !== "no")
            if (ports.length > 0 && open.length === 0) out.dead[n.name] = true
            const monitor = open.map(r => root._detail(r, "device.product.name")).find(name => name.length > 0)
            if (monitor) out.monitors[n.name] = monitor
        }
        return out
    }

    readonly property var _nodes: Audio.sinks.concat(Audio.sources)
    readonly property string _cards: SystemTools.hasPwDump ? root.cardsOf(root._nodes).join(" ") : ""
    on_CardsChanged: root.refresh()
    Connections { target: ControlSurfaces; function onAnyOpenChanged() { if (ControlSurfaces.anyOpen) root.refresh() } }
    Connections { target: Quickshell; function onScreensChanged() { root.refresh() } }

    property bool _again: false
    function refresh(): void {
        if (root._cards.length === 0) { root.dead = ({}); root.monitors = ({}); return }
        if (_dump.running) { root._again = true; return }
        _dump.exec(["sh", "-c", 'for id; do pw-dump "$id"; printf "\\036"; done', "sh"].concat(root._cards.split(" ")))
    }
    BoundedProcess {
        id: _dump
        timeoutMs: 4000
        stdout: StdioCollector { id: _out }
        onExited: code => {
            if (_dump.completedSuccessfully(code)) {
                const devices = []
                for (const part of _out.text.split("\x1e"))
                    try { devices.push(...JSON.parse(part)) } catch (e) {}
                const found = root.read(devices, root._nodes)
                root.dead = found.dead
                root.monitors = found.monitors
            }
            if (root._again) { root._again = false; Qt.callLater(root.refresh) }
        }
    }
}
