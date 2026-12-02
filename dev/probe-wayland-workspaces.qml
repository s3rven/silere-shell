pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "services"

// the standard-protocol backend through the facade, over a Hyprland whose socket this process is not told:
// workspaces from ext-workspace, the window in front from foreign-toplevel, and a workspace switch
ShellRoot {
    id: root

    property int _step: 0
    property string _switched: ""
    property string _seen: ""

    FloatingWindow {
        id: window
        title: "Silere wayland probe"
        implicitWidth: 200
        implicitHeight: 120
    }

    Connections {
        target: Compositor
        function onWorkspaceActivated(output) { root._switched = output }
    }

    function _fail(why: string): void {
        console.error("PROBE-WAYLAND " + why)
        Quickshell.exit(1)
    }

    Timer {
        interval: 50
        repeat: true
        running: root._step < 2
        onTriggered: {
            if (Compositor.backend !== "wayland") return root._fail("loaded the " + Compositor.backend + " backend")
            const output = Compositor.focusedMonitor
            const here = Compositor.workspaces.find(w => w.active && w.output === output)
            const front = Compositor.activeToplevel
            // what it waits on, once per change, so a run that times out says where it stood
            const seen = "step " + root._step + " output=" + output + " active=" + (here ? here.wsId : "none")
                + " front=" + (front ? front.title : "none") + " workspaces="
                + Compositor.workspaces.map(w => w.output + ":" + w.wsId + (w.active ? "*" : "") + (w.urgent ? "!" : "")).join(",")
                + " windows=" + Compositor.toplevels.map(t => t.title + (t.focused ? "*" : "")).join(",")
            if (seen !== root._seen) console.log("PROBE-WAYLAND " + (root._seen = seen))
            switch (root._step) {
            case 0:
                // this probe's window is in front, on the first of two workspaces
                if (!here || here.wsId !== 1 || front?.title !== window.title) return
                if (Compositor.focusedWorkspaceRef !== here.ref) return root._fail("focusedWorkspaceRef is not the active workspace")
                if (!Compositor.workspaces.some(w => w.wsId === 2 && w.output === output)) return root._fail("no second workspace")
                Compositor.focusWorkspace(2, output)
                root._step = 1
                break
            case 1:
                // raising a window is not checked: in this headless run its activation changes neither focus nor
                // urgency, so the step would test the rig rather than Silere
                if (!here || here.wsId !== 2 || root._switched !== output) return
                console.log("PROBE-WAYLAND passed")
                root._step = 2
            }
        }
    }
}
