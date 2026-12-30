import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

// the tall slider: a bar with its glyph, name and number inside, for a level people reach for. The words are inked
// twice, for the fill and for the track, and each inking is cut at the level's edge, so they read on both sides of it
SliderCore {
    id: root

    property string glyph: ""
    // an app's own icon in place of the glyph; the glyph shows until it loads, or if it fails
    property string glyphSource: ""
    property string label: ""
    property string valueText: ""
    property bool muted: false
    // a click on the glyph mutes, or whatever the caller does with it
    property bool glyphClickable: false
    signal glyphClicked()
    // where its icon and words start: on the line of the rows around it
    property int lead: 10
    property int gap: 10

    function _requestGlyph(): void {
        if (root.enabled && root.visible && root.glyphClickable) root.glyphClicked()
    }

    implicitHeight: Metrics.rowHeightFor(40)
    hitPad: 4
    hitSide: 0
    tapZone: root.glyphClickable ? _glyphSlot.x + _glyphSlot.width + 4 : 0
    onZoneTapped: root._requestGlyph()
    accessibleName: root.label
    accessibleValueText: root.valueText

    readonly property bool _touched: root.hovered || root.dragging
    readonly property color _fillColor: root.muted
        ? Theme.blend(Theme.menuControl, Theme.text, root._touched ? 0.26 : 0.20)
        : Theme.blend(Theme.menuControl, Theme.accent, Math.min(1, root._depth + (root.dragging ? 0.10 : root.hovered ? 0.05 : 0)))
    readonly property color _restColor: Theme.blend(Theme.menuControl, Theme.text, root._touched ? 0.075 : 0.045)
    // deeper on a light palette, where the ink on the fill is the light one
    readonly property real _depth: ShellSettings.highContrast || Theme.luminance(Theme.background) > 0.4 ? 0.90 : 0.78
    readonly property color _fillInk: root.muted ? Theme.text
        : Theme.readableText(Theme.background, Theme.mix(Theme.menuControlSolid, Theme.accent, root._depth), 4.5)

    // pressed in by a pixel under the hand, and thinner while it is pulled long
    readonly property real _inset: root.thinned + Metrics.devicePx(root.held, root.dpr)
    readonly property real _barY: root._inset
    readonly property real _barH: Metrics.devicePx(root.height, root.dpr) - root._inset * 2
    readonly property real _start: Metrics.devicePx(root.trackStart, root.dpr)
    readonly property real _end: Metrics.devicePx(root.trackEnd, root.dpr)

    // at rest the level is one clean edge; under the hand it opens, and the handle stands in the gap
    property real _open: root._touched || root.activeFocus ? 1 : 0
    MotionBehavior on _open {
        id: _opening
        gate: root.animate
        NumberAnimation { duration: _opening.targetValue > 0.5 ? Motion.hoverIn : Motion.hoverOut; easing.type: Easing.OutCubic }
    }
    readonly property real _reach: (5 - root.held) * root._open
    readonly property real _fillEnd: Metrics.devicePx(Math.max(root._start, root.at - root._reach), root.dpr)
    readonly property real _restStart: Metrics.devicePx(Math.min(root._end, root.at + root._reach), root.dpr)

    component Words: Item {
        id: _words
        required property color ink
        width: root.width
        height: root.height
        // the keyboard's ring on the glyph, in the same ink: the accent's own vanished on the fill
        Loader {
            active: _glyphSlot.activeFocus
            x: _glyphSlot.x + Math.round((_glyphSlot.width - width) / 2)
            y: Math.round((parent.height - height) / 2)
            width: Metrics.rowHeightFor(28)
            height: width
            sourceComponent: OutlineBorder {
                radius: Theme.capsuleRadius(height)
                outlineWidth: 2
                outlineColor: Theme.withAlpha(_words.ink, Theme.focusRingAlpha)
            }
        }
        ShellText {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: _glyphSlot.x + _glyphSlot.width / 2 - parent.width / 2
            visible: _icon.status === Image.Null || _icon.status === Image.Error
            text: root.glyph
            color: Theme.withAlpha(_words.ink, _glyphHover.hovered ? 1 : 0.88)
            font.pixelSize: Settings.iconSize + 4
        }
        ShellText {
            x: _glyphSlot.x + _glyphSlot.width + root.gap
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, _number.x - 10 - x)
            text: root.label
            color: Theme.withAlpha(_words.ink, 0.95)
            font.pixelSize: Settings.fontAmple
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        ShellText {
            id: _number
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.valueText
            color: _words.ink
            font.pixelSize: Settings.fontAmpleControl
            font.weight: Font.DemiBold
        }
    }

    // one side of the level: the whole bar in its colour with the words on it, and only its own part showing. Cut
    // from the full shape, a level of 2% or 98% follows the round corners it stands in
    component Side: Item {
        id: _side
        required property real from
        required property real to
        required property color fill
        required property color ink
        x: from
        width: Math.max(0, to - from)
        height: root.height
        visible: width > 0
        clip: true
        Rectangle {
            x: root._start - _side.from
            y: root._barY
            width: root._end - root._start
            height: root._barH
            radius: Math.min(Theme.radiusControl, height / 2)
            antialiasing: true
            color: _side.fill
            ColorFade on color { gate: root.animate }
        }
        Words { x: -_side.from; ink: _side.ink }
    }
    Side { from: root._restStart; to: root._end; fill: root._restColor; ink: Theme.withAlpha(Theme.text, 0.92) }
    Side { from: root._start; to: root._fillEnd; fill: root._fillColor; ink: root._fillInk }

    Rectangle {
        visible: root._open > 0.001
        opacity: root._open
        width: Metrics.devicePx(4 - 1.6 * root.held, root.dpr)
        height: root._barH
        x: Metrics.devicePx(Math.max(root._start, Math.min(root._end - width, root.at - width / 2)), root.dpr)
        y: root._barY
        radius: Theme.capsuleRadius(width)
        antialiasing: true
        color: root.muted ? Theme.mix(Theme.subtext, Theme.text, 0.6) : Theme.sliderKnobFill(Theme.accent, root.hovered, root.dragging)
        ColorFade on color { gate: root.animate }
    }

    Item {
        id: _glyphSlot
        x: root.lead
        width: Metrics.glyphSlotWidth
        height: root.height

        ShellIcon {
            id: _icon
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            side: 20
            asynchronous: true
            visible: status === Image.Ready
            source: root.glyphSource
        }

        HoverHandler { id: _glyphHover; enabled: root.enabled && root.glyphClickable }
        Accessible.role: root.glyphClickable ? Accessible.Button : Accessible.StaticText
        Accessible.name: root.glyphClickable ? (root.muted ? "Unmute " : "Mute ") + root.accessibleName.toLowerCase() : ""
        Accessible.focusable: root.enabled && root.visible && root.glyphClickable
        Accessible.onPressAction: root._requestGlyph()
        KeyboardFocus { interactive: root.enabled && root.visible && root.glyphClickable; ringShown: false; onActivated: root._requestGlyph() }
    }
}
