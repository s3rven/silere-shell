pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

// the capture tools side by side, at the foot of Quick Actions and of Home: five of them as rows made the card half as
// long again for things each used once in a while
Item {
    id: root

    property bool live: false
    readonly property var tiles: [_shotTile, _recordTile, _soundTile, _pickTile, _textTile].filter(t => t.offered)
    // two or three tools keep a tile's size and sit in the middle, not stretched across the card
    readonly property real tileW: Math.floor(root.width / Math.max(3, root.tiles.length))
    // the room each icon stands in, to line the captions up with what stands beside the strip
    property real glyphRoom: 0
    // the surface closes first, so it is in neither the shot nor the picker's frozen frame
    signal leaving()

    width: parent ? parent.width : 0
    height: Metrics.rowHeightFor(60)
    visible: root.tiles.length > 0

    component CaptureTile: Item {
        id: _tile

        property bool offered: false
        property bool recording: false
        property string glyph: ""
        property string label: ""
        property string caption: ""
        readonly property bool _canActivate: root.live && _tile.visible && _tile.enabled
        signal triggered()
        function _activate(): void {
            if (!_tile._canActivate) return
            root.leaving()
            _tile.triggered()
        }

        visible: _tile.offered
        width: root.tileW
        height: root.height

        Accessible.role: Accessible.Button
        Accessible.name: _tile.label
        Accessible.description: _tile.recording ? _tile.caption : ""
        Accessible.focusable: _tile._canActivate
        Accessible.onPressAction: _tile._activate()
        KeyboardFocus { interactive: _tile._canActivate; listNavigation: true; onActivated: _tile._activate() }

        HoverHandler {
            id: _tileHover
            enabled: _tile._canActivate
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            id: _tileTap
            enabled: _tile._canActivate
            onTapped: _tile._activate()
        }
        HoverFill {
            anchors.fill: parent
            anchors.topMargin: 4
            anchors.bottomMargin: 4
            hovered: _tileHover.hovered
            pressed: _tileTap.pressed
        }

        ShellText {
            id: _tileGlyph
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((parent.height - height - _tileCaption.anchors.topMargin - _tileCaption.height) / 2)
            height: Math.max(implicitHeight, root.glyphRoom)
            verticalAlignment: Text.AlignVCenter
            text: _tile.glyph
            color: _tile.recording ? Theme.error : _tileHover.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.80)
            font.pixelSize: Settings.fontSize + (root.glyphRoom > 0 ? 11 : 8)
            ColorFade on color {}
        }
        ShellText {
            id: _tileCaption
            anchors.top: _tileGlyph.bottom
            anchors.topMargin: root.glyphRoom > 0 ? 4 : 2
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: _tile.caption
            color: _tile.recording ? Theme.error : _tileHover.hovered ? Theme.text : Theme.menuTextDetail
            font.pixelSize: Settings.fontLabel
            elide: Text.ElideRight
            ColorFade on color {}
        }
    }

    Row {
        x: Math.floor((root.width - root.tiles.length * root.tileW) / 2)

        CaptureTile {
            id: _shotTile
            offered: Capture.canScreenshot
            glyph: "󰹑"
            label: "Screenshot"
            caption: "Shot"
            onTriggered: Capture.screenshot()
        }
        CaptureTile {
            id: _recordTile
            offered: Capture.canRecord
            recording: Capture.recording
            glyph: Capture.recording ? "󰙦" : "󰻃"
            // until a recording runs: then it stops that one, its length in the caption's place
            label: Capture.recording ? "Stop Recording" : "Record Screen"
            caption: Capture.recording ? Capture.elapsedText : "Record"
            onTriggered: Capture.toggleRecording()
        }
        CaptureTile {
            id: _soundTile
            // while a recording runs, the tile before it stops it
            offered: Capture.canRecord && !Capture.recording
            glyph: "󱑽"
            label: "Record with Sound"
            caption: "With sound"
            onTriggered: Capture.toggleRecordingWithSound()
        }
        CaptureTile {
            id: _pickTile
            offered: Capture.canPick
            glyph: "󰈊"
            label: "Pick Color"
            caption: "Color"
            onTriggered: Capture.pickColor()
        }
        CaptureTile {
            id: _textTile
            offered: Capture.canCopyText
            glyph: "󱄽"
            label: "Copy Text"
            caption: "Text"
            onTriggered: Capture.copyText()
        }
    }
}
