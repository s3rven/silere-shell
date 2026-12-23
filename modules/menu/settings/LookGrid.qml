pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

Item {
    id: root

    property real topRadius: 0
    property real bottomRadius: 0
    property real cardInset: 1

    readonly property var _now: Looks.current()
    readonly property int _savedIndex: Looks.saved.findIndex(l => Looks.holds(root._now, l.values))
    readonly property bool _onPrevious: root._savedIndex < 0 && Looks.previous !== null
        && Looks.holds(root._now, Looks.previous)
    readonly property int _gap: 12
    readonly property int _columns: root.width >= 440 ? 5 : root.width >= 340 ? 4 : 3
    readonly property int _tileW: Math.floor((root.width - 28 - (root._columns - 1) * root._gap) / root._columns)
    readonly property int _tileH: Metrics.snap4(root._tileW * 0.56)

    width: parent ? parent.width : 0
    height: Metrics.snap4Up(_grid.implicitHeight + 24)

    ArmConfirm { id: _arm }

    Grid {
        id: _grid
        x: 14
        y: 14
        columns: root._columns
        columnSpacing: root._gap
        rowSpacing: 8

        Repeater {
            model: Looks.shipped
            LookTile {
                required property var modelData
                width: root._tileW
                previewHeight: root._tileH
                name: modelData.name
                values: modelData.values
                active: root._savedIndex < 0 && !root._onPrevious && Looks.holds(root._now, modelData.values)
                onPicked: Looks.apply(modelData)
            }
        }
        Repeater {
            model: Looks.saved
            LookTile {
                required property var modelData
                required property int index
                width: root._tileW
                previewHeight: root._tileH
                name: modelData.name
                values: modelData.values
                active: index === root._savedIndex
                removable: true
                armed: _arm.key === name
                onPicked: Looks.apply(modelData)
                onRemoveRequested: if (_arm.press(name)) Looks.remove(name)
            }
        }
        LookTile {
            width: root._tileW
            previewHeight: root._tileH
            visible: Looks.previous !== null
            name: "Previous"
            values: Looks.previous
            active: root._onPrevious
            onPicked: Looks.apply({ name: name, values: Looks.previous })
        }
        LookTile {
            width: root._tileW
            previewHeight: root._tileH
            // nothing new to keep, or no room for it: the tile holds its place and says so
            enabled: root._savedIndex < 0 && !Looks.full
            opacity: enabled ? 1 : Theme.disabledOpacity
            glyph: root._savedIndex >= 0 ? "󰄬" : "󰐕"
            name: root._savedIndex >= 0 ? "Saved" : Looks.full ? "Full" : "Save this"
            onPicked: Looks.save("")
        }
    }
}
