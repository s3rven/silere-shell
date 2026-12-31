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
    // where the next cover comes from: 1 the right, -1 the left, 0 in place
    property int from: 0
    // the cover as light on what is behind it: a few pixels stretched over the whole, which is blur enough. With more of
    // them a small bright spot in the cover showed as a streak
    property bool glow: false
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    implicitWidth: root.side
    implicitHeight: root.side
    radius: Theme.radiusInline
    property color plate: Theme.menuControl
    // no tile and no edge until there is a cover: a mark among other marks
    property bool bare: false
    property bool edge: true
    property color ink: Theme.withAlpha(Theme.subtext, 0.55)
    // with the player's own icon on it, a tile of its own rather than a cover that is missing
    color: root.glow || root.bare && root._empty === 1 ? "transparent" : _app.shown ? Theme.blend(root.plate, Theme.accent, 0.10) : root.plate
    // the two a cover fades between, for the light it casts (CoverLight), and how much of either is up
    readonly property alias pictureA: _one
    readonly property alias pictureB: _two
    readonly property real shown: 1 - root._empty
    property real iconSide: Math.round(Math.min(root.width, root.height) / 2)
    readonly property int _decode: root.glow ? 4 : Math.ceil(root.width * root._dpr)

    readonly property real _empty: 1 - Math.max(_one.opacity, _two.opacity)
    // as a record's label: what is on it turns inside the round edge, which stays smooth because it does not. A mark
    // stands above the spindle, or the spindle hid it and nothing showed that it turns
    property real turn: 0
    property real lift: 0
    Item {
        anchors.fill: parent
        rotation: root.turn
        opacity: root.glow ? 0 : root._empty
        visible: opacity > 0.01
        ShellText {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -root.lift
            opacity: _app.shown ? 0 : 1
            text: Media.metadataPrivacyProtected ? "󰌾" : "󰝚"
            color: root.ink
            ColorFade on color {}
            font.pixelSize: root.glyphSize
        }
        ShellIcon {
            id: _app
            readonly property bool shown: status === Image.Ready
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -root.lift
            anchors.alignWhenCentered: false
            side: root.iconSide
            visible: _app.shown
            asyncSource: root.glow || !root.live || Media.metadataPrivacyProtected ? ""
                : (IconResolver.appMeta(Media.playerName)?.icon ?? "")
        }
    }
    // two of them: the last cover stays up while the next one decodes, and the next fades in over it from the side the
    // listener skipped to
    component Picture: Image {
        id: _picture
        property real slide: 0
        x: _picture.slide
        rotation: root.turn
        // a square that turns in a circle touches it with its sides: a hair larger, and no edge shows
        scale: root.lift > 0 ? 1.03 : 1
        width: root.width
        height: root.height
        fillMode: root.glow ? Image.Stretch : Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: root._decode
        sourceSize.height: root._decode
        opacity: 0
        visible: opacity > 0.01
        onStatusChanged: root._loaded(_picture)
    }
    Picture { id: _one }
    Picture { id: _two }
    property Image _art: _one
    readonly property string _wanted: root.live ? Media.stableArtUrl : ""
    on_WantedChanged: root._show()
    Component.onCompleted: root._show()
    function _show(): void {
        _arrive.complete()
        const next = root._art === _one ? _two : _one
        next.opacity = 0
        next.source = ""
        if (root._wanted.length > 0) next.source = root._wanted
        else { root._art.opacity = 0; root._art.source = "" }
    }
    // a cover that would not load gets another try; one that is up stays
    Connections {
        target: Media
        function onArtRetried() { if (root._empty === 1) root._show() }
    }
    function _loaded(picture: Image): void {
        if (picture === root._art || String(picture.source).length === 0) return
        // a cover that fails to decode moves Media to the next candidate
        if (picture.status === Image.Error) { root._art.opacity = 0; Media.artFailed(root._wanted) }
        if (picture.status !== Image.Ready) return
        _arrive.old = root._art
        root._art = picture
        picture.z = 1
        _arrive.old.z = 0
        picture.slide = root.glow ? 0 : 10 * root.from
        if (Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion) && root.visible) _arrive.restart()
        else { picture.opacity = 1; picture.slide = 0; _arrive.settle() }
    }
    ParallelAnimation {
        id: _arrive
        property Image old: null
        function settle(): void {
            if (_arrive.old && _arrive.old !== root._art) { _arrive.old.opacity = 0; _arrive.old.source = "" }
            _arrive.old = null
        }
        onFinished: _arrive.settle()
        NumberAnimation { target: root._art; property: "opacity"; to: 1; duration: Motion.width; easing.type: Easing.OutCubic }
        NumberAnimation { target: root._art; property: "slide"; to: 0; duration: Motion.width; easing.type: Easing.OutCubic }
    }
    Rectangle {
        z: 2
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
        z: 3
        visible: root.edge && !root.glow && !(root.bare && root._empty === 1)
        radius: root.radius
        outlineWidth: 1
        outlineColor: Theme.menuControlLine
    }
}
