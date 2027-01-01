pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth as Bt

Singleton {
    id: root

    readonly property var _adapters: Bt.Bluetooth.adapters ? (Bt.Bluetooth.adapters.values || []) : []
    readonly property var _defaultAdapter: Bt.Bluetooth.defaultAdapter
    // a session choice holds the actual controller, so a recycled hci id never selects another radio
    property var _chosenAdapter: null
    readonly property var adapter: root.adapterFor(root._adapters, root._defaultAdapter, root._chosenAdapter)
    readonly property int adapterCount: root._adapters.filter(a => a).length
    readonly property string adapterChoice: root._chosenAdapter && root._adapters.indexOf(root._chosenAdapter) >= 0
        ? String(root._chosenAdapter.adapterId) : ""
    readonly property var adapterChoices: [{ value: "", label: "Automatic" }].concat(
        root._adapters.filter(a => a).map(a => ({ value: String(a.adapterId),
            label: (SafeText.singleLineText(a.name || "", 96) || "Bluetooth") + " (" + a.adapterId + ")" })))

    function adapterFor(adapters, automatic, chosen): var {
        const list = (adapters || []).filter(a => a)
        if (chosen && list.indexOf(chosen) >= 0) return chosen
        if (automatic && list.indexOf(automatic) >= 0) return automatic
        return list.length > 0 ? list[0] : null
    }

    function selectAdapter(id: string): bool {
        if (id.length === 0) { root._chosenAdapter = null; return true }
        const next = root._adapters.find(a => a && a.adapterId === id)
        if (!next) return false
        root._chosenAdapter = next
        return true
    }

    on_AdaptersChanged: Qt.callLater(root._releaseMissingAdapter)
    function _releaseMissingAdapter(): void {
        if (root._chosenAdapter && root._adapters.indexOf(root._chosenAdapter) < 0)
            root._chosenAdapter = null
        for (const stop of root._deferredScanStops)
            if (!stop.adapter || root._adapters.indexOf(stop.adapter) < 0) root._forgetScanStop(stop)
    }
    readonly property bool available: adapter !== null
    // an adapter the kernel sees with bluetooth.service stopped (Arch ships it disabled): Home, Widgets and the
    // toggle's reply all say so, rather than "no adapter"
    readonly property bool serviceOff: !available && SystemTools.hasBluetoothRadio
    // an adapter gone (a dongle pulled, a radio powered off on the bus): the start-up scan's adapter flag is stale, and
    // "bluetooth.service is not running" would be the wrong reason
    onAvailableChanged: if (!available && SystemTools.ready) SystemTools.refresh()
    readonly property bool enabled:   adapter ? adapter.enabled : false
    // bluez reports any rfkill block as Blocked; blueman powers off with a soft block, which only rfkill lifts, while a hardware switch refuses both
    readonly property bool blocked: adapter
        ? adapter.state === Bt.BluetoothAdapterState.Blocked : false
    property bool _switchOff: false
    readonly property bool hardBlocked: blocked && _switchOff
    property int _rfkillGeneration: 0

    // prefer the selected controller's switch; a blocked USB radio says nothing
    // about another controller. Fall back to platform switches only for drivers
    // that expose no hci-specific rfkill entry
    function hardBlockedFor(raw: string, adapterId: string): bool {
        let platformBlocked = false
        for (const line of raw.split(/\r?\n/)) {
            const fields = line.split("\t")
            if (fields.length !== 2 || fields[0].length === 0 || !/^[01]$/.test(fields[1])) continue
            if (fields[0] === adapterId) return fields[1] === "1"
            if (!/^hci[0-9]+$/.test(fields[0]) && fields[1] === "1") platformBlocked = true
        }
        return platformBlocked
    }

    function refreshBlockState(): void {
        if (!root.blocked || _rfkillProbe.running) return
        _rfkillProbe.generation = root._rfkillGeneration
        _rfkillProbe.running = true
    }
    // wait for BlueZ to leave Blocked before asking Quickshell to enable the adapter
    property var _unblockAdapter: null
    function _clearUnblock(): void {
        root._unblockAdapter = null
        root._unblockDeadline.stop()
    }
    readonly property Timer _unblockDeadline: Timer {
        interval: 4000
        onTriggered: root._clearUnblock()
    }
    onBlockedChanged: {
        root._rfkillGeneration++
        if (blocked) {
            root.refreshBlockState()
            return
        }
        root._switchOff = false
        const requested = root._unblockAdapter
        root._clearUnblock()
        if (requested && requested === root.adapter && requested.state === Bt.BluetoothAdapterState.Disabled)
            requested.enabled = true
    }

    // backend models can be momentarily empty while BlueZ re-enumerates
    readonly property var allDevices: (adapter && adapter.devices)
        ? (adapter.devices.values || []) : []

    readonly property var _connected: root.allDevices.filter(d => d && d.connected)
    readonly property int connectedCount: root._connected.length
    readonly property string connectedName: root.connectedCount > 0 ? root.deviceLabel(root._connected[0]) : ""

    function deviceLabel(device): string {
        if (!device) return "Unknown"
        return SafeText.singleLineText(
            device.name || device.deviceName || device.address || "Unknown", 128) || "Unknown"
    }

    // BlueZ can briefly advertise batteryAvailable before the percentage
    // arrives. Keep the conversion and validation in one place so every UI
    // surface falls back to its non-battery label instead of showing NaN%.
    function batteryPercent(device): int {
        if (!device || !device.batteryAvailable) return -1
        const raw = Number(device.battery)
        if (!isFinite(raw) || raw < 0) return -1
        return Math.max(0, Math.min(100, Math.round(raw > 1 ? raw : raw * 100)))
    }

    function connectedDevice(address: string, devices): var {
        const wanted = String(address || "").toLowerCase()
        const list = devices ?? root.allDevices
        if (wanted.length === 0) return null
        return list.find(d => d && d.connected && String(d.address || "").toLowerCase() === wanted) ?? null
    }

    function batteryForAddress(address: string, devices): int {
        return root.batteryPercent(root.connectedDevice(address, devices))
    }

    readonly property int connectedBattery: root.batteryPercent(root._connected[0])

    // BlueZ reports a speaker as audio-card, so the generic audio branch has to come last
    function deviceGlyph(icon): string {
        const s = (icon || "").toLowerCase()
        if (s.indexOf("headset") >= 0 || s.indexOf("headphone") >= 0) return "󰋋"
        if (s.indexOf("speaker") >= 0 || s.indexOf("audio-card") >= 0) return "󰓃"
        if (s.indexOf("mouse") >= 0)    return "󰍽"
        if (s.indexOf("keyboard") >= 0) return "󰌌"
        if (s.indexOf("gaming") >= 0)   return "󰊴"
        if (s.indexOf("tablet") >= 0)   return "󰓷"
        if (s.indexOf("phone") >= 0)    return "󰏳"
        if (s.indexOf("watch") >= 0)    return "󰖉"
        if (s.indexOf("computer") >= 0) return "󰌢"
        if (s.indexOf("printer") >= 0)  return "󰐪"
        if (s.indexOf("display") >= 0 || s.indexOf("television") >= 0) return "󰔂"
        if (s.indexOf("camera") >= 0)   return "󰄀"
        if (s.indexOf("player") >= 0)   return "󰎇"
        if (s.indexOf("audio") >= 0)    return "󰋋"
        return "󰂱"
    }

    readonly property string statusText: {
        if (root.hardBlocked) return "Blocked"
        if (!root.enabled) return "Off"
        if (root._pendingDevice) return (root._pendingKind === "pair" ? "Pairing " : "Connecting to ") + root.deviceLabel(root._pendingDevice)
        const failed = root.connectedCount === 0 ? root._deviceAt(root.errorAddr) : null
        if (failed) return (root.errorKind === "pair" ? "Could not pair " : "Could not connect to ") + root.deviceLabel(failed)
        return root.connectedText(root.devices)
    }
    function connectedText(devices): string {
        const on = devices.filter(d => d && d.connected)
        const gap = on.length > 1 ? " " : " · "
        return on.length === 0 ? "Not connected"
            : on.map(d => root.deviceLabel(d) + (root.batteryPercent(d) >= 0 ? gap + root.batteryPercent(d) + "%" : "")).join(", ")
    }
    // the emptiest connected device's charge, -1 when none reports one
    readonly property int lowestBattery: {
        const levels = root._connected.map(d => root.batteryPercent(d)).filter(level => level >= 0)
        return levels.length > 0 ? Math.min(...levels) : -1
    }

    // PipeWire names a bluez node after the device address, with either separator and no
    // form-factor of its own; BlueZ is the only side that knows what the address really is
    function iconForNodeName(nodeName: string): string {
        const flat = String(nodeName || "").replace(/[:_-]/g, "").toLowerCase()
        if (flat.length === 0) return ""
        for (let i = 0; i < root.allDevices.length; i++) {
            const d = root.allDevices[i]
            if (!d) continue
            const addr = String(d.address || "").replace(/[:_-]/g, "").toLowerCase()
            if (addr.length > 0 && flat.indexOf(addr) >= 0) return String(d.icon || "")
        }
        return ""
    }

    readonly property string connectedGlyph: root.connectedCount > 0 ? root.deviceGlyph(root._connected[0].icon) : ""

    // a device BlueZ knows only by address can't be told apart from the other beacons nearby
    // (randomised phone addresses, tags), so the picker lists it once it is paired or connected
    function listed(device): bool {
        if (!device) return false
        if (device.connected || device.paired || device.pairing) return true
        const name = String(device.deviceName || "")
        return name.length > 0 && name !== String(device.address || "").replace(/:/g, "-")
    }

    readonly property var devices: {
        const list = allDevices.filter(d => root.listed(d))
        list.sort((a, b) => {
            if (!a || !b) return 0
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            if (a.paired !== b.paired)       return a.paired ? -1 : 1
            const aNamed = String(a.deviceName || "").length > 0
            if (aNamed !== (String(b.deviceName || "").length > 0)) return aNamed ? -1 : 1
            const an = (a.name || a.deviceName || "").toLowerCase()
            const bn = (b.name || b.deviceName || "").toLowerCase()
            return an < bn ? -1 : (an > bn ? 1 : 0)
        })
        return list
    }

    function _toggleStep(blocked: bool, hard: bool, enabled: bool): string {
        if (blocked) return hard ? "" : "unblock"
        return enabled ? "off" : "on"
    }

    function toggle(): void {
        if (!adapter || !SystemTools.writesDevices) return
        const step = root._toggleStep(root.blocked, root.hardBlocked, adapter.enabled)
        if (step === "unblock") {
            if (root._unblockAdapter || _rfkillUnblock.running) return
            root._unblockAdapter = root.adapter
            root._unblockDeadline.restart()
            _rfkillUnblock.exec(["bash", Quickshell.shellDir + "/scripts/bluetooth-unblock.sh",
                root.adapter.adapterId, String(root.adapterCount)])
        } else if (step !== "") {
            adapter.enabled = step === "on"
        }
    }

    readonly property BoundedProcess _rfkillLookup: BoundedProcess {
        id: _rfkillProbe
        property int generation: -1
        timeoutMs: 3000
        command: ["sh", "-c", "for r in /sys/class/rfkill/rfkill*; do "
            + "t=; n=; h=; { IFS= read -r t < \"$r/type\"; "
            + "IFS= read -r n < \"$r/name\"; IFS= read -r h < \"$r/hard\"; } 2>/dev/null; "
            + "[ \"$t\" = bluetooth ] && printf '%s\\t%s\\n' \"$n\" \"$h\"; done; exit 0"]
        stdout: StdioCollector { id: _rfkillOut }
        onExited: code => {
            if (generation !== root._rfkillGeneration) {
                Qt.callLater(root.refreshBlockState)
                return
            }
            if (root.blocked && root.adapter && _rfkillProbe.completedSuccessfully(code))
                root._switchOff = root.hardBlockedFor(_rfkillOut.text, root.adapter.adapterId)
        }
    }

    // releasing a hardware switch can leave the soft block in place, so BlueZ
    // stays Blocked and emits no state change. Recheck while the controls show
    readonly property Timer _blockRefresh: Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: root.blocked && ControlSurfaces.anyOpen && !Idle.isIdle
        onTriggered: root.refreshBlockState()
    }

    BoundedProcess {
        id: _rfkillUnblock
        timeoutMs: 3000
        onExited: code => {
            if (!_rfkillUnblock.completedSuccessfully(code)) {
                root._clearUnblock()
                // the toggle did nothing else: without rfkill (its own package on Debian) or a writable switch it stays off
                SystemAlerts.send("Bluetooth stays off", code === 127
                    ? "Install rfkill to turn Bluetooth back on."
                    : "Its radio could not be unblocked. Run rfkill unblock bluetooth in a terminal to see why.",
                    "normal", "bluetooth-disabled-symbolic")
            }
            root.refreshBlockState()
        }
    }

    property bool _scanRequested: false
    property var _scanAdapter: null
    property var _deferredScanStops: []
    readonly property RequestSet _scanRequests: RequestSet {}

    function requestScan(owner, wanted: bool): void {
        const wasActive = root._scanRequests.active
        root._scanRequests.set(owner, wanted)
        if (wasActive === root._scanRequests.active) return
        root.setScan(root._scanRequests.active)
        // an attempt outlives its list: a pairing still has to connect, and _failAttempt answers one that fails
        if (!root._scanRequests.active) root.clearError()
    }

    function setScan(on: bool): void {
        // coalesce: onOpenChanged and Component.onCompleted can request the same state in one pass and BlueZ answers "Operation already in progress"
        _scanRequested = !!on
        if (!_scanSync.running) _scanSync.restart()
    }

    function _forgetScanStop(stop): void {
        if (stop.adapter) stop.adapter.discoveringChanged.disconnect(stop.changed)
        root._deferredScanStops = root._deferredScanStops.filter(entry => entry !== stop)
    }

    // a controller change can overtake StartDiscovery's answer. Keep watching the old controller
    // until its start lands, then release that session even though the picker now watches another
    function _deferScanStop(adapter): void {
        if (root._deferredScanStops.some(stop => stop.adapter === adapter)) return
        const stop = { adapter: adapter, changed: null }
        stop.changed = () => {
            if (!adapter.discovering) return
            root._forgetScanStop(stop)
            // the user may have selected this controller again while its start was pending
            if (root._scanAdapter !== adapter || !root._scanRequested || !adapter.enabled)
                adapter.discovering = false
        }
        adapter.discoveringChanged.connect(stop.changed)
        root._deferredScanStops = root._deferredScanStops.concat([stop])
    }

    function _syncDiscovery(target): void {
        const previous = root._scanAdapter
        if (previous && previous !== target) {
            if (previous.discovering) previous.discovering = false
            else if (root._scanStarting === previous) root._deferScanStop(previous)
            if (root._scanStarting === previous) root._scanStarting = null
        }
        const want = !!(root._scanRequested && target && target.enabled)
        const owned = !!(target && (previous === target || (want && !target.discovering)))
        // a start is a round trip: a stop asked for inside it still reads discovering as off and has nothing
        // to write, so the session stays owned until the start lands and the resync below can end it
        const starting = owned && !want && !target.discovering && root._scanStarting === target
        root._scanAdapter = owned && (want || starting) ? target : null
        // only stop discovery on an adapter this picker started
        if (owned && target.discovering !== want) {
            target.discovering = want
            root._scanStarting = want && !target.discovering ? target : null
        }
    }
    property var _scanStarting: null
    Connections {
        target: root.adapter
        function onDiscoveringChanged() {
            if (root._scanRequested || root._scanStarting) _scanSync.restart()
        }
    }

    onAdapterChanged: {
        root._rfkillGeneration++
        root._switchOff = false
        root._clearUnblock()
        Qt.callLater(root.refreshBlockState)
        root.abandonAttempt()
        _scanSync.restart()
    }

    Timer {
        id: _scanSync
        interval: 0
        onTriggered: root._syncDiscovery(root.adapter)
    }

    // BlueZ signals a refused connect or pair only by dropping back to idle, so an attempt is tracked until it lands
    property string errorAddr: ""
    property string errorKind: ""
    property string _pendingAddr: ""
    property string _pendingKind: ""
    property bool   _pendingStarted: false
    // only undo pairable when this service raised it. An adapter already made pairable by the user or another tool belongs to that owner
    property var    _pairableAdapter: null
    property int    _pairableTimeoutWas: 0
    // include every passkey extension: a pairing can legitimately last three minutes. BlueZ still expires pairability if the shell dies mid-attempt
    readonly property int _attemptGuardMs: 20000
    readonly property int _maxPairGuardExtensions: 8
    readonly property int _maxConnectGuardExtensions: 2
    readonly property int _pairableTimeoutSec:
        Math.ceil(root._attemptGuardMs * (root._maxPairGuardExtensions + 2) / 1000)

    function _deviceAt(address: string): var {
        return address === "" ? null : root.allDevices.find(d => d && d.address === address) ?? null
    }
    readonly property var _pendingDevice: root._deviceAt(root._pendingAddr)
    readonly property int  _pendingState:     root._pendingDevice ? root._pendingDevice.state : -1
    readonly property bool _pendingConnected: root._pendingDevice ? !!root._pendingDevice.connected : false
    readonly property bool _pendingPaired:    root._pendingDevice ? !!root._pendingDevice.paired : false
    readonly property bool _pendingPairing:   root._pendingDevice ? !!root._pendingDevice.pairing : false

    on_PendingStateChanged:     root._queueSettle()
    on_PendingConnectedChanged: root._queueSettle()
    on_PendingPairedChanged:    root._queueSettle()
    on_PendingPairingChanged:   root._queueSettle()

    // one BlueZ update moves several of these at once, and settling inside the change pass
    // re-enters _pendingState's own binding; coalesce to one settle after the pass
    property bool _settleQueued: false
    function _queueSettle(): void {
        if (root._settleQueued) return
        root._settleQueued = true
        Qt.callLater(root._settleNow)
    }

    function _settleNow(): void {
        root._settleQueued = false
        root._settlePending()
    }

    // started guards the gap before BlueZ moves the device, which would otherwise read as an instant failure
    function _attemptOutcome(kind: string, started: bool, connected: bool, paired: bool,
                             pairing: bool, state: int): string {
        if (kind === "pair") {
            // bluez can publish Paired while the Pair call still has service discovery to finish
            if (pairing) return ""
            if (paired) return "ok"
            return started ? "failed" : ""
        }
        if (connected) return "ok"
        if (state === Bt.BluetoothDeviceState.Connecting) return ""
        return started ? "failed" : ""
    }

    function clearError(): void {
        root.errorAddr = ""
        root.errorKind = ""
    }

    // a device that failed here and then came up another way, reconnecting itself or paired by another
    // manager, is no longer failed: its row kept the mark and the retry hint while it worked
    readonly property bool _errorResolved: {
        if (root.errorAddr === "") return false
        const d = root.allDevices.find(d => d && d.address === root.errorAddr)
        return !!d && (root.errorKind === "pair" ? d.paired === true : d.connected === true)
    }
    // a tick later: clearing inside the change would rewrite the address this binding reads
    on_ErrorResolvedChanged: if (root._errorResolved) Qt.callLater(root._clearResolvedError)
    function _clearResolvedError(): void {
        if (root._errorResolved) root.clearError()
    }

    function abandonAttempt(): void {
        root._endAttempt()
        root.clearError()
    }

    // on the row while a list is open; with none, in a notification, not as a stale mark on the next open
    function _failAttempt(): void {
        if (root._scanRequests.active) {
            root.errorAddr = root._pendingAddr
            root.errorKind = root._pendingKind
            root._askReason(root._pendingDevice)
        } else {
            const name = SafeText.singleLineText(root._pendingDevice?.name || "the device", 128)
            SystemAlerts.send((root._pendingKind === "pair" ? "Could not pair " : "Could not connect to ") + name,
                "Check that it is on and in range, then click to try again.", "normal", "bluetooth-symbolic", "home:bt")
        }
        root._endAttempt()
    }

    // Quickshell logs BlueZ's reason for a refused connect and keeps it from QML, so a paired device that failed is asked
    // once more through busctl, which prints it. "key" is a device that forgot this computer, as headphones do once
    // they pair with the other system on it: only pairing again helps
    function _askReason(device): void {
        if (root.errorKind !== "connect" || !device || !device.paired
                || !SystemTools.hasBusctl || !SystemTools.writesDevices) return
        _reason.address = root.errorAddr
        _reason.exec(["busctl", "--system", "--timeout=15", "call", "org.bluez", device.dbusPath, "org.bluez.Device1", "Connect"])
    }
    // BlueZ turns away a second connect while this one runs, so until then the device is still being tried
    readonly property string askingAddr: _reason.running ? _reason.address : ""
    function _reasonRead(address: string, reply: string): void {
        if (root.errorAddr === address && root.errorKind === "connect" && /connection-key-missing/.test(reply)) root.errorKind = "key"
    }
    BoundedProcess {
        id: _reason
        property string address: ""
        timeoutMs: 20000
        stderr: StdioCollector { id: _reasonOut }
        onExited: root._reasonRead(_reason.address, _reasonOut.text)
    }

    // the dead key goes first, and BlueZ drops the device with it: pair once the open list's scan finds it anew
    property var _forgotten: null
    function pairAgain(address: string): void {
        root._act(address, d => {
            root.forgetDevice(address)
            root._forgotten = d
            root.errorAddr = address
            root.errorKind = "again"
        })
    }
    readonly property bool _foundAgain: {
        const d = root.errorKind === "again" ? root._deviceAt(root.errorAddr) : null
        return !!d && d !== root._forgotten && !d.paired
    }
    on_FoundAgainChanged: if (root._foundAgain) Qt.callLater(root._pairFound)
    function _pairFound(): void { if (root._foundAgain) root.pairDevice(root.errorAddr) }

    function _beginAttempt(address: string, kind: string): void {
        root._armPairable(kind === "pair" ? root.adapter : null)
        root.clearError()
        root._pendingAddr = address
        root._pendingKind = kind
        root._pendingStarted = false
        root._guardExtensions = 0
        _attemptGuard.restart()
    }

    function _armPairable(target): void {
        root._restorePairable()
        if (!target || target.pairable) return
        root._pairableTimeoutWas = target.pairableTimeout
        target.pairableTimeout = root._pairableTimeoutSec
        target.pairable = true
        root._pairableAdapter = target
    }

    function _restorePairable(): void {
        const owned = root._pairableAdapter
        root._pairableAdapter = null
        if (!owned) return
        owned.pairable = false
        owned.pairableTimeout = root._pairableTimeoutWas
    }

    function _endAttempt(): void {
        _attemptGuard.stop()
        root._pendingAddr = ""
        root._pendingKind = ""
        root._pendingStarted = false
        root._restorePairable()
    }

    function _settlePending(): void {
        if (root._pendingAddr === "") return
        if (root._pendingKind === "pair") {
            if (root._pendingPairing) root._pendingStarted = true
        } else if (root._pendingState === Bt.BluetoothDeviceState.Connecting) {
            root._pendingStarted = true
        }

        const outcome = root._attemptOutcome(root._pendingKind, root._pendingStarted,
            root._pendingConnected, root._pendingPaired, root._pendingPairing, root._pendingState)
        if (outcome === "") return
        if (outcome === "failed") { root._failAttempt(); return }
        const device = root._pendingDevice
        const paired = root._pendingKind === "pair"
        root._endAttempt()
        root._trustDevice(device, paired)
    }

    // an untrusted device is refused when it reconnects by itself later; a pairing made by
    // another tool, or before pairing trusted, is trusted on its next connect from here
    function _trustDevice(device, connect: bool): void {
        if (!device || !device.paired) return
        if (!device.trusted) device.trusted = true
        if (connect && !device.connected) root.connectDevice(device.address)
    }

    // a device connected by another tool (blueman, bluetoothctl) is trusted too, or its own reconnects stay refused.
    // probes and the update smoke test share the real system bus, so a sandbox never writes device state:
    // power, connections, pairing and forgetting all check SystemTools.writesDevices, and trust is held here
    readonly property bool _sandboxed: Quickshell.env("SILERE_SANDBOX") === "1"
    function _trustConnected(devices): void {
        for (let i = 0; i < devices.length; i++)
            if (devices[i] && devices[i].connected) root._trustDevice(devices[i], false)
    }
    readonly property var _untrustedConnected: root._sandboxed ? [] : allDevices.filter(d => d && d.connected && d.paired && !d.trusted)
    on_UntrustedConnectedChanged: Qt.callLater(root._trustConnected, root._untrustedConnected)
    Component.onCompleted: {
        root._trustConnected(root._untrustedConnected)
        root.refreshBlockState()
    }

    property int _guardExtensions: 0

    function _extendAttemptGuard(kind: string, pairing: bool, state: int,
                                 extensions: int): bool {
        if (kind === "pair") return pairing && extensions < root._maxPairGuardExtensions
        // bluez can outlast one guard interval connecting a paired device; wait while it reports progress
        return kind === "connect" && state === Bt.BluetoothDeviceState.Connecting
            && extensions < root._maxConnectGuardExtensions
    }

    // an attempt that never moves the device would otherwise hold the row on its in-progress label forever
    Timer {
        id: _attemptGuard
        interval: root._attemptGuardMs
        onTriggered: {
            if (root._pendingAddr === "") return
            // a passkey pairing can sit in progress well past 20s; that is not a stalled
            // attempt. Bounded, though: a BlueZ that never clears `pairing` must not hold
            // the row on "Pairing…" with no way out
            if (root._extendAttemptGuard(root._pendingKind, root._pendingPairing,
                    root._pendingState, root._guardExtensions)) {
                root._guardExtensions++
                restart()
                return
            }
            root._failAttempt()
        }
    }

    // by address through the raw allDevices array, to reach the live C++ object, not a sorted JS copy
    function _act(address: string, action): void {
        const device = SystemTools.writesDevices ? root._deviceAt(address) : null
        if (device) action(device)
    }
    function connectDevice(address: string): void { root._act(address, d => { root._beginAttempt(address, "connect"); d.connect() }) }
    function pairDevice(address: string): void { root._act(address, d => { root._beginAttempt(address, "pair"); d.pair() }) }
    function disconnectDevice(address: string): void { root._act(address, d => { root._clearDeviceAttempt(address); d.disconnect() }) }
    function cancelPair(address: string): void { root._act(address, d => { root._clearDeviceAttempt(address); d.cancelPair() }) }
    function forgetDevice(address: string): void { root._act(address, d => { root._clearDeviceAttempt(address); d.forget() }) }

    // a timed-out attempt is over even if bluez still reports the device as connecting, so
    // the row has to offer another try instead of holding its in-progress label
    function deviceBusy(state, pairing: bool, failed: bool): bool {
        if (pairing) return false
        return state === Bt.BluetoothDeviceState.Disconnecting
            || (state === Bt.BluetoothDeviceState.Connecting && !failed)
    }

    function _clearDeviceAttempt(address: string): void {
        if (root._pendingAddr === address) root._endAttempt()
        if (root.errorAddr === address) root.clearError()
    }
}
