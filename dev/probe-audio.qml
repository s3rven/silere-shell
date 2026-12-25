pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "services"

// test-audio.sh drives a private PipeWire and reads here what the bar and the OSD would draw
ShellRoot {
    id: root

    IpcHandler {
        target: "probe"
        function state(): string {
            const name = node => node ? node.name : "none"
            return "ready=" + (Pipewire.ready ? 1 : 0)
                + " sink=" + name(Audio.sink)
                + " source=" + name(Audio.source)
                + " vol=" + (Audio.ready ? Math.round(Audio.uiVolume * 100) : "none")
                + " muted=" + (Audio.muted ? 1 : 0)
                + " osd=" + (OsdBarState.activeCount > 0 ? OsdBarState.label : "none")
                + " heard=" + (Audio._heardSink || "none")
                + " mic=" + Audio.captureCount
        }
        // the bar's microphone and `silere mic mute`
        function micMute(): string { return Audio._ipcToggleMute(true) }
        // `silere volume up`
        function volumeKey(direction: int): string { return Audio._ipcStepVolume(direction, false) }
        // left clicks on the volume pill
        function volumeTaps(count: int): string {
            const pill = Qt.createComponent(Qt.resolvedUrl("modules/bar/widgets/Volume.qml")).createObject(root)
            if (!pill) return "unavailable"
            for (let i = 1; i <= count; i++) pill.leftTap()
            pill.destroy()
            return "ok"
        }
        function volumeTab(): string {
            const component = Qt.createComponent(Qt.resolvedUrl("modules/menu/VolumeRow.qml"))
            const row = component.createObject(root, { width: 320, foldable: false })
            if (!row) return "unavailable"
            const tab = row.expandable ? row._tab : "closed"
            row.destroy()
            return tab
        }
    }
}
