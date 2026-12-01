pragma Singleton

import QtQuick
import Quickshell.Io
import "../config"

AnchoredPopupState {
    id: root

    readonly property bool armed: true
    property var surfaceScreen: null
    controlSurface: true
    property bool barBottom: false
    // opened from a keybind: the panel lands on its first row, as a tray menu does
    property bool keyboardEntry: false

    function toggleAt(x: real, screen, bottom: bool, source): void {
        if (open) { close(); return }
        barBottom = bottom
        keyboardEntry = false
        openAt(x, screen, source)
    }

    // a state to read, or to reach without flipping it: a meeting script sets Keep Awake on whatever it was
    readonly property var stateNames: ["dnd", "presentation", "keepAwake", "nightLight", "wifi", "bluetooth", "airplane",
        "powerMode"]
    function stateOf(name: string): string {
        switch (name) {
        case "dnd": return Notifications.dnd ? "on" : "off"
        case "presentation": return Notifications.presentationMode ? "on" : "off"
        case "keepAwake": return Idle.keepAwake ? "on" : "off"
        case "nightLight": return NightLight.enabled ? "on" : "off"
        // the software switch stays on with no card, or with the radio blocked in hardware
        case "wifi": return root.wifiControllable && Network.wifiEnabled ? "on" : "off"
        case "bluetooth": return root.btControllable && Bluetooth.enabled ? "on" : "off"
        case "airplane": return root.airplaneAvailable && !root.radiosOn ? "on" : "off"
        case "powerMode": return PowerProfiles.available ? PowerProfiles.profile
            : "error: power modes need power-profiles-daemon or tuned-ppd"
        }
        return "error: no quick action named " + name + "; valid: " + root.stateNames.join(", ")
    }
    function setState(name: string, value: string): string {
        const now = root.stateOf(name)
        if (now.startsWith("error:")) return now
        if (name === "powerMode") {
            const modes = PowerProfiles.choices.map(c => c.name)
            if (modes.indexOf(value) < 0) return "error: no power mode named " + value + "; valid: " + modes.join(", ")
            return PowerProfiles.setProfile(value) ? value : "error: a power profile change is already in flight"
        }
        // as `silere set` takes a setting: ON, yes and true all mean on
        const word = String(value).trim().toLowerCase()
        if (name === "keepAwake") {
            const duration = /^([0-9]+)([mh])$/.exec(word)
            if (duration) {
                const minutes = Number(duration[1]) * (duration[2] === "h" ? 60 : 1)
                // keepAwakeFor takes a signed QML int
                if (minutes < 1 || minutes > 2147483647)
                    return "error: keepAwake duration must be between 1 and 2147483647 minutes"
                Idle.keepAwakeFor(Date.now(), minutes)
                return "on"
            }
        }
        const want = word === "on" || word === "yes" || word === "true" ? "on"
            : word === "off" || word === "no" || word === "false" ? "off" : ""
        if (want.length === 0)
            return "error: " + name + " takes on or off" + (name === "keepAwake" ? ", or a duration like 30m or 2h" : "")
        if (name === "keepAwake") {
            Idle.setKeepAwake(want === "on", 0)
            return want
        }
        return want === now ? now : _ipc[name]()
    }

    IpcHandler {
        id: _ipc
        target: "quickActions"

        function get(name: string): string { return root.stateOf(name) }
        function set(name: string, value: string): string { return root.setState(name, value) }

        function toggle(): string {
            if (root.open) { root.close(); return "ok" }
            root.barBottom = Metrics.barAtBottom
            root.keyboardEntry = true
            root.openUnanchored()
            return root.open ? "ok"
                : "error: quick actions stay closed while the session is idle or the overview is open"
        }
        function close(): void { root.close() }

        function dnd(): string {
            Notifications.toggleDnd()
            // the schedule still holds popups, which a key press would never show
            return Notifications.dnd ? "on" : Notifications.effectiveDnd
                ? "off; quiet hours hold popups until " + DateTime.hourText(ShellSettings.dndTo) : "off"
        }

        function presentation(): string {
            Notifications.togglePresentation()
            return Notifications.presentationMode ? "on" : "off"
        }
        function setPresentation(on: bool): string {
            Notifications.presentationMode = on
            return on ? "on" : "off"
        }

        function keepAwake(): string {
            Idle.toggleKeepAwake()
            return Idle.keepAwake ? "on" : "off"
        }

        function nightLight(): string {
            // the optional-tool scan runs at startup; before it lands no tool looks installed
            if (!SystemTools.ready) return "error: still looking for a night light tool"
            if (!NightLight.toolAvailable)
                return Compositor.isHyprland
                    ? "error: night light needs hyprsunset or wlsunset"
                    : "error: night light needs wlsunset on this compositor"
            NightLight.toggle()
            return NightLight.enabled ? "on" : "off"
        }

        // the daemon answers over DBus, so the profile that landed is not readable yet
        function powerMode(): string {
            if (!PowerProfiles.available)
                return "error: power modes need power-profiles-daemon or tuned-ppd"
            const next = PowerProfiles.cycle()
            return next.length > 0 ? next : "error: a power profile change is already in flight"
        }

        function wifi(): string {
            if (!root.wifiControllable)
                return Network.wifiHardBlocked
                    ? "error: the Wi-Fi radio is blocked in hardware"
                    : "error: no Wi-Fi device the shell can control"
            // the radios answer over dbus, so report the state that was asked for
            const next = !Network.wifiEnabled
            Network.toggleWifi()
            return next ? "on" : "off"
        }

        function bluetooth(): string {
            if (!root.btControllable)
                return Bluetooth.hardBlocked
                    ? "error: the Bluetooth radio is blocked in hardware"
                    : Bluetooth.serviceOff ? "error: bluetooth.service is not running"
                    : "error: no Bluetooth adapter"
            const next = !Bluetooth.enabled
            Bluetooth.toggle()
            return next ? "on" : "off"
        }

        function airplane(): string {
            if (!root.airplaneAvailable)
                return "error: no Wi-Fi or Bluetooth radio the shell can control"
            const entering = root.radiosOn
            root.toggleAirplane()
            return entering ? "on" : "off"
        }
    }

    // a hard-blocked radio refuses every write, so a row offering it would re-issue two doomed requests per tap and never change
    readonly property bool wifiControllable: Network.toolAvailable && Network.hasWifiDevice
        && !Network.wifiHardBlocked
    readonly property bool btControllable: Bluetooth.available && !Bluetooth.hardBlocked
    readonly property bool airplaneAvailable: wifiControllable || btControllable
    readonly property bool radiosOn: (wifiControllable && Network.wifiEnabled)
        || (btControllable && Bluetooth.enabled)

    property bool _airplaneLatched: false
    property bool _priorWifi: false
    property bool _priorBt: false

    // with nothing latched there is no prior state to honour, so both come back
    function _airplaneRestore(latched: bool, priorWifi: bool, priorBt: bool): var {
        return latched ? { wifi: priorWifi, bt: priorBt } : { wifi: true, bt: true }
    }

    function toggleAirplane(): void {
        if (radiosOn) {
            _priorWifi = wifiControllable && Network.wifiEnabled
            _priorBt = btControllable && Bluetooth.enabled
            _airplaneLatched = true
            if (_priorWifi) Network.toggleWifi()
            if (_priorBt) Bluetooth.toggle()
            return
        }
        const want = _airplaneRestore(_airplaneLatched, _priorWifi, _priorBt)
        _airplaneLatched = false
        if (wifiControllable && want.wifi && !Network.wifiEnabled) Network.toggleWifi()
        if (btControllable && want.bt && !Bluetooth.enabled) Bluetooth.toggle()
    }
}
