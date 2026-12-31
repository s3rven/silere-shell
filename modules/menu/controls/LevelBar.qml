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
    // the water's color, and what the empty part stands on
    property color tint: Theme.accent
    property color ground: root.upright ? Theme.menuCard : Theme.menuControl
    // a click on the glyph mutes, or whatever the caller does with it
    property bool glyphClickable: false
    signal glyphClicked()
    // where its icon and words start: on the line of the rows around it
    property int lead: 10
    property int gap: 10
    // upright, the number and the glyph stand at its foot, and beside the glyph an arrow to a list of its own
    property bool opens: false
    property bool expanded: false
    signal opened()

    function _requestGlyph(): void {
        if (root.enabled && root.visible && root.glyphClickable) root.glyphClicked()
    }
    function _requestOpen(): void {
        if (root.enabled && root.visible && root.opens) root.opened()
    }
    // not a finger's tap, which has no button and passes for any
    TapHandler {
        enabled: root.enabled && root.opens
        acceptedButtons: Qt.RightButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onTapped: root._requestOpen()
    }
    function restorePickerFocus(picker: Item): void { _openFocus.restoreFrom(picker) }

    // upright it fills the item it stands in, turned with its start to the foot
    rotation: root.upright ? -90 : 0
    transformOrigin: Item.TopLeft
    y: root.upright && parent ? parent.height : 0
    width: root.upright && parent ? parent.height : 0
    height: root.upright && parent ? parent.width : root.implicitHeight
    corner: root.upright ? Theme.radiusCard : Theme.radiusControl
    implicitHeight: Metrics.rowHeightFor(40)
    hitPad: 4
    hitSide: 0
    tapZone: root.glyphClickable || root.opens ? _glyphSlot.x + _glyphSlot.width + 4 : 0
    onZoneTapped: if (root.opens && (!root.glyphClickable || root._pressY > _openSlot.y)) root._requestOpen(); else root._requestGlyph()
    accessibleName: root.label
    accessibleValueText: root.valueText

    readonly property bool _touched: root.hovered || root.dragging
    readonly property color _fillColor: root.muted
        ? Theme.blend(Theme.menuControl, Theme.text, root._touched ? 0.26 : 0.20)
        : Theme.blend(Theme.menuControl, root.tint, Math.min(1, root._depth + (root.dragging ? 0.10 : root.hovered ? 0.05 : 0)))
    // upright it stands on the pane itself, as a card does
    readonly property color _restColor: Theme.blend(root.ground, Theme.text, root._touched ? 0.045 : 0)
    // deeper on a light palette, where the ink on the fill is the light one
    readonly property real _depth: ShellSettings.highContrast || Theme.luminance(Theme.background) > 0.4 ? 0.90 : 0.78
    readonly property color _fillInk: root.muted ? Theme.text
        : Theme.readableText(Theme.background, Theme.mix(Theme.menuControlSolid, root.tint, root._depth), 4.5)

    // pressed in by a pixel under the hand, and thinner while it is pulled long
    readonly property real _inset: root.thinned + Metrics.devicePx(root.held, root.dpr)
    readonly property real _barY: root._inset
    readonly property real _barH: Metrics.devicePx(root.height, root.dpr) - root._inset * 2
    readonly property real _start: Metrics.devicePx(root.trackStart, root.dpr)
    readonly property real _end: Metrics.devicePx(root.trackEnd, root.dpr)

    // the bright line along the water is the handle: faint at rest, and full under the hand
    property real _open: root._touched || root.activeFocus ? 1 : 0
    MotionBehavior on _open {
        id: _opening
        gate: root.animate
        NumberAnimation { duration: _opening.targetValue > 0.5 ? Motion.hoverIn : Motion.hoverOut; easing.type: Easing.OutCubic }
    }
    readonly property real _edge: Metrics.devicePx(Math.max(root._start, Math.min(root._end, root.at)), root.dpr)

    // the level as it is seen, spring and all, moves the water. A bar that changes length moves it too, and stirs nothing
    readonly property Slosh _water: Slosh { breadth: root._barH; depth: root.at - root._start; gate: root.animate && root.visible }
    // the bar itself was moved, and its water has yet to hear of it
    function stir(by: real): void { root._water.push(by, 0.9) }
    property real _lastAt: 0
    property real _lastLength: -1
    onAtChanged: {
        const by = root.at - root._lastAt
        root._lastAt = root.at
        if (root._lastLength === root.width) root._water.push(by, root.across)
        root._lastLength = root.width
    }
    property real _lastAcross: 0.5
    onAcrossChanged: {
        if (root.dragging) root._water.sway((root.across - root._lastAcross) * root.height)
        root._lastAcross = root.across
    }

    component Words: Item {
        id: _words
        required property color ink
        width: root.width
        height: root.height
        // the keyboard's ring on the glyph or the arrow, in the same ink: the accent's own vanished on the fill
        Loader {
            readonly property Item slot: _openSlot.activeFocus ? _openSlot : _glyphSlot
            active: slot.activeFocus
            x: slot.x + Math.round((slot.width - width) / 2)
            y: slot.y + Math.round((slot.height - height) / 2)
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
            anchors.verticalCenterOffset: _glyphSlot.y + _glyphSlot.height / 2 - parent.height / 2
            rotation: root.upright ? 90 : 0
            visible: _icon.status === Image.Null || _icon.status === Image.Error
            text: root.glyph
            color: Theme.withAlpha(_words.ink, _glyphHover.hovered ? 1 : 0.88)
            font.pixelSize: Settings.iconSize + (root.upright ? 8 : 4)
        }
        ShellText {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: _openSlot.x + _openSlot.width / 2 - parent.width / 2
            anchors.verticalCenterOffset: _openSlot.y + _openSlot.height / 2 - parent.height / 2
            visible: root.opens
            // the turned bar turns it to point along the page
            text: "󰅀"
            color: Theme.withAlpha(_words.ink, _openHover.hovered || root.expanded ? 1 : 0.7)
            font.pixelSize: Settings.fontSize + 1
        }
        ShellText {
            visible: !root.upright
            x: _glyphSlot.x + _glyphSlot.width + root.gap
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, _number.x - 10 - x)
            text: root.label
            onImplicitWidthChanged: root._labelW = implicitWidth
            color: Theme.withAlpha(_words.ink, 0.95)
            font.pixelSize: Settings.fontAmple
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        ShellText {
            id: _number
            // upright, the water's surface lies along it and would cut every digit in half: it steps over it, waves and all
            readonly property real _foot: _glyphSlot.x + _glyphSlot.width + 2
            readonly property real _end: parent.width - 12 - width
            // lying, it ends the bar, and gives way to the start side
            property real _over: root.upright ? root.at > _foot - 8 && root.at < _foot + height + 8 ? height + 16 : 0
                : root.at > _end - 6 && root.at < _end + width + 6 ? -width - 18 : 0
            MotionBehavior on _over { gate: root.animate; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            x: root.upright ? _foot + _over + (height - width) / 2 : _end + _over
            anchors.verticalCenter: parent.verticalCenter
            rotation: root.upright ? 90 : 0
            text: root.valueText
            onImplicitWidthChanged: root._numberW = implicitWidth
            color: _words.ink
            font.pixelSize: root.upright ? Settings.fontSize + 6 : Settings.fontAmpleControl
            font.weight: Font.DemiBold
        }
    }

    // Qt's software renderer runs no shaders: there the level is a straight edge
    readonly property bool _plain: GraphicsInfo.api === GraphicsInfo.Software

    ShaderEffect {
        id: _tank
        visible: !root._plain
        x: root._start
        width: root._end - root._start
        height: Metrics.devicePx(root.height, root.dpr)
        readonly property real pixel: 1 / root.dpr
        readonly property size extent: Qt.size(_tank.width, _tank.height)
        property color water: root._fillColor
        property color empty: root._restColor
        property color crest: root.muted ? Theme.mix(Theme.subtext, Theme.text, 0.6)
            : Theme.sliderKnobFill(root.tint, root.hovered, root.dragging)
        ColorFade on water { gate: root.animate }
        ColorFade on empty { gate: root.animate }
        ColorFade on crest { gate: root.animate }
        readonly property vector3d waves: root._water.waves
        readonly property real inset: root._inset
        readonly property real corner: Math.min(root.corner, root._barH / 2)
        readonly property real level: root.at - root._start
        readonly property real line: 1.5 + (2.5 - root.held) * root._open
        // an empty bar nobody touches has no surface to show
        readonly property real shine: Math.max(root._open, 0.45 * Math.min(1, _tank.level / 12))
        fragmentShader: Qt.resolvedUrl("../../common/shaders/water.frag.qsb")
    }

    // while waves pass over the words, their two inks part along the water; still, or clear of them, along a straight cut
    readonly property bool _washed: !root._plain && root._water.running && (root.upright
        ? root.at < _glyphSlot.x + _glyphSlot.width + 12
        : root.at < _glyphSlot.x + _glyphSlot.width + root.gap + root._labelW + 12 || root.at > root.width - 24 - root._numberW)
    property real _labelW: 0
    property real _numberW: 0

    Item {
        y: root._barY
        width: root.width
        height: root._barH
        OutlineBorder {
            visible: ShellSettings.highContrast && root.ground.a > 0
            radius: Math.min(root.corner, root._barH / 2)
            outlineColor: Theme.menuControlLine
        }
    }

    // one side of the level: the words in the ink that reads on it, and only its own part showing
    component Side: Item {
        id: _side
        property bool sunk: false
        required property real from
        required property real to
        required property color fill
        required property color ink
        x: root._washed ? 0 : from
        width: root._washed ? root.width : Math.max(0, to - from)
        height: root.height
        visible: width > 0
        clip: !root._washed
        Rectangle {
            visible: root._plain
            x: root._start - _side.x
            y: root._barY
            width: root._end - root._start
            height: root._barH
            radius: Math.min(root.corner, height / 2)
            antialiasing: true
            color: _side.fill
            ColorFade on color { gate: root.animate }
        }
        Words {
            x: -_side.x
            ink: _side.ink
            layer.enabled: root._washed
            // text drawn once and shown again goes soft between device pixels
            layer.textureSize: Qt.size(Math.ceil(width * root.dpr * 2), Math.ceil(height * root.dpr * 2))
            layer.effect: ShaderEffect {
                property var source
                readonly property real pixel: 1 / root.dpr
                readonly property size extent: Qt.size(root.width, root.height)
                readonly property vector3d waves: root._water.waves
                readonly property real inset: root._inset
                readonly property real level: root.at
                readonly property real sunk: _side.sunk ? 1 : 0
                fragmentShader: Qt.resolvedUrl("../../common/shaders/ink.frag.qsb")
            }
        }
    }
    Side { from: root._edge; to: root._end; fill: root._restColor; ink: Theme.withAlpha(Theme.text, 0.92) }
    Side { sunk: true; from: root._start; to: root._edge; fill: root._fillColor; ink: root._fillInk }

    Item {
        id: _glyphSlot
        x: root.upright ? 12 : root.lead
        y: (root.height - height) / 2
        width: root.upright ? Metrics.rowHeightFor(28) : Metrics.glyphSlotWidth
        height: root.upright ? width : root.height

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

    Item {
        id: _openSlot
        visible: root.opens
        // at the end of the foot, as on a tile: the glyph keeps the middle, in line with the number and the bar beside it
        x: _glyphSlot.x
        y: _glyphSlot.y + _glyphSlot.height
        width: _glyphSlot.width
        height: Math.max(0, root.height - y)

        HoverHandler { id: _openHover; enabled: root.enabled && root.opens }
        Accessible.role: Accessible.Button
        Accessible.name: root.opens ? (root.expanded ? "Hide " : "Show ") + root.accessibleName.toLowerCase() + " options" : ""
        Accessible.focusable: root.enabled && root.visible && root.opens
        Accessible.onPressAction: root._requestOpen()
        KeyboardFocus { id: _openFocus; interactive: root.enabled && root.visible && root.opens; ringShown: false; onActivated: root._requestOpen() }
    }
}
