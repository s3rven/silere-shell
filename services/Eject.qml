pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ejects a drive from the Disk list. It outlives the list: closing the menu must neither stop it nor lose its answer, and
// the kernel drops a mount before its last data is written, so a drive missing from the list is not yet safe to pull
Singleton {
    id: root

    // the list that shows the answer; with it closed a notification does
    property bool shown: false
    property string ejecting: ""
    property string failed: ""
    property string failure: ""
    property string notice: ""

    onShownChanged: if (root.shown && root.ejecting.length === 0) root._clear()
    function _clear(): void {
        root.failed = ""
        root.failure = ""
        root.notice = ""
    }

    // where udisks mounts what the person at the desk plugged in, and nothing else does
    function removable(mount: string): bool { return /^(\/run)?\/media\/./.test(mount) }
    function nameOf(mount: string): string {
        return SafeText.singleLineText(root.removable(mount) ? mount.slice(mount.lastIndexOf("/") + 1) : mount, 160)
    }
    function failureText(detail: string): string {
        return /busy|in use/i.test(detail) ? "In use: close what has it open" : "Could not be ejected"
    }

    // unmounting writes the last data out. 3: another part of the same drive is still mounted. A disk is switched off too,
    // but not removable media: on USB that switches off the card reader, which then takes no other card
    readonly property string _script: 'udisksctl unmount --no-user-interaction -b "$1" >/dev/null || exit 1; '
        + 'drive=$(lsblk -lnspo NAME "$1" | tail -n 1); '
        + '[ -z "$(lsblk -lno MOUNTPOINT "$drive" | tr -d "[:space:]")" ] || exit 3; '
        + '[ "$(lsblk -dno RM "$drive" | tr -d "[:space:]")" != 0 ] '
        + '|| udisksctl power-off --no-user-interaction -b "$drive" >/dev/null 2>&1 || true'

    function start(volume): void {
        if (root.ejecting.length > 0 || !SystemTools.writesDevices) return
        root._clear()
        root.ejecting = volume.mount
        root.notice = "Still writing. Keep " + root.nameOf(volume.mount) + " plugged in."
        _run.exec(["sh", "-c", root._script, "sh", volume.device])
    }
    function _finish(code: int, detail: string): void {
        const mount = root.ejecting
        const name = root.nameOf(mount)
        root.ejecting = ""
        root._clear()
        if (code === 0) root.notice = name + " can be unplugged."
        else if (code === 3) root.notice = "Not safe to unplug yet: eject the drive's other volume too."
        else {
            root.failed = mount
            root.failure = root.failureText(detail)
        }
        if (!root.shown) SystemAlerts.send(code === 0 ? name + " can be unplugged" : "Keep " + name + " plugged in",
            code === 0 ? "" : root.notice || root.failure + ".", "normal", "drive-removable-media")
    }

    BoundedProcess {
        id: _run
        environment: ({ "LC_ALL": "C" })
        // a slow stick can hold minutes of unwritten data
        timeoutMs: 300000
        stderr: StdioCollector { id: _error }
        onExited: code => root._finish(_run.timedOut ? 1 : code, _error.text)
    }
}
