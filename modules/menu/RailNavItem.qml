import QtQuick
import Quickshell
import "../../config"
import "../common"

Item {
    id: root

    // an outline, and the filled one of it for the tab that is open
    property string glyph: ""
    property string activeGlyph: root.glyph
    readonly property string _drawn: root.active ? root.activeGlyph : root.glyph
    property string label: ""
    property bool active: false
    // the strip draws one shared selection that glides between items
    property bool glidingSelection: false
    readonly property bool _ownsActive: root.active && !root.glidingSelection
    property color accentColor: Theme.accent
    // the tint as a word or a glyph: fills and rings keep accentColor
    readonly property color _ink: Theme.inkFor(root.accentColor)
    property int railW: 44
    // expanded drawers already provide their own labels. Keeping this tooltip open there paints it over the drawer's controls
    property bool labelPillEnabled: true
    property RailLabelGroup labels: null
    property bool _hoverReady: false
    // a plain Item has no focus reason, so read it from where the pointer was as focus arrived
    property bool _pointerFocus: false
    onActiveFocusChanged: {
        root._pointerFocus = root.activeFocus && (_hover.hovered || _tap.pressed)
        if (!root.activeFocus && root.labels && root.labels.quietItem === root) root.labels.quietItem = null
    }

    readonly property alias hovered: _hover.hovered
    readonly property bool _hot: _hover.hovered

    signal tapped()
    // the right arrow goes into the tab: its docked list or its page
    signal entered()

    width: railW
    height: Metrics.rowHeightFor(34)

    Accessible.role: Accessible.PageTab
    Accessible.name: root.label
    Accessible.focusable: true
    Accessible.selected: root.active
    Accessible.onPressAction: root.tapped()
    // a keyboard open lands here with the selection already marking it: the ring, like the label, waits for a key
    KeyboardFocus {
        id: _keys
        listNavigation: true
        ringShown: !(root.labels && root.labels.quietItem === root)
        onActivated: root.tapped()
    }
    Keys.onRightPressed: event => { event.accepted = true; root.entered() }
    function restoreFocusFrom(container: Item): bool { return _keys.restoreFrom(container) }

    Timer {
        id: _labelDelay
        interval: 80
        onTriggered: root._hoverReady = _hover.hovered
    }

    HoverHandler {
        id: _hover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: {
            if (hovered) {
                // one shared delay: a per-item one makes a sweep down the rail look like it drops labels at random
                if (root.labels && root.labels.warm) root._hoverReady = true
                else _labelDelay.restart()
            } else {
                _labelDelay.stop()
                root._hoverReady = false
                if (root.labels) root.labels.release()
            }
        }
    }
    TapHandler {
        id: _tap
        onTapped: {
            root.tapped()
        }
    }

    // Nerd Font glyphs have uneven bearings; measure ink to centre the icon in the pill
    TextMetrics {
        id: _ink
        font.family: Settings.font
        font.pixelSize: Settings.iconSize + 2
        text: root._drawn
    }

    Rectangle {
        id: _activeBg
        // the gliding selection is snapped to device pixels, so this square has to match it edge for edge
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: Metrics.devicePx(30, _dpr); height: width; radius: Theme.radiusInline
        transform: PixelSnap { item: _activeBg; dpr: _activeBg._dpr }
        antialiasing: true
        color: _tap.pressed
            ? Theme.blend(Theme.menuControl, root.accentColor, 0.10)
            : root._ownsActive ? Theme.menuControl
            : root._hot && !root.active ? Theme.withAlpha(Theme.text, 0.050) : "transparent"
        scale: _tap.pressed ? 0.94 : (root.active || root._hot ? 1.0 : 0.90)
        transformOrigin: Item.Center
        ColorFade on color {}
        MotionBehavior on scale {NumberAnimation { duration: Motion.ms(135); easing.type: Easing.OutCubic } }

        OutlineBorder {
            radius: _activeBg.radius
            outlineColor: root._ownsActive ? Theme.menuControlLine
                : _hover.hovered && !root.active ? Theme.menuControlLineHot
                : "transparent"
            ColorFade on outlineColor {}
        }
    }

    ShellText {
        id: _iconText
        // centreIn plus a float offset lands the glyph on a sub-pixel x; solve for the ink centre and snap the result instead
        x: Math.round(parent.width / 2
            - (_ink.tightBoundingRect.x + _ink.tightBoundingRect.width / 2))
        y: Math.round((parent.height - _iconText.height) / 2)
        text: root._drawn
        color: root.active
            ? Theme.mix(root._ink, Theme.text, 0.10)
            : Theme.withAlpha(Theme.mix(Theme.subtext, root._ink, _hover.hovered ? 0.24 : 0),
                               _hover.hovered ? 0.90 : 0.76)
        font.pixelSize: Settings.iconSize + 2
        scale: _tap.pressed ? 0.92 : (root.active ? 1.015 : 1.0)
        transformOrigin: Item.Center
        ColorFade on color {}
        MotionBehavior on scale {NumberAnimation { duration: Motion.ms(115); easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: _pill
        // keyboard focus only: focus won by the pointer would pin the label open after it leaves
        readonly property bool _keyboardFocus: root.activeFocus && !root._pointerFocus
            && !(root.labels && root.labels.quietItem === root)
        readonly property bool _show: root.labelPillEnabled
            && ((_hover.hovered && root._hoverReady) || _keyboardFocus)
        on_ShowChanged: if (_show && root.labels) root.labels.engage()

        x: root.railW + 7
        anchors.verticalCenter: parent.verticalCenter
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        width: Metrics.devicePx(_pillLabel.implicitWidth + 18, _dpr)
        height: Metrics.devicePx(Math.max(22, Settings.fontLabel + 8), _dpr); radius: Theme.radiusInline
        color: Theme.menuCardSolid
        antialiasing: true
        opacity: _show ? 1.0 : 0.0
        scale:   _show ? 1.0 : 0.96
        property real _slide: _show ? 0 : -3
        transform: [
            Translate { x: _pill._slide },
            PixelSnap { item: _pill; dpr: _pill._dpr }
        ]

        OutlineBorder {
            radius: _pill.radius
            outlineColor: Theme.menuCardBorder
        }
        visible: opacity > 0.01
        transformOrigin: Item.Left
        z: 10
        MotionBehavior on opacity {
            id: _pillFade
            NumberAnimation { duration: _pillFade.targetValue > 0.5 ? Motion.fast : Motion.instant; easing.type: Easing.OutCubic }
        }
        MotionBehavior on scale {
            id: _pillScale
            NumberAnimation { duration: _pillScale.targetValue >= 1 ? Motion.fast : Motion.instant; easing.type: Easing.OutCubic }
        }
        MotionBehavior on _slide {
            id: _pillSlide
            NumberAnimation { duration: _pillSlide.targetValue >= 0 ? Motion.fast : Motion.instant; easing.type: Easing.OutCubic }
        }
        ShellText {
            id: _pillLabel
            anchors.centerIn: parent
            text: root.label
            color: Theme.withAlpha(Theme.text, 0.78)
            font.pixelSize: Settings.fontLabel
        }
    }
}
