import QtQuick
import "../../../config"
import "../../../services"

Item {
    id: root

    readonly property PageLoader _pageLoader: root.parent as PageLoader
    property bool active: root._pageLoader?.pageActive ?? false
    property bool powerOpen: root._pageLoader?.powerOpen ?? false
    // the surface this page is on: the panel on the bar, or Settings' own. Read where it is needed and never bound:
    // a handler set off by the surface closing has to see it closed
    property bool onSettingsSurface: false
    function _surfaceOpen(): bool { return root.onSettingsSurface ? MenuState.settingsActive : MenuState.menuOpen }

    property bool animateOnCreate: root._pageLoader?.animateOnCreate ?? false
    // a page with an asynchronous body begins its reveal when that body is ready, so the fade does not finish over an empty header
    property bool revealReady: true
    // a widening panel can have its body ready before there is room to paint it
    property bool viewportReady: root._pageLoader?.viewportReady ?? true
    property bool _awaitingEnter: false

    signal pageShown()
    signal pageHidden()

    width: parent ? parent.width : 0
    enabled: root.active && !root.powerOpen
    // an asynchronous Loader parents the page before its build finishes and onCompleted runs, so a page that
    // starts opaque draws its half-built rows for every frame the build spans: hidden until onCompleted decides
    opacity: 0
    visible: opacity > 0.001
    property real _pageShift: 0
    property real _pageLift: 0
    property real _transitionDirection: 1
    transform: Translate { x: root._pageShift; y: root._pageLift }

    readonly property bool _motionAllowed: Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
    property bool _announcedActive: false

    function _announceShown(): void {
        if (!root.active || root._announcedActive) return
        root._announcedActive = true
        root.pageShown()
    }

    function _announceHidden(): void {
        if (!root._announcedActive) return
        root._announcedActive = false
        root.pageHidden()
    }

    function settleVisual(shown: bool): void {
        _enter.stop()
        _exit.stop()
        root._awaitingEnter = false
        root.opacity = shown ? 1.0 : 0.0
        root._pageShift = 0
        root._pageLift = 0
        if (!root._surfaceOpen()) root._announceHidden()
    }

    function _startEnter(): void {
        if (!root._awaitingEnter || _lead.running || !root.revealReady || !root.viewportReady || !root.active) return
        root._awaitingEnter = false
        if (!root._surfaceOpen() || !root._motionAllowed) root.settleVisual(root.active)
        else _enter.restart()
    }

    function _prepareEnter(): void {
        if (root.opacity < 0.01) {
            root._pageShift = Motion.pageOffset * root._transitionDirection
            root._pageLift = Motion.pageLift
        }
        root._awaitingEnter = true
        if (root.opacity < 0.01 && root._motionAllowed) _lead.restart()
        root._startEnter()
    }
    // counted from the click, whichever way it goes: the page before is all but gone by then, so no two are read at once
    Timer { id: _lead; interval: Motion.ms(60); onTriggered: root._startEnter() }

    onRevealReadyChanged: if (root.revealReady) root._startEnter()
    onViewportReadyChanged: if (root.viewportReady) root._startEnter()

    property bool _menuOpenSettled: false
    // an asynchronous build delivers active before onCompleted, while _menuOpenSettled is still false: settling then drew
    // the half-built page at full opacity for the frames the build spans, and onCompleted hid it again to fade it in
    property bool _completed: false
    function _noteSurface(): void {
        if (!root._surfaceOpen()) root._menuOpenSettled = false
        else Qt.callLater(() => root._menuOpenSettled = root._surfaceOpen())
    }
    Connections {
        target: MenuState
        function onMenuOpenChanged() { root._noteSurface() }
        function onSettingsActiveChanged() { root._noteSurface() }
    }

    Component.onCompleted: {
        const enterNow = root.active && root.animateOnCreate
            && root._surfaceOpen() && root._motionAllowed
        root._transitionDirection = MenuState.tabDirection === 0
            ? 1 : MenuState.tabDirection
        root.opacity = root.active && !enterNow ? 1.0 : 0.0
        root._pageShift = enterNow
            ? Motion.pageOffset * root._transitionDirection : 0
        root._pageLift = enterNow ? Motion.pageLift : 0
        if (root._surfaceOpen()) Qt.callLater(() => root._menuOpenSettled = root._surfaceOpen())
        if (enterNow) Qt.callLater(function() {
            if (root.active && root._surfaceOpen() && root._motionAllowed) root._prepareEnter()
            else root.settleVisual(root.active)
        })
        Qt.callLater(root._announceShown)
        root._completed = true
    }

    onActiveChanged: {
        if (!root._completed) return
        root._transitionDirection = MenuState.tabDirection === 0
            ? 1 : MenuState.tabDirection
        if (root.active) {
            _exit.stop()
            // PageShown can select another body on a retained settings page. Announce first, then test whether that body is ready to reveal
            root._announceShown()
            if (!root._menuOpenSettled || !root._motionAllowed) {
                root.settleVisual(true)
                return
            }
            root._prepareEnter()
        } else {
            root._awaitingEnter = false
            _enter.stop()
            if (!root._surfaceOpen()) {
                return
            }
            if (root._motionAllowed) _exit.restart()
            else root.settleVisual(false)
            root._announceHidden()
        }
    }

    on_MotionAllowedChanged: {
        if (root._motionAllowed || !root._completed) return
        _enter.stop()
        _exit.stop()
        if (root._surfaceOpen()) root.settleVisual(root.active)
        else {
            root._pageShift = 0
            root._pageLift = 0
        }
    }

    ParallelAnimation {
        id: _enter
        NumberAnimation { target: root; property: "opacity"; to: 1.0; duration: Motion.pageIn; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "_pageShift"; to: 0.0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        NumberAnimation { target: root; property: "_pageLift"; to: 0.0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
    }
    // the next page fades in alongside this one, so the fade leads with its drop. On the accelerating curve the motion
    // keeps, both pages stayed above 20% for 72 ms and crossed at half each, their text drawn over each other
    ParallelAnimation {
        id: _exit
        NumberAnimation { target: root; property: "opacity"; to: 0.0; duration: Motion.pageOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
        NumberAnimation { target: root; property: "_pageShift"; to: -Motion.pageOffset * root._transitionDirection; duration: Motion.pageOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedAccel }
        NumberAnimation { target: root; property: "_pageLift"; to: -Motion.pageLift; duration: Motion.pageOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedAccel }
    }
}
