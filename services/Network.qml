pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../config"

Singleton {
    id: root

    readonly property bool toolAvailable: Iwd.running || Networking.backend !== NetworkBackendType.None
    readonly property var _devices: Iwd.running ? Iwd.devices : Networking.devices.values || []

    // NetworkManager routes over a live wired link before Wi-Fi, so ranking Wi-Fi first named
    // the idle interface on a docked laptop and sampled it for the traffic readout.
    // hasLink is wired-only and absent on other backends: unknown counts as up
    function _linkPriority(wired: bool, hasLink): int {
        if (!wired) return 2
        return hasLink === false ? 1 : 3
    }

    function linkStateFor(devices): var {
        let best = null
        let wifiLink = null
        let hasWifi = false

        for (let i = 0; i < devices.length; i++) {
            const device = devices[i]
            if (!device) continue

            const wifi = device.type === DeviceType.Wifi
            const wired = device.type === DeviceType.Wired
            if (wifi) hasWifi = true
            if (!wifi && !wired) continue

            let network = null
            if (wifi) {
                const networks = device.networks ? (device.networks.values || []) : []
                for (let j = 0; j < networks.length; j++) {
                    if (networks[j] && networks[j].connected) {
                        network = networks[j]
                        break
                    }
                }
            } else {
                network = device.network
            }

            const connected = device.connected || (network && network.connected)
            if (!connected) continue
            const priority = root._linkPriority(wired, device.hasLink)
            const link = { device: device, network: network, wifi: wifi, priority: priority }
            if (!best || priority > best.priority)
                best = link
            if (wifi && (!wifiLink || (!wifiLink.network && network))) wifiLink = link
        }

        return { best: best, wifiLink: wifiLink, hasWifi: hasWifi }
    }

    readonly property var _linkState: root.linkStateFor(root._devices)
    readonly property bool _rawAvailable: toolAvailable && _devices.length > 0
    // the device model empties for a frame while NetworkManager re-enumerates (vpn up/down, resume)
    property bool available: false
    on_RawAvailableChanged: {
        if (root._rawAvailable) { _availableGrace.stop(); root.available = true }
        else if (root.available) _availableGrace.restart()
    }
    Timer {
        id: _availableGrace
        interval: 2500
        onTriggered: root.available = root._rawAvailable
    }
    Component.onCompleted: {
        root.available = root._rawAvailable
        if (root._rawConnectivityIssue.length > 0) _issueSettle.restart()
        root._publishWifiNetworks(root._wifiCandidate)
    }
    readonly property bool connected: _linkState.best !== null
    readonly property bool isWifi: connected && _linkState.best.wifi
    // a drop with the radio off was meant only if Wi-Fi carried the link, not a docked laptop's cable
    property bool lastLinkWifi: true
    function radioOffFor(hasWifi: bool, wifiOn: bool, hardBlocked: bool, lastWifi: bool): bool {
        return hasWifi && (!wifiOn || hardBlocked) && lastWifi
    }
    // one rule for the pill and the underline, which each kept their own and disagreed on a hardware switch
    readonly property bool radioOff: root.radioOffFor(hasWifiDevice, wifiEnabled, wifiHardBlocked, lastLinkWifi)
    onIsWifiChanged: if (connected) lastLinkWifi = isWifi
    onConnectedChanged: if (connected) lastLinkWifi = isWifi
    readonly property bool hasWifiDevice: _linkState.hasWifi
    readonly property bool wifiConnected: _linkState.wifiLink !== null
    readonly property string wifiConnectionName: root._networkName(_linkState.wifiLink?.network)
    readonly property int wifiSignalStrength: root._signalPercent(_linkState.wifiLink?.network)
    function _networkName(network): string {
        return network ? SafeText.singleLineText(network.name, 128) : ""
    }
    readonly property string connectionName: root._networkName(_linkState.best?.network)
    readonly property string deviceName: {
        const best = _linkState.best
        return best && best.device ? (best.device.name || "") : ""
    }
    // NetworkManager's default profile names and systemd's interface names (eno1, ens3, enp2s0, enx<mac>, end0, eth0)
    function genericWiredName(name: string): bool {
        return /^(ethernet|wired connection [0-9]+|(en[dops]|eth)[0-9][0-9a-z]*|enx[0-9a-f]{12})$/i.test(name)
    }
    function linkSpeedText(megabits: real): string {
        return !(megabits > 0) ? "" : megabits >= 1000 ? megabits / 1000 + " Gb/s" : megabits + " Mb/s"
    }
    // a cable's line in Home and the dropdown: the name someone gave it, or that it is connected, and how fast it runs
    readonly property string wiredText: !connected || isWifi ? ""
        : [genericWiredName(connectionName) || !connectionName ? "Connected" : connectionName,
            linkSpeedText(_linkState.best.device.linkSpeed)].filter(part => part).join(" · ")
    readonly property string deviceType: connected ? (isWifi ? "wifi" : "ethernet") : ""
    readonly property bool wifiEnabled: Iwd.running ? Iwd.powered : Networking.wifiEnabled
    // rfkill's hard block: the radio cannot come back until the hardware switch does,
    // so writing wifiEnabled is refused and every retry looks like nothing happening
    readonly property bool wifiHardBlocked: toolAvailable && !Iwd.running && hasWifiDevice
        && !Networking.wifiHardwareEnabled
    function _signalPercent(network): int {
        return network ? Math.round(Math.max(0, Math.min(1, network.signalStrength || 0)) * 100) : 0
    }
    readonly property int signalStrength: root.isWifi ? root._signalPercent(root._linkState.best.network) : 0

    property var _vpnState: ({ active: false, name: "", uuid: "" })
    readonly property bool hasVpn: _vpnState.active === true
    readonly property string vpnName: _vpnState.name || ""
    property string vpnAddress: ""
    property string _vpnAddressFor: ""
    property bool _vpnRefreshPending: false
    // the Home page lists the VPN too, so a hidden network pill must not hide the tunnel there
    readonly property bool _vpnWanted: !Idle.isIdle && available && !Iwd.running
        && ((ShellSettings.barShowNetwork && !Motion.barCovered) || MenuState.homeActive || root._vpnWatched) && SystemTools.hasNmcli
    // one that was up is watched until it is known why it went, whatever shows it
    readonly property bool _vpnWatched: root._vpnState.saved === true || root._vpnLost.length > 0

    function signalTier(s: int): int {
        return s > 75 ? 3 : s > 50 ? 2 : s > 25 ? 1 : 0
    }

    function signalGlyph(s: int): string {
        return ["󰤟", "󰤢", "󰤥", "󰤨"][signalTier(s)]
    }

    // the bar holds its tier until the signal is 5 points past a step: one wavering between 50 and 51 swapped the glyph
    // every few seconds. Under 0 is no tier yet, so a new link shows its own
    function heldSignalTier(held: int, s: int): int {
        if (held < 0) return signalTier(s)
        const up = signalTier(s - 5)
        const down = signalTier(s + 5)
        return held < up ? up : held > down ? down : held
    }
    property int _barTier: -1
    onSignalStrengthChanged: root._barTier = root.signalStrength > 0 ? root.heldSignalTier(root._barTier, root.signalStrength) : -1

    // off a network is not off the radio: a struck fan said Wi-Fi was off while Home showed it on and searching,
    // and a desktop with no Wi-Fi card drew a fan for its unplugged cable
    readonly property string offlineIcon: !hasWifiDevice ? "󰈂" : wifiEnabled && !wifiHardBlocked ? "󰤯"
        : lastLinkWifi ? "󰤭" : "󰈂"
    readonly property string underlyingIcon: {
        if (!connected) return offlineIcon
        if (isWifi) return root._barTier < 0 ? signalGlyph(signalStrength) : ["󰤟", "󰤢", "󰤥", "󰤨"][root._barTier]
        return "󰈀"
    }

    readonly property string icon: {
        if (!connected) return offlineIcon
        if (connectivityIssue.length > 0) return issueGlyph(isWifi, signalStrength)
        if (hasVpn) return "󰦝"
        return underlyingIcon
    }

    // NetworkManager fetches a known page itself: a portal answers it with a sign-in page, a dead uplink not at all
    function connectivityIssueFor(linked: bool, state: int): string {
        if (!linked) return ""
        if (state === NetworkConnectivity.Portal) return "portal"
        if (state === NetworkConnectivity.Limited) return "limited"
        return ""
    }

    function issueGlyph(wifi: bool, strength: int): string {
        return wifi ? ["󰤠", "󰤣", "󰤦", "󰤩"][signalTier(strength)] : "󰪎"
    }

    readonly property string _rawConnectivityIssue: toolAvailable
        ? connectivityIssueFor(connected, Networking.connectivity) : ""
    // held briefly so a network that is still coming up never flashes a warning
    property string connectivityIssue: ""
    on_RawConnectivityIssueChanged: {
        if (root._rawConnectivityIssue.length === 0) {
            _issueSettle.stop()
            root.connectivityIssue = ""
        } else _issueSettle.restart()
    }
    Timer {
        id: _issueSettle
        interval: 2000
        onTriggered: root.connectivityIssue = root._rawConnectivityIssue
    }
    readonly property bool signInNeeded: connectivityIssue === "portal"
    readonly property string connectivityText: connectivityIssue === "portal" ? "Sign in needed"
        : connectivityIssue === "limited" ? "No internet" : ""

    function recheckInternet(): void {
        if (root.toolAvailable && Networking.canCheckConnectivity) Networking.checkConnectivity()
    }
    // NetworkManager backs off to one check every five minutes, so a finished sign-in would otherwise show late; only
    // while something shows it. "No internet" is asked about for five minutes, then with Home open: on a LAN-only
    // network, or one that blocks the check host, the bar's pill alone had it asked every 30 s all day
    property int _limitedRechecks: 0
    onConnectivityIssueChanged: root._limitedRechecks = 0
    Timer {
        interval: 30000
        repeat: true
        running: root.connectivityIssue.length > 0 && !Idle.isIdle
            && ((ShellSettings.barShowNetwork && !Motion.barCovered) || MenuState.homeActive)
            && (root.connectivityIssue !== "limited" || MenuState.homeActive || root._limitedRechecks < 10)
        onTriggered: {
            if (root.connectivityIssue === "limited") root._limitedRechecks++
            root.recheckInternet()
        }
    }
    Connections {
        target: MenuState
        function onOpenChanged() { if (MenuState.open && root.connectivityIssue.length > 0) root.recheckInternet() }
    }

    readonly property bool canOpenSignIn: SystemTools.hasBusctl && SystemTools.hasXdgOpen
    // the check page is plain http, so opening it is what lets the portal redirect to its sign-in page
    function openSignIn(): void {
        if (!root.canOpenSignIn) return
        Compositor.launch(["sh", "-c", "u=$(busctl --system --timeout=2 get-property org.freedesktop.NetworkManager "
            + "/org/freedesktop/NetworkManager org.freedesktop.NetworkManager ConnectivityCheckUri "
            + "| sed -n 's/^s \"\\(http[^\"]*\\)\"$/\\1/p'); [ -n \"$u\" ] && exec xdg-open \"$u\""])
    }

    function toggleWifi(): void {
        if (!toolAvailable || !hasWifiDevice || wifiHardBlocked || !SystemTools.writesDevices) return
        if (Iwd.running) Iwd.setPowered(!root.wifiEnabled)
        else Networking.wifiEnabled = !Networking.wifiEnabled
    }

    property bool _scannerWanted: false
    readonly property RequestSet _scanRequests: RequestSet {}

    function requestWifiScan(owner, wanted: bool): void {
        if (!owner) return
        const wasActive = root._scanRequests.active
        root._scanRequests.set(owner, wanted)
        if (wanted && (!wasActive || !root._scannerWanted)) root.scanWifi()
        else if (wasActive && !root._scanRequests.active) root.clearWifiScan()
    }

    property string wifiConnecting: ""
    property string wifiError: ""
    property int wifiErrorReason: ConnectionFailReason.Unknown
    readonly property bool _wifiKeyRefused: wifiError.length > 0
        && (wifiErrorReason === ConnectionFailReason.NoSecrets
            || wifiErrorReason === ConnectionFailReason.WifiAuthTimeout
            || wifiErrorReason === ConnectionFailReason.WifiClientFailed)
    // the kernel was replaced under the running one and took the module that encrypts Wi-Fi with it: every join then
    // fails as a wrong password does, on any network, until a restart. A retype would only put a guess over the right key
    property bool wifiNeedsRestart: false
    // the saved profile's key is the thing that is wrong, so the row has to offer a retype
    readonly property bool wifiErrorNeedsSecret: _wifiKeyRefused && !wifiNeedsRestart
    // NetworkManager reports a mistyped key as NoSecrets, so that reads as a wrong password too
    readonly property string wifiErrorText: wifiError.length === 0 ? ""
        : wifiErrorNeedsSecret ? (root.keyKeptElsewhere(root._findWifiNetwork(root.wifiError)) ? "Password needed" : "Wrong password")
        : _wifiKeyRefused ? "Restart first"
        : wifiErrorReason !== ConnectionFailReason.WifiNetworkLost ? "Failed" : wifiError === hiddenName ? "Not found" : "Out of range"
    property var _pendingNetwork: null
    property string _firstJoin: ""

    function _applyScannerState(devices, enabled: bool): void {
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i]
            if (device && device.type === DeviceType.Wifi && device.scannerEnabled !== enabled)
                device.scannerEnabled = enabled
        }
    }

    function _syncScanner(): void {
        root._applyScannerState(root._devices, root._scannerWanted && root.toolAvailable && root.wifiEnabled)
    }

    // adding or replacing an adapter does not necessarily change hasWifiDevice.
    // Read the latest demand after enumeration settles, so closing the picker
    // before this callback runs cannot restart discovery
    on_DevicesChanged: if (root._scannerWanted) Qt.callLater(root._syncScanner)

    // Quickshell asks for a fresh scan every 10 s while a scanner is on
    function scanWifi(): void {
        if (!toolAvailable || !wifiEnabled || !hasWifiDevice) {
            clearWifiScan()
            return
        }
        _scannerWanted = true
        root._syncScanner()
    }

    function clearWifiScan(): void {
        _scannerWanted = false
        root._syncScanner()
        // NetworkManager keeps the profile a first join made, though its password was refused: left there, the list offered
        // it as saved and joined with the wrong key
        if (wifiError.length > 0 && wifiError === _firstJoin && wifiErrorReason === ConnectionFailReason.NoSecrets && !wifiNeedsRestart)
            root.forgetWifi(wifiError)
        if (wifiConnecting !== _firstJoin) _firstJoin = ""
        if (wifiConnecting !== hiddenName) hiddenName = ""
        wifiError = ""
        wifiErrorReason = ConnectionFailReason.Unknown
    }

    function clearWifiError(): void {
        if (wifiError.length > 0) wifiError = ""
        wifiErrorReason = ConnectionFailReason.Unknown
    }

    // one ssid, many bssids: a saved profile beats a stronger unknown ap, or the row offers a key it cannot use
    function _preferWifiNetwork(candidate, current): bool {
        if (!current) return true
        if (!!candidate.connected !== !!current.connected) return !!candidate.connected
        if (!!candidate.known !== !!current.known) return !!candidate.known
        return Number(candidate.signalStrength || 0) > Number(current.signalStrength || 0)
    }

    // by the tier the row draws, not the raw percentage: signal drifts a few points between scans and neighbouring networks traded places under the pointer
    function _compareWifi(A, B): int {
        if (A.active !== B.active) return A.active ? -1 : 1
        // a saved network joins without a password, so it outranks a stronger stranger
        if (!!A.known !== !!B.known) return A.known ? -1 : 1
        const tier = signalTier(B.signal) - signalTier(A.signal)
        return tier !== 0 ? tier : A.ssid.localeCompare(B.ssid)
    }

    // Quickshell lists every saved profile, in range or not (signal 0); joining one out of range only times out. A saved
    // network that hides reads 0 as well, so it is offered while one that hides is near
    function _wifiInRange(network): bool {
        return !network.known || network.connected || network.stateChanging || Number(network.signalStrength || 0) > 0
            || (root.hiddenNearby && (network.nmSettings ?? []).some(s => s?.read()["802-11-wireless"]?.hidden === true))
    }

    function _wifiList(linkedOnly: bool): var {
        // SSIDs are external strings: a normal object loses names such as "constructor" and lets "__proto__" alter the lookup prototype
        const bySsid = Object.create(null)
        const order = []
        const devices = root._devices

        for (let i = 0; i < devices.length; i++) {
            const device = devices[i]
            if (!device || device.type !== DeviceType.Wifi || !device.networks) continue
            const networks = device.networks.values || []
            for (let j = 0; j < networks.length; j++) {
                const network = networks[j]
                const ssid = network ? String(network.name || "") : ""
                if (!network || ssid.length === 0 || !root._wifiInRange(network) || (linkedOnly && !network.connected)) continue
                const signal = Math.round(Math.max(0, Math.min(1, network.signalStrength || 0)) * 100)
                const existing = bySsid[ssid]
                if (existing && !root._preferWifiNetwork(network, existing.network)) continue
                const security = network.security
                const passwordless = root.wifiPasswordless(security)
                // connectWithPsk accepts only these three; every other secured type has to join from a stored profile or not at all
                const psk = security === WifiSecurityType.WpaPsk
                    || security === WifiSecurityType.Wpa2Psk
                    || security === WifiSecurityType.Sae
                bySsid[ssid] = {
                    network: network,
                    ssid: ssid,
                    label: SafeText.singleLineText(ssid, 128) || "Unnamed network",
                    signal: signal,
                    secured: !passwordless,
                    psk: psk,
                    passwordless: passwordless,
                    profileOnly: !passwordless && !psk,
                    active: network.connected,
                    known: network.known
                }
                if (!existing) order.push(ssid)
            }
        }

        const typed = linkedOnly ? "" : root.hiddenName
        if (typed.length > 0 && !bySsid[typed]) {
            bySsid[typed] = { ssid: typed, label: SafeText.singleLineText(typed, 128), signal: 0, secured: true, psk: true,
                passwordless: false, profileOnly: false, active: false, known: false, hidden: true }
            order.push(typed)
        }

        order.sort((a, b) => root._compareWifi(bySsid[a], bySsid[b]))
        // the row draws a tier, never the percentage: publishing the raw signal changed the
        // list's content every few seconds, and one changed entry rebuilds every delegate
        return order.map(ssid => {
            const entry = bySsid[ssid]
            return {
                ssid: entry.ssid,
                label: entry.label,
                glyph: signalGlyph(entry.signal),
                secured: entry.secured,
                psk: entry.psk,
                passwordless: entry.passwordless,
                profileOnly: entry.profileOnly,
                active: entry.active,
                known: entry.known,
                hidden: entry.hidden === true
            }
        })
    }

    // signal percentages drift far more often than the glyph tiers the menu shows;
    // holding the array stops ListView rebuilding every row for an invisible change
    property var _publishedWifiNetworks: []
    readonly property var wifiNetworks: _publishedWifiNetworks
    readonly property var _wifiCandidate: _scannerWanted ? _wifiList(false) : []

    // held by the logic probe while its fixture list stands: the machine's own access points re-publish on any signal
    // change, and one landing mid-check replaced the fixture (Wi-Fi focus checks failed in cold runs of a fresh tree)
    property bool _wifiFixture: false
    on_WifiFixtureChanged: if (!root._wifiFixture) root._publishWifiNetworks(root._wifiCandidate)
    function _publishWifiNetworks(candidate): bool {
        if (root._wifiFixture) return false
        const next = Array.isArray(candidate) ? candidate : []
        if (JSON.stringify(root._publishedWifiNetworks) === JSON.stringify(next)) return false
        root._publishedWifiNetworks = next
        return true
    }

    // the scan starts just after a list opens: the network in use shows meanwhile, not "Searching"
    function showLinkedWifi(): void {
        if (root._publishedWifiNetworks.length === 0) root._publishWifiNetworks(root._wifiList(true))
    }

    // a closed list keeps its rows for the next open, until the link changes
    on_WifiCandidateChanged: if (root._scannerWanted) root._publishWifiNetworks(root._wifiCandidate)
    function _findWifiNetwork(ssid: string): var {
        const devices = root._devices
        let best = null
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i]
            if (!device || device.type !== DeviceType.Wifi || !device.networks) continue
            const networks = device.networks.values || []
            for (let j = 0; j < networks.length; j++) {
                const network = networks[j]
                if (!network || network.name !== ssid) continue
                if (root._preferWifiNetwork(network, best)) best = network
            }
        }
        return best
    }

    // the running kernel's modules are gone and this one was never loaded; exit 3 says so
    readonly property string _cipherScript: '[ -d "$1/$(cat /proc/sys/kernel/osrelease)/kernel" ] || [ -z "$(ls -A "$1" 2>/dev/null)" ] '
        + '|| grep -q "^ccm " "$2" || exit 3'
    BoundedProcess {
        id: _cipherCheck
        timeoutMs: 3000
        command: ["sh", "-c", root._cipherScript, "silere-wifi-check", "/usr/lib/modules", "/proc/modules"]
        onExited: code => {
            root.wifiNeedsRestart = code === 3 && !timedOut
            root._tellJoinFailed()
            if (root.wifiErrorNeedsSecret) root.wifiKeyAsked(root.wifiError)
        }
    }
    // a key was refused and it is the key that is wrong: the open list asks for another where it stands
    signal wifiKeyAsked(string ssid)

    function _finishWifi(success: bool, reason: int): void {
        _connectTimeout.stop()
        if (success) {
            wifiNeedsRestart = false
            _firstJoin = ""
            _hiddenMade = ""
        }
        if (!success && wifiConnecting.length > 0) {
            root._dropHidden()
            wifiError = wifiConnecting
            wifiErrorReason = reason
            if (!_wifiKeyRefused) root._tellJoinFailed()
            else if (!_cipherCheck.running) _cipherCheck.running = true
        } else if (success) {
            wifiError = ""
            wifiErrorReason = ConnectionFailReason.Unknown
        }
        if (success || !_scannerWanted) hiddenName = ""
        wifiConnecting = ""
        _pendingNetwork = null
    }

    // a join takes up to 40 seconds, so its list is often closed by then: a card says it failed, unless a list or Home does.
    // [summary, body], or null
    function joinCard(): var {
        if (root.wifiError.length === 0 || root._scanRequests.active || MenuState.homeActive) return null
        const why = root.wifiErrorText === "Failed" ? "" : root.wifiErrorText + ". "
        return ["Could not connect to " + SafeText.singleLineText(root.wifiError, 128), root.wifiErrorText === "Restart first"
            ? "An update replaced the running kernel. Wi-Fi connects again after a restart." : why + "Click to try again."]
    }
    function _tellJoinFailed(): void {
        const card = root.joinCard()
        if (card) SystemAlerts.send(card[0], card[1], "normal", "network-wireless-symbolic", "home:wifi")
    }

    // a same-name network already linked when the connect began proves nothing about the new link
    property bool _wifiNameWasLinked: false
    function _acceptWifiLink(network): bool {
        if (root.wifiConnecting.length === 0 || root._wifiNameWasLinked || !network || !network.connected
                || network.name !== root.wifiConnecting) return false
        root._finishWifi(true, ConnectionFailReason.Unknown)
        return true
    }

    // a rescan can replace the access point object mid-connect, so success is also read from the live list
    function _settleWifiLink(): bool {
        if (root.wifiConnecting.length === 0) return false
        return root._acceptWifiLink(root._findWifiNetwork(root.wifiConnecting))
    }

    // disabling Wi-Fi tears down the backend-side request. Clear our local
    // request too, otherwise its timeout reports a stale failure after Wi-Fi
    // has already been turned off
    function _cancelWifiConnect(): void {
        root._dropHidden()
        hiddenName = ""
        _connectTimeout.stop()
        wifiConnecting = ""
        wifiErrorReason = ConnectionFailReason.Unknown
        _pendingNetwork = null
        _rekeyed = null
    }

    function connectWifi(ssid: string, password: string): void {
        if (!toolAvailable || ssid.length === 0 || !SystemTools.writesDevices) return
        const network = _findWifiNetwork(ssid)
        if (ssid === hiddenName && !network?.known) {
            root._joinHidden(ssid, password)
            return
        }
        const security = network ? network.security : WifiSecurityType.Unknown
        const psk = security === WifiSecurityType.WpaPsk
            || security === WifiSecurityType.Wpa2Psk
            || security === WifiSecurityType.Sae
        // a network that left while its password was typed; NetworkManager refuses a malformed key without a failure event
        if (!network || (password && psk && security !== WifiSecurityType.Sae && root.pskRefused(password))) {
            wifiError = ssid
            wifiErrorReason = network ? ConnectionFailReason.NoSecrets : ConnectionFailReason.WifiNetworkLost
            return
        }

        wifiError = ""
        wifiErrorReason = ConnectionFailReason.Unknown
        if (!network.known) _firstJoin = ssid
        wifiConnecting = ssid
        _wifiNameWasLinked = network.connected
        _pendingNetwork = network
        _rekeyed = null
        _connectTimeout.extended = false
        _connectTimeout.restart()
        const profile = password && psk ? root.keyKeptElsewhere(network) : null
        if (profile) {
            root._rekeyed = profile
            profile.write({ "802-11-wireless-security": { "psk": password, "psk-flags": null } })
        } else if (password && psk) network.connectWithPsk(password)
        else network.connect()
    }

    // a profile can leave its key to the user's wallet (Plasma's "for this user only") or to a prompt at each join. With
    // no agent running to ask, NetworkManager turned even the right key down, for good: one typed here goes into the profile
    function keyKeptElsewhere(network): var {
        return (network?.nmSettings ?? []).find(s => (Number(s?.read()["802-11-wireless-security"]?.["psk-flags"]) & 3) > 0) ?? null
    }
    property var _rekeyed: null
    Connections {
        target: root._rekeyed
        function onSettingsChanged() {
            const profile = root._rekeyed
            root._rekeyed = null
            if (root._pendingNetwork) root._pendingNetwork.connectWithSettings(profile)
        }
    }

    // a network that sends no name is never listed, so the name typed for one stands in the list as a row. It joins from a
    // profile that says it hides: NetworkManager asks for it by that name now and at every login. The key goes in
    // after, over D-Bus, as nmcli would take it only where any user can read it
    property string hiddenName: ""
    property bool hiddenNearby: false
    property string _hiddenKey: ""
    // the join that made a profile takes it back when it fails; one saved before stays
    property string _hiddenMade: ""
    property string _hiddenAdded: ""
    readonly property var _hiddenProfile: _hiddenAdded.length === 0 ? null : (_findWifiNetwork(_hiddenAdded)?.nmSettings ?? [])[0] ?? null

    function _joinHidden(ssid: string, key: string): void {
        if (_hiddenAdd.running) return
        wifiError = ""
        wifiErrorReason = ConnectionFailReason.Unknown
        if (key.length > 0 && root.pskRefused(key)) {
            wifiError = ssid
            wifiErrorReason = ConnectionFailReason.NoSecrets
            return
        }
        _hiddenKey = key
        _hiddenMade = ssid
        wifiConnecting = ssid
        _wifiNameWasLinked = false
        _connectTimeout.extended = false
        _connectTimeout.restart()
        _hiddenAdd.command = root.hiddenProfileCommand(ssid, key.length > 0)
        _hiddenAdd.running = true
    }
    // off autoconnect until the key is in, or NetworkManager tries it without one. wpa-psk is WPA2 and WPA3 alike
    function hiddenProfileCommand(ssid: string, secured: bool): var {
        return ["nmcli", "connection", "add", "type", "wifi", "con-name", ssid, "ssid", ssid, "802-11-wireless.hidden", "yes",
            "connection.autoconnect", "no"].concat(secured ? ["802-11-wireless-security.key-mgmt", "wpa-psk"] : [])
    }
    function _dropHidden(): void {
        if (_hiddenMade.length === 0) return
        _hiddenAdd.running = false
        _hiddenAdded = ""
        _hiddenKey = ""
        _rekeyed = null
        root._findWifiNetwork(_hiddenMade)?.forget()
        _hiddenMade = ""
    }
    on_HiddenProfileChanged: if (root._hiddenProfile) Qt.callLater(root._fillHidden)
    function _fillHidden(): void {
        const profile = root._hiddenProfile
        if (!profile) return
        const key = root._hiddenKey
        root._pendingNetwork = root._findWifiNetwork(root._hiddenAdded)
        root._hiddenAdded = ""
        root._hiddenKey = ""
        root._rekeyed = profile
        profile.write(Object.assign({ "connection": { "autoconnect": null } },
            key.length > 0 ? { "802-11-wireless-security": { "psk": key } } : {}))
    }
    BoundedProcess {
        id: _hiddenAdd
        timeoutMs: 10000
        onExited: code => {
            if (root.wifiConnecting.length === 0 || root.wifiConnecting !== root.hiddenName) return
            if (completedSuccessfully(code)) root._hiddenAdded = root.hiddenName
            else root._finishWifi(false, ConnectionFailReason.Unknown)
        }
    }
    // whether to offer it: one line a network in range, empty for one that sends no name
    function namesHidden(raw: string): bool { return raw.split("\n").slice(0, -1).indexOf("") >= 0 }
    BoundedProcess {
        id: _hiddenLook
        timeoutMs: 3000
        command: ["nmcli", "-t", "-f", "SSID", "device", "wifi", "list", "--rescan", "no"]
        stdout: StdioCollector { id: _names }
        onExited: code => root.hiddenNearby = completedSuccessfully(code) && root.namesHidden(_names.text)
    }
    Timer {
        interval: 6000
        repeat: true
        triggeredOnStart: true
        running: root._scannerWanted && root.wifiEnabled && !Iwd.running && SystemTools.hasNmcli
        onRunningChanged: if (!running && Iwd.running) root.hiddenNearby = false
        onTriggered: if (!_hiddenLook.running) _hiddenLook.running = true
    }

    // WPA keys are 8-63 bytes or 64 hex digits; only what is surely outside that (a non-ASCII key's bytes are left to NetworkManager)
    function pskRefused(key: string): bool {
        const ascii = /^[\x00-\x7f]*$/.test(key)
        return key.length > 64 || (ascii && (key.length < 8 || (key.length === 64 && !/^[0-9A-Fa-f]*$/.test(key))))
    }

    function wifiPasswordless(security: int): bool {
        return security === WifiSecurityType.Open || security === WifiSecurityType.Owe
    }

    function forgetWifi(ssid: string): void {
        if (!SystemTools.writesDevices) return
        const network = _findWifiNetwork(ssid)
        if (!network) return
        root.clearWifiError()
        network.forget()
    }

    // by name, not _linkState.best: the active link may be wired, and a vanished network must not drop another
    function disconnectWifi(ssid: string): void {
        if (!SystemTools.writesDevices) return
        const devices = root._devices.filter(d => d && d.type === DeviceType.Wifi)
        for (let i = 0; i < devices.length; i++) {
            const networks = devices[i].networks ? (devices[i].networks.values || []) : []
            for (let j = 0; j < networks.length; j++) {
                const network = networks[j]
                if (!network || !network.connected || network.name !== ssid) continue
                network.disconnect()
                return
            }
        }
    }

    Connections {
        target: root._pendingNetwork
        ignoreUnknownSignals: true
        function onConnectedChanged() {
            if (root._pendingNetwork && root._pendingNetwork.connected)
                root._finishWifi(true, ConnectionFailReason.Unknown)
        }
        function onConnectionFailed(reason) {
            if (!root._settleWifiLink()) root._finishWifi(false, reason)
        }
    }

    onWifiEnabledChanged: {
        if (root.wifiEnabled) return
        root.clearWifiScan()
        root._cancelWifiConnect()
        root._publishWifiNetworks([])
    }

    onHasWifiDeviceChanged: {
        if (!root.hasWifiDevice) root._cancelWifiConnect()
    }

    // 802.1X, a slow SAE handshake or DHCP can pass 20 s: while NetworkManager is still working on it, one more wait,
    // so its own answer (a wrong password) still reaches the row instead of a bare "Failed"
    Timer {
        id: _connectTimeout
        property bool extended: false
        interval: 20000
        onTriggered: {
            if (root._settleWifiLink()) return
            if (!extended && root._pendingNetwork && root._pendingNetwork.stateChanging) {
                extended = true
                restart()
                return
            }
            root._finishWifi(false, ConnectionFailReason.Unknown)
        }
    }

    function splitNmcliLine(line: string): var {
        const fields = []
        let cur = ""
        let escaped = false
        for (let i = 0; i < line.length; i++) {
            const ch = line[i]
            if (escaped) { cur += ch; escaped = false }
            else if (ch === "\\") { escaped = true }
            else if (ch === ":") { fields.push(cur); cur = "" }
            else { cur += ch }
        }
        if (escaped) cur += "\\"
        fields.push(cur)
        return fields
    }

    function queueVpnRefresh(): void {
        if (!root._vpnWanted) return
        if (_vpnProc.running) {
            root._vpnRefreshPending = true
            return
        }
        _vpnRefresh.restart()
    }

    function _clearVpnState(): void {
        if (root.hasVpn || root.vpnName.length > 0)
            root._vpnState = ({ active: false, name: "", uuid: "" })
    }

    // the first tunnel among nmcli's active connections. A virtual machine's network card is a tun as well, but a port of a bridge
    function vpnFrom(raw: string): var {
        for (const line of raw.split("\n")) {
            const [type, port, uuid, ...name] = root.splitNmcliLine(line)
            if (type === "vpn" || type === "wireguard" || (type === "tun" && !port))
                return { active: true, name: SafeText.singleLineText(name.join(":"), 128), uuid: uuid ?? "", saved: type !== "tun" }
        }
        return { active: false, name: "", uuid: "" }
    }

    function vpnAddressFrom(raw: string): string {
        const addresses = String(raw || "").split(/[|\r\n]/).map(entry => entry.trim().split("/")[0])
        return addresses.find(a => /^\d{1,3}(\.\d{1,3}){3}$/.test(a))
            ?? addresses.find(a => /^[0-9a-f.]*:[0-9a-f:.]*$/i.test(a) && !/^fe80:/i.test(a)) ?? ""
    }

    // reads _vpnState itself: on_VpnStateChanged runs before the hasVpn binding catches up
    function refreshVpnAddress(): void {
        const uuid = root._vpnState.active === true ? String(root._vpnState.uuid || "") : ""
        if (uuid !== root._vpnAddressFor) root.vpnAddress = ""
        if (_vpnAddressProc.running) return
        root._vpnAddressFor = uuid
        if (uuid.length > 0 && SystemTools.hasNmcli) _vpnAddressProc.running = true
    }

    on_VpnStateChanged: root.refreshVpnAddress()

    readonly property string _linkSignature: {
        const devices = root._devices
        const parts = [String(root.wifiEnabled)]
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i]
            if (!device) continue
            parts.push(`${device.type}:${device.name}:${device.connected}:${device.state}`)
            if (device.type !== DeviceType.Wifi || !device.networks) continue
            const networks = device.networks.values || []
            for (let j = 0; j < networks.length; j++) {
                const network = networks[j]
                if (network && (network.connected || network.stateChanging))
                    parts.push(`${network.name}:${network.connected}:${network.state}`)
            }
        }
        return parts.join("|")
    }

    on_LinkSignatureChanged: {
        root.queueVpnRefresh()
        Qt.callLater(root._settleWifiLink)
        if (!root._scannerWanted) root._publishWifiNetworks([])
        if (root.wifiError.length === 0) return
        const network = root._findWifiNetwork(root.wifiError)
        if (root.wifiErrorOutlived(!!(network && network.connected), root.wifiConnected, root._scanRequests.active))
            root.clearWifiError()
    }
    // a failed join's error answers the list that asked. Once that network joins after all, or with the list closed
    // Wi-Fi settles on another, Home's row says where you are again instead of the failure, for good
    function wifiErrorOutlived(failedJoined: bool, wifiConnected: bool, listOpen: bool): bool {
        return failedJoined || (wifiConnected && !listOpen)
    }
    on_VpnWantedChanged: {
        if (_vpnWanted) queueVpnRefresh()
        else {
            _vpnRefresh.stop()
            _vpnRefreshPending = false
            _vpnProc.running = false
            // idle only pauses and keeps the last answer; a lost nmcli has no source of truth left
            if (!SystemTools.hasNmcli) root._clearVpnState()
        }
    }

    Connections {
        target: SystemTools
        function onReadyChanged() { root.queueVpnRefresh() }
        function onScanRevisionChanged() {
            if (SystemTools.hasNmcli) root.queueVpnRefresh()
            else root._clearVpnState()
        }
    }

    Timer {
        id: _vpnRefresh
        interval: 180
        onTriggered: _vpnProc.running = true
    }

    BoundedProcess {
        id: _vpnProc
        timeoutMs: 15000
        environment: ({ "LC_ALL": "C" })
        command: ["nmcli", "-t", "-f", "TYPE,SLAVE,UUID,NAME", "connection", "show", "--active"]
        stdout: StdioCollector { id: _vpnOut }
        onExited: (code) => {
            // hold the last known state through transient nmcli failures and publish one coherent update
            const next = root.vpnFrom(_vpnOut.text)
            const read = _vpnProc.completedSuccessfully(code)
            if (read) root._watchVpnDrop(root._vpnState, next, Date.now())
            if (read && JSON.stringify(next) !== JSON.stringify(root._vpnState)) {
                root._vpnState = next
            } else if (root.hasVpn && root.vpnAddress.length === 0) {
                // a tunnel listed while still activating has no address yet, and finishing changes nothing above
                root.refreshVpnAddress()
            }
            const refreshAgain = root._vpnRefreshPending && root._vpnWanted
            root._vpnRefreshPending = false
            if (refreshAgain) _vpnRefresh.restart()
        }
    }

    // a saved tunnel that went down by itself, and is still down at a second look three seconds later: one VPN taking
    // over from another leaves a gap. The network moving takes its tunnels along, and a sleep does; Silere's own switch
    // says so. A tun is its own app's, which says it when it stops
    signal vpnDropped(string name)
    property string _vpnLost: ""
    property bool _vpnLostDue: false
    property real _vpnSeenAt: 0
    property real _vpnExcusedAt: 0
    function excuseVpnDrop(): void { root._vpnExcusedAt = Date.now() }
    // whatever explains it came since the tunnel was last seen up, or just before
    function vpnExcused(excusedAt: real, seenAt: real, now: real): bool { return excusedAt > seenAt || now - excusedAt < 10000 }
    function _watchVpnDrop(was, next, now: real): void {
        const due = root._vpnLostDue
        root._vpnLostDue = false
        if (next.active) {
            root._vpnSeenAt = now
            root._vpnLost = ""
            return
        }
        if (was.active && was.saved && was.name.length > 0) {
            root._vpnLost = was.name
            _vpnLostWait.restart()
        } else if (due && root._vpnLost.length > 0) {
            if (root.connected && root.connectivityIssue.length === 0 && !root.vpnExcused(root._vpnExcusedAt, root._vpnSeenAt, now))
                root.vpnDropped(root._vpnLost)
            root._vpnLost = ""
        }
    }
    readonly property Timer _vpnLostTimer: Timer {
        id: _vpnLostWait
        interval: 3000
        onTriggered: {
            DateTime.catchUp()
            root._vpnLostDue = root._vpnLost.length > 0
            root.queueVpnRefresh()
        }
    }
    Connections { target: DateTime; function onWoke() { root.excuseVpnDrop() } }

    BoundedProcess {
        id: _vpnAddressProc
        timeoutMs: 5000
        environment: ({ "LC_ALL": "C" })
        command: ["nmcli", "-t", "--escape", "no", "-g", "IP4.ADDRESS,IP6.ADDRESS",
            "connection", "show", "uuid", root._vpnAddressFor]
        stdout: StdioCollector { id: _vpnAddressOut }
        onExited: (code) => {
            if (root._vpnAddressFor !== (root._vpnState.active === true ? String(root._vpnState.uuid || "") : "")) {
                Qt.callLater(root.refreshVpnAddress)
                return
            }
            if (_vpnAddressProc.completedSuccessfully(code))
                root.vpnAddress = root.vpnAddressFrom(_vpnAddressOut.text)
        }
    }

    // this machine's address on the link in use, read while the network dropdown shows it and again when the link
    // changes. The last one stays between opens, so the row is there at once and only its figures can move
    property string localAddress: ""
    // a link nmcli names no address for: the row leaves instead of standing empty
    property bool localAddressMissing: false
    property string _localAddressFor: ""
    readonly property string _localAddressKey: root.connected && root.deviceName.length > 0
        ? root.deviceName + "\n" + root.connectionName : ""
    readonly property RequestSet _localAddressRequests: RequestSet {}
    function requestLocalAddress(owner, wanted: bool): void {
        if (root._localAddressRequests.set(owner, wanted)) root.refreshLocalAddress()
    }
    function refreshLocalAddress(): void {
        const key = root._localAddressKey
        if (key !== root._localAddressFor) {
            root._localAddressFor = key
            root.localAddress = ""
            root.localAddressMissing = false
        }
        if (key.length === 0 || !root._localAddressRequests.active || !(Iwd.running || SystemTools.hasNmcli)
                || _localAddressProc.running) return
        _localAddressProc.reading = key
        _localAddressProc.exec(Iwd.running ? ["sh", "-c", 'ip -o addr show dev "$1" scope global | awk \'{ print $4 }\'', "silere-address",
            root.deviceName] : ["nmcli", "-t", "--escape", "no", "-g", "IP4.ADDRESS,IP6.ADDRESS", "device", "show", root.deviceName])
    }
    on_LocalAddressKeyChanged: {
        root.excuseVpnDrop()
        root.refreshLocalAddress()
    }
    BoundedProcess {
        id: _localAddressProc
        property string reading: ""
        timeoutMs: 5000
        environment: ({ "LC_ALL": "C" })
        stdout: StdioCollector { id: _localAddressOut }
        onExited: (code) => {
            if (_localAddressProc.reading !== root._localAddressKey) {
                Qt.callLater(root.refreshLocalAddress)
                return
            }
            if (!_localAddressProc.completedSuccessfully(code)) return
            // the pick a VPN's address gets: IPv4 first, never a link-local one
            root.localAddress = root.vpnAddressFrom(_localAddressOut.text)
            root.localAddressMissing = root.localAddress.length === 0
        }
        Component.onDestruction: running = false
    }

    Timer {
        // the interface list covers tunnels; this is only a net for a VPN with no interface of its own
        interval: 900000
        repeat: true
        running: root._vpnWanted
        onTriggered: root.queueVpnRefresh()
    }

    // quickshell models only wifi and wired devices, so a tunnel coming or going never moves the link signature
    property string _interfaceNames: ""

    function interfaceNames(raw: string): string {
        const names = []
        const lines = String(raw || "").split("\n")
        for (let i = 0; i < lines.length; i++) {
            const sep = lines[i].indexOf(":")
            if (sep > 0) names.push(lines[i].slice(0, sep).trim())
        }
        return names.sort().join(" ")
    }

    function _applyInterfaceNames(raw: string): void {
        const next = root.interfaceNames(raw)
        if (next.length === 0 || next === root._interfaceNames) return
        const first = root._interfaceNames.length === 0
        root._interfaceNames = next
        if (first) return
        root.queueVpnRefresh()
        // networkmanager hears of a new tunnel only after the kernel lists it
        _vpnSettle.restart()
    }

    property Timer _vpnSettleTimer: Timer {
        id: _vpnSettle
        interval: 3000
        onTriggered: root.queueVpnRefresh()
    }

    property real downBps: 0
    property real upBps: 0
    property real _lastRxBytes: -1
    property real _lastTxBytes: -1
    property real _lastStatsMs: 0

    readonly property bool statsDeviceReady: connected
        && deviceName.length > 0
        && deviceName.indexOf("/") < 0
        && deviceName.indexOf("..") < 0
    readonly property bool statsWanted: ShellSettings.barShowNetwork && ShellSettings.networkTrafficStats
    // Motion.barCovered: a fullscreen window covers the only bar that shows it
    readonly property bool _trafficWanted: root.statsWanted && root.statsDeviceReady
        && !Idle.isIdle && !OverviewState.active && !Motion.barCovered
    property bool _trafficLatch: false
    readonly property bool trafficActive: statsWanted && connected && _trafficLatch
    readonly property string trafficLabel: "󰁅 " + formatRate(downBps) + " 󰁝 " + formatRate(upBps)

    // a bare threshold flaps the label in and out every tick on idle browsing
    function _updateTrafficLatch(): void {
        const peak = Math.max(root.downBps, root.upBps)
        if (peak >= 2048) root._trafficLatch = true
        else if (peak < 512) root._trafficLatch = false
    }

    // fixed columns in the bar's monospace font: a variable-width readout re-animates the pill every tick
    function formatRate(bps: real): string {
        const value = Math.max(0, bps)
        let n = value
        let unit = "B/s"
        // by the value as printed: 1023.6 B/s rounds to "1024", which belongs to the next unit
        if (value >= 1023.5 * 1048576)   { n = value / 1073741824; unit = "GB/s" }
        else if (value >= 1023.5 * 1024) { n = value / 1048576;    unit = "MB/s" }
        else if (value >= 1023.5)        { n = value / 1024;       unit = "KB/s" }
        // choose on the rounded value: 99.97 would print "100.0" and lose its leading digit
        const text = (n >= 99.95 || unit === "B/s") ? String(Math.round(n)) : n.toFixed(1)
        return ("    " + text).slice(-4) + " " + (unit + " ").slice(0, 4)
    }

    function _resetTraffic(): void {
        downBps = 0
        upBps = 0
        _lastRxBytes = -1
        _lastTxBytes = -1
        _lastStatsMs = 0
        _trafficLatch = false
    }

    function _applyTrafficSample(raw: string, device: string, now: real): void {
        const lines = raw.split(/\r?\n/)
        let rx = -1
        let tx = -1
        for (let i = 0; i < lines.length; i++) {
            const sep = lines[i].indexOf(":")
            if (sep < 0 || lines[i].slice(0, sep).trim() !== device) continue
            const fields = lines[i].slice(sep + 1).trim().split(/\s+/)
            if (fields.length >= 9 && /^[0-9]+$/.test(fields[0]) && /^[0-9]+$/.test(fields[8])) {
                rx = Number(fields[0])
                tx = Number(fields[8])
            }
            break
        }
        if (!isFinite(rx) || !isFinite(tx) || rx < 0 || tx < 0) {
            root._resetTraffic()
            return
        }

        if (root._lastStatsMs > 0) {
            const elapsed = now - root._lastStatsMs
            if (elapsed < 0 || rx < root._lastRxBytes || tx < root._lastTxBytes) {
                root._resetTraffic()
            } else {
                // an early reload adds to the next interval without consuming its bytes
                if (elapsed < 200) return
                root.downBps = (rx - root._lastRxBytes) * 1000 / elapsed
                root.upBps = (tx - root._lastTxBytes) * 1000 / elapsed
                root._updateTrafficLatch()
            }
        }
        root._lastRxBytes = rx
        root._lastTxBytes = tx
        root._lastStatsMs = now
    }

    on_TrafficWantedChanged: {
        if (!root._trafficWanted) root._resetTraffic()
        else if (_netPoll.running) _netPoll.restart()
    }

    onDeviceNameChanged: {
        root._resetTraffic()
        if (root._trafficWanted) _netPoll.restart()
    }

    FileView {
        id: _netDevFile
        path: _netPoll.running ? "/proc/net/dev" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: {
            const data = _netDevFile.text()
            if (root._trafficWanted) root._applyTrafficSample(data, root.deviceName, Date.now())
            if (root._vpnWanted) root._applyInterfaceNames(data)
        }
        onLoadFailed: if (root._trafficWanted) root._resetTraffic()
    }

    Timer {
        id: _netPoll
        interval: root._trafficWanted ? 2000 : 5000
        repeat: true
        triggeredOnStart: true
        running: root._trafficWanted || root._vpnWanted
        onTriggered: _netDevFile.reload()
    }
}
