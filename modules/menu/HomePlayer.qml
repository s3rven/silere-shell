import QtQuick
import Quickshell
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../common"
import "controls"

// what plays, small, on Home; its cover and title open the Now Playing page
SettingsCard {
    id: root

    property bool live: false
    readonly property string _title: Media.displayTitle || Media.displayArtist || Media.sourceLabel || "Media"
    readonly property string _under: (Media.displayTitle.length > 0 ? Media.displayArtist : "") || Media.sourceLabel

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

            ClippingRectangle {
                id: _cover
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: 56
                radius: Theme.radiusInline
                color: Theme.menuControl

                ShellText {
                    anchors.centerIn: parent
                    opacity: _app.shown ? 0 : 1 - _art.opacity
                    visible: opacity > 0.01
                    text: Media.metadataPrivacyProtected ? "󰌾" : "󰝚"
                    color: Theme.withAlpha(Theme.subtext, 0.55)
                    font.pixelSize: Settings.iconSize + 8
                }
                // without a cover, the player's own icon, as on the Now Playing page
                ShellIcon {
                    id: _app
                    readonly property bool shown: status === Image.Ready
                    anchors.centerIn: parent
                    anchors.alignWhenCentered: false
                    side: 28
                    opacity: 1 - _art.opacity
                    visible: opacity > 0.01
                    asyncSource: !root.visible || Media.metadataPrivacyProtected ? ""
                        : (IconResolver.appMeta(Media.playerName)?.icon ?? "")
                }
                Image {
                    id: _art
                    // the last cover stays up while the next one decodes, instead of blinking to the glyph
                    property bool _shown: false
                    anchors.fill: parent
                    source: root.visible ? Media.stableArtUrl : ""
                    onSourceChanged: if (String(source).length === 0) _shown = false
                    // a cover that fails to decode moves Media to the next candidate, as Now Playing does
                    onStatusChanged: {
                        if (status === Image.Ready) _shown = true
                        else if (status === Image.Error) { _shown = false; Media.artFailed(Media.stableArtUrl) }
                    }
                    retainWhileLoading: true
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: Math.ceil(_cover.width * _cover._dpr)
                    sourceSize.height: Math.ceil(_cover.width * _cover._dpr)
                    opacity: _shown ? 1 : 0
                    visible: opacity > 0.01
                    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                OutlineBorder {
                    z: 2
                    radius: _cover.radius
                    outlineWidth: 1
                    outlineColor: Theme.menuControlLine
                }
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
