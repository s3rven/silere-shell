pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "DefaultApps.js" as Mime

// which app opens a link or a file: read when its page opens, written to mimeapps.list by xdg-mime on a pick
Singleton {
    id: root

    readonly property bool available: SystemTools.hasXdgOpen
    readonly property var kinds: Mime.kinds
    property var _apps: ({})
    property var _current: ({})
    // the pick being written, and the kind whose last one did not take
    property var _pick: null
    property string failedKind: ""

    function currentOf(kind): string { return root._pick?.kind === kind.id ? root._pick.app : root._current[kind.probe] ?? "" }

    property int _entriesRevision: 0
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root._entriesRevision++ }
    }
    // the apps that say they open this kind; a hidden one (a terminal's link handler) only while it is the one in use
    function choicesFor(kind): var {
        void root._entriesRevision
        const now = root.currentOf(kind)
        const ids = root._apps[kind.probe] ?? []
        return (now.length === 0 || ids.indexOf(now) >= 0 ? ids : [now].concat(ids)).map(id => {
            const entry = DesktopEntries.byId(id.replace(/\.desktop$/, ""))
            return { value: id, hidden: entry?.noDisplay ?? true,
                label: SafeText.singleLineText(entry?.name ?? "", 64) || id.replace(/\.desktop$/, "") }
        }).filter(app => !app.hidden || app.value === now).sort((a, b) => a.label.localeCompare(b.label))
    }

    function refresh(): void {
        if (root.available && !_write.running) _read.running = true
    }

    function choose(kind, app: string): void {
        if (root._pick || _read.running || app === root.currentOf(kind)) return
        const types = Mime.typesFor(kind, app, root._apps)
        if (types.length === 0) return
        root.failedKind = ""
        root._pick = { kind: kind.id, app: app }
        _write.exec(["xdg-mime", "default", app].concat(types))
    }

    BoundedProcess {
        id: _read
        timeoutMs: 5000
        command: ["sh", "-c", 'IFS=:; for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; '
            + 'do cat "$dir/applications/mimeinfo.cache" 2>/dev/null; done; '
            + 'for type; do echo "@$type $(xdg-mime query default "$type" 2>/dev/null)" & done; wait', "sh"]
            .concat(Mime.kinds.map(kind => kind.probe))
        stdout: StdioCollector { id: _out }
        onExited: code => {
            const pick = root._pick
            root._pick = null
            if (!_read.completedSuccessfully(code)) return
            const read = Mime.parse(_out.text)
            root._apps = read.apps
            root._current = read.current
            // xdg-mime answers success for a file it could not write, so what opens the type now is the only proof
            if (pick && read.current[Mime.kind(pick.kind).probe] !== pick.app) root.failedKind = pick.kind
        }
    }

    BoundedProcess {
        id: _write
        timeoutMs: 10000
        onExited: Qt.callLater(root.refresh)
    }
}
