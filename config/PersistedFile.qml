pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../services"

// the write ladder every config file shares: coalesce a burst into one write, wait for the
// config dir, back off on failure, and never write over a file we could not read
Scope {
    id: root

    property string path
    property bool watchChanges: false
    property int debounceMs: 400
    property int maxRetries: 3

    // owners clear this on a bad read: a file we could not parse may still hold data this session never saw
    property bool writeAllowed: true
    // temporary prerequisites such as a migration backup may block saving even after the owner has successfully parsed the file
    property bool writePaused: false
    property int failureCount: 0
    property string lastSavedText: ""
    property string _requestedText: ""
    property bool _pendingForDir: false
    // a watched file changed under us: the owner has not seen it yet, so a write now would overwrite it
    property bool _reloading: false

    // owner-supplied, returns the text to persist
    property var serialize: null

    readonly property bool pending: root._pendingForDir || _debounce.running || _retry.running

    signal loaded(string raw)
    signal loadFailed(var error)
    signal saved()
    signal saveFailed(var error)

    property real _burstStart: 0
    // a steady stream of changes (history during a notification flood) still reaches the disk: a burst waits 2 s at most
    function queue(): void {
        ConfigStore.ensureDirectory()
        if (!_debounce.running) root._burstStart = Date.now()
        if (Date.now() - root._burstStart < 2000) _debounce.restart()
    }

    // reads the file now, for an owner whose first caller cannot wait for it
    function load(): void { _file.waitForJob() }

    function stop(): void {
        _debounce.stop()
        _retry.stop()
        root._pendingForDir = false
    }

    function flush(force: bool): bool {
        if (!root.writeAllowed || root.writePaused || !root.serialize) return false
        // a forced save may skip the directory wait, never an unread external edit
        if (root._reloading) {
            if (!force) _debounce.restart()
            return false
        }
        if (!force && !ConfigStore.ready) {
            root._pendingForDir = true
            ConfigStore.ensureDirectory()
            return false
        }
        const text = root.serialize()
        if (typeof text !== "string") return false
        root._pendingForDir = false
        if (text === root.lastSavedText) return true
        root._requestedText = text
        // with blockWrites, FileView reports the result before setText returns
        // alternate trailing whitespace: FileView coalesces identical setText() calls, so an exact retry never reaches the disk
        _file.setText(text + (root.failureCount % 2 === 0 ? "\n" : "\n\n"))
        return root.lastSavedText === text
    }

    Timer { id: _debounce; interval: root.debounceMs; onTriggered: root.flush(false) }
    Timer {
        id: _retry
        interval: Math.min(8000, 1000 * Math.pow(2, Math.max(0, root.failureCount - 1)))
        onTriggered: root.flush(false)
    }

    Connections {
        target: ConfigStore
        function onReadyChanged() {
            if (ConfigStore.ready && root._pendingForDir) {
                root._pendingForDir = false
                root.flush(false)
            }
        }
    }

    FileView {
        id: _file
        path: root.path
        watchChanges: root.watchChanges
        atomicWrites: true
        blockWrites:  true
        printErrors:  false
        onLoaded: {
            root._reloading = false
            root.loaded(_file.text() || "")
        }
        onFileChanged: {
            root._reloading = true
            reload()
        }
        onLoadFailed: error => {
            root._reloading = false
            // a deleted file no longer contains the last saved text, even when the next save has identical contents
            root.lastSavedText = ""
            root.loadFailed(error)
        }
        onSaved: {
            root.lastSavedText = root._requestedText
            root.failureCount = 0
            _retry.stop()
            ConfigStore.hardenFile(root.path)
            root.saved()
        }
        onSaveFailed: error => {
            // clear the candidate on failure, or the same text stays mistaken for an already-persisted value forever
            root.lastSavedText = ""
            root.failureCount++
            if (root.failureCount === 1) ConfigStore.ensureDirectory(true)
            if (root.failureCount <= root.maxRetries) _retry.restart()
            root.saveFailed(error)
        }
    }
}
