pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int currentBrightness: 0
    property int maxBrightness:     0
    property string _device:        ""
    readonly property string deviceName: root._device
    property var devices:           []
    property bool ready:            false
    readonly property bool toolAvailable:  SystemTools.hasBrightnessctl
    readonly property bool controllable: toolAvailable && ready
        && maxBrightness > 0 && _device.length > 0 && !root.panelOff
    // docked with the lid closed the backlight still answers, and every reading and key went to a panel nobody can see
    readonly property bool panelOff: root.panelOffFor(root.devices.find(d => d.name === root._device)?.panel ?? false,
        Quickshell.screens.map(s => s.name))
    function panelOffFor(panel: bool, screens): bool {
        return panel && !screens.some(name => Monitors.builtIn(name))
            && screens.some(name => /^(DP|HDMI|DVI|VGA)-/i.test(name))
    }
    // brightnessctl needs its udev rule or video-group membership to write sysfs; without
    // it the write fails, refresh() snaps the value back, and nothing else says why
    property string lastError: ""
    property bool _listed: false
    property bool _currentValid: false
    property bool _maxValid: false
    property int _reprobeAttempts: 0
    property bool _applyQueued: false

    readonly property string deviceChoice: {
        const wanted = ShellSettings.brightnessDevice
        for (let i = 0; i < devices.length; i++)
            if (devices[i].name === wanted) return wanted
        return ""
    }
    // sysfs names say which driver owns a backlight; the menu says it in words
    function deviceKind(name: string): string {
        const n = String(name || "").toLowerCase()
        return /^amdgpu_bl/.test(n) ? "AMD graphics"
            : /^intel_backlight/.test(n) ? "Intel graphics"
            : /^nvidia_wmi_ec/.test(n) ? "NVIDIA firmware"
            : /^nvidia/.test(n) ? "NVIDIA graphics"
            : /^acpi_video/.test(n) ? "ACPI firmware"
            : /^apple-panel/.test(n) ? "Apple panel"
            : /^ddcci/.test(n) ? "External display"
            : ""
    }

    function choicesFor(list): var {
        const out = [{ value: "", label: "Automatic" }]
        const kinds = list.map(d => root.deviceKind(d.name))
        for (let i = 0; i < list.length; i++) {
            // two of one kind (acpi_video0 and 1) keep the names that tell them apart
            const unique = kinds[i].length > 0 && kinds.indexOf(kinds[i]) === kinds.lastIndexOf(kinds[i])
            out.push({ value: list[i].name, label: unique ? kinds[i] : list[i].name })
        }
        return out
    }
    readonly property var deviceChoices: root.choicesFor(devices)

    readonly property real   pct: maxBrightness > 0
        ? Math.max(0, Math.min(1, currentBrightness / maxBrightness)) : 0
    readonly property int    percent: Math.round(pct * 100)
    readonly property int    stepPct: 5
    readonly property string label:   `${percent}%`
    readonly property string icon: root.iconFor(root.pct)
    // shared with an external display that stands in for the backlight on the bar
    function iconFor(level: real): string {
        if (level <= 0)      return "󰃝"
        if (level < 0.33)    return "󰃞"
        if (level < 0.66)    return "󰃟"
        return "󰃠"
    }

    property int pendingPercent: percent
    onPercentChanged: pendingPercent = percent

    // like volume, a notch lands on the step grid rather than keeping an odd starting level; under 20 levels a 5% notch can round onto the level already set, so it moves at least one
    function notchLevel(percent: int, level: int, maxLevel: int, delta: int): int {
        const notches = Math.round(delta / root.stepPct)
        const base = notches > 0 ? Math.floor(percent / root.stepPct)
            : Math.ceil(percent / root.stepPct)
        const target = notches === 0 ? percent + delta : (base + notches) * root.stepPct
        let next = Math.max(1, Math.round(maxLevel * Math.max(1, Math.min(100, target)) / 100))
        if (delta > 0 && next <= level) next = level + 1
        else if (delta < 0 && next >= level) next = level - 1
        return Math.max(1, Math.min(maxLevel, next))
    }

    // every display together, as the bar's wheel and `silere brightness` move them: the backlight and each DDC monitor
    function stepAll(notches: int): void {
        const delta = notches * root.stepPct
        root.bumpBy(delta)
        DisplayBrightness.bumpAllBy(delta, root.controllable ? root.deviceName : "")
    }

    function bumpBy(delta: int): void {
        if (!controllable || delta === 0) return
        const next = root.notchLevel(pendingPercent, currentBrightness, maxBrightness, delta)
        if (next === currentBrightness) return
        currentBrightness = next
        _applyDebounce.restart()
    }

    function setPercent(p: real): void {
        if (!controllable || !isFinite(p)) return
        const clamped = Math.max(1, Math.min(100, Math.round(p)))
        if (clamped === pendingPercent) return
        pendingPercent = clamped
        currentBrightness = Math.max(1, Math.round(maxBrightness * (clamped / 100)))
        _applyDebounce.restart()
    }

    function refresh(): void {
        if (!toolAvailable || !_device || _applyDebounce.running || _setProc.running) return
        _brightnessFile.reload()
    }

    function rescan(): void {
        if (!root.toolAvailable) return
        root._reprobeAttempts = 0
        _reprobe.restart()
    }

    // a write error outlives every read, so a retry asks again from a clean slate; the next failed write sets it back
    function retry(): void {
        root.lastError = ""
        root.rescan()
    }

    function _syncToolAvailability(): void {
        if (!SystemTools.ready) return
        if (root.toolAvailable) {
            root._init()
            return
        }

        _reprobe.stop()
        _applyDebounce.stop()
        if (_listProc.running) _listProc.running = false
        if (_setProc.running) _setProc.running = false
        root._listed = false
        root._currentValid = false
        root._maxValid = false
        root._applyQueued = false
        root._reprobeAttempts = 0
        root.ready = false
        root.currentBrightness = 0
        root.maxBrightness = 0
        root.devices = []
        root._device = ""
        root.lastError = ""
    }

    Component.onCompleted: _syncToolAvailability()

    function _init(): void {
        if (_listed || !SystemTools.ready) return
        if (!toolAvailable) {
            ready = false
            maxBrightness = 0
            return
        }
        _listed = true
        _listProc.running = true
    }

    Connections {
        target: SystemTools
        function onReadyChanged() { root._syncToolAvailability() }
        function onScanRevisionChanged() { root._syncToolAvailability() }
    }

    Connections {
        target: ShellSettings
        function onBrightnessDeviceChanged() { root._selectDevice() }
    }

    Connections {
        target: MenuState
        function onOpenChanged() {
            if (MenuState.open && root.toolAvailable) {
                // backlight devices can appear after login (dock/GPU hot-plug). Relist on the user-driven menu edge instead of polling while idle
                root._reprobeAttempts = 0
                _reprobe.restart()
            }
        }
    }

    function _queueReprobe(): void {
        if (root._device.length === 0 || root._reprobeAttempts >= 3) return
        root._reprobeAttempts++
        _reprobe.restart()
    }

    function _syncReady(): void {
        root.ready = root._currentValid && root._maxValid
        if (root.ready) root._reprobeAttempts = 0
    }

    function _deviceScore(device): int {
        let score = device.type === "raw" ? 300 : device.type === "platform" ? 200 : 100
        const name = device.name.toLowerCase()
        if (/^(amdgpu_bl|intel_backlight|apple-panel|nvidia_wmi_ec_backlight)/.test(name)) score += 80
        else if (/^(nvidia|acpi_video)/.test(name)) score += 40
        else if (name.startsWith("ddcci")) score -= 180
        return score
    }

    function _selectDevice(): void {
        const wanted = ShellSettings.brightnessDevice
        let chosen = null
        for (let i = 0; i < devices.length; i++) {
            const d = devices[i]
            if (wanted.length > 0 && d.name === wanted) { chosen = d; break }
            if (wanted.length === 0 && (!chosen || root._deviceScore(d) > root._deviceScore(chosen))) chosen = d
        }
        if (!chosen && devices.length > 0) {
            chosen = devices[0]
            for (let i = 1; i < devices.length; i++)
                if (root._deviceScore(devices[i]) > root._deviceScore(chosen)) chosen = devices[i]
        }

        const next = chosen ? chosen.name : ""
        if (root._device === next) {
            if (next.length > 0) {
                root.refresh()
                if (!root._maxValid) _maxBrightnessFile.reload()
            }
            return
        }
        root.ready = false
        root._currentValid = false
        root._maxValid = false
        root._applyQueued = false
        _applyDebounce.stop()
        root.lastError = ""
        root.currentBrightness = 0
        root.maxBrightness = 0
        root._device = next
        if (next.length > 0) root.refresh()
    }

    // a hybrid laptop's idle GPU keeps a backlight for a disconnected panel; dropped unless every one is dark
    function parseDevices(raw: string): var {
        const all = []
        for (const line of String(raw || "").split(/\r?\n/)) {
            const p = line.split("\t")
            const max = p.length >= 3 ? Number(p[2]) : 0
            if (p.length >= 3 && /^[A-Za-z0-9_.:+@-]+$/.test(p[0]) && isFinite(max) && max > 0)
                all.push({ name: p[0], type: p[1], max: max, dark: p[3] === "1", panel: p[4] === "1" })
        }
        const lit = all.filter(d => !d.dark)
        return lit.length > 0 ? lit : all
    }

    BoundedProcess {
        id: _listProc
        timeoutMs: 5000
        command: ["bash", "-c",
            "for d in /sys/class/backlight/*; do " +
            "  [ -d \"$d\" ] || continue; " +
            "  n=${d##*/}; t=; m=; dark=0; panel=0; " +
            "  IFS= read -r t < \"$d/type\" 2>/dev/null || t=; " +
            "  IFS= read -r m < \"$d/max_brightness\" 2>/dev/null || m=; " +
            "  case $m in ''|*[!0-9]*) continue;; esac; " +
            "  [ \"$m\" -gt 0 ] || continue; " +
            "  p=$(readlink -f \"$d/device\" 2>/dev/null); " +
            "  case ${p##*/} in " +
            "    card*-*) s=; IFS= read -r s < \"$p/status\" 2>/dev/null; [ \"$s\" = disconnected ] && dark=1; " +
            "      case ${p##*/} in *-eDP-*|*-LVDS-*|*-DSI-*) panel=1;; esac;; " +
            "    *) seen=0; on=0; " +
            "      for s in \"$p\"/drm/card*/card*-eDP-*/status \"$p\"/drm/card*/card*-LVDS-*/status \"$p\"/drm/card*/card*-DSI-*/status; do " +
            "        [ -r \"$s\" ] || continue; seen=1; v=; IFS= read -r v < \"$s\"; [ \"$v\" = disconnected ] || on=1; " +
            "      done; " +
            "      panel=$on; [ $seen = 1 ] && [ $on = 0 ] && dark=1;; " +
            "  esac; " +
            "  printf '%s\\t%s\\t%s\\t%s\\t%s\\n' \"$n\" \"$t\" \"$m\" \"$dark\" \"$panel\"; " +
            "done"]
        stdout: StdioCollector { id: _listOut }
        onExited: (code) => {
            if (!_listProc.completedSuccessfully(code)) { root.ready = false; root._listed = false; return }
            root.devices = root.parseDevices(_listOut.text)
            root._selectDevice()
        }
    }

    Timer {
        id: _reprobe
        interval: 800
        onTriggered: {
            if (_listProc.running) { restart(); return }
            root._listed = false
            root._init()
        }
    }

    function _readValue(file): real {
        const value = parseInt((file.text() || "").trim())
        return !isNaN(value) && value >= 0 ? value : -1
    }

    // a key bound to brightnessctl, pressed on at an end of the range, writes the level already there
    signal pressedOn()
    property bool _written: false
    function _applyBrightnessRead(value: real, written = false): void {
        // a refresh started before a drag or scroll can finish after it. Ignore
        // that old read until the write completes and refreshes the actual level
        if (_applyDebounce.running || _setProc.running) return
        if (written && root.ready && value === root.currentBrightness && (root.percent >= 100 || root.percent <= root.stepPct)) root.pressedOn()
        root._currentValid = value >= 0
        if (root._currentValid) root.currentBrightness = value
        else {
            // not ready before the zero, or the OSD shows a vanished backlight as 0%
            root._syncReady()
            root.currentBrightness = 0
            root._queueReprobe()
        }
        root._syncReady()
    }

    FileView {
        id: _brightnessFile
        path: root._device.length > 0 ? "/sys/class/backlight/" + root._device + "/brightness" : ""
        watchChanges: root._device.length > 0
        printErrors: false
        onLoaded: {
            const written = root._written
            root._written = false
            root._applyBrightnessRead(root._readValue(_brightnessFile), written)
        }
        onLoadFailed: root._applyBrightnessRead(-1)
        // stale readback during a pending write would discard queued scroll steps
        onFileChanged: {
            if (_applyDebounce.running || _setProc.running) return
            root._written = true
            reload()
        }
    }

    FileView {
        id: _maxBrightnessFile
        path: root._device.length > 0 ? "/sys/class/backlight/" + root._device + "/max_brightness" : ""
        printErrors: false
        onLoaded: {
            const value = root._readValue(_maxBrightnessFile)
            root._maxValid = value > 0
            if (root._maxValid) root.maxBrightness = value
            else {
                root._syncReady()
                root.maxBrightness = 0
                root._queueReprobe()
            }
            root._syncReady()
        }
        onLoadFailed: {
            root._maxValid = false
            root._syncReady()
            root.maxBrightness = 0
            root._queueReprobe()
        }
    }

    // a firmware hotkey notifies only actual_brightness, whose value amdgpu reports on its own hardware scale
    FileView {
        path: root._device.length > 0
            ? "/sys/class/backlight/" + root._device + "/actual_brightness" : ""
        watchChanges: root._device.length > 0
        printErrors: false
        onFileChanged: if (!_applyDebounce.running && !_setProc.running) _brightnessFile.reload()
    }

    property Timer _applyDebounceTimer: Timer {
        id: _applyDebounce
        interval: 50
        onTriggered: {
            if (!root.controllable || !SystemTools.writesDevices) return
            if (_setProc.running) {
                root._applyQueued = true
                return
            }
            root._applyQueued = false
            _setProc.device = root._device
            // raw, not percent: brightnessctl rounds 1% of a 15-step backlight down to off
            _setProc.exec(["brightnessctl", "-d", root._device, "set", String(root.currentBrightness), "-q"])
        }
    }

    // bounded: a DDC/CI backlight writes over i2c and can block on a sleeping monitor, and onExited is the only thing that clears _applyQueued
    BoundedProcess {
        id: _setProc
        property string device: ""
        timeoutMs: 5000
        stderr: StdioCollector { id: _setErr }
        onExited: code => {
            if (!root.toolAvailable) {
                root.lastError = ""
                root._applyQueued = false
                return
            }
            root._acceptWriteResult(_setProc.device, code, _setProc.timedOut, _setErr.text)
            if (root._applyQueued) {
                root._applyQueued = false
                if (!_applyDebounce.running) _applyDebounce.restart()
            } else if (!_applyDebounce.running) {
                Qt.callLater(root.refresh)
            }
        }
        onTimeoutReached: {
            root._acceptWriteResult(_setProc.device, -1, true, "")
        }
    }

    function _acceptWriteResult(device: string, code: int, timedOut: bool, error: string): void {
        // the display can change mid-write; the old write's result must not touch the new display's status or queue
        if (device !== root._device || !root.toolAvailable) return
        if (timedOut) root.lastError = "Brightness write timed out"
        else root.lastError = code === 0 ? ""
            : SafeText.lastNonEmptyLine(error, "Could not set brightness")
    }
}
