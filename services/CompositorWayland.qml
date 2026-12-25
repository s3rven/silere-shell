pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.WindowManager
import "WaylandWorkspaces.js" as WaylandWorkspaces

// any other compositor, through the standard protocols: workspaces from ext-workspace, windows from foreign-toplevel.
// Neither says which workspace holds a window, so workspaces show no apps and no window can be sent to one; a
// compositor without ext-workspace shows no workspaces at all
QtObject {
    id: root

    signal workspaceActivated(string output)
    signal overviewRaw(bool open)

    // swaylock never sets logind's LockedHint, so Lock & sleep could only cancel the sleep
    readonly property var caps: ({ perOutputWorkspaceIds: true, unconfirmedLock: true })
    // no compositor IPC to spawn through; the installer starts the shell from the compositor's exec, in the session
    function launch(argv): void { Quickshell.execDetached(argv) }
    readonly property var exitCommand: []
    readonly property bool overviewActive: false
    readonly property Component popupGrab: null
    readonly property var specialOutputs: []
    readonly property var workspaceToplevels: []
    function hideSpecial(output): void {}
    function moveActiveToWorkspace(wsId, output): void {}
    function windowState(w): var { return {} }
    function refreshToplevels(): void {}
    function syncTitles(): void {}

    function monitorName(screen): string {
        return screen.name
    }

    // ref is the place in the compositor's list, which the actions below look up again
    readonly property var workspaces: {
        const sets = WindowManager.windowsets
        const rows = []
        for (let i = 0; i < sets.length; i++) {
            const set = sets[i]
            if (!set || !set.shouldDisplay) continue
            const at = set.coordinates
            rows.push({ ref: i + 1, name: SafeText.singleLineText(set.name, 64), order: at.length > 0 ? at[0] : WaylandWorkspaces.place(set.name, i),
                active: set.active, urgent: set.urgent,
                outputs: set.projection ? set.projection.screens.map(screen => screen.name) : [] })
        }
        return WaylandWorkspaces.numbered(rows, Quickshell.screens.map(screen => screen.name))
    }

    function _window(t, ref: int): var {
        const app = SafeText.singleLineText(t.appId, Compositor.maxWindowIdentityChars)
        const screens = t.screens
        return {
            appId: app, cls: app, initialClass: app, pid: -1, ref: ref,
            // read when asked: a title that changes every frame then wakes only what shows it, not this list
            get title() { return Compositor.windowTitle(t.title) },
            wsRef: -1, wsId: 0, output: screens.length > 0 ? screens[0].name : "",
            focused: t.activated, fullscreen: t.fullscreen, focusRank: t.activated ? 0 : ref
        }
    }

    readonly property var toplevels: {
        const list = ToplevelManager.toplevels.values
        const out = []
        for (let i = 0; i < list.length; i++) if (list[i]) out.push(root._window(list[i], i + 1))
        return out
    }
    readonly property var activeToplevel: root.toplevels.find(window => window.focused) ?? null
    readonly property bool activeFullscreen: !!(root.activeToplevel && root.activeToplevel.fullscreen)

    readonly property string focusedMonitor: {
        const active = root.activeToplevel
        if (active && active.output.length > 0) return active.output
        const screens = Quickshell.screens
        return screens.length > 0 ? screens[0].name : ""
    }
    readonly property int focusedWorkspaceRef: {
        const ws = root.workspaces.find(w => w.active && w.output === root.focusedMonitor)
        return ws ? ws.ref : -1
    }

    function focusWorkspace(wsId, output): void {
        const target = output || root.focusedMonitor
        const ws = root.workspaces.find(w => w.wsId === wsId && w.output === target)
        const set = ws ? WindowManager.windowsets[ws.ref - 1] : null
        if (set && set.canActivate) set.activate()
    }

    function _handle(c): var {
        const t = ToplevelManager.toplevels.values[c.ref - 1]
        // the list may have changed since the entry was read
        return t && SafeText.singleLineText(t.appId, Compositor.maxWindowIdentityChars) === c.appId ? t : null
    }
    function focusToplevel(c): void { root._handle(c)?.activate() }
    function windowAction(w, action: string, wsId: int): void {
        const t = root._handle(w)
        if (t && action === "fullscreen") t.fullscreen = !t.fullscreen
        else if (t && action === "close") t.close()
    }

    // popups close when their output turns to another workspace, as on Hyprland and niri
    property var _activeRefs: ({})
    readonly property string _activeKey: root.workspaces.filter(w => w.active).map(w => w.output + "=" + w.ref).join("\n")
    on_ActiveKeyChanged: {
        const next = {}
        for (const w of root.workspaces) if (w.active) next[w.output] = w.ref
        for (const output in next)
            if (output in root._activeRefs && root._activeRefs[output] !== next[output]) root.workspaceActivated(output)
        root._activeRefs = next
    }
}
