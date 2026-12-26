pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // the preview leaves the desktop's own lights alone, so it offers no slider that could not move them
    readonly property bool toolAvailable: SystemTools.hasBusctl && !SystemTools.preview
    readonly property bool _sliderShown: ControlSurfaces.lightsShown
        || (MenuState.open && MenuState.settingsActive && MenuState.settingsSection === "devices")
    readonly property bool _wanted: root.toolAvailable && !Idle.isIdle
        && (root._sliderShown || (MenuState.open && MenuState.settingsActive && MenuState.settingsSection === "updates"))
    property var devices: []
    property string preferredKey: ""
    readonly property var selected: root.devices.find(d => d.key === root.preferredKey) || root.devices[0] || null
    readonly property string key: root.selected ? root.selected.key : ""
    readonly property int maximum: root.selected ? root.selected.maximum : 0
    readonly property bool ready: root.toolAvailable && root.maximum > 0
    property int currentLevel: 0
    property int _confirmedLevel: 0
    property string _currentKey: ""
    property string _readError: ""
    property string _writeError: ""
    readonly property string lastError: root._writeError || root._readError
    // the LED's device part, "asus" of asus::kbd_backlight, from UPower's NativePath as busctl prints it
    function lightName(identity: string): string {
        const led = String(identity || "").replace(/^s "|"$/g, "").split("/").pop().split(":")
        return identity === "unknown" ? "" : (led[0] || led[1] || "").replace(/[^A-Za-z0-9_.-]/g, "").slice(0, 32)
    }
    // two lights told apart by name; the ordinal stays for a nameless or repeated one. UPower's own light for all of
    // them is the one with an empty name
    function choicesFor(devices): var {
        const names = devices.map(d => root.lightName(d.identity))
        return devices.map((d, i) => ({ value: d.key,
            label: d.identity === 's ""' && devices.length > 1 ? "All keyboard lights" : names[i] && names.indexOf(names[i]) === names.lastIndexOf(names[i])
                ? "Keyboard light · " + names[i] : "Keyboard light " + (i + 1) }))
    }
    readonly property var choices: root.choicesFor(root.devices)
    property int _generation: 0
    property int _discoveryGeneration: 0
    property int _revision: 0
    property int _publishingRevision: 0
    property bool _queued: false
    property bool _refreshPending: false

    function parseDevices(raw: string): var {
        const out = []
        for (const line of raw.split(/\r?\n/)) {
            const f = line.split("\t")
            if (f.length !== 4 || !/^\/org\/freedesktop\/UPower\/KbdBacklight(\/[A-Za-z0-9_]+)?$/.test(f[0])
                    || !/^[0-9]+$/.test(f[1]) || !/^[0-9]+$/.test(f[2]) || !f[3]) continue
            const level = Number(f[1]), maximum = Number(f[2])
            if (!isFinite(level) || !isFinite(maximum) || maximum <= 0 || maximum > 2147483647 || level > maximum) continue
            const key = f[0] + "|" + f[3]
            if (!out.some(d => d.key === key)) out.push({ key: key, path: f[0], identity: f[3], level: level, maximum: maximum })
        }
        return out
    }

    function rescan(): void {
        if (!root.toolAvailable) return
        if (_list.running) { root._refreshPending = true; return }
        root._refreshPending = false
        _list.revision = root._revision
        _list.generation = root._discoveryGeneration
        _list.running = true
    }

    // a write error outlives the polls, so a retry asks again from a clean slate; the next failed write sets it back
    function retry(): void {
        root._writeError = ""
        root.rescan()
    }

    on_WantedChanged: if (root._wanted) root.rescan()
    Component.onCompleted: if (root._wanted) root.rescan()
    onToolAvailableChanged: {
        root._discoveryGeneration++
        if (!root.toolAvailable) {
            root.devices = []
            root._readError = ""
            root._writeError = ""
            root._refreshPending = false
        } else if (root._wanted) Qt.callLater(root.rescan)
    }

    function _select(): void {
        const selected = root.selected
        const nextKey = selected ? selected.key : ""
        if (nextKey !== root._currentKey) {
            root._generation++
            root._revision++
            root._currentKey = nextKey
            root._queued = false
            _apply.stop()
            root._writeError = ""
            root.currentLevel = selected ? selected.level : 0
            root._confirmedLevel = root.currentLevel
        } else if (!root._queued && !_set.running && root._publishingRevision === root._revision && root.selected) {
            root.currentLevel = root.selected.level
            root._confirmedLevel = root.currentLevel
        }
    }
    onSelectedChanged: root._select()
    onKeyChanged: root._select()

    function setLevel(level: real): void {
        if (!root.ready || !isFinite(level) || Quickshell.env("SILERE_SANDBOX") === "1") return
        const next = Math.max(0, Math.min(root.maximum, Math.round(level)))
        if (root.currentLevel === next) return
        root._revision++
        root.currentLevel = next
        root._queued = true
        _apply.restart()
    }

    readonly property Timer _applyTimer: Timer {
        id: _apply
        interval: 75
        onTriggered: {
            if (!root.ready || !root._queued || _set.running) return
            root._queued = false
            _set.key = root.key
            _set.generation = root._generation
            _set.level = root.currentLevel
            _set.exec(["bash", Quickshell.shellDir + "/scripts/keyboard-brightness.sh", "write",
                root.selected.path, String(root.currentLevel), root.selected.identity])
        }
    }
    readonly property Timer _pollTimer: Timer {
        // read back a light that exists and retry a failed read; a machine without one is rescanned at each open
        interval: root.ready ? 3000 : 15000
        // only where its slider shows: on any other page each read-back ran a handful of busctl calls for nothing
        running: root._wanted && root._sliderShown && (root.ready || root._readError.length > 0)
        repeat: true
        onTriggered: if (root._file.length > 0 && root._readError.length === 0) _level.reload(); else root.rescan()
    }
    // the light's own file: the full read is a dozen busctl calls, too much for a look every three seconds
    function levelFile(identity: string): string {
        const m = /^s "(\/sys\/[^"]*\/leds\/[^"\/]+)"$/.exec(identity)
        return m ? m[1] + "/brightness" : ""
    }
    readonly property string _file: root.selected ? root.levelFile(root.selected.identity) : ""
    function _applyFile(raw: string): void {
        const level = /^[0-9]+$/.test(raw.trim()) ? Number(raw) : -1
        if (level < 0 || level > root.maximum || root._queued || _set.running || _list.running) return
        root.currentLevel = level
        root._confirmedLevel = level
    }
    FileView {
        id: _level
        path: _pollTimer.running ? root._file : ""
        printErrors: false
        onLoaded: root._applyFile(_level.text())
        onLoadFailed: if (root._wanted) root.rescan()
    }
    BoundedProcess {
        id: _list
        property int revision: 0
        property int generation: -1
        timeoutMs: 15000
        command: ["bash", Quickshell.shellDir + "/scripts/keyboard-brightness.sh", "list"]
        stdout: StdioCollector { id: _listOut }
        onExited: code => {
            if (root.toolAvailable && generation === root._discoveryGeneration) {
                const complete = completedSuccessfully(code)
                const found = root.parseDevices(_listOut.text)
                // each row is one light read to the end; one that failed must not take the others' sliders with it
                if (complete || found.length > 0) {
                    root._publishingRevision = revision
                    root.devices = found
                }
                root._readError = complete ? "" : found.length > 0 ? "Some keyboard lights could not be read. Check UPower."
                    : "Could not read keyboard lighting. Check UPower."
            }
            if (root._refreshPending && root._wanted) Qt.callLater(root.rescan)
        }
    }
    BoundedProcess {
        id: _set
        property string key: ""
        property int generation: -1
        property int level: 0
        timeoutMs: 8000
        onExited: code => {
            if (generation === root._generation && key === root.key && root.toolAvailable) {
                if (completedSuccessfully(code)) {
                    root._writeError = ""
                    root._confirmedLevel = level
                }
                // only the final failure rolls back the slider, since a queued level belongs to a newer adjustment
                else if (!root._queued) {
                    // 3: the light at that path is another one now (a keyboard swapped), not a permission
                    root._writeError = code === 3 ? "The keyboard light changed meanwhile. Try again."
                        : "Keyboard light could not be changed. Check UPower permissions."
                    root.currentLevel = root._confirmedLevel
                }
            }
            // a read that began before this write landed still carries the level from before it
            root._revision++
            if (root._queued) _apply.restart()
            else root.rescan()
        }
    }
}
