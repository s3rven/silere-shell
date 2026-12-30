pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../../config"
import "../../services"
import "../common"
import "controls"

// what the sound comes out of and goes into, and the apps that play: beside Home's slider, and under one of its own in the
// volume pill's dropdown
Item {
    id: root

    property bool panelOpen: false
    property real topRadius:    0
    property real bottomRadius: 0
    property real cardInset:    1
    // off where a slider for it is on show already, beside this list
    property bool sliderShown: true

    property string tab: "output"
    // the stream whose outputs are unfolded under its slider, one at a time
    property int _routedId: -1
    on_ShownTabChanged: root._routedId = -1

    width: parent ? parent.width : 0
    implicitHeight: (root.sliderShown ? _slider.height : 0) + _options.height
    height: implicitHeight
    // the slider stands next to the pill that opened it
    readonly property bool _sliderBelow: Metrics.barAtBottom
    readonly property bool _choices: root._tabs.length > 0 || Audio.hasSoundSettings

    // named even when there is only one
    readonly property bool _hasOutputs: Audio.liveSinks.length > 0
        || AudioMode.available || AudioMode.switching || AudioMode.lastError.length > 0
    readonly property bool _hasInput:   Audio.micReady || Audio.sourceCount > 0
    readonly property bool _hasApps:    Audio.playbackCount > 0
    readonly property bool _canTestMic: root.panelOpen && root.visible
        && root._tab === "input" && Audio.micReady && !Audio.micMuted && !Audio.profileSwitching
    property bool _testingMic: false
    on_CanTestMicChanged: if (!root._canTestMic) root._testingMic = false

    readonly property var _tabs: {
        const out = []
        if (root._hasOutputs) out.push({ value: "output", label: "Output" })
        if (root._hasInput)   out.push({ value: "input",  label: "Input"  })
        if (root._hasApps)    out.push({ value: "apps",   label: "Apps"   })
        return out
    }

    // the chosen tab can empty out while it shows: fall back rather than show nothing
    readonly property string _tab: {
        const tabs = root._tabs
        for (let i = 0; i < tabs.length; i++) if (tabs[i].value === root.tab) return root.tab
        return tabs.length > 0 ? tabs[0].value : "output"
    }

    // content swaps at the trough, so the rows do not cross-dissolve through each other
    property string _shownTab: "output"
    property real _tabFade: 1.0
    property real _tabShift: 0
    property int _tabDir: 1
    readonly property bool _tabMotion: Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)

    function _tabIndex(value: string): int {
        const tabs = root._tabs
        for (let i = 0; i < tabs.length; i++) if (tabs[i].value === value) return i
        return 0
    }

    function _settleTab(): void {
        _tabSwap.stop()
        root._shownTab = root._tab
        root._tabFade = 1.0
        root._tabShift = 0
    }

    Component.onCompleted: root._shownTab = root._tab
    on_TabChanged: {
        if (!root.visible || !root._tabMotion) { root._settleTab(); return }
        root._tabDir = root._tabIndex(root._tab) >= root._tabIndex(root._shownTab) ? 1 : -1
        _tabSwap.restart()
    }
    on_TabMotionChanged: if (!root._tabMotion) root._settleTab()

    // the page tokens rather than a local timing: pageIn is pinned at or above the panel resize
    SequentialAnimation {
        id: _tabSwap
        ParallelAnimation {
            NumberAnimation { target: root; property: "_tabFade"; to: 0.0; duration: Motion.pageOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
            NumberAnimation { target: root; property: "_tabShift"; to: -Motion.pageOffset * root._tabDir; duration: Motion.pageOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedAccel }
        }
        ScriptAction {
            script: {
                root._shownTab = root._tab
                root._tabShift = Motion.pageOffset * root._tabDir
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "_tabFade"; to: 1.0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
            NumberAnimation { target: root; property: "_tabShift"; to: 0.0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        }
    }

    Connections {
        target: Audio
        function onSourceChanged() { root._testingMic = false }
    }

    QuickSlider {
        id: _slider
        visible: root.sliderShown
        width: parent.width
        y: root._sliderBelow ? _options.height : 0
        topRadius:    root._choices && root._sliderBelow ? 0 : root.topRadius
        bottomRadius: root._choices && !root._sliderBelow ? 0 : root.bottomRadius
        cardInset:    root.cardInset
        glyph: Audio.icon
        accessibleName: "Volume"
        wheelKey: "volume"
        interactionKey: Audio.sink ? String(Audio.sink.id) : ""
        value: Audio.uiVolume
        valueText: Audio.label
        adjustable: Audio.ready && !Audio.profileSwitching
        glyphClickable: Audio.ready && !Audio.profileSwitching
        muted: Audio.muted
        onGlyphClicked: Audio.toggleMute()
        onMoved: (v) => Audio.setVolume(v)
    }

    EdgeRadius {
        column: _options
        top: root._sliderBelow
        radius: root._sliderBelow ? root.topRadius : root.bottomRadius
    }

    Column {
        id: _options
        y: root._sliderBelow || !root.sliderShown ? 0 : _slider.height
        width: parent.width

        component Line: Hairline {
            id: _line
            property bool below: false
            visible: root.sliderShown && root._choices && root._sliderBelow === _line.below
            x: 14 + Metrics.glyphSlotWidth + 10
            width: parent.width - x - 14
            color: Theme.menuDivider
        }
        Line {}

        ChoiceChipRow {
            width: _options.width
            visible: root._tabs.length > 1
            label: ""
            model: root._tabs
            currentValue: root._tab
            onChosen: (v) => root.tab = v
        }

        // the chips sit outside this: fading them blinks the control the click landed on
        Column {
            width: _options.width
            opacity: root._tabFade
            x: root._tabShift

            ChoiceChipRow {
                visible: root._shownTab === "output" && (AudioMode.available || AudioMode.switching)
                width: _options.width
                label: "Headset mode"
                currentValue: AudioMode.mode
                model: [{ value: "listening", label: "Listening" }, { value: "calls", label: "Calls" }]
                enabled: !AudioMode.switching
                onChosen: value => AudioMode.setMode(String(value))
            }
            HintText {
                visible: root._shownTab === "output" && (AudioMode.switching || AudioMode.lastError.length > 0)
                width: _options.width
                text: AudioMode.switching ? "Changing headset mode…" : AudioMode.lastError
            }

            // diffed by node, so a device or app coming or going leaves the other rows (and a drag) where they are
            Repeater {
                model: ScriptModel {
                    values: root._shownTab === "output" && !Audio.profileSwitching ? Audio.liveSinks : []
                }
                delegate: InlineOptionRow {
                    id: _out
                    required property var modelData
                    readonly property bool active: modelData === Audio.sink

                    width: _options.width
                    glyph: Audio.deviceClass(modelData) === "headset" ? "󰋋" : "󰓃"
                    label: Audio.sinkLabel(modelData)
                    status: Audio.feedsNothing(modelData) ? "No device" : ""
                    selected: active
                    accessiblePrefix: "Output"

                    onTriggered: {
                        Audio.setSink(_out.modelData)
                        }
                }
            }

            QuickSlider {
                width: _options.width
                visible: root._shownTab === "input" && Audio.micReady
                glyph: Audio.micIcon
                accessibleName: "Microphone"
                wheelKey: "microphone"
                interactionKey: Audio.source ? String(Audio.source.id) : ""
                value: Audio.micVolume
                valueText: Audio.micLabel
                adjustable: Audio.micReady && !Audio.profileSwitching
                glyphClickable: Audio.micReady && !Audio.profileSwitching
                muted: Audio.micMuted
                reserveExpandSlot: true
                onGlyphClicked: Audio.toggleMicMute()
                onMoved: (v) => Audio.setMicVolume(v)
            }

            InlineOptionRow {
                width: _options.width
                visible: root._shownTab === "input" && Audio.micReady
                enabled: root._canTestMic
                glyph: "󰍬"
                label: root._testingMic ? "Stop microphone test" : "Test microphone"
                status: Audio.micMuted ? "Muted" : ""
                onTriggered: root._testingMic = !root._testingMic
            }

            Rectangle {
                visible: root._testingMic && root._canTestMic
                x: 14 + Metrics.glyphSlotWidth + 10
                width: _options.width - x - 14
                height: 4
                radius: height / 2
                color: Theme.menuDivider
                Accessible.role: Accessible.ProgressBar
                Accessible.name: "Microphone level"
                Accessible.description: Math.round(_micPeak.peak * 100) + "%"

                PwNodePeakMonitor {
                    id: _micPeak
                    enabled: root._testingMic && root._canTestMic
                    node: enabled ? Audio.source : null
                }

                Rectangle {
                    width: parent.width * _micPeak.peak
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                }
            }

            Repeater {
                model: ScriptModel {
                    values: root._shownTab === "input" && !Audio.profileSwitching ? Audio.liveSources : []
                }
                delegate: InlineOptionRow {
                    id: _src
                    required property var modelData
                    readonly property bool active: modelData === Audio.source

                    width: _options.width
                    glyph: Audio.deviceClass(modelData) === "headset" ? "󰋎" : "󰍬"
                    label: Audio.sinkLabel(modelData)
                    selected: active
                    accessiblePrefix: "Input"

                    onTriggered: Audio.setSource(_src.modelData)
                }
            }

            // the bar indicator says the microphone is open; this says which app has it
            Repeater {
                model: ScriptModel { values: root._shownTab === "input" ? Audio.captureStreams : [] }
                delegate: InlineOptionRow {
                    id: _cap
                    required property var modelData
                    readonly property bool _heard: Audio.heard(modelData)

                    width: _options.width
                    glyph: _cap._heard ? "󰍬" : "󰍭"
                    label: Audio.streamLabel(modelData)
                    status: _cap._heard ? "Listening" : "Muted"
                    accentColor: Theme.error
                    highlighted: _cap._heard
                    interactive: false
                    // says who listens, not a choice that is off
                    opacity: 1.0
                }
            }

            // the value slot is measured for "100%", so the app name cannot live there
            Repeater {
                model: ScriptModel { values: root._shownTab === "apps" ? Audio.playbackStreams : [] }
                delegate: Column {
                    id: _app
                    required property var modelData
                    readonly property string label: Audio.streamLabel(_app.modelData)
                    readonly property PwVolumeControl ctl: PwVolumeControl { node: _app.modelData }
                    readonly property string icon: Audio.streamIcon(_app.modelData)
                    readonly property bool routing: root._routedId === _app.modelData.id && Audio.canRoute
                    readonly property var sink: Audio.canRoute ? Audio.streamSink(_app.modelData) : null

                    width: _options.width

                    ShellText {
                        x: 14
                        width: Math.max(1, parent.width - 28)
                        topPadding: 6
                        // an app sent to another output says so without unfolding its list
                        text: _app.sink && _app.sink !== Audio.sink ? _app.label + " · " + Audio.sinkLabel(_app.sink) : _app.label
                        elide: Text.ElideRight
                        // the app is what the row is for; it should not be the faintest thing in it
                        color: Theme.withAlpha(Theme.text, 0.88)
                        font.pixelSize: Settings.fontLabel
                    }

                    QuickSlider {
                        id: _appSlider
                        width: _app.width
                        glyph: _app.ctl.muted ? "󰝟" : "󰝚"
                        glyphSource: _app.ctl.muted ? "" : _app.icon
                        accessibleName: _app.label
                        wheelKey: "appvolume"
                        interactionKey: _app.ctl.node ? String(_app.ctl.node.id) : ""
                        value: _app.ctl.uiVolume
                        valueText: Math.round(_app.ctl.uiVolume * 100) + "%"
                        adjustable: _app.ctl.ready
                        glyphClickable: _app.ctl.ready
                        muted: _app.ctl.muted
                        reserveExpandSlot: true
                        expandable: Audio.canRoute
                        expanded: _app.routing
                        onExpandToggled: root._routedId = _app.routing ? -1 : _app.modelData.id
                        onGlyphClicked: _app.ctl.toggleMute()
                        onMoved: (v) => _app.ctl.setVolume(v)
                    }

                    CollapsibleSection {
                        id: _outs
                        width: _app.width
                        expanded: _app.routing
                        Column {
                            width: _app.width
                            Repeater {
                                model: ScriptModel { values: _app.routing || _outs.layoutPresent ? Audio.liveSinks : [] }
                                delegate: InlineOptionRow {
                                    id: _to
                                    required property var modelData
                                    readonly property bool active: modelData === _app.sink

                                    width: _app.width
                                    glyph: Audio.deviceClass(modelData) === "headset" ? "󰋋" : "󰓃"
                                    label: Audio.sinkLabel(modelData)
                                    selected: active
                                    accessiblePrefix: _app.label + " output"

                                    onTriggered: {
                                        Audio.moveStream(_app.modelData, _to.modelData)
                                        _appSlider.restorePickerFocus(_outs)
                                        root._routedId = -1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        InlineOptionRow {
            width: _options.width
            visible: Audio.hasSoundSettings
            glyph: "󰒓"
            label: "Sound settings"
            status: Audio.soundSettingsName
            onTriggered: {
                Audio.openSoundSettings()
                OverlayCoordinator.closeAll()
            }
        }

        Line { below: true }
    }
}
