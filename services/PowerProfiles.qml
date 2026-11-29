pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower as UPower

Singleton {
    id: root

    readonly property bool armed: true

    // the service pushes reads; writes run a command on either backend so a refusal reports stderr.
    // The daemon has to answer: a CLI left beside a masked daemon (TLP, tuned) changes nothing.
    // Without busctl nothing can ask it, so the CLI alone is trusted
    readonly property bool available: SystemTools.hasBusctl
        ? SystemTools.hasPowerProfilesService : SystemTools.hasPowerProfilesCtl
    // a set returns in ~85ms, so only a daemon slow enough to notice shows an in-between state
    readonly property bool changing: _set.running && root._setIsSlow
    property bool _setIsSlow: false
    property string lastError: ""
    property var _pendingPreference: null

    function profileName(value): string {
        switch (value) {
        case UPower.PowerProfile.PowerSaver:  return "power-saver"
        case UPower.PowerProfile.Balanced:    return "balanced"
        case UPower.PowerProfile.Performance: return "performance"
        default:                              return ""
        }
    }

    readonly property string profile: root.available
        ? root.profileName(UPower.PowerProfiles.profile) : ""
    readonly property bool performanceAvailable: root.available
        && UPower.PowerProfiles.hasPerformanceProfile

    function cycleOrder(serviceAvailable: bool, hasPerformance: bool): var {
        if (!serviceAvailable) return []
        return hasPerformance
            ? ["balanced", "performance", "power-saver"]
            : ["balanced", "power-saver"]
    }

    readonly property var _cycleOrder: root.cycleOrder(
        root.available, root.performanceAvailable)

    function degradationActive(profileName: string, reason): bool {
        return profileName === "performance"
            && (reason === UPower.PerformanceDegradationReason.LapDetected
                || reason === UPower.PerformanceDegradationReason.HighTemperature)
    }

    readonly property bool degraded: root.available && root.degradationActive(
        root.profile, UPower.PowerProfiles.degradationReason)

    readonly property string label: root.labelFor(root.profile)
    readonly property string controlLabel: root.changing ? "Changing…" : root.label || "Unavailable"
    readonly property string glyph: root.glyphFor(root.profile)

    function labelFor(name: string): string {
        return name === "performance" ? "Performance"
             : name === "power-saver" ? "Power Saver"
             : name === "balanced"    ? "Balanced" : ""
    }
    function glyphFor(name: string): string {
        return name === "performance" ? "󰓅"
             : name === "power-saver" ? "󰾆" : "󰾅"
    }

    // least to most power, not the cycle order: a list is read top to bottom
    readonly property var choices: {
        if (!root.available) return []
        const names = root.performanceAvailable
            ? ["power-saver", "balanced", "performance"]
            : ["power-saver", "balanced"]
        return names.map(name => ({
            name: name,
            label: root.labelFor(name),
            glyph: root.glyphFor(name)
        }))
    }

    function commandFor(name: string, hasCli: bool, hasBus: bool): var {
        if (hasCli) return ["powerprofilesctl", "set", name]
        if (hasBus) return ["busctl", "--system", "--timeout=5", "set-property",
            "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles",
            "net.hadess.PowerProfiles", "ActiveProfile", "s", name]
        return []
    }

    // false when refused: no daemon, another change still in flight, or no such profile
    function setProfile(name: string): bool {
        if (!root.available || _set.running) return false
        const want = String(name)
        if (root._cycleOrder.indexOf(want) < 0) return false
        const rememberFor = ShellSettings.powerProfileRemember && Battery.available
            ? Battery.onBattery ? "powerProfileBattery" : "powerProfileAc" : ""
        if (want !== root.profile) root._apply(want, rememberFor)
        else {
            root.lastError = ""
            if (rememberFor.length > 0)
                root._rememberExplicitChoice(rememberFor, want, root._outsidePending)
        }
        return true
    }

    function _apply(want: string, rememberFor: string): void {
        if (!SystemTools.writesDevices) return
        root.lastError = ""
        root._pendingPreference = rememberFor.length > 0
            ? { key: rememberFor, name: want, previousOutsideChoice: root._outsidePending } : null
        _set.exec(root.commandFor(want, SystemTools.hasPowerProfilesCtl, SystemTools.hasBusctl))
    }

    function _rememberExplicitChoice(key: string, name: string, previousOutsideChoice): void {
        // keep a later mode-key change eligible to settle, and leave the other power source alone
        const pending = root._outsidePending
        if (pending && pending === previousOutsideChoice
                && pending.onBattery === (key === "powerProfileBattery")) {
            root._outsidePending = null
            _outsideHold.stop()
        }
        ShellSettings[key] = name
    }

    function profileForSource(onBattery: bool, ac: string, battery: string, current: string): string {
        const want = onBattery ? battery : ac
        return want.length > 0 && want !== current ? want : ""
    }

    // a mode changed outside silere, as with a laptop's mode key, is the latest choice for its source too.
    // A first read or a daemon coming back is no change, and Silere's own write saves itself once it applies
    function outsideChoice(was: string, now: string, writing: bool, settling: bool): bool {
        return was.length > 0 && now.length > 0 && was !== now && !writing && !settling
    }

    function _noteProfileChange(was: string, now: string): void {
        // UPower answers its first read with a default before the live mode, and firmware that switches mode
        // with the charger lands inside the source settle window; neither is a choice
        if (!ShellSettings.powerProfileRemember || !Battery.available
                || !root.outsideChoice(was, now, _set.running,
                    _sourceSettle.running || _startSettle.running)) return
        // held a moment: firmware that switches mode with the charger (Legion, some ROG) can report before UPower's
        // source change, which then lands here and drops it, where saved at once it became the other source's choice
        root._outsidePending = { name: now, onBattery: Battery.onBattery }
        _outsideHold.restart()
    }
    property var _outsidePending: null
    property Timer _outsideHoldTimer: Timer {
        id: _outsideHold
        interval: 1000
        onTriggered: {
            const pending = root._outsidePending
            root._outsidePending = null
            if (!pending || !ShellSettings.powerProfileRemember || !root.available
                    || pending.onBattery !== Battery.onBattery || _sourceSettle.running) return
            const key = pending.onBattery ? "powerProfileBattery" : "powerProfileAc"
            if (ShellSettings[key] !== pending.name) ShellSettings[key] = pending.name
        }
    }

    property string _seenProfile: ""
    Component.onCompleted: root._seenProfile = root.profile
    onProfileChanged: {
        const was = root._seenProfile
        root._seenProfile = root.profile
        // a mode that moved (a timed-out change landing late, the mode key) ends the last failure, which Home, Quick
        // Actions and the power rail would otherwise keep showing; a write of Silere's own starts with none
        root.lastError = ""
        root._noteProfileChange(was, root.profile)
    }
    property Timer _startSettleTimer: Timer {
        id: _startSettle
        interval: 3000
        running: true
    }

    Connections {
        target: Battery
        function onOnBatteryChanged() {
            root._outsidePending = null
            _outsideHold.stop()
            _sourceSettle.restart()
        }
    }
    // the daemon restores its last mode at boot, which can be the other source's, and no charger edge follows
    readonly property bool _sourceKnown: root.available && Battery.available
    on_SourceKnownChanged: if (root._sourceKnown) _sourceSettle.restart()
    // a test shell shares the system bus with the desktop it runs on, and a charger edge reaches both
    property bool _sandboxed: Quickshell.env("SILERE_SANDBOX") === "1"
    property Timer _sourceSettleTimer: Timer {
        id: _sourceSettle
        interval: 2000
        onTriggered: {
            if (!ShellSettings.powerProfileRemember || !root.available) return
            // a charger edge can land during a slow write. Keep the restore queued,
            // then read the current source and preferences once the writer is free;
            // at start, UPower's first read is a default until the live mode arrives
            if (_set.running || _startSettle.running) { restart(); return }
            if (!Battery.available || root._sandboxed) return
            const want = root.profileForSource(Battery.onBattery, ShellSettings.powerProfileAc,
                ShellSettings.powerProfileBattery, root.profile)
            if (root._cycleOrder.indexOf(want) >= 0) root._apply(want, "")
        }
    }

    function nextProfile(current: string, order: var): string {
        const at = order.indexOf(current)
        if (order.length < 2 || at < 0) return ""
        return order[(at + 1) % order.length]
    }

    // the daemon answers over dbus, so the caller is told what was asked for
    function cycle(): string {
        if (!root.available || root.profile.length === 0 || _set.running) return ""
        const next = root.nextProfile(root.profile, root._cycleOrder)
        if (next.length === 0) return ""
        root.setProfile(next)
        return next
    }

    function _acceptSetResult(code: int, timedOut: bool, error: string): void {
        const preference = root._pendingPreference
        root._pendingPreference = null
        if (!root.available) return
        root.lastError = timedOut ? "Power mode change timed out"
            : code === 0 ? "" : SafeText.lastNonEmptyLine(
                error, "Could not change the power mode", 160)
        if (!timedOut && code === 0 && preference && ShellSettings.powerProfileRemember)
            root._rememberExplicitChoice(preference.key, preference.name, preference.previousOutsideChoice)
    }

    onAvailableChanged: if (!root.available) {
        root._pendingPreference = null
        if (_set.running) _set.running = false
        root.lastError = ""
    }

    readonly property BoundedProcess _setter: BoundedProcess {
        id: _set
        timeoutMs: 8000
        environment: ({ "LC_ALL": "C" })
        stderr: StdioCollector { id: _setErr }
        onRunningChanged: {
            root._setIsSlow = false
            if (running) _slowSet.restart()
            else _slowSet.stop()
        }
        onTimeoutReached: root._acceptSetResult(-1, true, "")
        onExited: code => root._acceptSetResult(code, timedOut, _setErr.text)
    }

    Timer {
        id: _slowSet
        interval: 400
        onTriggered: root._setIsSlow = true
    }
}
