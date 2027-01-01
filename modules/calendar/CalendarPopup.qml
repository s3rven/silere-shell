pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../config"
import "../../services"
import "../common"
import "../menu/controls"

FittedPopupWindow {
    id: win

    targetScreen: CalendarState.surfaceScreen
    open: CalendarState.open
    layerNamespace: "silere-calendar"
    popupCard: card
    onDismissed: CalendarState.close()
    onEscapePressed: CalendarState.close()

    PopupShadow { card: card }

    // one column of a forecast strip: when, then the sky and the temperature
    component ForecastSlot: Column {
        id: _fslot
        property string label
        property string glyph
        property string temp
        // a day's low: the sky then takes a line of its own, as a quarter of the card holds "-12° -18°" but no more
        property string low
        readonly property bool _stacked: _fslot.low.length > 0
        // of rain or snow; the strip keeps the line for all its slots once one has something to say
        property int chance: 0
        property bool chanceLine: false
        spacing: 2
        ShellText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: _fslot.label
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontSize
        }
        ShellText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: _fslot._stacked
            text: _fslot.glyph
            color: Theme.withAlpha(Theme.text, 0.86)
            font.pixelSize: Settings.fontSize + 2
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 5
            ShellText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !_fslot._stacked
                text: _fslot.glyph
                color: Theme.withAlpha(Theme.text, 0.86)
                font.pixelSize: Settings.fontSize + 2
            }
            ShellText {
                anchors.verticalCenter: parent.verticalCenter
                text: _fslot.temp
                color: Theme.text
                font.pixelSize: Settings.fontSize + 1
            }
            ShellText {
                anchors.verticalCenter: parent.verticalCenter
                visible: _fslot._stacked
                text: _fslot.low
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontSize
            }
        }
        ShellText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: _fslot.chanceLine
            text: _fslot.chance > 0 ? _fslot.chance + "%" : " "
            color: Theme.accentInk
            font.pixelSize: Settings.fontSize
        }
    }

    FloatingPopupCard {
        id: card
        win: win
        open: CalendarState.open
        anchorX: CalendarState.effectiveAnchorX
        anchorWidth: CalendarState.effectiveAnchorWidth

        readonly property int  _preferredCell: Metrics.rowHeightFor(40)
        // leave room for both card insets on portrait outputs and at large interface sizes
        readonly property int  cell: Math.max(4, Math.min(_preferredCell,
            Metrics.snap4Down((winW - 2 * (_minX + pad) - weekCol) / 7)))
        // on a small laptop's screen lower rows leave a notification room under the card
        readonly property bool _shortScreen: win.screen !== null && win.screen.height < 800
        // tighten the rows first, then scroll if the text and day targets still need more room
        readonly property real _gridRoom: heightLimit - pad * 2 - _gridWrap.y
            - (_events.visible ? _col.spacing + _events.height : 0)
            - (_weather.visible ? _col.spacing + _weather.height : 0)
        readonly property int  rowH:     Math.max(Metrics.snap4Up((Settings.fontSize + 2) * 1.5),
            Math.min(_shortScreen ? Metrics.rowHeightFor(32) : _preferredCell, Metrics.snap4Down(_gridRoom / _rowCount)))
        readonly property int  pad:      16
        // a multiple of 4: each day square sits 2 px into its cell, and off that grid every one lands half an output pixel
        // out at 1.25. It widens with the header's type, which grew to 3 px from the rule above 115%
        readonly property int  weekCol:  ShellSettings.calendarWeekNumbers
            ? Metrics.snap4Up(Math.max(28, Math.ceil(_weekHeadMetrics.advanceWidth) + 12)) : 0
        TextMetrics {
            id: _weekHeadMetrics
            font.family: Settings.font
            font.pixelSize: Settings.fontLabel
            font.weight: Font.Medium
            text: "WK"
        }
        readonly property int  gridW:    weekCol + cell * 7
        readonly property int  panelW:   Metrics.snap4Up(gridW + pad * 2)
        naturalHeight: Metrics.snap4Up(_col.implicitHeight + card.pad * 2)
        readonly property bool _needsScroll: naturalHeight > heightLimit
        on_NeedsScrollChanged: {
            Scroll.resetControl("calendar")
            if (!_needsScroll) _viewport.scrollToTop()
        }

        property int dispYear:  2000
        property int dispMonth: 0
        property int shownYear:  2000
        property int shownMonth: 0
        property int navDir:     0
        property var _locale: Qt.locale()

        // "today" captured fresh on each open — the card persists, so a readonly `new Date()` binding would freeze at first build and highlight the wrong day forever
        property int    _todayY:      -1
        property int    _todayM:      -1
        property int    _todayD:      -1
        property string todayWeekday: ""

        readonly property int _lead: CalendarState.leadingDays(shownYear, shownMonth)
        readonly property int _daysThis: new Date(shownYear, shownMonth + 1, 0).getDate()
        readonly property int _todayCell:
            (_todayY === shownYear && _todayM === shownMonth) ? _lead + _todayD - 1 : -1
        readonly property bool _hasEvents: CalendarEvents.available && Object.keys(CalendarEvents.byDay).length > 0
        property int _pickedDay: 0
        // the day to pick once the month being turned to is drawn
        property int _nextPick: 0
        readonly property int _nowMinute: DateTime.minuteSample.getHours() * 60 + DateTime.minuteSample.getMinutes()
        readonly property date _pickedDate: _pickedDay > 0 ? new Date(shownYear, shownMonth, _pickedDay)
            : new Date(_todayY, _todayM, _todayD)
        // six weeks for every month, as GtkCalendar and GNOME Shell do: a four or five week month resized the card,
        // which under a bottom bar moved the arrows out from under the pointer
        readonly property int _rowCount: 6
        // the target month, not the drawn one: fast scrolling keeps the grid mid-swap, and the label must not freeze with it
        readonly property string monthLabel: card.monthName + " " + card.dispYear
        // standalone, not the "MMMM" format form: some locales decline the month inside a date
        readonly property string monthName: card._monthName(dispMonth)
        readonly property bool onTodayMonth: dispYear === _todayY && dispMonth === _todayM
        // the header names the picked day and how far off it is, or else today
        readonly property int _daysOff: _pickedDay > 0
            ? Math.round((_pickedDate - new Date(_todayY, _todayM, _todayD)) / 86400000) : 0
        readonly property string _offLabel: _daysOff === 0 ? "" : _daysOff === 1 ? "tomorrow" : _daysOff === -1 ? "yesterday"
            : _daysOff > 0 ? "in " + _daysOff + " days" : -_daysOff + " days ago"
        readonly property string _weekLabel: ShellSettings.calendarWeekNumbers && _todayD > 0
            ? "Week " + CalendarState.weekOf(_pickedDate) : ""
        // today's month stands right below it, unless the calendar shows another one
        readonly property string dayCaption: _todayM < 0 ? "" : [_daysOff !== 0 || !onTodayMonth ? card._monthName(_pickedDate.getMonth()) : "",
            _weekLabel, _offLabel].filter(text => text.length > 0).join(" · ")

        function _monthName(month: int): string {
            return card._locale.standaloneMonthName(month, Locale.LongFormat)
        }

        function _dayName(at: real, format: int): string {
            return card._locale.standaloneDayName(new Date(at).getDay(), format)
        }

        function _chanceWords(chance: int): string { return chance > 0 ? ", " + chance + "% chance" : "" }

        function _dateLabel(day: date): string {
            return day.toLocaleDateString(card._locale, "dddd, d MMMM yyyy")
        }

        function _dateForCell(index: int): var {
            return new Date(card.shownYear, card.shownMonth, index - card._lead + 1)
        }

        function _activateDay(index: int): void {
            if (!CalendarState.open || _gridSwap.running || index < 0 || index >= card._rowCount * 7) return
            const date = card._dateForCell(index)
            if (date.getFullYear() === card.shownYear && date.getMonth() === card.shownMonth) {
                // today is what shows with nothing picked, except its events once they are over
                const plain = index === card._todayCell && (CalendarEvents.eventsOn(date).length === 0
                    || CalendarEvents.busyFrom(date, card._nowMinute).getTime() === date.getTime())
                card._pickedDay = plain || card._pickedDay === date.getDate() ? 0 : date.getDate()
                return
            }
            card._go(date.getFullYear(), date.getMonth(), index < card._lead ? -1 : 1, date.getDate())
        }

        // the grid is one stop for Tab, at the day the keys were last on, and the arrows walk its days
        property int _keyCell: -1
        readonly property int _tabCell: _keyCell >= 0 ? _keyCell : _pickedDay > 0 ? _lead + _pickedDay - 1
            : _todayCell >= 0 ? _todayCell : _lead
        function _focusDay(index: int): bool {
            const cell = index < 0 ? null : _dayCells.itemAt(index)
            if (cell) cell.forceActiveFocus(Qt.TabFocusReason)
            return cell !== null
        }

        function _weekForRow(r: int): int {
            return CalendarState.weekForRow(card.shownYear, card.shownMonth, r)
        }

        function _readToday(t: date): void {
            _todayY = t.getFullYear(); _todayM = t.getMonth(); _todayD = t.getDate()
            todayWeekday = card._locale.standaloneDayName(t.getDay(), Locale.LongFormat)
        }
        function _snapToday(): void {
            card._readToday(new Date())
            dispYear  = _todayY; dispMonth  = _todayM
            shownYear = _todayY; shownMonth = _todayM
            _gridSwap.stop(); _grid.opacity = 1; _grid.xOff = 0
            card._keyCell = -1
        }
        function _go(y: int, m: int, dir: int, pick = 0): void {
            if (!CalendarState.open) return
            card._nextPick = pick
            if (pick === 0) card._pickedDay = 0
            navDir = dir
            dispYear = y; dispMonth = m
            if (ShellSettings.reduceMotion) { card._settleMonth(); return }
            // a restart per wheel notch never reaches the swap; a running one takes the latest month at its midpoint
            if (!_gridSwap.running) _gridSwap.restart()
        }
        function _drawMonth(): void {
            const onDays = card._keyCell >= 0 && _dayCells.itemAt(card._keyCell).activeFocus
            shownYear = dispYear
            shownMonth = dispMonth
            if (card._nextPick > 0) card._pickedDay = card._nextPick
            card._nextPick = 0
            card._keyCell = -1
            // the keys go with the day they picked, or to where the new month starts
            if (onDays) card._focusDay(card._tabCell)
            card._requestEvents()
        }
        function _settleMonth(): void {
            _gridSwap.stop()
            card._drawMonth()
            _grid.opacity = 1
            _grid.xOff = 0
        }
        function _step(delta: int): void {
            let m = dispMonth + delta, y = dispYear
            while (m < 0)  { m += 12; y-- }
            while (m > 11) { m -= 12; y++ }
            _go(y, m, delta < 0 ? -1 : 1)
        }
        function _goToday(): void {
            card._pickedDay = 0
            const cur = dispYear * 12 + dispMonth
            const tgt = card._todayY * 12 + card._todayM
            if (tgt === cur) return
            _go(card._todayY, card._todayM, tgt > cur ? 1 : -1)
        }
        function _syncToday(t: date): void {
            const following = card.onTodayMonth
            const previous = card._todayY * 12 + card._todayM
            card._readToday(t)
            if (card.onTodayMonth && card._pickedDay === card._todayD) card._pickedDay = 0
            if (following && !card.onTodayMonth) card._go(card._todayY, card._todayM,
                card._todayY * 12 + card._todayM > previous ? 1 : -1)
        }
        Connections {
            target: CalendarState
            function onOpenChanged() {
                if (CalendarState.open) {
                    _viewport.scrollToTop()
                    // not as it closes: the day left would jump to today in the fade
                    card._pickedDay = card._nextPick = 0
                    card._snapToday()
                    card.forceActiveFocus()
                    card._requestEvents()
                    card._requestWeather()
                } else {
                    _gridSwap.stop()
                    Scroll.resetControl("calendar")
                }
            }
        }
        Connections {
            target: ShellSettings
            function onReduceMotionChanged(): void {
                if (ShellSettings.reduceMotion) card._settleMonth()
            }
        }
        Connections {
            target: DateTime
            enabled: CalendarState.open
            function onMinuteSampleChanged() {
                const t = DateTime.minuteSample
                if (card._todayY === t.getFullYear() && card._todayM === t.getMonth()
                        && card._todayD === t.getDate()) return
                card._syncToday(t)
                card._requestWeather()
            }
        }
        // the popup loads on its first open, after that open edge has passed: it takes the keys here instead
        Component.onCompleted: {
            card._snapToday()
            if (CalendarState.open) card.forceActiveFocus()
            card._requestEvents()
            card._requestWeather()
        }
        Connections {
            target: CalendarEvents
            function onAvailableChanged() { if (CalendarEvents.available) card._requestEvents() }
        }
        function _requestEvents(): void {
            if (CalendarState.open && CalendarEvents.available)
                CalendarEvents.request(card._dateForCell(0), card._dateForCell(card._rowCount * 7 - 1))
        }
        function _requestWeather(): void {
            if (ShellSettings.weatherEnabled) Weather.request(false)
        }

        SequentialAnimation {
            id: _gridSwap
            onFinished: if (CalendarState.open && (card.shownYear !== card.dispYear
                    || card.shownMonth !== card.dispMonth)) _gridSwap.restart()
            ParallelAnimation {
                NumberAnimation { target: _grid; property: "opacity"; to: 0;                duration: Motion.pageOut; easing.type: Easing.InCubic }
                NumberAnimation { target: _grid; property: "xOff";    to: -card.navDir * 14; duration: Motion.pageOut; easing.type: Easing.InCubic }
            }
            ScriptAction {
                script: {
                    card._drawMonth()
                    _grid.xOff = card.navDir * 14
                }
            }
            ParallelAnimation {
                NumberAnimation { target: _grid; property: "opacity"; to: 1; duration: Motion.pageIn; easing.type: Easing.OutCubic }
                NumberAnimation { target: _grid; property: "xOff";    to: 0; duration: Motion.pageIn; easing.type: Easing.OutQuart }
            }
        }

        width:  panelW

        function _navigateKey(key: int, modifiers: int): bool {
            if (!CalendarState.open || (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                return false
            const shift = (modifiers & Qt.ShiftModifier) !== 0
            if (key === Qt.Key_Home && !shift) {
                card._goToday()
                return true
            }
            if (key !== Qt.Key_PageUp && key !== Qt.Key_PageDown) return false
            card._step((key === Qt.Key_PageUp ? -1 : 1) * (shift ? 12 : 1))
            return true
        }
        Keys.onPressed: (e) => {
            if (card._navigateKey(e.key, e.modifiers)) e.accepted = true
            else card.stepFocus(e)
        }

        WheelHandler {
            enabled: CalendarState.open && !card._needsScroll
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (e) => {
                const n = Scroll.processControlWheel(e, "calendar")
                if (n !== 0) card._step(-n)
            }
        }

        ShellFlickable {
            id: _viewport
            y: card.pad
            width: card.width
            height: Math.max(0, card.height - card.pad * 2)
            contentWidth: width
            contentHeight: _col.implicitHeight
            followFocusOnLayout: true
            interactive: card.open && card._needsScroll
        }

        MenuScrollThumb {
            list: _viewport
            shown: card.open && card._needsScroll
            rightInset: 5
            trackInset: 4
        }

        Column {
            id: _col
            parent: _viewport.contentItem
            x: Math.round((card.panelW - card.gridW) / 2)
            width: card.gridW
            spacing: 6

            // the bell beside the clock asks for the click that opens this card, so what was missed comes first. With
            // nothing missed it is the quiet way back to a notification dismissed too soon
            Item {
                id: _missedRow
                // held as the card closes: History marks everything seen as it opens, and the row went from under the fade.
                // Delayed, as the two change in one turn
                property var held: ({ count: 0, apps: "", kept: 0 })
                Binding {
                    target: _missedRow
                    property: "held"
                    when: CalendarState.open
                    delayed: true
                    restoreMode: Binding.RestoreNone
                    // who it was, not on a shared screen
                    value: ({ count: Notifications.silencingActive ? 0 : Notifications.missedShown,
                        apps: Compositor.screenSharing ? "" : Notifications.missedApps, kept: Notifications.historyCount })
                }
                function openHistory(keyboard: bool): void {
                    if (!CalendarState.open) return
                    MenuState.keyboardEntry = keyboard
                    MenuState.showTabAt(MenuState.recentTab, CalendarState.anchorSource, CalendarState.triggerScreen)
                }
                readonly property bool missed: held.count > 0
                visible: held.kept > 0
                // the fill and the ring hang into the margin, so the bell and not they line up with the grid
                x: -8
                width: parent.width + 16
                height: Metrics.rowHeightFor(36)

                Accessible.role: Accessible.Button
                Accessible.name: !missed ? held.kept + (held.kept === 1 ? " notification" : " notifications") + " in history"
                    : held.count + (held.count === 1 ? " missed notification" : " missed notifications")
                        + (held.apps.length > 0 ? ": " + held.apps : "")
                Accessible.description: "Open notification history"
                Accessible.focusable: visible && CalendarState.open
                Accessible.onPressAction: _missedRow.openHistory(false)
                KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: _missedRow.openHistory(true) }
                HoverHandler { id: _missedH; enabled: CalendarState.open; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: _missedTap; onTapped: _missedRow.openHistory(false) }

                HoverFill {
                    anchors.fill: parent
                    hovered: _missedH.hovered
                    pressed: _missedTap.pressed
                }
                ShellText {
                    id: _missedGlyph
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: _missedRow.missed ? "󱅫" : "󰂚"
                    color: _missedRow.missed ? Theme.accentInk : Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize + 4
                }
                ShellText {
                    id: _missedCount
                    anchors.left: _missedGlyph.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: _missedRow.missed ? _missedRow.held.count + " missed" : "Notifications"
                    color: _missedRow.missed || _missedH.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.80)
                    font.pixelSize: Settings.fontSize + 2
                }
                ShellText {
                    anchors.left: _missedCount.right
                    anchors.right: _missedMore.left
                    anchors.margins: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: _missedRow.missed ? _missedRow.held.apps : String(_missedRow.held.kept)
                    horizontalAlignment: _missedRow.missed ? Text.AlignLeft : Text.AlignRight
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                }
                ShellText {
                    id: _missedMore
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰅂"
                    color: _missedH.hovered ? Theme.text : Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize + 2
                }
            }

            Divider {
                visible: _missedRow.visible
                width: parent.width
            }

            Item {
                width: parent.width
                height: Metrics.rowHeightFor(48)

                Item {
                    id: _todayButton
                    // the pill hangs into the margin so the numeral, not the fill, lines up with the grid;
                    // and it is the pill, not the row: a full-width hit area lights the narrow fill from 200px away
                    x: -8
                    width: _todayContent.width + 16
                    height: parent.height

                    Accessible.role: Accessible.Button
                    Accessible.name: card._daysOff === 0 ? "Today" : "Return to today"
                    Accessible.description: card._todayD < 0 ? "" : [card._dateLabel(card._pickedDate), card._weekLabel, card._offLabel]
                        .filter(text => text.length > 0).join(", ")
                    readonly property bool canReturn: CalendarState.open && (!card.onTodayMonth || card._pickedDay > 0)
                    Accessible.focusable: _todayButton.canReturn || (CalendarState.open && _todayButton.activeFocus)
                    Accessible.onPressAction: card._goToday()
                    KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }
                    HoverHandler { id: _todayH; enabled: _todayButton.canReturn; cursorShape: Qt.PointingHandCursor }
                    TapHandler   { id: _todayTap; enabled: _todayButton.canReturn; onTapped: card._goToday() }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusControl
                        antialiasing: true
                        color: _todayTap.pressed ? Theme.withAlpha(Theme.accent, 0.13)
                            : _todayH.hovered ? Theme.withAlpha(Theme.subtext, 0.12)
                            : "transparent"
                        ColorFade on color {}
                    }

                    Row {
                        id: _todayContent
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 11

                        ShellText {
                            id: _todayNumber
                            anchors.verticalCenter: parent.verticalCenter
                            // room for two digits: the words beside it stay put from day to day
                            width: Math.max(implicitWidth, Math.ceil(_twoDigits.advanceWidth))
                            text: card._todayD < 0 ? "" : card._pickedDate.getDate()
                            color: card._daysOff === 0 ? Theme.accentInk : Theme.text
                            font.pixelSize: Settings.fontSize + 20; font.weight: Font.DemiBold
                            TextMetrics { id: _twoDigits; font: _todayNumber.font; text: "30" }
                        }
                        Column {
                            width: Math.max(0, Math.min(Math.max(_todayDayLabel.implicitWidth, _todayCaptionLabel.implicitWidth),
                                _todayButton.parent.width - _todayNumber.width - _todayContent.spacing - 8))
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            ShellText {
                                id: _todayDayLabel
                                width: parent.width
                                elide: Text.ElideRight
                                text: card._daysOff === 0 ? card.todayWeekday : card._dayName(card._pickedDate.getTime(), Locale.LongFormat)
                                color: _todayH.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.9)
                                font.pixelSize: Settings.fontSize + 6; font.weight: Font.DemiBold
                                ColorFade on color {}
                            }
                            ShellText {
                                id: _todayCaptionLabel
                                width: parent.width
                                elide: Text.ElideRight
                                text: card.dayCaption
                                color: Theme.menuTextDetail
                                font.pixelSize: Settings.fontSize
                            }
                        }
                    }
                }
            }

            Divider {
                width: parent.width
            }

            Item {
                id: _navRow
                width: parent.width
                height: Metrics.rowHeightFor(34)
                // the 14 px inset is half an output pixel at 1.25, and the round arrow buttons drew soft-edged there.
                // Snapped here, not in IconButton: inside an already snapped row the menu's buttons would move twice
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                transform: PixelSnap { item: _navRow; dpr: _navRow._dpr }

                IconButton {
                    id: _prevButton
                    enabled: CalendarState.open
                    buttonSize: Metrics.rowHeightFor(32)
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰅁"
                    accessibleName: "Previous month"
                    onTriggered: card._step(-1)
                }

                Item {
                    id: _monthButton
                    anchors.centerIn: parent
                    readonly property real _room: Math.max(0,
                        parent.width - _prevButton.width - _nextButton.width - 8)
                    readonly property real _textRoom: Math.max(0, _room - 20)
                    // centre over the day columns whenever the navigation arrows leave enough room
                    anchors.horizontalCenterOffset: Math.max(0, Math.min(Math.round(card.weekCol / 2),
                        Math.floor((_room - width) / 2)))
                    width: Math.min(_room, _monthRow.width + 20)
                    height: Metrics.rowHeightFor(32)

                    Accessible.role: Accessible.Button
                    Accessible.name: "Return to current month"
                    Accessible.description: "Showing " + card.monthLabel
                    Accessible.focusable: CalendarState.open && width > 0 && (!card.onTodayMonth || _monthButton.activeFocus)
                    Accessible.onPressAction: card._goToday()
                    KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }
                    HoverHandler { id: _mH; enabled: CalendarState.open && !card.onTodayMonth; cursorShape: Qt.PointingHandCursor }
                    TapHandler   { id: _mT; enabled: CalendarState.open && !card.onTodayMonth; onTapped: card._goToday() }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusControl
                        antialiasing: true
                        color: _mT.pressed ? Theme.withAlpha(Theme.accent, 0.13)
                            : _mH.hovered ? Theme.withAlpha(Theme.subtext, 0.12)
                            : "transparent"
                        ColorFade on color {}
                    }

                    Row {
                        id: _monthRow
                        anchors.centerIn: parent
                        spacing: 6

                        ShellText {
                            anchors.baseline: _yLabel.baseline
                            // a long localized name gives way to the arrows rather than running under them
                            width: Math.min(implicitWidth, Math.max(0,
                                _monthButton._textRoom - _monthRow.spacing - _yLabel.width))
                            visible: width > 0
                            elide: Text.ElideRight
                            text: card.monthName
                            color: _mH.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.9)
                            font.pixelSize: Settings.fontSize + 2; font.weight: Font.DemiBold
                            ColorFade on color {}
                        }
                        ShellText {
                            id: _yLabel
                            width: Math.min(implicitWidth, _monthButton._textRoom)
                            visible: width > 0
                            elide: Text.ElideRight
                            text: Qt.formatDateTime(new Date(card.dispYear, card.dispMonth, 1), "yyyy")
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize + 2
                        }
                    }
                }

                IconButton {
                    id: _nextButton
                    enabled: CalendarState.open
                    buttonSize: Metrics.rowHeightFor(32)
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰅂"
                    accessibleName: "Next month"
                    onTriggered: card._step(1)
                }
            }

            // the header labels the grid, so it sits nearer to it than to the month row above
            Item { width: parent.width; height: 2 }

            Row {
                width: parent.width
                Item {
                    visible: ShellSettings.calendarWeekNumbers
                    width: card.weekCol; height: 20
                    ShellText {
                        anchors.centerIn: parent
                        text: "Wk"
                        color: Theme.menuTextDetail
                        font.pixelSize: Settings.fontLabel
                        font.weight: Font.Medium; font.capitalization: Font.AllUppercase
                    }
                }
                Repeater {
                    model: 7
                    delegate: Item {
                        id: dayHdr
                        required property int index
                        readonly property int weekday: CalendarState.weekdayAt(index)
                        readonly property bool weekend: CalendarState.isWeekend(dayHdr.weekday)
                        width: card.cell; height: 20
                        Accessible.role: Accessible.StaticText
                        Accessible.name: card._locale.standaloneDayName(dayHdr.weekday, Locale.LongFormat)
                        ShellText {
                            anchors.centerIn: parent
                            width: parent.width - 4
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: CalendarState.weekdayLabelFor(dayHdr.weekday, card._locale)
                            color: dayHdr.weekend ? Theme.menuTextDetail : Theme.subtext
                            font.pixelSize: Settings.fontLabel
                            font.weight: Font.Medium; font.capitalization: Font.AllUppercase
                        }
                    }
                }
            }

            Item {
                id: _gridWrap
                width: parent.width
                height: card._rowCount * card.rowH
                clip: true

                Column {
                    visible: ShellSettings.calendarWeekNumbers
                    x: 0
                    width: card.weekCol
                    opacity: _grid.opacity
                    Repeater {
                        model: card._rowCount
                        delegate: Item {
                            id: _weekRow
                            required property int index
                            width: card.weekCol
                            height: card.rowH
                            ShellText {
                                anchors.centerIn: parent
                                text: card._weekForRow(_weekRow.index)
                                color: _weekRow.index === Math.floor(card._todayCell / 7)
                                    ? Theme.accentInk : Theme.menuTextDetail
                                font.pixelSize: Settings.fontLabel
                                font.weight: Font.Medium
                            }
                        }
                    }
                }

                Divider {
                    visible: ShellSettings.calendarWeekNumbers
                    x: card.weekCol - width
                    y: 0
                    vertical: true
                    height: parent.height
                }

                Grid {
                    id: _grid
                    property real xOff: 0
                    x: card.weekCol + xOff
                    width: card.cell * 7
                    columns: 7
                    // one texture for the whole grid while it slides, not a re-raster per cell
                    layer.enabled: _gridSwap.running && !ShellSettings.reduceMotion

                    Repeater {
                        id: _dayCells
                        model: card._rowCount * 7
                        delegate: Item {
                            id: _dayCell
                            required property int index

                            readonly property bool cur:   index >= card._lead && index < card._lead + card._daysThis
                            readonly property bool today: index === card._todayCell
                            readonly property var date: card._dateForCell(index)
                            readonly property int dayNum: date.getDate()
                            readonly property bool marked: card._hasEvents && CalendarEvents.eventsOn(date).length > 0
                            readonly property bool picked: cur && dayNum === card._pickedDay
                            readonly property bool tight: marked && Math.min(width, height) < Settings.fontSize + 18

                            width: card.cell; height: card.rowH

                            readonly property bool _live: CalendarState.open && !_gridSwap.running

                            Accessible.role: Accessible.Button
                            Accessible.name: card._dateLabel(_dayCell.date)
                            Accessible.description: !_dayCell.cur
                                ? "Show " + card._monthName(_dayCell.date.getMonth()) + " " + _dayCell.date.getFullYear()
                                : _dayCell.today ? "Today" : _dayCell.picked ? "Selected" : _dayCell.marked ? "Show events" : ""
                            Accessible.focusable: CalendarState.open
                            Accessible.onPressAction: card._activateDay(_dayCell.index)
                            onActiveFocusChanged: if (activeFocus) card._keyCell = index
                            Keys.onLeftPressed: card._focusDay(_dayCell.index - 1)
                            Keys.onRightPressed: card._focusDay(_dayCell.index + 1)
                            KeyboardFocus {
                                id: _dayKeys
                                interactive: CalendarState.open && card._tabCell === _dayCell.index
                                listNavigation: true
                                customNavigation: true
                                // past the first or the last week, on to what stands above or below the grid
                                onNavigated: direction => { if (!card._focusDay(_dayCell.index + 7 * direction)) _dayKeys.moveFocus(direction) }
                                onActivated: card._activateDay(_dayCell.index)
                            }
                            HoverHandler {
                                id: _dayH
                                enabled: _dayCell._live
                                cursorShape: Qt.PointingHandCursor
                            }
                            TapHandler {
                                id: _dayTap
                                enabled: _dayCell._live
                                onTapped: card._activateDay(_dayCell.index)
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.max(0, Math.min(card.cell, card.rowH) - (_dayCell.tight ? 0 : 4))
                                height: width; radius: Theme.radiusControl
                                antialiasing: true
                                color: _dayCell.today ? Theme.accent
                                    : _dayTap.pressed
                                        ? Theme.withAlpha(Theme.accent, 0.14)
                                    : (_dayH.hovered
                                        ? Theme.withAlpha(Theme.subtext, 0.10)
                                        : "transparent")
                                // not while the month changes: today's place kept its mark for a moment under another month's day
                                ColorFade on color { gate: _dayCell._live }

                                ShellText {
                                    anchors.centerIn: parent
                                    text: _dayCell.dayNum
                                    color: _dayCell.today ? Theme.background
                                         : _dayCell.cur   ? Theme.withAlpha(Theme.text, 0.9)
                                         :                  Theme.menuTextQuiet
                                    font.pixelSize: Settings.fontSize + 2
                                    font.weight: _dayCell.today ? Font.DemiBold : Font.Normal
                                }

                                Rectangle {
                                    visible: _dayCell.marked
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: _dayCell.tight ? 0 : 4
                                    width: 4; height: 4; radius: 2
                                    color: _dayCell.today ? Theme.background : _dayCell.cur ? Theme.accent : Theme.menuTextQuiet
                                }
                                Loader {
                                    anchors.fill: parent
                                    active: _dayCell.picked
                                    sourceComponent: OutlineBorder {
                                        radius: Theme.radiusControl
                                        outlineColor: Theme.accent
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Column {
                id: _events
                // with no day picked: today's, or what comes next once nothing is left of it
                readonly property date day: card._pickedDay > 0 || !card._hasEvents ? card._pickedDate
                    : CalendarEvents.busyFrom(card._pickedDate, card._nowMinute)
                readonly property bool today: Qt.formatDate(day, "yyyyMMdd") === Qt.formatDate(new Date(card._todayY, card._todayM, card._todayD), "yyyyMMdd")
                readonly property bool tomorrow: day.getTime() === new Date(card._todayY, card._todayM, card._todayD + 1).getTime()
                readonly property int _minute: today ? card._nowMinute : -1
                readonly property var entries: card._hasEvents ? CalendarEvents.eventsOn(day) : []
                property bool all: false
                readonly property var shown: entries.length > 4 && !all ? CalendarEvents.nextThree(entries, _minute) : entries
                readonly property real _day: day.getTime()
                on_DayChanged: all = false
                Connections { target: CalendarState; function onOpenChanged() { if (CalendarState.open) _events.all = false } }
                readonly property int lineH: Metrics.rowHeightFor(28)
                visible: entries.length > 0
                width: parent.width
                Accessible.role: Accessible.StaticText
                Accessible.name: !_events.visible ? "" : card._dateLabel(_events.day) + ". "
                    + _events.entries.map(e => SafeText.singleLineText(DateTime.retimed(e.time) + " " + e.title)).join(". ")

                ShellText {
                    width: parent.width
                    height: _events.lineH
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: _events.today ? "Today" : _events.tomorrow ? "Tomorrow"
                        : card._dayName(_events.day.getTime(), Locale.LongFormat) + ", "
                            + DateTime.formatDate(_events.day, DateTime.monthDayFormat)
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                }
                Repeater {
                    model: _events.shown
                    delegate: Item {
                        id: _event
                        required property var modelData
                        readonly property bool over: modelData.end >= 0 && modelData.end <= _events._minute
                        width: _events.width
                        height: _events.lineH
                        ShellText {
                            id: _time
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            width: Math.min(implicitWidth, parent.width / 2)
                            text: SafeText.singleLineText(DateTime.retimed(_event.modelData.time))
                            textFormat: Text.PlainText
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize
                            elide: Text.ElideRight
                        }
                        ShellText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, parent.width - _time.width - 8)
                            text: SafeText.singleLineText(_event.modelData.title)
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            elide: Text.ElideRight
                            color: _event.over ? Theme.menuTextDetail : Theme.text
                            font.pixelSize: Settings.fontSize + 2
                        }
                    }
                }
                Item {
                    visible: _events.entries.length > _events.shown.length
                    width: parent.width
                    height: _events.lineH
                    Accessible.role: Accessible.Button
                    Accessible.name: "Show all " + _events.entries.length + " events"
                    Accessible.focusable: visible && CalendarState.open
                    Accessible.onPressAction: _events.all = true
                    KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }
                    HoverHandler { id: _moreH; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: _events.all = true }
                    ShellText {
                        height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        text: "and " + (_events.entries.length - _events.shown.length) + " more"
                        color: _moreH.hovered ? Theme.text : Theme.menuTextDetail
                        font.pixelSize: Settings.fontSize
                    }
                }
            }

            // today's weather once it arrives: the grid never waits on the network, and the card's height glide brings the row in
            Item {
                id: _weather
                readonly property bool shown: ShellSettings.weatherEnabled
                    && (Weather.hasData || Weather.failed)
                readonly property bool retry: _weather.shown && Weather.failed && !Weather.loading
                // the next hours under today's reading; shown checks the setting first, so nothing here creates the service
                readonly property bool forecast: _weather.shown && Weather.hasData && Weather.upcomingHours.length > 0
                // and the days after today under them
                readonly property bool outlook: _weather.shown && Weather.hasData && Weather.upcomingDays.length > 0
                readonly property int lineH: Metrics.rowHeightFor(44)
                // lines of text grow more than one row does, so each strip takes its columns' height
                readonly property int stripH: Metrics.snap4Up(_hours.height + 8)
                readonly property int daysH: Metrics.snap4Up(_days.y - _daysTop + _days.height)
                readonly property int _daysTop: _weather.lineH + (_weather.forecast ? _weather.stripH : 0)
                visible: _weather.shown
                width: parent.width
                height: _weather.shown ? _weather.lineH + (_weather.forecast ? _weather.stripH : 0)
                    + (_weather.outlook ? _weather.daysH : 0) : 0

                Accessible.role: _weather.retry ? Accessible.Button : Accessible.StaticText
                Accessible.name: !_weather.shown ? ""
                    : Weather.hasData ? "Weather in " + Weather.place + ", " + Weather.temperature
                        + Weather.unit + ", " + Weather.condition + (Weather.turn.length > 0 ? ", " + Weather.turn : "") + ", high " + Weather.high
                        + ", low " + Weather.low + (Weather.failed
                            ? ". Previous reading. " + (Weather.loading ? "Updating" : Weather.failure + ". Retry") : "")
                        + (_weather.forecast ? ". Later, " + Weather.upcomingHours.map(h => Weather.hourLabel(h.hour, ShellSettings.clock12h)
                            + " " + h.temp + Weather.unit + " " + Weather.conditionFor(h.code) + card._chanceWords(h.chance)).join(", ") : "")
                        + (_weather.outlook ? ". Next days, " + Weather.upcomingDays.map(d => card._dayName(d.at, Locale.LongFormat)
                            + " " + Weather.conditionFor(d.code) + card._chanceWords(d.chance) + ", high " + d.high + ", low " + d.low).join("; ") : "")
                    : Weather.loading ? "Updating weather"
                    : "Weather unavailable, " + Weather.failure + ". Retry"
                Accessible.focusable: _weather.retry && CalendarState.open
                Accessible.onPressAction: if (_weather.retry) Weather.request(true)
                KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

                HoverHandler { id: _weatherH; enabled: _weather.retry; cursorShape: Qt.PointingHandCursor }
                TapHandler { enabled: _weather.retry; onTapped: Weather.request(true) }

                Divider {
                    width: parent.width
                }

                // off means the service is never created; a binding below would otherwise instantiate it
                Loader {
                    y: 4
                    width: parent.width
                    height: _weather.lineH - 4
                    active: ShellSettings.weatherEnabled
                    sourceComponent: Item {
                        ShellText {
                            id: _weatherGlyph
                            x: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.hasData && Weather.glyph.length > 0 ? Weather.glyph : "󰖐"
                            color: Weather.hasData ? Theme.withAlpha(Theme.text, 0.86)
                                : Theme.menuTextQuiet
                            font.pixelSize: Settings.fontSize + 8
                        }

                        ShellText {
                            id: _weatherTemp
                            anchors.left: _weatherGlyph.right
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Weather.hasData
                            text: Weather.temperature + "°"
                            color: Theme.text
                            font.pixelSize: Settings.fontSize + 6
                            font.weight: Font.DemiBold
                        }

                        ShellText {
                            id: _weatherRange
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Weather.hasData
                            text: "H " + Weather.high + "°  L " + Weather.low + "°"
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize
                        }

                        ShellText {
                            id: _weatherText
                            anchors.left: Weather.hasData ? _weatherTemp.right : _weatherGlyph.right
                            anchors.leftMargin: 8
                            anchors.right: Weather.hasData ? _weatherRange.left : parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            // the place only whole: "Partly cloudy · Los Ange…" spent the room on half a city, and
                            // Settings and the spoken name still say it
                            text: Weather.loading && Weather.failed ? "Updating…"
                                : Weather.hasData && Weather.failed ? Weather.ageText(DateTime.minuteSample.getTime()) + " · Retry"
                                : Weather.hasData
                                ? (_longLine.advanceWidth <= _weatherText.width ? Weather.longLine : Weather.shortLine)
                                : Weather.failure
                            color: _weatherH.hovered ? Theme.withAlpha(Theme.text, 0.92)
                                : Weather.failed && !Weather.loading ? Theme.warning
                                : Theme.menuTextDetail
                            font.pixelSize: Settings.fontSize
                            elide: Text.ElideRight
                            ColorFade on color {}
                            TextMetrics {
                                id: _longLine
                                font: _weatherText.font
                                text: Weather.longLine
                            }
                        }
                    }
                }

                Loader {
                    id: _hours
                    y: _weather.lineH
                    width: parent.width
                    active: _weather.forecast
                    sourceComponent: Row {
                        Repeater {
                            // a count, so a refresh with the same slots rebinds text instead of rebuilding columns
                            model: Weather.upcomingHours.length
                            delegate: ForecastSlot {
                                id: _hourSlot
                                required property int index
                                readonly property var hour: Weather.upcomingHours[_hourSlot.index] ?? null
                                width: Math.floor(_weather.width / Math.max(1, Weather.upcomingHours.length))
                                label: _hourSlot.hour ? Weather.hourLabel(_hourSlot.hour.hour, ShellSettings.clock12h) : ""
                                glyph: _hourSlot.hour ? Weather.glyphFor(_hourSlot.hour.code, _hourSlot.hour.isDay) : ""
                                temp: _hourSlot.hour ? _hourSlot.hour.temp + "°" : ""
                                chance: _hourSlot.hour?.chance ?? 0
                                chanceLine: Weather.upcomingHours.some(h => h.chance > 0)
                            }
                        }
                    }
                }

                // apart from the hours, or a day's name reads as the label of the hour above it
                Divider {
                    y: _weather._daysTop
                    width: parent.width
                    visible: _weather.forecast && _weather.outlook
                }
                Loader {
                    id: _days
                    y: _weather._daysTop + (_weather.forecast ? 8 : 4)
                    width: parent.width
                    active: _weather.outlook
                    sourceComponent: Row {
                        Repeater {
                            model: Weather.upcomingDays.length
                            delegate: ForecastSlot {
                                id: _daySlot
                                required property int index
                                readonly property var day: Weather.upcomingDays[_daySlot.index] ?? null
                                width: Math.floor(_weather.width / Math.max(1, Weather.upcomingDays.length))
                                label: _daySlot.day ? card._dayName(_daySlot.day.at, Locale.ShortFormat) : ""
                                glyph: _daySlot.day ? Weather.glyphFor(_daySlot.day.code, true) : ""
                                temp: _daySlot.day ? _daySlot.day.high + "°" : ""
                                low: _daySlot.day ? _daySlot.day.low + "°" : ""
                                chance: _daySlot.day?.chance ?? 0
                                chanceLine: Weather.upcomingDays.some(d => d.chance > 0)
                            }
                        }
                    }
                }
            }
        }
    }
}
