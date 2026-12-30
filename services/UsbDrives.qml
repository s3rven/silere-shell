pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// names a USB drive as it is plugged in, with a way to open and to eject it. udev links every drive and partition in one
// folder: that is watched, with no udisks monitor left running, and lsblk read once when it changes
Singleton {
    id: root

    readonly property bool armed: SystemAlerts.canAlert
    readonly property string _links: "/dev/disk/by-id"
    // null until the first read: what is plugged in by then is no news
    property var _known: null
    readonly property bool _mounts: SystemTools.has("udisksctl")

    onArmedChanged: if (root.armed) _settle.restart()
    Component.onCompleted: if (root.armed) _settle.restart()

    FileView {
        path: root.armed ? root._links : ""
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: _settle.restart()
    }
    // the partitions are linked one by one, and a file manager that mounts by itself takes a moment more
    Timer {
        id: _settle
        interval: 1500
        onTriggered: _read.running = true
    }
    BoundedProcess {
        id: _read
        command: ["lsblk", "-Jbpo", "NAME,TYPE,TRAN,FSTYPE,LABEL,MODEL,SERIAL,MOUNTPOINT,SIZE"]
        environment: ({ "LC_ALL": "C" })
        timeoutMs: 5000
        stdout: StdioCollector { id: _readOut }
        onExited: code => {
            if (_read.completedSuccessfully(code)) root._accept(_readOut.text).forEach(root._say)
        }
    }

    // one entry per drive that holds a filesystem, by the part someone would open: the one already mounted, else the
    // largest, as a bootable stick keeps a small one beside its files
    function drivesFrom(text: string): var {
        let listed = null
        try { listed = JSON.parse(text).blockdevices } catch (e) {}
        if (!Array.isArray(listed)) return null
        const out = []
        for (const disk of listed) {
            if (disk.tran !== "usb" || disk.type !== "disk") continue
            const parts = []
            const gather = part => {
                if (part.fstype && part.fstype !== "swap") parts.push(part)
                for (const child of part.children ?? []) gather(child)
            }
            gather(disk)
            const main = parts.sort((a, b) => (b.mountpoint ? 1 : 0) - (a.mountpoint ? 1 : 0) || b.size - a.size)[0]
            if (!main) continue
            out.push({ id: String(disk.serial || disk.name), device: main.name, mount: main.mountpoint || "",
                name: SafeText.singleLineText(main.label || disk.model || "", 96).trim() || "USB drive",
                size: SysInfo.sizeText(disk.size / 1024), locked: main.fstype === "crypto_LUKS" })
        }
        return out
    }
    // the drives that came since the last read; the card of one that left goes with it
    function _accept(text: string): var {
        const drives = root.drivesFrom(text)
        const was = root._known
        if (!drives) return []
        root._known = drives
        if (!was) return []
        for (const d of was) if (!drives.some(n => n.id === d.id)) Notifications.closeOwn(root._tagOf(d))
        return drives.filter(d => !was.some(w => w.id === d.id))
    }

    function _tagOf(drive): string { return "silere-drive-" + drive.id }
    function buttonsFor(drive, opens: bool, mounts: bool): var {
        const out = []
        if (opens && !drive.locked && (drive.mount.length > 0 || mounts)) out.push(["open", "Open"])
        if (mounts && Eject.removable(drive.mount)) out.push(["eject", "Eject"])
        return out
    }
    function _say(drive): void {
        SystemAlerts.offer(drive.name + " connected",
            "USB drive" + (drive.size ? " · " + drive.size : "") + (drive.locked ? " · Encrypted" : ""),
            "drive-removable-media-symbolic", root._tagOf(drive), root.buttonsFor(drive, SystemTools.hasXdgOpen, root._mounts),
            answer => {
                if (answer === "eject") Eject.start(drive)
                else SystemAlerts.runOrNotify(["sh", "-c", root._openScript, "sh", drive.device], "Could not open " + drive.name, true)
            })
    }
    // looked up again at the click: something else can have mounted it since
    readonly property string _openScript: 'at() { lsblk -dno MOUNTPOINT "$1"; }; m=$(at "$1"); '
        + '[ -n "$m" ] || { udisksctl mount --no-user-interaction -b "$1" >/dev/null && m=$(at "$1"); }; '
        + '[ -n "$m" ] && exec xdg-open "$m"'
}
