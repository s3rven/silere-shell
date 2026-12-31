pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../common"

Item {
    id: root

    property var options: []
    property var colors: []
    property int activeIndex: -1
    property int edgePadding: 4
    property int hoveredIndex: -1
    property string accessiblePrefix: ""

    onOptionsChanged: if (root.hoveredIndex >= root.options.length)
        root.hoveredIndex = -1
    onVisibleChanged: if (!visible) root.hoveredIndex = -1
    onEnabledChanged: if (!enabled) root.hoveredIndex = -1

    signal picked(int index)

    implicitHeight: Metrics.rowHeightFor(32)
    // the options that begin a group stand apart from the one before; one with a `mark` has that glyph in front
    readonly property int _markW: 10 + Math.round(14 * Metrics.typeGain)
    // what the row may take: the dots close up a little before they would run out of it
    property real room: Infinity
    readonly property real _between: root.options.reduce((sum, o, i) => sum + (o.group === true && i > 0 ? 14 : 0) + (o.mark ? root._markW : 0), 0)
    readonly property int _pitch: Math.max(29, Math.min(34,
        Math.floor((root.room - root.edgePadding * 2 - 28 - root._between) / Math.max(1, root.options.length - 1))))
    readonly property var _offsets: {
        const out = []
        let x = 0
        for (let i = 0; i < root.options.length; i++) {
            if (root.options[i].group === true && i > 0) x += 14
            if (root.options[i].mark) x += root._markW
            out.push(x)
            x += root._pitch
        }
        return out
    }
    // between two slots while the ring travels
    function _offsetAt(slot: real): real {
        const i = Math.max(0, Math.min(root._offsets.length - 1, Math.floor(slot)))
        const here = root._offsets[i] ?? 0
        return here + ((root._offsets[i + 1] ?? here) - here) * (slot - i)
    }
    implicitWidth: root.edgePadding * 2 + (root._offsets.length > 0 ? root._offsets[root._offsets.length - 1] + 28 : 0)

    function colorAt(i: int): color {
        return (colors && i >= 0 && i < colors.length) ? colors[i] : Theme.accent
    }

    Item {
        id: _chipRow
        x: root.edgePadding
        width: Math.max(0, parent.width - root.edgePadding * 2)
        height: parent.height

        Repeater {
            model: root.options

            delegate: AccentSwatch {
                id: _sw
                required property var modelData
                required property int index
                // on the row's centre, unrounded, like the ring: rounding either one alone set the chip a device pixel off it
                x: root._offsets[index] ?? 0
                y: (_chipRow.height - height) / 2
                chipColor: root.colorAt(index)
                name:      modelData.name ?? ""
                accessiblePrefix: root.accessiblePrefix
                spectrum:  modelData.spectrum === true
                active:    index === root.activeIndex
                onPicked:  root.picked(index)
                onHoverChanged: (n, h) => {
                    if (h) root.hoveredIndex = index
                    else if (root.hoveredIndex === index) root.hoveredIndex = -1
                }

                ShellText {
                    x: -root._markW - 2
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    visible: text.length > 0
                    text: _sw.modelData.mark ?? ""
                    color: Theme.menuTextQuiet
                    font.pixelSize: Settings.fontAmple + 2
                }
            }
        }
    }

    // travels by slot, not pixels: a relayout moves it with the swatches instead of chasing them
    property real _slotTarget: Math.max(0, root.activeIndex)
    onActiveIndexChanged: if (root.activeIndex >= 0) root._slotTarget = root.activeIndex
    readonly property real _slot: Math.max(0,
        Math.min(root.options.length - 1, _slotGlide.value))
    SpringGlide {
        id: _slotGlide
        target: Math.max(0, Math.min(root.options.length - 1, root._slotTarget))
        gate: root.visible && root.enabled
    }

    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    Rectangle {
        id: _selection
        // the chip plus a whole-device-pixel gap each side: an odd difference cannot centre on the grid
        width: Metrics.devicePx(24, root._dpr) + 2 * Metrics.devicePx(3, root._dpr)
        height: width
        transform: PixelSnap { item: _selection; dpr: root._dpr }
        radius: width / 2
        antialiasing: true
        color: "transparent"
        x: _chipRow.x + root._offsetAt(root._slot) + 14 - width / 2
        y: (root.height - height) / 2
        opacity: root.activeIndex >= 0 && root.activeIndex < root.options.length ? 1 : 0
        MotionBehavior on opacity {
            NumberAnimation { duration: Motion.fast }
        }

        // the chosen colour itself, not a whitened mix of it
        OutlineBorder {
            radius: _selection.radius
            outlineWidth: 2
            outlineColor: root.colorAt(root.activeIndex)
            ColorFade on outlineColor { rawSource: true }
        }
    }
}
