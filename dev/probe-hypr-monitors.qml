pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "services"

// Hyprland 0.57 names the workspace in focusedmon by id, and Quickshell 0.3.2 looks it up by name
// (quickshell#1427), so a monitor showing a named numbered workspace loses its active one when focus
// moves to it. A special workspace shown before the shell starts sends no event the shell can hear.
// test-compositors.sh sets up each case and writes the step's name to the phase file; every write
// prints the active workspace per output, the submap, the focused window's title and the outputs showing
// a special one, as the bar reads them; "hide-special" then closes it as the bar's click does. A "busy" step
// holds this probe's thread while a window opens, so Hyprland's openwindow and activewindowv2 reach it in one
// read, as they do a shell busy animating
ShellRoot {
    FileView {
        id: _phase
        path: Quickshell.env("SILERE_PROBE_PHASE")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const phase = _phase.text().trim()
            if (phase === "busy") for (const end = Date.now() + 1500; Date.now() < end;) {}
            if (phase === "send-to-empty") Compositor.moveActiveToWorkspace(6, "SILERE-2")
            const active = Compositor.workspaces.filter(w => w.active)
                .map(w => w.output + "=" + w.name).sort()
            const focused = Compositor.activeToplevel
            const windows = Compositor.toplevels
            const outputs = windows.map(t => t.title + "@" + t.output).sort().join("|")
            const sent = phase === "sent-to-empty" ? windows.find(t => t.title === "silere-probe-window") : null
            console.log("PROBE-MONITORS " + phase + " " + active.join(" ") + " focus=" + Compositor.focusedMonitor
                + " submap=" + Compositor.submap
                + " outputs=" + outputs
                + " window=" + (focused ? focused.title : "")
                + " special=" + Compositor.specialOutputs.slice().sort().join(",")
                + (sent ? " target=" + sent.wsRef : ""))
            // the ringed workspace cell's click, after the line above has shown it open
            if (phase === "hide-special") Compositor.hideSpecial(Compositor.specialOutputs[0] ?? "")
        }
    }
}
