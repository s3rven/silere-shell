pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property bool compact: ShellSettings.barCompact
    implicitWidth: _widthGlide.value
    // a glide, not a behaviour: on a crowded bar the fit limit moves on every frame of a neighbour's own glide, and a
    // behaviour restarted each frame held the title at its old width, then ran one late curve after the bar settled
    SmoothGlide {
        id: _widthGlide
        target: root.show ? Math.min(_content.implicitWidth + root._pillPad * 2,
            root.layoutWidthLimit >= 0 ? root.layoutWidthLimit : Infinity) : 0
        duration: Motion.width
        gate: root.barActive
    }
    implicitHeight: parent ? parent.height : Metrics.barHeight
    clip: true
    enabled: root.show

    readonly property bool show: ShellSettings.barShowMedia && Media.shown
    readonly property bool layoutVisible: show || implicitWidth > 0.5

    property var screen: null
    property bool barActive: true
    readonly property bool _canInteract: root.enabled && root.visible && root.show && root.width > 0
        && root.barActive && !Idle.isIdle
    // each bar owns its gesture; a half-notch on another output cannot skip this track
    readonly property string _wheelKey: "media:" + root
    on_CanInteractChanged: if (!root._canInteract) Scroll.resetControl(root._wheelKey)
    Component.onDestruction: Scroll.resetControl(root._wheelKey)
    Connections {
        target: Media
        function onPlayerChanged() { Scroll.resetControl(root._wheelKey) }
    }
    readonly property bool _onActiveBar: Monitors.isActive(root.screen)
    readonly property bool _visualizerActive: ShellSettings.mediaProgress
        && ShellSettings.mediaVisualizerPosition === "media"
        && !ShellSettings.reduceMotion && !Idle.isQuiet && !Motion.unseen
        && root.visible && root.barActive && root.show && Media.playing && Media.cavaReady && root._onActiveBar
    readonly property bool _vizVisible: _visualizerActive && Media.cavaHasFrame && _vizLoader.width > 0
    readonly property bool _helperEnabled: ShellSettings.mediaWidgetHelper
    readonly property string _playGlyph: Media.playing ? "󰏤" : "󰐊"
    property real textBudget: -1
    property real layoutWidthLimit: -1
    readonly property int _helperWidth: Metrics.iconCellFor(Settings.iconSize + 1)
    readonly property int _helperGap: Metrics.pillGapFor(root.compact)
    readonly property real _contentOverhead: root._pillPad * 2
        + (root._helperEnabled ? root._helperWidth + root._helperGap : 0)
    readonly property real preferredWidth: root.show
        ? Math.ceil(Math.min(trackText.implicitWidth, textClip.preferredMaxW)) + root._contentOverhead : 0
    readonly property int _pillPad: Metrics.pillPadFor(compact)

    readonly property real _scrollSpeed:     38
    readonly property int  _scrollHoldStart: 900
    readonly property int  _scrollHoldEnd:   2200
    readonly property int  _scrollHoldLoop:  6000

    // one condition rather than a web of handlers: every transition that can strand the
    // marquee mid-slide (idle, monitor switch, sleeping bar, reduce-motion) flows through it
    readonly property bool _animatable: root.visible && root.barActive && root.show
        && !ShellSettings.reduceMotion && !Idle.isQuiet && !Motion.unseen && root._onActiveBar

    on_AnimatableChanged: {
        if (root._animatable) return
        _trackTransition.stop()
        textClip._shown = Media.label
        textClip.opacity = 1.0
    }

    // the clock's hover cap: every other clickable bar widget shows one, so a bare title read as a label
    HoverCap {
        hot: root._canInteract && _rootHover.hovered && ShellSettings.barHoverHighlight
        pressed: root._canInteract && _tap.pressed
        selected: MenuState.open && MenuState.anchorSource === root
        gate: root._animatable
    }

    Item {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Metrics.barWidgetReach
        anchors.left:   parent.left
        anchors.right:  parent.right
        height: 2
        // under the bar or across its centre too, the wave dims past the play position, so the line would say it twice
        opacity: !root.show || !root._helperEnabled || (root._onActiveBar && Media.visualizerDrawn) ? 0.0
            : Media.lengthKnown ? 0.72
            : Media.playing ? 0.54 : 0.22
        visible: opacity > 0.01
        MotionBehavior on opacity {NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1.5
            radius: height / 2
            antialiasing: true
            opacity: Media.lengthKnown ? 1.0 : 0.75
            color: Theme.withAlpha(Theme.barAccentMark,
                Media.lengthKnown ? 0.22 : 0.80)
        }

        Rectangle {
            visible: Media.lengthKnown
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            // whole px: a sub-pixel step every position tick would repaint the bar for nothing
            width: Math.round(Math.max(0, parent.width * Media.positionRatio))
            height: 1.5
            radius: height / 2
            antialiasing: true
            color: Theme.barAccentMark
        }
    }

    Loader {
        id: _vizLoader
        anchors.top: parent.top
        anchors.topMargin: Metrics.barWidgetReach
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Metrics.barWidgetReach + Metrics.visualizerLiftFor(QsWindow.window ? QsWindow.window.devicePixelRatio : 1)
        anchors.horizontalCenter: parent.horizontalCenter
        // snapped to an 8px grid: the Canvas backing this width drops and reallocates its texture on
        // every resize, and parent.width tracks root.implicitWidth's own glide every frame
        width: 8 * Math.round(parent.width / 8)
        // unloading in the same frame the opacity drops leaves the fade animating an empty Loader
        readonly property bool _wanted: root._visualizerActive
        active: _wanted || _vizHold.running
        on_WantedChanged: if (_wanted) _vizHold.stop(); else _vizHold.restart()
        Timer { id: _vizHold; interval: Motion.fast + 60 }
        opacity: root._vizVisible ? 1.0 : 0.0
        visible: opacity > 0.001
        MotionBehavior on opacity {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }
        sourceComponent: Component {
            MediaVisualizer {
                screen: root.screen
                presentationActive: _vizLoader._wanted
                holdFrame: true
                lowPower: root.compact
                // the title's band, so the wave goes quiet where it passes behind the letters
                textTop: _content.y + textClip.y
                textBottom: _content.y + textClip.y + textClip.height
            }
        }
    }

    Row {
        id: _content
        x: root._pillPad
        anchors.verticalCenter: parent.verticalCenter
        spacing: root._helperEnabled ? root._helperGap : 0
        height: Math.max(_playIcon.implicitHeight, textClip.height)

        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: root._helperEnabled
            width: root._helperEnabled ? root._helperWidth : 0
            height: _playIcon.implicitHeight

            ShellText {
                id: _playIcon
                anchors.centerIn: parent
                text: root._playGlyph
                color: Media.playing
                    ? Theme.withAlpha(Theme.barAccentMark, 0.92)
                    : Theme.withAlpha(Theme.barSubtext, 0.72)
                font.pixelSize: Settings.iconSize + 1
                scale: _tap.pressed ? 0.84 : Media.playing ? 1.0 : 0.92
                ColorFade on color {}
                MotionBehavior on scale {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            }
        }

        Item {
            id: textClip
            anchors.verticalCenter: parent.verticalCenter
            readonly property int preferredMaxW: Math.round(Math.max(52, Math.min(
                Metrics.mediaTrackWidthFor(root.compact),
                root.textBudget > 0 ? root.textBudget : 9999
            )))
            readonly property real maxW: Math.min(preferredMaxW, root.layoutWidthLimit >= 0
                ? Math.max(0, root.layoutWidthLimit - root._contentOverhead) : Infinity)
            readonly property bool needsScroll:
                maxW > 0 && trackText.implicitWidth > maxW && !ShellSettings.reduceMotion
            readonly property real _overflow:   Math.max(0, trackText.implicitWidth - maxW)
            readonly property int  _slideMs:    Math.max(1800, Math.round(_overflow / root._scrollSpeed * 1000))
            readonly property int  _returnMs:   Math.max(1100, Math.round(_slideMs * 0.65))
            width:  Math.min(trackText.implicitWidth, maxW)
            height: trackText.implicitHeight
            clip:   true
            // while it slides, a cut edge fades out instead of halving a letter; each fade grows with how much is cut
            // on its side, so the first and last letters stay whole through the holds
            readonly property real _fadeWidth: Math.round(Settings.fontSize * 1.25)
            readonly property real _cutStart: Math.min(_fadeWidth, Math.max(0, -trackText.x))
            readonly property real _cutEnd: Math.min(_fadeWidth, Math.max(0, trackText.x + trackText.width - width))
            layer.enabled: textClip._sliding
            // drawn at twice the device pixels or more: a texture at the window's own 1.25 never meets the pixel grid,
            // and its resample softened the title (measured offscreen: mean ink 160-178 against 190 at 2x and 192 direct)
            readonly property real _layerScale: Math.max(2, Math.ceil(QsWindow.window ? QsWindow.window.devicePixelRatio : 1))
            layer.textureSize: Qt.size(Math.ceil(width * _layerScale), Math.ceil(height * _layerScale))
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: _edgeMask
                // a smooth step over the mask's alpha, so the gradient reads as a ramp, not a cut-out
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            property string _shown: ""
            // whole only while it moves: through the holds at its start it elides, not cut mid-letter by the clip
            property bool _sliding: false
            // a Hebrew or Arabic title starts at the right edge, so its slide runs the other way
            readonly property bool _rtl: SafeText.startsRightToLeft(textClip._shown)
            // a running NumberAnimation ignores a changed to:, and the running binding below
            // can't see the distance move — restart by hand so a font or budget change re-aims it
            on_OverflowChanged: {
                trackText._shift = 0
                textClip._sliding = false
                if (_scroll.running) _scroll.restart()
            }

            Component.onCompleted: _shown = Media.label

            ShellText {
                id: trackText
                text:           textClip._shown
                // how far the slide has gone from the title's start
                property real _shift: 0
                x: !textClip._sliding ? 0 : textClip._rtl ? _shift - textClip._overflow : -_shift
                readonly property color _base: Media.playing ? Theme.barText
                                                              : Theme.mix(Theme.barText, Theme.barSubtext, 0.55)
                color:          ((_rootHover.hovered && ShellSettings.barHoverHighlight)) ? Theme.mix(_base, Theme.barAccent, 0.30) : _base
                ColorFade on color {}
                font.pixelSize: Settings.fontSize
                // whole only while it slides; at rest (after its two passes, paused, on another monitor's bar) it
                // elides, where the clip had cut a letter in half
                width: textClip._sliding ? implicitWidth : textClip.maxW
                elide: textClip._sliding ? Text.ElideNone
                    : root._canInteract && _rootHover.hovered ? Text.ElideLeft : Text.ElideRight

                opacity: Media.playing ? 1.0 : 0.72
                MotionBehavior on opacity {
                    NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic }
                }
            }

            Connections {
                target: Media
                function onLabelChanged() {
                    if (root._animatable) _trackTransition.restart()
                    else                  textClip._shown = Media.label
                }
            }

            SequentialAnimation {
                id: _scroll
                running: root._animatable && Media.playing
                    && textClip.needsScroll && !_trackTransition.running
                // hover to read: the slide would otherwise walk out from under the pointer
                paused: _scroll.running && _rootHover.hovered
                onRunningChanged: if (!running) { trackText._shift = 0; textClip._sliding = false }
                // two passes per title, then rest: any running animation redraws every window each frame
                loops: 2
                PauseAnimation  { duration: root._scrollHoldStart }
                ScriptAction { script: textClip._sliding = true }
                // linear, or _scrollSpeed is a lie: an eased slide covers half the distance in the first fifth of _slideMs and then crawls, which is unreadable
                NumberAnimation {
                    target: trackText; property: "_shift"
                    from: 0; to: textClip._overflow
                    duration: textClip._slideMs; easing.type: Easing.Linear
                }
                PauseAnimation  { duration: root._scrollHoldEnd }
                NumberAnimation {
                    target: trackText; property: "_shift"
                    to: 0
                    duration: textClip._returnMs; easing.type: Easing.InOutSine
                }
                ScriptAction { script: textClip._sliding = false }
                PauseAnimation { duration: root._scrollHoldLoop }
            }

            SequentialAnimation {
                id: _trackTransition
                NumberAnimation { target: textClip; property: "opacity"; to: 0;   duration: Motion.ms(100); easing.type: Easing.InCubic  }
                ScriptAction    { script: { textClip._shown = Media.label; trackText._shift = 0 } }
                NumberAnimation { target: textClip; property: "opacity"; to: 1.0; duration: Motion.ms(150); easing.type: Easing.OutCubic }
            }
        }

        EdgeFadeMask {
            id: _edgeMask
            width: textClip.width
            height: textClip.height
            start: textClip._cutStart
            end: textClip._cutEnd
            layer.enabled: textClip._sliding
        }
    }

    Accessible.role: Accessible.Button
    readonly property string _playAction: !Media.canTogglePlaying ? ""
        : Media.playing ? "Pause" : "Play"
    Accessible.name: [root._playAction, Media.label].filter(part => part.length > 0).join(" ") || "Media"
    Accessible.focusable: root._canInteract
    Accessible.onPressAction: if (root._canInteract) Media.togglePlay()
    KeyboardFocus { ringY: Metrics.barWidgetReach; ringHeight: height - 2 * Metrics.barWidgetReach; interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

    HoverHandler {
        id: _rootHover
        enabled: root._canInteract
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: _tap
        enabled: root._canInteract
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onTapped: (eventPoint, button) => {
            if (!root._canInteract) return
            if (button === Qt.MiddleButton)
                Media.focusPlayer()
            else if (button === Qt.RightButton) {
                // a repeat tap may not close what the first opened, as the clock's
                if (_tap.tapCount === 1 || !(MenuState.open && MenuState.activeTab === MenuState.mediaTab))
                    MenuState.toggleTabAt(MenuState.mediaTab, root, root.screen)
            } else {
                Media.togglePlay()
            }
        }
    }

    WheelHandler {
        enabled: root._canInteract
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            if (!root._canInteract) { event.accepted = false; return }
            event.accepted = true
            const n = Scroll.processControlWheel(event, root._wheelKey)
            if (n > 0)      Media.next()
            else if (n < 0) Media.previous()
        }
    }
}
