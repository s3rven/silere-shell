import QtQuick
import Quickshell
import Quickshell.Widgets
import "../../config"
import "../../services"

// what plays, as a picture: its cover, the player's own icon where it has none, or a note until either is there
ClippingRectangle {
    id: root

    property real side: 56
    // false loads nothing
    property bool live: true
    // over the cover, dimmed under it: what a click does, or "" for the cover alone
    property string overlayGlyph: ""
    property int glyphSize: Settings.iconSize + 8
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    implicitWidth: root.side
    implicitHeight: root.side
    radius: Theme.radiusInline
    color: Theme.menuControl

    ShellText {
        anchors.centerIn: parent
        opacity: _app.shown ? 0 : 1 - _art.opacity
        visible: opacity > 0.01
        text: Media.metadataPrivacyProtected ? "󰌾" : "󰝚"
        color: Theme.withAlpha(Theme.subtext, 0.55)
        font.pixelSize: root.glyphSize
    }
    ShellIcon {
        id: _app
        readonly property bool shown: status === Image.Ready
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        side: Math.round(root.width / 2)
        opacity: 1 - _art.opacity
        visible: opacity > 0.01
        asyncSource: !root.live || Media.metadataPrivacyProtected ? ""
            : (IconResolver.appMeta(Media.playerName)?.icon ?? "")
    }
    Image {
        id: _art
        // the last cover stays up while the next one decodes, instead of blinking to the glyph
        property bool _shown: false
        anchors.fill: parent
        source: root.live ? Media.stableArtUrl : ""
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
        sourceSize.width: Math.ceil(root.width * root._dpr)
        sourceSize.height: Math.ceil(root.width * root._dpr)
        opacity: _shown ? 1 : 0
        visible: opacity > 0.01
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.overlayGlyph.length > 0 ? 1 : 0
        visible: opacity > 0.01
        color: Theme.withAlpha(Theme.background, 0.66)
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
        ShellText {
            // the glyph outlives its own fade
            property string _last: ""
            readonly property string _now: root.overlayGlyph
            on_NowChanged: if (_now.length > 0) _last = _now
            Component.onCompleted: _last = _now
            anchors.centerIn: parent
            text: _last
            color: Theme.barText
            font.pixelSize: root.glyphSize
        }
    }
    OutlineBorder {
        z: 2
        radius: root.radius
        outlineWidth: 1
        outlineColor: Theme.menuControlLine
    }
}
