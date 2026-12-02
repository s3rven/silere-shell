pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "controls"

// what is using the CPU or memory now, under the tile that measures it; the system monitor stays a row away
Column {
    id: root

    // "cpu" or "memory": the measure the rows are ordered by and lead with
    property string sortBy: "cpu"
    property bool active: true
    readonly property bool _byMemory: root.sortBy === "memory"
    readonly property var _rows: root._byMemory ? SysInfo.processesByMemory : SysInfo.processesByCpu

    width: parent ? parent.width : 0
    Component.onCompleted: SysInfo.requestProcesses(root, root.active)
    onActiveChanged: SysInfo.requestProcesses(root, root.active)
    Component.onDestruction: SysInfo.requestProcesses(root, false)

    function cpuText(share: real): string {
        return share < 0 ? "—" : share > 0 && share < 0.005 ? "<1%" : Math.round(share * 100) + "%"
    }

    Repeater {
        model: root._rows
        ControlRow {
            required property var modelData
            glyph: ""
            glyphSource: modelData.appId.length > 0 ? (IconResolver.appMeta(modelData.appId)?.icon ?? "") : ""
            title: modelData.count > 1 ? modelData.name + " ×" + modelData.count : modelData.name
            status: (root._byMemory ? root.cpuText(modelData.cpu) + " CPU" : SysInfo.sizeText(modelData.memKb))
                + (modelData.owner.length > 0 ? " · " + modelData.owner : "")
            valueText: root._byMemory ? SysInfo.sizeText(modelData.memKb) : root.cpuText(modelData.cpu)
            passive: true
        }
    }
    HintText {
        visible: root._rows.length === 0
        text: "Reading processes…"
    }
    ControlRow {
        visible: Settings.systemMonitorCommand.length > 0
        glyph: "󰄪"
        title: "Open system monitor"
        status: "Every process, with its own controls"
        onActivated: {
            SystemAlerts.runOrNotify(Settings.systemMonitorCommand, "System monitor failed to start")
            MenuState.close()
            ControlPopupState.close()
        }
    }
}
