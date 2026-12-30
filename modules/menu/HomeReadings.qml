pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// how the machine is: a ring with its number in it for each reading, and a click opens the reading's list. One that needs a
// look takes the colour of its trouble
SettingsCard {
    id: root

    property bool active: true
    // one under another beside a lone bar, or abreast under two
    property bool stacked: false
    property string openFold: ""
    signal foldToggled(string which)

    VitalReadings { id: _data; active: root.active }
    readonly property VitalReadings readings: _data
    property bool batteryShown: _data.batteryShown
    // a battery with no reading to add still opens for its charge limit switch; a battery UPower lost does not
    readonly property bool batteryOpenable: batteryShown
        && (Battery.hasDetails || BatteryLimit.devices.length > 0 || Battery.peripherals.length > 0)
    readonly property int _count: root.batteryShown ? 4 : 3
    readonly property int ringSide: Metrics.snap4(40 * Metrics.typeGain)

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
        // what is wrong, where it is a word: a temperature says more than the name under an orange ring
        readonly property string _fault: cell._worried ? cell.reading.sub.split(" · ")[0] : ""
        signal activated()
        onActivated: root.foldToggled(cell.which)
        function restoreFocusFrom(container: Item): bool { return _focus.restoreFrom(container) }

        width: Math.floor(_cells.width / (root.stacked ? 1 : root._count))
        height: Math.floor(_cells.height / (root.stacked ? root._count : 1))

        Accessible.role: cell.openable ? Accessible.Button : Accessible.StaticText
        Accessible.name: cell.label + " " + cell.reading.value
        Accessible.description: [cell.reading.sub, cell.openable ? "Opens the details" : ""].filter(s => s.length > 0).join(". ")
        Accessible.focusable: cell._canOpen
        Accessible.onPressAction: if (cell._canOpen) cell.activated()
        KeyboardFocus { id: _focus; interactive: cell._canOpen; listNavigation: true; onActivated: cell.activated() }
        HoverHandler { id: _hover; enabled: cell._canOpen; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: _tap; enabled: cell._canOpen; onTapped: cell.activated() }
        HoverFill {
            anchors.fill: parent
            hovered: _hover.hovered || root.openFold === cell.which
            pressed: _tap.pressed
        }

        Column {
            anchors.centerIn: parent
            spacing: 4
            RingGauge {
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.ringSide
                height: width
                value: cell.reading.progress
                strokeWidth: 3
                trackColor: Theme.menuTrack
                arcColor: cell._worried ? cell._tint : Theme.accent
                ShellText {
                    anchors.centerIn: parent
                    text: cell.reading.value
                    color: cell._worried ? cell._tint : Theme.text
                    font.pixelSize: Settings.fontLabel
                    font.weight: Font.DemiBold
                    // an alert's pulse, as the bar shows it
                    opacity: 1 - 0.4 * cell.reading.pulse
                }
            }
            ShellText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: cell._fault.length > 0 && cell._fault.length < 8 ? cell._fault : cell.label
                color: cell._worried ? Theme.mix(Theme.menuTextDetail, cell._tint, 0.6) : Theme.menuTextDetail
                font.pixelSize: Settings.fontLabel
            }
        }
    }

    Item {
        width: root.width
        height: root.height
        Grid {
            id: _cells
            x: 4
            y: 4
            width: parent.width - 8
            height: parent.height - 8
            columns: root.stacked ? 1 : root._count
            Cell { id: _cpu; which: "cpu"; reading: _data.cpu }
            Cell { id: _memory; which: "memory"; reading: _data.memory }
            Cell { id: _disk; which: "disk"; reading: _data.disk }
            Cell { id: _battery; which: "battery"; reading: _data.battery; visible: root.batteryShown; openable: root.batteryOpenable }
        }
    }
}
