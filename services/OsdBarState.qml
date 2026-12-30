pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    property string kind:    ""
    property bool   showing: false
    property string icon:    ""
    property string nextIcon: ""
    property real   value:   0
    property string label:   ""
    property bool   muted:   false
    property color  fillColor: Theme.accent
    readonly property bool hasBar: _hasBarKind(kind)
    readonly property real clamped: Math.max(0, Math.min(1, value))
    // no bar in view on the screen in use, which can be one that has none: the OSD inside the bar shows on its own there
    readonly property bool barConcealed: OverviewState.active || FullscreenState.active || Monitors.barsHidden || ShellSettings.barAutoHide
        || Monitors.overlayBarScreen !== Monitors.overlayScreen
    readonly property alias entries: _entries
    readonly property int activeCount: _entries.count

    signal bumped()
    signal entryBumped(string kind)

    property real _lastUpdateAt: 0
    property bool rapid: false
    Timer { id: _rapidTimer; interval: 180; repeat: false; onTriggered: root.rapid = false }
    function _markUpdate(): void {
        const now = Date.now()
        rapid = (now - _lastUpdateAt) < 150
        _lastUpdateAt = now
        _rapidTimer.restart()
    }

    readonly property bool _batteryWatcherWanted: !Idle.isIdle && ShellSettings.osdEnabled
        && (ShellSettings.osdBatteryWarn || ShellSettings.osdChargedNotify)
    readonly property bool _tempWatcherWanted: !Idle.isIdle
        && ShellSettings.osdEnabled && ShellSettings.osdTempWarn

    property bool _armed: false
    // an alert raised while unarmed was dropped, so arming replays whatever is still true
    Timer {
        interval: 600
        running:  true
        repeat:   false
        onTriggered: {
            root._armed = true
            root._replayAlerts()
        }
    }

    ListModel { id: _entries }

    property int _serial: 0
    // when an entry's time is up: open it closes, closing it goes
    property var _expiresAt: ({})
    // what a closing entry last said, { sig, until }: a late echo of it must not open it again, the entry gone or not
    property var _echo: ({})
    readonly property int _removeDelay: Motion.ms(170) + 70
    readonly property int _commitCloseWindow: Motion.ms(220) + 80
    // a deadline further out than any span set here means the wall clock stepped back
    readonly property int _maxSpanMs: root.holdFor("battery", ShellSettings.osdTimeout) + 1000

    function _due(t: real, now: real): bool {
        return t <= now || t - now > root._maxSpanMs
    }

    function _sig(kind: string, value: real, muted: bool, label: string): string {
        return kind + ":" + Math.round(value * 100) + (muted ? ":m" : "") + ":" + label
    }

    function _hasBarKind(kind: string): bool {
        return kind !== "battery" && kind !== "temp" && kind !== "notif" && kind !== "power" && kind !== "script-note"
            && kind !== "toggle" && kind !== "toggle-failed"
    }

    // a script's own key or toggle answers in the shell's OSD: a level draws the bar volume uses, none holds a note
    // as long as a battery alert. The text comes from any local process, so it is one bounded line
    function scriptOsd(icon: string, label: string, level: int): string {
        const glyph = SafeText.singleLineText(icon, 4)
        const text = SafeText.singleLineText(label, 80)
        if (glyph.length === 0 && text.length === 0) return "error: give a glyph or a text"
        if (level > 100) return "error: the level is 0 to 100, or -1 for none"
        if (!ShellSettings.osdEnabled) return "the OSD is turned off in Settings"
        if (Idle.isIdle) return "not shown while the session is idle"
        const kind = level < 0 ? "script-note" : "script"
        root.answerKey(kind)
        root.showAlert(kind, glyph, Math.max(0, level) / 100, text, Theme.accent)
        return "ok"
    }

    readonly property bool armed: true
    IpcHandler {
        target: "osd"
        function show(icon: string, label: string, level: int): string { return root.scriptOsd(icon, label, level) }
    }

    function _presentationAllowed(idle: bool, enabled: bool): bool {
        return !idle && enabled
    }

    function _clearEntries(): void {
        _entrySweep.stop()
        _rapidTimer.stop()
        _deviceNameTimer.stop()
        _entries.clear()
        root._expiresAt = ({})
        root._echo = ({})
        root.rapid = false
        root._showDeviceName = false
        root._pausedNote = false
        root._syncPrimary()
    }

    function _entryIndex(kind: string): int {
        for (let i = 0; i < _entries.count; i++) {
            if (_entries.get(i).kind === kind) return i
        }
        return -1
    }

    function _hasActiveBarEntry(): bool {
        for (let i = 0; i < _entries.count; i++) {
            const entry = _entries.get(i)
            if (!entry.closing && entry.hasBar) return true
        }
        return false
    }

    // volume, brightness and a switch just flipped are glanced at; an alert is read, and a low battery has no other channel
    function holdFor(kind: string, timeout: int): int {
        return root._hasBarKind(kind) || kind === "toggle" ? Math.max(500, timeout) : Math.max(5000, timeout)
    }

    function pillX(columnWidth: real, pillWidth: real): real {
        return (columnWidth - pillWidth) / 2
    }

    function levelPrefix(label: string): string {
        const at = label.lastIndexOf(" · ")
        return at >= 0 && /^(Muted|[0-9]+%)$/.test(label.slice(at + 3)) ? label.slice(0, at + 3) : ""
    }

    // a level's words, for a bar that shows them apart: what it is the level of, and how much
    readonly property var _titles: ({ volume: "Volume", brightness: "Brightness", charge: "Charging" })
    function levelWords(kind: string, label: string): var {
        const name = root.levelPrefix(label).slice(0, -3)
        if (name.length > 0) return { name: name, level: label.slice(name.length + 3) }
        return /^(Muted|[0-9]+%)$/.test(label) ? { name: root._titles[kind] ?? "", level: label } : { name: label, level: "" }
    }

    function _setExpiry(kind: string): void {
        // a device's name is read, and its charge can still be on the way
        _expiresAt[kind] = Date.now() + Math.max(root.holdFor(kind, ShellSettings.osdTimeout),
            kind === "volume" && root._showDeviceName ? _deviceNameTimer.interval : 0)
        delete _echo[kind]
        _scheduleSweep()
    }

    function _syncPrimary(): void {
        let best = null
        for (let i = 0; i < _entries.count; i++) {
            const e = _entries.get(i)
            if (e.closing) continue
            if (best === null || e.serial > best.serial) best = e
        }

        if (best === null) {
            showing = false
            return
        }

        const fresh = !showing || kind !== best.kind || icon === ""
        kind = best.kind
        nextIcon = best.icon
        if (fresh) icon = best.icon
        value = best.value
        label = best.label
        muted = best.muted
        fillColor = best.fillColor
        showing = true
    }

    function _upsertEntry(kind: string, icon: string, value: real, label: string, muted: bool, fillColor: color): void {
        const idx = _entryIndex(kind)
        const serial = ++_serial
        const data = {
            kind: kind,
            icon: icon,
            value: value,
            label: label,
            muted: muted,
            fillColor: fillColor,
            hasBar: _hasBarKind(kind),
            clamped: Math.max(0, Math.min(1, value)),
            closing: false,
            serial: serial
        }

        if (idx >= 0) _entries.set(idx, data)
        else _entries.append(data)

        _markUpdate()
        _setExpiry(kind)
        _syncPrimary()
    }

    function _closeEntry(index: int): void {
        const e = _entries.get(index)
        if (e.closing) return

        _entries.setProperty(index, "closing", true)

        _expiresAt[e.kind] = Date.now() + _removeDelay
        _echo[e.kind] = { sig: _sig(e.kind, e.value, e.muted, e.label), until: Date.now() + _commitCloseWindow }

        _syncPrimary()
        _scheduleSweep()
    }

    function _setEntryProperty(kind: string, role: string, value): void {
        const idx = _entryIndex(kind)
        if (idx < 0) return
        _entries.setProperty(idx, role, value)
        _syncPrimary()
    }

    function _applyValues(kind: string, icon: string, value: real, label: string, muted: bool, color: color): bool {
        const idx = _entryIndex(kind)
        const live = idx >= 0 && !_entries.get(idx).closing
        const echo = live ? null : _echo[kind]
        if (echo && echo.sig === _sig(kind, value, muted, label) && !_due(echo.until, Date.now())) return false
        _upsertEntry(kind, icon, value, label, muted, color)
        if (live && !root.rapid && !ShellSettings.reduceMotion && !Idle.isIdle) {
            root.bumped()
            root.entryBumped(kind)
        }
        return true
    }

    function show(kind: string, icon: string, value: real, label: string, muted: bool): void {
        if (!_armed) return
        if (!root._presentationAllowed(Idle.isIdle, ShellSettings.osdEnabled)) return
        // only Home and a pill's dropdown carry the volume and brightness sliders; elsewhere the menu replaces nothing.
        // The microphone sits behind folded input options there, so a mute key still needs its answer
        if (ControlSurfaces.showsLevel(kind)) return
        // a wheel turned or a click on the bar's own pill has its answer under the pointer, also with values on hover and
        // beside a side bar, where the OSD covered it. An OSD that is up already goes on with it
        const up = _entryIndex(kind)
        if (Scroll.justTurned(kind === "volume" ? "audio" : kind) && (up < 0 || _entries.get(up).closing)) return

        const refreshFullscreen = ShellSettings.osdBarIntegrated && !root._hasActiveBarEntry()
        if (_applyValues(kind, icon, value, label, muted, Theme.accent) && refreshFullscreen)
            FullscreenState.refresh()
    }

    function showAlert(kind: string, icon: string, value: real, label: string, fillColor: color): void {
        if (!_armed
                || !root._presentationAllowed(Idle.isIdle, ShellSettings.osdEnabled)) return
        _applyValues(kind, icon, value, label, false, fillColor)
    }

    function _nextDeadline(): real {
        let next = 0
        for (let i = 0; i < _entries.count; i++) {
            const e = _entries.get(i)
            const t = _expiresAt[e.kind] || 0
            if (t > 0 && (next === 0 || t < next)) next = t
        }
        return next
    }

    function _scheduleSweep(): void {
        const next = _nextDeadline()
        if (next <= 0) {
            _entrySweep.stop()
            return
        }
        const now = Date.now()
        _entrySweep.interval = _due(next, now) ? 1 : next - now
        _entrySweep.restart()
    }

    function _sweepEntries(): void {
        const now = Date.now()
        for (let i = _entries.count - 1; i >= 0; i--) {
            const e = _entries.get(i)
            if (!_due(_expiresAt[e.kind] || 0, now)) continue
            if (e.closing) {
                delete _expiresAt[e.kind]
                _entries.remove(i)
            } else _closeEntry(i)
        }
        _syncPrimary()
        _scheduleSweep()
    }

    Timer {
        id: _entrySweep
        onTriggered: root._sweepEntries()
    }

    property string _lastSinkName: ""
    property bool   _showDeviceName: false
    property bool   _pausedNote: false
    property bool   _volumeUpdateQueued: false
    // a headset mode change replaces the output node; the level it reads back is not the user changing the volume
    readonly property Timer _profileHoldTimer: Timer { id: _profileHold; interval: 400; onTriggered: root._releaseProfileHold() }
    // the hold swallows the new node's read-back, and with it a level the user set from this shell meanwhile: only that one is owed
    property bool _heldVolumeWrite: false
    // an output becoming ready reads its level from 0: PipeWire up after the shell at login, after a restart or an
    // output coming back. That first reading is not the user changing the volume; a key pressed meanwhile still shows
    readonly property Timer _readySettleTimer: Timer { id: _readySettle; interval: 600 }
    function _releaseProfileHold(): void {
        if (!root._heldVolumeWrite) return
        root._heldVolumeWrite = false
        root._queueVolumeUpdate()
    }

    Timer {
        id: _deviceNameTimer
        interval: 3000
        onTriggered: root._hideDeviceName()
    }

    function _hideDeviceName(): void {
        root._showDeviceName = false
        root._pausedNote = false
        const index = root._entryIndex("volume")
        if (index < 0) return
        const entry = _entries.get(index)
        // another kind can be primary when the name expires. Update the volume
        // entry too, so bringing it forward cannot revive an expired device name
        if (!entry.closing)
            root._setEntryProperty("volume", "label", entry.muted ? "Muted" : Audio.label)
    }

    // BlueZ learns the charge a moment after the sound arrives, so it joins a name still shown
    readonly property int _namedCharge: root._showDeviceName ? Bluetooth.batteryForAddress(Audio.sinkBluetoothAddress) : -1
    on_NamedChargeChanged: if (root._namedCharge >= 0 && _entries.count > 0) root._queueVolumeUpdate()
    // beside a headset's name a bare 45% reads as its charge, so the charge is named
    function deviceLine(name: string, charge: int, level: string): string {
        return name + (charge >= 0 ? " · battery " + charge + "%" : "") + " · " + level
    }

    function _updateVolume(): void {
        _volumeUpdateQueued = false
        // an output that went away reads as volume 0, which is not the user muting anything
        if (!Audio.ready || Audio.profileSwitching || _profileHold.running) return
        if (_readySettle.running && !root._showDeviceName && !Audio.pendingApply) return
        // 0% is a level, not a mute: calling both Muted left the mute key at 0% with no visible answer
        const effectiveMuted = Audio.muted
        const level = effectiveMuted ? "Muted" : Audio.label
        const lbl = root._showDeviceName && Audio.sinkName
            ? (!effectiveMuted && root._pausedNote ? `Paused · ${Audio.sinkName}`
                : root.deviceLine(Audio.sinkName, root._namedCharge, level))
            : level
        root.show("volume", Audio.icon, Audio.uiVolume, lbl, effectiveMuted)
    }
    // an app follows the default to the new microphone a moment later
    Timer { id: _micMoved; interval: 500; onTriggered: root._showMicMute() }
    // with nothing recording the bar shows no microphone, so a mute key had no visible answer
    function _showMicMute(): void { if (Audio.micReady) Audio.showMic(Audio.micSilent) }
    // a key at the end of the range changes nothing, and with no answer it seems dead
    function showVolume(): void { root.answerKey("volume"); root._queueVolumeUpdate() }
    // nor is a press just as the level fades out a late echo of it, or one just after a click on the bar that click's own
    function answerKey(kind: string): void {
        delete root._echo[kind]
        Scroll.noteTurned("")
    }
    function _queueVolumeUpdate(): void {
        if (_volumeUpdateQueued) return
        _volumeUpdateQueued = true
        Qt.callLater(root._updateVolume)
    }

    Connections {
        target: Audio
        function onUiVolumeChanged() { root._queueVolumeUpdate() }
        function onTargetVolumeChanged() { root._queueVolumeUpdate() }
        function onBoostChanged() { root._queueVolumeUpdate() }
        function onPendingApplyChanged() {
            if (!Audio.pendingApply) return
            if (_profileHold.running) root._heldVolumeWrite = true
            root._queueVolumeUpdate()
        }
        function onMutedChanged() { root._queueVolumeUpdate() }
        function onReadyChanged() { if (Audio.ready) _readySettle.restart() }
        // later: what the apps hear follows the default's mute a moment after it
        function onMicMutedExternally() { Qt.callLater(root._showMicMute) }
        // a headset brings its own mute, so a microphone muted before it was plugged in could be live again unseen
        function onSourceNameChanged() { if (Audio.micActive && !Audio.profileSwitching && !Idle.isIdle) _micMoved.restart() }
        // what played in the headphones stops rather than moving to the speakers; the osd says why it went quiet
        function onPausedForSpeakers() {
            if (Idle.isIdle) return
            root._showDeviceName = true
            root._pausedNote = true
            _deviceNameTimer.restart()
            root._queueVolumeUpdate()
        }
        function onProfileSwitchingChanged() {
            if (Audio.profileSwitching) return
            root._heldVolumeWrite = false
            _profileHold.restart()
        }
        function onSinkNameChanged() {
            const name = Audio.sinkName
            if (!name || name === root._lastSinkName) return
            if (Audio.profileSwitching || _profileHold.running) { root._lastSinkName = name; return }
            const isFirst = root._lastSinkName === ""
            root._lastSinkName = name
            if (isFirst || Idle.isIdle) return
            root._showDeviceName = true
            _deviceNameTimer.restart()
            // a node still binding has no level yet; its first reading shows the name through _updateVolume
            if (!Audio.ready) return
            root._queueVolumeUpdate()
        }
    }

    // a level that moved with nobody there is the idle daemon's dim, and its next change the restore
    property bool _movedAway: false
    Connections {
        target: Brightness
        // the startup read lands before ready flips, so ready alone keeps it quiet
        function onPctChanged() {
            root._movedAway = Idle.away || (root._movedAway && Idle.unattended)
            if (Brightness.ready && !Brightness.panelOff && !root._movedAway)
                root.show("brightness", Brightness.icon, Brightness.pct, Brightness.label, false)
        }
        function onPressedOn() {
            if (!Brightness.panelOff && !(root._movedAway && Idle.unattended))
                root.show("brightness", Brightness.icon, Brightness.pct, Brightness.label, false)
        }
    }

    // the firmware turns the light under the keys itself and tells in this one file, which is read only then
    FileView {
        id: _keyLight
        path: SystemTools.keyboardLight && ShellSettings.osdEnabled
            ? "/sys/class/leds/" + SystemTools.keyboardLight.name + "/brightness_hw_changed" : ""
        watchChanges: true
        printErrors: false
        property bool pressed: false
        onFileChanged: { pressed = true; reload() }
        // the level it holds from an earlier press is no news
        onLoaded: if (pressed) root._showKeyLight(_keyLight.text(), SystemTools.keyboardLight?.max ?? 0)
    }
    function _showKeyLight(raw: string, max: int): void {
        const level = /^[0-9]+$/.test(raw.trim()) && max > 0 ? Number(raw) / max : -1
        if (level < 0 || level > 1) return
        root.show("keyboardlight", "󰌌", level, "Keyboard light · " + Math.round(level * 100) + "%", false)
    }

    // the watchers below sit on a null target while the session is idle, so a threshold
    // crossed during idle is never delivered; the wake replay re-runs these, and each
    // guard re-reads its own state so only what is still true is shown
    function _alertBatteryLow(): void {
        if (!Battery.available || !Battery.low || Battery.alertWarning !== "low"
                || !ShellSettings.osdBatteryWarn) return
        const label = "Battery low · " + Math.round(Battery.pct) + "%"
            + (Battery.estimateLabel ? " · " + Battery.estimateLabel : "")
        root.showAlert("battery", Battery.icon, Battery.pct / 100, label, Theme.warning)
    }
    function _alertBatteryCritical(): void {
        if (!Battery.available || !Battery.critical || Battery.alertWarning !== "critical"
                || !ShellSettings.osdBatteryWarn || SystemAlerts.criticalPopsUp) return
        const label = "Battery critical · " + Math.round(Battery.pct) + "%"
            + (Battery.estimateLabel ? " · " + Battery.estimateLabel : "")
        root.showAlert("battery", Battery.icon, Battery.pct / 100, label, Theme.error)
    }
    // only a charge observed during this session can complete. Keep it pending
    // while idle or disabled, so waking can still show a completed charge once
    property int _lastChargeRevision: 0
    function _alertBatteryFull(): void {
        if (!Battery.available || !Battery.full || !Battery.onAc || !Battery.chargeComplete
                || Battery.chargeRevision <= root._lastChargeRevision
                || !ShellSettings.osdChargedNotify || !root._armed
                || !root._presentationAllowed(Idle.isIdle, ShellSettings.osdEnabled)) return
        root._lastChargeRevision = Battery.chargeRevision
        root.showAlert("battery", Battery.icon, 1.0, "Fully charged · " + Math.round(Battery.pct) + "%", Theme.success)
    }
    function _alertTempHot(): void {
        if (!CpuTemp.hot || !ShellSettings.osdTempWarn) return
        root.showAlert("temp", "󰔏", Math.min(1.0, (CpuTemp.temp - 50) / 65),
            "CPU hot · " + Math.round(CpuTemp.temp) + "°", Theme.warning)
    }
    function _alertTempCritical(): void {
        if (!CpuTemp.critical || !ShellSettings.osdTempWarn || SystemAlerts.criticalPopsUp) return
        root.showAlert("temp", "󰔏", Math.min(1.0, (CpuTemp.temp - 50) / 65),
            "CPU critical · " + Math.round(CpuTemp.temp) + "°", Theme.error)
    }
    // the watchers carry their osdEnabled gate in their target binding, so the replay has to apply it itself
    function _replayBatteryAlerts(): void {
        if (!ShellSettings.osdEnabled) return
        if (Battery.alertWarning === "critical") root._alertBatteryCritical()
        else root._alertBatteryLow()
        root._alertBatteryFull()
    }
    function _replayAlerts(): void {
        if (!ShellSettings.osdEnabled) return
        root._replayBatteryAlerts()
        root._replayTempAlerts()
    }
    function _replayTempAlerts(): void {
        if (!ShellSettings.osdEnabled) return
        if (CpuTemp.critical) root._alertTempCritical()
        else root._alertTempHot()
    }

    Connections {
        target: root._batteryWatcherWanted ? Battery : null
        function onAlertWarningChanged() { Qt.callLater(root._replayBatteryAlerts) }
        function onNearlyEmptyChanged() { if (Battery.nearlyEmpty) Qt.callLater(root._replayBatteryAlerts) }
        function onChargeRevisionChanged() { Qt.callLater(root._replayBatteryAlerts) }
    }
    Connections {
        target: ShellSettings.osdEnabled && !Idle.isIdle ? Battery : null
        function onOnBatteryChanged() {
            if (Battery.onBattery) _plugIn.stop()
            else _plugIn.restart()
        }
    }

    // the charger going in: the pill that would show it leaves the bar at that moment. A little later, as the battery
    // names its new state after the power source does. One plugged in during a sleep is no news at the wake
    function plugLine(charging: bool, pct: real): string {
        return (charging ? "Charging" : "Plugged in") + " · " + Math.round(pct) + "%"
    }
    property real _wokeAt: 0
    Connections { target: DateTime; function onWoke() { root._wokeAt = Date.now() } }
    function _sayPlugged(onAc: bool, charging: bool, icon: string, pct: real): void {
        if (onAc && !ControlSurfaces.anyOpen && Math.abs(Date.now() - root._wokeAt) > 15000)
            root.showAlert("charge", charging ? icon : "󰚥", pct / 100, root.plugLine(charging, pct), Theme.accent)
    }
    Timer {
        id: _plugIn
        interval: 1000
        onTriggered: {
            DateTime.catchUp()
            root._sayPlugged(Battery.onAc, Battery.charging, Battery.icon, Battery.pct)
        }
    }

    Connections {
        target: root._tempWatcherWanted ? CpuTemp : null
        function onHotChanged() { root._alertTempHot() }
        function onCriticalChanged() { root._alertTempCritical() }
    }

    Connections {
        target: NotifWatch
        function onConflictChanged() {
            if (NotifWatch.conflict.length === 0) return
            root.showAlert("notif", "󰂛", 0, "Notifications blocked · " + NotifWatch.conflict, Theme.warning)
        }
    }

    // a laptop's mode key or a power source switch changes the mode out of sight; a first read or a daemon restart
    // is no change, and an open control surface already shows its own
    function powerChangeShown(was: string, now: string, surfaceOpen: bool): bool {
        return was.length > 0 && now.length > 0 && was !== now && !surfaceOpen
    }
    property string _powerProfile: ""
    Component.onCompleted: root._powerProfile = PowerProfiles.profile
    Connections {
        target: PowerProfiles
        function onProfileChanged() {
            const now = PowerProfiles.profile
            if (root.powerChangeShown(root._powerProfile, now, ControlSurfaces.anyOpen))
                root.showAlert("power", PowerProfiles.glyph, 0, PowerProfiles.label, Theme.accent)
            root._powerProfile = now
        }
        function onLastErrorChanged() {
            if (PowerProfiles.lastError.length > 0 && !ControlSurfaces.anyOpen)
                root.showAlert("power", PowerProfiles.glyph, 0, PowerProfiles.lastError, Theme.warning)
        }
    }

    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (Idle.isIdle) { root._clearEntries(); return }
            root._replayAlerts()
        }
    }

    Connections {
        target: ShellSettings
        function onOsdEnabledChanged() {
            if (!ShellSettings.osdEnabled) root._clearEntries()
            else Qt.callLater(root._replayAlerts)
        }
        function onOsdBatteryWarnChanged() { Qt.callLater(root._replayBatteryAlerts) }
        function onOsdChargedNotifyChanged() { Qt.callLater(root._replayBatteryAlerts) }
        function onOsdTempWarnChanged() { Qt.callLater(root._replayTempAlerts) }
    }
}
