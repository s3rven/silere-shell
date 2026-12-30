import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

// the slim slider: a rail in two pieces, with an upright handle in the gap between them. As it comes it is a row's, 10 px
// under a handle of 20; where it stands alone it takes 18 and 28
SliderCore {
    id: root

    property bool showThumb: true
    property bool muted: false
    property bool wavy: false
    property bool waveFlowing: false
    property real waveAmplitude: 2.5
    property var waveSwellSource: null
    // what the handle stands at, over it while it is dragged: for a slider with no number beside it
    property string bubbleText: ""

    property real thumbWidth: 4
    property real thumbHeight: root.railHeight + 10
    property real railHeight: 10
    property real gap: 4
    // for a slider that picks a colour: what stands at each place of the rail, from 0 to 1. The rail is painted with it
    // from end to end, and the handle is a knob of the colour picked
    property var paint: null
    property color knobColor: Theme.accent

    property color trackColor: Theme.blend(Theme.menuTrack, Theme.text, root.hovered || root.dragging ? 0.10 : 0)
    readonly property color _fillColor: root.muted
        ? Theme.blend(Theme.menuControl, Theme.text, root.hovered || root.dragging ? 0.42 : 0.34)
        : Theme.blend(Theme.menuControl, Theme.accent, ShellSettings.highContrast ? 0.90
            : root.dragging ? 0.88 : root.hovered ? 0.82 : 0.74)
    readonly property color _handleColor: root.muted ? Theme.mix(Theme.subtext, Theme.text, root.dragging ? 0.6 : 0.2)
        : Theme.sliderKnobFill(Theme.accent, root.hovered, root.dragging)

    // every edge on whole device pixels: at 1.25 a 4 px handle and a 12 px rail are 5 and 15 of them
    readonly property real _thumbH: Metrics.devicePx(root.thumbHeight - (root.thumbHeight - 16) * root._flat, root.dpr)
    // muted, it lies flat: off reads by shape before colour
    property real _flat: root.muted ? 1 : 0
    MotionBehavior on _flat { gate: root.animate; NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }
    readonly property real _railH: Metrics.devicePx(root.railHeight - Math.max(0, root.railHeight - 6) * root._flat, root.dpr) - root.thinned * 2
    readonly property real _railY: Metrics.devicePx((root.height - root._railH) / 2, root.dpr)
    readonly property real _railRadius: Math.min(7 * Theme.roundness, root._railH / 2)
    // the corners at the gap: a cut, not a second round end
    readonly property real _cutRadius: Math.min(2, root._railRadius)
    // the gap closes in on a handle that is held
    readonly property real _reach: root.showThumb ? root.endInset + root.gap - root.held : 0
    readonly property real _fillEnd: Metrics.devicePx(root.at - root._reach, root.dpr)
    readonly property real _restStart: Metrics.devicePx(root.at + root._reach, root.dpr)

    endInset: root.paint ? 10 : root.showThumb ? root.thumbWidth / 2 : 0
    implicitHeight: Math.max(root._railH, root._thumbH)

    readonly property int _stopCount: {
        if (root.wavy || root.paint || !(root.step > 0) || !(root.max > root.min)) return 0
        const n = (root.max - root.min) / root.step
        return n <= 12 ? Math.max(0, Math.ceil(n - 0.000001) - 1) : 0
    }

    // a piece shorter than its round end is a dot that grows into it, or 2% stood beside the handle as a second one
    component Piece: Rectangle {
        required property real from
        required property real to
        x: from
        width: Math.max(0, to - from)
        height: Math.min(root._railH, root._railRadius > root._cutRadius ? Metrics.devicePx(width * 2, root.dpr) : root._railH)
        y: root._railY + Metrics.devicePx((root._railH - height) / 2, root.dpr)
        visible: !root.wavy && !root.paint && width > 0
        antialiasing: true
        ColorFade on color { gate: root.animate }
    }
    Piece {
        from: Metrics.devicePx(root.trackStart, root.dpr)
        to: root._fillEnd
        radius: root._railRadius
        topRightRadius: root._cutRadius
        bottomRightRadius: root._cutRadius
        color: root._fillColor
    }
    Piece {
        from: root._restStart
        to: Metrics.devicePx(root.trackEnd, root.dpr)
        radius: root._railRadius
        topLeftRadius: root._cutRadius
        bottomLeftRadius: root._cutRadius
        color: root.trackColor
    }

    WaveLine {
        visible: root.wavy
        x: root.trackStart
        width: Math.max(1, root.trackEnd - root.trackStart)
        height: Metrics.snap4Up(root.railHeight + 7)
        y: Math.round((root.height - height) / 2)
        value: (root.at - root.trackStart) / width
        endInset: root._reach
        thickness: root._railH
        amplitude: root.waveAmplitude
        swellSource: root.waveSwellSource
        wavelength: 16
        flowing: root.waveFlowing
        color: root._fillColor
        trackColor: root.trackColor
    }

    // the stops of a short grid, the far end, and while a drag is on, the value it catches at
    component Stop: Rectangle {
        required property real value
        property real _at: root.endInset + (root.width - root.endInset * 2) * (value - root.min) / (root.max - root.min)
        readonly property bool _clear: Math.abs(_at - root.at) > root._reach + 2
        // same parity as the rail in device px, or the dot lands half a pixel off its centre line
        width: {
            const rail = Math.round(root._railH * root.dpr)
            const d = Math.max(2, Math.round(3 * root.dpr))
            return ((rail - d) % 2 === 0 ? d : d + 1) / root.dpr
        }
        height: width
        x: Metrics.devicePx(_at - width / 2, root.dpr)
        y: Metrics.devicePx((root.height - height) / 2, root.dpr)
        radius: width / 2
        antialiasing: true
        visible: _clear
        color: _at < root.at ? Theme.withAlpha(Theme.menuControlSolid, 0.70) : Theme.withAlpha(Theme.text, 0.38)
    }
    Repeater {
        model: root._stopCount
        Stop {
            required property int index
            value: root.min + (index + 1) * root.step
        }
    }
    // where 100% is, so an empty rail still says how far it goes
    Stop {
        value: root.max
        _at: root.trackEnd - root._railH / 2
        visible: _clear && root.showThumb && !root.wavy && !root.paint
    }
    Loader {
        active: isFinite(root.detent) && root._stopCount === 0 && !root.wavy && root.held > 0
        opacity: root.held
        sourceComponent: Stop { value: root.detent }
    }

    Rectangle {
        id: _handle
        // held, it is squeezed: narrower and a little taller
        readonly property real _taller: Metrics.devicePx(root.held, root.dpr)
        visible: root.showThumb && !root.paint
        width: Metrics.devicePx(root.thumbWidth * (1 - 0.5 * root.held), root.dpr)
        height: root._thumbH + _handle._taller * 2
        x: Metrics.devicePx(root.at - width / 2, root.dpr)
        y: Metrics.devicePx((root.height - root._thumbH) / 2, root.dpr) - _handle._taller
        radius: Theme.capsuleRadius(width)
        antialiasing: true
        color: root._handleColor
        ColorFade on color { gate: root.animate }
    }

    Loader {
        active: !!root.paint
        anchors.fill: parent
        sourceComponent: PaintedRail { track: root; paint: root.paint; knobColor: root.knobColor }
    }

    Loader {
        id: _bubble
        active: root.bubbleText.length > 0
        opacity: root.held
        visible: opacity > 0.001
        x: Metrics.devicePx(Math.max(0, Math.min(root.width - width, root.at - width / 2)), root.dpr)
        y: _handle.y - height - 6 + (1 - root.held) * 4
        sourceComponent: Rectangle {
            implicitWidth: Metrics.snap4Up(_bubbleLabel.implicitWidth + 16)
            implicitHeight: Metrics.snap4Up(_bubbleLabel.implicitHeight + 6)
            radius: Theme.radiusInline
            color: Theme.menuCardSolid
            OutlineBorder { radius: parent.radius; outlineColor: Theme.menuControlLineHot }
            ShellText {
                id: _bubbleLabel
                anchors.centerIn: parent
                text: root.bubbleText
                color: Theme.text
                font.pixelSize: Settings.fontLabel
                font.features: ({ "case": 1 })
            }
        }
    }
}
