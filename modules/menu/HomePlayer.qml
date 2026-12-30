import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// what plays, small, on Home; its cover and title open the Now Playing page
SettingsCard {
    id: root

    property bool live: false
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

    Item {
        width: root.width
        height: Metrics.snap4Up(Math.max(_cover.height, _text.height) + 24)

        Item {
            id: _open
            readonly property bool _on: root.live && _open.visible
            width: _buttons.x - 8
            height: parent.height
            Accessible.role: Accessible.Button
            Accessible.name: "Now Playing: " + root._title
            Accessible.description: root._under
            Accessible.focusable: _open._on
            Accessible.onPressAction: _open._go()
            KeyboardFocus { interactive: _open._on; onActivated: _open._go() }
            function _go(): void { if (_open._on) MenuState.selectTab(MenuState.mediaTab) }
            HoverHandler { id: _openHover; enabled: _open._on; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: _openTap; enabled: _open._on; onTapped: _open._go() }

            CoverArt {
                id: _cover
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                live: root.visible
            }

            Column {
                id: _text
                anchors.left: _cover.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                ShellText {
                    width: parent.width
                    text: root._title
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    color: _openHover.hovered || _openTap.pressed ? Theme.text : Theme.withAlpha(Theme.text, 0.92)
                    font.pixelSize: Settings.fontSize
                    font.weight: Font.DemiBold
                    ColorFade on color {}
                }
                ShellText {
                    width: parent.width
                    text: root._under
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontLabel
                }
            }
        }

        Row {
            id: _buttons
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter

            MediaButton {
                width: 32
                glyphSize: Settings.fontSize + 6
                glyph: "󰒮"
                accessibleName: "Previous track"
                available: Media.canGoPrevious
                onTriggered: Media.previous()
            }
            MediaButton {
                width: 36
                glyphSize: Settings.fontSize + 11
                glyph: Media.playing ? "󰏤" : "󰐊"
                lit: true
                accessibleName: Media.playing ? "Pause" : "Play"
                available: Media.canTogglePlaying
                onTriggered: Media.togglePlay()
            }
            MediaButton {
                width: 32
                glyphSize: Settings.fontSize + 6
                glyph: "󰒭"
                accessibleName: "Next track"
                available: Media.canGoNext
                onTriggered: Media.next()
            }
        }
    }
}
