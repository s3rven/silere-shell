pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

import "../../config"
import "../../services"
import "widgets"

Item {
    id: root

    required property ShellScreen screen
    property bool barActive: true
    property real fitWidth: 0
    property real maximumWidth: width

    property bool _autoCompact: false
    property var _expandedZones: null
    property var _lastCompactZones: null
    property bool _compactRemeasurePending: false
    readonly property bool effectiveCompact: ShellSettings.barCompact || _autoCompact
    readonly property int gap: Metrics.titleGapFor(effectiveCompact)
    readonly property bool centerHasWidgets:
        centerZone.widthMetrics.fixed + centerZone.widthMetrics.flexible > 0.5
    readonly property real _fitCapacity: fitWidth > 0 ? Math.min(fitWidth, width) : width
    readonly property real textFitScale: Metrics.barTextFit(leftZone.widthMetrics,
        centerZone.widthMetrics, rightZone.widthMetrics, centerHasWidgets,
        Math.max(0, _fitCapacity), gap, ShellSettings.barCenterInGap)
    readonly property var _zoneDemand: ({
        left: leftZone.widthMetrics.fixed + leftZone.widthMetrics.flexibleFloor,
        center: centerZone.widthMetrics.fixed + centerZone.widthMetrics.flexibleFloor,
        right: rightZone.widthMetrics.fixed + rightZone.widthMetrics.flexibleFloor
    })
    readonly property real _preferredLayoutWidth: Metrics.barLayoutWidth(
        _zoneDemand.left, _zoneDemand.center, _zoneDemand.right,
        centerHasWidgets, gap, ShellSettings.barCenterInGap)
    readonly property real _widgetLayoutWidth: Metrics.barLayoutWidth(
        leftZone.implicitWidth, centerZone.implicitWidth, rightZone.implicitWidth,
        centerHasWidgets, gap, ShellSettings.barCenterInGap)
    // start widening from the pills' destinations so the floating surface and its contents move together
    readonly property real _targetWidgetLayoutWidth: Metrics.barLayoutWidth(
        leftZone.implicitWidth + leftZone.widthMetrics.pendingWidth,
        centerZone.implicitWidth + centerZone.widthMetrics.pendingWidth,
        rightZone.implicitWidth + rightZone.widthMetrics.pendingWidth,
        centerHasWidgets, gap, ShellSettings.barCenterInGap)
    readonly property real _osdLayoutWidth: _osdBarShowing && _osdLoader.item
        ? _osdLoader.item.implicitWidth
            + (ShellSettings.barCenterInGap
                ? leftZone.implicitWidth + rightZone.implicitWidth
                : 2 * Math.max(leftZone.implicitWidth, rightZone.implicitWidth))
            + gap * 2
        : 0
    readonly property real minimumSurfaceWidth:
        Math.max(_widgetLayoutWidth, _targetWidgetLayoutWidth, _osdLayoutWidth) + Settings.hPad * 2
    readonly property real titleFreeLeft:  leftZone.implicitWidth + gap
    readonly property real titleFreeRight: width - rightZone.implicitWidth - gap
    readonly property real titleAvailableWidth: Math.max(0, titleFreeRight - titleFreeLeft)
    // side widgets may shift the centre into the gap, but their combined widths must leave that gap open
    readonly property real systemWidthBudget: Math.max(0, maximumWidth - gap * (centerZone.budgetMetrics.occupied ? 2 : 1)
        - leftZone.budgetMetrics.fixedWithoutMonitor - centerZone.budgetMetrics.fixedWithoutMonitor
        - rightZone.budgetMetrics.fixedWithoutMonitor)

    // animate the axis, not the zone's x: a title resize recentres at once while a side-widget change still carries the whole middle group
    readonly property real centerAxis: _centerGlide.value
    // preserve velocity as several side widgets resize at once. The screen centre already rides the surface's own morph and needs no extra easing
    SmoothGlide {
        id: _centerGlide
        target: ShellSettings.barCenterInGap
            ? (root.titleFreeLeft + root.titleFreeRight) / 2 : root.width / 2
        duration: Motion.width
        gate: root.barActive && ShellSettings.barCenterInGap
    }

    readonly property bool _compact: effectiveCompact

    readonly property int mediaTextBudget: Metrics.mediaTrackWidthFor(_compact)
    // the configured span, not the grown one: the title feeds the width it would measure against
    readonly property real titleWidthBudget: fitWidth > 0 ? fitWidth : 0

    function _queueAutoCompact(): void {
        _compactSync.restart()
    }

    // room the expanded layout must regain before compact is given up, so a bar sitting on the threshold does not flip on every widget that changes a digit
    readonly property int _expandMargin: 56

    function _clearCompactMeasure(): void {
        _autoCompact = false
        _expandedZones = null
        _lastCompactZones = null
        _compactRemeasurePending = false
    }

    // compact cannot measure what it is hiding: the expanded layout only exists while the bar is expanded. So each
    // zone's is captured on the way in, carried by that zone's change in compact width and never re-read; the layout
    // formula reruns on the carried zones, so a widget joining or leaving the centre swaps it as it would expanded
    function _syncAutoCompact(): void {
        if (ShellSettings.barCompact || !ShellSettings.barAutoCompact || width <= 0) {
            _clearCompactMeasure()
            _compactModeSettle.stop()
            _layoutSettle.stop()
            return
        }
        // details held open under the pointer are not the bar's layout: measured, they could tighten the whole bar
        // under the pointer and loosen it again on the way out. It is measured once they have closed
        if (root._pointerOver || _pointerSettle.running || _layoutSettle.running) return

        if (_compactRemeasurePending) {
            _clearCompactMeasure()
            _compactModeSettle.stop()
            _queueAutoCompact()
            return
        }

        // the title is a zone widget, so an empty centre needs no reserve of its own
        const zones = _zoneDemand
        const capacity = _fitCapacity

        if (!_autoCompact || !_expandedZones) {
            _expandedZones = zones
            _lastCompactZones = null
            if (_preferredLayoutWidth > capacity) {
                _autoCompact = true
                _compactModeSettle.restart()
            }
            return
        }

        // mid-transition widths are the animation, not the layout
        if (_compactModeSettle.running) {
            _lastCompactZones = zones
            return
        }

        const last = _lastCompactZones, was = _expandedZones
        if (last) _expandedZones = {
            left: Math.max(zones.left, was.left + zones.left - last.left),
            center: Math.max(zones.center, was.center + zones.center - last.center),
            right: Math.max(zones.right, was.right + zones.right - last.right)
        }
        _lastCompactZones = zones

        const estimate = Metrics.barLayoutWidth(_expandedZones.left, _expandedZones.center,
            _expandedZones.right, centerHasWidgets, Metrics.titleGapFor(false), ShellSettings.barCenterInGap)
        if (estimate < capacity - _expandMargin) _clearCompactMeasure()
    }

    onWidthChanged: _queueAutoCompact()
    onFitWidthChanged: _queueAutoCompact()
    on_PreferredLayoutWidthChanged: _queueAutoCompact()

    // a move takes a widget's expanded width out of one zone and puts its compact width in another, so the new order is
    // measured afresh; a widget showing or hiding is carried by its zone, as a fresh measure bounced the whole bar out
    // to full width and back on every charger plug, call or song. Settle first: mid-move, it counts in both zones
    function _orderChanged(): void {
        if (root._autoCompact) _layoutSettle.restart()
    }

    Timer {
        id: _layoutSettle
        interval: Motion.width + 40
        onTriggered: {
            // the new widget order needs a fresh expanded measurement once the pointer leaves
            root._compactRemeasurePending = true
            root._queueAutoCompact()
        }
    }

    Timer {
        id: _compactSync
        interval: 24
        onTriggered: root._syncAutoCompact()
    }

    readonly property bool _pointerOver: leftZone.holding || centerZone.holding || rightZone.holding
    on_PointerOverChanged: if (!_pointerOver) _pointerSettle.restart()
    Timer {
        id: _pointerSettle
        // the details' own close, plus the frame or two a held width takes to release
        interval: Motion.width + 200
        onTriggered: root._queueAutoCompact()
    }

    Timer {
        id: _compactModeSettle
        interval: Motion.width + 20
        onTriggered: root._queueAutoCompact()
    }

    Connections {
        target: ShellSettings
        function onBarAutoCompactChanged() { root._queueAutoCompact() }
        function onBarCompactChanged() { root._queueAutoCompact() }
        function onBarCenterInGapChanged() {
            if (root._autoCompact) _layoutSettle.restart()
            else root._queueAutoCompact()
        }
        function onShowWindowTitleChanged() { root._queueAutoCompact() }
    }

    // widgets bind height to root.height, not a forced-height Loader - Loader resize-to-fit mis-centres the diamond
    Component { id: _cWorkspaces;  Workspaces       { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cShellUpdate; ShellUpdateWidget { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cTray;        TrayWidget       { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cUpdates;     UpdatesWidget    { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cNetwork;     NetworkWidget    { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cBluetooth;   BluetoothWidget  { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component {
        id: _cSystem
        SystemWidget {
            anchors.verticalCenter: parent.verticalCenter
            height: root.height
            screen: root.screen
            compact: root.effectiveCompact
            barActive: root.barActive
            layoutWidthBudget: root.systemWidthBudget
        }
    }
    Component { id: _cKeyboard; KeyboardWidget { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cVolume;      Volume           { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cMic;         MicWidget        { anchors.verticalCenter: parent.verticalCenter; height: root.height; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cBrightness;  BrightnessWidget { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cBattery;     BatteryWidget    { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cMedia;       MediaWidget      { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; textBudget: root.mediaTextBudget; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cIndicators;  IndicatorsWidget { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }
    Component { id: _cClock;       Clock            { anchors.verticalCenter: parent.verticalCenter; height: root.height; screen: root.screen; compact: root.effectiveCompact; barActive: root.barActive } }

    Component { id: _cWindowTitle; WindowTitle { anchors.verticalCenter: parent.verticalCenter; screen: root.screen; widthBudget: root.titleWidthBudget; compact: root.effectiveCompact; barActive: root.barActive } }

    readonly property var _widgetComponents: ({
        workspaces: _cWorkspaces, windowTitle: _cWindowTitle,
        shellUpdate: _cShellUpdate, tray: _cTray, updates: _cUpdates,
        network: _cNetwork, bluetooth: _cBluetooth, volume: _cVolume, microphone: _cMic,
        keyboard: _cKeyboard, system: _cSystem,
        brightness: _cBrightness, battery: _cBattery,
        media: _cMedia, indicators: _cIndicators, clock: _cClock
    })

    BarZone {
        id: leftZone
        anchors.left:           parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        orderKeys: ShellSettings.barWidgetOrderLeftKeys
        widgetComponents: root._widgetComponents
        compact: root.effectiveCompact
        textFitScale: root.textFitScale
        onImplicitWidthChanged: root._queueAutoCompact()
        onOrderKeysChanged: root._orderChanged()
    }

    readonly property bool _isOverlayBar: root.screen && root.screen.name === Monitors.overlayBarName
    readonly property bool _onActiveBar: Monitors.isActive(root.screen)
    readonly property bool _osdBarShowing: ShellSettings.osdEnabled && ShellSettings.osdBarIntegrated
        && root._isOverlayBar && OsdBarState.showing && !OsdBarState.barConcealed && !Idle.isIdle
    readonly property bool _centerVizMode: ShellSettings.mediaVisualizerPosition === "center"
    // isQuiet, not isIdle: cava and the canvas both stop at the quiet stage, and isIdle holds the last frame lit
    readonly property bool _centerVizWanted: _centerVizMode && ShellSettings.mediaProgress
        && !ShellSettings.reduceMotion && !Idle.isQuiet && !Motion.unseen
        && root.barActive && root._onActiveBar && Media.shown && Media.playing && Media.cavaReady
    readonly property bool _centerVizHasRoom: titleAvailableWidth >= 48
    // center widgets keep their slot; the visualizer drops behind them instead of being suppressed
    readonly property bool _centerVizBehind: root.centerHasWidgets
    readonly property real _centerVizBehindOpacity: 0.30
    readonly property bool _centerVizShowing: _centerVizWanted && _centerVizHasRoom
        && !root._osdBarShowing
    // snapped to an 8px grid: the Canvas backing this width drops and reallocates its texture on every resize,
    // and titleAvailableWidth moves every frame during the bar's layout animations
    readonly property int _centerVizWidth: 8 * Math.round(Math.max(48, Math.min(560,
        titleAvailableWidth * 0.68
    )) / 8)
    // shares the widgets' axis when the slot is filled; centres in the free span when it is not
    readonly property real _centerVizAnchor: root.centerHasWidgets
        ? root.centerAxis : (titleFreeLeft + titleFreeRight) / 2
    readonly property int _centerVizX: Metrics.centeredSpanStart(
        _centerVizAnchor, _centerVizWidth, titleFreeLeft, titleFreeRight)

    BarZone {
        id: centerZone
        anchoredAt: Qt.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
        x: Metrics.centeredSpanStart(root.centerAxis, width,
            root.titleFreeLeft, root.titleFreeRight)
        height: parent.height
        orderKeys: ShellSettings.barWidgetOrderCenterKeys
        widgetComponents: root._widgetComponents
        compact: root.effectiveCompact
        textFitScale: root.textFitScale
        opacity: root._osdBarShowing ? 0 : 1
        visible: opacity > 0.001
        enabled: !root._osdBarShowing
        onImplicitWidthChanged: root._queueAutoCompact()
        onOrderKeysChanged: root._orderChanged()

        MotionBehavior on opacity {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }
    }

    Loader {
        x: root._centerVizX
        width: root._centerVizWidth
        y: Metrics.barWidgetReach
        height: parent.height - 2 * Metrics.barWidgetReach - Metrics.visualizerLiftFor(QsWindow.window ? QsWindow.window.devicePixelRatio : 1)
        // unloading in the same frame the opacity drops leaves the fade animating an empty Loader
        readonly property bool _wanted: root._centerVizWanted && root._centerVizHasRoom
        active: _wanted || _vizHold.running
        on_WantedChanged: if (_wanted) _vizHold.stop(); else _vizHold.restart()
        Timer { id: _vizHold; interval: Motion.fast + 60 }
        sourceComponent: Component {
            MediaVisualizer {
                screen: root.screen
                presentationActive: root._centerVizShowing
                holdFrame: true
                // dimmed behind the title/widgets: full rate and bar count buy detail nobody can see
                lowPower: root.effectiveCompact || root._centerVizWidth < 260
                    || root._centerVizBehind
            }
        }
        visible: opacity > 0.001
        readonly property bool _shown: root._centerVizShowing && Media.cavaHasFrame
        opacity: !_shown ? 0.0
            : root._centerVizBehind ? root._centerVizBehindOpacity : 1.0
        scale: _shown ? 1.0 : 0.94
        transformOrigin: Item.Center
        // behind the widgets and the title, still above the bar surface painted by Bar.qml
        z: root._centerVizBehind ? -1 : 1

        MotionBehavior on opacity {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }
        MotionBehavior on scale {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }
    }

    Loader {
        id: _osdLoader
        anchors.verticalCenter: parent.verticalCenter
        x: Metrics.centeredSpanStart(root.centerAxis, width,
            root.titleFreeLeft, root.titleFreeRight)
        width: item ? Math.min(item.implicitWidth, root.titleAvailableWidth) : 0
        height: parent.height
        z: 2
        active: ShellSettings.osdEnabled && ShellSettings.osdBarIntegrated && root._isOverlayBar
        // by file name, so the 10 KB it takes compiles only where the OSD is moved into the bar (off by default)
        source: "widgets/OsdBarWidget.qml"
    }

    BarZone {
        id: rightZone
        anchoredAt: Qt.AlignRight
        anchors.right:          parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        orderKeys: ShellSettings.barWidgetOrderRightKeys
        widgetComponents: root._widgetComponents
        compact: root.effectiveCompact
        textFitScale: root.textFitScale
        onImplicitWidthChanged: root._queueAutoCompact()
        onOrderKeysChanged: root._orderChanged()
    }
}
