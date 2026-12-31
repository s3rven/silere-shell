pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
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
        _textSwap.stop()
        root._settleText()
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
        const above = _header.height + 12 + 14 + _titleCol.implicitHeight + 15 + (_seek.shown ? _seek.height + 10 : 0) + _controls.height
            + (_volume.visible ? _volume.height + 16 : 0)
        return root.viewportHeight <= 0 ? _col.width
            : Math.min(_col.width, Math.max(96, Metrics.snap4Down(root.viewportHeight - above)))
    }

    // drawn first, so it lies under the page's own text and buttons
    CoverLight {
        pictureA: _cover.art.pictureA
        pictureB: _cover.art.pictureB
        mark: _cover.art.mark
        x: -16
        width: parent.width + 32
        height: frame.y + frame.height + 112
        frame: Qt.rect(_cover.x + 16, _cover.y, _cover.sleeveWidth, _cover.sleeveHeight)
    }

    Column {
        id: _col
        width: parent.width

        Item {
            id: _header
            width: parent.width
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

        Record {
            id: _cover
            // the plain cover of a track without one is a low tile: the app's mark in a full square was the emptiest thing in the
            // menu. One on its way from the web keeps the square, or its arrival pushed the buttons below down
            readonly property bool _bare: !_cover.disc && Media.stableArtUrl.length === 0 && !Media.artPending && art.shown < 0.01
            readonly property real _side: _cover.disc ? Math.min(root._coverSide, Metrics.snap4(parent.width * 0.68)) : root._coverSide
            x: Math.round((parent.width - width) / 2)
            sleeveWidth: _bare ? parent.width : _side
            sleeveHeight: _bare ? Math.min(root._coverSide, Metrics.snap4(parent.width * 0.42)) : _side
            MotionBehavior on sleeveHeight {
                gate: root._motionOk && !_cover.disc
                NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
            }
            live: root._motionOk
            art.live: root.active && MenuState.mediaActive
            // on the low tile the note below needs the room
            art.iconSide: Metrics.snap4(Math.min(sleeveWidth, sleeveHeight) * (_bare && _artOffNote.visible ? 0.36 : 0.56))

            HoverHandler { enabled: _coverTap.enabled; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                id: _coverTap
                enabled: Media.playerName.length > 0 && !_artOffNote.visible
                onTapped: root._openPlayer()
            }
            // the app's mark alone read as a missing cover; the setting that shows it is a click away
            ActionButton {
                id: _artOffNote
                // on the sleeve alone, not across it and the record
                x: Math.round((_cover.sleeveWidth - width) / 2)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                visible: Media.remoteArtOff && !Media.metadataPrivacyProtected && _cover.art.shown < 0.01
                label: "Web covers are off"
                accessibleName: "Cover art from the web is off; open Media settings"
                onTriggered: {
                    MenuState.setSettingsSection("media")
                    MenuState.selectTab(MenuState.settingsTab)
                }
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
                width: parent.width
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
                width: parent.width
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

        SeekBar {
            id: _seek
            width: parent.width
            live: root.active && root.visible && MenuState.mediaActive
            flowing: root._motionOk
            swell: root._swellWanted ? (() => root.swellLevel()) : null
            wheelKey: "seek:"
        }

        Item { width: 1; height: 10; visible: _seek.shown }

        Item {
            id: _controls
            width: parent.width
            height: _middle.height + 4

            Row {
                id: _transport
                readonly property bool modeButtons: Media.canShuffle || Media.canLoop
                // a browser's video or podcast has neither: the outer places skip ten seconds instead
                readonly property bool skipButtons: !_transport.modeButtons && Media.canSeek && Media.lengthKnown
                readonly property bool _five: _transport.modeButtons || _transport.skipButtons
                anchors.centerIn: parent
                spacing: Math.max(0, Math.min(16, (parent.width - _middle.width - 80) / 2))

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

                Transport {
                    id: _middle
                    live: root._motionOk || root.active && MenuState.mediaActive
                    side: Metrics.snap4(48 * Metrics.typeGain)
                    playWidth: Metrics.snap4(76 * Metrics.typeGain)
                    onSkipped: by => by < 0 ? Media.previous() : Media.next()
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

        Item { width: 1; height: 8; visible: _volume.visible }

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
            width: parent.width
            height: Metrics.rowHeightFor(28)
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

            // the widest number, so the rail does not shift under the pointer
            TextMetrics { id: _widest; font: _volText.font; text: "100%" }
            MediaButton {
                id: _speaker
                // its glyph, not its room, starts where the times above do
                x: -Math.round((width - glyphSize) / 2)
                width: Metrics.rowHeightFor(28)
                height: parent.height
                available: true
                glyphSize: Settings.iconSize + 2
                glyph: _volCtl.muted ? "󰝟" : "󰕾"
                accessibleName: (_volCtl.muted ? "Unmute " : "Mute ") + (Media.sourceLabel || "the player")
                onTriggered: _volume._toggleMute()
            }
            SliderTrack {
                anchors {
                    left: _speaker.right; leftMargin: 6
                    right: parent.right; rightMargin: Math.ceil(_widest.advanceWidth) + 12
                    verticalCenter: parent.verticalCenter
                }
                min: 0; max: 1; step: 0
                railHeight: 4
                thumbHeight: 16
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
        Item { width: 1; height: 8; visible: _volume.visible || _players.visible }

        Column {
            id: _players
            width: parent.width
            visible: Media.playerCount > 1 || Media.preferredPlayer.length > 0

            SectionLabel { label: "Players" }
            SettingsCard {
                ample: true
                wells: true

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
