import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property var screen: null
    property bool compact: ShellSettings.barCompact
    property bool barActive: true
    readonly property bool _canInteract: root.enabled && root.visible && root.show && root.barActive && !Idle.isIdle
    readonly property bool _animatable: root.visible && root.barActive && !Idle.isIdle
    // the minute's roll is the bar's longest burst of frames at rest, and plays for nobody once the hands are off
    readonly property bool _digitsRoll: root._animatable && !Idle.unattended
    property real menuAnchorX: 0
    readonly property real menuAnchorWidth: Metrics.barSpanOf(root)
    readonly property int _horizontalPadding: Metrics.pillPadFor(compact)

    // a keybind opens with no trigger widget, so the state's fallback x has to stay fresh
    readonly property bool _anchorFallbackBar: !!root.screen && root.screen.name === Monitors.overlayBarName

    function _syncMenuAnchor(): void {
        const along = Metrics.barAnchorOf(root)
        if (!isFinite(along)) return
        root.menuAnchorX = along
        if (root._anchorFallbackBar) CalendarState.anchorX = along
    }
    on_AnchorFallbackBarChanged: root._syncMenuAnchor()
    // reordering widgets or moving the bar rebuilds this clock under an open calendar, and the anchor it held drops:
    // the new one takes it back, as the workspace strip does for the menu. Unclaimed, the calendar closed 150 ms later
    function _reclaimCalendarAnchor(): void {
        if (!CalendarState.open || CalendarState.anchorSource !== null || !root.screen) return
        const target = CalendarState.triggerScreen
        if (target ? target.name === root.screen.name : root._anchorFallbackBar) CalendarState.adoptAnchor(root)
    }
    Connections {
        target: CalendarState
        // mapToItem sees no ancestor geometry, so the cached x is a stale layout pass by now
        function onOpenChanged() {
            if (!CalendarState.open || CalendarState.anchorSource !== null) return
            root._syncMenuAnchor()
            // a keybind's calendar is the clock's too, and so is the History opened from it
            root._reclaimCalendarAnchor()
        }
        function onAnchorSourceChanged() { root._reclaimCalendarAnchor() }
    }

    // a resize is read before the zone lays out around it, so a centred clock gaining or losing its
    // date put the open calendar half that width off. While it is open only afterAnimating measures,
    // once the frame is laid out. History opened here too: opening it folds the missed bell
    readonly property bool _anchoring: root._calendarOpen || (MenuState.open && MenuState.anchorSource === root)
    onXChanged: if (!root._anchoring) root._syncMenuAnchor()
    onYChanged: if (!root._anchoring) root._syncMenuAnchor()
    onWidthChanged: if (!root._anchoring) root._syncMenuAnchor()
    onHeightChanged: if (!root._anchoring) root._syncMenuAnchor()
    Component.onCompleted: {
        root._syncMenuAnchor()
        root._reclaimCalendarAnchor()
    }
    Connections {
        target: root.Window.window
        enabled: root._anchoring
        function onAfterAnimating() { root._syncMenuAnchor() }
    }

    readonly property bool mirrored: ShellSettings.barWidgetOrderLeftKeys.indexOf("clock") !== -1

    readonly property bool show: ShellSettings.barShowClock
    property real _showProgress: show ? 1.0 : 0.0
    readonly property bool layoutVisible: show || _showProgress > 0.001
    // a side bar stacks the hour over the minute, under the marks for what is on and over the day and the weather
    readonly property bool _stacked: Metrics.barVertical
    implicitWidth: root._stacked ? Metrics.barRowHeight
        : (_content.implicitWidth + root._horizontalPadding * 2) * _showProgress
    implicitHeight: root._stacked ? (_stack.implicitHeight + 8) * _showProgress : _content.implicitHeight
    visible: layoutVisible
    enabled: show
    opacity: _showProgress
    clip: _showProgress < 0.999

    MotionBehavior on _showProgress {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
    }

    // both switches before Weather is read: off, the service and its lookups are never created.
    // a failed refresh leaves the bar blank: the old reading has no room here to say it is old
    readonly property string _weather: ShellSettings.weatherEnabled && ShellSettings.clockShowWeather
        && Weather.hasData && !Weather.failed ? Weather.glyph + " " + Weather.temperature + "°" : ""

    readonly property bool _calendarOpen: CalendarState.open
        && (CalendarState.anchorSource === root
            || (CalendarState.anchorSource === null && root._anchorFallbackBar))
    readonly property bool _capturing: Capture.recording || Compositor.screenSharing
    readonly property string _captureGlyph: Capture.recording ? "󰑊" : "󱒃"
    readonly property bool _pressed: _tap.pressed
    readonly property bool _missed: Notifications.missedShown > 0
    readonly property string _missedText: Notifications.missedShown === 1 ? "1 missed notification"
        : Notifications.missedShown + " missed notifications"
    // what the marks stand for, in the order they stand in, the first one on show first
    readonly property var _modes: {
        const modes = []
        if (Capture.recording) modes.push("Click the red dot to stop")
        // a recording reads as a share too
        else if (Compositor.screenSharing) modes.push("Sharing screen")
        if (Notifications.presentationMode) modes.push("Presentation Mode")
        if (Idle.keepAwake) modes.push(Idle.keepAwakeUntil > 0 ? "Awake until " + DateTime.clockText(new Date(Idle.keepAwakeUntil)) : "Keep Awake")
        if (Notifications.dnd) modes.push("Do Not Disturb" + (Notifications.dndUntil > 0
            ? " until " + DateTime.clockText(new Date(Notifications.dndUntil)) : ""))
        else if (Notifications.effectiveDnd) modes.push("Quiet hours until " + DateTime.hourText(ShellSettings.dndTo))
        return modes
    }
    // who it was, not on a shared screen
    readonly property string _missedApps: root._missed && !Compositor.screenSharing ? Notifications.missedApps : ""
    readonly property string _marksText: [root._modes[0] ?? "", root._missedApps].filter(part => part.length > 0).join("  ")
    readonly property bool _hov: root.barActive && root.show
        && _hover.hovered && ShellSettings.barHoverHighlight
    readonly property color _cSub:   _hov ? Theme.mix(Theme.barSubtext, Theme.barAccent, 0.30) : Theme.barSubtext
    readonly property color _cText:  _hov ? Theme.mix(Theme.barText,    Theme.barAccent, 0.30) : Theme.barText
    readonly property color _cFaint: _hov ? Theme.mix(Theme.withAlpha(Theme.barText, 0.65), Theme.barAccent, 0.30)
                                          : Theme.withAlpha(Theme.barText, 0.65)
    readonly property color _cSec:   _hov ? Theme.mix(Theme.barAccent, Theme.barText, 0.22)
                                          : Theme.withAlpha(Theme.barAccent, 0.82)

    HoverHandler {
        id: _hover
        enabled: root._canInteract
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: {
            if (hovered) {
                if (!root._datePeek) _datePeekDelay.restart()
            } else {
                _datePeekDelay.stop()
                if (!root.holdOpen) root._datePeek = false
            }
        }
    }

    // the pointer is still over the clock's bar zone, so a revealed date waits for it to leave, as the pills' details do
    property bool holdOpen: false
    onHoldOpenChanged: if (!holdOpen && !_hover.hovered) root._datePeek = false
    property bool _datePeek: false
    readonly property bool _peeking: root._datePeek && (_hover.hovered || root.holdOpen) && root._canInteract
    readonly property bool _dateRevealed: root._peeking && ShellSettings.valuesOnHover

    on_CanInteractChanged: if (!root._canInteract) {
        _datePeekDelay.stop()
        root._datePeek = false
    }

    Timer {
        id: _datePeekDelay
        interval: Motion.pointerRest
        onTriggered: root._datePeek = true
    }

    function _openCalendar(): void {
        if (!root._canInteract) return
        root._syncMenuAnchor()
        CalendarState.toggleAt(root.menuAnchorX, root.screen, root)
    }

    HoverCap {
        implicitWidth: root._stacked ? root.implicitWidth : root.width
        hot: root._hov
        pressed: root._pressed
        selected: root._anchoring
        gate: root._animatable
    }

    // its line opens and closes: put there at once, it pushed the widgets before the clock a whole line up
    component StackMark: Item {
        id: _line
        property string glyph: ""
        // clear of the line above, and part of what glides
        property int gap: 0
        property alias color: _lineText.color
        property alias font: _lineText.font
        anchors.horizontalCenter: parent?.horizontalCenter
        property string _last: ""
        onGlyphChanged: if (_line.glyph.length > 0) _line._last = _line.glyph
        property real _open: _line.glyph.length > 0 ? 1 : 0
        MotionBehavior on _open { gate: root._animatable; NumberAnimation { duration: Motion.width; easing.type: Easing.OutCubic } }
        width: _lineText.implicitWidth
        height: Math.round((_line.gap + _lineText.implicitHeight) * _line._open)
        visible: _line._open > 0.001
        opacity: _line._open
        ShellText { id: _lineText; y: _line.gap; text: _line.glyph || _line._last }
    }

    Column {
        id: _stack
        visible: root._stacked
        anchors.centerIn: parent
        StackMark {
            id: _stackMark
            glyph: root._capturing ? root._captureGlyph : Notifications.presentationMode ? "󰐨" : Idle.keepAwake ? "󰅶" : ""
            color: root._capturing ? Theme.barError : root._cSub
        }
        // on a line of its own, as on a top bar: under Keep Awake it never said that something was missed
        StackMark {
            glyph: root._missed && !Notifications.silencingActive ? "󱅫" : Notifications.effectiveDnd ? "󰂛" : ""
            color: root._missed ? Theme.barAccentMark : root._cSub
        }
        // a Column places them: RollingText centres itself for a Row
        RollingText {
            anchors.verticalCenter: undefined
            anchors.horizontalCenter: parent.horizontalCenter
            tabularDigits: true
            text: DateTime.cachedHour
            color: root._cText
            animate: root._digitsRoll
        }
        RollingText {
            anchors.verticalCenter: undefined
            anchors.horizontalCenter: parent.horizontalCenter
            tabularDigits: true
            text: DateTime.cachedMinute
            color: root._cText
            animate: root._digitsRoll
        }
        RollingText {
            anchors.verticalCenter: undefined
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ShellSettings.showSeconds
            tabularDigits: true
            text: root._stacked && ShellSettings.showSeconds ? DateTime.cachedSeconds.slice(1) : ""
            color: root._cSec
            // a roll each second kept the whole bar drawing; on a top bar they change in one frame too
            animate: false
        }
        ShellText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ShellSettings.clock12h
            text: DateTime.cachedAmPm
            font.pixelSize: Settings.fontCaption
            color: root._cFaint
        }
        Item { width: 1; height: 4; visible: _stackDay.count > 0 }
        Repeater {
            id: _stackDay
            model: root._stacked && ShellSettings.clockShowDate ? ["ddd", "d"] : []
            ShellText {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: DateTime.formatDate(DateTime.minuteSample, modelData)
                font.pixelSize: Settings.fontCaption
                color: root._cSub
            }
        }
        // the temperature under its sky, as every reading here stands under its glyph
        StackMark {
            gap: 4
            glyph: root._stacked ? root._weather.split(" ")[0] : ""
            color: root._cSub
        }
        StackMark {
            glyph: root._stacked ? root._weather.split(" ")[1] ?? "" : ""
            color: root._cSub
            font.pixelSize: Settings.fontCaption
        }
    }

    Row {
        id: _content
        visible: !root._stacked
        x: root._horizontalPadding
        anchors.verticalCenter: parent.verticalCenter
        layoutDirection: root.mirrored ? Qt.RightToLeft : Qt.LeftToRight

        // the space sits on the side facing the date, which flips with the row
        CollapsingText {
            text:     root._weather.length === 0 ? ""
                : root.mirrored ? " " + root._weather : root._weather + " "
            color:    root._cSub
            animate:  root._animatable
            expanded: root._weather.length > 0
        }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            height:  _dateRow.implicitHeight
            // the day and date ease their own widths; easing their sum again stalls until they settle
            property real _shown: ShellSettings.clockShowDate || root._dateRevealed ? 1 : 0
            MotionBehavior on _shown {NumberAnimation { duration: Motion.width; easing.type: Easing.OutCubic } }
            width:   (_dateRow.implicitWidth + Metrics.clockDateGapFor(root.compact)) * _shown
            opacity: _shown
            visible: _shown > 0.001
            clip:    true

            Row {
                id: _dateRow
                anchors.verticalCenter: parent.verticalCenter
                x: root.mirrored ? parent.width - width : 0

                CollapsingText {
                    text:     DateTime.cachedDayName
                    color:    root._cSub
                    animate:  root._animatable
                    expanded: !ShellSettings.compactDate && !root.compact
                }
                RollingText {
                    text:    DateTime.cachedDateCore
                    color:   root._cSub
                    animate: root._animatable
                }
            }
        }

        // what the first mark means, and who was missed. On the date's side, where it opens away from the marks: between
        // them and the time it carried the red dot out from under the click that stops a recording
        CollapsingText {
            text:     root.mirrored ? "  " + root._marksText + " " : " " + root._marksText + "  "
            color:    root._cSub
            animate:  root._animatable
            expanded: root._peeking && root._marksText.length > 0
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter

            // red is for a screen being captured; a mode the user chose stays quiet. Silere's own recording shows
            // its length, and a click on it stops it
            CollapsingText {
                id: _captureMark
                text:     root._captureGlyph + (Capture.recording ? " " + Capture.elapsedText : "") + " "
                color:    Theme.barError
                animate:  root._animatable
                expanded: root._capturing
                tabularDigits: true
            }
            CollapsingText {
                text:     "󰐨 "
                color:    root._cSub
                animate:  root._animatable
                expanded: Notifications.presentationMode && !Compositor.screenSharing
            }
            CollapsingText {
                text:     "󰅶 "
                color:    root._cSub
                animate:  root._animatable
                expanded: Idle.keepAwake && !Notifications.presentationMode
            }
            CollapsingText {
                // Do Not Disturb's bell while popups are held back; once they are not, a badged one for what came meanwhile
                text:     root._missed && !Notifications.silencingActive ? "󱅫 " : "󰂛 "
                color:    root._missed ? Theme.barAccentMark : root._cSub
                animate:  root._animatable
                expanded: Notifications.effectiveDnd || root._missed
            }
            RollingText {
                tabularDigits: true
                // the 12-hour clock writes 1-9 unpadded; a two-digit reserve left a blank digit before them
                reserveText: ShellSettings.clock12h ? "0" : "00"
                horizontalAlignment: Text.AlignRight
                text:    DateTime.cachedHour
                color:   root._cText
                animate: root._digitsRoll
            }
            // figures, so it takes their "case" colon: the font's own sits on the x-height, a pixel under the digits' middle
            RollingText { text: ":"; tabularDigits: true; color: root._cText; animate: root._animatable }
            RollingText {
                tabularDigits: true
                reserveText: "00"
                horizontalAlignment: Text.AlignRight
                text:    DateTime.cachedMinute
                color:   root._cText
                animate: root._digitsRoll
            }
            CollapsingText {
                text:     DateTime.cachedSeconds
                color:    root._cSec
                animate:  root._animatable
                expanded: ShellSettings.showSeconds
                reserveText: ":00"
                tabularDigits: true
            }
            CollapsingText {
                text:     DateTime.cachedAmPm ? " " + DateTime.cachedAmPm : ""
                color:    root._cFaint
                animate:  root._animatable
                expanded: ShellSettings.clock12h
            }
        }
    }

    // the recording timer and the date need more room than the stacked clock has
    readonly property string sideName: Capture.recording ? "Recording " + Capture.elapsedText
        : DateTime.cachedWeekday + ", " + DateTime.cachedMonthDay
    readonly property string sideDetail: {
        const parts = root._modes.slice()
        if (root._missedApps.length > 0) parts.push("Missed " + root._missedApps)
        else if (root._missed) parts.push(root._missedText)
        return parts.join(" · ")
    }
    readonly property string accessibleName: "Clock, " + DateTime.cachedHour + ":" + DateTime.cachedMinute
        + (DateTime.cachedAmPm.length > 0 ? " " + DateTime.cachedAmPm : "")
        + ", " + DateTime.cachedWeekday + " " + DateTime.cachedMonthDay
        + (root._weather.length > 0 ? ", " + Weather.temperature + Weather.unit + " " + Weather.condition : "")
        + (Capture.recording ? ", Recording " + Capture.elapsedText
            : Compositor.screenSharing ? ", Sharing screen" : "")
        + (Notifications.presentationMode ? ", Presentation Mode" : "")
        + (Idle.keepAwake ? ", Keep Awake" : "")
        + (Notifications.effectiveDnd ? ", Do Not Disturb" : "")
        + (Notifications.dndUntil > 0 ? " until " + DateTime.clockText(new Date(Notifications.dndUntil)) : "")
        + (root._missed ? ", " + root._missedText : "") + (root._missedApps.length > 0 ? ": " + root._missedApps : "")
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.focusable: root._canInteract
    Accessible.onPressAction: root._openCalendar()
    KeyboardFocus { ringY: Metrics.barWidgetReach; ringHeight: height - 2 * Metrics.barWidgetReach; interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

    TapHandler {
        id: _tap
        enabled: root._canInteract
        gesturePolicy: TapHandler.ReleaseWithinBounds
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onTapped: (eventPoint, button) => {
            if (!root._canInteract) return
            // not "is the left one": a finger has no button
            if (button !== Qt.MiddleButton && button !== Qt.RightButton && Capture.recording) {
                const mark = root._stacked ? _stackMark : _captureMark
                const point = mark.mapFromItem(root, eventPoint.position)
                // the mark takes the full width of a side bar or the full height of a horizontal bar
                const along = root._stacked ? point.y : point.x
                if (along >= 0 && along < (root._stacked ? mark.height : mark.width)) {
                    Capture.toggleRecording()
                    return
                }
            }
            if (button !== Qt.MiddleButton) {
                // a double click opens once: a repeat tap may not close what the first opened, but it opens again what a
                // click on the bar closed between them (Hyprland's grab takes that click, so Qt counts the next a repeat)
                const shown = button === Qt.RightButton
                    ? MenuState.open && MenuState.activeTab === MenuState.recentTab : CalendarState.open
                if (_tap.tapCount !== 1 && shown) return
                // the missed bell sits here, so the clock is where its History opens
                if (button === Qt.RightButton) {
                    root._syncMenuAnchor()
                    MenuState.toggleTabAt(MenuState.recentTab, root, root.screen)
                } else {
                    root._openCalendar()
                }
                return
            }
            // a peeked date would hide the step that turns the date off
            root._datePeek = false
            ShellSettings.batch(() => {
                const s = ShellSettings.showSeconds
                const d = ShellSettings.clockShowDate
                if (!s && !d)     { ShellSettings.showSeconds = true }
                else if (s && !d) { ShellSettings.showSeconds = false; ShellSettings.clockShowDate = true }
                else if (!s && d) { ShellSettings.showSeconds = true }
                else              { ShellSettings.showSeconds = false; ShellSettings.clockShowDate = false }
            })
        }
    }
}
