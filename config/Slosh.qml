import QtQuick
import "../services"

// water in a level bar. Its surface is the first three standing waves of a tank, each swinging at the pace a tank of
// this width and depth gives it and dying away; a hand that moves the level pulls the water up where the hand is.
// Every change of the level starts it, and it stops by itself: a bar nobody touches draws nothing
QtObject {
    id: root

    // the surface from wall to wall, and the water under it, in px
    required property real breadth
    required property real depth
    property bool gate: true
    // how high each of the three stands now, in px, for shaders/water.frag
    property vector3d waves: Qt.vector3d(0, 0, 0)
    // null while the water is taken down with its bar
    readonly property bool running: _tick !== null && _tick.running

    property var _height: [0, 0, 0]
    property var _speed: [0, 0, 0]
    readonly property bool _moving: root.gate && root.breadth > 0 && !ShellSettings.reduceMotion && !Idle.isIdle && !Motion.unseen
    on_MovingChanged: if (!root._moving) root._still()

    // px/s²: a bar as wide as Home's swings about once in 0.7 s
    readonly property real _gravity: 2100
    readonly property var _fading: [2.6, 3.8, 5.2]
    readonly property var _share: [1, 0.55, 0.3]
    // the highest a wave gets: less in a narrow bar, and in a nearly empty one
    readonly property real _most: Math.min(root.breadth * 0.12, root.depth * 0.45)

    function _still(): void {
        if (_tick) _tick.running = false
        root._height = [0, 0, 0]
        root._speed = [0, 0, 0]
        root.waves = Qt.vector3d(0, 0, 0)
    }
    function _pace(n: int): real {
        const k = (n + 1) * Math.PI / root.breadth
        return Math.sqrt(root._gravity * k * Math.tanh(k * Math.max(4, root.depth)))
    }
    // the level went `by` px, moved by a hand at `across`, from 0 at one wall to 1 at the other
    function push(by: real, across: real): void {
        if (!root._moving) return
        const speed = root._speed.slice()
        for (let n = 0; n < 3; n++) speed[n] += by * 2.8 * root._share[n] * Math.cos((n + 1) * Math.PI * across)
        root._speed = speed
        _tick.running = true
    }
    // the hand went `by` px along the surface and took the water with it
    function sway(by: real): void {
        if (!root._moving) return
        root._speed = [root._speed[0] - by * 1.1, root._speed[1], root._speed[2]]
        _tick.running = true
    }

    function _advance(seconds: real): void {
        const span = Math.min(seconds, 0.05)
        const steps = Math.max(1, Math.ceil(span / 0.004))
        const h = span / steps
        const height = root._height.slice(), speed = root._speed.slice(), shown = [0, 0, 0]
        let left = 0
        for (let n = 0; n < 3; n++) {
            const pace = root._pace(n)
            for (let i = 0; i < steps; i++) {
                speed[n] += (-pace * pace * height[n] - 2 * root._fading[n] * speed[n]) * h
                height[n] += speed[n] * h
            }
            // a wild hand stirs no storm: past its highest a wave takes no more
            const swing = Math.hypot(height[n], speed[n] / pace), most = 1.5 * root._most * root._share[n]
            if (swing > most) {
                height[n] *= most / swing
                speed[n] *= most / swing
            }
            left += Math.min(swing, most)
            shown[n] = height[n]
        }
        if (left < 0.12) { root._still(); return }
        root._height = height
        root._speed = speed
        root.waves = Qt.vector3d(shown[0], shown[1], shown[2])
    }

    property FrameAnimation _tick: FrameAnimation { onTriggered: root._advance(frameTime) }
}
