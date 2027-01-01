pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "KeybindList.js" as KeybindList

// the compositor's own shortcuts, for the Keybinds page and the search: read from Hyprland when either asks. Nothing polls
Singleton {
    id: root

    property var rows: []
    property bool loaded: false
    property string failure: ""
    // the words a search found shortcuts by, for the page to filter by once it shows
    property string wanted: ""

    // the config was saved since the last reading, or there was none
    property bool _stale: true
    // a save while a read runs reads again once it ends; that read may have started before the change
    property bool _readAgain: false
    function load(): void {
        if (!Compositor.caps.readsBinds) return
        if (_read.running) {
            root._readAgain = true
            return
        }
        root._stale = false
        _read.running = true
    }
    // the search asks with each letter: one good reading does until the config is saved
    function loadOnce(): void {
        if ((root._stale || root.failure.length > 0) && !_read.running) root.load()
    }
    function search(query: string): var { return KeybindList.search(root.rows, query) }

    Connections {
        target: Compositor
        // the page reads again by itself, the search with its next letter
        function onConfigReloaded() { root._stale = true }
    }
    BoundedProcess {
        id: _read
        timeoutMs: 5000
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector { id: _out }
        onExited: code => {
            const parsed = _read.completedSuccessfully(code) ? KeybindList.parse(_out.text, 500) : null
            root.failure = parsed ? "" : "Could not read Hyprland's keybinds"
            if (parsed) root.rows = parsed
            root.loaded = true
            if (root._readAgain) {
                root._readAgain = false
                Qt.callLater(root.load)
            }
        }
    }
}
