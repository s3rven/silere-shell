pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "controls"

// what is using the CPU or memory now, under the tile that measures it, one line each; a row unfolds its other figures and
// the choice to end it. The system monitor stays a row away
WellRows {
    id: root

    // "cpu" or "memory": the measure the rows are ordered by and lead with
    property string sortBy: "cpu"
    property bool active: true
    readonly property bool _byMemory: root.sortBy === "memory"
    readonly property var _rows: root._byMemory ? SysInfo.processesByMemory : SysInfo.processesByCpu
    // five rows of room until there is an order to show. By CPU that is the second read: rows shown before it stood by
    // memory and changed places under the eye
    readonly property bool _waiting: root._rows.length === 0 || (!root._byMemory && root._rows[0].cpu < 0)
    // the row unfolded, by the name its processes share
    property string _openKey: ""

    Component.onCompleted: SysInfo.requestProcesses(root, root.active)
    onActiveChanged: {
        SysInfo.requestProcesses(root, root.active)
        if (!root.active) root._openKey = ""
    }
    Component.onDestruction: {
        SysInfo.requestProcesses(root, false)
        SysInfo.holdProcessOrder(root, false)
    }
    // not before the first CPU figures: until then the order is by memory
    readonly property bool _hold: root._openKey.length > 0 || (_over.hovered && (root._rows[0]?.cpu ?? -1) >= 0)
    on_HoldChanged: SysInfo.holdProcessOrder(root, root._hold)
    HoverHandler { id: _over }
    // an ended process leaves the list, and its fold with it
    on_RowsChanged: if (root._openKey.length > 0 && !root._rows.some(row => row.key === root._openKey)) root._openKey = ""

    function cpuText(share: real): string {
        return share < 0 ? "—" : share > 0 && share < 0.005 ? "<1%" : Math.round(share * 100) + "%"
    }

    Repeater {
        // a slot per row, not the rows themselves: every read is a new list, and a row rebuilt under the pointer would
        // drop its hover and the keyboard
        model: root._waiting ? 5 : root._rows.length
        WellRows {
            id: _slot
            required property int index
            readonly property var row: root._rows[_slot.index] ?? null
            readonly property bool endable: _slot.row?.endable ?? false
            readonly property bool open: _slot.row !== null && _slot.row.key === root._openKey
            readonly property bool asked: _slot.endable && SysInfo.endAsked === _slot.row.key
            readonly property bool refused: _slot.endable && SysInfo.endRefused === _slot.row.key
            function toggle(): void { root._openKey = _slot.open ? "" : _slot.row.key }

            width: root.width
            enabled: !root._waiting
            opacity: root._waiting ? 0 : 1
            MotionBehavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutQuad } }

            ControlRow {
                id: _process
                width: _slot.width
                // a program without an icon of its own
                glyph: glyphSource.length > 0 ? "" : "󰘔"
                glyphSource: (_slot.row?.appId ?? "").length > 0 ? (IconResolver.appMeta(_slot.row.appId)?.icon ?? "") : ""
                title: !_slot.row ? "" : _slot.row.count > 1 ? _slot.row.name + " ×" + _slot.row.count : _slot.row.name
                valueText: !_slot.row ? ""
                    : root._byMemory ? SysInfo.sizeText(_slot.row.memKb) : root.cpuText(_slot.row.cpu)
                compact: true
                expandable: true
                expanded: _slot.open
                onActivated: _slot.toggle()
                onExpandToggled: _slot.toggle()
            }
            CollapsibleSection {
                id: _fold
                width: _slot.width
                expanded: _slot.open
                HintText {
                    text: !_slot.row ? "" : [root._byMemory ? root.cpuText(_slot.row.cpu) + " CPU" : SysInfo.sizeText(_slot.row.memKb) + " memory",
                        _slot.row.owner, _slot.row.count > 1 ? _slot.row.count + " processes" : ""].filter(s => s.length > 0).join(" · ")
                }
                InlineOptionRow {
                    width: _slot.width
                    visible: _slot.endable
                    glyph: "󰅖"
                    // asked once, a process still listed gets the stop it cannot refuse
                    label: _slot.asked ? "Force quit" : "End " + (_slot.row?.name ?? "")
                    status: _slot.refused ? "It belongs to another user" : _slot.asked ? "Still running"
                        : SysInfo.ending === _slot.row?.key ? "Closing…" : ""
                    warning: _slot.asked
                    failed: _slot.refused
                    accessiblePrefix: "Process"
                    onTriggered: {
                        SysInfo.endProcesses(_slot.row, _slot.asked)
                        // the keys go back to the row: its fold closes under them once the process is gone
                        _process.restorePickerFocus(_fold)
                    }
                }
            }
        }
    }
    ControlRow {
        compact: true
        visible: Settings.systemMonitorCommand.length > 0
        glyph: "󰄪"
        title: "Open system monitor"
        onActivated: {
            SystemAlerts.runOrNotify(Settings.systemMonitorCommand, "System monitor failed to start")
            MenuState.close()
            ControlPopupState.close()
        }
    }
}
