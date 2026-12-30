pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// how the machine is, in one calm strip: a ring and a number each, and a click opens the reading's list. One that needs a
// look says what is wrong, in its own colour
SettingsCard {
    id: root

    property bool active: true
    property string openFold: ""
    signal foldToggled(string which)

    VitalReadings { id: _data; active: root.active }
    readonly property VitalReadings readings: _data
    property bool batteryShown: _data.batteryShown
    // a battery with no reading to add still opens for its charge limit switch; a battery UPower lost does not
    readonly property bool batteryOpenable: batteryShown
        && (Battery.hasDetails || BatteryLimit.devices.length > 0 || Battery.peripherals.length > 0)

    readonly property var _cells: root.batteryShown ? [_cpu, _memory, _disk, _battery] : [_cpu, _memory, _disk]
    // each takes what its words need and an equal share of the rest: four equal cells cut "Battery" short of room "CPU" had over
    readonly property real _spare: Math.max(0, root.width - 8 - root._cells.reduce((sum, c) => sum + c.needed, 0)) / root._cells.length

    // closing a list hands the keyboard back to the cell that opened it
    function restorePickerFocus(picker: Item): void {
        ({ cpu: _cpu, memory: _memory, disk: _disk, battery: _battery })[root.openFold]?.restoreFocusFrom(picker)
    }

    component Cell: Item {
        id: cell

        required property QtObject reading
        required property string which
        property bool openable: true
        readonly property string label: cell.reading.label
        readonly property bool _worried: cell.reading.status > 0
        readonly property bool _canOpen: root.active && cell.enabled && cell.visible && cell.openable
        readonly property color _tint: cell.reading.status === 2 ? Theme.error : Theme.warning
        readonly property real needed: _ring.width + 6 + Math.max(Math.ceil(_valueSize.advanceWidth), Math.ceil(_caption.implicitWidth))
        signal activated()
        onActivated: root.foldToggled(cell.which)
        function restoreFocusFrom(container: Item): bool { return _focus.restoreFrom(container) }

        width: cell.needed + root._spare
        height: Metrics.rowHeightFor(56)

        Accessible.role: cell.openable ? Accessible.Button : Accessible.StaticText
        Accessible.name: cell.label + " " + cell.reading.value
        Accessible.description: [cell.reading.sub, cell.openable ? "Opens the details" : ""].filter(s => s.length > 0).join(". ")
        Accessible.focusable: cell._canOpen
        Accessible.onPressAction: if (cell._canOpen) cell.activated()
        KeyboardFocus { id: _focus; interactive: cell._canOpen; listNavigation: true; sideways: true; onActivated: cell.activated() }
        HoverHandler { id: _hover; enabled: cell._canOpen; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: _tap; enabled: cell._canOpen; onTapped: cell.activated() }
        HoverFill {
            anchors.fill: parent
            anchors.topMargin: 4
            anchors.bottomMargin: 4
            hovered: _hover.hovered || root.openFold === cell.which
            pressed: _tap.pressed
        }

        RingGauge {
            id: _ring
            x: Metrics.snap4Down(root._spare / 2)
            anchors.verticalCenter: parent.verticalCenter
            // round its glyph, which grows less than the words: at 130% they need the room
            width: Metrics.snap4(Metrics.glyphSlotWidth + 14)
            height: width
            value: cell.reading.progress
            strokeWidth: 3
            trackColor: Theme.menuTrack
            arcColor: cell._worried ? cell._tint : Theme.withAlpha(Theme.accent, 0.60)
            ShellText {
                anchors.centerIn: parent
                text: cell.reading.glyph
                color: cell._worried ? cell._tint : Theme.withAlpha(Theme.subtext, 0.85)
                font.pixelSize: Settings.iconSize + 1
                // an alert's pulse, as the bar shows it
                opacity: 1 - 0.4 * cell.reading.pulse
            }
        }
        Column {
            x: _ring.x + _ring.width + 6
            anchors.verticalCenter: parent.verticalCenter
            ShellText {
                id: _value
                text: cell.reading.value
                color: Theme.withAlpha(Theme.text, 0.92)
                font.pixelSize: Settings.fontAmpleControl
                font.weight: Font.DemiBold
                TextMetrics { id: _valueSize; font: _value.font; text: "100%" }
            }
            ShellText {
                id: _caption
                // the glyph names the reading as well, so its name gives way to what is wrong
                text: cell._worried && cell.reading.sub.length > 0 ? cell.reading.sub : cell.label
                color: cell._worried ? Theme.mix(Theme.menuTextDetail, cell._tint, 0.6) : Theme.menuTextDetail
                font.pixelSize: Settings.fontLabel
            }
        }
    }

    Item {
        width: root.width
        height: _row.height
        Row {
            id: _row
            x: 4
            Cell { id: _cpu; which: "cpu"; reading: _data.cpu }
            Cell { id: _memory; which: "memory"; reading: _data.memory }
            Cell { id: _disk; which: "disk"; reading: _data.disk }
            Cell { id: _battery; which: "battery"; reading: _data.battery; visible: root.batteryShown; openable: root.batteryOpenable }
        }
    }
}
