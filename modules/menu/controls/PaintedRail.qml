import QtQuick
import "../../../config"

// what a SliderTrack that picks a colour draws: the colours it runs through, and a knob of the one it stands at
Item {
    id: root

    required property SliderCore track
    required property var paint
    required property color knobColor
    // the knob stops half its width short of each end, so the first and last colour run on under it
    function _at(i: int): color {
        const inset = root.track.endInset
        return root.paint(Math.max(0, Math.min(1, (i / 12 * root.width - inset) / Math.max(1, root.width - inset * 2))))
    }

    Rectangle {
        id: _rail
        x: Metrics.devicePx(root.track.trackStart, root.track.dpr)
        width: Metrics.devicePx(root.track.trackEnd, root.track.dpr) - x
        height: Metrics.devicePx(14, root.track.dpr) - root.track.thinned * 2
        y: Metrics.devicePx((root.height - height) / 2, root.track.dpr)
        radius: Math.min(7 * Theme.roundness, height / 2)
        antialiasing: true
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0 / 12; color: root._at(0) }
            GradientStop { position: 1 / 12; color: root._at(1) }
            GradientStop { position: 2 / 12; color: root._at(2) }
            GradientStop { position: 3 / 12; color: root._at(3) }
            GradientStop { position: 4 / 12; color: root._at(4) }
            GradientStop { position: 5 / 12; color: root._at(5) }
            GradientStop { position: 6 / 12; color: root._at(6) }
            GradientStop { position: 7 / 12; color: root._at(7) }
            GradientStop { position: 8 / 12; color: root._at(8) }
            GradientStop { position: 9 / 12; color: root._at(9) }
            GradientStop { position: 10 / 12; color: root._at(10) }
            GradientStop { position: 11 / 12; color: root._at(11) }
            GradientStop { position: 12 / 12; color: root._at(12) }
        }
    }

    SliderHandle {
        width: Metrics.devicePx(20, root.track.dpr)
        height: width
        radius: Math.min(width / 2, 10 * Theme.roundness)
        x: Metrics.devicePx(root.track.at - width / 2, root.track.dpr)
        y: Metrics.devicePx((root.height - height) / 2, root.track.dpr)
        fillColor: root.knobColor
        outlineWidth: 3
        outlineColor: Theme.text
        hovered: root.track.hovered
        pressed: root.track.dragging
        animate: root.track.animate
    }
}
