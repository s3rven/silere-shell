pragma Singleton

import QtQuick
import Quickshell.Io

// what else keeps the computer awake, read once as Home opens: the windows holding an idle inhibitor (Hyprland names
// those) and the programs blocking idle or sleep through logind. Not the delays most services hold to finish up first
QtObject {
    id: root

    property var apps: []
    readonly property string text: root.apps.length === 0 ? ""
        : "Held awake by " + root.apps[0] + (root.apps.length > 1 ? " and " + (root.apps.length - 1) + " more" : "")

    function names(windows, blocks): var {
        const out = []
        const add = name => { if (name.length > 0 && out.indexOf(name) < 0) out.push(name) }
        for (const win of windows ?? []) {
            if (!win || win.inhibitingIdle !== true) continue
            const id = String(win.class || win.initialClass || "")
            add(IconResolver.namelessGame(id) ? SafeText.singleLineText(win.title, 64) : Notifications.appLabel(id))
        }
        // what, who, why, how, uid, pid
        for (const held of blocks ?? [])
            if (held && held[3] === "block" && /(^|:)(idle|sleep)(:|$)/.test(held[0])) add(Notifications.appLabel(held[1]))
        return out
    }
    function _json(text: string, fallback): var {
        try { return JSON.parse(text) } catch (error) { return fallback }
    }
    function refresh(): void { if (!root._read.running) root._read.running = true }

    readonly property BoundedProcess _read: BoundedProcess {
        timeoutMs: 3000
        command: ["sh", "-c", '[ -z "$HYPRLAND_INSTANCE_SIGNATURE" ] || hyprctl -j clients; printf "\\036"; '
            + "busctl --system --json=short call org.freedesktop.login1 /org/freedesktop/login1 "
            + "org.freedesktop.login1.Manager ListInhibitors"]
        stdout: StdioCollector { id: _out }
        onExited: {
            const [windows, blocks] = _out.text.split("\x1e")
            root.apps = root.names(root._json(windows, []), root._json(blocks, {}).data?.[0])
        }
    }
    readonly property Connections _menu: Connections {
        target: MenuState
        function onHomeActiveChanged() { if (MenuState.homeActive) root.refresh() }
    }
    Component.onCompleted: root.refresh()
}
