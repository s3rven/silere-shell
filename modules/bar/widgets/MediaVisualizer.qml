import QtQuick
import Quickshell
import "../../../config"
import "../../../services"

// the spectrum, drawn from its levels on the graphics card: a frame from Cava sets a few numbers here, where a canvas
// painted the curve, faded it and uploaded a bar-wide picture
ShaderEffect {
    id: _viz
    anchors.fill: parent

    property bool lowPower: false
    property bool presentationActive: false
    property real edgeFadeMax: 22
    // the widget cap leaves thin bars stranded across a full-width spectrum
    readonly property real barWidthMax: followRim ? 22 : 7
    // trace the surface's lower edge: its corner arcs carry the line and the spectrum rides the straight run between them
    property bool followRim: false
    property real rimRadius: 0
    property bool _registered: false
    property bool _registeredLowPower: false

    // the media title's band in this item's coordinates; -1 where no text reads over the wave. A fixed share of the
    // height missed the title on a tall bar or in large type, and a crest crossed its letters
    property real textTop: -1
    property real textBottom: -1
    // the band as fractions of the height, kept inside the gradient and in order
    function textBand(h: real, top: real, bottom: real): var {
        if (!(h > 0) || top < 0 || !(bottom > top)) return null
        const t = Math.max(0.05, Math.min(0.9, top / h))
        return { top: t, bottom: Math.max(t + 0.02, Math.min(0.97, bottom / h)) }
    }

    readonly property bool _paintable: presentationActive && width > 0 && height > 0
    on_PaintableChanged: {
        _syncRegistration()
        _takeLevels()
    }
    onLowPowerChanged: _syncRegistration()
    Connections {
        target: Media
        function onBarHeightsChanged() { _viz._takeLevels() }
    }
    // sixteen levels to a matrix, the widest thing a shader is handed in one piece; a frame that comes while the
    // spectrum leaves is not taken, so the last one stays up for the fade
    function _takeLevels(): void {
        if (!_paintable) return
        const h = Media.barHeights, n = Math.min(96, h.length)
        let sum = 0
        for (let i = 0; i < n; i++) sum += h[i]
        for (let i = 0; i < n; i += 16) {
            const v = k => i + k < n ? h[i + k] : 0
            _viz[_viz._sets[i / 16]] = Qt.matrix4x4(v(0), v(1), v(2), v(3), v(4), v(5), v(6), v(7),
                v(8), v(9), v(10), v(11), v(12), v(13), v(14), v(15))
        }
        loud = n > 0 ? Math.min(1, sum / n) : 0
        bars = n
    }
    readonly property var _sets: ["levelsA", "levelsB", "levelsC", "levelsD", "levelsE", "levelsF"]

    function _setRegistered(want: bool): void {
        if (want) {
            if (_registered && _registeredLowPower !== lowPower) {
                Media.updateVisualizerPower(_registeredLowPower, lowPower)
                _registeredLowPower = lowPower
            }
            if (!_registered) {
                Media.registerVisualizer(lowPower)
                _registeredLowPower = lowPower
                _registered = true
            }
        } else if (_registered) {
            Media.unregisterVisualizer(_registeredLowPower)
            _registered = false
        }
    }
    function _syncRegistration(): void {
        _setRegistered(_paintable)
    }

    Component.onCompleted: _syncRegistration()
    Component.onDestruction: _setRegistered(false)

    // what the shaders read, by name; modules/common/shaders/spectrum.glsl says what each one is
    property matrix4x4 levelsA
    property matrix4x4 levelsB
    property matrix4x4 levelsC
    property matrix4x4 levelsD
    property matrix4x4 levelsE
    property matrix4x4 levelsF
    property real loud: 0
    property real bars: 0
    readonly property real pixel: 1 / (QsWindow.window ? QsWindow.window.devicePixelRatio : 1)
    readonly property size extent: Qt.size(width, height)
    readonly property color color: Theme.barAccentMark
    readonly property real kind: ["wave", "bars", "pulse"].indexOf(ShellSettings.mediaVisualizerStyle)
    readonly property real corner: followRim ? Math.max(0, Math.min(rimRadius, width / 2)) : -1
    readonly property vector4d run: Qt.vector4d(Math.max(0, corner), width - Math.max(0, corner),
        followRim ? height - 0.75 : height, height * 0.75)
    readonly property real barWidth: Metrics.devicePx(
        Math.max(2, Math.min(barWidthMax, (run.y - run.x) / Math.max(1, bars) * 0.46)), 1 / pixel)
    // the seek position splits the spectrum: what is still to come is dimmed
    readonly property bool _progressSplit: ShellSettings.mediaWidgetHelper && Media.lengthKnown
    readonly property real played: _progressSplit ? Math.round(width * Media.positionRatio) : width
    // a rim keeps the arc's lower half lit and lets it dissolve as it climbs the side
    readonly property real fade: Math.max(0.5, followRim ? Math.max(12, corner * 0.75) : Math.min(width * 0.18, edgeFadeMax))

    // fading toward the top, as a crest behind the media title reads as a strikethrough at full strength. Where the
    // title's own band is known, the ink is faintest across it
    readonly property var _band: textBand(height, textTop, textBottom)
    readonly property size knees: _band ? Qt.size(_band.top, _band.bottom) : Qt.size(0.62, 0.72)
    readonly property vector4d line: kind === 1
        ? (_band ? Qt.vector4d(0.08, 0.08, 0.24, 0.82) : Qt.vector4d(0.12, 0.55, 0.62, 0.82))
        : kind === 2 ? Qt.vector4d(1, 1, 1, 1).times(0.42 + loud * 0.45)
        : _band ? Qt.vector4d(0.06, 0.06, 0.18, 0.85) : Qt.vector4d(0.10, 0.28, 0.43, 0.85)
    readonly property vector4d body: _band ? Qt.vector4d(0, 0.06 * _band.top / _band.bottom, 0.06, 0.32)
        : Qt.vector4d(0, 0.11, 0.13, 0.32)

    visible: bars > 0
    mesh: GridMesh { resolution: Qt.size(_viz.bars * 8 + 2, 1) }
    vertexShader: Qt.resolvedUrl("../../common/shaders/spectrum.vert.qsb")
    fragmentShader: Qt.resolvedUrl("../../common/shaders/spectrum.frag.qsb")
}
