import QtQuick
import Quickshell
import "../../config"
import "../../services"

Item {
    id: root

    property real value: 0
    property color color: Theme.accent
    property color trackColor: Theme.menuTrack
    property real thickness: 3
    property real amplitude: 2
    property real wavelength: 14
    // room left clear on each side of the level, where a thumb sits
    property real endInset: 0
    property bool flowing: false
    property int flowMs: 1600
    property real waveOpacity: 1
    // how much of the level shows, left to right
    property real reveal: 1
    MotionBehavior on amplitude { NumberAnimation { duration: Motion.slow; easing.type: Easing.OutCubic } }

    implicitHeight: Metrics.snap4Up(thickness + amplitude * 2 + 2)

    readonly property real _level: Math.max(0, Math.min(root.width, root.width * Math.max(0, Math.min(1, root.value))))
    readonly property real _waveEnd: Math.max(0, root._level - root.endInset)
    readonly property real _trackStart: Math.min(root.width,
        root._level + (root._level > 0 ? Math.max(root.endInset, root.thickness) : 0))
    // read once per flow step: 0 to 1, or under 0 for no reading; the amplitude swells around its rest with it
    property var swellSource: null
    property real _swell: 0.5
    onSwellSourceChanged: root._swell = 0.5
    function swellFactor(): real {
        return root.swellSource ? 0.55 + 0.9 * root._swell : 1
    }
    function _step(): void {
        if (root.swellSource) {
            const s = Number(root.swellSource())
            const target = isFinite(s) && s >= 0 ? Math.min(1, s) : 0.5
            root._swell += (target - root._swell) * 0.3
        }
        root._flow = (root._flow + _flowTimer.interval / root.flowMs) % 1
    }
    // an outside offset, such as an intro; the flow adds its own on top
    property real phase: 0
    // accumulated, so a flow resumes where it stopped instead of snapping back to the start of its cycle
    property real _flow: 0
    readonly property real _phase: root.phase + root._flow

    readonly property real _len: Math.max(0, root._waveEnd - root.thickness)
    readonly property real _waveLength: Math.max(4, root.wavelength)
    // a level shorter than a wavelength reads as a stray tick, so the wave grows in with length
    readonly property real _amp: root.amplitude
        * Math.max(0, Math.min(1, (root._len - root._waveLength * 0.5) / root._waveLength))

    // a level too short for a line still shows as its dot: without it the track's gap opened on nothing, and a 1% bar
    // started 4 px right of the bars above and below it. Under a slider's handle the start is covered, so there it stays empty
    readonly property bool _drawn: root._len > 0 || (root._level > 0 && root.endInset <= 0)

    // a per-frame animation redraws the whole menu at the display rate, about 200 ms of CPU a second here; at 30 Hz a slow wave steps a third of a pixel and costs a quarter of that
    function flowAllowed(quiet: bool, reduced: bool): bool {
        return root.flowing && root.visible && root.opacity > 0.001
            && root._alpha > 0.001 && root.reveal > 0.001 && root.flowMs > 0
            && root._len > 0 && Math.abs(root._amp) >= 0.001
            && Motion.allowsMotion(quiet, reduced)
    }
    readonly property bool _flowing: root.flowAllowed(Idle.isQuiet, ShellSettings.reduceMotion)
    Timer {
        id: _flowTimer
        running: root._flowing
        interval: 33
        repeat: true
        onTriggered: root._step()
    }

    Rectangle {
        x: Math.min(root.width, root._trackStart - root._level * (1 - root.reveal))
        y: (root.height - root.thickness) / 2
        width: Math.max(0, root.width - x)
        height: root.thickness
        radius: root.thickness / 2
        antialiasing: true
        color: root.trackColor
        ColorFade on color {}
        visible: width > 0.5
    }

    readonly property real _alpha: root.color.a * root.waveOpacity

    Item {
        width: root.reveal >= 1 ? root.width : root._level * root.reveal
        height: root.height
        clip: root.reveal < 1

        // the curve is worked out per pixel, so a flow or a swell moves two numbers: as a path it was built, parsed and
        // cut into triangles again on every step
        ShaderEffect {
            id: _line
            readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
            width: root.width
            height: root.height
            visible: root._drawn
            transform: PixelSnap { item: _line; dpr: _line._dpr }

            readonly property real pixel: 1 / _line._dpr
            readonly property size extent: Qt.size(_line.width, _line.height)
            readonly property color color: Qt.rgba(root.color.r, root.color.g, root.color.b, root._alpha)
            // the swell takes half a wave at each end, so the line grows out of the track's centre and lands back on it
            // wherever the level stops; a constant one broke off at whatever height the length happened to end on
            readonly property vector3d span: Qt.vector3d(root.thickness / 2, root._len, Math.min(root._waveLength, root._len) / 2)
            readonly property real thick: root.thickness
            readonly property real amplitude: root._amp * root.swellFactor()
            readonly property real turn: 2 * Math.PI / root._waveLength
            readonly property real shift: root._phase * 2 * Math.PI
            fragmentShader: Qt.resolvedUrl("shaders/wave.frag.qsb")
        }
        // Qt's software renderer runs no shaders: there the level is a straight line
        Rectangle {
            visible: root._drawn && GraphicsInfo.api === GraphicsInfo.Software
            y: (root.height - root.thickness) / 2
            width: root._len + root.thickness
            height: root.thickness
            radius: root.thickness / 2
            color: Qt.rgba(root.color.r, root.color.g, root.color.b, root._alpha)
        }
    }
}
