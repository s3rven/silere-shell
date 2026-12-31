pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    readonly property string directory: ConfigStore.directory.length > 0
        ? ConfigStore.directory + "/hooks" : ""

    // the scan probes these names rather than listing the directory, so a file dropped there under any other name is never a path this can execute
    readonly property var events: [
        "battery-critical",
        "dnd-changed",
        "idle-changed",
        "media-changed",
        "network-changed",
        "notification",
        "power-source-changed",
        "started",
        "theme-changed",
        "update-available",
        "workspace-changed"
    ]

    readonly property int maxArgChars: 512
    readonly property int maxArgs: 4

    readonly property int maxRunsPerSecond: 20
    readonly property int maxCriticalRunsPerSecond: 2
    readonly property int maxRuntimeMs: 30000
    // timeout owns a process group, while the inner shell stays alive until ordinary
    // background children leave it; otherwise timeout exits with the hook entrypoint
    readonly property int _containGraceMs: 2000
    readonly property bool _contained: SystemTools.hasTimeout
    readonly property string _groupWaitScript: '"$@"; code=$?; '
        + 'IFS= read -r own < /proc/self/stat || exit "$code"; '
        + 'self=${own%% *}; rest=${own##*) }; set -- $rest; group=$3; outer=$PPID; '
        // the containing deadline already bounds the run, so poll slowly. What the hook leaves was forked after this
        // shell, so only newer pids are read (a scan of every process cost ~20 ms), all of them once the counter wrapped
        + 'while :; do alive=false; last=0; read -r last 2>/dev/null < /proc/sys/kernel/ns_last_pid; '
        + 'for dir in /proc/[0-9]*; do pid=${dir#/proc/}; '
        + '{ [ "$pid" -gt "$self" ] || [ "$last" -lt "$self" ]; } || continue; '
        + 'IFS= read -r line 2>/dev/null < "$dir/stat" || continue; rest=${line##*) }; set -- $rest; '
        + '[ "${1:-}" != Z ] && [ "${3:-}" = "$group" ] '
        + '&& [ "$pid" != "$self" ] && [ "$pid" != "$outer" ] '
        + '&& { alive=true; break; }; done; $alive || exit "$code"; sleep 0.25; done'

    property var _present: ({})
    property var _found: ({})
    property var _runTimes: []
    property var _criticalTimes: []
    property bool _throttled: false
    readonly property bool armed: true

    function has(event: string): bool {
        return root._present[event] === true
    }

    // a negative age is a run stamped before the wall clock stepped back, not a recent one
    function _recent(ageMs: real): bool { return ageMs >= 0 && ageMs < 1000 }

    // one rolling second of run times per allowance: a full second refuses and keeps its times
    function _allows(times: string, limit: int): bool {
        const now = Date.now()
        const recent = root[times].filter(t => root._recent(now - t))
        const allowed = recent.length < limit
        if (allowed) recent.push(now)
        root[times] = recent
        return allowed
    }

    // a notification flood or a workspace event storm reaches here once per event; without a ceiling each one is another spawn
    function _budgetAllows(): bool { return root._allows("_runTimes", root.maxRunsPerSecond) }

    // a flood must not swallow a critical battery crossing, so it draws on a small separate allowance when the shared bucket is spent
    function _criticalAllows(): bool { return root._allows("_criticalTimes", root.maxCriticalRunsPerSecond) }

    function fire(event: string, args): void {
        if (root._present[event] !== true) return
        const argv = [root.directory + "/" + event]
        const list = args || []
        const n = Math.min(list.length, root.maxArgs)
        for (let i = 0; i < n; i++)
            argv.push(SafeText.singleLineText(String(list[i]), root.maxArgChars))
        if (!root._budgetAllows()
                && !(event === "battery-critical" && root._criticalAllows())) {
            if (!root._throttled) {
                root._throttled = true
                console.warn("silere-shell: hooks exceeded "
                    + root.maxRunsPerSecond + " runs/s; dropping until it settles")
            }
            // a state change is recorded as seen before it fires, so a refused one would never come back; a
            // notification is the flood itself
            if (event !== "notification") { root._queue(event, argv); root._drainLater.restart() }
            return
        }
        root._throttled = false
        // through the queue: a refused copy of this event still waiting there would otherwise run after it, on stale arguments
        root._queue(event, argv)
        root._drain()
    }
    readonly property Timer _drainLater: Timer { interval: 1000; onTriggered: root._drain() }

    // execDetached reports no exit, so a rate cap alone cannot bound how many are alive at once
    component HookRunner: BoundedProcess {
        id: runner
        property string hookPath: ""
        // a hook is the user's program, not the shell: a qs it starts must not claim the shell's global shortcuts or config
        environment: ({ "SILERE_GLOBAL_SHORTCUTS": null, "QS_CONFIG_PATH": null })
        // only a backstop once `timeout` owns the deadline: killing the wrapper leaves the group
        // behind, so this must fire later than the wrapper's own term-then-kill window
        timeoutMs: root._contained
            ? root.maxRuntimeMs + root._containGraceMs + 3000
            : root.maxRuntimeMs
        onRunningChanged: if (!running) Qt.callLater(root._drain)
        onExited: (code) => {
            if (code === 124 || code === 128 + 9)
                console.warn("silere-shell: hook ran past "
                    + root.maxRuntimeMs + "ms and was terminated: " + runner.hookPath)
            // its output goes nowhere: name a failing hook, once per scan
            else if (code !== 0 && !root._failNamed[runner.hookPath]) {
                root._failNamed[runner.hookPath] = true
                console.warn("silere-shell: hook exited " + code + ": " + runner.hookPath)
            }
        }
        onTimeoutReached: console.warn("silere-shell: hook ran past "
            + runner.timeoutMs + "ms and was terminated: " + runner.hookPath)
    }

    property HookRunner _runner0: HookRunner {}
    property HookRunner _runner1: HookRunner {}
    property HookRunner _runner2: HookRunner {}
    property HookRunner _runner3: HookRunner {}
    readonly property var _runners: [_runner0, _runner1, _runner2, _runner3]

    property var _queued: ({})
    property var _queueOrder: []

    // seconds, and never below 1: `timeout 0` means "no limit"
    function _wrapArgv(argv): var {
        const secs = Math.max(1, Math.round(root.maxRuntimeMs / 1000))
        const grace = Math.max(1, Math.round(root._containGraceMs / 1000))
        return ["timeout", "--kill-after=" + grace, String(secs),
            "bash", "-c", root._groupWaitScript, "silere-hook"].concat(argv)
    }

    function _containedArgv(argv): var {
        return root._contained ? root._wrapArgv(argv) : argv
    }

    function runAction(argv): void {
        // a bar action starts while its mark is still under the pointer
        if (!root._budgetAllows() || !root._claimRunner(argv))
            console.warn("silere-shell: could not start the indicator action while hook runners are busy")
    }

    function _claimRunner(argv): bool {
        for (let i = 0; i < root._runners.length; i++) {
            const runner = root._runners[i]
            if (runner.running) continue
            runner.hookPath = argv[0]
            runner.command = root._containedArgv(argv)
            runner.running = true
            return true
        }
        return false
    }

    // a repeat of a waiting event is the same event: only the newest arguments are still true
    function _queue(event: string, argv): void {
        if (root._queued[event] === undefined) root._queueOrder.push(event)
        root._queued[event] = argv
    }

    function _drain(): void {
        while (root._queueOrder.length > 0) {
            if (!root._claimRunner(root._queued[root._queueOrder[0]])) return
            delete root._queued[root._queueOrder.shift()]
        }
    }

    property var _failNamed: ({})
    function rescan(): void {
        if (root.directory.length === 0 || _scan.running) return
        _rescanTimer.stop()
        root._found = ({})
        root._failNamed = ({})
        _scan.running = true
    }

    readonly property int _minRescanDelayMs: 5000
    readonly property int _maxRescanDelayMs: 120000
    property int _rescanDelayMs: 0

    function _acceptScanResult(code: int, timedOut: bool): void {
        // a failed or truncated scan says nothing about which hooks were removed
        if (code !== 0 || timedOut) {
            root._found = ({})
            root._rescanDelayMs = root._rescanDelayMs > 0
                ? Math.min(root._rescanDelayMs * 2, root._maxRescanDelayMs)
                : root._minRescanDelayMs
            _rescanTimer.restart()
            return
        }
        _rescanTimer.stop()
        root._present = Object.assign({}, root._found)
        root._found = ({})
        root._rescanDelayMs = 0
        // once a start, after the first scan: a restart wiped every script's bar mark, and this is the cue to put it back
        if (!root._startedFired) {
            root._startedFired = true
            root.fire("started", [])
        }
    }
    property bool _startedFired: false

    BoundedProcess {
        id: _scan
        timeoutMs: 5000
        command: ["bash", "-c",
            "d=\"$1\"; shift; cd -- \"$d\" 2>/dev/null || exit 0; "
            + "for f in \"$@\"; do [ -f \"$f\" ] && [ -x \"$f\" ] "
            + "&& printf '%s\\n' \"$f\"; done; exit 0",
            "bash", root.directory].concat(root.events)
        // every write to _present rebinds all five hook targets; collect, then swap once
        stdout: SplitParser {
            onRead: line => {
                const name = line.trim()
                if (root.events.indexOf(name) < 0) return
                root._found[name] = true
            }
        }
        onTimeoutReached: console.warn(
            "silere-shell: hook scan timed out; keeping the last known set")
        onExited: code => root._acceptScanResult(code, timedOut)
    }

    Timer {
        id: _rescanTimer
        interval: root._rescanDelayMs
        onTriggered: root.rescan()
    }

    Connections {
        target: ConfigStore
        function onReadyChanged() {
            if (ConfigStore.ready) root.rescan()
        }
    }

    // an unset hook leaves its target out of the binding entirely, so a service nothing else has built is not created just to be watched
    Connections {
        target: root._present["notification"] === true ? Notifications : null
        function onNotificationShown(appName, summary, critical) {
            root.fire("notification", [appName, summary, critical ? "critical" : "normal"])
        }
    }

    // the settled crossing the critical alert uses: raw critical flips again on a wobbling reading or a UPower restart
    Connections {
        target: root._present["battery-critical"] === true ? Battery : null
        function onAlertWarningChanged() {
            if (Battery.alertWarning === "critical") root.fire("battery-critical", [Math.round(Battery.pct)])
        }
    }

    // the accent rails write per pointer frame; report the palette the drag lands on
    Timer {
        id: _themeSettle
        interval: Math.max(400, Motion.palette + 50)
        onTriggered: root.fire("theme-changed", [String(Theme.accent)])
    }

    Connections {
        target: root._present["theme-changed"] === true ? Theme : null
        function onPaletteSignatureChanged() { _themeSettle.restart() }
    }

    property int _lastUpdateCount: 0
    readonly property bool _updatesHooked: root._present["update-available"] === true
    // a hook found by a rescan starts from the count already shown, or the next drop reads as a rise
    on_UpdatesHookedChanged: if (root._updatesHooked) root._lastUpdateCount = Updates.count
    Connections {
        target: root._updatesHooked ? Updates : null
        function onCountChanged() {
            const rose = Updates.count > root._lastUpdateCount
            root._lastUpdateCount = Updates.count
            if (rose) root.fire("update-available", [Updates.count])
        }
    }

    property string _workspaceKey: ""
    readonly property bool _workspaceHooked: root._present["workspace-changed"] === true
    on_WorkspaceHookedChanged: if (root._workspaceHooked) root._workspaceKey = root._workspaceKeyOf(
        Compositor.focusedWorkspaceRef, Compositor.activeWorkspace(Compositor.focusedMonitor))
    Connections {
        target: root._workspaceHooked ? Compositor : null
        // niri's ref is an internal id; wsId is the number on screen on both backends. Read a tick later:
        // the ref can move before the monitor's active workspace does, and the hook would get the old one
        function onFocusedWorkspaceRefChanged() { Qt.callLater(root._fireWorkspaceChanged) }
        function onWorkspacesChanged() { Qt.callLater(root._fireWorkspaceChanged) }
    }
    // hyprland 0.57 gives every named workspace the same ref, so only the name tells two apart
    function _workspaceKeyOf(ref: int, ws): string { return ref + "\n" + (ws ? String(ws.name ?? "") : "") }
    // niri numbers a named workspace too, so there its name goes first
    function _workspaceArgument(ws): string {
        const name = ws ? String(ws.name ?? "") : ""
        return !ws ? "" : Compositor.perOutputWorkspaceIds && name.length > 0 ? name
            : ws.wsId > 0 ? String(ws.wsId) : name
    }
    function _workspaceSeen(ref: int, ws): void {
        const key = root._workspaceKeyOf(ref, ws)
        if (key === root._workspaceKey) return
        root._workspaceKey = key
        const argument = root._workspaceArgument(ws)
        if (argument.length > 0) root.fire("workspace-changed", [argument])
    }
    function _fireWorkspaceChanged(): void {
        root._workspaceSeen(Compositor.focusedWorkspaceRef, Compositor.activeWorkspace(Compositor.focusedMonitor))
    }

    // state hooks fire when a state changes after the hook was found: a rescan records what is showing and fires
    // nothing, and only the services with a hook present are read, so an unused event builds none of them
    readonly property var _stateEvents: ["dnd-changed", "idle-changed", "media-changed", "network-changed",
        "power-source-changed"]
    property var _stateSeen: ({})
    on_PresentChanged: {
        const seen = {}
        for (const event of root._stateEvents)
            if (root._present[event] === true) seen[event] = root._stateNow(event)[0]
        root._stateSeen = seen
        root._stateFound.restart()
    }
    // media, network and power report a moment after the shell starts: the first seconds after a scan are the state found
    property Timer _stateFound: Timer { interval: 3000 }
    // [key, arguments]; an empty key is a state with nothing to report, such as no battery
    function _stateNow(event: string): var {
        switch (event) {
        case "dnd-changed": {
            const dnd = Notifications.effectiveDnd ? "on" : "off"
            return [dnd, [dnd]]
        }
        case "idle-changed": {
            const idle = Idle.isIdle ? "idle" : "active"
            return [idle, [idle]]
        }
        case "media-changed": {
            const state = Media.playing ? "playing" : !Media.stopped && Media.title.length > 0 ? "paused" : "stopped"
            return [state + "\n" + Media.title + "\n" + Media.artist, [state, Media.title, Media.artist]]
        }
        case "network-changed": {
            const state = Network.connected ? "connected" : "disconnected"
            const name = Network.connected ? Network.connectionName : ""
            return [state + "\n" + name, [state, name]]
        }
        case "power-source-changed": {
            if (!Battery.available) return ["", []]
            const source = Battery.onBattery ? "battery" : "ac"
            return [source, [source, Math.round(Battery.pct)]]
        }
        }
        return ["", []]
    }
    function _stateChanged(event: string): void {
        if (root._present[event] !== true) return
        const now = root._stateNow(event)
        const was = root._stateSeen[event] ?? ""
        if (now[0].length === 0 || now[0] === was) return
        const seen = Object.assign({}, root._stateSeen)
        seen[event] = now[0]
        root._stateSeen = seen
        if (was.length === 0 || (root._stateFound.running && !/^(dnd|idle)/.test(event))) return
        root.fire(event, now[1])
    }
    function _dndChanged(): void { root._stateChanged("dnd-changed") }
    function _idleChanged(): void { root._stateChanged("idle-changed") }
    function _mediaChanged(): void { root._stateChanged("media-changed") }
    function _networkChanged(): void { root._stateChanged("network-changed") }
    function _powerChanged(): void { root._stateChanged("power-source-changed") }

    Connections {
        target: root._present["dnd-changed"] === true ? Notifications : null
        function onEffectiveDndChanged() { root._dndChanged() }
    }
    Connections {
        target: root._present["idle-changed"] === true ? Idle : null
        function onIsIdleChanged() { root._idleChanged() }
    }
    // a new track changes title and artist one after the other, and the network's devices empty for a frame on resume
    Timer {
        id: _settle
        interval: 1000
        onTriggered: { root._mediaChanged(); root._networkChanged() }
    }
    Connections {
        target: root._present["media-changed"] === true ? Media : null
        function onPlayingChanged() { _settle.restart() }
        function onStoppedChanged() { _settle.restart() }
        function onTitleChanged() { _settle.restart() }
        function onArtistChanged() { _settle.restart() }
    }
    Connections {
        target: root._present["network-changed"] === true ? Network : null
        function onConnectedChanged() { _settle.restart() }
        function onConnectionNameChanged() { _settle.restart() }
    }
    Connections {
        target: root._present["power-source-changed"] === true ? Battery : null
        function onOnBatteryChanged() { root._powerChanged() }
        function onAvailableChanged() { root._powerChanged() }
    }

    Component.onCompleted: if (ConfigStore.ready) root.rescan()

    IpcHandler {
        target: "hooks"

        function list(): string {
            if (root.directory.length === 0) return "no configuration directory"
            const out = []
            for (let i = 0; i < root.events.length; i++) {
                const e = root.events[i]
                out.push((root._present[e] === true ? "active  " : "unset   ") + e)
            }
            return root.directory + "\n" + out.join("\n")
        }

        function rescan(): string {
            root.rescan()
            return "ok"
        }
    }
}
