import QtQuick
import "../../config"
import "../../services"
import "../common"

// the head of Home, on the pane itself: the time, the day with what comes next in it, and the sky. A click opens the
// calendar, which has the rest of the day
Item {
    id: root

    property bool live: false
    readonly property date _now: DateTime.minuteSample
    // from the calendar's last reading, without what is over
    readonly property var events: {
        const minute = root._now.getHours() * 60 + root._now.getMinutes()
        return CalendarEvents.available ? CalendarEvents.eventsOn(root._now).filter(e => e.end < 0 || e.end > minute) : []
    }
    // the one with an hour goes before the ones that last all day
    readonly property var _next: root.events.find(e => !e.allDay) ?? root.events[0] ?? null
    // the switch before Weather is read: off, the service and its lookups are never created
    readonly property bool _weather: ShellSettings.weatherEnabled && Weather.hasData && !Weather.failed

    property string dateText: DateTime.cachedWeekday + ", " + DateTime.cachedMonthDay
    property string shortDateText: DateTime.cachedWeekday + ", " + DateTime.formatDate(root._now, DateTime.monthDayShortFormat)
    property string detailText: root._next
        // the hour first: a long title gives way at its end
        ? SafeText.singleLineText(DateTime.retimed(root._next.time)) + " · " + SafeText.singleLineText(root._next.title)
        // numbered as the calendar's rows are, and only with Week numbers on
        : [ShellSettings.calendarWeekNumbers ? "Week " + CalendarState.weekOf(root._now) : "",
            SysInfo.uptimeSecs > 0 ? "up " + SysInfo.uptimeLabel : ""].filter(s => s.length > 0).join(" · ")
    property string skyText: root._weather ? Weather.glyph + " " + Weather.temperature + "°" : ""
    property string skyDetail: root._weather ? Weather.turn || Weather.condition : ""

    implicitHeight: Metrics.snap4Up(Math.max(_clock.height, _words.height))
    height: implicitHeight

    Item {
        id: _day
        readonly property bool _on: root.live && _day.visible
        width: _words.x + _words.width
        height: parent.height
        Accessible.role: Accessible.Button
        Accessible.name: DateTime.cachedHour + ":" + DateTime.cachedMinute + DateTime.cachedAmPm + ", " + root.dateText
        Accessible.description: root.detailText + ". Opens the calendar"
        Accessible.focusable: _day._on
        Accessible.onPressAction: _day._open()
        // the words start and end where the button does: the ring stands clear of them
        KeyboardFocus { interactive: _day._on; anchors.leftMargin: -8; anchors.rightMargin: -8; onActivated: _day._open() }
        function _open(): void { if (_day._on) CalendarState.openUnanchored() }
        HoverHandler { id: _hover; enabled: _day._on; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: _day._on; onTapped: _day._open() }

        Row {
            id: _clock
            height: _hour.implicitHeight
            component Digits: RollingText {
                pixelSize: Settings.fontSize + 18
                weight: Font.DemiBold
                tabularDigits: true
                animate: root.live
            }
            Digits { id: _hour; text: DateTime.cachedHour }
            Digits { text: ":" }
            Digits { text: DateTime.cachedMinute }
            ShellText {
                leftPadding: 6
                visible: text.length > 0
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(Settings.fontSize / 3)
                text: DateTime.cachedAmPm.trim()
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontSize
                font.weight: Font.Medium
            }
        }
        Column {
            id: _words
            readonly property real _room: root.width - x - (_sky.visible ? _sky.width + 16 : 0)
            x: _clock.width + 14
            width: Math.min(_words._room, Math.max(_date.implicitWidth, _detail.implicitWidth))
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            ShellText {
                id: _date
                width: parent.width
                // in large type on a page of one column the month is cut short, not the line
                text: _whole.advanceWidth > _words._room ? root.shortDateText : root.dateText
                TextMetrics { id: _whole; font: _date.font; text: root.dateText }
                color: _hover.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.92)
                font.pixelSize: Settings.fontAmple
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            ShellText {
                id: _detail
                width: parent.width
                visible: text.length > 0
                text: root.detailText
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontAmpleDetail
                elide: Text.ElideRight
            }
        }
    }
    Column {
        id: _sky
        HoverHandler { id: _skyHover; enabled: _day._on; cursorShape: Qt.PointingHandCursor }
        // the calendar has the rest of the forecast
        TapHandler { enabled: _day._on; onTapped: _day._open() }
        // the day is the head's subject: a sky with no room beside it gives way
        visible: root.skyText.length > 0 && _words.x + _whole.advanceWidth + 16 + width <= root.width
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        ShellText {
            anchors.right: parent.right
            text: root.skyText
            // the glyph is a private-use character, which a screen reader reads as noise
            Accessible.name: root._weather ? "Weather " + Weather.temperature + Weather.unit + ", " + Weather.condition : ""
            color: _skyHover.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.92)
            font.pixelSize: Settings.fontSize + 3
            font.weight: Font.DemiBold
        }
        ShellText {
            anchors.right: parent.right
            text: root.skyDetail
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
        }
    }
}
