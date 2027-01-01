pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool available: SystemTools.hasNmcli && Network.toolAvailable && !Iwd.running
    readonly property RequestSet _requests: RequestSet {}
    readonly property bool requested: root._requests.active
    function requestList(owner, wanted: bool): void {
        root._requests.set(owner, wanted)
        // an error lasts as long as the list that showed it, as Wi-Fi's and Bluetooth's do
        if (!root.requested && root.pendingUuid.length === 0) {
            root._actionError = ""
            root._failedRequest = null
        }
    }
    // one list run, so Home can leave the VPN row out when nothing is saved
    property bool _peek: false
    property real _peekedAt: 0
    readonly property bool _wanted: root.available && (root.requested || root._peek) && !Idle.isIdle
    // once a minute at most: Home asks on every open
    function peek(): void {
        const age = Date.now() - root._peekedAt
        if (!root.available || _list.running || (age >= 0 && age < 60000)) return
        const alreadyWanted = root._wanted
        root._peekedAt = Date.now()
        root._peek = true
        // a new demand edge starts the read itself; queue only when a picker already wanted it
        if (alreadyWanted) root.refresh()
    }
    Component.onCompleted: if (root.available) Qt.callLater(root.peek)
    property var profiles: []
    property string pendingUuid: ""
    property string _listError: ""
    property string _actionError: ""
    // the request a failure belongs to: nmcli can give up waiting while the tunnel still comes up
    // (a second factor answered late), and the error goes once a read shows the profile as asked
    property var _failedRequest: null
    readonly property string lastError: root._actionError || root._listError
    readonly property bool refreshing: _list.running
    property bool _refreshPending: false
    property int _generation: 0
    property int _listGeneration: 0

    function parseProfiles(raw: string): var {
        const rows = []
        for (const line of raw.split(/\r?\n/)) {
            const fields = Network.splitNmcliLine(line)
            if (fields.length !== 4 || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(fields[0])) continue
            // a "tun" is a tunnel its own app runs, as Tailscale's is: NetworkManager forgets it once taken down here, so
            // Disconnect would break it with no Connect to undo that
            if (["vpn", "wireguard"].indexOf(fields[1]) < 0) continue
            rows.push({ uuid: fields[0], type: fields[1], name: SafeText.singleLineText(fields[2], 128), active: fields[3] === "yes" })
        }
        return rows.sort((a, b) => a.active !== b.active ? (a.active ? -1 : 1) : a.name.localeCompare(b.name))
    }
    function refresh(): void {
        if (!root._wanted) return
        if (_list.running) { root._refreshPending = true; return }
        root._refreshPending = false
        root._listGeneration = root._generation
        _list.running = true
    }
    on_WantedChanged: {
        if (root._wanted) root.refresh()
        else root._refreshPending = false
    }
    onAvailableChanged: {
        root._generation++
        root._peekedAt = 0
        if (available) Qt.callLater(root.peek)
        else {
            root.profiles = []
            root._listError = ""
        }
    }
    // the bar reports one tunnel; another tunnel or a saved profile can change independently
    Timer {
        interval: 5000
        repeat: true
        running: root.available && root.requested && !Idle.isIdle
        onTriggered: root.refresh()
    }
    Connections {
        target: Network
        function onHasVpnChanged() { root.refresh() }
        function onVpnNameChanged() { root.refresh() }
    }
    // the list repeats its rows off this array and polls every 5 s, so an unchanged answer has
    // to keep the array or every row is rebuilt, taking keyboard focus with it
    function _publishProfiles(next): void {
        const current = root.profiles
        const same = next.length === current.length && next.every((profile, index) => {
            const known = current[index]
            return profile.uuid === known.uuid && profile.type === known.type
                && profile.name === known.name && profile.active === known.active
        })
        if (!same) root.profiles = next
        const failed = root._failedRequest
        if (failed && next.some(p => p.uuid === failed.uuid && p.active === failed.active)) {
            root._actionError = ""
            root._failedRequest = null
        }
    }
    function toggle(uuid: string): void {
        if (!root.available || root.pendingUuid.length > 0) return
        const profile = root.profiles.find(p => p.uuid === uuid)
        if (!profile) return
        root._actionError = ""
        root._failedRequest = null
        root.pendingUuid = uuid
        _action.uuid = uuid
        _action.wantActive = !profile.active
        _action.command = ["nmcli", "--wait", "60", "connection", profile.active ? "down" : "up", "uuid", uuid]
        Network.excuseVpnDrop()
        if (Quickshell.env("SILERE_SANDBOX") === "1" && !SystemTools.preview) {
            root.pendingUuid = ""
            return
        }
        _action.running = true
    }
    BoundedProcess {
        id: _list
        timeoutMs: 5000
        environment: ({ "LC_ALL": "C" })
        command: ["nmcli", "-t", "-f", "UUID,TYPE,NAME,ACTIVE", "connection", "show"]
        stdout: StdioCollector { id: _listOut }
        onExited: code => {
            // an old read cannot consume the replacement backend's one-shot request
            if (root._listGeneration !== root._generation) {
                root._peek = false
                root._refreshPending = false
                root._peekedAt = 0
                if (root.available) Qt.callLater(root.peek)
                return
            }
            if (root._wanted) {
                if (_list.completedSuccessfully(code)) {
                    root._publishProfiles(root.parseProfiles(_listOut.text))
                    root._listError = ""
                } else root._listError = "Could not read VPN profiles. Open network settings to check NetworkManager."
            }
            const refreshAgain = root._refreshPending
            root._refreshPending = false
            // keep a peek alive until its queued read finishes, including across idle
            if (root._peek && root.available && (refreshAgain || Idle.isIdle)) {
                if (refreshAgain) Qt.callLater(root.refresh)
                return
            }
            root._peek = false
            if (refreshAgain)
                Qt.callLater(root.refresh)
        }
    }
    BoundedProcess {
        id: _action
        property string uuid: ""
        property bool wantActive: false
        timeoutMs: 65000
        environment: ({ "LC_ALL": "C" })
        onExited: code => {
            root.pendingUuid = ""
            Network.excuseVpnDrop()
            root._actionError = _action.timedOut ? "VPN request timed out."
                : code !== 0 && Updates.restartReason === "kernel"
                    ? "VPN request failed. The running kernel was replaced, so it may need a restart first."
                : code !== 0 ? "VPN request failed. Open network settings to check credentials or the connection." : ""
            root._failedRequest = root._actionError.length > 0 ? { uuid: _action.uuid, active: _action.wantActive } : null
            // nmcli takes up to a minute, so the list is often closed by then
            if (root._failedRequest && !root.requested) {
                const name = root.profiles.find(p => p.uuid === _action.uuid)?.name ?? "VPN"
                SystemAlerts.send(name + (_action.wantActive ? " did not connect" : " did not disconnect"),
                    root._actionError, "normal", "network-vpn-symbolic", "home:vpn")
            }
            Network.queueVpnRefresh()
            root.refresh()
        }
    }
}
