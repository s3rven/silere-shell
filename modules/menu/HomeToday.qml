import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// the time, the sky and what is left of the day, at the head of Home's second column. It takes the height the cards
// under it leave, and lists as many lines as fit that
SettingsCard {
    id: root

    // room for the big clock, with nothing under it and with the player there
    property bool roomy: false
    property bool roomyBeside: false
    // what the player takes, and how far it has taken it. Both ends are laid out and what shows is between them, so the
    // clock, the lines and the card's edge move as one
    property int playerRoom: 0
    property real squeeze: 0
    function _between(alone: real, beside: real): real { return alone + (beside - alone) * root.squeeze }
    readonly property real _grown: root._between(root.roomy ? 1 : 0, root.roomyBeside ? 1 : 0)
    readonly property date _now: DateTime.minuteSample
    // from the calendar's last reading
    readonly property var _events: {
        const minute = root._now.getHours() * 60 + root._now.getMinutes()
        return CalendarEvents.available ? CalendarEvents.eventsOn(root._now).filter(e => e.end < 0 || e.end > minute) : []
    }
    // the switch before Weather is read: off, the service and its lookups are never created
    readonly property bool _weather: ShellSettings.weatherEnabled && Weather.hasData && !Weather.failed
    readonly property string _turn: root._weather ? Weather.turn : ""
    readonly property int _lineH: Metrics.rowHeightFor(20)
    FontMetrics { id: _smallClock; font.family: Settings.font; font.pixelSize: Settings.fontSize + 20; font.weight: Font.DemiBold }
    FontMetrics { id: _bigClock; font.family: Settings.font; font.pixelSize: Settings.fontSize + 36; font.weight: Font.DemiBold }
    function _headFor(roomy: bool): int { return Metrics.snap4Up((roomy ? _bigClock : _smallClock).height + _date.height) }
    readonly property int _headAlone: root._headFor(root.roomy)
    readonly property int _headBeside: root._headFor(root.roomyBeside)
    readonly property real _headH: root._between(root._headAlone, root._headBeside)
    readonly property real _heightAlone: root.height + root.playerRoom * root.squeeze
    function _roomFor(height: real, head: int): int {
        return Math.max(1, Math.min(3, Math.floor((height - head - 28) / root._lineH)))
    }
    // a line there is no more room for goes first, and one there is room for again comes last
    readonly property int _room: root.squeeze > 0 ? root._roomFor(root._heightAlone - root.playerRoom, root._headBeside)
        : root._roomFor(root._heightAlone, root._headAlone)
    readonly property var lines: {
        const out = root._events.slice(0, Math.max(1, root._room - (root._turn.length > 0 ? 1 : 0)))
            .map(e => ({ text: SafeText.singleLineText(e.title), when: SafeText.singleLineText(DateTime.retimed(e.time)) }))
        if (root._turn.length > 0 && out.length < root._room) out.push({ text: root._turn, when: "" })
        return out
    }
    function _topFor(height: real, head: int): int {
        return Metrics.snap4((height - head - (root.lines.length > 0 ? 4 + root.lines.length * root._lineH : 0)) / 2)
    }
    readonly property real minHeight: root._headH + 24
        + (root._events.length > 0 || root._turn.length > 0 ? root._lineH + 4 : 0)

    Item {
        width: root.width
        height: root.height

        Column {
            id: _col
            x: 14
            y: root._between(root._topFor(root._heightAlone, root._headAlone),
                root._topFor(root._heightAlone - root.playerRoom, root._headBeside))
            width: parent.width - 28

            Item {
                width: parent.width
                height: root._headH

                ShellText {
                    id: _time
                    text: DateTime.cachedHour + ":" + DateTime.cachedMinute
                    color: Theme.text
                    font.pixelSize: Math.round(Settings.fontSize + 20 + 16 * root._grown)
                    font.weight: Font.DemiBold
                    font.features: ({ "case": 1 })
                }
                ShellText {
                    anchors.left: _time.right
                    anchors.leftMargin: 6
                    anchors.baseline: _time.baseline
                    text: DateTime.cachedAmPm
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                    font.weight: Font.Medium
                }
                ShellText {
                    id: _date
                    readonly property string _day: DateTime.cachedWeekday + ", " + DateTime.cachedMonthDay
                    // numbered as the calendar's rows are, only with Week numbers on, and only whole
                    readonly property string _week: ShellSettings.calendarWeekNumbers
                        ? " · Week " + CalendarState.weekOf(root._now) : ""
                    anchors.top: _time.bottom
                    anchors.left: parent.left
                    anchors.right: root._weather ? _sky.left : parent.right
                    anchors.rightMargin: root._weather ? 12 : 0
                    text: _date._day + (_dateLong.advanceWidth + 1 <= width ? _date._week : "")
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontLabel
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    TextMetrics { id: _dateLong; font: _date.font; text: _date._day + _date._week }
                }
                ShellText {
                    anchors.right: parent.right
                    anchors.baseline: _time.baseline
                    visible: root._weather
                    text: root._weather ? Weather.glyph + " " + Weather.temperature + "°" : ""
                    // the glyph is a private-use character, which a screen reader reads as noise
                    Accessible.name: root._weather ? "Weather " + Weather.temperature + Weather.unit + ", " + Weather.condition : ""
                    color: Theme.withAlpha(Theme.text, 0.86)
                    font.pixelSize: Math.round(Settings.fontSize + 6 + 6 * root._grown)
                    font.weight: Font.Medium
                }
                ShellText {
                    id: _sky
                    anchors.right: parent.right
                    anchors.baseline: _date.baseline
                    visible: root._weather
                    width: Math.min(implicitWidth, parent.width * 0.45)
                    text: root._weather ? Weather.condition : ""
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontLabel
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
            }
            Item { width: 1; height: 4; visible: root.lines.length > 0 }
            Repeater {
                model: root.lines
                Item {
                    id: _line
                    required property var modelData
                    width: _col.width
                    height: root._lineH
                    ShellText {
                        id: _when
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width / 2)
                        text: _line.modelData.when
                        textFormat: Text.PlainText
                        color: Theme.menuTextDetail
                        font.pixelSize: Settings.fontCaption
                        elide: Text.ElideRight
                    }
                    ShellText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - _when.width - 8)
                        text: _line.modelData.text
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        color: Theme.withAlpha(Theme.text, 0.85)
                        font.pixelSize: Settings.fontSize
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
