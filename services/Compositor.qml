pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property int maxWindowIdentityChars: 512
    readonly property int maxWindowTitleChars: 2048

    // a terminal's spinner glyph changes its title every frame without changing what it says
    function windowTitle(value): string {
        return SafeText.singleLineText(value, root.maxWindowTitleChars)
            .replace(/^[⠀-⣿◐-◓◴-◷✢-✽] +/, "")
    }

    readonly property string backend: {
        // the ones that can run nested first: Umbriel and niri in another compositor's window keep its name too
        if (String(Quickshell.env("UMBRIEL_SOCKET") || "").length > 0) return "umbriel"
        if (String(Quickshell.env("NIRI_SOCKET") || "").length > 0) return "niri"
        if (String(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "").length > 0) return "hyprland"
        // any other compositor through the standard protocols; off Wayland (the offscreen probes) Quickshell aborts on them
        return Qt.platform.pluginName === "wayland" ? "wayland" : "none"
    }
    readonly property var _be: _backend.item

    // what a backend offers past the contract, a key it leaves out reading false: hyprTools (hyprsunset's protocol,
    // hyprlock native), readsBinds (else bindsHint says where), screenshotEvents (it reports its own), unconfirmedLock
    // (its lockers never tell logind), bindSyntax (the language Keybinds writes Silere's lines in where it cannot read binds), perWindowKeyboardLayout, windowCapture
    // (workspaceWindows and expectCapture: the windows of a hidden workspace can be drawn), and windowMove, windowFloat
    // and windowPin (what windowAction can do past fullscreen and close)
    // every key starts false here, so a raw read is a bool even on a backend (or a probe) that never names it
    readonly property var caps: Object.assign({ hasSpecialWorkspaces: false, perOutputWorkspaceIds: false,
        overviewIsLive: false, hyprTools: false, readsBinds: false, bindsHint: "", screenshotEvents: false,
        unconfirmedLock: false, bindSyntax: "", perWindowKeyboardLayout: false,
        windowCapture: false, windowMove: false, windowFloat: false, windowPin: false }, _be && _be.caps ? _be.caps : {})
    readonly property bool hasSpecialWorkspaces: !!caps.hasSpecialWorkspaces
    readonly property bool perOutputWorkspaceIds: !!caps.perOutputWorkspaceIds
    readonly property bool overviewIsLive: !!caps.overviewIsLive

    readonly property var workspaces:         _be ? _be.workspaces : []
    readonly property var toplevels:          _be ? _be.toplevels : []
    // off the live title path: an animated title would wake every bar per frame
    readonly property var workspaceToplevels: _be ? _be.workspaceToplevels : []
    readonly property var activeToplevel:     _be ? _be.activeToplevel : null
    readonly property var urgentRefs:         _be && _be.urgentRefs ? _be.urgentRefs : []
    readonly property string focusedMonitor:  _be ? _be.focusedMonitor : ""
    readonly property int focusedWorkspaceRef: _be ? _be.focusedWorkspaceRef : -1
    readonly property bool overviewActive:    _be ? _be.overviewActive : false
    readonly property bool eventsLost:        !!(_be && _be.eventsLost)
    readonly property Component popupGrab:    _be ? _be.popupGrab : null
    readonly property var specialOutputs:     _be ? _be.specialOutputs : []
    // output name -> EDID serial, where the compositor knows one Quickshell does not
    readonly property var monitorSerials:     _be && _be.monitorSerials ? _be.monitorSerials : ({})
    // workspace id -> the output a compositor rule gives it before it exists
    readonly property var workspaceHomes:     _be && _be.workspaceHomes ? _be.workspaceHomes : ({})
    readonly property string keyboardLayout: _be && _be.keyboardLayout !== undefined ? _be.keyboardLayout : ""
    readonly property int keyboardLayoutCount: _be && _be.keyboardLayoutCount !== undefined ? _be.keyboardLayoutCount : 0
    // the configured layouts in order, each a description or a layout(variant) code
    readonly property var keyboardLayouts: _be && _be.keyboardLayouts !== undefined ? _be.keyboardLayouts : []
    readonly property bool sharingSupported: !!(_be && _be.sharingSupported)
    // the keymap a Hyprland submap has switched to ("resize"), empty in the normal one; niri has none
    readonly property string submap: _be && _be.submap !== undefined ? _be.submap : ""
    function leaveSubmap(): void {
        if (Quickshell.env("SILERE_SANDBOX") !== "1" && root._be && root._be.leaveSubmap)
            root._be.leaveSubmap()
    }
    function cycleKeyboardLayout(): void {
        if (Quickshell.env("SILERE_SANDBOX") !== "1" && root._be && root._be.cycleKeyboardLayout)
            root._be.cycleKeyboardLayout()
    }
    function selectKeyboardLayout(index: int): void {
        if (Quickshell.env("SILERE_SANDBOX") !== "1" && root._be && root._be.selectKeyboardLayout
                && index >= 0 && index < root.keyboardLayoutCount)
            root._be.selectKeyboardLayout(index)
    }
    readonly property bool activeFullscreen: !!(_be && _be.activeFullscreen)
    // the compositor's own exit ends the session the way its quit keybind would; empty where it has none
    readonly property var exitCommand: _be ? _be.exitCommand : []

    // why a translucent surface would show no blur, empty when nothing is known to stop it; niri has no check
    readonly property string blurBlocker: _be && _be.blurBlocker !== undefined ? _be.blurBlocker : ""
    function checkBlur(): void {
        if (root._be && root._be.checkBlur) root._be.checkBlur()
    }

    signal workspaceActivated(string output)
    signal overviewRaw(bool open)
    signal screenshotTaken(string path)
    signal configReloaded()
    // this shell answers Hyprland's silere:menu and the other silere: shortcuts, so a bind can reach it without a process
    readonly property bool globalShortcuts: !!(_be && _be.globalShortcuts)

    // hyprland fires a start per shared frame (20 ms apart at most, measured) but also a 250 ms start/stop burst per screenshot
    readonly property int castArmMs: 1500
    readonly property int castReleaseMs: 2000
    readonly property int castForgetMs: 600
    function castStep(state, kind: string, nowMs: real): var {
        let casts = state.casts, since = state.since, last = state.last, sharing = state.sharing
        if (kind === "start") {
            // judged here, not on the next tick: screenshots a second apart must not chain into one long capture
            if (since === 0 || (casts === 0 && !sharing && nowMs - last >= root.castForgetMs)) since = nowMs
            casts++
            last = nowMs
        } else if (kind === "stop") {
            casts = Math.max(0, casts - 1)
            last = nowMs
        }
        if (casts > 0) {
            if (nowMs - since >= root.castArmMs) sharing = true
        } else if (nowMs - last >= (sharing ? root.castReleaseMs : root.castForgetMs)) {
            sharing = false
            since = 0
        }
        return { casts: casts, since: since, last: last, sharing: sharing }
    }

    property bool screenSharing: false
    // mutated in place: frames arrive at the display rate
    readonly property var _castBox: ({ state: { casts: 0, since: 0, last: 0, sharing: false } })
    property bool _castWatched: false
    function _castApply(kind: string): void {
        const next = root.castStep(root._castBox.state, kind, Date.now())
        root._castBox.state = next
        root.screenSharing = next.sharing
        root._castWatched = next.since > 0 || next.sharing
    }
    Timer {
        interval: 500
        repeat: true
        running: root._castWatched
        onTriggered: root._castApply("tick")
    }

    function monitorName(screen): string {
        if (!screen || !root._be) return ""
        return root._be.monitorName(screen)
    }
    // the compositor's scale for the monitor, 0 when it has not said
    function monitorScale(screen): real {
        if (!screen || !root._be || typeof root._be.monitorScale !== "function") return 0
        return root._be.monitorScale(screen)
    }

    function activeWorkspace(output): var {
        const ws = root.workspaces
        for (let i = 0; i < ws.length; i++)
            if (ws[i].output === output && ws[i].active) return ws[i]
        return null
    }

    function activeWorkspaceId(output): int {
        const ws = root.activeWorkspace(output)
        return ws ? ws.wsId : -1
    }

    function focusWorkspace(wsId, output): void {
        if (wsId === undefined || wsId === null || wsId < 0 || !root._be) return
        root._be.focusWorkspace(wsId, output || "")
    }

    function moveActiveToWorkspace(wsId, output): void {
        if (wsId === undefined || wsId === null || wsId < 1 || !root._be) return
        root._be.moveActiveToWorkspace(wsId, output || "")
    }

    function hideSpecial(output): void {
        if (root._be) root._be.hideSpecial(output || "")
    }

    function focusToplevel(c): void {
        if (!c || !root._be) return
        root._be.focusToplevel(c)
    }

    // { floating, pinned } as last read; refreshToplevels reads them again
    function windowState(w): var { return w && root._be ? root._be.windowState(w) : {} }
    // move (to wsId), float, pin, fullscreen or close, on that window even once another has the focus
    function windowAction(w, action: string, wsId = 0): void {
        if (w && root._be) root._be.windowAction(w, action, wsId)
    }

    // the compositor stops a capture to ask first (Hyprland's enforce_permissions), so nothing captures on a hover
    readonly property bool capturePrompts: !!(_be && _be.capturePrompts)
    // back to front and placed, where caps.windowCapture says they can be drawn; elsewhere the last used comes first
    function workspaceWindows(wsId: int, output: string): var {
        if (root.caps.windowCapture) return root._be.workspaceWindows(wsId)
        return root.toplevels.filter(w => w.wsId === wsId && w.output === output).sort((a, b) => a.focusRank - b.focusRank)
    }

    // said before each such capture, so it never counts as someone sharing the screen
    function expectCapture(): void { if (root.caps.windowCapture) root._be.expectCapture() }

    function refreshToplevels(): void {
        if (root._be) root._be.refreshToplevels()
    }
    // the rows' titles are held back while nothing draws them; whoever matches on one takes them current first
    function syncTitles(): void {
        if (root._be) root._be.syncTitles()
    }

    // apps start in the session, not in this service: a shell restart or crash would close them, the lock screen included
    function launch(argv): void {
        if (!argv || argv.length === 0) return
        const words = []
        for (let i = 0; i < argv.length; i++) words.push(String(argv[i]))
        if (root._be) root._be.launch(words)
        else Quickshell.execDetached(words)
    }

    // the adapter is built with the facade, not on first read: its event socket and
    // rawEvent subscription have to be live before anything asks for a workspace
    Loader {
        id: _backend
        source: ({ niri: "CompositorNiri.qml", hyprland: "CompositorHyprland.qml",
            umbriel: "CompositorUmbriel.qml", wayland: "CompositorWayland.qml" })[root.backend] ?? ""
    }

    Connections {
        target: root._be
        ignoreUnknownSignals: true
        function onWorkspaceActivated(output) { root.workspaceActivated(output) }
        function onOverviewRaw(open) { root.overviewRaw(open) }
        function onScreencast(started) { root._castApply(started ? "start" : "stop") }
        function onSharingState(active) { root.screenSharing = active }
        function onScreenshotTaken(path) { root.screenshotTaken(path) }
        function onConfigReloaded() { root.configReloaded() }
    }
}
