pragma Singleton

import QtQuick
import Quickshell

// password prompts (pkexec, a disk tool, a system setting), answered only where nothing else does. Polkit keeps one
// agent per session and the first to register wins, so this waits for the login's own agent to start, looks for one
// once, and stays out for the session if it finds one; a restart looks again
Singleton {
    id: root

    // the probes, `silere try` and a candidate's smoke start share the real system bus, so they never take the slot
    readonly property bool allowed: Quickshell.env("SILERE_SANDBOX") !== "1" && Quickshell.env("SILERE_SMOKE_TEST") !== "1"
    // the agent names other desktops and the Hyprland wiki start, matched in a full command line under this user
    readonly property string otherAgents: "(^|/)(polkit-(kde|gnome|mate|efl)-authentication-agent-1|hyprpolkitagent"
        + "|lxpolkit|lxqt-policykit-agent|xfce-polkit|mate-polkit|soteria|cosmic-osd)( |$)"

    property bool _agentWanted: false
    readonly property QtObject agent: _host.item
    readonly property QtObject flow: root.agent ? root.agent.flow : null
    readonly property bool open: root.flow !== null && !root.flow.isCompleted
    property ShellScreen surfaceScreen: null
    // a prompt is the one thing to answer: the menu or a dropdown would sit under it holding nothing
    onOpenChanged: if (root.open) OverlayCoordinator.closeAll()

    function decide(otherAgentFound: bool): void {
        root._agentWanted = !otherAgentFound
    }

    Timer {
        interval: 10000
        running: root.allowed
        onTriggered: _look.running = true
    }

    BoundedProcess {
        id: _look
        timeoutMs: 5000
        // exec, so the shell holding the pattern is gone before pgrep reads command lines
        command: ["sh", "-c", "exec pgrep -u \"$(id -u)\" -f \"$1\"", "sh", root.otherAgents]
        // 0: found one. Without pgrep nothing can be told, and polkit refuses a second agent anyway
        onExited: code => root.decide(code === 0 && !_look.timedOut)
    }

    // its own file: a Quickshell built without polkit fails this load alone
    LazyLoader {
        id: _host
        active: root._agentWanted
        source: Qt.resolvedUrl("PolkitAgentHost.qml")
    }
}
