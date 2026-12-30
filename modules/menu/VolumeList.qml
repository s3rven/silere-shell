pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../../config"
import "../../services"
import "controls"

// the mounted filesystems under Disk, read as the fold opens; one a file manager or udisks mounted for this session can
// be ejected from its row
WellRows {
    id: root

    signal monitorRequested()
    property var filesystems: []
    property bool _read: false

    BoundedProcess {
        id: _volumes
        command: ["df", "-Pk", "-l", "-x", "tmpfs", "-x", "devtmpfs", "-x", "squashfs", "-x", "efivarfs", "-x", "ramfs"]
        environment: ({ "LC_ALL": "C" })
        timeoutMs: 5000
        stdout: StdioCollector { id: _volumeOut }
        onExited: code => {
            root._read = true
            if (_volumes.completedSuccessfully(code)) root.filesystems = SystemAlerts.dfRows(_volumeOut.text, 1)
        }
    }
    Connections {
        target: Eject
        function onEjectingChanged() { if (Eject.ejecting.length === 0) _volumes.running = true }
    }
    // a stick plugged in while this is open shows up; gone with the fold
    Timer { interval: 3000; repeat: true; running: !Idle.isIdle; onTriggered: _volumes.running = true }
    Component.onCompleted: {
        Eject.shown = true
        _volumes.running = true
    }
    Component.onDestruction: Eject.shown = false

    HintText {
        visible: root.filesystems.length === 0
        text: !root._read ? "Reading mounted filesystems…" : "Storage details unavailable"
    }
    Repeater {
        model: ScriptModel { values: root.filesystems; objectProp: "mount" }
        ControlRow {
            id: _row
            required property var modelData
            // under Disk, which has the square
            compact: true
            readonly property bool _ejectable: Eject.removable(modelData.mount) && SystemTools.has("udisksctl")
            readonly property string _used: Math.round(100 * modelData.used / Math.max(1, modelData.used + modelData.avail)) + "%"
            readonly property bool _broken: Eject.failed === modelData.mount
            glyph: _ejectable ? "󰕓" : "󰋊"
            title: Eject.nameOf(modelData.mount)
            status: _broken ? Eject.failure
                : modelData.avail > 0 ? SysInfo.sizeText(modelData.avail) + " free of " + SysInfo.sizeText(modelData.total)
                : "Full · " + SysInfo.sizeText(modelData.total) + " total"
            statusColor: _broken ? Theme.warning : "transparent"
            valueText: !_ejectable ? _used : Eject.ejecting === modelData.mount ? "Ejecting…" : "Eject"
            valueIsAction: _ejectable
            available: Eject.ejecting.length === 0
            passive: !_ejectable
            onActivated: Eject.start(modelData)
        }
    }
    // below the rows, so the one just clicked stays under the pointer
    HintText {
        visible: Eject.notice.length > 0
        text: Eject.notice
    }
    ControlRow {
        compact: true
        visible: Settings.systemMonitorCommand.length > 0
        glyph: "󰄪"
        title: "Open system monitor"
        onActivated: root.monitorRequested()
    }
}
