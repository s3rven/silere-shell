import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    readonly property bool _shouldShow: ShellSettings.osdEnabled
        && ShellSettings.osdBarIntegrated && OsdBarState.showing
        && !OsdBarState.barConcealed && !Idle.isIdle
    readonly property int  _barH: Metrics.barHeight

    readonly property real _slide: 5
    readonly property int _iconWidth: Settings.iconSize + 6
    readonly property string _levelPrefix: OsdBarState.hasBar ? OsdBarState.levelPrefix(OsdBarState.label) : ""
    readonly property string _levelSuffix: _levelPrefix.length > 0 ? OsdBarState.label.slice(_levelPrefix.length) : ""
    readonly property real _levelWidth: Math.max(_maxLabel.advanceWidth, _maxValue.advanceWidth)
    // a named output holds its name plus the wider level, or muting it widened the slot all the same
    readonly property real _labelWidth: Math.min(Math.round(240 * ShellSettings.uiScale),
        OsdBarState.hasBar
            ? Metrics.snap4Up(Math.ceil(_levelPrefix.length > 0 ? _prefixLabel.advanceWidth + _levelWidth
                : Math.max(_levelWidth, _contextLabel.advanceWidth)) + 2)
            : Math.max(Math.ceil(_alertLabel.advanceWidth) + 2, _alertWidth))
    readonly property real _availableWidth: Math.max(0,
        width - _iconWidth - (OsdBarState.hasBar ? 16 : 8))
    readonly property real _trackWidth: OsdBarState.hasBar
        ? Math.min(80, Math.max(0, _availableWidth - _labelWidth)) : 0
    readonly property real _labelFit: Math.min(_labelWidth,
        Math.max(0, width - _iconWidth - (_trackWidth > 0 ? 16 : 8)))
    readonly property string _displayLabel: {
        if (_levelSuffix.length === 0 || _labelFit >= _contextLabel.advanceWidth + 2)
            return OsdBarState.label
        const context = _fittedContext.elidedText
        return context.length > 0 && context !== "…" ? context + _suffixLabel.text : _levelSuffix
    }

    implicitHeight: _barH
    // the desired width, not the rendered one: the bar grows to fit it while the content still fits mid-animation
    implicitWidth: _iconWidth + _labelWidth + (OsdBarState.hasBar ? 96 : 8)
    visible: _op > 0.001 || state === "visible"
    clip: width < implicitWidth
    Accessible.role: Accessible.StaticText
    Accessible.name: OsdBarState.label

    property real _op:   0
    property real _y:    _slide
    property real _bump: 1.0

    // set imperatively, inside the dismiss call-stack: a passive active binding batches the flip, so a late audio signal replays exit then enter
    state: "hidden"
    function _sync(): void {
        state = _shouldShow ? "visible" : "hidden"
        if (!_shouldShow) _alertWidth = 0
    }
    Component.onCompleted: _sync()
    on_ShouldShowChanged: _sync()

    Connections {
        target: OsdBarState
        function onRapidChanged() {
            if (!OsdBarState.rapid) root._refreshAlertWidth()
        }
        function onBumped() {
            if (!Idle.isIdle && root.state === "visible" && !_bumpAnim.running)
                _bumpAnim.restart()
        }
        function onNextIconChanged() {
            if (OsdBarState.nextIcon === OsdBarState.icon) return
            if (Idle.isIdle || root.state !== "visible"
                    || ShellSettings.reduceMotion || OsdBarState.rapid) {
                OsdBarState.icon = OsdBarState.nextIcon
                return
            }
            if (!_iconStamp.running) _iconStamp.start()
        }
    }
    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (!Idle.isIdle) return
            _bumpAnim.retire()
            _iconStamp.stop()
            _iconText.scale = 1
            if (OsdBarState.nextIcon !== OsdBarState.icon)
                OsdBarState.icon = OsdBarState.nextIcon
        }
    }

    states: [
        State { name: "hidden";  PropertyChanges { root._op: 0; root._y: root._slide } },
        State { name: "visible"; PropertyChanges { root._op: 1.0; root._y: 0 } }
    ]
    transitions: [
        Transition {
            to: "visible"
            enabled: !Idle.isIdle && !ShellSettings.reduceMotion
            ParallelAnimation {
                NumberAnimation { target: root; property: "_op"; duration: Motion.ms(105); easing.type: Easing.OutCubic }
                NumberAnimation { target: root; property: "_y";  duration: Motion.ms(165); easing.type: Easing.OutQuart }
            }
        },
        Transition {
            to: "hidden"
            enabled: !Idle.isIdle && !ShellSettings.reduceMotion
            ParallelAnimation {
                NumberAnimation { target: root; property: "_y";  duration: Motion.ms(100); easing.type: Easing.InCubic }
                NumberAnimation { target: root; property: "_op"; duration: Motion.ms(115); easing.type: Easing.InCubic }
            }
        }
    ]

    // shown, it covers the centre zone and disables it: the wheel that brought it up keeps turning the level it shows
    WheelHandler {
        enabled: root.state === "visible" && OsdBarState.hasBar
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            event.accepted = true
            const n = Scroll.processLevelWheel(event, "osd:" + OsdBarState.kind)
            if (n === 0) return
            if (OsdBarState.kind === "volume") Audio.bumpBy(n * Audio.stepPct)
            else if (OsdBarState.kind === "microphone") {
                Audio.micBumpBy(n * Audio.stepPct)
                Audio.showMic(Audio.micMuted)
            }
            else if (OsdBarState.kind === "brightness") Brightness.stepAll(n)
        }
    }

    BumpAnimation {
        id: _bumpAnim
        target: root
        targetProperty: "_bump"
    }

    TextMetrics {
        id: _maxLabel
        font.family:    Settings.fontForText(OsdBarState.label)
        font.pixelSize: Settings.fontSize
        font.weight:    Font.Medium
        renderType: _readout.renderType
        text: "Muted"
    }

    TextMetrics {
        id: _maxValue
        font: _maxLabel.font
        text: "100%"
    }

    TextMetrics {
        id: _contextLabel
        font: _maxLabel.font
        renderType: _maxLabel.renderType
        text: OsdBarState.hasBar ? OsdBarState.label : ""
    }

    TextMetrics {
        id: _prefixLabel
        font: _maxLabel.font
        renderType: _maxLabel.renderType
        text: root._levelPrefix
    }

    TextMetrics {
        id: _suffixLabel
        font: _maxLabel.font
        renderType: _maxLabel.renderType
        text: root._levelSuffix.length > 0 ? " · " + root._levelSuffix : ""
    }

    TextMetrics {
        id: _fittedContext
        font: _maxLabel.font
        renderType: _maxLabel.renderType
        text: root._levelPrefix.slice(0, -3)
        elide: Text.ElideRight
        elideWidth: Math.max(0, root._labelFit - _suffixLabel.advanceWidth - 2)
    }

    TextMetrics {
        id: _alertLabel
        font: _maxLabel.font
        renderType: _maxLabel.renderType
        text: !OsdBarState.hasBar ? OsdBarState.label : ""
        onAdvanceWidthChanged: root._refreshAlertWidth()
    }
    property real _alertWidth: 0
    function _refreshAlertWidth(): void {
        const w = Math.ceil(_alertLabel.advanceWidth) + 2
        _alertWidth = OsdBarState.rapid ? Math.max(_alertWidth, w) : w
    }

    // full height with the icon on Math.round, as Pill does, so the icon shares the pills' and dividers' centre line
    Row {
        id: _content
        anchors.horizontalCenter: parent.horizontalCenter
        height: parent.height
        spacing: 8
        opacity: root._op
        transform: [
            Translate { y: root._y },
            Scale {
                origin.x: _content.width / 2; origin.y: _content.height / 2
                xScale: root._bump; yScale: root._bump
            }
        ]

        ShellText {
            id: _iconText
            y: Math.round((parent.height - height) / 2)
            width:               Math.min(root._iconWidth, root.width)
            horizontalAlignment: Text.AlignHCenter
            transformOrigin:     Item.Center
            text:           OsdBarState.icon
            color:          OsdBarState.hasBar ? Theme.barText : Theme.barInk(OsdBarState.fillColor, false)
            font.pixelSize: Settings.iconSize + 2
            ColorFade on color { duration: Motion.medium }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root._trackWidth > 0
            width: root._trackWidth
            height: 3
            radius: 1.5
            color:  Theme.withAlpha(Theme.barText, 0.22)

            Rectangle {
                id: _fill
                readonly property real _target: {
                    const v = OsdBarState.clamped
                    return v <= 0 ? 0 : Math.min(parent.width,
                        Math.max(parent.radius * 2, parent.width * v))
                }
                width: _fillGlide.value
                readonly property SmoothGlide _fillGlide: SmoothGlide {
                    target: _fill._target; duration: Motion.normal; gate: root.state === "visible"
                }
                height: parent.height
                radius: parent.radius
                color: OsdBarState.muted
                    ? Theme.withAlpha(Theme.barSubtext, 0.58)
                    : Theme.withAlpha(Theme.barInk(OsdBarState.fillColor, false), 0.88)
                // each of the three inks fades itself: a faded source colour re-solved all three every frame
                ColorFade on color { duration: Motion.medium }
            }
        }

        ShellText {
            id: _readout
            anchors.verticalCenter: parent.verticalCenter
            // shorten the device name first so the whole level or mute state survives
            text: root._displayLabel
            width: root._labelFit
            elide: OsdBarState.hasBar ? Text.ElideMiddle : Text.ElideRight
            horizontalAlignment: OsdBarState.hasBar ? Text.AlignRight : Text.AlignLeft
            color:          OsdBarState.muted
                                ? Theme.withAlpha(Theme.barSubtext, 0.7)
                                : (OsdBarState.hasBar ? Theme.barText : Theme.barInk(OsdBarState.fillColor, true))
            font: _maxLabel.font
            ColorFade on color { duration: Motion.medium }
        }
    }

    SequentialAnimation {
        id: _iconStamp
        NumberAnimation { target: _iconText; property: "scale"; to: 0.72; duration: Motion.ms(55); easing.type: Easing.InCubic }
        ScriptAction    { script: OsdBarState.icon = OsdBarState.nextIcon }
        NumberAnimation { target: _iconText; property: "scale"; from: 0.72; to: 1.0; duration: Motion.ms(125); easing.type: Easing.OutQuart }
        onFinished: { if (OsdBarState.nextIcon !== OsdBarState.icon) _iconStamp.start() }
    }
}
