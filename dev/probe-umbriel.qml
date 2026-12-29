pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "services"

// the Umbriel backend's actions against the compositor itself; dev/test-compositors.sh umbriel starts both
ShellRoot {
    id: root

    property int _step: 0
    readonly property string _mark: Quickshell.env("XDG_RUNTIME_DIR") + "/it's launched"

    FloatingWindow {
        id: one
        title: "probe one"
        implicitWidth: 200
        implicitHeight: 120
    }
    FloatingWindow {
        title: "probe two"
        visible: root._step > 0
        implicitWidth: 200
        implicitHeight: 120
    }

    function _msg(words): void { Quickshell.execDetached(["umbriel", "msg"].concat(words)) }
    function _named(title: string): var { return Compositor.toplevels.find(w => w.title === title) ?? null }

    Process {
        id: launched
        command: ["test", "-e", root._mark]
        onExited: code => {
            if (code === 0) console.log("PROBE-UMBRIEL passed")
            else _again.start()
        }
    }
    Timer { id: _again; interval: 100; onTriggered: launched.running = true }

    // each step waits for what the one before it asked for, so a step that never comes names itself in the log
    on_StepChanged: console.log("PROBE-UMBRIEL step", root._step)
    Timer {
        interval: 50
        repeat: true
        running: root._step < 12
        onTriggered: {
            Compositor.syncTitles()
            const front = Compositor.activeToplevel
            const a = root._named("probe one"), b = root._named("probe two")
            const state = w => Compositor.windowState(w)
            switch (root._step) {
            case 0:
                if (front?.title !== "probe one" || front.wsId !== 1 || Compositor.focusedWorkspaceRef !== front.wsRef
                    || !Compositor.workspaces.some(ws => ws.wsId === 1 && ws.occupied && ws.active)) return
                break
            case 1:
                if (front?.title !== "probe two" || !a || !(b.focusRank < a.focusRank)) return
                if (Compositor.workspaceWindows(1, front.output).map(w => w.title).join() !== "probe two,probe one"
                    || Compositor.workspaceWindows(2, front.output).length > 0) return
                Compositor.moveActiveToWorkspace(2, front.output)
                break
            case 2:
                if (b?.wsId !== 2 || front?.title !== "probe one" || Compositor.activeWorkspaceId(front.output) !== 1) return
                Compositor.focusWorkspace(2, front.output)
                break
            case 3:
                if (front?.title !== "probe two") return
                Compositor.windowAction(a, "float")
                break
            case 4:
                if (!state(a).floating || front?.title !== "probe two") return
                // in front is the other window: this one is brought there, then pinned
                Compositor.windowAction(a, "pin")
                break
            case 5:
                if (!state(a).pinned) return
                Compositor.windowAction(a, "pin")
                break
            case 6:
                if (state(a).pinned) return
                Compositor.focusToplevel(b)
                break
            case 7:
                if (front?.title !== "probe two") return
                Compositor.windowAction(b, "fullscreen")
                break
            case 8:
                if (!Compositor.activeFullscreen) return
                Compositor.windowAction(b, "fullscreen")
                root._msg(["submap", "resize"])
                break
            case 9:
                if (Compositor.activeFullscreen || Compositor.submap !== "resize") return
                // the probe owns the compositor; the facade's sandbox guard protects a host one
                Compositor._be.leaveSubmap()
                root._msg(["overview-open"])
                break
            case 10:
                if (Compositor.submap !== "" || !Compositor.overviewActive) return
                root._msg(["overview-close"])
                break
            case 11:
                if (Compositor.overviewActive) return
                Compositor.launch(["touch", root._mark])
                launched.running = true
                break
            }
            root._step++
        }
    }
}
