pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Item {
    id: root

    // the page's scroll container, so a drag can reach lanes past the viewport edge
    property Flickable scroller: null
    property var trayItems: SystemTray.items.values

    // how to use the list stands above it, then its three zones, and Reset closes it once there is something to reset
    readonly property int _topPad: Metrics.rowHeightFor(24)
    readonly property int _footerGap: 4
    readonly property int _footerH: ShellSettings.barWidgetsModified ? Metrics.rowHeightFor(44) : 4
    // a page's group name, with the air one group has from the last
    readonly property int _zoneHeaderH: Metrics.rowHeightFor(52)
    // a widget's name and what it is for, at a Settings row's height
    readonly property int _rowH: Metrics.ampleRowH
    readonly property int _emptyH: Metrics.rowHeightFor(40)
    // where a row's words start, which its options line up with
    readonly property int _textX: 12 + 22 + 12
    readonly property var _does: ({
        workspaces: "Click one to go there; click the current one for the menu",
        media: "The track that plays; click to pause",
        windowTitle: "The title of the window in use; click to move or close it",
        shellUpdate: "A mark when a new version of Silere is out",
        tray: "Icons of apps that run in the background",
        updates: "Checks your system's packages and shows how many can update",
        system: "CPU, memory and temperature",
        network: "Wi-Fi, cable and VPN; click for the list",
        bluetooth: "Your connected devices; click for the list",
        keyboard: "The language you type in; click to change it",
        volume: "Click to mute, scroll to change it",
        microphone: "Appears while an app listens; click to mute",
        brightness: "Scroll to change it, click for the sliders",
        battery: "How much charge is left; click for details",
        indicators: "Marks that your own scripts put on the bar",
        clock: "Click for the calendar; the bell and other marks sit beside it"
    })
    readonly property var _allKeys: ShellSettings.barWidgetKeys
    readonly property var _zones: ["left", "center", "right"]

    signal flipsArmed()

    readonly property int _traySubH: Metrics.rowHeightFor(40)
    readonly property int _panelPadBottom: 8

    // a widget's own options unfold under its row; one with a settings page of its own links there instead.
    // keys: the settings each panel holds, so a search result can unfold the row that has it
    readonly property var _panels: ({
        tray:        { panel: _trayPanel,        keys: ["trayCollapsed"] },
        windowTitle: { panel: _windowTitlePanel, keys: ["showWindowTitleApp", "showWindowTitleIcon"] },
        system:      { panel: _systemPanel,      keys: ["systemShowCpu", "systemShowMemory", "systemShowTemp", "systemRings"] },
        network:     { panel: _networkPanel,     keys: ["networkTrafficStats", "networkSpeedInline", "netVpnShowLink"] },
        battery:     { panel: _batteryPanel,     keys: ["batteryAutoHide"] }
    })
    readonly property var _pages: ({ workspaces: "workspaces", updates: "updates", media: "media", clock: "clock" })

    // one row unfolds at a time. Its key stays while it folds, so the panel stays loaded until another opens
    property string _panelKey: ""
    property bool _panelOpen: false
    // the row that unfolds once the open one has folded
    property string _panelNext: ""
    property real _panelReveal: 0
    readonly property bool _panelMotionAllowed: Motion.allowsMotion(
        Idle.isIdle, ShellSettings.reduceMotion)
    on_PanelMotionAllowedChanged: if (!root._panelMotionAllowed)
        root._showPanel(root._panelNext.length > 0 ? root._panelNext : root._panelOpen ? root._panelKey : "", true)
    // ids toggled while open stay listed, so un-hiding an app that is not running cannot pull its row out from under the pointer
    property var _trayStickyIds: []
    readonly property var _trayItemById: {
        const m = Object.create(null)
        const items = root.trayItems
        for (let i = 0; i < items.length; i++) {
            const id = ShellSettings.trayKey(items[i])
            if (id.length > 0 && !m[id]) m[id] = items[i]
        }
        return m
    }
    readonly property var _trayIds: {
        const out = []
        const items = root.trayItems
        for (let i = 0; i < items.length; i++) {
            const id = ShellSettings.trayKey(items[i])
            if (id.length > 0 && out.indexOf(id) < 0) out.push(id)
        }
        // a bare 1.9 key behind a running app is that app's row, not a second one
        const extra = ShellSettings.trayHiddenIds.concat(root._trayStickyIds)
        for (let i = 0; i < extra.length; i++)
            if (out.indexOf(extra[i]) < 0 && !out.some(id => id.startsWith(extra[i] + "|"))) out.push(extra[i])
        return out
    }
    readonly property real _panelH: {
        const row = _rows.count > 0 ? _rows.itemAt(root._allKeys.indexOf(root._panelKey)) : null
        return row ? row.panelHeight : 0
    }
    readonly property real _panelExtra: root._panelH * root._panelReveal
    readonly property string _panelZone: root._locate(root._panelKey).zone
    readonly property int _panelSlot: root._combinedSlotOf(root._panelKey)

    property var _previewLayout: ({ left: [], center: [], right: [], loc: ({}) })
    property string _draggingKey: ""
    property real _dragY: 0

    readonly property var _leftKeys: _draggingKey.length > 0
        ? _previewLayout.left : ShellSettings.barWidgetOrderLeftKeys
    readonly property var _rightKeys: _draggingKey.length > 0
        ? _previewLayout.right : ShellSettings.barWidgetOrderRightKeys
    readonly property var _centerKeys: _draggingKey.length > 0
        ? _previewLayout.center : ShellSettings.barWidgetOrderCenterKeys
    readonly property int _leftCount: _leftKeys.length
    readonly property int _centerCount: _centerKeys.length
    readonly property int _rightCount: _rightKeys.length
    readonly property bool _leftEmpty: _leftCount === 0
    readonly property bool _centerEmpty: _centerCount === 0
    readonly property bool _rightEmpty: _rightCount === 0
    readonly property int _leftPad: _leftEmpty ? _emptyH : 0
    readonly property int _centerPad: _centerEmpty ? _emptyH : 0
    readonly property int _rightPad: _rightEmpty ? _emptyH : 0
    readonly property int _leftListTop: _topPad + _zoneHeaderH
    readonly property real _leftBottom: _leftListTop + _leftCount * _rowH + _leftPad
        + (_panelZone === "left" ? _panelExtra : 0)
    readonly property real _centerListTop: _leftBottom + _zoneHeaderH
    readonly property real _centerBottom: _centerListTop + _centerCount * _rowH + _centerPad
        + (_panelZone === "center" ? _panelExtra : 0)
    readonly property real _rightListTop: _centerBottom + _zoneHeaderH
    readonly property string _dragZone: _draggingKey.length > 0
        ? _zoneForY(_dragY) : ""
    readonly property int _dragSlot: _combinedSlotOf(_draggingKey)

    width: parent ? parent.width : 0
    readonly property real _rowsBottom: _rightListTop + _rightCount * _rowH + _rightPad
        + (_panelZone === "right" ? _panelExtra : 0)
    height: _rowsBottom + _footerGap + _footerH
    implicitHeight: height

    MotionBehavior on height {
        gate: !_panelRevealAnim.running
        NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
    }

    function _noteFor(key: string): string {
        switch (key) {
        case "battery":
            if (SystemTools.ready && !Battery.upowerReady) return "Needs UPower"
            // with no battery of its own the pill still shows a receiver mouse or keyboard running low
            if (Battery.upowerReady && !Battery.present)
                return Battery.peripherals.length > 0 ? "When a device is low" : "No battery"
            return ShellSettings.batteryAutoHide ? "When unplugged" : ""
        case "bluetooth":
            return Bluetooth.available ? "" : Bluetooth.serviceOff ? "Bluetooth service off" : "No adapter"
        case "network":
            return Network.toolAvailable ? "" : "Needs NetworkManager or iwd"
        case "brightness":
            if (!SystemTools.ready || Brightness.controllable || DisplayBrightness.hasControl) return ""
            if (Brightness.toolAvailable || !SystemTools.hasBacklight)
                return DisplayBrightness.supported && !ShellSettings.ddcBrightnessEnabled ? "Needs External brightness" : "No backlight"
            return "No brightnessctl"
        // the rows without a switch say why
        case "workspaces": return "Always shown"
        case "indicators": return "When a script sets one"
        case "microphone": return "While in use"
        case "media": return "After playback starts"
        case "system": return SysInfo.monitorHasReadings ? "" : "No readings to show"
        case "shellUpdate":
        case "updates": return "When pending"
        case "tray": {
            const n = ShellSettings.trayHiddenIds.length
            if (n > 0) return n + " hidden"
            return root.trayItems.length === 0 ? "No apps running" : ""
        }
        }
        return ""
    }

    function _locate(key: string): var {
        if (root._draggingKey.length === 0) return ShellSettings.barWidgetLocate(key)
        return root._previewLayout.loc[key] ?? ({ zone: "", index: -1 })
    }

    function _makePreviewLayout(left, center, right): var {
        const loc = ({})
        for (let i = 0; i < left.length; i++) loc[left[i]] = { zone: "left", index: i }
        for (let i = 0; i < center.length; i++) loc[center[i]] = { zone: "center", index: i }
        for (let i = 0; i < right.length; i++) loc[right[i]] = { zone: "right", index: i }
        return { left: left, center: center, right: right, loc: loc }
    }

    function _combinedSlotOf(key: string): int {
        if (!key) return -1
        const loc = root._locate(key)
        if (loc.index < 0) return -1
        return loc.zone === "left" ? loc.index
            : loc.zone === "center" ? root._leftCount + loc.index
            : root._leftCount + root._centerCount + loc.index
    }

    function _yForSlot(slot: real): real {
        const below = slot > root._panelSlot ? root._panelExtra : 0
        if (slot < root._leftCount)
            return root._leftListTop + slot * root._rowH
                + (root._panelZone === "left" ? below : 0)
        if (slot < root._leftCount + root._centerCount)
            return root._centerListTop + (slot - root._leftCount) * root._rowH
                + (root._panelZone === "center" ? below : 0)
        return root._rightListTop
            + (slot - root._leftCount - root._centerCount) * root._rowH
            + (root._panelZone === "right" ? below : 0)
    }

    // index the dragged row would take in a zone; an open panel sits between its row and the row after it
    function _zoneIndexForY(zone: string, keys: var, rel: real): int {
        let idx = Math.round(rel / root._rowH)
        if (zone === root._panelZone && root._panelExtra > 0) {
            const t = keys.filter(k => k !== root._draggingKey).indexOf(root._panelKey)
            if (t >= 0)
                idx = rel < (t + 0.5) * root._rowH + root._panelExtra / 2
                    ? Math.min(t, idx)
                    : Math.max(t + 1, Math.round((rel - root._panelExtra) / root._rowH))
        }
        return Math.max(0, Math.min(keys.length, idx))
    }

    function _zoneForY(y: real): string {
        if (y < root._leftBottom + root._zoneHeaderH / 2) return "left"
        if (y < root._centerBottom + root._zoneHeaderH / 2) return "center"
        return "right"
    }

    function _slotForY(y: real): int {
        const zone = root._zoneForY(y)
        if (zone === "left")
            return root._zoneIndexForY("left", root._leftKeys, y - root._leftListTop)
        if (zone === "center")
            return root._leftCount
                + root._zoneIndexForY("center", root._centerKeys, y - root._centerListTop)
        return root._leftCount + root._centerCount
            + root._zoneIndexForY("right", root._rightKeys, y - root._rightListTop)
    }

    // "" folds the open row; instant skips the motion, as a search result landing on an option does
    function _showPanel(key: string, instant: bool): void {
        _panelRevealAnim.stop()
        const animate = root._panelMotionAllowed && !instant
        // another row's options fold first, then these unfold, so the rows between never jump
        if (animate && key.length > 0 && key !== root._panelKey && root._panelReveal > 0) {
            root._panelNext = key
            root._panelOpen = false
            root._animatePanel(0)
            return
        }
        root._panelNext = ""
        if (key.length > 0) {
            if (key === "tray" && (root._panelKey !== "tray" || !root._panelOpen)) root._trayStickyIds = []
            root._panelKey = key
        }
        root._panelOpen = key.length > 0
        if (animate) root._animatePanel(root._panelOpen ? 1 : 0)
        else root._panelReveal = root._panelOpen ? 1 : 0
    }

    function _animatePanel(to: real): void {
        _panelRevealAnim.to = to
        _panelRevealAnim.duration = to > 0 ? Motion.medium : Motion.fast
        // the rows below ride the fold both ways, so both ease into rest, as a Disclosure does
        _panelRevealAnim.easing.bezierCurve = Motion.emphasizedDecel
        _panelRevealAnim.start()
    }

    // options that unfold under the page's lower edge bring the page along
    on_PanelRevealChanged: if (_panelRevealAnim.running) root._followPanel()
    function _followPanel(): void {
        const row = root._panelOpen ? _rows.itemAt(root._allKeys.indexOf(root._panelKey)) : null
        if (row && typeof root.scroller?.revealControl === "function") root.scroller.revealControl(row, row.optionsItem)
    }

    function revealOptions(setting: string): void {
        for (const key in root._panels)
            if (root._panels[key].keys.indexOf(setting) >= 0) root._showPanel(key, true)
    }

    function _setTrayItemShown(id: string, shown: bool): void {
        if (root._trayStickyIds.indexOf(id) < 0)
            root._trayStickyIds = root._trayStickyIds.concat([id])
        ShellSettings.setTrayItemHidden(id, !shown)
        if (shown) ShellSettings.trayWidget = true
    }

    function _showAllTrayItems(): void {
        root._trayStickyIds = root._trayStickyIds.concat(ShellSettings.trayHiddenIds
            .filter(id => root._trayStickyIds.indexOf(id) < 0))
        root.flipsArmed()
        ShellSettings.trayHidden = ""
        ShellSettings.trayWidget = true
    }

    function _resetAll(): void {
        root._trayStickyIds = root._trayStickyIds.concat(ShellSettings.trayHiddenIds
            .filter(id => root._trayStickyIds.indexOf(id) < 0))
        root.flipsArmed()
        ShellSettings.resetBarWidgets()
    }

    // rows, headers and the card height read the reveal every frame; their own Behaviors stand down while it runs
    NumberAnimation {
        id: _panelRevealAnim
        target: root
        property: "_panelReveal"
        easing.type: Easing.BezierSpline
        onFinished: {
            if (root._panelNext.length > 0) root._showPanel(root._panelNext, false)
            else Qt.callLater(root._followPanel)
        }
    }

    function _beginDrag(key: string): void {
        root._previewLayout = root._makePreviewLayout(
            ShellSettings.barWidgetOrderLeftKeys.slice(),
            ShellSettings.barWidgetOrderCenterKeys.slice(),
            ShellSettings.barWidgetOrderRightKeys.slice())
        root._dragY = root._yForSlot(root._combinedSlotOf(key))
        root._dragScrollOffset = 0
        root._autoScrollDir = 0
        root._draggingKey = key
        if (key === root._panelKey && root._panelReveal > 0) root._showPanel("", true)
    }

    function _previewMove(key: string, zone: string, atIndex: int): void {
        const left = root._previewLayout.left.filter(function(k) { return k !== key })
        const center = root._previewLayout.center.filter(function(k) { return k !== key })
        const right = root._previewLayout.right.filter(function(k) { return k !== key })
        const target = zone === "left" ? left : zone === "center" ? center : right
        const clamped = Math.max(0, Math.min(target.length, Math.round(atIndex)))
        target.splice(clamped, 0, key)
        // one assignment keeps every row on the same layout snapshot instead of two binding rounds per drag step
        root._previewLayout = root._makePreviewLayout(left, center, right)
    }

    function _clampDragY(y: real): real {
        const maxY = root._rightEmpty ? root._rightListTop
            : root._rightListTop + (root._rightCount - 1) * root._rowH
                + (root._panelZone === "right" ? root._panelExtra : 0)
        return Math.max(root._leftListTop, Math.min(maxY, y))
    }

    function _applyDragPosition(key: string): void {
        const targetZone = root._zoneForY(root._dragY)
        const slot = root._slotForY(root._dragY)
        const targetIndex = targetZone === "left" ? slot
            : targetZone === "center" ? slot - root._leftCount
            : slot - root._leftCount - root._centerCount
        const loc = root._locate(key)
        if (targetZone !== loc.zone || targetIndex !== loc.index)
            root._previewMove(key, targetZone, targetIndex)
    }

    // the pointer stays put while the view scrolls, so edge distance is measured in the scroller's own coordinates, not the list's
    function _updateAutoScroll(): void {
        const f = root.scroller
        if (!f || root._draggingKey.length === 0) {
            root._autoScrollDir = 0
            return
        }
        const p = root.mapToItem(f, 0, root._dragY + root._rowH / 2)
        root._autoScrollDir = p.y < (Number(f.revealTopInset) || 0) + root._rowH ? -1
            : p.y > f.height - root._rowH ? 1 : 0
    }

    property int _autoScrollDir: 0
    // translation is measured from the grab point, so auto-scrolled distance has to be carried separately or the next pointer move undoes it
    property real _dragScrollOffset: 0

    Timer {
        interval: 16
        repeat: true
        running: root._autoScrollDir !== 0 && root._draggingKey.length > 0
            && root.scroller !== null
        onTriggered: {
            const f = root.scroller
            if (!f) return
            const maxY = Math.max(0, f.contentHeight - f.height)
            const next = Math.max(0, Math.min(maxY, f.contentY + root._autoScrollDir * 6))
            const delta = next - f.contentY
            if (delta === 0) {
                root._autoScrollDir = 0
                return
            }
            f.contentY = next
            // carry the row with the view or it slides out from under the pointer
            root._dragScrollOffset += delta
            root._dragY = root._clampDragY(root._dragY + delta)
            root._applyDragPosition(root._draggingKey)
        }
    }

    // the keyboard's drag: one place along the whole bar, into the next zone past either end, as a drop lands
    function _moveBy(key: string, delta: int): void {
        const loc = ShellSettings.barWidgetLocate(key)
        let z = root._zones.indexOf(loc.zone)
        if (z < 0 || root._draggingKey.length > 0) return
        const zones = [ShellSettings.barWidgetOrderLeftKeys.slice(),
            ShellSettings.barWidgetOrderCenterKeys.slice(), ShellSettings.barWidgetOrderRightKeys.slice()]
        zones[z].splice(loc.index, 1)
        let at = loc.index + delta
        if (at < 0) {
            if (--z < 0) return
            at = zones[z].length
        } else if (at > zones[z].length) {
            if (++z > 2) return
            at = 0
        }
        zones[z].splice(at, 0, key)
        ShellSettings.setBarWidgetLayout(zones[0], zones[1], zones[2])
    }

    function _rowOf(item): var {
        for (let it = item; it && it !== root; it = it.parent)
            if (it.parent === root && it.toggleControl !== undefined) return it
        return null
    }
    // rows are built in a fixed key order so a drag never rebuilds one, which left Tab walking that order instead of the one
    // drawn: each row's stops in reading order, rows as drawn; past either end, the stop the build order would leave to
    function _tabTarget(from: Item, forward: bool): var {
        const stops = []
        const order = root._leftKeys.concat(root._centerKeys, root._rightKeys)
        for (let i = 0; i < order.length; i++) {
            const row = _rows.itemAt(root._allKeys.indexOf(order[i]))
            if (row) stops.push(...row.tabStops().filter(stop => stop && stop.activeFocusOnTab))
        }
        // the reset button closes the list: back from it is the last row drawn, forward is the build order's own
        if (from === _reset) return forward ? null : (stops[stops.length - 1] ?? null)
        const at = stops.indexOf(from)
        if (at < 0) return null
        const next = stops[at + (forward ? 1 : -1)]
        if (next) return next
        let out = from
        for (let hops = 0; out && root._rowOf(out) && hops < 200; hops++) out = out.nextItemInFocusChain(forward)
        return out
    }
    function _tabKey(event, from: Item): void {
        if ((event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab)
                || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return
        const forward = event.key === Qt.Key_Tab
        const next = root._tabTarget(from, forward)
        if (!next) return
        event.accepted = true
        next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
    }

    function _finishDrag(key: string): void {
        if (root._draggingKey !== key) return
        root._autoScrollDir = 0
        ShellSettings.setBarWidgetLayout(
            root._previewLayout.left, root._previewLayout.center,
            root._previewLayout.right)
        root._draggingKey = ""
        root._previewLayout = ({ left: [], center: [], right: [], loc: ({}) })
    }

    ShellText {
        x: Metrics.amplePad
        width: parent.width - 2 * x
        height: root._topPad
        // pointer words: the grip's arrow keys are in its accessible description and the usage guide
        text: "Drag a row to move it · click a row for its options"
        elide: Text.ElideRight
        color: Theme.menuTextDetail
        font.pixelSize: Settings.fontAmpleDetail
    }

    Repeater {
        model: 3
        delegate: Item {
            id: _zoneHeader
            required property int index
            readonly property string zone: root._zones[index]
            readonly property var keys: zone === "left" ? root._leftKeys
                : zone === "center" ? root._centerKeys : root._rightKeys
            readonly property int enabledCount: keys.filter(key =>
                ShellSettings.barWidgetSupportsOrientation(key, Metrics.barVertical)
                    && ShellSettings.barWidgetConfiguredVisible(key)).length
            readonly property bool hot: root._dragZone === zone

            x: 0
            y: zone === "left" ? root._topPad
                : zone === "center" ? root._leftBottom : root._centerBottom
            width: root.width
            height: root._zoneHeaderH

            ShellText {
                anchors.left: parent.left
                anchors.leftMargin: Metrics.amplePad
                anchors.right: _count.left
                anchors.rightMargin: 10
                elide: Text.ElideRight
                anchors.verticalCenter: _count.verticalCenter
                text: _zoneHeader.zone === "center" ? "Center"
                    : _zoneHeader.zone === "left" ? (Metrics.barVertical ? "Top" : "Left")
                    : (Metrics.barVertical ? "Bottom" : "Right")
                color: _zoneHeader.hot ? Theme.accentInk : Theme.text
                font.pixelSize: Settings.fontAmple + 2
                font.weight: Font.DemiBold
                ColorFade on color {}
            }
            ShellText {
                id: _count
                anchors.right: parent.right
                anchors.rightMargin: Metrics.amplePad
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: Metrics.snap4(8 * Metrics.typeGain)
                text: _zoneHeader.enabledCount + " on"
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontAmpleDetail
            }

            MotionBehavior on y {
                gate: !_panelRevealAnim.running
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }
        }
    }

    Rectangle {
        id: _dropSlot
        visible: root._dragSlot >= 0
        x: 4
        width: root.width - 8
        y: visible ? root._yForSlot(root._dragSlot) : root._dragY
        height: root._rowH
        radius: Theme.radiusControl
        antialiasing: true
        color: Theme.withAlpha(Theme.accent, 0.10)

        OutlineBorder {
            radius: _dropSlot.radius
            outlineColor: Theme.withAlpha(Theme.accent, 0.42)
        }

        MotionBehavior on y {
            gate: root._draggingKey.length > 0
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }
    }

    Repeater {
        id: _rows
        model: root._allKeys

        delegate: Item {
            id: _row
            required property string modelData

            readonly property string key: modelData
            readonly property var meta: ShellSettings.barWidgetMeta[key]
            readonly property string searchKey: meta.setting
            readonly property real topRadius: Theme.radiusControl
            readonly property real bottomRadius: Theme.radiusControl
            readonly property real cardInset: 0
            readonly property var loc: root._locate(key)
            readonly property string zone: loc.zone
            readonly property int zoneIndex: loc.index
            readonly property int combinedSlot: zone === "left" ? zoneIndex
                : zone === "center" ? root._leftCount + zoneIndex
                : root._leftCount + root._centerCount + zoneIndex
            readonly property bool dragging: root._draggingKey === key
            readonly property bool hasToggle: meta.setting.length > 0
            readonly property bool checked: ShellSettings.barWidgetConfiguredVisible(key)
            // the clock carries the status marks, so they go with it
            readonly property string note: !ShellSettings.barWidgetSupportsOrientation(key, Metrics.barVertical)
                ? "Only on a top or bottom bar" : checked ? root._noteFor(key) : key === "clock" ? "Marks beside it hide too" : ""
            readonly property var panel: root._panels[key] ?? null
            readonly property string page: root._pages[key] ?? ""
            readonly property bool unfolded: root._panelKey === key
            readonly property real panelHeight: _panelLoader.item ? _panelLoader.item.implicitHeight + root._panelPadBottom : 0
            readonly property Item toggleControl: _toggleTarget
            readonly property Item optionsItem: _panelLoader
            function tabStops(): var {
                const stops = [_chevron, _dragGrip, _toggleTarget]
                const panel = _panelLoader.item
                const walk = it => {
                    if (!it || !it.visible) return
                    if (it.activeFocusOnTab) stops.push(it)
                    for (let i = 0; i < it.children.length; i++) walk(it.children[i])
                }
                walk(panel)
                return stops
            }

            x: 4
            width: root.width - 8
            height: root._rowH
            z: dragging ? 20 : 1
            y: dragging ? root._dragY : root._yForSlot(combinedSlot)

            MotionBehavior on y {
                gate: !_row.dragging && !_panelRevealAnim.running
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }

            Connections {
                target: root
                function onFlipsArmed() { _toggle.armFlipAnimation() }
            }

            TapHandler {
                enabled: _chevron.shown
                onTapped: (point) => {
                    if (point.position.x < _toggleTarget.x) _chevron.activate()
                }
            }
            // lifted, it covers the place it will drop into
            Rectangle {
                visible: _row.dragging
                anchors.fill: parent
                radius: _row.topRadius
                color: Theme.menuControlSolid
            }
            RowHoverBg {
                anchors.fill: parent
                cardInset: _row.cardInset
                topRadius: _row.topRadius
                bottomRadius: _row.bottomRadius
                active: _row.dragging || _rowHover.hovered
                fillColor: _row.dragging ? Theme.accent : Theme.text
                fillOpacity: _row.dragging ? 0.11 : 0.04
            }

            HoverHandler {
                id: _rowHover
                cursorShape: _drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            }

            DragHandler {
                id: _drag
                target: null
                property real startY: 0

                onActiveChanged: {
                    if (active) {
                        root._beginDrag(_row.key)
                        startY = root._dragY
                    } else {
                        root._finishDrag(_row.key)
                    }
                }

                onTranslationChanged: {
                    if (!active) return
                    root._dragY = root._clampDragY(
                        startY + translation.y + root._dragScrollOffset)
                    root._applyDragPosition(_row.key)
                    root._updateAutoScroll()
                }
            }

            ShellText {
                id: _glyph
                anchors.left: parent.left
                anchors.leftMargin: 12
                y: Math.round((root._rowH - height) / 2)
                width: 22
                horizontalAlignment: Text.AlignHCenter
                text: _row.meta.glyph
                color: _row.checked
                    ? Theme.withAlpha(Theme.accentInk, 0.90)
                    : Theme.menuTextQuiet
                font.pixelSize: Settings.iconSize + 5
                ColorFade on color {}
            }

            Column {
                anchors.left: _glyph.right
                anchors.leftMargin: 12
                anchors.right: _note.left
                anchors.rightMargin: _note.text.length > 0 ? 12 : 0
                y: Math.round((root._rowH - height) / 2)
                spacing: 3

                ShellText {
                    width: parent.width
                    text: _row.meta.label
                    elide: Text.ElideRight
                    color: _row.checked ? Theme.text : Theme.withAlpha(Theme.text, 0.62)
                    font.pixelSize: Settings.fontAmple
                    ColorFade on color {}
                }
                ShellText {
                    width: parent.width
                    text: root._does[_row.key] ?? ""
                    elide: Text.ElideRight
                    color: Theme.menuTextDetail
                    opacity: _row.checked ? 1 : 0.72
                    font.pixelSize: Settings.fontAmpleDetail
                }
            }

            ShellText {
                id: _note
                anchors.right: _chevron.left
                anchors.rightMargin: 4
                y: Math.round((root._rowH - height) / 2)
                text: _row.note
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontAmpleDetail
            }

            Item {
                id: _chevron
                readonly property bool shown: _row.panel !== null || _row.page.length > 0
                visible: shown
                anchors.right: _dragGrip.left
                width: shown ? 28 : 0
                height: root._rowH

                readonly property bool opened: root._panelOpen && _row.unfolded
                function activate(): void {
                    if (_row.page.length > 0) MenuState.setSettingsSection(_row.page)
                    else root._showPanel(opened ? "" : _row.key, false)
                }

                Accessible.role: Accessible.Button
                Accessible.name: _row.page.length > 0 ? _row.meta.label + " settings"
                    : (opened ? "Hide " : "Show ") + _row.meta.label + " options"
                Accessible.focusable: visible && root._draggingKey.length === 0
                Accessible.onPressAction: if (Accessible.focusable) activate()
                KeyboardFocus {
                    interactive: control ? control.Accessible.focusable : false
                    onActivated: { if (control) control.Accessible.pressAction() }
                }
                Keys.onPressed: event => root._tabKey(event, _chevron)

                ShellText {
                    anchors.centerIn: parent
                    // an arrow leaves for another page, a chevron opens in place
                    text: _row.page.length > 0 ? "󰁔" : "󰅀"
                    rotation: _chevron.opened ? 180 : 0
                    transformOrigin: Item.Center
                    color: _chevHover.hovered ? Theme.text
                        : _chevron.opened ? Theme.menuTextDetail : Theme.menuTextQuiet
                    font.pixelSize: Settings.fontAmple
                    Disclosure on rotation {}
                    ColorFade on color {}
                }

                HoverHandler { id: _chevHover; cursorShape: Qt.PointingHandCursor }
            }


            Item {
                id: _dragGrip
                // an arrow here moves the widget and not the keys: FocusWalk leaves the grip to Tab and Right
                readonly property bool ownArrows: true
                // _toggleTarget keeps its geometry while hidden, so the grip holds one column on every row
                anchors.right: _toggleTarget.left
                anchors.rightMargin: 4
                width: Metrics.glyphSlotWidth + 4
                height: root._rowH

                // a screen reader names it a button, so pressing it does what its name says
                Accessible.role: Accessible.Button
                Accessible.name: "Move " + _row.meta.label
                Accessible.description: "Enter or Down moves it along, Up back"
                Accessible.focusable: root._draggingKey.length === 0
                Accessible.onPressAction: if (Accessible.focusable) root._moveBy(_row.key, 1)
                KeyboardFocus {
                    id: _gripFocus
                    interactive: control ? control.Accessible.focusable : false
                    listNavigation: true
                    customNavigation: true
                    onNavigated: direction => root._moveBy(_row.key, direction)
                    onActivated: { if (control) control.Accessible.pressAction() }
                }
                Keys.onPressed: event => root._tabKey(event, _dragGrip)
                // the row eases to its new place, and a move across a zone header can carry it out of view
                Connections {
                    target: _row
                    function onYChanged() { if (_dragGrip.activeFocus) _gripFocus.reveal() }
                }

                ShellText {
                    anchors.centerIn: parent
                    text: "󰇙"
                    color: Theme.withAlpha(Theme.subtext,
                        _row.dragging || _rowHover.hovered || _dragGrip.activeFocus ? 0.68 : 0.38)
                    font.pixelSize: Settings.fontAmple
                    ColorFade on color {}
                }
            }

            Item {
                id: _toggleTarget
                visible: _row.hasToggle
                enabled: _row.hasToggle && root._draggingKey.length === 0
                anchors.right: parent.right
                // row inset 4 + 12 + the switch's inset inside this target = the 20 a Settings row ends on
                anchors.rightMargin: 12
                width: _toggle.implicitWidth + 8
                height: root._rowH

                Accessible.role: Accessible.CheckBox
                Accessible.name: _row.meta.label
                Accessible.description: _row.note
                Accessible.checkable: true
                Accessible.checked: _row.checked
                Accessible.focusable: enabled
                Accessible.onPressAction: _toggleTap.activate()
                KeyboardFocus {
                    interactive: control ? control.Accessible.focusable : false
                    listNavigation: true
                    onActivated: { if (control) control.Accessible.pressAction() }
                }
                Keys.onPressed: event => root._tabKey(event, _toggleTarget)
                Accessible.onToggleAction: _toggleTap.activate()

                HoverHandler { id: _toggleHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    id: _toggleTap
                    function activate(): void {
                        if (!_toggleTarget.enabled || !_toggleTarget.visible) return
                        _toggle.armFlipAnimation()
                        ShellSettings.setBarWidgetConfiguredVisible(
                            _row.key, !_row.checked)
                    }
                    onTapped: _toggleTap.activate()
                }

                ToggleSwitch {
                    id: _toggle
                    anchors.centerIn: parent
                    checked: _row.checked
                    highlighted: _toggleHover.hovered
                    pressed: _toggleTap.pressed
                }
            }

            Loader {
                id: _panelLoader
                objectName: "widget-options"
                active: _row.panel !== null && _row.unfolded
                y: root._rowH
                width: parent.width
                height: _row.unfolded ? root._panelExtra : 0
                visible: height > 0.5
                enabled: _chevron.opened && root._draggingKey.length === 0
                clip: true
                opacity: root._panelReveal
                sourceComponent: _row.panel ? _row.panel.panel : null
            }

            // options sit after the switch, so Shift+Tab from the first reaches it; past the last, the focus chain would
            // run on in build order, so this stop hands Tab on to the next row as drawn
            Item {
                activeFocusOnTab: _chevron.opened && root._draggingKey.length === 0
                onActiveFocusChanged: if (activeFocus) {
                    const stops = _row.tabStops()
                    const next = root._tabTarget(stops[stops.length - 1], true)
                    if (next) next.forceActiveFocus(Qt.TabFocusReason)
                }
            }
        }
    }

    Repeater {
        model: 3
        delegate: Rectangle {
            id: _empty
            required property int index
            readonly property string zone: root._zones[index]
            readonly property bool shown: zone === "left" ? root._leftEmpty
                : zone === "center" ? root._centerEmpty : root._rightEmpty
            readonly property bool hot: root._dragZone === zone

            visible: shown
            x: 8
            width: root.width - 16
            y: (zone === "left" ? root._leftListTop
                : zone === "center" ? root._centerListTop
                : root._rightListTop) + 2
            height: root._emptyH - 4
            radius: Theme.radiusControl
            antialiasing: true
            color: Theme.withAlpha(Theme.accent, hot ? 0.08 : 0.025)

            OutlineBorder {
                radius: _empty.radius
                outlineColor: Theme.withAlpha(Theme.accent,
                    _empty.hot ? 0.38 : 0.14)
                ColorFade on outlineColor {}
            }

            ShellText {
                anchors.centerIn: parent
                text: root._draggingKey.length > 0 ? "Drop here" : "Empty"
                color: _empty.hot ? Theme.menuTextDetail : Theme.menuTextQuiet
                font.pixelSize: Settings.fontMicro
            }

            ColorFade on color {}
            MotionBehavior on y {
                gate: !_panelRevealAnim.running
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }
        }
    }

    Component {
        id: _trayPanel

        Item {
            implicitHeight: _trayList.y + (root._trayIds.length > 0 ? _trayList.implicitHeight : root._emptyH)
            opacity: ShellSettings.trayWidget ? 1.0 : Theme.disabledOpacity
            MotionBehavior on opacity {NumberAnimation { duration: Motion.color } }

            OptionsCard {
                id: _trayOptions
                ToggleRow {
                    label: "Collapse tray"
                    description: "Hides the icons behind an arrow until you point at it"
                    key: "trayCollapsed"
                }
            }

            ShellText {
                visible: root._trayIds.length === 0
                x: root._textX
                y: _trayList.y
                height: root._emptyH
                verticalAlignment: Text.AlignVCenter
                text: "No tray apps running"
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontAmpleDetail
            }

            Column {
                id: _trayList
                y: _trayOptions.height + root._panelPadBottom
                width: parent.width

                Repeater {
                    model: root._trayIds

                    delegate: Item {
                        id: _sub
                        required property string modelData
                        readonly property var item: root._trayItemById[modelData] ?? null
                        readonly property bool running: item !== null
                        readonly property string _providedIconSource: _sub.running
                            ? IconResolver.trayIconSource(_sub.item.icon) : ""
                        property bool _providedIconFailed: false
                        on_ProvidedIconSourceChanged: _sub._providedIconFailed = false
                        readonly property bool checked: !ShellSettings.trayItemHidden(modelData)
                        readonly property string statusText: !_sub.running ? "Not running"
                            : !_sub.checked ? "Hidden"
                            : !ShellSettings.trayWidget ? "Tray off"
                            : ShellSettings.trayCollapsed && ShellSettings.trayItemPinned(modelData) ? "Pinned" : "Shown"
                        readonly property string label: !running ? ShellSettings.trayKeyLabel(modelData)
                            : SafeText.singleLineText(
                                String(item.title || "").length > 0 ? item.title
                                : String(item.tooltipTitle || "").length > 0 ? item.tooltipTitle
                                : modelData, 128)

                        width: parent.width
                        height: root._traySubH

                        function toggleShown(): void {
                            if (!_sub.enabled || !_sub.visible) return
                            _subToggle.armFlipAnimation()
                            root._setTrayItemShown(_sub.modelData,
                                !ShellSettings.trayWidget || !_sub.checked)
                        }

                        Accessible.role: Accessible.CheckBox
                        Accessible.name: _sub.label
                        Accessible.description: _sub.statusText
                        Accessible.checkable: true
                        Accessible.checked: _sub.checked && ShellSettings.trayWidget
                        Accessible.focusable: enabled
                        Accessible.onPressAction: _sub.toggleShown()
                        KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }
                        Accessible.onToggleAction: _sub.toggleShown()
                        Keys.onPressed: event => root._tabKey(event, _sub)

                        Connections {
                            target: root
                            function onFlipsArmed() { _subToggle.armFlipAnimation() }
                        }

                        RowHoverBg {
                            anchors.fill: parent
                            cardInset: 0
                            topRadius: Theme.radiusControl
                            bottomRadius: Theme.radiusControl
                            active: _subHover.hovered
                            fillColor: Theme.text
                            fillOpacity: 0.04
                        }

                        HoverHandler { id: _subHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            id: _subTap
                            onTapped: _sub.toggleShown()
                        }

                        Item {
                            id: _subIcon
                            x: root._textX
                            anchors.verticalCenter: parent.verticalCenter
                            width: Settings.iconSize + 6
                            height: width
                            opacity: _sub.checked ? 1.0 : 0.45
                            MotionBehavior on opacity {NumberAnimation { duration: Motion.color } }

                            ShellIcon {
                                id: _subImage
                                anchors.centerIn: parent
                                side: parent.width
                                asyncSource: IconResolver.trayAppIconSource(
                                    _sub._providedIconFailed ? "" : _sub._providedIconSource, _sub.modelData)
                                backer.cache: false
                                visible: status === Image.Ready
                                onStatusChanged: {
                                    if (status === Image.Error && !_sub._providedIconFailed
                                            && _sub._providedIconSource.length > 0)
                                        _sub._providedIconFailed = true
                                }
                            }

                            ShellText {
                                anchors.centerIn: parent
                                visible: !_subImage.visible
                                text: SafeText.initial(_sub.label, "?")
                                color: Theme.subtext
                                font.pixelSize: Settings.fontCaption
                            }
                        }

                        ShellText {
                            anchors.left: _subIcon.right
                            anchors.leftMargin: 10
                            anchors.right: _subNote.left
                            anchors.rightMargin: _subNote.text.length > 0 ? 8 : 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: _sub.label
                            elide: Text.ElideRight
                            color: _sub.checked
                                ? Theme.withAlpha(Theme.text, 0.90) : Theme.menuTextDetail
                            font.pixelSize: Settings.fontAmple
                            ColorFade on color {}
                        }

                        ShellText {
                            id: _subNote
                            anchors.right: _subToggleTarget.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: _sub.statusText
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontAmpleDetail
                        }

                        Item {
                            id: _subToggleTarget
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            width: _subToggle.implicitWidth + 8
                            height: parent.height

                            ToggleSwitch {
                                id: _subToggle
                                anchors.centerIn: parent
                                checked: _sub.checked && ShellSettings.trayWidget
                                highlighted: _subHover.hovered
                                pressed: _subTap.pressed
                            }
                        }
                    }
                }

                InlineOptionRow {
                    visible: ShellSettings.trayHiddenIds.length > 0
                    width: parent.width
                    height: root._traySubH
                    glyph: "󰈈"
                    id: _showAll
                    label: "Show all apps"
                    onTriggered: root._showAllTrayItems()
                    // the last stop of the tray's row: left to the build order, Tab went back up to the row's own grip
                    Keys.onPressed: event => root._tabKey(event, _showAll)
                }
            }
        }
    }

    // a card under the row it belongs to: its glyphs line up with the row's label, its switches with the list's
    component OptionsCard: SettingsCard {
        x: root._textX - Metrics.amplePad
        // out to the list's edge: the row it stands under ends 4 px short of it
        width: parent ? parent.width - x + 4 : 0
        ample: true
    }
    // an options panel greys out with its widget, as the tray's apps do
    component OptionsPanel: Item {
        id: _options
        required property string widget
        default property alias rows: _optionsCard.rows
        implicitHeight: _optionsCard.height
        opacity: ShellSettings.barWidgetConfiguredVisible(_options.widget) ? 1.0 : Theme.disabledOpacity
        MotionBehavior on opacity {NumberAnimation { duration: Motion.color } }
        OptionsCard { id: _optionsCard }
    }

    Component {
        id: _windowTitlePanel
        OptionsPanel {
            widget: "windowTitle"
            ToggleRow {
                label: "App name"
                description: "Adds the app's name to the title"
                key: "showWindowTitleApp"
            }
            ToggleRow {
                label: "App icon"
                description: "Puts the app's icon before the title"
                key: "showWindowTitleIcon"
            }
        }
    }

    Component {
        id: _systemPanel
        OptionsPanel {
            widget: "system"
            ToggleRow {
                label: "CPU usage"
                key: "systemShowCpu"
            }
            ToggleRow {
                label: "Memory in use"
                key: "systemShowMemory"
            }
            ToggleRow {
                label: "CPU temperature"
                key: "systemShowTemp"
                available: !CpuTemp.sensorMissing
                dependsNote: "No sensor"
            }
            ChoiceChipRow {
                label: "Monitor style"
                description: "Rings fill up with each reading; Plain has icons and numbers only"
                searchKey: "systemRings"
                currentValue: ShellSettings.systemRings ? "rings" : "plain"
                model: [
                    { value: "plain", label: "Plain" },
                    { value: "rings", label: "Rings" }
                ]
                onChosen: (v) => ShellSettings.systemRings = v === "rings"
            }
        }
    }

    Component {
        id: _networkPanel
        OptionsPanel {
            widget: "network"
            ToggleRow {
                key: "networkTrafficStats"
                label: "Network speed"
                description: "Upload and download speed when you point at the widget"
                available: Network.toolAvailable
                dependsNote: "No network service"
            }
            CollapsibleSection {
                expanded: ShellSettings.networkTrafficStats && Network.toolAvailable
                ToggleRow {
                    label: "Always show speed"
                    description: "Shows the speed on the bar whenever data moves"
                    key: "networkSpeedInline"
                    blocked: Metrics.barVertical
                    dependsNote: "Only on a top or bottom bar"
                }
            }
            ToggleRow {
                key: "netVpnShowLink"
                label: "Connection beside VPN"
                description: "Shows the Wi-Fi or cable icon too while a VPN is on"
                available: Network.toolAvailable
                dependsNote: "No network service"
            }
        }
    }

    Component {
        id: _batteryPanel
        OptionsPanel {
            widget: "battery"
            ToggleRow {
                label: "Hide while plugged in"
                description: "The battery comes back when you unplug the charger"
                key: "batteryAutoHide"
                available: Battery.available
                dependsNote: "No battery"
            }
        }
    }

    Item {
        y: root._rowsBottom + root._footerGap
        width: parent.width
        height: root._footerH

        MotionBehavior on y {
            gate: !_panelRevealAnim.running
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }

        ConfirmButton {
            id: _reset
            anchors.right: parent.right
            // the right column every settings control ends on
            anchors.rightMargin: Metrics.amplePad
            anchors.verticalCenter: parent.verticalCenter
            designHeight: 28
            glyph: "󰦛"
            label: "Reset"
            tint: Theme.warning
            shown: ShellSettings.barWidgetsModified
            onConfirmed: root._resetAll()
            Keys.onPressed: event => root._tabKey(event, _reset)
        }

        Hairline {
            visible: ShellSettings.barWidgetsModified
            anchors.left: parent.left
            anchors.leftMargin: Metrics.amplePad
            anchors.right: parent.right
            anchors.rightMargin: Metrics.amplePad
            anchors.top: parent.top
            color: Theme.menuDivider
        }
    }
}
