import QtQuick
import Quickshell
import "../../config"
import "../../services"

// what plays, as a record: its cover is the label and turns while it plays, the light on the grooves stays where it is,
// and the needle stands as far in as the track is. With the setting off it is the cover alone
Item {
    id: root

    property alias art: _art
    property bool disc: ShellSettings.mediaRecord
    // the corners of the cover alone
    property real radius: Theme.radiusCard
    // may it move at all
    property bool live: false
    property bool arm: false
    readonly property real side: Math.min(root.width, root.height)
    readonly property real labelSide: root.disc ? 2 * Math.round(0.31 * root.side) : 0
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    // it runs up and down like a platter instead of starting and stopping dead
    readonly property int turnMs: 9000
    readonly property bool _driven: root.live && root.visible && root.disc && Media.playing
    property real _speed: 0
    property real turn: 0
    // a small one moves half a pixel in a step: it takes every other, and the window redraws half as often
    property int _owed: 0
    Drift {
        running: root._driven || root.live && root.visible && root._speed > 0
        onStepped: ms => {
            root._owed += ms
            if (root.labelSide < 80 && root._owed < 60) return
            root._spin(root._owed)
            root._owed = 0
        }
    }
    function _spin(ms: int): void {
        root._speed += ((root._driven ? 1 : 0) - root._speed) * Math.min(1, ms / 370)
        if (!root._driven && root._speed < 0.01) root._speed = 0
        root.turn = (root.turn + 360 * root._speed * ms / root.turnMs) % 360
    }

    CoverArt {
        id: _art
        // under a whole cover only its pictures are wanted
        opacity: root.disc && _art.shown === 1 ? 0 : 1
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: root.disc ? root.labelSide : root.width
        height: root.disc ? root.labelSide : root.height
        radius: root.disc ? width / 2 : root.radius
        turn: root.disc ? root.turn : 0
        edge: !root.disc
        lift: root.disc ? Math.round(0.25 * height) : 0
        plate: root.disc ? Theme.blend(Theme.menuControlSolid, Theme.accent, 0.26) : Theme.menuControl
    }
    ShaderEffect {
        visible: root.disc && root.side > 0
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: root.side
        height: root.side
        readonly property real side: root.side
        readonly property real pixel: 1 / root._dpr
        readonly property real label: root.labelSide / 2
        readonly property color base: Theme.recordBase
        readonly property color shine: Theme.recordShine
        // the cover turns in here: turned as an item in a round clip it was drawn into a texture of its own at every step
        readonly property vector2d turn: Qt.vector2d(Math.cos(root.turn * Math.PI / 180), Math.sin(root.turn * Math.PI / 180))
        readonly property bool _aOnTop: _art.pictureA.z >= _art.pictureB.z
        readonly property Image next: _aOnTop ? _art.pictureA : _art.pictureB
        readonly property Image last: _aOnTop ? _art.pictureB : _art.pictureA
        readonly property real over: next.opacity
        readonly property real under: last.opacity
        readonly property size nextGrain: Qt.size(Math.max(1, next.implicitWidth), Math.max(1, next.implicitHeight))
        readonly property size lastGrain: Qt.size(Math.max(1, last.implicitWidth), Math.max(1, last.implicitHeight))
        fragmentShader: Qt.resolvedUrl("shaders/record.frag.qsb")
    }

    Rectangle {
        visible: root.disc
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: 2 * Math.round(root.side * 0.018) + 2
        height: width
        radius: width / 2
        antialiasing: true
        color: Theme.background
    }

    // pivot, arm and head in shares of the record's radius: down on the outer groove it stands at `_outer`, on the last
    // one at `_inner`, and beside the record at `_off`
    Item {
        id: _arm
        readonly property real _r: root.side / 2
        readonly property real _outer: 2
        readonly property real _inner: 19
        readonly property real _off: -11
        readonly property bool _down: Media.playing || !Media.stopped && root._speed > 0.4
        visible: root.arm && root.disc
        x: root.width / 2 + 0.98 * _r
        y: root.height / 2 - 0.92 * _r
        // only the lift glides: a glide on the angle started anew each second, and redrew the menu at the display's rate
        property real _set: _down ? 1 : 0
        MotionBehavior on _set {
            gate: root.live
            NumberAnimation { duration: Motion.ms(700); easing.type: Easing.InOutCubic }
        }
        rotation: _off + _set * (_outer + (_inner - _outer) * (Media.lengthKnown ? Media.positionRatio : 0.3) - _off)
        transformOrigin: Item.TopLeft
        Rectangle {
            x: -1.5; y: -0.1 * _arm._r
            width: 3; height: 1.04 * _arm._r
            radius: 1.5
            antialiasing: true
            color: Theme.recordArm
        }
        Rectangle {
            x: -4; y: -0.15 * _arm._r
            width: 8; height: 0.1 * _arm._r
            radius: 3
            antialiasing: true
            color: Theme.recordArm
        }
        Rectangle {
            x: -3.5; y: 0.92 * _arm._r
            width: 7; height: 0.14 * _arm._r
            radius: 2
            antialiasing: true
            color: Theme.recordArm
        }
        Rectangle {
            x: -8; y: -8; width: 16; height: 16; radius: 8
            antialiasing: true
            color: Theme.recordArm
            Rectangle { x: 1; y: 1; width: 14; height: 14; radius: 7; antialiasing: true; color: Theme.menuControlSolid }
        }
    }
}
