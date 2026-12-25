pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../../config"
import "../../services"
import "../common"
import "controls"

Item {
    id: root

    property bool open: false
    property bool panelOpen: false
    // as InlinePicker's: the list folds on the curve of the one opening in its place
    property bool symmetricFold: false
    property real topRadius:    0
    property real bottomRadius: 0
    property real cardInset:    1
    property real cardLeftBleed: 0
    property bool reserveExpandSlot: false
    // the volume pill's dropdown keeps the choices out: they are what it opens for
    property bool foldable: true

    property string tab: "output"
    // the stream whose outputs are unfolded under its slider, one at a time
    property int _routedId: -1
    on_ShownTabChanged: root._routedId = -1

    width: parent ? parent.width : 0
    implicitHeight: _slider.height + _options.height
    height: implicitHeight
    readonly property bool _optionsShown: root.open || _options.height > 0.5
    // with the bar below, the card grows upward: the choices open above so the slider stays under the pointer
    readonly property bool _optionsAbove: Metrics.barAtBottom
    ScrollHold {
        id: _hold
        item: _slider
        watched: root
    }

    // the dropdown names the current output even when there is only one
    readonly property bool _hasOutputs: Audio.liveSinks.length > (root.foldable ? 1 : 0)
        || AudioMode.available || AudioMode.switching || AudioMode.lastError.length > 0
    readonly property bool _hasInput:   Audio.micReady || Audio.sourceCount > 0
    readonly property bool _hasApps:    Audio.playbackCount > 0
    readonly property bool _canExpand:  root._hasOutputs || root._hasInput || root._hasApps
    readonly property bool expandable: root._canExpand
    readonly property bool _canTestMic: root.panelOpen && root.open && root.visible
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

    // the chosen tab can empty out while the section is open: fall back rather than show nothing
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
        if (!root._optionsShown || !root._tabMotion) { root._settleTab(); return }
        root._tabDir = root._tabIndex(root._tab) >= root._tabIndex(root._shownTab) ? 1 : -1
        _tabSwap.restart()
    }
    onOpenChanged: {
        if (root._optionsAbove) _hold.arm(root.open)
        if (!root.open) { root._settleTab(); root._routedId = -1 }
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

    function closeInline(): bool {
        if (!root.open || !root.foldable) return false
        _slider.restorePickerFocus(_options)
        root.open = false
        return true
    }

    // PipeWire enumerates through states holding one sink and no source, so an open
    // section is only folded once emptiness outlives that; the counts are read live
    // because the derived binding still holds its old value inside the signal
    function _hasChoices(): bool {
        return Audio.liveSinks.length > 1 || AudioMode.available || AudioMode.switching || AudioMode.lastError.length > 0
            || Audio.micReady || Audio.sourceCount > 0
            || Audio.playbackCount > 0
    }

    Timer {
        id: _emptySettle
        interval: 400
        onTriggered: if (!root._hasChoices()) root.closeInline()
    }

    function _closeWhenEmpty(): void {
        if (!root.open || root._hasChoices()) return
        _emptySettle.restart()
    }

    Connections {
        target: Audio
        function onSinkCountChanged()     { root._closeWhenEmpty() }
        function onSourceCountChanged()   { root._closeWhenEmpty() }
        function onPlaybackCountChanged() { root._closeWhenEmpty() }
        function onSourceChanged()        { root._testingMic = false }
    }

    QuickSlider {
        id: _slider
        width: parent.width
        y: root._optionsAbove ? _options.height : 0
        topRadius:    root._optionsShown && root._optionsAbove ? 0 : root.topRadius
        bottomRadius: root._optionsShown && !root._optionsAbove ? 0 : root.bottomRadius
        cardInset:    root.cardInset
        cardLeftBleed: root.cardLeftBleed
        glyph: Audio.icon
        accessibleName: "Volume"
        wheelKey: "volume"
        interactionKey: Audio.sink ? String(Audio.sink.id) : ""
        value: Audio.uiVolume
        valueText: Audio.label
        adjustable: Audio.ready && !Audio.profileSwitching
        glyphClickable: Audio.ready && !Audio.profileSwitching
        muted: Audio.muted
        expandable: root.foldable && root._canExpand
        expanded: root.open
        reserveExpandSlot: root.reserveExpandSlot
        onGlyphClicked: Audio.toggleMute()
        onExpandToggled: root.open = !root.open
        onMoved: (v) => Audio.setVolume(v)
    }

    CollapsibleSection {
        id: _options
        y: root._optionsAbove ? 0 : _slider.height
        width: parent.width
        expanded: root.open
        symmetric: root.symmetricFold

        // built while they show, as InlinePicker's are: Home builds this row closed on nearly every
        // open, and the options were 90 of its 129 items
        Loader {
            id: _optionsLoader
            width: parent.width
            active: root._optionsShown
            sourceComponent: _optionsComponent
        }
    }

    EdgeRadius {
        column: _optionsLoader.item
        top: root._optionsAbove
        radius: root._optionsAbove ? root.topRadius : root.bottomRadius
    }

    Component {
        id: _optionsComponent

        Column {
            id: _optCol
            width: parent.width
            topPadding: root._optionsAbove ? 2 : 0
            bottomPadding: root._optionsAbove ? 0 : 2

            Hairline {
                visible: !root._optionsAbove
                x: 14
                width: parent.width - 28
                color: Theme.menuDivider
            }
            Item { visible: !root._optionsAbove; width: parent.width; height: 1 }

            ChoiceChipRow {
                width: _optCol.width
                visible: root._tabs.length > 1
                label: ""
                model: root._tabs
                currentValue: root._tab
                onChosen: (v) => root.tab = v
            }

            // the chips sit outside this: fading them blinks the control the click landed on
            Column {
                width: _optCol.width
                opacity: root._tabFade
                x: root._tabShift

                ChoiceChipRow {
                    visible: root._shownTab === "output" && (AudioMode.available || AudioMode.switching)
                    width: _optCol.width
                    label: "Headset mode"
                    currentValue: AudioMode.mode
                    model: [{ value: "listening", label: "Listening" }, { value: "calls", label: "Calls" }]
                    enabled: !AudioMode.switching
                    onChosen: value => AudioMode.setMode(String(value))
                }
                HintText {
                    visible: root._shownTab === "output" && (AudioMode.switching || AudioMode.lastError.length > 0)
                    width: _optCol.width
                    text: AudioMode.switching ? "Changing headset mode…" : AudioMode.lastError
                }

                // diffed by node, so a device or app coming or going leaves the other rows (and a drag) where they are
                Repeater {
                    model: ScriptModel {
                        values: root._optionsShown && root._shownTab === "output" && !Audio.profileSwitching ? Audio.liveSinks : []
                    }
                    delegate: InlineOptionRow {
                        id: _out
                        required property var modelData
                        readonly property bool active: modelData === Audio.sink

                        width: _optCol.width
                        glyph: Audio.deviceClass(modelData) === "headset" ? "󰋋" : "󰓃"
                        label: Audio.sinkLabel(modelData)
                        status: Audio.feedsNothing(modelData) ? "No device"
                            : active ? "Current" : ""
                        selected: active
                        accessiblePrefix: "Output"

                        onTriggered: {
                            Audio.setSink(_out.modelData)
                            root.closeInline()
                        }
                    }
                }

                QuickSlider {
                    width: _optCol.width
                    visible: root._optionsShown && root._shownTab === "input" && Audio.micReady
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
                    width: _optCol.width
                    visible: root._optionsShown && root._shownTab === "input" && Audio.micReady
                    enabled: root._canTestMic
                    glyph: "󰍬"
                    label: root._testingMic ? "Stop microphone test" : "Test microphone"
                    status: Audio.micMuted ? "Muted" : ""
                    onTriggered: root._testingMic = !root._testingMic
                }

                Rectangle {
                    visible: root._testingMic && root._canTestMic
                    x: 14 + Metrics.glyphSlotWidth + 10
                    width: _optCol.width - x - 14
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
                        values: root._optionsShown && root._shownTab === "input" && !Audio.profileSwitching ? Audio.liveSources : []
                    }
                    delegate: InlineOptionRow {
                        id: _src
                        required property var modelData
                        readonly property bool active: modelData === Audio.source

                        width: _optCol.width
                        glyph: Audio.deviceClass(modelData) === "headset" ? "󰋎" : "󰍬"
                        label: Audio.sinkLabel(modelData)
                        status: active ? "Current" : ""
                        selected: active
                        accessiblePrefix: "Input"

                        onTriggered: Audio.setSource(_src.modelData)
                    }
                }

                // the bar indicator says the microphone is open; this says which app has it
                Repeater {
                    model: ScriptModel { values: root._optionsShown && root._shownTab === "input" ? Audio.captureStreams : [] }
                    delegate: InlineOptionRow {
                        id: _cap
                        required property var modelData
                        readonly property bool _heard: Audio.heard(modelData)

                        width: _optCol.width
                        glyph: _cap._heard ? "󰍬" : "󰍭"
                        label: Audio.streamLabel(modelData)
                        status: _cap._heard ? "Listening" : "Muted"
                        accentColor: Theme.error
                        highlighted: _cap._heard
                        interactive: false
                    }
                }

                // the value slot is measured for "100%", so the app name cannot live there
                Repeater {
                    model: ScriptModel { values: root._optionsShown && root._shownTab === "apps" ? Audio.playbackStreams : [] }
                    delegate: Column {
                        id: _app
                        required property var modelData
                        readonly property string label: Audio.streamLabel(_app.modelData)
                        readonly property PwVolumeControl ctl: PwVolumeControl { node: _app.modelData }
                        readonly property string icon: Audio.streamIcon(_app.modelData)
                        readonly property bool routing: root._routedId === _app.modelData.id && Audio.canRoute
                        readonly property var sink: Audio.canRoute ? Audio.streamSink(_app.modelData) : null

                        width: _optCol.width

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
                                        status: active ? "Playing here" : ""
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
                width: _optCol.width
                visible: root._optionsShown && Audio.hasSoundSettings
                glyph: "󰒓"
                label: "Sound settings"
                status: Audio.soundSettingsName
                onTriggered: {
                    Audio.openSoundSettings()
                    root.closeInline()
                    OverlayCoordinator.closeAll()
                }
            }

            Item { visible: root._optionsAbove; width: parent.width; height: 1 }
            Hairline {
                visible: root._optionsAbove
                x: 14
                width: parent.width - 28
                color: Theme.menuDivider
            }
        }
    }
}
