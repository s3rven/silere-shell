pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "WaylandWorkspaces.js" as WaylandWorkspaces

// each list arrives whole whenever it changes, so the newest snapshot is the state and nothing is merged here.
// Written against 1.1.0; its docs follow the development branch, which has commands 1.1.0 refuses
QtObject {
    id: root

    signal workspaceActivated(string output)
    signal overviewRaw(bool open)

    readonly property var caps: ({ perOutputWorkspaceIds: true, unconfirmedLock: true, overviewIsLive: true, windowMove: true,
        windowFloat: true, windowPin: true, perWindowKeyboardLayout: true, bindSyntax: "toml",
        bindsHint: "Umbriel lists its own: run umbriel msg cheatsheet-toggle." })
    readonly property var exitCommand: ["umbriel", "msg", "session-quit", "skip-confirmation"]
    // spawn hands its words to a shell, so they go quoted, as one
    function launch(argv): void {
        const line = argv.map(word => "'" + String(word).replace(/'/g, "'\\''") + "'").join(" ")
        Quickshell.execDetached(["sh", "-c", "umbriel msg spawn \"$1\" >/dev/null 2>&1 || exec sh -c \"$1\"", "sh", line])
    }

    readonly property string socketPath: String(Quickshell.env("UMBRIEL_SOCKET") || "")

    property var _workspaces: []
    property var _windows: []
    property var _outputs: []
    property var _layouts: null
    property bool _overview: false
    readonly property CompositorTitleSync _titles: CompositorTitleSync {}

    property string submap: ""
    function leaveSubmap(): void { root._act({ action: "submap", submap: "reset" }) }

    readonly property var keyboardLayouts: Array.isArray(root._layouts?.names) ? root._layouts.names : []
    readonly property int keyboardLayoutCount: root.keyboardLayouts.length
    readonly property string keyboardLayout:
        SafeText.singleLineText(root.keyboardLayouts[root._layouts?.current_index ?? 0] || "", 128)
    function cycleKeyboardLayout(): void { root._act({ action: "keyboard-layout-next" }) }
    function selectKeyboardLayout(index: int): void { root._act({ action: "keyboard-layout-set", index: index }) }

    function monitorName(screen): string { return screen.name }
    function monitorScale(screen): real {
        return Number(root._outputs.find(o => o.name === screen?.name)?.scale ?? 0)
    }
    readonly property var monitorSerials: {
        const out = {}
        for (const o of root._outputs) {
            const serial = String(o.serial ?? "").trim()
            if (serial.length > 0) out[o.name] = serial
        }
        return out
    }

    // the socket answers one request per connection, so a second waits for the first one's answer
    function _act(action, then = null): void {
        if (root.socketPath.length === 0) return
        const request = _request.createObject(root, { path: root.socketPath,
            message: JSON.stringify(Object.assign({ cmd: "action" }, action)) })
        if (request && then) request.answered.connect(() => root._act(then))
    }
    property Component _requestSocket: Component {
        id: _request
        CompositorSocketRequest {}
    }

    function focusWorkspace(wsId, output): void {
        root._act({ action: "workspace-switch", workspace: wsId, output: output || root.focusedMonitor })
    }
    // these act on the window in front and take no other, so another is brought there first
    function _actOn(w, action): void {
        if (w.ref === root.activeToplevel?.ref) root._act(action)
        else root._act({ action: "window-focus", window: w.ref }, action)
    }
    function _moveWindow(w, wsId, output): void {
        root._actOn(w, { action: "window-move-to-workspace-silent", workspace: wsId, output: output })
    }
    function moveActiveToWorkspace(wsId, output): void {
        if (root.activeToplevel) root._moveWindow(root.activeToplevel, wsId, output || root.focusedMonitor)
    }
    function focusToplevel(c): void { root._act({ action: "window-focus", window: c.ref }) }
    function windowState(w): var {
        const at = root._windows.find(win => win.id === w.ref)
        return { floating: !!at?.floating, pinned: !!at?.pinned }
    }
    function windowAction(w, action: string, wsId: int): void {
        if (action === "move") root._moveWindow(w, wsId, w.output)
        else if (action === "float") root._act({ action: "window-toggle-floating", window: w.ref })
        else if (action === "close") root._act({ action: "window-close", window: w.ref })
        else if (action === "pin") root._actOn(w, { action: "window-toggle-pinned" })
        else if (action === "fullscreen") root._actOn(w, { action: "window-toggle-fullscreen" })
    }

    function refreshToplevels(): void { root.syncTitles() }
    function syncTitles(): void { root._titles.sync() }

    readonly property bool overviewActive: root._overview
    readonly property Component popupGrab: null
    readonly property var specialOutputs: []
    function hideSpecial(output): void {}

    // the session's own number in "ws-7", which stays with a workspace as its place changes
    function _workspaceRef(ws): int {
        const n = parseInt(String(ws?.id ?? "").slice(3), 10)
        return n > 0 ? n : -1
    }
    // a list of names or global numbers gives a monitor 5 and 6 at places 1 and 2: the label says what the keys do
    readonly property var workspaces: root._workspaces.map(ws => ({
        wsId: ws.index, name: ws.named ? SafeText.singleLineText(ws.name, 64) : "", output: ws.output,
        label: WaylandWorkspaces.label(ws.name),
        active: !!ws.active, urgent: !!ws.urgent, occupied: !!ws.occupied, ref: root._workspaceRef(ws)
    }))
    readonly property var _focusedWorkspace: root._workspaces.find(ws => ws.focused) ?? null
    readonly property string focusedMonitor: root._focusedWorkspace?.output ?? ""
    readonly property int focusedWorkspaceRef: root._workspaceRef(root._focusedWorkspace)

    // the list comes most recently focused first. A window in a scratchpad is on no workspace
    function _row(w, rank: int): var {
        const home = root._workspaces.find(ws => ws.id === w.workspace)
        return {
            appId: w.app, cls: w.app, initialClass: w.app, pid: w.pid, ref: w.id,
            wsRef: root._workspaceRef(home), wsId: home ? home.index : -1, output: w.output,
            focused: w.active, focusRank: rank
        }
    }
    readonly property var workspaceToplevels: root._windows.map((w, i) => root._row(w, i))
    readonly property var toplevels: {
        void root._titles.all
        return root._windows.map((w, i) => Object.assign(root._row(w, i), { title: w.title }))
    }
    readonly property var urgentRefs: root._windows.filter(w => w.urgent).map(w => w.id)

    // a layer surface holding the keyboard (a Silere popup, a launcher) leaves no window active: the one the focused
    // workspace remembers is still in front
    readonly property var _front: root._windows.find(w => w.active)
        ?? root._windows.find(w => w.id === root._focusedWorkspace?.focused_window) ?? null
    readonly property var activeToplevel: {
        void root._titles.front
        const w = root._front
        return w ? Object.assign(root._row(w, 0), { title: w.title, focused: true }) : null
    }
    readonly property bool activeFullscreen: !!root._front?.fullscreen

    function _windowRow(w): var {
        return {
            id: w.id, app: SafeText.singleLineText(w.app_id, Compositor.maxWindowIdentityChars),
            title: Compositor.windowTitle(w.title), pid: Number(w.pid ?? -1), workspace: w.workspace ?? "",
            output: w.output ?? "", active: !!w.active, floating: !!w.floating, pinned: !!w.pinned,
            fullscreen: !!w.fullscreen, urgent: !!w.urgent
        }
    }
    // every title change, and each step of a dragged window, comes as the whole list: one that differs in titles alone
    // is edited in place, and one that differs in nothing kept here is dropped
    function _applyWindows(incoming): void {
        const next = incoming.map(root._windowRow)
        const was = root._windows
        const bare = w => JSON.stringify(Object.assign({}, w, { title: "" }))
        if (next.length !== was.length || next.some((w, i) => bare(w) !== bare(was[i]))) {
            root._windows = next
            return
        }
        for (let i = 0; i < next.length; i++) {
            if (was[i].title === next[i].title) continue
            was[i].title = next[i].title
            root._titles.arm(was[i].id === root._front?.id)
        }
    }

    function _applyWorkspaces(incoming): void {
        const was = root._workspaces
        // one waiting for its monitor to come back is on none
        root._workspaces = incoming.filter(ws => typeof ws.output === "string")
        for (const ws of root._workspaces) {
            if (!ws.active) continue
            const before = was.find(w => w.active && w.output === ws.output)
            if (before && before.id !== ws.id) root.workspaceActivated(ws.output)
        }
    }

    function _onLine(text: string): void {
        let ev
        try { ev = JSON.parse(text) } catch (e) { return }
        const data = ev?.data
        const list = Array.isArray(data) ? data.filter(item => item && typeof item === "object") : []
        switch (ev?.event) {
        case "windows": root._applyWindows(list); break
        case "workspaces": root._applyWorkspaces(list); break
        case "outputs": root._outputs = list; break
        case "submap": root.submap = SafeText.singleLineText(data ?? "", 64); break
        case "keyboard_layout": root._layouts = data; break
        // its Alt+Tab switcher reports itself as an overview too, and the bar stays through that
        case "overview": root._overview = !!data?.open && data.mode !== "switcher"; break
        }
    }

    property Socket _eventSocket: CompositorEventSocket {
        path: root.socketPath
        greeting: JSON.stringify({ cmd: "subscribe",
            events: ["outputs", "workspaces", "windows", "overview", "submap", "keyboard_layout"] })
        onLine: text => root._onLine(text)
        onDropped: {
            root._titles.stop()
            root._overview = false
            root._windows = []
            root._workspaces = []
            root._layouts = null
            root.submap = ""
        }
    }
}
