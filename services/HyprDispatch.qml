pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // set by CompositorHyprland from hyprland's own answer, so a leftover hyprland.lua can't mislead it
    property bool useLua: false

    function _quote(value): string {
        return "\"" + String(value).replace(/\\/g, "\\\\").replace(/"/g, "\\\"").replace(/\n/g, "\\n").replace(/\r/g, "\\r") + "\""
    }

    function _value(value): string {
        const text = String(value)
        return /^-?\d+$/.test(text) ? text : root._quote(text)
    }

    function _luaCall(dispatcher, args): string {
        if (dispatcher === "focusmonitor")
            return "hl.dsp.focus({ monitor = " + root._quote(args) + " })"
        if (dispatcher === "workspace")
            return "hl.dsp.focus({ workspace = " + root._value(args) + " })"
        if (dispatcher === "movetoworkspacesilent")
            return "hl.dsp.window.move({ workspace = " + root._value(args) + ", follow = false })"
        if (dispatcher === "focuswindow")
            return "hl.dsp.focus({ window = " + root._quote(args) + " })"
        if (dispatcher === "submap")
            return "hl.dsp.submap(" + root._quote(args) + ")"
        if (dispatcher === "togglespecialworkspace")
            return "hl.dsp.workspace.toggle_special(" + root._quote(args) + ")"
        if (dispatcher === "exit")
            return "hl.dsp.exit()"
        if (dispatcher === "exec")
            return "hl.dsp.exec_cmd(" + root._quote(args) + ")"
        return ""
    }

    function _text(dispatcher, args): string {
        if (root.useLua) {
            const call = root._luaCall(dispatcher, args)
            if (call.length > 0) return call
        }
        return (args !== undefined && args !== null && String(args).length > 0)
            ? dispatcher + " " + String(args) : dispatcher
    }

    function dispatch(dispatcher, args): void {
        if (!SystemTools.ready || !SystemTools.hasHyprctl) return
        if (root.useLua && (dispatcher === "focusmonitor" || dispatcher === "workspace"
            || dispatcher === "movetoworkspacesilent" || dispatcher === "focuswindow" || dispatcher === "submap"
            || dispatcher === "togglespecialworkspace")) {
            const call = root._luaCall(dispatcher, args)
            if (call.length === 0) return
            Quickshell.execDetached(["hyprctl", "dispatch", call])
            return
        }
        const cmd = ["hyprctl", "dispatch", dispatcher]
        if (args !== undefined && args !== null && String(args).length > 0)
            cmd.push(String(args))
        Quickshell.execDetached(cmd)
    }

    // ends the session the way Hyprland's default quit bind does: hyprshutdown lets apps close first
    function exitCommand(): var {
        return ["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && exec hyprshutdown; exec hyprctl dispatch \"$1\"",
            "sh", root._text("exit", "")]
    }

    // an app this shell starts itself leaves behind the flag that makes a qs claim silere:menu and silere:tray:
    // Hyprland crashes the second claimant, so a qs run from that app's terminal would die at start
    function bare(argv): var {
        return ["env", "-u", "SILERE_GLOBAL_SHORTCUTS"].concat(argv)
    }

    // hyprland runs exec through sh -c, so every word is quoted for that shell; a refused dispatch starts it here instead
    function launchCommand(argv): var {
        if (!SystemTools.ready || !SystemTools.hasHyprctl) return root.bare(argv)
        const words = argv.map(w => "'" + String(w).replace(/'/g, "'\\''") + "'")
        return ["sh", "-c", "hyprctl dispatch \"$1\" >/dev/null 2>&1 || { shift; exec env -u SILERE_GLOBAL_SHORTCUTS \"$@\"; }",
            "sh", root._text("exec", words.join(" "))].concat(argv)
    }

    function launch(argv): void {
        Quickshell.execDetached(root.launchCommand(argv))
    }

    // chain in one sh: detached hyprctl processes land out of order, and --batch mangles the quoted lua-framework calls
    function dispatchPair(d1, a1, d2, a2): void {
        if (!SystemTools.ready || !SystemTools.hasHyprctl) return
        Quickshell.execDetached(["sh", "-c",
            "hyprctl dispatch \"$1\" >/dev/null && hyprctl dispatch \"$2\"",
            "sh", root._text(d1, a1), root._text(d2, a2)])
    }
}
