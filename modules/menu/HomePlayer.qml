import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// what plays, at the foot of Home and lit by its cover: the one place there with a colour of its own. The cover and the
// title open Now Playing
SettingsCard {
    id: root

    property bool live: false
    // a page's width puts the buttons at the end; a column's, under the title
    readonly property bool _long: root.width >= 520
    readonly property int _coverSide: Metrics.snap4(88 * Metrics.typeGain)
    // over a white, black or red cover's light, in either palette, a detail still reads at 4.5 : 1
    readonly property color captionInk: Theme.withAlpha(Theme.text, ShellSettings.highContrast ? 0.94 : 0.78)
    readonly property real glowStrength: 0.16
    // the last track's while the card leaves
    property string _title: ""
    property string _under: ""
    Binding on _title {
        when: Media.available
        value: Media.displayTitle || Media.displayArtist || Media.sourceLabel || "Media"
        restoreMode: Binding.RestoreNone
    }
    Binding on _under {
        when: Media.available
        value: (Media.displayTitle.length > 0 ? Media.displayArtist : "") || Media.sourceLabel
        restoreMode: Binding.RestoreNone
    }
    // the side the next cover comes from: of the button that was pressed, or none for a track that ended by itself
    property int _from: 0
    Timer { id: _fromHold; interval: 2000; onTriggered: root._from = 0 }
    function _skip(by: int): void {
        root._from = by
        _fromHold.restart()
        if (by > 0) Media.next()
        else Media.previous()
    }

    Item {
        id: _box
        readonly property bool suppressDividerAbove: true
        width: root.width
        height: Metrics.snap4Up(Math.max(_cover.height, root._long ? 0 : _words.height + _seek.height + _buttons.height + 4) + 24)

        CoverArt {
            anchors.fill: parent
            anchors.margins: 1
            glow: true
            live: root.visible && !ShellSettings.highContrast
            radius: Math.max(0, root.radius - 1)
            opacity: root.glowStrength
        }

        Item {
            id: _open
            readonly property bool _on: root.live && _open.visible
            x: 12
            y: 12
            width: _words.x + _words.width
            height: root._coverSide
            Accessible.role: Accessible.Button
            Accessible.name: "Now Playing: " + root._title
            Accessible.description: root._under
            Accessible.focusable: _open._on
            Accessible.onPressAction: _open._go()
            KeyboardFocus { interactive: _open._on; onActivated: _open._go() }
            function _go(): void { if (_open._on) MenuState.selectTab(MenuState.mediaTab) }
            HoverHandler { enabled: _open._on; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: _open._on; onTapped: _open._go() }

            CoverArt {
                id: _cover
                side: root._coverSide
                radius: Theme.radiusControl
                live: root.visible
                from: root._from
            }
            Column {
                id: _words
                x: _cover.width + 16
                y: root._long ? Math.round((_cover.height - height - (_seek.visible ? _seek.height + 4 : 0)) / 2) : 0
                // from the buttons' width, not their place: under the title they stand by this one's
                width: root.width - 16 - (root._long ? _buttons.width + 24 : 0) - _open.x - x
                spacing: 1
                ShellText {
                    width: parent.width
                    text: root._title
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    color: Theme.text
                    font.pixelSize: Settings.fontSize + 3
                    font.weight: Font.DemiBold
                }
                ShellText {
                    width: parent.width
                    text: root._under
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    color: root.captionInk
                    font.pixelSize: Settings.fontSize
                }
            }
        }

        Item {
            id: _seek
            visible: Media.hasPosition && Media.lengthKnown
            x: _open.x + _words.x
            y: _open.y + _words.y + _words.height + 4
            width: _words.width
            height: Media.hasPosition && Media.lengthKnown ? 20 : 0
            readonly property real _position: _track.previewing ? _track.shownValue : Media.positionNow
            component Time: ShellText {
                width: Math.ceil(_timeSize.advanceWidth) + 1
                anchors.verticalCenter: parent.verticalCenter
                color: root.captionInk
                font.pixelSize: Settings.fontLabel
                // the colon at the digits' height, as the clock's: the font's own sits on the x-height
                font.features: ({ "case": 1 })
            }
            TextMetrics { id: _timeSize; font: _elapsed.font; text: Media.formatElapsed(Media.length, Media.length) }

            Time { id: _elapsed; text: Media.formatElapsed(_seek._position, Media.length) }
            SliderTrack {
                id: _track
                anchors { left: _elapsed.right; right: _length.left; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
                min: 0; max: Media.length; step: 0
                nudgeStep: 5
                value: Media.positionNow
                interactive: root.live && Media.canSeek
                showThumb: interactive
                railHeight: 4
                thumbWidth: 12; thumbHeight: 12
                // the wave says that it plays; it flows on Now Playing only, or Home would redraw for as long as it is open
                wavy: true
                waveAmplitude: Media.playing ? 2 : 0
                hitPad: 6
                commitOnRelease: true
                interactionKey: String(Media.trackRevision)
                wheelKey: "homeseek:" + Media.trackRevision
                wheelNeedsRest: true
                accessibleName: "Playback position"
                accessibleValueText: Media.formatTime(_seek._position) + " of " + Media.formatTime(Media.length)
                onChanged: position => Media.seekToPosition(position)
            }
            Time { id: _length; anchors.right: parent.right; horizontalAlignment: Text.AlignRight; text: Media.formatTime(Media.length) }
        }

        Row {
            id: _buttons
            x: root._long ? parent.width - 16 - width
                : _seek.x + Math.round((_seek.width - width) / 2)
            y: root._long ? Math.round((parent.height - height) / 2) : _seek.y + _seek.height + 4
            spacing: 8

            MediaButton {
                height: _play.height
                glyphSize: Settings.fontSize + 10
                glyph: "󰒮"
                accessibleName: "Previous track"
                available: Media.canGoPrevious
                onTriggered: root._skip(-1)
            }
            Item {
                id: _play
                readonly property bool _on: root.live && _play.visible && Media.canTogglePlaying
                width: Metrics.snap4(64 * Metrics.typeGain)
                height: Metrics.snap4(40 * Metrics.typeGain)
                opacity: _play._on ? 1 : Theme.disabledOpacity
                MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
                Accessible.role: Accessible.Button
                Accessible.name: Media.playing ? "Pause" : "Play"
                Accessible.focusable: _play._on
                Accessible.onPressAction: if (_play._on) Media.togglePlay()
                KeyboardFocus { interactive: _play._on; listNavigation: true; onActivated: Media.togglePlay() }
                HoverHandler { id: _playHover; enabled: _play._on; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: _playTap; enabled: _play._on; onTapped: Media.togglePlay() }
                IconWell {
                    id: _face
                    anchors.fill: parent
                    lit: true
                    hovered: _playHover.hovered
                    pressed: _playTap.pressed
                }
                PlayGlyph {
                    anchors.centerIn: parent
                    side: Metrics.snap4(16 * Metrics.typeGain)
                    playing: Media.playing
                    color: _face.ink
                    animate: root.live
                }
            }
            MediaButton {
                height: _play.height
                glyphSize: Settings.fontSize + 10
                glyph: "󰒭"
                accessibleName: "Next track"
                available: Media.canGoNext
                onTriggered: root._skip(1)
            }
        }
    }
}
