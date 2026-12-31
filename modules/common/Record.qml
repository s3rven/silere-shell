import QtQuick
import Quickshell
import "../../config"
import "../../services"

// what plays, as a record in its sleeve: the cover stands upright and whole, and the disc comes out beside it and turns
// while it plays. On a pause it goes most of the way back in, and on a new track all the way, for the next one to come
// out. With the setting off it is the sleeve alone
Item {
    id: root

    property alias art: _art
    property bool disc: ShellSettings.mediaRecord
    property real sleeveWidth: 88
    property real sleeveHeight: root.sleeveWidth
    property real radius: Theme.radiusCard
    // may it move at all
    property bool live: false
    readonly property real side: root.sleeveHeight
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    // how far the record is out: 1 shows half of it, with half of its label
    property real out: !Media.playing ? 0.34 : _change.running ? 0 : 1
    MotionBehavior on out { gate: root.live; NumberAnimation { duration: Motion.ms(460); easing.type: Easing.InOutCubic } }
    Timer { id: _change; interval: Motion.ms(520) }
    Connections {
        target: Media
        enabled: root.live && root.disc
        function onTrackRevisionChanged() { if (Media.playing) _change.restart() }
    }
    readonly property real discSide: 2 * Math.round(0.455 * root.side)
    readonly property real _middle: root.sleeveWidth - root.discSide / 2 - 4 + root.out * (root.discSide / 2 + 4 + 0.02 * root.side)

    implicitWidth: Math.round(root.disc ? Math.max(root.sleeveWidth, root._middle + root.discSide / 2) : root.sleeveWidth)
    implicitHeight: root.sleeveHeight

    // it runs up and down like a platter instead of starting and stopping dead
    readonly property int turnMs: 7000
    readonly property bool _driven: root.live && root.visible && root.disc && Media.playing
    property real _speed: 0
    property real turn: 0
    // a small one moves half a pixel in a step: it takes every other, and the window redraws half as often
    property int _owed: 0
    Drift {
        running: root._driven || root.live && root.visible && root._speed > 0
        onStepped: ms => {
            root._owed += ms
            if (root.discSide < 128 && root._owed < 60) return
            root._spin(root._owed)
            root._owed = 0
        }
    }
    function _spin(ms: int): void {
        root._speed += ((root._driven ? 1 : 0) - root._speed) * Math.min(1, ms / 370)
        if (!root._driven && root._speed < 0.01) root._speed = 0
        root.turn = (root.turn + 360 * root._speed * ms / root.turnMs) % 360
    }

    ShaderEffect {
        visible: root.disc && root.side > 0
        x: root._middle - width / 2
        y: Math.round((root.height - height) / 2)
        width: root.discSide
        height: root.discSide
        readonly property real side: root.discSide
        readonly property real pixel: 1 / root._dpr
        readonly property real label: 0.34 * root.discSide
        readonly property real lip: root.sleeveWidth - root._middle
        readonly property color base: Theme.recordBase
        readonly property color shine: Theme.recordShine
        readonly property color plate: Theme.blend(Theme.menuControlSolid, Theme.accent, 0.40)
        readonly property vector2d turn: Qt.vector2d(Math.cos(root.turn * Math.PI / 180), Math.sin(root.turn * Math.PI / 180))
        readonly property bool _aOnTop: _art.pictureA.z >= _art.pictureB.z
        readonly property Image next: _aOnTop ? _art.pictureA : _art.pictureB
        readonly property Image last: _aOnTop ? _art.pictureB : _art.pictureA
        readonly property real over: next.opacity
        readonly property real under: last.opacity
        readonly property size nextGrain: Qt.size(Math.max(1, next.implicitWidth), Math.max(1, next.implicitHeight))
        readonly property size lastGrain: Qt.size(Math.max(1, last.implicitWidth), Math.max(1, last.implicitHeight))
        readonly property Image mark: _art.markPicture.backer
        readonly property real marked: _art.markPicture.shown ? 1 : 0
        fragmentShader: Qt.resolvedUrl("shaders/record.frag.qsb")
    }

    CoverArt {
        id: _art
        width: root.sleeveWidth
        height: root.sleeveHeight
        radius: root.radius
        // the old record goes in under its own label, and the sleeve changes once that is out of sight
        hold: root.live && root.disc && _change.running && root.out > 0.32
        glyphSize: Math.round(height * 0.36)
        // solid: the record and the light stand behind it
        plate: Theme.blend(Theme.menuControlSolid, Theme.accent, 0.08)
    }
}
