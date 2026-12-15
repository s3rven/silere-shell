pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"
import "workspaces"

Item {
    id: root

    property bool barActive: true
    property bool compact: ShellSettings.barCompact

    required property ShellScreen screen

    readonly property string accessibleName: "Workspaces"
    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName

    readonly property int minVisible: ShellSettings.wsMinVisible
    readonly property int btnH:       Metrics.barRowHeight
    readonly property int btnW:       btnH + 2
    readonly property int _iconSz: Math.min(root.btnH
        - (root.markerCovers ? 4 : Metrics.workspaceLineInset + 3),
        Math.round(ShellSettings.barIconSize * ShellSettings.uiScale) + 2)
    readonly property int gap:        3
    // updated imperatively because mapToItem() does not expose ancestor geometry dependencies to the QML binding engine
    property real menuAnchorX: 0
    // the active workspace's cell, which a popup opened here grows out of
    readonly property real menuAnchorWidth: marker.cellWidth

    // a keybind opens with no trigger widget, so the states' fallback x has to stay fresh
    readonly property bool _anchorFallbackBar: !!root.screen && root.screen.name === Monitors.overlayBarName

    function _syncMenuAnchor(): void {
        const along = Metrics.barAlong(root, marker.centerX, root.height / 2)
        if (!isFinite(along)) return
        root.menuAnchorX = along
        root._publishFallbackAnchor()
    }
    // only for an open no widget holds: this runs as the menu opens, and over the network icon's anchor it sent the
    // card to the workspaces at the other end of the bar
    function _publishFallbackAnchor(): void {
        if (!root._anchorFallbackBar) return
        if (!MenuState.anchorSource || MenuState.anchorSource === root) MenuState.anchorX = root.menuAnchorX
        if (!QuickActionsState.anchorSource || QuickActionsState.anchorSource === root)
            QuickActionsState.anchorX = root.menuAnchorX
    }
    on_AnchorFallbackBarChanged: {
        root._syncMenuAnchor()
        root._syncUrgentOffPage()
    }

    readonly property bool _menuTargetsThisBar: {
        const self = root.screen
        if (!self) return false
        const target = MenuState.triggerScreen
        return target ? target.name === self.name
                      : Monitors.activeName === self.name
    }
    readonly property bool _quickActionsTargetsThisBar: {
        const self = root.screen
        if (!self) return false
        const target = QuickActionsState.triggerScreen
        return target ? target.name === self.name
                      : Monitors.activeName === self.name
    }

    readonly property int effectiveWsCount: Math.max(1, minVisible)
    property int _lastNormalActiveId: 0
    property bool _initialized: false

    // the cells ease their own widths; a Behavior on their sum restarts every frame and stalls until they settle
    property real _tickRoom: _tickWanted ? urgentTick.implicitWidth + 4 : 0
    MotionBehavior on _tickRoom {
        gate: root.barActive
        NumberAnimation { duration: Motion.width; easing.type: Easing.OutCubic }
    }
    // a dot centred in its cell leaves more slack than the pillPad inset, pushing the next divider off centre
    readonly property int _markerInk: ShellSettings.wsActiveMarker === "bar" ? btnW - 8
        : ShellSettings.wsActiveMarker === "dot" ? 2 * Math.round(btnH / 6)
        : Math.ceil(2 * Math.round(btnH / 4) * Math.SQRT2)
    readonly property int _dotTrim: Math.max(0, Math.min(Math.floor((btnW - 6) / 2),
        Math.floor((btnW - _markerInk) / 2) + 2) - Metrics.pillPadFor(compact))
    FontMetrics { id: _numberMetrics; font.family: Settings.font; font.pixelSize: Settings.fontLabel }
    function _numberInkWidth(wsId: int): real {
        // advanceWidth() does not register a binding dependency on the font
        void _numberMetrics.font
        return _numberMetrics.advanceWidth(String(wsId)) * 1.12
    }
    function _edgeTrim(wsId: int): int {
        if (wsId < 0 || _btnW(wsId) !== btnW) return 0
        if (!_contentVisible(wsId)) return _dotTrim
        if (ShellSettings.wsShowAppIcons && root.appsFor(wsId).length > 0) return 0
        if (!ShellSettings.wsShowNumbers && !ShellSettings.valuesOnHover) return _dotTrim
        return Math.max(0, Math.min(_dotTrim,
            Math.floor((btnW - _numberInkWidth(wsId)) / 2) - Metrics.pillPadFor(compact)))
    }
    property real _leadTrim: _displayIds.length > 0 ? _edgeTrim(_displayIds[0]) : 0
    property real _tailTrim: _displayIds.length > 0 && !root._tickWanted && !root._modeShown
        ? _edgeTrim(_displayIds[_displayIds.length - 1]) : 0
    MotionBehavior on _leadTrim {
        gate: root.barActive
        NumberAnimation { duration: Motion.width; easing.type: Easing.OutCubic }
    }
    MotionBehavior on _tailTrim {
        gate: root.barActive
        NumberAnimation { duration: Motion.width; easing.type: Easing.OutCubic }
    }
    implicitWidth:  wsRow.implicitWidth + _tickRoom + (root._modeShown ? modeChip.implicitWidth : 0) - _leadTrim - _tailTrim
    // the bar's full height, like the other widgets, so its edges reach the buttons; the strip itself stays a centred row
    implicitHeight: Metrics.barHeight
    readonly property real _rowY: Math.max(0, (height - btnH) / 2)
    readonly property real _rowBelow: Math.max(0, height - btnH - _rowY)

    readonly property string monitorName: Compositor.monitorName(root.screen)
    readonly property bool monitorReady: monitorName.length > 0 && rawActiveId > 0
    // a named hyprland workspace has an id below -1337; only -1 means no data yet
    readonly property bool monitorLive: monitorName.length > 0 && rawActiveId !== -1
    // no number to mark, so the marker holds the last one and rings it, as it does for a special workspace
    readonly property bool onNamedWorkspace: monitorName.length > 0 && rawActiveId < -1
    readonly property bool show: true
    readonly property int  rawActiveId:  Compositor.activeWorkspaceId(root.monitorName)
    readonly property int activeId: {
        if (root.rawActiveId > 0) return root.rawActiveId
        if (root.onNamedWorkspace && (root._lastNormalActiveId < 1
                || slotModel.knownOnOtherMonitor(root._lastNormalActiveId)))
            return slotModel.workspaceIndex.first || 1
        return Math.max(1, root._lastNormalActiveId)
    }
    property int _previousActiveId: 0
    property int _handoffFromId: 0
    property int _handoffToId: 0

    readonly property bool inSpecial: Compositor.hasSpecialWorkspaces && Compositor.specialOutputs.indexOf(root.monitorName) >= 0

    WorkspaceSlotModel {
        id: slotModel
        monitorName: root.monitorName
        activeId: root.activeId
        effectiveWsCount: root.effectiveWsCount
        perOutputWorkspaceIds: Compositor.perOutputWorkspaceIds
        workspaces: Compositor.workspaces
        workspaceHomes: Compositor.workspaceHomes
    }

    WorkspaceAppModel {
        id: appModel
        monitorName: root.monitorName
        visibleIdsKey: root._displayIdsKey
        visibleIndexById: root._displayIndexById
        workspaceToplevels: Compositor.workspaceToplevels
    }

    readonly property var _workspaceIndex: slotModel.workspaceIndex
    readonly property int _monitorAnchorId: slotModel.monitorAnchorId
    readonly property var _wsMap: slotModel.workspaceMap
    readonly property int _idCap: slotModel.idCap
    readonly property var visibleIds: slotModel.visibleIds
    // held through the page fade, or the incoming ids draw before the fade-out and the page shows twice
    property var _displayIds: []
    property int _displayActiveId: root.activeId
    readonly property string _displayIdsKey: _displayIds.join(",")
    readonly property var _displayIndexById: {
        const indexes = Object.create(null)
        for (let i = 0; i < root._displayIds.length; i++)
            indexes[root._displayIds[i]] = i
        return indexes
    }
    readonly property int slotCount: slotModel.slotCount

    function _knownOnOtherMonitor(id: int): bool {
        return slotModel.knownOnOtherMonitor(id)
    }
    function _visibleIndex(wsId: int): int { return slotModel.visibleIndex(wsId) }
    // with ids per output, another monitor's workspace 2 is not this bar's 2
    function _pulseIndex(wsId: int, output: string, perOutput: bool): int {
        return perOutput && output.length > 0 && output !== root.monitorName ? -1 : root._visibleIndex(wsId)
    }

    function wsObjFor(id: int): var { return root._wsMap[id] ?? null }
    function appsFor(id: int): var { return appModel.appsFor(id) }
    function hiddenAppsFor(id: int): int {
        return Math.max(0, appModel.appCountFor(id) - (root.compact ? 1 : 3))
    }
    function occupied(id: int): bool {
        const ws = root.wsObjFor(id)
        return (ws !== null && ws.occupied) || root.appsFor(id).length > 0
    }
    function urgent(id: int): bool {
        const ws = root.wsObjFor(id)
        return ws !== null && ws.urgent
    }

    property int urgentOffPage: 0
    // a window needing attention where no strip shows it, on the bar the overlays follow: in a scratchpad, or on a
    // monitor whose bar is off. A window rather than a workspace, since a scratchpad has no number to go to
    property var urgentElsewhere: null
    readonly property string _urgentElsewhereLabel: !root.urgentElsewhere ? ""
        : root.urgentElsewhere.wsId > 0 ? String(root.urgentElsewhere.wsId)
        : SafeText.singleLineText(String(root.urgentElsewhere.wsName ?? "").replace(/^special:/, ""), 12)
    readonly property bool _tickWanted: root.urgentOffPage > 0 || root._urgentElsewhereLabel.length > 0

    function _syncUrgentOffPage(): void {
        let next = 0
        const index = root._workspaceIndex
        const vals = index ? index.own : []
        for (let i = 0; i < vals.length; i++) {
            const ws = vals[i]
            if (ws.urgent && ws.wsId > 0
                    && root._displayIds.indexOf(ws.wsId) < 0) {
                next = ws.wsId
                break
            }
        }
        if (root.urgentOffPage !== next) root.urgentOffPage = next
        const elsewhere = next === 0 && root._anchorFallbackBar ? root._urgentWindowElsewhere() : null
        const key = t => t ? t.ref + "@" + t.wsId + ":" + t.wsName : ""
        if (key(elsewhere) !== key(root.urgentElsewhere)) root.urgentElsewhere = elsewhere
    }
    function _urgentWindowElsewhere(): var {
        if (Compositor.urgentRefs.length === 0) return null
        return root.urgentWindowAmong(Compositor.urgentRefs, Compositor.workspaceToplevels,
            (Quickshell.screens || []).filter(s => !Monitors.barEnabled(s)).map(s => s.name))
    }
    function urgentWindowAmong(refs: var, tops: var, barless: var): var {
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i]
            if (!t || refs.indexOf(t.ref) < 0) continue
            if (String(t.wsName ?? "").startsWith("special:") || barless.indexOf(t.output) >= 0) return t
        }
        return null
    }
    function _jumpToUrgent(id: int): void {
        if (id > 0) root.activate(id)
        else if (root.urgentElsewhere) Compositor.focusToplevel(root.urgentElsewhere)
    }

    Connections {
        target: ShellSettings
        function onWsShowAppIconsChanged() {
            root._paging = true
            _pagingReset.restart()
        }
        function onWsScrollSwitchChanged() { root._resetScroll() }
        function onWsMinVisibleChanged() {
            root._paging = true
            _pagingReset.restart()
        }
        function onWorkspaceShiftChanged() {
            if (!ShellSettings.workspaceShift) {
                root._clearWorkspaceHandoffs()
                root._settleGroupMotion()
            }
        }
        function onReduceMotionChanged() {
            if (ShellSettings.reduceMotion) {
                root._clearWorkspaceHandoffs()
                root._settleGroupMotion()
            }
        }
    }
    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (Idle.isIdle) {
                root._resetScroll()
                root._clearWorkspaceHandoffs()
                root._settleGroupMotion()
            }
        }
    }

    readonly property bool markerCovers: ShellSettings.wsActiveMarker !== "bar"

    function _contentVisible(wsId: int): bool {
        return !(root._markerShown && wsId === root._markedId && root.markerCovers)
    }

    function _btnW(wsId: int): int {
        if (wsId < 0) return 0
        if (!root._contentVisible(wsId)) return btnW
        const numberWidth = ShellSettings.wsShowNumbers || ShellSettings.valuesOnHover
            ? Math.ceil(root._numberInkWidth(wsId)) : 0
        const count = ShellSettings.wsShowAppIcons ? root.appsFor(wsId).length : 0
        if (count === 0) return Math.max(btnW, numberWidth + 10)
        const shown = root.compact ? 1 : count
        const overflow = root.hiddenAppsFor(wsId)
        const gap = Metrics.workspaceContentGap
        const iconsWidth = shown * _iconSz + (shown - 1) * gap
            + (overflow > 0 ? Metrics.workspaceOverflowWidthFor(overflow, _iconSz) + gap : 0)
        const contentWidth = ShellSettings.wsShowNumbers
            ? numberWidth + gap + iconsWidth : Math.max(numberWidth, iconsWidth)
        return Math.max(btnW, contentWidth + 10)
    }
    // untrimmed: the trim eases, and feeding it into the marker's target restarts the slide every frame; the marker takes it as an offset instead
    function _cellCenterX(wsId: int): real {
        let acc = 0
        const ids = root._displayIds
        for (let i = 0; i < ids.length; i++) {
            if (ids[i] === wsId) return acc + _btnW(ids[i]) / 2
            acc += _btnW(ids[i]) + gap
        }
        return 0
    }
    function _markerX(markerW: real): real {
        return root._cellCenterX(root._markedId) - markerW / 2
    }

    // a bar can start on a named workspace with no numbered one on its output yet
    readonly property int _markedId: root.onNamedWorkspace && !root._displayIds.includes(root._displayActiveId)
        ? (root._displayIds[0] ?? 0) : root._displayActiveId
    readonly property int activeIndex: root._displayIds.indexOf(root._markedId)
    readonly property bool _markerShown: (root.monitorReady || root.onNamedWorkspace) && root.activeIndex >= 0
    readonly property int pageKey: visibleIds.length > 0
        ? visibleIds[0] : _monitorAnchorId

    onVisibleIdsChanged: {
        root._syncUrgentOffPage()
        if (!root._initialized || root.visibleIds.length === 0
                || root._displayIds.length === 0
                || root.visibleIds[0] === root._displayIds[0]) {
            root._displayIds = root.visibleIds.slice()
            // a page can grow around a newly active workspace without changing its first id, and then no page animation commits the marker
            root._displayActiveId = root.activeId
        }
    }
    on_DisplayIdsChanged: root._syncUrgentOffPage()
    onMonitorNameChanged: root._syncUrgentOffPage()
    Connections {
        target: Compositor
        function onWorkspacesChanged() { root._syncUrgentOffPage() }
        function onUrgentRefsChanged() { root._syncUrgentOffPage() }
    }

    // reordering bar widgets rebuilds this instance under the open menu; every live copy
    // offers itself each time the anchor goes vacant, so a rebuild that outlives its
    // replacement still ends up held by whichever one survives
    function _reclaimPopupAnchors(): void {
        if (root._menuTargetsThisBar) MenuState.adoptAnchor(root)
        if (root._quickActionsTargetsThisBar) QuickActionsState.adoptAnchor(root)
    }
    Connections {
        target: MenuState
        function onAnchorSourceChanged() { root._reclaimPopupAnchors() }
        // mapToItem sees no ancestor geometry, so the cached x is a stale layout pass by now.
        // Measured even when the anchor is already held: opening closes the sibling popups,
        // and a sibling's vacated anchor gets this widget adopted before this handler runs,
        // so a held anchor can still carry an x from before the bar's startup morph settled
        function onOpenChanged() {
            if (MenuState.open) root._syncMenuAnchor()
        }
    }
    Connections {
        target: QuickActionsState
        function onAnchorSourceChanged() { root._reclaimPopupAnchors() }
        function onOpenChanged() {
            if (QuickActionsState.open) root._syncMenuAnchor()
        }
    }

    Component.onCompleted: {
        _displayIds = visibleIds.slice()
        _displayActiveId = activeId
        if (monitorReady) _lastNormalActiveId = rawActiveId
        _previousActiveId = activeId
        _prevPageKey = pageKey
        _initialized = monitorReady
        root._syncUrgentOffPage()
        root._reclaimPopupAnchors()
    }
    Component.onDestruction: {
        root._resetScroll()
        MenuState.cancelWarm(root)
    }

    onRawActiveIdChanged: {
        if (rawActiveId > 0) _lastNormalActiveId = rawActiveId
        if (root._pendingId > 0 && rawActiveId === root._pendingId) {
            _pendingExpiry.stop()
            root._settlePending()
        }
    }

    // a wheel spin outruns the compositor's reply: notches before it lands count on from the workspace already asked
    // for. One request at a time: detached dispatches can land out of order, and asking again for the one in flight
    // bounces back where workspace back-and-forth is on, so later notches wait as one target, sent once it lands
    property int _pendingId: 0
    property int _queuedId: 0
    Timer {
        id: _pendingExpiry
        interval: 400
        onTriggered: root._settlePending()
    }
    function _settlePending(): void {
        root._pendingId = 0
        const next = root._queuedId
        root._queuedId = 0
        if (next > 0 && next !== root.rawActiveId) root.activate(next)
    }

    // one input event can emit several compositor updates; coalesce to one hand-off
    onActiveIdChanged: {
        WorkspacePreview.leave(root)
        const previous = root._previousActiveId
        root._previousActiveId = root.activeId
        // fires while the component is still building, before _displayIds has its default
        if ((root._displayIds ?? []).indexOf(root.activeId) >= 0)
            root._displayActiveId = root.activeId
        if (previous < 1 || previous === root.activeId) return
        if (!_handoffDispatch.running) root._handoffFromId = previous
        root._handoffToId = root.activeId
        _handoffDispatch.restart()
    }

    function _intermediateIndexes(fromIndex: int, toIndex: int): var {
        const out = []
        if (fromIndex < 0 || toIndex < 0 || fromIndex === toIndex) return out
        const direction = toIndex > fromIndex ? 1 : -1
        for (let i = fromIndex + direction; i !== toIndex; i += direction)
            out.push(i)
        return out
    }

    // app icons make cells different widths; an index fraction fades a wide cell before the marker reaches it
    function _handoffDelayAt(fromX: real, toX: real, crossedX: real): int {
        const span = toX - fromX
        if (Math.abs(span) < 0.5) return 0
        const progress = Math.min(1, Math.max(0, (crossedX - fromX) / span))
        // invert the marker's OutCubic travel; a fixed stagger drifts behind on long jumps
        const crossingMs = marker.travelDuration
            * (1 - Math.pow(1 - progress, 1 / 3))
        return Math.max(0, Math.round(crossingMs - 30))
    }

    function _playWorkspaceHandoff(fromId: int, toId: int): void {
        if (!root._initialized || !root.monitorReady || root._paging
                || !ShellSettings.workspaceShift || ShellSettings.reduceMotion
                || Idle.isIdle) return
        const fromIndex = root._visibleIndex(fromId)
        const toIndex = root._visibleIndex(toId)
        const crossed = root._intermediateIndexes(fromIndex, toIndex)
        const fromX = root._cellCenterX(fromId)
        const toX = root._cellCenterX(toId)
        for (let i = 0; i < crossed.length; i++) {
            const button = _wsRepeater.itemAt(crossed[i])
            if (!button) continue
            button.playMarkerPass(root._handoffDelayAt(
                fromX, toX, root._cellCenterX(root.visibleIds[crossed[i]])))
        }
    }

    function _clearWorkspaceHandoffs(): void {
        _handoffDispatch.stop()
        for (let i = 0; i < _wsRepeater.count; i++) {
            const button = _wsRepeater.itemAt(i)
            if (button) button.clearMarkerPass()
        }
    }

    Timer {
        id: _handoffDispatch
        interval: 0
        onTriggered: root._playWorkspaceHandoff(root._handoffFromId, root._handoffToId)
    }

    onMonitorReadyChanged: {
        if (!monitorReady) {
            root._resetScroll()
            root._clearWorkspaceHandoffs()
            root._settleGroupMotion()
            return
        }
        _lastNormalActiveId = activeId
        _previousActiveId = activeId
        root._clearWorkspaceHandoffs()
        _initialized = true
    }
    onBarActiveChanged: if (!root.barActive) {
        WorkspacePreview.leave(root)
        root._resetScroll()
        root._clearWorkspaceHandoffs()
        root._settleGroupMotion()
    }

    property bool _paging: false
    Timer { id: _pagingReset; interval: Motion.fast + Motion.width; onTriggered: root._paging = false }

    property int  _prevPageKey: 1
    property int  _pageDir:        1
    property real _pageShift:      0
    transform: Translate { x: root._pageShift }

    onPageKeyChanged: {
        const dir = pageKey >= _prevPageKey ? 1 : -1
        _prevPageKey = pageKey
        if (!_initialized || !monitorReady
                || root._displayIdsKey === slotModel.visibleIdsKey) {
            root._settleGroupMotion()
            return
        }
        _pageDir = dir
        _paging = true
        _pagingReset.restart()
        if (ShellSettings.workspaceShift && root.barActive
                && !ShellSettings.reduceMotion && !Idle.isIdle) {
            _groupFadeAnim.restart()
        } else {
            root._settleGroupMotion()
        }
    }

    // reflow only: the marker slide and the page shift are animations, and following them retargets an open popup's x every frame
    onXChanged: root._syncMenuAnchor()
    onYChanged: root._syncMenuAnchor()
    onImplicitWidthChanged: root._syncMenuAnchor()

    SequentialAnimation {
        id: _groupFadeAnim
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Motion.ms(85);  easing.type: Easing.InCubic }
        ScriptAction { script: {
            root._displayIds = root.visibleIds.slice()
            root._displayActiveId = root.activeId
            root._pageShift = root._pageDir * 10
        } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "opacity";    to: 1; duration: Motion.ms(150); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "_pageShift"; to: 0; duration: Motion.ms(165); easing.type: Easing.OutQuart }
        }
    }

    function _settleGroupMotion(): void {
        _groupFadeAnim.stop()
        root._displayIds = root.visibleIds.slice()
        root._displayActiveId = root.activeId
        root.opacity = 1
        root._pageShift = 0
    }

    function activate(id: int): void {
        if (id < 1 || root._knownOnOtherMonitor(id)) return
        if (root._pendingId > 0) {
            // back to the one in flight drops what was queued after it, so a reversed notch is not lost
            root._queuedId = id === root._pendingId ? 0 : id
            return
        }
        if (!monitorLive || id === rawActiveId) return
        root._pendingId = id
        _pendingExpiry.restart()
        Compositor.focusWorkspace(id, root.monitorName)
    }

    function moveWindowTo(id: int): void {
        if (!Compositor.activeToplevel) return
        if (id > 0) Compositor.moveActiveToWorkspace(id, root.monitorName)
    }

    // Hyprland's ids are global, so a spin had no end: it made a run of empty workspaces, or walked on into another
    // monitor's. It now stops at the page's last workspace or one past the last with windows, as niri's ids do
    function _scrollCeiling(from: int): int {
        let top = Math.max(from, root._displayIds.length > 0 ? root._displayIds[root._displayIds.length - 1] : 0)
        const own = root._workspaceIndex ? root._workspaceIndex.own : []
        for (let i = 0; i < own.length; i++)
            if (own[i].occupied && own[i].wsId >= top) top = own[i].wsId + 1
        return top
    }
    function _scrollTarget(delta: int): int {
        let target = root._queuedId > 0 ? root._queuedId : root._pendingId > 0 ? root._pendingId : root.activeId
        const direction = delta > 0 ? -1 : 1
        const steps = Math.abs(delta)
        const cap = root._idCap > 0 ? root._idCap : root._scrollCeiling(target)
        for (let step = 0; step < steps; step++) {
            let candidate = target + direction
            while (candidate > 0 && root._knownOnOtherMonitor(candidate))
                candidate += direction
            if (candidate < 1) break
            if (cap > 0 && candidate > cap) break
            target = candidate
        }
        return target
    }

    function openAnchorMenu(): void {
        root._syncMenuAnchor()
        MenuState.toggleAt(root.menuAnchorX, root.screen, root)
    }

    function openQuickActions(): void {
        root._syncMenuAnchor()
        QuickActionsState.toggleAt(root.menuAnchorX, root.screen, root)
    }

    // each bar targets a different monitor; fractional touchpad input must never complete a gesture that began on another output
    readonly property string _wheelKey: "workspaces:" + root.monitorName
    readonly property bool _scrollEnabled: root.enabled && root.visible && root.barActive
        && !Idle.isIdle && root.monitorLive && ShellSettings.wsScrollSwitch
    function _resetScroll(): void { Scroll.resetControl(root._wheelKey) }
    on_ScrollEnabledChanged: if (!root._scrollEnabled) root._resetScroll()

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: root._scrollEnabled
        onWheel: (event) => {
            if (!root._scrollEnabled) return
            event.accepted = true
            const n = Scroll.processControlWheel(event, root._wheelKey)
            if (n !== 0) root.activate(root._scrollTarget(n))
        }
    }

    property int _hoveredWsId: 0
    readonly property bool _menuWarmIntent: root.barActive
        && root.monitorReady
        && !MenuState.open
        && root._hoveredWsId === root.activeId

    function _syncMenuWarmIntent(): void {
        if (root._menuWarmIntent) {
            _menuWarmRelease.stop()
            if (MenuState.warmSource !== root) _menuWarmDelay.restart()
        } else {
            _menuWarmDelay.stop()
            if (MenuState.warmSource === root) _menuWarmRelease.restart()
        }
    }

    on_MenuWarmIntentChanged: root._syncMenuWarmIntent()

    Timer {
        id: _menuWarmDelay
        interval: 110
        onTriggered: if (root._menuWarmIntent) MenuState.requestWarm(root, root.screen)
    }

    Timer {
        id: _menuWarmRelease
        interval: 900
        onTriggered: MenuState.cancelWarm(root)
    }

    // only a pointer that moved onto a cell asks for its windows: one left on the bar while a key switches workspaces does not
    function _syncPreview(): void {
        const id = root._hoveredWsId
        if (id > 0 && id !== root.activeId && root.barActive && root.monitorReady && !root._paging && root.occupied(id))
            WorkspacePreview.hover(root, root.screen, id, Metrics.barAlong(root, root.width / 2, root.height / 2),
                Metrics.barAlong(root, root._cellCenterX(id) - root._leadTrim, root.height / 2))
        else WorkspacePreview.leave(root)
    }
    on_HoveredWsIdChanged: root._syncPreview()

    // one listener routes pulses to the matching button. Previously every visible workspace kept its own listener and renderer alive while idle
    Connections {
        target: Notifications
        enabled: root.barActive && ShellSettings.wsNotifPulse
            && !root._paging && !ShellSettings.reduceMotion && !Idle.isIdle
        function onSourcePulse(wsId, output, critical) {
            const index = root._pulseIndex(wsId, output, Compositor.perOutputWorkspaceIds)
            if (index < 0) return
            const button = _wsRepeater.itemAt(index)
            if (button) button.playNotificationPulse(critical)
        }
    }

    Item {
        objectName: "workspace-strip"
        y: root._rowY
        width: root.width
        height: root.btnH

    WorkspaceMarker {
        id: marker
        style: ShellSettings.wsActiveMarker
        workspaceId: root._markedId
        rowHeight: root.btnH
        cellWidth: root._btnW(root._markedId)
        targetX: root.activeIndex >= 0 ? root._markerX(marker.markerWidth) : 0
        layoutOffsetX: -root._leadTrim
        shown: root._markerShown
        inSpecial: root.inSpecial || root.onNamedWorkspace
        urgent: root.urgent(root._markedId)
        barActive: root.barActive
        paging: root._paging
        monitorReady: root.monitorReady
        shiftEnabled: ShellSettings.workspaceShift
        hovered: root._hoveredWsId === root._markedId && ShellSettings.barHoverHighlight
    }

    Row {
        id: wsRow
        objectName: "workspace-row"
        x: -root._leadTrim
        // as tall as the widget, so a point in a floating bar's edge gap still reaches a button's click target: Qt skips
        // a subtree whose box misses the point, and the strip's box is only a button tall
        y: -root._rowY
        height: root.height
        spacing: root.gap
        enabled: root._displayIdsKey === slotModel.visibleIdsKey

        Repeater {
            id: _wsRepeater
            model: root.slotCount

            WorkspaceButton {
                id: ws
                required property int index
                y: root._rowY

                wsId:         root._displayIds[index] ?? -1
                monitorReady: root.monitorLive
                active:       root.monitorReady && root._displayActiveId === wsId
                markerHere:   root._markerShown && root._markedId === wsId
                occupied:     root.occupied(wsId)
                urgent:       root.urgent(wsId)
                apps:         root.appsFor(wsId)
                hiddenAppCount: root.hiddenAppsFor(wsId)
                workspaceName: SafeText.singleLineText(root.wsObjFor(wsId)?.name ?? "", 128)
                numberLabel:  root.wsObjFor(wsId)?.label ?? ""
                compact:      root.compact
                iconSize:     root._iconSz
                cellWidth:    root._btnW(wsId)
                rowHeight:    root.btnH
                barActive:    root.barActive
                paging:       root._paging
                markerCovers: root.markerCovers
                hitTop:       root._rowY
                hitBottom:    root._rowBelow
                hitGap:       root.gap

                onActivateRequested:      root.activate(wsId)
                onMoveWindowRequested:     root.moveWindowTo(wsId)
                // with the scratchpad open over this workspace, its ringed cell closes it rather than opening the menu
                onAnchorMenuRequested: {
                    if (root.inSpecial) Compositor.hideSpecial(root.monitorName)
                    else root.openAnchorMenu()
                }
                onQuickActionsRequested:   root.openQuickActions()
                onMarkerPulseRequested:    marker.pulse()
                onHoverReported:           (id, on) => {
                    if (on) root._hoveredWsId = id
                    else if (root._hoveredWsId === id) root._hoveredWsId = 0
                }
            }
        }
    }

    WorkspaceUrgentTick {
        id: urgentTick
        x: wsRow.x + wsRow.implicitWidth + 2
        liveId: root.urgentOffPage
        liveLabel: root.urgentOffPage > 0 ? "" : root._urgentElsewhereLabel
        before: root.urgentOffPage > 0 && root._displayIds.length > 0 && root.urgentOffPage < root._displayIds[0]
        rowHeight: root.btnH
        barActive: root.barActive
        hitTop: root._rowY
        hitBottom: root._rowBelow
        onJumpRequested: id => root._jumpToUrgent(id)
    }
    }

    // a Hyprland submap holding the keyboard, on the bar of the monitor that has it: nothing else shows that keys now
    // do something else. Its name, as the config spells it; a click leaves it
    // a focused monitor whose bar is off shows it on the fallback bar, as the urgent arrow does
    property string _mode: Compositor.submap.length > 0
        && (Compositor.focusedMonitor.length === 0 || Compositor.focusedMonitor === root.monitorName
            || (root._anchorFallbackBar && root._focusedMonitorBarless))
        ? Compositor.submap : ""
    readonly property bool _focusedMonitorBarless: {
        const s = (Quickshell.screens || []).find(x => x.name === Compositor.focusedMonitor)
        return !!s && !Monitors.barEnabled(s)
    }
    on_ModeChanged: if (root._mode.length > 0) modeChip._lastMode = root._mode
    // its own condition, not the chip's effective visibility: shown, or still folding away
    readonly property bool _modeShown: root._mode.length > 0 || modeChip.implicitWidth > 0.5
    readonly property Item sideDetailItem: modeChip.hovered ? modeChip : null
    readonly property string sideDetail: sideDetailItem ? root._mode : ""
    Pill {
        id: modeChip
        objectName: "workspace-submap"
        // the upright chip's width runs across the turned strip
        x: wsRow.x + wsRow.implicitWidth + root._tickRoom + (implicitWidth - width) / 2
        y: (root.height - height) / 2
        width: Metrics.barVertical ? root.height : implicitWidth
        height: Metrics.barVertical ? Metrics.barHeight : root.height
        barActive: root.barActive
        compact: root.compact
        property string _lastMode: ""
        show: root._mode.length > 0
        visible: root._modeShown
        rotation: Metrics.barVertical ? -90 : 0
        glyph: "󰌌"
        glyphColor: Theme.barAccentMark
        text: Metrics.barVertical ? "" : root._mode.length > 0 ? root._mode : modeChip._lastMode
        maxTextWidth: Math.round((compact ? 140 : 220) * Metrics.typeGain)
        accessibleName: "Keyboard mode " + (root._mode.length > 0 ? root._mode : modeChip._lastMode) + ", press to leave it"
        interactive: show
        onActivated: if (modeChip.canActivate) Compositor.leaveSubmap()
        pressed: _modeTap.pressed
        TapHandler { id: _modeTap; enabled: modeChip.canActivate; onTapped: modeChip.activated() }
    }
}
