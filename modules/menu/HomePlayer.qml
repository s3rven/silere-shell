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
    readonly property int _coverSide: Metrics.snap4((root._long ? 112 : 88) * Metrics.typeGain)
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
        height: root._long ? root._coverSide : Metrics.snap4Up(root._coverSide + _seek.height + _buttons.height + 24)

        CoverArt {
            anchors.fill: parent
            anchors.margins: 1
            glow: true
            live: root.visible && !ShellSettings.highContrast
            radius: Math.max(0, root.radius - 1)
            opacity: ShellSettings.highContrast ? 0 : root.glowStrength
        }

        Item {
            id: _open
            readonly property bool _on: root.live && _open.visible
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

            // the sleeve is the card's own end, as tall as it is
            Record {
                id: _cover
                sleeveWidth: root._coverSide
                radius: root.radius
                art.topRightRadius: Theme.radiusInline
                art.bottomRightRadius: Theme.radiusInline
                art.bottomLeftRadius: root._long ? root.radius : Theme.radiusInline
                live: root.live && Motion.allowsMotion(Idle.isQuiet, ShellSettings.reduceMotion)
                art.live: root.visible
                art.from: root._from
            }
            Column {
                id: _words
                x: _cover.width + 16
                y: Math.round((root._coverSide - height - (root._long && _seek.shown ? _seek.height + 6 : 0)) / 2)
                // from the buttons' width, not their place: under the title they stand by this one's
                width: root.width - 16 - (root._long ? _buttons.width + 24 : 0) - x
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

        SeekBar {
            id: _seek
            x: root._long ? _words.x : 16
            y: root._long ? _words.y + _words.height + 6 : root._coverSide + 8
            width: root._long ? _words.width : root.width - 32
            live: root.live
            ink: root.captionInk
            wheelKey: "homeseek:"
        }

        Transport {
            id: _buttons
            x: root._long ? parent.width - 16 - width : Math.round((parent.width - width) / 2)
            y: root._long ? Math.round((parent.height - height) / 2) : parent.height - height - 12
            live: root.live
            onSkipped: by => root._skip(by)
        }
    }
}
