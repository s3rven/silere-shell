pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import "../../config"
import "../../services"
import "../common"
import "controls"

PageShell {
    id: root

    implicitHeight: _col.implicitHeight
    onPageHidden: root.settleVisuals()

    readonly property bool _motionOk: root.active && root.visible && MenuState.mediaActive
        && Motion.allowsMotion(Idle.isQuiet, ShellSettings.reduceMotion)
    on_MotionOkChanged: if (!root._motionOk) root.settleVisuals()
    readonly property bool _coverWanted: root.active && MenuState.mediaActive && !Idle.isQuiet
    on_CoverWantedChanged: {
        if (root._coverWanted) _cover._apply()
        else _artRetry.stop()
    }
    readonly property string _subline: [Media.displayArtist, Media.displayAlbum]
        .filter(s => s.length > 0).join(" · ")
    readonly property string _titleNow: Media.displayTitle.length > 0 ? Media.displayTitle
        : Media.displayArtist.length > 0 ? Media.displayArtist
        : Media.sourceLabel.length > 0 ? Media.sourceLabel
        : "Media"
    readonly property string _subNow: Media.displayTitle.length > 0 ? root._subline : ""
    readonly property string _trackKey: root._titleNow + "\u0000" + root._subNow
    property string _shownTitle: ""
    property string _shownSub: ""
    property real _textOpacity: 1
    property real _textSlide: 0

    on_TrackKeyChanged: {
        if (!root._motionOk || (root._shownTitle === "" && root._shownSub === "")) {
            _textSwap.stop()
            root._settleText()
            return
        }
        _textSwap.restart()
    }
    Component.onCompleted: {
        root._settleText()
        root._syncSwellClient()
    }
    Component.onDestruction: if (root._swellClient) Media.unregisterVisualizer(true)

    // the seek wave swells with the music; while it shows, the page keeps cava awake on its low-power profile
    readonly property bool _swellWanted: root._motionOk && Media.playing && Media.cavaReady
        && Media.hasPosition && Media.lengthKnown
    property bool _swellClient: false
    on_SwellWantedChanged: root._syncSwellClient()
    function _syncSwellClient(): void {
        if (root._swellWanted === root._swellClient) return
        root._swellClient = root._swellWanted
        if (root._swellClient) Media.registerVisualizer(true)
        else Media.unregisterVisualizer(true)
    }
    function swellLevel(): real {
        const level = Media.loudness()
        return level < 0 ? -1 : Math.min(1, level * 3)
    }

    function _settleText(): void {
        root._shownTitle = root._titleNow
        root._shownSub = root._subNow
        root._textOpacity = 1
        root._textSlide = 0
    }

    function settleVisuals(): void {
        _titleScroll.stop()
        _titleReturn.stop()
        _titleText.x = 0
        if (_fadeIn.running) _fadeIn.complete()
        _textSwap.stop()
        root._settleText()
        _playStamp.stop()
        _playGlyph.shown = _playGlyph.target
        _playGlyph.scale = 1
    }

    SequentialAnimation {
        id: _textSwap
        NumberAnimation { target: root; property: "_textOpacity"; to: 0; duration: Motion.ms(110); easing.type: Easing.InCubic }
        ScriptAction {
            script: {
                root._shownTitle = root._titleNow
                root._shownSub = root._subNow
                root._textSlide = 6
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "_textOpacity"; to: 1; duration: Motion.ms(200); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "_textSlide"; to: 0; duration: Motion.ms(260); easing.type: Easing.OutCubic }
        }
    }

    function dismissInline(): bool {
        return false
    }

    function _openPlayer(): void {
        if (!root.enabled || !root.visible || !MenuState.mediaActive || Media.playerName.length === 0) return
        MenuState.close()
        Media.focusPlayer()
    }

    Connections {
        target: ShellSettings
        function onReduceMotionChanged() {
            if (ShellSettings.reduceMotion) root.settleVisuals()
        }
    }

    // the menu's height on this screen, not the page's: a 720 px screen at 150% put the controls under a full-width cover
    property int viewportHeight: root._pageLoader?.viewportHeight ?? 0
    readonly property real _coverSide: {
        const above = _header.height + 12 + 14 + _titleCol.implicitHeight + 15 + (_seek.visible ? 28 : 0) + 52
            + (_volume.visible ? _volume.height + 8 : 0)
        return root.viewportHeight <= 0 ? _col.width
            : Math.min(_col.width, Math.max(96, Metrics.snap4Down(root.viewportHeight - above)))
    }

    // drawn first, so it lies under the page's own text and buttons
    CoverLight {
        pictureA: _artA
        pictureB: _artB
        x: -16
        width: parent.width + 32
        height: frame.y + frame.height + 112
        frame: Qt.rect(_cover.x + 16, _cover.y, _cover.width, _cover.height)
    }

    Column {
        id: _col
        width: parent.width

        Item {
            id: _header
            x: 4
            width: parent.width - 8
            height: Metrics.rowHeightFor(28)

            // whose page it is, on one line with its state; the track under the cover is what reads first
            ShellText {
                id: _heading
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: Math.max(0, Math.min(implicitWidth, _open.x - 12 - (Media.playing ? 0 : _state.implicitWidth)))
                text: Media.sourceLabel.length > 0 ? Media.sourceLabel : "Now Playing"
                color: Theme.text
                font.pixelSize: Settings.fontSize + 2
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            ShellText {
                id: _state
                anchors { left: _heading.right; baseline: _heading.baseline }
                visible: !Media.playing
                text: Media.stopped ? " · Stopped" : " · Paused"
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontSize
            }

            Item {
                id: _open
                readonly property bool _hot: _openHover.hovered || _openTap.pressed
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: _openText.implicitWidth + 8
                height: parent.height
                visible: Media.playerName.length > 0
                Accessible.role: Accessible.Button
                Accessible.name: "Open " + Media.sourceLabel
                Accessible.focusable: _open.enabled && _open.visible && MenuState.mediaActive
                Accessible.onPressAction: root._openPlayer()
                KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

                HoverHandler { id: _openHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: _openTap; onTapped: root._openPlayer() }

                ShellText {
                    id: _openText
                    anchors.centerIn: parent
                    text: "Open  󰏌"
                    color: _open._hot ? Theme.withAlpha(Theme.text, 0.92) : Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize + 1
                    font.weight: Font.Medium
                    ColorFade on color {}
                }
            }
        }

        Item { width: 1; height: 12 }

        ClippingRectangle {
            id: _cover
            readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
            readonly property int _decode: Math.ceil(width * _dpr)
            readonly property real _shown: Math.max(_artA.opacity, _artB.opacity)
            // with no picture to show, a low tile: the app's mark in a full square was the emptiest thing in the menu. One on
            // its way from the web keeps the square, or its arrival pushed the buttons below down
            readonly property bool _bare: Media.stableArtUrl.length === 0 && !Media.artPending && _cover._shown < 0.01
            x: Math.round((parent.width - width) / 2)
            width: _bare ? parent.width : root._coverSide
            height: _bare ? Math.min(root._coverSide, Metrics.snap4(parent.width * 0.42)) : width
            MotionBehavior on height {
                gate: root._motionOk
                NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
            }
            radius: Theme.radiusCard
            color: _appMark.shown ? Theme.blend(Theme.menuControl, Theme.accent, 0.10) : Theme.menuControl

            property bool _useA: true
            property string _curUrl: ""
            property var _pending: null
            property int _retries: 0

            function _apply(): void {
                if (!root._coverWanted) return
                const url = Media.stableArtUrl
                if (url === _cover._curUrl) return
                if (_fadeIn.running) _fadeIn.complete()
                _cover._curUrl = url
                _cover._pending = null
                _artRetry.stop()
                if (url.length === 0) {
                    _artA.opacity = 0; _artA.source = ""
                    _artB.opacity = 0; _artB.source = ""
                    return
                }
                const idle = _cover._useA ? _artB : _artA
                _cover._pending = idle
                // re-assigning an identical source is a no-op in Qt; clear first so a retry reloads
                if (String(idle.source) === url) idle.source = ""
                idle.source = url
            }

            function _status(img, isA: bool): void {
                // object identity, not URL compare: Qt normalises URLs
                if (img !== _cover._pending) return
                if (img.status === Image.Error) {
                    _cover._pending = null
                    const dead = _cover._curUrl
                    _cover._curUrl = ""
                    if (root._coverWanted) Media.artFailed(dead)
                    if (_cover._curUrl.length > 0) return
                    const shown = isA ? _artB : _artA
                    shown.opacity = 0; shown.source = ""
                    if (root._coverWanted && _cover._retries < 3) { _cover._retries++; _artRetry.restart() }
                    return
                }
                if (img.status !== Image.Ready) return
                _cover._pending = null
                _cover._retries = 0
                _cover._useA = isA
                const outgoing = isA ? _artB : _artA
                img.z = 1; outgoing.z = 0
                if (!root._motionOk) {
                    img.opacity = 1
                    outgoing.opacity = 0; outgoing.source = ""
                    return
                }
                img.opacity = 0
                _fadeIn.target = img
                _fadeIn.outgoing = outgoing
                _fadeIn.restart()
            }

            Timer {
                id: _artRetry
                interval: 2500
                onTriggered: {
                    if (!root._coverWanted) return
                    Media.retryArt()
                    _cover._curUrl = ""
                    _cover._apply()
                }
            }

            Connections { target: Media; function onStableArtUrlChanged() { _cover._apply() } }
            Connections { target: Media; function onArtKeyChanged() { _cover._retries = 0 } }
            Component.onCompleted: _cover._apply()

            NumberAnimation {
                id: _fadeIn
                property var outgoing: null
                property: "opacity"
                to: 1
                duration: Motion.ms(320)
                easing.type: Easing.OutCubic
                onFinished: {
                    const old = _fadeIn.outgoing
                    _fadeIn.outgoing = null
                    if (old && old !== _fadeIn.target) { old.opacity = 0; old.source = "" }
                }
            }

            ShellText {
                anchors.centerIn: parent
                opacity: _appMark.shown ? 0 : 1 - _cover._shown
                visible: opacity > 0.01
                text: Media.metadataPrivacyProtected ? "󰌾" : "󰝚"
                color: Theme.withAlpha(Theme.subtext, 0.45)
                font.pixelSize: Math.round(_cover.height * (_cover._bare ? 0.36 : 0.22))
            }
            ShellIcon {
                id: _appMark
                readonly property bool shown: status === Image.Ready
                anchors.centerIn: parent
                anchors.verticalCenterOffset: _cover._bare && _artOffNote.visible ? -18 : 0
                anchors.alignWhenCentered: false
                side: Math.round(_cover.height * (_cover._bare ? 0.42 : 0.3))
                opacity: 1 - _cover._shown
                visible: opacity > 0.01
                asyncSource: Media.metadataPrivacyProtected ? "" : (IconResolver.appMeta(Media.playerName)?.icon ?? "")
            }
            HoverHandler { enabled: _coverTap.enabled; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                id: _coverTap
                enabled: Media.playerName.length > 0 && !_artOffNote.visible
                onTapped: root._openPlayer()
            }
            // the app's mark alone read as a missing cover; the setting that shows it is a click away
            ActionButton {
                id: _artOffNote
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                visible: Media.remoteArtOff && !Media.metadataPrivacyProtected && _cover._shown < 0.01
                label: "Cover art from the web is off"
                accessibleName: "Cover art from the web is off; open Media settings"
                onTriggered: {
                    MenuState.setSettingsSection("media")
                    MenuState.selectTab(MenuState.settingsTab)
                }
            }
            Image {
                id: _artA
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                // uncached: caching keeps every past track's decode for the whole session
                cache: false
                sourceSize.width: _cover._decode
                sourceSize.height: _cover._decode
                opacity: 0
                visible: opacity > 0.01
                onStatusChanged: _cover._status(_artA, true)
            }
            Image {
                id: _artB
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                sourceSize.width: _cover._decode
                sourceSize.height: _cover._decode
                opacity: 0
                visible: opacity > 0.01
                onStatusChanged: _cover._status(_artB, false)
            }
            OutlineBorder {
                z: 2
                radius: _cover.radius
                outlineWidth: 1
                outlineColor: Theme.menuControlLine
            }
        }

        Item { width: 1; height: 14 }

        Column {
            id: _titleCol
            width: parent.width
            opacity: root._textOpacity
            transform: Translate { y: root._textSlide }

            EdgeFadeClip {
                id: _titleClip
                x: 4
                width: parent.width - 8
                height: _titleText.implicitHeight
                clip: _titleText.x < 0 || _titleScroll.running
                // its cut edges fade while it scrolls, as the bar's titles do
                active: _titleClip.clip
                contentX: _titleText.x
                contentWidth: _titleText.width
                fadeWidth: Math.round(_titleText.font.pixelSize * 1.25)
                readonly property real _overflow: Math.max(0, _titleText.implicitWidth - width)
                readonly property int _slideMs: Math.max(900, Math.round(_overflow / 38 * 1000))
                // a slide under way keeps the distance it started with
                on_OverflowChanged: if (_titleScroll.running) {
                    _titleText.x = 0
                    _titleScroll.restart()
                }

                HoverHandler { id: _titleHover }

                ShellText {
                    id: _titleText
                    readonly property bool _unrolled: _titleScroll.running || x < 0
                    width: _unrolled ? implicitWidth : parent.width
                    text: root._shownTitle
                    color: Theme.text
                    font.pixelSize: Settings.fontSize + 6
                    font.weight: Font.DemiBold
                    elide: _unrolled ? Text.ElideNone : Text.ElideRight
                }

                SequentialAnimation {
                    id: _titleScroll
                    running: _titleHover.hovered && _titleClip._overflow > 0 && root._motionOk
                    onRunningChanged: {
                        if (running) _titleReturn.stop()
                        else if (_titleText.x < 0 && root._motionOk) _titleReturn.restart()
                        else _titleText.x = 0
                    }
                    PauseAnimation { duration: Motion.ms(450) }
                    // linear, or the declared speed never happens
                    NumberAnimation {
                        target: _titleText; property: "x"
                        to: -_titleClip._overflow; duration: _titleClip._slideMs; easing.type: Easing.Linear
                    }
                    PauseAnimation { duration: Motion.ms(1400) }
                    NumberAnimation {
                        target: _titleText; property: "x"
                        to: 0; duration: Motion.medium; easing.type: Easing.OutCubic
                    }
                }
                NumberAnimation {
                    id: _titleReturn
                    target: _titleText; property: "x"
                    to: 0; duration: Motion.fast; easing.type: Easing.OutCubic
                }
            }

            // the line stays when a track names no artist: hiding it moved the seek bar and the buttons 25 px each time a
            // playlist mixed the two, and a second press on Next landed beside the button
            ShellText {
                x: 4
                width: parent.width - 8
                topPadding: 3
                text: root._shownSub
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontSize + 1
                elide: Text.ElideRight
            }
        }

        // the title and artist lines decide the height above, so this gap also rounds the seek bar,
        // the controls and the players card back onto the 4 px grid; off it, a card outline renders soft
        Item { width: 1; height: 12 + Metrics.snap4Up(y + 12) - (y + 12) }

        Item {
            id: _seek
            visible: Media.hasPosition
            x: 4
            width: parent.width - 8
            height: 22
            readonly property real _position: _seekTrack.previewing ? _seekTrack.shownValue : Media.positionNow
            // the minus sign of a time left is reserved either way, so the track does not shift when the label swaps
            readonly property real _timeW: Math.max(_elapsedLabel.implicitWidth, _totalLabel.implicitWidth, _leftReserve.advanceWidth)
            TextMetrics {
                id: _leftReserve
                font: _totalLabel.font
                text: Media.lengthKnown ? Media.formatRemaining(0, Media.length) : ""
            }

            ShellText {
                id: _elapsedLabel
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: _seek._timeW
                text: Media.formatElapsed(_seek._position, Media.length)
                color: _seekTrack.previewing ? Theme.withAlpha(Theme.text, 0.85) : Theme.menuTextDetail
                font.pixelSize: Settings.fontLabel
                // the colon at the digits' height, as the bar clock's: the font's own sits on the x-height
                font.features: ({ "case": 1 })
                ColorFade on color {}
            }

            SliderTrack {
                id: _seekTrack
                anchors {
                    left: _elapsedLabel.right; leftMargin: 10
                    right: _totalLabel.left; rightMargin: 10
                    verticalCenter: parent.verticalCenter
                }
                min: 0; max: Media.length; step: 0
                nudgeStep: 5
                value: Media.positionNow
                interactive: Media.canSeek && Media.lengthKnown
                showThumb: interactive
                railHeight: 4
                thumbHeight: 20
                bubbleText: Media.formatElapsed(_seekTrack.shownValue, Media.length)
                wavy: true
                waveAmplitude: Media.playing ? 2.5 : 0
                waveFlowing: Media.playing && root._motionOk && !_seekTrack.previewing
                waveSwellSource: root._swellWanted ? (() => root.swellLevel()) : null
                hitPad: 8
                commitOnRelease: true
                interactionKey: String(Media.trackRevision)
                wheelKey: "seek:" + Media.trackRevision
                wheelNeedsRest: true
                accessibleName: "Playback position"
                accessibleValueText: Media.formatTime(_seek._position) + " of "
                    + (Media.lengthKnown ? Media.formatTime(Media.length)
                        : Media.endless ? "live" : "unknown")
                onChanged: position => Media.seekToPosition(position)
            }

            ShellText {
                id: _totalLabel
                // a click swaps the length for the time left, as players do; it lasts the session
                readonly property bool _remaining: Media.showRemaining && Media.lengthKnown
                readonly property bool _on: _totalLabel.enabled && _totalLabel.visible && Media.lengthKnown && MenuState.mediaActive
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: _seek._timeW
                horizontalAlignment: Text.AlignRight
                text: _totalLabel._remaining
                        ? Media.formatRemaining(_seek._position, Media.length)
                    : Media.lengthKnown ? Media.formatTime(Media.length)
                    : Media.endless ? "LIVE" : "--:--"
                color: _totalHover.hovered || (_totalLabel._remaining && _seekTrack.previewing)
                    ? Theme.withAlpha(Theme.text, 0.85) : Theme.menuTextDetail
                font.pixelSize: Settings.fontLabel
                font.features: ({ "case": 1 })
                ColorFade on color {}
                Accessible.role: Accessible.Button
                Accessible.name: _totalLabel._remaining ? "Time left, press to show the length"
                    : "Length, press to show the time left"
                Accessible.focusable: _totalLabel._on
                Accessible.onPressAction: if (_totalLabel._on) Media.showRemaining = !Media.showRemaining
                KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }
                HoverHandler { id: _totalHover; enabled: Media.lengthKnown; margin: 6; cursorShape: Qt.PointingHandCursor }
                TapHandler { enabled: Media.lengthKnown; margin: 6; onTapped: Media.showRemaining = !Media.showRemaining }
            }
        }

        Item { width: 1; height: 6; visible: _seek.visible }

        Item {
            width: parent.width
            height: 52

            Row {
                id: _transport
                readonly property bool modeButtons: Media.canShuffle || Media.canLoop
                // a browser's video or podcast has neither: the outer places skip ten seconds instead
                readonly property bool skipButtons: !_transport.modeButtons && Media.canSeek && Media.lengthKnown
                readonly property bool _five: _transport.modeButtons || _transport.skipButtons
                readonly property real buttonWidth: _playBtn.width + _previousBtn.width * (_transport._five ? 4 : 2)
                anchors.centerIn: parent
                spacing: Math.max(0, Math.min(18, (parent.width - _transport.buttonWidth) / (_transport._five ? 4 : 2)))

                MediaButton {
                    visible: _transport.skipButtons
                    glyph: "󰴪"
                    accessibleName: "Back 10 seconds"
                    available: true
                    onTriggered: Media.seekToPosition(Media.positionNow - 10)
                }

                MediaButton {
                    id: _shuffleBtn
                    visible: _transport.modeButtons
                    glyph: "󰒟"
                    lit: Media.shuffle
                    accessibleName: Media.shuffle ? "Shuffle on" : "Shuffle off"
                    available: Media.canShuffle
                    onTriggered: Media.toggleShuffle()
                }

                MediaButton {
                    id: _previousBtn
                    glyph: "󰒮"
                    accessibleName: "Previous track"
                    available: Media.canGoPrevious
                    onTriggered: Media.previous()
                }

                Item {
                    id: _playBtn
                    readonly property bool _on: _playBtn.enabled && _playBtn.visible && Media.canTogglePlaying
                    width: 52; height: 52
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: _playBtn._on ? 1.0 : Theme.disabledOpacity
                    Accessible.role: Accessible.Button
                    Accessible.name: Media.playing ? "Pause" : "Play"
                    Accessible.focusable: _playBtn._on
                    Accessible.onPressAction: if (_playBtn._on) Media.togglePlay()
                    KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; sideways: true; onActivated: { if (control) control.Accessible.pressAction() } }
                    MotionBehavior on opacity {
                        NumberAnimation { duration: Motion.fast }
                    }

                    HoverHandler { id: _playH; enabled: _playBtn._on; cursorShape: Qt.PointingHandCursor }
                    TapHandler   { id: _playT; enabled: _playBtn._on; onTapped: Media.togglePlay() }

                    ShellText {
                        id: _playGlyph
                        anchors.centerIn: parent
                        property string shown: ""
                        readonly property string target: Media.playing ? "󰏤" : "󰐊"
                        property bool _ready: false
                        text: shown
                        color: _playH.hovered || _playT.pressed
                            ? Theme.mix(Theme.accentInk, Theme.text, 0.35) : Theme.accentInk
                        font.pixelSize: Settings.fontSize + 15
                        ColorFade on color {}

                        Component.onCompleted: { shown = target; _ready = true }
                        onTargetChanged: {
                            if (!_ready || !root._motionOk) { shown = target; return }
                            _playStamp.restart()
                        }
                        SequentialAnimation {
                            id: _playStamp
                            NumberAnimation { target: _playGlyph; property: "scale"; to: 0.72; duration: Motion.instant; easing.type: Easing.InCubic }
                            ScriptAction    { script: _playGlyph.shown = _playGlyph.target }
                            NumberAnimation { target: _playGlyph; property: "scale"; from: 0.72; to: 1.0; duration: Motion.fast; easing.type: Easing.OutQuart }
                        }
                    }
                }

                MediaButton {
                    id: _nextBtn
                    glyph: "󰒭"
                    accessibleName: "Next track"
                    available: Media.canGoNext
                    onTriggered: Media.next()
                }

                MediaButton {
                    id: _repeatBtn
                    visible: _transport.modeButtons
                    glyph: Media.loopState === MprisLoopState.Track ? "󰑘" : "󰑖"
                    lit: Media.loopState !== MprisLoopState.None
                    accessibleName: Media.loopState === MprisLoopState.Track ? "Repeat this track"
                        : Media.loopState === MprisLoopState.Playlist ? "Repeat all" : "Repeat off"
                    available: Media.canLoop
                    onTriggered: Media.cycleLoop()
                }

                MediaButton {
                    visible: _transport.skipButtons
                    glyph: "󰵱"
                    accessibleName: "Forward 10 seconds"
                    available: true
                    onTriggered: Media.seekToPosition(Media.positionNow + 10)
                }
            }
        }

        // the playing app's own level, not the computer's: Home has that one
        Item {
            id: _volume
            readonly property var _streams: root.active && MenuState.mediaActive ? Audio.playerStreams(Media.player, Audio.playbackStreams) : []
            readonly property string _app: Media.player ? Media.player.dbusName : ""
            // an app can drop its stream on a pause: the row stays, dimmed, so the cover above does not jump
            property string _seenFor: ""
            property real _held: 0
            readonly property bool _live: _volCtl.ready
            on_LiveChanged: if (_volume._live) _volume._seenFor = _volume._app
            visible: _volume._live || (_volume._seenFor.length > 0 && _volume._seenFor === _volume._app)
            enabled: _volume._live
            x: 4
            width: parent.width - 8
            height: 28
            function _set(v: real): void {
                if (_volCtl.muted && v > 0) _volume._toggleMute()
                _volCtl.setVolume(v)
                for (const n of _volume._streams.slice(1)) if (n.audio) n.audio.volume = v
            }
            function _toggleMute(): void {
                const muted = !_volCtl.muted
                _volCtl.toggleMute()
                for (const n of _volume._streams.slice(1)) if (n.audio) n.audio.muted = muted
            }
            PwVolumeControl {
                id: _volCtl
                node: _volume._streams[0] ?? null
                onUiVolumeChanged: if (_volCtl.ready) _volume._held = _volCtl.uiVolume
            }

            MediaButton {
                width: _seek._timeW
                height: 28
                available: true
                glyphSize: Settings.iconSize + 2
                glyph: _volCtl.muted ? "󰝟" : "󰕾"
                accessibleName: (_volCtl.muted ? "Unmute " : "Mute ") + (Media.sourceLabel || "the player")
                onTriggered: _volume._toggleMute()
            }
            SliderTrack {
                anchors {
                    left: parent.left; leftMargin: _seek._timeW + 10
                    right: parent.right; rightMargin: _seek._timeW + 10
                    verticalCenter: parent.verticalCenter
                }
                min: 0; max: 1; step: 0
                nudgeStep: _volCtl.stepPct
                value: _volume._held
                muted: _volCtl.muted
                hitPad: 4
                opacity: _volume._live ? 1 : Theme.disabledOpacity
                wheelKey: "playervolume"
                interactionKey: _volume._app
                accessibleName: (Media.sourceLabel || "Player") + " volume"
                accessibleValueText: _volText.text
                onChanged: v => _volume._set(v)
            }
            ShellText {
                id: _volText
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: Math.round(_volume._held * 100) + "%"
                opacity: _volume._live ? 1 : Theme.disabledOpacity
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontLabel
            }
        }
        Item { width: 1; height: 8; visible: _volume.visible }

        Column {
            width: parent.width
            visible: Media.playerCount > 1 || Media.preferredPlayer.length > 0

            SectionLabel { label: "Players" }
            SettingsCard {
                dividerIndent: 14 + Metrics.glyphSlotWidth + 10

                InlineOptionRow {
                    glyph: "󰑐"
                    label: "Automatic"
                    accessiblePrefix: "Media player"
                    Accessible.description: "Follow the active player"
                    selected: Media.preferredPlayer.length === 0
                    onTriggered: Media.preferredPlayer = ""
                }

                Repeater {
                    // keyed, as RecentNav's list is: an array model rebuilt every row when a player came or went, and the
                    // row holding the keyboard went with it
                    model: ScriptModel { values: Media.playerList }

                    InlineOptionRow {
                        required property var modelData
                        glyph: modelData.isPlaying ? "󰐊"
                            : modelData.playbackState === MprisPlaybackState.Stopped ? "󰓛" : "󰏤"
                        label: SafeText.singleLineText(Media.nameOf(modelData) || modelData.dbusName, 128)
                        status: SafeText.singleLineText(modelData.trackTitle, 128)
                        accessiblePrefix: "Media player"
                        Accessible.description: [highlighted ? "Current player" : "", status]
                            .filter(s => s.length > 0).join(" · ")
                        highlighted: modelData === Media.player
                        selected: modelData.dbusName === Media.preferredPlayer
                        onTriggered: Media.preferredPlayer = modelData.dbusName
                    }
                }
            }
        }
    }
}
