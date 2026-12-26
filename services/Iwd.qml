pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../config"

// Wi-Fi on a computer without NetworkManager. Its cards and networks take the shape Quickshell gives NetworkManager's,
// so Network, and every surface that reads it, works on either
Singleton {
    id: root

    readonly property bool wanted: Networking.backend === NetworkBackendType.None && SystemTools.hasIwctl && SystemTools.hasBusctl
    property bool running: false
    property bool powered: false
    property var devices: []

    readonly property string _script: Quickshell.shellDir + "/scripts/iwd.sh"
    readonly property bool _scanning: root.devices.some(d => d.scannerEnabled)

    component Net: QtObject {
        id: net
        property string path: ""
        property string card: ""
        property string cardName: ""
        property string name: ""
        property string kind: ""
        property string saved: ""
        property bool connected: false
        property real signalStrength: 0
        property bool stateChanging: false
        readonly property bool known: saved.length > 0
        readonly property int state: connected ? ConnectionState.Connected
            : stateChanging ? ConnectionState.Connecting : ConnectionState.Disconnected
        readonly property int security: kind === "open" ? WifiSecurityType.Open : kind === "psk" ? WifiSecurityType.Wpa2Psk
            : kind === "wep" ? WifiSecurityType.StaticWep : WifiSecurityType.Wpa2Eap
        signal connectionFailed(int reason)
        function connect(): void { Iwd.join(net, "") }
        function connectWithPsk(key: string): void { Iwd.join(net, key) }
        function disconnect(): void { Iwd.ask(["disconnect", card]) }
        function forget(): void { if (known) Iwd.ask(["forget", saved]) }
    }
    component Card: QtObject {
        property string path: ""
        property int type: DeviceType.Wifi
        property string name: ""
        property bool connected: false
        property bool hasLink: connected
        property bool scannerEnabled: false
        property int linkSpeed: 0
        property var network: null
        readonly property int state: connected ? ConnectionState.Connected : ConnectionState.Disconnected
        readonly property QtObject networks: QtObject { property var values: [] }
    }
    Component { id: _net; Net {} }
    Component { id: _card; Card {} }

    // NetworkManager's own scale for iwd: -40 dBm is full, -100 is nothing
    function strength(dbm: real): real {
        return Math.max(0.01, Math.min(1, (dbm + 100) / 60))
    }

    function parse(raw: string): var {
        const out = { cards: [], networks: [], radios: [], wired: [] }
        const reach = Object.create(null)
        const current = Object.create(null)
        let objects = {}
        for (const line of String(raw || "").split("\n")) {
            const [kind, first, second, speed] = line.split("\t")
            if (kind === "wired") { out.wired.push({ name: first, connected: second === "up", linkSpeed: Number(speed) || 0 }); continue }
            if (kind !== "objects" && kind !== "range" && kind !== "now") continue
            let data = null
            try { data = JSON.parse(kind === "now" ? second : first).data?.[0] } catch (e) { continue }
            if (kind === "objects") objects = data ?? {}
            else if (kind === "range") for (const [path, dbm] of data ?? []) reach[path] = dbm / 100
            else current[first] = Number(data?.RSSI?.data)
        }
        const read = (path, face, prop) => objects[path]?.["net.connman.iwd." + face]?.[prop]?.data
        for (const path in objects) {
            const faces = objects[path]
            if (faces["net.connman.iwd.Device"] && read(path, "Device", "Mode") === "station") {
                const radio = String(read(path, "Device", "Adapter") ?? "")
                if (out.radios.indexOf(radio) < 0) out.radios.push(radio)
                out.cards.push({ path: path, name: String(read(path, "Device", "Name") ?? ""),
                    powered: read(path, "Device", "Powered") === true && read(radio, "Adapter", "Powered") !== false,
                    connected: ["connected", "roaming"].indexOf(read(path, "Station", "State")) >= 0 })
            } else if (faces["net.connman.iwd.Network"]) {
                const card = String(read(path, "Network", "Device") ?? "")
                const connected = read(path, "Network", "Connected") === true
                const dbm = connected && current[card] < 0 ? current[card] : reach[path]
                out.networks.push({ path: path, card: card, name: String(read(path, "Network", "Name") ?? ""),
                    kind: String(read(path, "Network", "Type") ?? ""), saved: String(read(path, "Network", "KnownNetwork") ?? ""),
                    connected: connected, signalStrength: dbm < 0 ? root.strength(dbm) : 0 })
            }
        }
        return out
    }

    // the objects stay the same ones from read to read: a join waits on the one it began with
    property var _cards: ({})
    property var _nets: ({})
    property var _radios: []
    function _keep(store, component, key: string, values): var {
        const item = store[key] ?? component.createObject(root)
        for (const name in values) if (item[name] !== values[name]) item[name] = values[name]
        return item
    }
    function _dropOthers(store, kept): void {
        for (const key in store) if (!(key in kept)) store[key].destroy(1000)
    }
    function adopt(found): void {
        const nets = {}
        const cards = {}
        for (const c of found.cards) {
            const mine = found.networks.filter(n => n.card === c.path)
            for (const n of mine) nets[n.path] = root._keep(root._nets, _net, n.path, Object.assign({ cardName: c.name }, n))
            cards[c.path] = root._keep(root._cards, _card, c.path, { path: c.path, name: c.name, connected: c.connected })
            const list = mine.map(n => nets[n.path])
            const held = cards[c.path].networks.values
            if (list.length !== held.length || list.some((n, i) => n !== held[i])) cards[c.path].networks.values = list
        }
        for (const w of found.wired)
            cards[w.name] = root._keep(root._cards, _card, w.name, Object.assign({ type: DeviceType.Wired }, w))
        const devices = Object.keys(cards).map(key => cards[key])
        const changed = devices.length !== root.devices.length || devices.some((d, i) => d !== root.devices[i])
        root._dropOthers(root._nets, nets)
        root._dropOthers(root._cards, cards)
        root._nets = nets
        root._cards = cards
        root._radios = found.radios
        root.powered = found.cards.some(c => c.powered)
        if (changed) root.devices = devices
        root.running = true
    }

    property bool _again: false
    function refresh(): void {
        if (!root.wanted) return
        root._again = _list.running
        if (!_list.running) _list.running = true
    }
    // the bus answers before the link has settled, and once more after
    function _soon(): void {
        _settle.restart()
        _late.restart()
    }
    function ask(args): void {
        Quickshell.execDetached(["bash", root._script].concat(args))
        root._soon()
    }
    function setPowered(on: bool): void {
        const paths = root._radios.concat(on ? root.devices.filter(d => d.type === DeviceType.Wifi).map(d => d.path) : [])
        root.ask(["power", String(on)].concat(paths))
    }
    function _scan(): void {
        for (const d of root.devices) if (d.scannerEnabled) root.ask(["scan", d.path])
    }

    onWantedChanged: {
        root.refresh()
        if (root.wanted) return
        root.running = false
        root.powered = false
        root.devices = []
    }
    Component.onCompleted: root.refresh()
    on_ScanningChanged: if (root._scanning) root._scan()

    BoundedProcess {
        id: _list
        timeoutMs: 12000
        command: ["bash", root._script, "list"]
        stdout: StdioCollector { id: _listOut }
        onExited: code => {
            if (_list.completedSuccessfully(code)) root.adopt(root.parse(_listOut.text))
            else if (!_list.timedOut) { root.running = false; root.devices = [] }
            if (root._again) { root._again = false; Qt.callLater(root.refresh) }
        }
        Component.onDestruction: running = false
    }
    Timer { id: _settle; interval: 250; onTriggered: root.refresh() }
    Timer { id: _late; interval: 2000; onTriggered: root.refresh() }

    // the kernel says when a link comes or goes, Wi-Fi's or a cable's, and nothing runs in between
    SupervisedProcess {
        superviseWhen: root.wanted
        giveUpCodes: [1, 255]
        command: ["ip", "-o", "monitor", "link"]
        stdout: SplitParser { onRead: root._soon() }
    }
    // an open list wants what the scan found; the bar's fan alone, how strong the signal still is
    Timer {
        property int beat: 0
        interval: root._scanning ? 3000 : 60000
        repeat: true
        running: root.running && !Idle.isIdle
            && (root._scanning || (root.powered && ShellSettings.barShowNetwork && !Motion.barCovered))
        onTriggered: {
            root.refresh()
            if (root._scanning && ++beat % 4 === 0) root._scan()
        }
    }

    property var _joining: null
    property string _key: ""
    property int _typed: 0
    property string _heard: ""
    property var _next: null
    function join(net, key: string): void {
        // one at a time: the join under way is called off, and its end starts this one
        if (_join.running) {
            root._next = { net: net, key: key }
            _join.running = false
            return
        }
        root._joining = net
        root._key = key
        root._typed = 0
        root._heard = ""
        net.stateChanging = true
        // iwd keeps a saved key over a typed one, so the old one goes first
        _join.command = key.length > 0
            ? ["sh", "-c", '[ -z "$1" ] || bash "$2" forget "$1"; shift 2; exec iwctl "$@" 2>&1', "silere-wifi-join", net.saved,
                root._script, "--", "station", net.cardName, "connect", net.name, net.kind]
            : ["sh", "-c", 'exec busctl --system --auto-start=no --timeout=45 call net.connman.iwd "$1" net.connman.iwd.Network Connect 2>&1',
                "silere-wifi-join", net.path]
        _join.running = true
    }
    // iwctl takes a key only as typed: each character once it has shown a star for the last. Its --passphrase would put
    // the key where any user can read it
    function nextKey(heard: string, key: string, typed: int): string {
        if (typed > key.length || !/Passphrase:/.test(heard) || heard.split("\b*").length - 1 !== typed) return ""
        return typed < key.length ? key[typed] : "\n"
    }
    BoundedProcess {
        id: _join
        timeoutMs: 45000
        stdinEnabled: true
        environment: ({ "LC_ALL": "C", "INPUTRC": "/dev/null" })
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => {
                root._heard += data
                const next = root.nextKey(root._heard, root._key, root._typed)
                if (root._key.length === 0 || next.length === 0) return
                root._typed++
                _join.write(next)
            }
        }
        onExited: code => {
            const net = root._joining
            // iwd says only that it failed, and with a password network that is nearly always the password: NetworkManager
            // reads it the same way
            const refused = !_join.timedOut && net?.kind === "psk" && /Operation failed/.test(root._heard)
            root._joining = null
            root._key = ""
            root._heard = ""
            if (net) net.stateChanging = false
            if (root._next) {
                const next = root._next
                root._next = null
                if (next.net) Qt.callLater(root.join, next.net, next.key)
            } else if (net && !_join.completedSuccessfully(code))
                net.connectionFailed(refused ? ConnectionFailReason.NoSecrets : ConnectionFailReason.Unknown)
            root._soon()
        }
        Component.onDestruction: running = false
    }
}
