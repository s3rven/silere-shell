pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    property bool lockStateKnown: false
    property bool locked: false
    property bool canHibernate: false
    property bool _hibernatesLater: false
    // what the lid does, where logind sleeps first and hibernates later
    readonly property var sleepCommand: root._hibernatesLater && Settings.suspendCommand[0] === "systemctl"
        ? ["systemctl", "suspend-then-hibernate"] : Settings.suspendCommand
    property bool busy: false
    property string lastError: ""
    readonly property bool _probeAvailable: SystemTools.ready && SystemTools.hasLoginctl && SystemTools.hasTimeout
    property int _generation: 0
    property int _statusGeneration: 0
    property int _waitGeneration: 0
    property bool _refreshPending: false
    // a lock nothing reports (swaylock on Sway) could only cancel the sleep
    readonly property bool canLockSleep: root.lockStateKnown && root._probeAvailable && !Compositor.caps.unconfirmedLock
        && Settings.lockCommand.length > 0 && Settings.suspendCommand.length > 0
    readonly property string readiness: root.canLockSleep
        ? "Lock & sleep waits for the session to confirm it is locked."
        : Compositor.caps.unconfirmedLock
        ? "Lock & sleep needs a compositor that confirms the lock, as Hyprland and niri do."
        : "Lock & sleep needs a locker and a login session that reports its lock state."

    function refresh(): void {
        if (!root._probeAvailable) return
        if (_status.running) { root._refreshPending = true; return }
        _refresh.restart()
    }
    Timer {
        id: _refresh
        interval: 0
        onTriggered: {
            if (!root._probeAvailable) return
            root._refreshPending = false
            root._statusGeneration = root._generation
            _status.running = true
        }
    }
    on_ProbeAvailableChanged: {
        root._generation++
        if (root._probeAvailable) root.refresh()
        else {
            _refresh.stop()
            root._refreshPending = false
            root.lockStateKnown = false
            root.locked = false
            root.canHibernate = false
            if (_status.running) _status.running = false
            if (_before.running) _before.running = false
            if (_wait.running) _wait.running = false
        }
    }
    Component.onCompleted: root.refresh()
    Connections {
        target: SystemTools
        function onScanRevisionChanged() { root.refresh() }
    }
    // `silere lock` answers before the menu has built its power list, with the session's lock state already read
    readonly property bool armed: true
    // the power list's Lock: its locker, or loginctl confirmed so that nothing answering says so
    // a keybind locks with the locker the last tool scan found; one installed since is found for the next press
    function _rescanForNextLock(): void { SystemTools.refreshIfStale(10000) }
    function ipcLock(): string {
        root._rescanForNextLock()
        const argv = Settings.lockCommand
        if (argv.length === 0 || !SystemTools.commandAvailable(argv))
            return "error: no locker; install hyprlock or swaylock, or set a lock command in Settings › System › Devices"
        MenuState.close()
        if (argv[0] !== "loginctl" || !root.lockConfirmed()) SystemAlerts.runOrNotify(argv, "Lock failed", false)
        return "ok"
    }
    function ipcLockAndSleep(): string {
        root._rescanForNextLock()
        if (root.busy) return "error: already locking"
        if (!root.canLockSleep) return "error: " + root.readiness
        if (!root.lockAndSleep()) return "error: Lock & sleep could not start"
        MenuState.close()
        return "ok"
    }
    IpcHandler {
        target: "session"
        function lock(): string { return root.ipcLock() }
        function lockAndSleep(): string { return root.ipcLockAndSleep() }
    }
    function lockAndSleep(): bool { return root._lockThen("sleep") }
    function lockAndHibernate(): bool { return root._lockThen("hibernate") }
    // plain Lock through loginctl, which exits 0 whether or not a locker answers: confirmed the same way, no sleep after
    function lockConfirmed(): bool { return root._lockThen("") }
    // what follows a confirmed lock: "sleep", "hibernate" or nothing
    property string next: "sleep"
    // a plain Lock waits on the same confirmation, but no sleep follows it
    readonly property bool sleepPending: busy && next.length > 0
    function _lockThen(next: string): bool {
        if (!root.canLockSleep || root.busy) return false
        if (Quickshell.env("SILERE_SANDBOX") === "1") return false
        root.next = next
        root.busy = true
        root.lastError = ""
        root._waitGeneration = root._generation
        _before.running = true
        return true
    }
    function _cancelSleep(message: string): void {
        root.busy = false
        if (root.next.length === 0) {
            SystemAlerts.send("Screen not locked", "Nothing answered the lock request. Install hyprlock or swaylock, "
                + "or set a lock command in Settings › System › Devices.", "critical", "dialog-warning")
            root.refresh()
            return
        }
        root.lastError = message
        // the menu closed on the press, and a lid shut on this stays awake and unlocked
        SystemAlerts.send("Sleep cancelled", message, "critical", "dialog-warning")
        root.refresh()
    }
    // read before locking: a hint a crashed locker left set would confirm the new lock before it is drawn
    BoundedProcess {
        id: _before
        timeoutMs: 4000
        command: ["bash", Quickshell.shellDir + "/scripts/session.sh", "status"]
        stdout: StdioCollector { id: _beforeOut }
        onExited: code => {
            const current = root._waitGeneration === root._generation && root.canLockSleep
            if (!current) {
                root._cancelSleep("Something changed while locking. Try Lock & sleep again.")
                return
            }
            // a cached hint may predate an unlock, so request the lock on every action
            Compositor.launch(Settings.lockCommand)
            const status = _before.completedSuccessfully(code) ? _beforeOut.text : ""
            const state = /(?:^|\n)locked=(yes|no)(?:\n|$)/.exec(status)?.[1]
            const session = /(?:^|\n)session=([a-zA-Z0-9_.-]+)(?:\n|$)/.exec(status)?.[1]
            if (state === "no" && session)
                _wait.exec(["bash", Quickshell.shellDir + "/scripts/session.sh", "wait-locked", session])
            else if (state === "yes" && root.next.length === 0) { root.busy = false; root.refresh() }
            else root._cancelSleep(state === "yes" ? "The session was already marked locked, so the new lock could not be confirmed. Sleep was cancelled."
                : "Could not confirm screen lock. Sleep was cancelled.")
        }
    }
    BoundedProcess {
        id: _status
        timeoutMs: 4000
        command: ["bash", Quickshell.shellDir + "/scripts/session.sh", "status"]
        stdout: StdioCollector { id: _statusOut }
        onExited: code => {
            const current = root._statusGeneration === root._generation && root._probeAvailable
            if (current) {
                root.lockStateKnown = _status.completedSuccessfully(code)
                    && /(^|\n)locked=(yes|no)(\n|$)/.test(_statusOut.text)
                root.locked = root.lockStateKnown && /(^|\n)locked=yes(\n|$)/.test(_statusOut.text)
                root.canHibernate = root.lockStateKnown && /(^|\n)hibernate=yes(\n|$)/.test(_statusOut.text)
                root._hibernatesLater = root.lockStateKnown && /(^|\n)sleep=suspend-then-hibernate(\n|$)/.test(_statusOut.text)
            }
            const refreshAgain = root._refreshPending || !current
            root._refreshPending = false
            if (refreshAgain) Qt.callLater(root.refresh)
        }
    }
    BoundedProcess {
        id: _wait
        timeoutMs: 15000
        onExited: code => {
            const current = root._waitGeneration === root._generation && root.canLockSleep
            if (!_wait.completedSuccessfully(code) || !current) {
                root._cancelSleep(current ? "Could not confirm screen lock. Sleep was cancelled."
                    : "Something changed while locking. Try Lock & sleep again.")
                return
            }
            root.busy = false
            if (root.next.length > 0) Audio.pauseForSleep()
            if (root.next === "sleep") SystemAlerts.runOrNotify(root.sleepCommand, "Sleep failed", true)
            else if (root.next === "hibernate") SystemAlerts.runOrNotify(Settings.hibernateCommand, "Hibernate failed", true)
            root.refresh()
        }
    }
}
