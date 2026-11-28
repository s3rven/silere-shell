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

    IpcHandler {
        target: "quickActions"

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
                    : SystemTools.hasBluetoothRadio ? "error: bluetooth.service is not running"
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
