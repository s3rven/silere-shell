pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../config"
import "../../services"
import "controls"

// the mounted filesystems under Disk, read as the fold opens; one a file manager or udisks mounted for this session can
// be ejected from its row
Column {
    id: root

    signal monitorRequested()
    property var filesystems: []
    property string _ejecting: ""
    property string _failed: ""
    property string _failure: ""
    property string _gone: ""

    width: parent ? parent.width : 0

    // where udisks mounts what the person at the desk plugged in, and nothing else does
    function removable(mount: string): bool { return /^(\/run)?\/media\/./.test(mount) }
    function nameOf(mount: string): string {
        return SafeText.singleLineText(root.removable(mount) ? mount.slice(mount.lastIndexOf("/") + 1) : mount, 160)
    }
    function failureText(detail: string): string {
        return /busy|in use/i.test(detail) ? "In use: close what has it open" : "Could not be ejected"
    }

    function eject(volume): void {
        if (root._ejecting.length > 0 || !SystemTools.writesDevices) return
        root._failed = ""
        root._gone = ""
        root._ejecting = volume.mount
        // unmounting is what writes the last data out; the power goes too, unless another part of the drive is still in use
        _eject.exec(["sh", "-c", "udisksctl unmount --no-user-interaction -b \"$1\" >/dev/null || exit 1; "
            + "udisksctl power-off --no-user-interaction -b \"$1\" >/dev/null 2>&1 || true", "sh", volume.device])
    }

    BoundedProcess {
        id: _volumes
        command: ["df", "-Pk", "-l", "-x", "tmpfs", "-x", "devtmpfs", "-x", "squashfs", "-x", "efivarfs", "-x", "ramfs"]
        environment: ({ "LC_ALL": "C" })
        timeoutMs: 5000
        stdout: StdioCollector { id: _volumeOut }
        onExited: code => {
            if (_volumes.completedSuccessfully(code)) root.filesystems = SystemAlerts.dfRows(_volumeOut.text, 1)
        }
    }
    BoundedProcess {
        id: _eject
        environment: ({ "LC_ALL": "C" })
        // a slow stick can hold minutes of unwritten data
        timeoutMs: 300000
        stderr: StdioCollector { id: _ejectError }
        onExited: code => {
            const mount = root._ejecting
            root._ejecting = ""
            if (_eject.completedSuccessfully(code)) root._gone = root.nameOf(mount)
            else {
                root._failed = mount
                root._failure = root.failureText(_ejectError.text)
            }
            _volumes.running = true
        }
    }
    Component.onCompleted: _volumes.running = true

    HintText {
        visible: root.filesystems.length === 0
        text: _volumes.running ? "Reading mounted filesystems…" : "Storage details unavailable"
    }
    HintText {
        visible: root._gone.length > 0
        text: root._gone + " can be unplugged."
    }
    Repeater {
        model: root.filesystems
        ControlRow {
            id: _row
            required property var modelData
            readonly property bool _ejectable: root.removable(modelData.mount) && SystemTools.has("udisksctl")
            readonly property string _used: Math.round(100 * modelData.used / Math.max(1, modelData.used + modelData.avail)) + "%"
            readonly property bool _broken: root._failed === modelData.mount
            glyph: _ejectable ? "󰕓" : "󰋊"
            title: root.nameOf(modelData.mount)
            status: _broken ? root._failure
                : modelData.avail > 0 ? SysInfo.sizeText(modelData.avail) + " free of " + SysInfo.sizeText(modelData.total)
                : "Full · " + SysInfo.sizeText(modelData.total) + " total"
            statusColor: _broken ? Theme.warning : "transparent"
            valueText: !_ejectable ? _used : root._ejecting === modelData.mount ? "Ejecting…" : "Eject"
            valueIsAction: _ejectable
            available: root._ejecting.length === 0
            passive: !_ejectable
            onActivated: root.eject(modelData)
        }
    }
    ControlRow {
        visible: Settings.systemMonitorCommand.length > 0
        glyph: "󰄪"
        title: "Open system monitor"
        onActivated: root.monitorRequested()
    }
}
