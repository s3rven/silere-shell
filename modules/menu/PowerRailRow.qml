pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"

Rectangle {
    id: root

    property string glyph: ""
    property string label: ""
    property string value: ""
    property bool interactive: true
    property bool dangerous: false
    property bool confirm: false
    property bool armed: false
    property bool tintedGlyph: false
    property string confirmLabel: "Press again"
    property int confirmTimeout: 3000
    property color accentColor: Theme.accent
    // the tint as a word or a glyph: fills and rings keep accentColor
    readonly property color _ink: Theme.inkFor(root.accentColor)

    signal triggered()

    readonly property bool _canActivate: root.enabled && root.visible && root.interactive
    readonly property bool _hot: root.enabled && root.interactive && (_hover.hovered)
    readonly property bool _showValue: root.value.length > 0 && !root.armed
    // a clipped "Mod…" loses the row's identity where a clipped value still reads, so the value
    // yields first. No fixed cap: the rail widens with the type, and "Power Saver" outgrew one.
    // 62 = the label's left offset plus the gap before it
    TextMetrics {
        id: _labelInk
        font.family:    Settings.font
        font.pixelSize: Settings.fontLabel
        font.weight:    root.armed ? Font.DemiBold : Font.Normal
        text:           root.armed ? root.confirmLabel : root.label
    }
    readonly property int _valueMaxW: Math.max(42, Math.min(Math.round(root.width * 0.52),
        root.width - 62 - Math.ceil(_labelInk.advanceWidth) - 1))
    property real _shift: root._hot || root.armed ? 0.5 : 0.0
    readonly property color _fg: root.armed
        ? Theme.text
        // a power action asks twice and has its red icon: at rest its word is no louder than Lock
        : root.dangerous && (root._hot || !root.confirm)
            ? Theme.mix(Theme.text, Theme.error, root._hot ? 0.18 : 0.08)
            : Theme.withAlpha(Theme.mix(Theme.subtext, Theme.text, 0.18), root._hot ? 0.94 : 0.78)
    readonly property color _glyphFg: root.armed
        ? Theme.error
        : root.tintedGlyph
            ? Theme.withAlpha(root._ink, root.interactive ? (root._hot ? 0.90 : 0.72) : 0.86)
            : root.dangerous
                ? Theme.withAlpha(Theme.error, root._hot ? 0.86 : 0.60)
                : root._hot ? Theme.menuTextDetail : Theme.menuTextQuiet

    width: parent ? parent.width : implicitWidth
    height: Metrics.rowHeightFor(30)
    radius: Theme.radiusInline
    antialiasing: true
    opacity: root.enabled ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity {NumberAnimation { duration: Motion.medium } }
    color: root.armed
        ? Theme.withAlpha(Theme.error, 0.105)
        : _tap.pressed
            ? Theme.withAlpha(root.dangerous ? Theme.error : root.accentColor, 0.13)
        : root._hot ? Theme.withAlpha(Theme.text, 0.045) : "transparent"

    Accessible.role: root.interactive ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.armed ? root.confirmLabel + " to " + root.label.toLowerCase() : root.label
    Accessible.description: root.value
    Accessible.focusable: root._canActivate
    Accessible.onPressAction: root.activate()
    KeyboardFocus { interactive: root._canActivate; listNavigation: true; onActivated: root.activate() }

    OutlineBorder {
        radius: root.radius
        outlineWidth: 2
        outlineColor: "transparent"
        ColorFade on outlineColor {}
    }

    function disarm(): void {
        root.armed = false
        _armTimer.stop()
    }

    function activate(): void {
        if (!root._canActivate) return
        const age = Date.now() - root._confirmStartedMs
        // after a stall or resume the click can beat the overdue disarm timer
        if (root.armed && (age < 0 || age >= root.confirmTimeout)) root.disarm()
        if (!root.confirm || root.armed) {
            // TapHandler fires once per tap, so a double-click would arm and confirm in one gesture
            if (root.armed && age < Metrics.confirmGuardMs) return
            root.disarm()
            root.triggered()
        } else {
            root.armed = true
            _armTimer.restart()
        }
    }

    onEnabledChanged: if (!root.enabled) root.disarm()
    onVisibleChanged: if (!root.visible) root.disarm()
    onInteractiveChanged: if (!root.interactive) root.disarm()
    onConfirmChanged: if (!root.confirm) root.disarm()

    onArmedChanged: {
        _confirmStartedMs = root.armed ? Date.now() : 0
        _confirmDrain.stop()
        if (!root.armed) {
            root._confirmProgress = 0.0
            return
        }
        root._confirmProgress = 1.0
        if (!ShellSettings.reduceMotion) _confirmDrain.start()
    }

    Timer {
        id: _armTimer
        interval: root.confirmTimeout
        onTriggered: root.disarm()
    }

    property real _confirmProgress: 0.0
    property real _confirmStartedMs: 0

    NumberAnimation {
        id: _confirmDrain
        target: root
        property: "_confirmProgress"
        from: 1.0
        to: 0.0
        duration: Math.max(1, root.confirmTimeout)
        easing.type: Easing.Linear
    }

    Connections {
        target: ShellSettings
        function onReduceMotionChanged(): void {
            if (ShellSettings.reduceMotion) {
                _confirmDrain.stop()
                root._confirmProgress = 0
            }
        }
    }

    PerimeterProgress {
        anchors.fill: parent
        // the ticker that drains this is a motion gate, so under reduce motion the ring would sit full for the whole window and read as "nothing is expiring"
        visible: root.armed && !ShellSettings.reduceMotion
        inset:        1.0
        cornerRadius: root.radius
        progress:     root._confirmProgress
        trackColor:   Theme.menuControlLine
        arcColor:     Theme.withAlpha(Theme.error, 0.72)
    }

    HoverHandler {
        id: _hover
        enabled: root.enabled && root.interactive
        cursorShape: root.enabled && root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    TapHandler {
        id: _tap
        enabled: root.enabled && root.interactive
        onTapped: root.activate()
    }

    ColorFade on color {}
    MotionBehavior on _shift {
        NumberAnimation { duration: Motion.ms(105); easing.type: Easing.OutCubic }
    }

    ShellText {
        id: _glyph
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        horizontalAlignment: Text.AlignHCenter
        text: root.glyph
        color: root._glyphFg
        font.pixelSize: Settings.fontSize
        transform: Translate { x: root._shift }
        ColorFade on color {}
    }

    ShellText {
        id: _value
        visible: root._showValue
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root._valueMaxW)
        text: root.value
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignRight
        color: root._hot ? Theme.menuTextMuted : Theme.menuTextDetail
        font.pixelSize: Settings.fontCaption
        font.weight: Font.Medium
        ColorFade on color {}
    }

    ShellText {
        anchors.left: _glyph.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: root._showValue ? Math.round(_value.width + 20) : 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.armed ? root.confirmLabel : root.label
        elide: Text.ElideRight
        color: root._fg
        font.pixelSize: Settings.fontLabel
        font.weight: root.armed ? Font.DemiBold : Font.Normal
        transform: Translate { x: root._shift }
        ColorFade on color {}
    }
}
