pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../../config"
import "../../../../services"

// no render layer: an FBO fringes the small sprite when scaled, and the even sprite sizes keep the gem on whole pixels
Item {
    id: root

    required property string style
    required property real rowHeight
    required property real cellWidth
    required property real targetX
    required property bool shown
    required property bool inSpecial
    required property bool urgent
    required property bool barActive
    required property bool paging
    required property bool monitorReady
    required property bool shiftEnabled
    property int workspaceId: 0
    property bool hovered: false

    readonly property bool gem: style === "gem"
    readonly property bool _dot: style === "dot"
    readonly property bool _bar: style === "bar"
    // the edge in front reaches the next cell first and the one behind catches up, so a switch shows which way it went. A
    // gem keeps its shape: pulled wide, a turned square is no gem
    readonly property int leadDuration: root.gem ? 190 : 130
    readonly property int travelDuration: root.gem ? 190 : 230

    // the row's leading trim, applied as a shift so it moves with the cells without retargeting the slide
    property real layoutOffsetX: 0
    property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
    // a 3 px line spans 3.75 device px at 1.25: a whole-pixel height on a snapped top keeps both edges hard
    readonly property PixelSnap _lineSnap: PixelSnap { item: root._bar ? root : null; dpr: root._dpr }
    transform: Translate { x: root.layoutOffsetX; y: root._bar ? root._lineSnap.y : 0 }
    readonly property real centerX: x + width / 2 + layoutOffsetX
    readonly property color tint: root.urgent ? Theme.barWarning : Theme.barAccentMark

    function _motionAllowed(): bool {
        return root.visible && root.shown && root.barActive
            && !ShellSettings.reduceMotion && !Idle.isIdle && !Motion.unseen
    }
    function _settleMotion(): void {
        _specialPulse.retire()
        _glintAnim.stop()
        _movePulseDelay.stop()
        _moveAnim.retire()
        _tapPulse.retire()
        root._glint = -1.15
    }
    function pulse(): void {
        if (!root._motionAllowed()) return
        // a restart lands the scale on rest before rising again; a quick second tap rides the first
        if (!_tapPulse.running) _tapPulse.start()
        glint()
    }
    function glint(): void {
        if ((!root.gem && !root._bar) || !root._motionAllowed()) return
        _glintAnim.restart()
    }

    readonly property real _sprite: _dot ? 2 * Math.round(rowHeight / 6)
                                         : 2 * Math.round(rowHeight / 4)
    // settled width for the caller to centre on; feeding the animated one back into targetX restarts the slide every frame
    readonly property real markerWidth: _bar ? Math.max(14, cellWidth - 8) : _sprite
    width:  (_bar ? root._widthGlide.value : markerWidth) + _stretch
    height: _bar ? Metrics.devicePx(3, root._dpr) : _sprite
    // keep the line two pixels clear of the cell edge so its halo is not clipped by the bar
    y: _bar ? rowHeight - Metrics.workspaceLineInset : (rowHeight - height) / 2
    opacity: shown ? (_bar ? 0.98 : 0.92) : 0
    visible: opacity > 0.01

    // a glide, not a restarted ease: a second switch mid-travel keeps the marker's speed instead of kicking it
    x: Math.min(root._lead.value, root._travel.value)
    readonly property real _stretch: Math.abs(root._lead.value - root._travel.value)
    readonly property bool _travelAllowed: root.shiftEnabled && !root.paging && root._motionAllowed()
    readonly property SmoothGlide _travel: SmoothGlide {
        target: root.targetX; duration: root.travelDuration; gate: root._travelAllowed
    }
    readonly property SmoothGlide _lead: SmoothGlide {
        target: root.targetX; duration: root.leadDuration; gate: root._travelAllowed
    }
    readonly property SmoothGlide _widthGlide: SmoothGlide {
        target: root.markerWidth; duration: root.travelDuration; gate: root._travelAllowed && root._bar
    }

    property real _hoverScale: root.hovered ? 1.10 : 1.0
    property real _tapScale:     1.0
    property real _moveScale:    1.0
    property real _specialScale: 1.0
    property real _glint:        -1.15
    property int _lastWorkspaceId: 0
    property real _specialOn: root.inSpecial ? 0.65 : 0
    MotionBehavior on _specialOn {
        gate: root._motionAllowed()
        NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic }
    }
    readonly property real _energy: Math.max(_specialOn,
                                              (_hoverScale - 1.0) * 4.2,
                                              (_tapScale   - 1.0) * 2.2,
                                              (_moveScale  - 1.0) * 3.0)

    readonly property real _scaleStack: _hoverScale * _tapScale * _moveScale * _specialScale
    scale: _bar ? 1 + (_scaleStack - 1) * 0.22 : _scaleStack
    transformOrigin: Item.Center

    Rectangle {
        anchors.centerIn: parent
        width:  parent.width + 14
        height: width
        radius: 4
        rotation: 45
        antialiasing: true
        color: Theme.withAlpha(root.tint, 0.34)
        opacity: root._energy * 0.22
        scale: 0.70 + root._energy * 0.22
        visible: root.gem && opacity > 0.01
    }

    // special-workspace frame; filled layers not strokes — 1px rotated borders look uneven on fractional displays
    Rectangle {
        anchors.centerIn: parent
        width:  parent.width + 16
        height: width
        radius: 4
        rotation: 45
        antialiasing: true
        color: Theme.withAlpha(root.tint, 0.20)
        opacity: root.inSpecial ? 0.62 : 0.0
        scale:   root.inSpecial ? 1.0 : 0.76
        transformOrigin: Item.Center
        visible: root.gem && opacity > 0.01
        MotionBehavior on opacity { id: _frameFade;  gate: root._motionAllowed(); NumberAnimation { duration: Motion.ms(_frameFade.targetValue > 0 ? 180 : 130); easing.type: Easing.OutCubic } }
        MotionBehavior on scale   { id: _frameScale; gate: root._motionAllowed(); NumberAnimation { duration: Motion.ms(_frameScale.targetValue >= 1 ? 210 : 130); easing.type: Easing.OutQuart } }
    }
    Rectangle {
        anchors.centerIn: parent
        width:  parent.width + 8
        height: parent.height + 8
        radius: root.gem ? 3 : height / 2
        rotation: root.gem ? 45 : 0
        antialiasing: true
        color: Theme.withAlpha(root.tint, 0.34)
        opacity: root.inSpecial ? 0.96 : 0.0
        scale:   root.inSpecial ? 1.0 : 0.68
        transformOrigin: Item.Center
        visible: !root._bar && opacity > 0.01
        MotionBehavior on opacity { id: _haloFade;  gate: root._motionAllowed(); NumberAnimation { duration: Motion.ms(_haloFade.targetValue > 0 ? 165 : 120); easing.type: Easing.OutCubic } }
        MotionBehavior on scale   { id: _haloScale; gate: root._motionAllowed(); NumberAnimation { duration: Motion.ms(_haloScale.targetValue >= 1 ? 190 : 120); easing.type: Easing.OutQuart } }
    }

    // filled rim, not a stroke (crisp on fractional displays); dot/ring reuse it as an energy-only halo
    Rectangle {
        anchors.centerIn: parent
        width:  parent.width + 4
        height: parent.height + 4
        radius: root.gem ? 3 : height / 2
        rotation: root.gem ? 45 : 0
        antialiasing: true
        color: Theme.withAlpha(root.tint, 0.30)
        opacity: root.gem ? 0.28 + root._energy * 0.30 : root._energy * 0.60
        scale: 1.0 + root._energy * (root.gem ? 0.035 : 0.10)
        visible: !root._bar && opacity > 0.01
        ColorFade on color {}
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 1
        width: parent.width + 4
        height: parent.height + 2
        radius: height / 2
        antialiasing: true
        color: Qt.rgba(0, 0, 0, 0.30)
        opacity: root._bar ? 0.45 : 0
        visible: root._bar
    }

    // a compact second rail distinguishes a special workspace without changing the main target
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: -Metrics.devicePx(3, root._dpr)
        width:  Math.max(7, parent.width * 0.42)
        height: Metrics.devicePx(2, root._dpr)
        radius: height / 2
        antialiasing: true
        color: root.tint
        opacity: root._bar ? root._specialOn * 1.35 : 0
        visible: root._bar && opacity > 0.01
    }

    Rectangle {
        z: -1
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2
        width:  parent.width + 5
        height: width
        radius: 4
        rotation: 45
        antialiasing: true
        color: Qt.rgba(0, 0, 0, 0.32)
        opacity: 0.10
        visible: root.gem
    }

    Rectangle {
        anchors.fill: parent
        radius: root.gem ? 2 : Math.min(width, height) / 2
        rotation: root.gem ? 45 : 0
        antialiasing: true
        color: root.tint
        ColorFade on color {}

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            antialiasing: true
            visible: root.gem
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.12) }
            }
        }

        Item {
            anchors.fill: parent
            clip: true
            visible: _glintAnim.running && (root.gem || root._bar)
            Rectangle {
                width: root._bar ? 7 : 2
                height: parent.height + 8
                radius: 1
                antialiasing: true
                x: {
                    const t = (root._glint + 1.15) / 2.3
                    const p = root._glintDir >= 0 ? t : 1 - t
                    // fractional on purpose: rounded, a 25 px sweep holds each pixel for several frames on a fast panel
                    return p * (parent.width + width) - width
                }
                y: -4
                rotation: root._bar ? 0 : -18
                color: Qt.rgba(1, 1, 1, root._bar ? 0.34 : 0.48)
            }
        }

    }

    BumpAnimation {
        id: _specialPulse
        target: root
        targetProperty: "_specialScale"
        peak: 1.055
    }
    property int _glintDir: 1
    SequentialAnimation {
        id: _glintAnim
        ScriptAction { script: {
            root._glintDir = (root.targetX >= root.x) ? 1 : -1
            root._glint = -1.15
        } }
        NumberAnimation { target: root; property: "_glint"; to: 1.15; duration: Motion.ms(root._bar ? 220 : 260); easing.type: Easing.OutCubic }
        ScriptAction { script: root._glint = -1.15 }
    }

    onInSpecialChanged: {
        if (!root.inSpecial || !root._motionAllowed()) return
        if (!_specialPulse.running) _specialPulse.start()
        root.glint()
    }

    onShownChanged: if (!shown) root._settleMotion()
    onBarActiveChanged: if (!barActive) root._settleMotion()
    onVisibleChanged: if (!visible) root._settleMotion()
    onShiftEnabledChanged: if (!shiftEnabled) {
        _movePulseDelay.stop()
        _moveAnim.retire()
    }

    MotionBehavior on opacity     {NumberAnimation { duration: Motion.ms(150) } }
    MotionBehavior on _hoverScale { gate: root._motionAllowed(); NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutCubic } }

    Component.onCompleted: root._lastWorkspaceId = root.workspaceId
    onWorkspaceIdChanged: {
        const previous = root._lastWorkspaceId
        root._lastWorkspaceId = root.workspaceId
        if (previous > 0 && previous !== root.workspaceId) _movePulseDelay.restart()
    }
    Timer {
        id: _movePulseDelay
        interval: 0
        onTriggered: {
            if (!root.monitorReady || root.paging || !root.shiftEnabled
                    || !root._motionAllowed() || Math.abs(root.targetX - root.x) < 2) return
            if (!_moveAnim.running) _moveAnim.start()
        }
    }

    BumpAnimation {
        id: _moveAnim
        target: root
        targetProperty: "_moveScale"
        peak: 1.08
    }

    BumpAnimation {
        id: _tapPulse
        target: root
        targetProperty: "_tapScale"
        peak: 1.14
    }

    // reduce motion, an idle session or an unseen bar stops whatever is moving
    readonly property bool _motionGlobal: Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
    on_MotionGlobalChanged: if (!root._motionGlobal) root._settleMotion()
}
