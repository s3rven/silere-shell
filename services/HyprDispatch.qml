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
        if (dispatcher === "movetoworkspacesilent") {
            // "3,address:0x..." moves that window, a bare workspace the focused one
            const [target, window] = String(args).split(",")
            return "hl.dsp.window.move({ workspace = " + root._value(target) + ", follow = false"
                + (window ? ", window = " + root._quote(window) : "") + " })"
        }
        const verb = ({ togglefloating: "float", pin: "pin", fullscreen: "fullscreen", closewindow: "close" })[dispatcher]
        if (verb && args) return "hl.dsp.window." + verb + "({ window = " + root._quote(args) + " })"
        if (dispatcher === "moveworkspacetomonitor")
            return "hl.dsp.workspace.move({ workspace = " + root._value(args[0]) + ", monitor = " + root._quote(args[1]) + " })"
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
        const argument = Array.isArray(args) ? args.join(" ") : String(args ?? "")
        return argument.length > 0 ? dispatcher + " " + argument : dispatcher
    }

    function dispatch(dispatcher, args): void {
        if (!SystemTools.ready || !SystemTools.hasHyprctl) return
        Quickshell.execDetached(["hyprctl", "dispatch", root._text(dispatcher, args)])
    }

    // ends the session the way Hyprland's default quit bind does: hyprshutdown lets apps close first
    function exitCommand(): var {
        return ["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && exec hyprshutdown; exec hyprctl dispatch \"$1\"",
            "sh", root._text("exit", "")]
    }

    // an app this shell starts itself leaves behind the flag that makes a qs claim silere:menu and silere:tray:
    // Hyprland crashes the second claimant, so a qs run from that app's terminal would die at start. The config path
    // silere run sets would likewise make that qs refuse a config of its own
    function bare(argv): var {
        return ["env", "-u", "SILERE_GLOBAL_SHORTCUTS", "-u", "QS_CONFIG_PATH"].concat(argv)
    }

    // hyprland runs exec through sh -c, so every word is quoted for that shell; a refused dispatch starts it here instead
    function launchCommand(argv): var {
        if (!SystemTools.ready || !SystemTools.hasHyprctl) return root.bare(argv)
        const words = argv.map(w => "'" + String(w).replace(/'/g, "'\\''") + "'")
        return ["sh", "-c", "hyprctl dispatch \"$1\" >/dev/null 2>&1 || { shift; exec env -u SILERE_GLOBAL_SHORTCUTS -u QS_CONFIG_PATH \"$@\"; }",
            "sh", root._text("exec", words.join(" "))].concat(argv)
    }

    // chain in one sh: detached hyprctl processes land out of order, and --batch mangles the quoted lua-framework calls
    function dispatchPair(d1, a1, d2, a2): void {
        if (!SystemTools.ready || !SystemTools.hasHyprctl) return
        Quickshell.execDetached(["sh", "-c",
            "hyprctl dispatch \"$1\" >/dev/null && hyprctl dispatch \"$2\"",
            "sh", root._text(d1, a1), root._text(d2, a2)])
    }
}
