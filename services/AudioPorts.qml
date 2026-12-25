pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// outputs and inputs with nothing plugged in. One sound card can show a node for each of its ports (most Intel laptops
// list three HDMI outputs with no monitor on any), and WirePlumber skips those, so picking one changed nothing
Singleton {
    id: root

    // by node name, which a card keeps across a replug
    property var dead: ({})

    // the cards that show several nodes of one direction: a card with a single output has it only while it can play
    function cardsOf(nodes): var {
        const seen = {}
        for (const n of nodes) {
            const id = String((n && n.properties || {})["device.id"] ?? "")
            if (/^[0-9]+$/.test(id)) seen[id + (n.isSink ? ">" : "<")] = (seen[id + (n.isSink ? ">" : "<")] ?? 0) + 1
        }
        const cards = Object.keys(seen).filter(key => seen[key] > 1).map(key => key.slice(0, -1))
        return cards.filter((id, i) => cards.indexOf(id) === i).sort()
    }
    // WirePlumber's own rule: the port in use decides, else the node is dead once every port it can use says so
    function deadAmong(devices, nodes): var {
        const out = {}
        for (const n of nodes) {
            const props = n && n.properties || {}
            const params = devices.find(d => d && String(d.id) === String(props["device.id"]))?.info?.params
            const slot = Number(props["card.profile.device"] ?? NaN)
            if (!params || !Number.isInteger(slot)) continue
            const using = (params.Route || []).filter(r => r && r.device === slot)
            const ports = using.length > 0 ? using : (params.EnumRoute || []).filter(r => r && (r.devices || []).indexOf(slot) >= 0)
            if (ports.length > 0 && ports.every(r => r.available === "no")) out[n.name] = true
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
        if (root._cards.length === 0) { root.dead = ({}); return }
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
                root.dead = root.deadAmong(devices, root._nodes)
            }
            if (root._again) { root._again = false; Qt.callLater(root.refresh) }
        }
    }
}
