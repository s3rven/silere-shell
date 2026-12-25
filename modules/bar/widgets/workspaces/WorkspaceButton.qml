pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../../config"
import "../../../../services"
import "../../../common"

Item {
    id: root

    required property int wsId
    required property bool monitorReady
    required property bool active
    required property bool occupied
    required property bool urgent
    required property var apps
    required property bool compact
    required property int iconSize
    required property real cellWidth
    required property real rowHeight
    required property bool barActive
    required property bool paging
    required property bool markerCovers
    // a notification came from here; it waits, calmer than urgent, until the workspace is visited
    property bool noticed: false
    readonly property bool _noticed: root.noticed && !root.active && !root.urgent
    property bool markerHere: root.active
    property int hiddenAppCount: 0
    property string workspaceName: ""
    // the bar above and below the row, and half the gap on each side: a click at a docked bar's screen edge or between two cells still lands
    property real hitTop: 0
    property real hitBottom: 0
    property real hitGap: 0
    readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    signal activateRequested()
    signal moveWindowRequested()
    signal anchorMenuRequested()
    signal quickActionsRequested()
    signal markerPulseRequested()
    signal hoverReported(int wsId, bool on)

    readonly property bool hovered: _hover.hovered
    readonly property bool _hoverFx: hovered && ShellSettings.barHoverHighlight
    // a slot with no workspace behind it collapses instead of being destroyed, so the strip can grow and shrink without the row rebuilding under the motion
    readonly property bool present: wsId >= 0
    readonly property bool canActivate: root.enabled && root.visible && root.present && root.barActive && !Idle.isIdle
    // an underline marker leaves the cell centre free, so the active workspace keeps its own content
    readonly property bool _blanked: root.markerHere && root.markerCovers
    readonly property bool _iconCell: ShellSettings.wsShowAppIcons && apps.length > 0
    readonly property bool _showIcons: _iconCell && !_blanked
    readonly property bool _inlineNumber: ShellSettings.wsShowNumbers && root._iconCell
    // the first window on an empty workspace swaps its ring for the app's icon: crossfaded, a cut read as a flicker
    property real _iconsIn: _iconCell ? 1 : 0
    MotionBehavior on _iconsIn {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

    width:  present ? cellWidth : 0
    height: rowHeight
    // the centred glyph is not clipped by a narrowing cell, so it has to be gone before the cell is: the fade runs shorter than the collapse on purpose
    property real _presence: present ? 1 : 0
    MotionBehavior on _presence {
        NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
    }
    visible: root.width > 0.5 || root._presence > 0.01

    function _motionAllowed(): bool {
        return root.visible && root.barActive
            && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
    }

    function _settleMotion(): void {
        _dropPulse.retire()
        _dotFadeOut.stop()
        _dotFadeIn.stop()
        root.clearMarkerPass()
        root._dotFade = root._blanked ? 0 : 1
    }

    MotionBehavior on width {
        NumberAnimation { duration: Motion.width; easing.type: Easing.OutCubic }
    }

    // a slot fading out has already lost its workspace; it keeps showing the number it had
    property int _paintedWsId: 0
    // shown instead of the slot's number where a backend's slots are places (WaylandWorkspaces.js)
    property string numberLabel: ""
    property string _paintedLabel: ""
    onNumberLabelChanged: if (root.wsId >= 0) root._paintedLabel = root.numberLabel
    onWsIdChanged: {
        if (root.wsId >= 0) {
            root._paintedWsId = root.wsId
            root._paintedLabel = root.numberLabel
        }
        // a slot paged onto another urgent workspace pulses for it, as a fresh one would
        if (_urgentFx.item) _urgentFx.item.settled = false
        root._syncHoverReport()
    }

    // the reveal and the urgent pulse animate on their own; only the blanking step needs easing here
    property real _numberShown: _blanked ? 0 : 1
    MotionBehavior on _numberShown {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
    }

    Component.onCompleted: {
        _dotFade = _blanked ? 0 : 1
        if (root.wsId >= 0) {
            root._paintedWsId = root.wsId
            root._paintedLabel = root.numberLabel
        }
    }
    Component.onDestruction: if (root._reportedHoverId >= 0)
        root.hoverReported(root._reportedHoverId, false)

    BumpAnimation {
        id: _dropPulse
        target: root
        targetProperty: "scale"
        peak: 1.12
    }

    // the menu is not a compositor feature, and this is the only pointer path into it:
    // gating it on live workspace data strands every setting when that data is absent
    function _activate(): void {
        if (!root.canActivate) return
        if (!root.monitorReady) {
            root.anchorMenuRequested()
            return
        }
        if (root.active) {
            root.markerPulseRequested()
            root.anchorMenuRequested()
        } else {
            root.activateRequested()
        }
    }

    Accessible.role: Accessible.Button
    Accessible.name: "Workspace " + root.wsId
        + (root.workspaceName.length > 0 && root.workspaceName !== String(root.wsId)
            ? ", " + root.workspaceName : "")
    Accessible.description: {
        const parts = [root.occupied ? "Occupied" : "Empty"]
        if (root.urgent) parts.push("Needs attention")
        else if (root._noticed) parts.push("Sent a notification")
        const shownApps = root.compact ? root.apps.slice(0, 1) : root.apps
        if (shownApps.length > 0) parts.push(shownApps.map(app => app.name).join(", "))
        if (root.hiddenAppCount > 0) parts.push(root.hiddenAppCount + (root.hiddenAppCount === 1 ? " more application" : " more applications"))
        return parts.join(". ")
    }
    Accessible.selected: root.active
    Accessible.focusable: root.canActivate
    Accessible.onPressAction: root._activate()
    KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

    // stable slots can change identity without the pointer moving. Clear the old identity before publishing the new one, including during teardown
    property int _reportedHoverId: -1
    function _syncHoverReport(): void {
        const next = root.hovered && root.canActivate && root.wsId >= 0 ? root.wsId : -1
        if (next === root._reportedHoverId) return
        if (root._reportedHoverId >= 0) root.hoverReported(root._reportedHoverId, false)
        root._reportedHoverId = next
        if (next >= 0) root.hoverReported(next, true)
    }
    onHoveredChanged: root._syncHoverReport()
    onCanActivateChanged: root._syncHoverReport()

    Item {
        objectName: "workspace-hit"
        x: -root.hitGap / 2
        y: -root.hitTop
        width: root.width + root.hitGap
        height: root.height + root.hitTop + root.hitBottom

        HoverHandler { id: _hover; enabled: root.canActivate; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            id: _tap
            enabled: root.canActivate
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onTapped: (eventPoint, button) => {
                if (!root.canActivate) return
                if (button === Qt.MiddleButton) {
                    if (!Compositor.caps.windowMove || !Compositor.activeToplevel) return
                    root.moveWindowRequested()
                    if (root._motionAllowed() && !_dropPulse.running) _dropPulse.start()
                    return
                }
                if (button === Qt.RightButton) {
                    if (root.markerHere) {
                        root.markerPulseRequested()
                        root.quickActionsRequested()
                    }
                    return
                }
                // a double click's first tap switches here, so its second found this cell active and opened the menu
                if (_tap.tapCount > 1) return
                root._activate()
            }
        }
    }

    on_BlankedChanged: {
        if (!root._motionAllowed()) { _dotFade = _blanked ? 0 : 1; return }
        _dotFadeOut.stop(); _dotFadeIn.stop()
        if (_blanked) _dotFadeOut.restart()
        else          _dotFadeIn.restart()
    }
    onMarkerHereChanged: if (root.markerHere) root.clearMarkerPass()
    onPagingChanged: if (root.paging) root.clearMarkerPass()
    onBarActiveChanged: if (!root.barActive) root._settleMotion()
    onVisibleChanged: if (!root.visible) root._settleMotion()

    // reduce motion, an idle session or an unseen bar stops whatever is moving
    readonly property bool _motionGlobal: Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
    on_MotionGlobalChanged: if (!root._motionGlobal) root._settleMotion()

    readonly property real _pulseOpacity: _urgentFx.item ? _urgentFx.item.pulseOpacity : 1.0
    readonly property real _shakeX: _urgentFx.item ? _urgentFx.item.shakeX : 0
    property real _dotFade: 1.0
    property real _markerPassCover: 0.0
    property int _markerPassDelayMs: 0
    readonly property bool markerPassActive: _markerPassAnim.running

    function playMarkerPass(delayMs: int): void {
        if (!root._motionAllowed() || root.markerHere || root.paging || !root.markerCovers
                || !ShellSettings.workspaceShift) return
        // restart from full opacity; a second jump must not resume the first one's fade
        _markerPassAnim.stop()
        root._markerPassCover = 0
        root._markerPassDelayMs = Math.max(0, Math.min(144, delayMs))
        _markerPassAnim.start()
    }

    function clearMarkerPass(): void {
        if (!_markerPassAnim.running && root._markerPassCover === 0) return
        _markerPassAnim.stop()
        root._markerPassCover = 0
    }

    readonly property bool _hoverReveal: ShellSettings.valuesOnHover && hovered
        && !_blanked && !ShellSettings.wsShowNumbers
    property real _revealAmt: _hoverReveal ? 1 : 0
    MotionBehavior on _revealAmt {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
    property real _dotAlpha: urgent || active || _noticed ? 1.0 : occupied ? 0.9 : 0.55
    MotionBehavior on _dotAlpha {NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }

    NumberAnimation {
        id: _dotFadeOut
        target: root; property: "_dotFade"; to: 0
        duration: Motion.ms(120); easing.type: Easing.OutCubic
    }
    SequentialAnimation {
        id: _dotFadeIn
        // start once the marker has left this cell, then finish near its arrival
        PauseAnimation  { duration: Motion.ms(45) }
        NumberAnimation { target: root; property: "_dotFade"; to: 1; duration: Motion.ms(170); easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: _markerPassAnim
        PauseAnimation { duration: root._markerPassDelayMs }
        NumberAnimation {
            target: root; property: "_markerPassCover"; to: 1
            duration: Motion.ms(72); easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: Motion.ms(16) }
        NumberAnimation {
            target: root; property: "_markerPassCover"; to: 0
            duration: Motion.ms(145); easing.type: Easing.OutCubic
        }
    }
    Loader {
        id: _urgentFx
        active: root.urgent && !root.active && ShellSettings.wsUrgentPulse
        sourceComponent: Component {
            WorkspaceUrgentFx { barActive: root.visible && root.barActive }
        }
    }

    Item {
        anchors.fill: parent
        opacity: (1 - root._markerPassCover) * root._presence

        ShellText {
            id: _number
            objectName: "workspace-number"
            readonly property real hoverWidth: Math.ceil(implicitWidth * 1.12)
            x: (parent.width - width - (root._inlineNumber ? _icons.width + Metrics.workspaceContentGap : 0)) / 2
            anchors.verticalCenter: parent.verticalCenter
            transform: Translate { x: root._shakeX }
            // a side bar turns the strip to run down it; the number stays upright
            rotation: Metrics.barVertical ? -90 : 0
            text:    root._paintedLabel.length > 0 ? root._paintedLabel : root._paintedWsId
            opacity: (ShellSettings.wsShowNumbers ? 1 : root._revealAmt)
                * root._numberShown * root._pulseOpacity
            scale:   root._blanked ? 0.6 : _tap.pressed ? 0.9 : (root._hoverFx ? 1.12 : 1)
            color:   root.urgent
                ? Theme.barInk(Theme.barWarning, true)
                : root.active || root._noticed
                ? Theme.barAccent
                : (root.occupied
                    ? (root._hoverFx ? Theme.barAccent : Theme.barText)
                    : (root._hoverFx ? Theme.barAccent : Theme.barSubtext))
            font.pixelSize: Settings.fontLabel

            MotionBehavior on scale   {NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutCubic } }
            ColorFade on color {}
        }

        Rectangle {
            id: _dot
            objectName: "workspace-dot"
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            transform: [Translate { x: root._shakeX }, PixelSnap { item: _dot; dpr: root._dpr }]
            // beside 14 px app icons the small empty ring read as a speck, so there it takes the dot's size
            width: Metrics.devicePx(Math.max(4, root.rowHeight
                * (root.urgent ? 0.29 : root.active || root.occupied || ShellSettings.wsShowAppIcons ? 0.24 : 0.16)), root._dpr)
            height: width
            radius: width / 2
            antialiasing: true
            visible: !ShellSettings.wsShowNumbers && root._iconsIn < 0.999
            opacity: (1 - root._revealAmt) * root._dotFade * (1 - root._iconsIn)
                * (root._hoverFx && !root.urgent ? Math.min(1, root._dotAlpha + 0.18)
                    : root._dotAlpha)
                * root._pulseOpacity
            color: root.urgent ? Theme.barWarning
                 : root.active || root._noticed ? Theme.barAccentMark
                 : root.occupied ? Theme.barSubtext : "transparent"
            scale: _tap.pressed ? 0.9 : (root._hoverFx ? 1.2 : 1.0)
            OutlineBorder {
                radius: _dot.radius
                outlineColor: !root.occupied && !root.urgent && !root.active ? Theme.barSubtext : "transparent"
            }

            ColorFade on color {}
            MotionBehavior on width {NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }
            MotionBehavior on scale {NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic } }
        }

        Loader {
            id: _icons
            x: root._inlineNumber ? _number.x + (_number.width + _number.hoverWidth) / 2 + Metrics.workspaceContentGap
                : (parent.width - width) / 2
            // one pixel for the repeat-window badge and one clear of the line
            y: Math.min((parent.height - height) / 2,
                parent.height - height - (root.markerCovers ? 0 : Metrics.workspaceLineInset + 2))
            transform: Translate { x: root._shakeX }
            opacity: (1 - root._revealAmt) * root._dotFade * root._iconsIn
            active: root._showIcons || (root._iconCell && root._dotFade > 0.01)
            sourceComponent: Component {
                WorkspaceAppIcons {
                    apps: root.compact ? root.apps.slice(0, 1) : root.apps
                    overflowCount: root.hiddenAppCount
                    iconSize: root.iconSize
                    pulseOpacity: root._pulseOpacity
                }
            }
        }

        // a dot, not a line: the Line marker already draws an accent line under the active workspace
        Rectangle {
            id: _noticedMark
            objectName: "workspace-noticed-mark"
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.rowHeight - height
            width: Metrics.devicePx(4, root._dpr)
            height: width
            radius: width / 2
            color: Theme.barAccentMark
            visible: root._noticed && root._iconCell
            transform: PixelSnap { item: _noticedMark; dpr: root._dpr }
        }

        Rectangle {
            id: _urgentMark
            objectName: "workspace-urgent-mark"
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.rowHeight - height
            width: Metrics.devicePx(Math.max(6, root.iconSize * 0.5), root._dpr)
            height: Metrics.devicePx(2, root._dpr)
            radius: height / 2
            color: Theme.barWarning
            visible: root.urgent && !root.active && root._iconCell
            transform: PixelSnap { item: _urgentMark; dpr: root._dpr }
        }
    }
}
