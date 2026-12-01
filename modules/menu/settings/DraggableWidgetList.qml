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

    // the list opens on its first zone and the hint and Reset close the card; every part is on the 4px grid, or at 1.25 its outline falls between device pixels
    readonly property int _topPad: 8
    readonly property int _footerGap: 4
    readonly property int _footerH: Metrics.rowHeightFor(32)
    readonly property int _zoneHeaderH: 20
    readonly property int _rowH: Metrics.rowHeightFor(32)
    readonly property int _emptyH: Metrics.rowHeightFor(28)
    readonly property var _allKeys: ShellSettings.barWidgetKeys
    readonly property var _zones: ["left", "center", "right"]

    signal flipsArmed()

    readonly property int _traySubH: Metrics.rowHeightFor(28)
    readonly property int _trayPadBottom: 4
    property bool _trayOpen: false
    property real _trayReveal: 0
    readonly property bool _trayMotionAllowed: Motion.allowsMotion(
        Idle.isIdle, ShellSettings.reduceMotion)
    on_TrayMotionAllowedChanged: if (!root._trayMotionAllowed) {
        _trayRevealAnim.stop()
        root._trayReveal = root._trayOpen ? 1 : 0
    }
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
    readonly property int _trayPanelH: root._trayIds.length > 0
        ? root._trayIds.length * root._traySubH + root._trayPadBottom
            + (ShellSettings.trayHiddenIds.length > 0 ? root._traySubH : 0)
        : root._emptyH
    readonly property real _trayExtra: root._trayPanelH * root._trayReveal
    readonly property string _trayZone: root._locate("tray").zone
    readonly property int _traySlot: root._combinedSlotOf("tray")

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
        + (_trayZone === "left" ? _trayExtra : 0)
    readonly property real _centerListTop: _leftBottom + _zoneHeaderH
    readonly property real _centerBottom: _centerListTop + _centerCount * _rowH + _centerPad
        + (_trayZone === "center" ? _trayExtra : 0)
    readonly property real _rightListTop: _centerBottom + _zoneHeaderH
    readonly property string _dragZone: _draggingKey.length > 0
        ? _zoneForY(_dragY) : ""
    readonly property int _dragSlot: _combinedSlotOf(_draggingKey)

    width: parent ? parent.width : 0
    readonly property real _rowsBottom: _rightListTop + _rightCount * _rowH + _rightPad
        + (_trayZone === "right" ? _trayExtra : 0)
    height: _rowsBottom + _footerGap + _footerH
    implicitHeight: height

    MotionBehavior on height {
        gate: !_trayRevealAnim.running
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
            return Network.toolAvailable ? "" : "Needs NetworkManager"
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
        const below = slot > root._traySlot ? root._trayExtra : 0
        if (slot < root._leftCount)
            return root._leftListTop + slot * root._rowH
                + (root._trayZone === "left" ? below : 0)
        if (slot < root._leftCount + root._centerCount)
            return root._centerListTop + (slot - root._leftCount) * root._rowH
                + (root._trayZone === "center" ? below : 0)
        return root._rightListTop
            + (slot - root._leftCount - root._centerCount) * root._rowH
            + (root._trayZone === "right" ? below : 0)
    }

    // index the dragged row would take in a zone; an open tray panel sits between the tray and the row after it
    function _zoneIndexForY(zone: string, keys: var, rel: real): int {
        let idx = Math.round(rel / root._rowH)
        if (zone === root._trayZone && root._trayExtra > 0) {
            const t = keys.filter(k => k !== root._draggingKey).indexOf("tray")
            if (t >= 0)
                idx = rel < (t + 0.5) * root._rowH + root._trayExtra / 2
                    ? Math.min(t, idx)
                    : Math.max(t + 1, Math.round((rel - root._trayExtra) / root._rowH))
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

    function _setTrayOpen(open: bool): void {
        if (root._trayOpen === open) return
        root._trayOpen = open
        if (open) root._trayStickyIds = []
        _trayRevealAnim.stop()
        if (!root._trayMotionAllowed) {
            root._trayReveal = open ? 1 : 0
            return
        }
        _trayRevealAnim.to = open ? 1 : 0
        _trayRevealAnim.duration = open ? Motion.medium : Motion.fast
        // the rows below ride the fold both ways, so both ease into rest, as a Disclosure does
        _trayRevealAnim.easing.bezierCurve = Motion.emphasizedDecel
        _trayRevealAnim.start()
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
        id: _trayRevealAnim
        target: root
        property: "_trayReveal"
        easing.type: Easing.BezierSpline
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
        if (key === "tray" && root._trayReveal > 0) {
            _trayRevealAnim.stop()
            root._trayOpen = false
            root._trayReveal = 0
        }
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
                + (root._trayZone === "right" ? root._trayExtra : 0)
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

    // rows are built in a fixed key order so a drag never rebuilds one, which left arrow keys and Tab walking
    // that order instead of the one drawn
    function _toggleAfter(key: string, direction: int): var {
        const order = root._leftKeys.concat(root._centerKeys, root._rightKeys)
        for (let i = order.indexOf(key) + direction; i >= 0 && i < order.length; i += direction) {
            const row = _rows.itemAt(root._allKeys.indexOf(order[i]))
            if (row && row.toggleControl.activeFocusOnTab) return row.toggleControl
        }
        return null
    }
    function _focusToggleAfter(key: string, direction: int): void {
        const next = root._toggleAfter(key, direction)
        if (next) next.forceActiveFocus(direction > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason)
    }

    function _rowOf(item): var {
        for (let it = item; it && it !== root; it = it.parent)
            if (it.parent === root && it.toggleControl !== undefined) return it
        return null
    }
    // each row's stops in reading order, rows as drawn; past either end, the stop the build order would leave to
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

    Rectangle {
        id: _surface
        anchors.fill: parent
        radius: Theme.radiusCard
        antialiasing: true
        color: Theme.menuCard

        OutlineBorder {
            radius: _surface.radius
            outlineColor: Theme.menuCardBorder
        }
    }

    Repeater {
        model: 3
        delegate: Item {
            id: _zoneHeader
            required property int index
            readonly property string zone: root._zones[index]
            readonly property var keys: zone === "left" ? root._leftKeys
                : zone === "center" ? root._centerKeys : root._rightKeys
            readonly property int shown: keys.filter(k => ShellSettings.barWidgetConfiguredVisible(k)).length
            readonly property bool hot: root._dragZone === zone

            x: 0
            y: zone === "left" ? root._topPad
                : zone === "center" ? root._leftBottom : root._centerBottom
            width: root.width
            height: root._zoneHeaderH

            ShellText {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
                text: (_zoneHeader.zone === "left" ? "Left"
                    : _zoneHeader.zone === "center" ? "Center" : "Right")
                    + " · " + _zoneHeader.shown + " shown"
                color: _zoneHeader.hot
                    ? Theme.accentInk : Theme.menuTextQuiet
                font.pixelSize: Settings.fontMicro
                font.weight: Font.DemiBold
                ColorFade on color {}
            }

            MotionBehavior on y {
                gate: !_trayRevealAnim.running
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
            // the clock carries the status marks (screen sharing, Do Not Disturb, missed, Keep Awake), so they go with it
            readonly property string note: checked ? root._noteFor(key) : key === "clock" ? "Status marks hide too" : ""
            readonly property bool isTray: key === "tray"
            readonly property Item toggleControl: _toggleTarget
            function tabStops(): var {
                const stops = [_chevron, _dragGrip, _toggleTarget]
                const panel = _trayLoader.item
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
                gate: !_row.dragging && !_trayRevealAnim.running
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }

            Connections {
                target: root
                function onFlipsArmed() { _toggle.armFlipAnimation() }
            }

            TapHandler {
                enabled: _row.isTray
                onTapped: (point) => {
                    if (point.position.x < _toggleTarget.x)
                        root._setTrayOpen(!root._trayOpen)
                }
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
                visible: root.width >= 180
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: root.width >= 180 ? 18 : 0
                horizontalAlignment: Text.AlignHCenter
                text: _row.meta.glyph
                color: _row.checked
                    ? Theme.withAlpha(Theme.accentInk, 0.90)
                    : Theme.menuTextQuiet
                font.pixelSize: Settings.iconSize + 2
                ColorFade on color {}
            }

            ShellText {
                anchors.left: _glyph.right
                anchors.leftMargin: 10
                anchors.right: _note.left
                anchors.rightMargin: _note.text.length > 0 ? 8 : 0
                anchors.verticalCenter: parent.verticalCenter
                text: _row.meta.label
                elide: Text.ElideRight
                color: _row.checked ? Theme.text : Theme.menuTextDetail
                font.pixelSize: Settings.fontSize
                ColorFade on color {}
            }

            ShellText {
                id: _note
                anchors.right: _chevron.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                text: _row.note
                color: Theme.menuTextDetail
                font.pixelSize: Settings.fontCaption
            }

            Item {
                id: _chevron
                visible: _row.isTray
                anchors.right: _dragGrip.left
                width: _row.isTray ? 22 : 0
                height: parent.height

                Accessible.role: Accessible.Button
                Accessible.name: (root._trayOpen ? "Hide " : "Show ") + "tray apps"
                Accessible.focusable: visible && root._draggingKey.length === 0
                Accessible.onPressAction: if (Accessible.focusable) root._setTrayOpen(!root._trayOpen)
                KeyboardFocus {
                    interactive: control ? control.Accessible.focusable : false
                    onActivated: { if (control) control.Accessible.pressAction() }
                }
                Keys.onPressed: event => root._tabKey(event, _chevron)

                ShellText {
                    anchors.centerIn: parent
                    text: "󰅀"
                    rotation: root._trayOpen ? 180 : 0
                    transformOrigin: Item.Center
                    color: _chevHover.hovered ? Theme.text
                        : root._trayOpen ? Theme.menuTextDetail : Theme.menuTextQuiet
                    font.pixelSize: Settings.fontSize
                    Disclosure on rotation {}
                    ColorFade on color {}
                }

                HoverHandler { id: _chevHover; cursorShape: Qt.PointingHandCursor }
            }

            Loader {
                id: _trayLoader
                active: _row.isTray
                y: root._rowH
                width: parent.width
                height: root._trayExtra
                visible: root._trayExtra > 0.5
                enabled: root._trayOpen && root._draggingKey.length === 0
                clip: true
                opacity: root._trayReveal
                sourceComponent: _trayPanel
            }

            Item {
                id: _dragGrip
                // _toggleTarget keeps its geometry while hidden, so the grip holds one column on every row
                anchors.right: _toggleTarget.left
                anchors.rightMargin: 1
                width: Metrics.glyphSlotWidth
                height: parent.height

                // a screen reader names it a button, so pressing it does what its name says
                Accessible.role: Accessible.Button
                Accessible.name: "Move " + _row.meta.label
                Accessible.description: "Enter or Down moves it along the bar, Up back"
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
                    font.pixelSize: Settings.fontLabel
                    ColorFade on color {}
                }
            }

            Item {
                id: _toggleTarget
                visible: _row.hasToggle
                enabled: _row.hasToggle && root._draggingKey.length === 0
                anchors.right: parent.right
                // row inset 4 + 4 + the switch's 4 inside this 44 target = the 12 ToggleRow ends on
                anchors.rightMargin: 4
                width: 44
                height: parent.height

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
                    customNavigation: true
                    onNavigated: direction => root._focusToggleAfter(_row.key, direction)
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
                gate: !_trayRevealAnim.running
                NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
            }
        }
    }

    Component {
        id: _trayPanel

        Item {
            opacity: ShellSettings.trayWidget ? 1.0 : Theme.disabledOpacity
            MotionBehavior on opacity {NumberAnimation { duration: Motion.color } }

            ShellText {
                visible: root._trayIds.length === 0
                x: 38
                height: root._emptyH
                verticalAlignment: Text.AlignVCenter
                text: "No tray apps running"
                color: Theme.menuTextQuiet
                font.pixelSize: Settings.fontCaption
            }

            Column {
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
                            x: 38
                            anchors.verticalCenter: parent.verticalCenter
                            width: Settings.iconSize + 4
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
                                ? Theme.withAlpha(Theme.text, 0.86) : Theme.menuTextDetail
                            font.pixelSize: Settings.fontLabel
                            ColorFade on color {}
                        }

                        ShellText {
                            id: _subNote
                            anchors.right: _subToggleTarget.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: _sub.statusText
                            color: Theme.menuTextDetail
                            font.pixelSize: Settings.fontCaption
                        }

                        Item {
                            id: _subToggleTarget
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            width: 44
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

    Item {
        y: root._rowsBottom + root._footerGap
        width: parent.width
        height: root._footerH

        MotionBehavior on y {
            gate: !_trayRevealAnim.running
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }

        ShellText {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: _reset.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            // pointer words: the grip's arrow keys are in its accessible description and the usage guide
            text: "Drag to reorder · toggle to show or hide"
            elide: Text.ElideRight
            color: Theme.menuTextQuiet
            font.pixelSize: Settings.fontCaption
        }

        ConfirmButton {
            id: _reset
            anchors.right: parent.right
            // the right column every settings control ends on: card edge less 12
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            designHeight: 24
            glyph: "󰦛"
            label: "Reset"
            tint: Theme.warning
            shown: ShellSettings.barWidgetsModified
            onConfirmed: root._resetAll()
            Keys.onPressed: event => root._tabKey(event, _reset)
        }

        Hairline {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.top: parent.top
            color: Theme.menuDivider
        }
    }
}
