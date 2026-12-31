pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// how the machine is, on tiles half as wide as the switches over them: a ring round the reading's icon where a switch has
// its own, the number and the name beside it. A click opens the reading's list; one that needs a look takes its colour
Item {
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
    // on a narrow page they stand two to a line, where four abreast had no room for words
    property bool wide: true
    property int gap: 12
    property int tileHeight: Metrics.snap4(64 * Metrics.typeGain)
    readonly property int _count: root.batteryShown ? 4 : 3
    readonly property int _columns: root.wide ? root._count : 2
    readonly property int _lines: Math.ceil(root._count / root._columns)
    readonly property int _tileW: Math.max(0, Math.floor((root.width - (root._columns - 1) * root.gap) / root._columns))
    implicitHeight: root._lines * (root.tileHeight + root.gap) - root.gap
    height: implicitHeight

    // closing a list hands the keyboard back to the cell that opened it
    function restorePickerFocus(picker: Item): void {
        ({ cpu: _cpu, memory: _memory, disk: _disk, battery: _battery })[root.openFold]?.restoreFocusFrom(picker)
    }

    function cellOf(which: string): Item { return [_cpu, _memory, _disk, _battery].find(c => c.which === which) ?? null }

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

        // one too many for even lines: the first has a line to itself
        width: cell === _cpu && root._count % root._columns ? root.width : root._tileW
        height: root.tileHeight

        Accessible.role: cell.openable ? Accessible.Button : Accessible.StaticText
        Accessible.name: cell.label + " " + cell.reading.value
        Accessible.description: [cell.reading.sub, cell.openable ? "Opens the details" : ""].filter(s => s.length > 0).join(". ")
        Accessible.focusable: cell._canOpen
        Accessible.onPressAction: if (cell._canOpen) cell.activated()
        KeyboardFocus { id: _focus; interactive: cell._canOpen; listNavigation: true; onActivated: cell.activated() }
        HoverHandler { id: _hover; enabled: cell._canOpen; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: _tap; enabled: cell._canOpen; onTapped: cell.activated() }
        IconWell {
            anchors.fill: parent
            radius: Theme.radiusCard
            base: Theme.menuCard
            hovered: _hover.hovered
            pressed: _tap.pressed
        }

        RingGauge {
            id: _ring
            x: Metrics.wellPad
            anchors.verticalCenter: parent.verticalCenter
            width: Metrics.snap4(40 * Metrics.typeGain)
            height: width
            value: cell.reading.progress
            strokeWidth: 3
            trackColor: Theme.menuTrack
            arcColor: cell._worried ? cell._tint : Theme.accent
            ShellText {
                anchors.centerIn: parent
                text: cell.reading.glyph
                color: cell._worried ? cell._tint : Theme.withAlpha(Theme.subtext, 0.85)
                font.pixelSize: Settings.iconSize + 3
                // an alert's pulse, as the bar shows it
                opacity: 1 - 0.4 * cell.reading.pulse
            }
        }
        Column {
            anchors.left: _ring.right
            anchors.leftMargin: Metrics.wellPad
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            ShellText {
                width: parent.width
                text: cell.reading.value
                color: cell._worried ? cell._tint : Theme.text
                font.pixelSize: Settings.fontAmple
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            ShellText {
                width: parent.width
                text: cell._fault.length > 0 && cell._fault.length < 8 ? cell._fault : cell.label
                color: cell._worried ? Theme.mix(Theme.menuTextDetail, cell._tint, 0.6) : Theme.menuTextDetail
                font.pixelSize: Settings.fontLabel
                elide: Text.ElideRight
            }
        }
    }

    Flow {
        width: root.width
        spacing: root.gap
        Cell { id: _cpu; which: "cpu"; reading: _data.cpu }
        Cell { id: _memory; which: "memory"; reading: _data.memory }
        Cell { id: _disk; which: "disk"; reading: _data.disk }
        Cell { id: _battery; which: "battery"; reading: _data.battery; visible: root.batteryShown; openable: root.batteryOpenable }
    }
}
