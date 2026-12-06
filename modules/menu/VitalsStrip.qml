pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../config"
import "../../services"
import "../common"
import "controls"

// static rows + in-place bindings: no Repeater model or Canvas that would rebuild every 60fps alert poll
SettingsCard {
    id: root

    property bool active: true
    // the tile whose fold is open, chosen by the page that holds the strip
    property string openFold: ""
    signal foldToggled(string which)
    readonly property bool _motionAllowed: root.active
        && Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)
    on_MotionAllowedChanged: if (!root._motionAllowed) {
        for (const row of [_cpu, _memory, _disk, _battery]) row.settleIntro()
    }
    // only as the menu opens: any running animation redraws the whole window at the display rate, so a replay on every tab switch doubled what the switch cost
    Component.onCompleted: {
        if (root.active) root._introRows()
        SysInfo.requestTopProcess(root, root.active)
        SysInfo.requestReadings(root, root.active)
    }
    onActiveChanged: {
        SysInfo.requestTopProcess(root, root.active)
        SysInfo.requestReadings(root, root.active)
    }
    Component.onDestruction: {
        SysInfo.requestTopProcess(root, false)
        SysInfo.requestReadings(root, false)
    }
    Connections {
        target: MenuState
        function onOpenChanged() {
            if (MenuState.open && MenuState.activeTab === MenuState.homeTab) root._introRows()
        }
    }
    function _introRows(): void {
        // the page is still faded out when it turns active, so effective visibility cannot pick the rows
        const rows = root.batteryShown ? [_cpu, _memory, _disk, _battery] : [_cpu, _memory, _disk]
        for (let i = 0; i < rows.length; i++) rows[i].intro(Motion.ms(40 + 35 * i))
    }
    readonly property int _rowH: Metrics.rowHeightFor(40)
    readonly property int _chevronSlot: 20
    // one width for every bar, the narrowest any caption allows: a bar sized to its own row drew 50% shorter
    // on Battery than on CPU, and the column could not be read as one scale
    readonly property real _barW: Math.min(_cpu.barFit, _memory.barFit, _disk.barFit,
        _battery.visible ? _battery.barFit : Infinity)

    function sizeText(kb: real): string { return SysInfo.sizeText(kb) }

    function batteryDetail(): string {
        const status = Battery.statusLabel
        return Battery.estimateLabel || status.charAt(0).toUpperCase() + status.slice(1)
    }

    component Vital: Item {
        id: tile

        property string glyph: ""
        property string label: ""
        property string value: ""
        property string sub: ""
        // size the row for a typical caption so live readings and process names cannot move the controls below it
        property string captionReserve: ""
        property real   progress: 0
        property int    status: 0
        property real   pulse: 0
        // 0, 0.5 or 1: the wave rests calm and stirs with load; coarse steps, as each change eases the whole path
        property real   activity: 0
        property bool   live: true
        // a reading that has a fuller view opens the system monitor, or folds it open under the tile
        property bool   openable: false
        property bool   expandable: false
        property bool   expanded: false
        property string actionDescription: tile.expandable ? (tile.expanded ? "Hides " : "Shows ") + tile.foldName
            : "Opens the system monitor"
        property string foldName: "details"
        // the card hands its first and last row its corners, and skips a row that cannot take both
        property real   topRadius: 0
        property real   bottomRadius: 0
        signal activated()

        readonly property color tint: status === 2 ? Theme.error
                                    : status === 1 ? Theme.warning
                                    : Theme.menuTextMuted
        // each status's resting ink, faded as the status changes; an alert's pulse lifts the glyph and value from it toward
        // the tint and back. Switched on pulse > 0 instead, both flashed their rest colour at the floor of every swing
        property color _glyphInk: tile.status > 0 ? Theme.mix(Theme.subtext, tile.tint, 0.55)
            : Theme.withAlpha(Theme.subtext, 0.85)
        ColorFade on _glyphInk {}
        property color _valueInk: tile.status > 0 ? Theme.mix(Theme.text, tile.tint, 0.45)
            : Theme.withAlpha(Theme.text, 0.92)
        ColorFade on _valueInk {}
        property color _detailInk: tile.status > 0 ? Theme.mix(Theme.menuTextDetail, tile.tint, 0.5)
            : Theme.menuTextDetail
        ColorFade on _detailInk {}
        // alpha included: Theme.mix returns an opaque colour, and the resting inks are translucent
        function _toward(base: color, amount: real): color {
            if (amount <= 0) return base
            return Qt.rgba(base.r + (tile.tint.r - base.r) * amount, base.g + (tile.tint.g - base.g) * amount,
                base.b + (tile.tint.b - base.b) * amount, base.a + (tile.tint.a - base.a) * amount)
        }
        readonly property bool _canOpen: root.active && tile.enabled && tile.visible && tile.openable

        TextMetrics {
            id: _labelMetrics
            font.family: Settings.font
            font.pixelSize: Settings.fontSize
            font.weight: Font.DemiBold
            text: tile.label
        }
        TextMetrics {
            id: _detailMetrics
            font.family: Settings.font
            font.pixelSize: Settings.fontCaption
            font.weight: Font.Medium
            text: tile.captionReserve
        }

        width: parent ? parent.width : 0
        height: _textCol.inline ? root._rowH : Metrics.rowHeightFor(48)
        implicitHeight: height
        Accessible.role: tile.openable ? Accessible.Button : Accessible.StaticText
        Accessible.name: tile.label + " " + tile.value
        Accessible.description: tile.openable && tile.sub.length > 0
            ? tile.sub + ". " + tile.actionDescription
            : tile.openable ? tile.actionDescription : tile.sub
        Accessible.focusable: tile._canOpen
        Accessible.onPressAction: if (tile._canOpen) tile.activated()
        KeyboardFocus { id: _tileFocus; interactive: tile._canOpen; onActivated: tile.activated() }
        function restoreFocusFrom(container: Item): bool { return _tileFocus.restoreFrom(container) }

        RowHoverBg {
            anchors.fill: parent
            topRadius: tile.topRadius
            bottomRadius: tile.bottomRadius
            active: tile.openable && _tileHover.hovered
            pressed: tile.openable && _tileTap.pressed
        }
        HoverHandler {
            id: _tileHover
            enabled: tile._canOpen
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            id: _tileTap
            enabled: tile._canOpen
            onTapped: tile.activated()
        }

        // the bar grows in from empty each time the page shows; a one-shot, never a loop
        property real _grow: 1
        function settleIntro(): void {
            _introRun.stop()
            tile._grow = 1
        }
        function intro(delay: int): void {
            _introRun.stop()
            if (!Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) {
                tile._grow = 1
                return
            }
            tile._grow = 0
            _introDelay.duration = delay
            _introRun.restart()
        }
        SequentialAnimation {
            id: _introRun
            PauseAnimation { id: _introDelay; duration: Motion.ms(0) }
            NumberAnimation {
                target: tile; property: "_grow"; to: 1
                duration: Motion.ms(420)
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
            }
        }

        // whole percent like the readout: every poll's fraction ran the glide, and a running glide redraws every window
        readonly property real _p: Math.round(Math.max(0, Math.min(1, progress)) * 100) / 100
        property real _disp: _p
        MotionBehavior on _disp {
            id: _glide
            // a step under five points moves the bar a pixel or two; snap it rather than redraw every window
            gate: tile.live && Math.abs(_glide.targetValue - tile._disp) >= 0.05
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }

        Item {
            id: _iconSlot
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: Metrics.glyphSlotWidth; height: 18

            ShellText {
                anchors.centerIn: parent
                text: tile.glyph
                // peaks at the same 0.74 of the tint as before
                color: tile._toward(tile._glyphInk, tile.pulse * 0.42)
                font.pixelSize: Settings.iconSize + 2
            }
        }

        // the detail follows its label on one line, and drops under it only where large text leaves no room
        Item {
            id: _textCol
            anchors.left: _iconSlot.right
            anchors.leftMargin: 10
            anchors.right: _bar.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool inline: Math.ceil(_labelMetrics.advanceWidth) + 8
                + Math.ceil(_detailMetrics.advanceWidth) <= width
            height: inline || _detailText.width <= 12 ? _labelText.height
                : _labelText.height + 1 + _detailText.height

            ShellText {
                id: _labelText
                width: Math.min(implicitWidth, parent.width)
                text: tile.label
                color: Theme.withAlpha(Theme.text, 0.85)
                font.pixelSize: Settings.fontSize
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            ShellText {
                id: _detailText
                visible: tile.sub.length > 0 && width > 12
                x: _textCol.inline ? _labelText.width + 8 : 0
                y: _textCol.inline ? _labelText.baselineOffset - baselineOffset : _labelText.height + 1
                width: Math.max(0, parent.width - x)
                text: tile.sub
                color: tile._detailInk
                font.pixelSize: Settings.fontCaption
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        // give the reading's caption room before sizing its progress bar. Rounding up the text and down the bar avoids fractional elision
        // 40 at the narrowest, where the chevron's slot would otherwise cut Battery's longest caption
        readonly property real barFit: Metrics.snap4Down(Math.max(40, Math.min(136, tile.width * 0.38,
            _val.x - 64 - Math.max(96, Math.ceil(_labelMetrics.advanceWidth + 8
                + _detailMetrics.advanceWidth) + 1))))

        WaveLine {
            id: _bar
            anchors.right: _val.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: root._barW
            height: implicitHeight
            value: tile._disp
            reveal: tile._grow
            thickness: 3
            amplitude: tile.status > 0 ? 2 : 0.9 + tile.activity * 1.1
            wavelength: tile.status > 0 ? 12 : 16
            trackColor: Theme.menuTrack
            color: tile.status > 0 ? Theme.withAlpha(tile.tint, 0.85) : Theme.withAlpha(Theme.accent, 0.55)
            ColorFade on color {}
        }

        // reserved at "100%" so 99 -> 100 never shifts the bar; measured as text, not TextMetrics,
        // since distance-field glyphs lay out a fraction wider than their advance
        ShellText { id: _valReserve; visible: false; text: "100%"; font: _val.font }
        // a chevron where a fold opens, as on Home's other rows; every tile keeps its slot so the values line up
        ShellText {
            id: _chevron
            visible: tile.expandable
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: root._chevronSlot
            horizontalAlignment: Text.AlignHCenter
            text: "󰅀"
            color: _tileHover.hovered ? Theme.text : tile.expanded ? Theme.menuTextDetail : Theme.menuTextQuiet
            font.pixelSize: Settings.fontSize
            rotation: tile.expanded ? 180 : 0
            MotionBehavior on rotation {NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
            ColorFade on color {}
        }
        ShellText {
            id: _val
            anchors.right: parent.right
            anchors.rightMargin: 12 + root._chevronSlot
            anchors.verticalCenter: parent.verticalCenter
            width: Math.ceil(_valReserve.implicitWidth)
            horizontalAlignment: Text.AlignRight
            text: tile.value
            color: tile._toward(tile._valueInk, tile.pulse * 0.2)
            font.pixelSize: Settings.fontSize
            font.weight: Font.DemiBold
        }
    }

    function openMonitor(): void {
        if (Settings.systemMonitorCommand.length === 0) return
        SystemAlerts.runOrNotify(Settings.systemMonitorCommand, "System monitor failed to start")
        MenuState.close()
        ControlPopupState.close()
    }

    InlinePicker { id: _cpuAbove; mirror: _cpuPicker }
    Vital {
        id: _cpu
        live: root.active
        openable: true
        expandable: true
        expanded: root.openFold === "cpu"
        foldName: "the busiest processes"
        onActivated: root.foldToggled("cpu")
        // the bar's CPU glyph; the temperature it alerts on rides in the caption and tint
        glyph: "󰍛"
        label: "CPU"
        captionReserve: "100° · Web Browser"
        value: SysInfo.cpuReady ? Math.round(SysInfo.cpuPct * 100) + "%" : "—"
        sub: {
            const temp = CpuTemp.available ? Math.round(CpuTemp.reading) + "°" : ""
            const busiest = SysInfo.topShown ? SysInfo.topName : ""
            return temp.length > 0 && busiest.length > 0 ? temp + " · " + busiest : temp + busiest
        }
        progress: SysInfo.cpuReady ? SysInfo.cpuPct : 0
        activity: !SysInfo.cpuReady ? 0 : SysInfo.cpuPct >= 0.7 ? 1 : SysInfo.cpuPct >= 0.3 ? 0.5 : 0
        status: CpuTemp.critical ? 2 : (CpuTemp.hot || (SysInfo.cpuReady && SysInfo.cpuHigh) ? 1 : 0)
        pulse: CpuTemp.alertPulse
    }
    InlinePicker {
        id: _cpuPicker
        open: root.openFold === "cpu"
        content: Component { ProcessList { sortBy: "cpu"; active: root.active } }
    }

    InlinePicker { id: _memoryAbove; mirror: _memoryPicker }
    Vital {
        id: _memory
        live: root.active
        openable: true
        expandable: true
        expanded: root.openFold === "memory"
        foldName: "what uses the most memory"
        onActivated: root.foldToggled("memory")
        glyph: "󰘚"
        label: "Memory"
        // room for swap only while it shows: reserved at rest, it put Memory alone on two lines
        captionReserve: SysInfo.swapActive ? "999G used · 9.9G swap" : "999G used"
        value: SysInfo.memTotalKb > 0 ? Math.round(SysInfo.memPct * 100) + "%" : "—"
        // swap only joins the line while memory is actually stalling work, so a healthy machine stays quiet
        sub: SysInfo.memTotalKb > 0
            ? root.sizeText(SysInfo.memTotalKb - SysInfo.memAvailKb) + " used"
                + (SysInfo.swapActive ? " · " + root.sizeText(SysInfo.swapUsedKb) + " swap" : "")
            : ""
        progress: SysInfo.memPct
        status: SysInfo.memLevel
    }
    InlinePicker {
        id: _memoryPicker
        open: root.openFold === "memory"
        content: Component { ProcessList { sortBy: "memory"; active: root.active } }
    }

    InlinePicker { id: _diskAbove; mirror: _diskPicker }
    Vital {
        id: _disk
        live: root.active
        openable: true
        expandable: true
        expanded: root.openFold === "disk"
        foldName: "mounted filesystems"
        onActivated: root.foldToggled("disk")
        glyph: "󰋊"
        label: "Disk"
        captionReserve: "999G free"
        value: SysInfo.diskTotalKb > 0 ? Math.round(SysInfo.diskPct * 100) + "%" : "—"
        // a full disk is when the caption matters most, so it says so rather than going blank
        sub: SysInfo.diskTotalKb <= 0 ? "" : (SysInfo.diskAvailKb > 0 ? root.sizeText(SysInfo.diskAvailKb) + " free" : "Full")
            + (SysInfo.diskMount !== "/" ? " · " + SysInfo.diskMount : "")
        progress: SysInfo.diskPct
        status: SysInfo.diskLevel
    }
    InlinePicker {
        id: _diskPicker
        open: root.active && root.openFold === "disk"
        content: Component {
            Column {
                id: _storage
                property var filesystems: []

                BoundedProcess {
                    id: _volumes
                    command: ["df", "-Pk", "-l", "-x", "tmpfs", "-x", "devtmpfs", "-x", "squashfs", "-x", "efivarfs", "-x", "ramfs"]
                    environment: ({ "LC_ALL": "C" })
                    timeoutMs: 5000
                    stdout: StdioCollector { id: _volumeOut }
                    onExited: code => {
                        if (_volumes.completedSuccessfully(code)) _storage.filesystems = SystemAlerts.dfRows(_volumeOut.text, 1)
                    }
                }
                Component.onCompleted: _volumes.running = true

                HintText {
                    visible: _storage.filesystems.length === 0
                    text: _volumes.running ? "Reading mounted filesystems…" : "Storage details unavailable"
                }
                Repeater {
                    model: _storage.filesystems
                    ControlRow {
                        required property var modelData
                        glyph: "󰋊"
                        title: SafeText.singleLineText(modelData.mount, 160)
                        status: modelData.avail > 0 ? root.sizeText(modelData.avail) + " free of " + root.sizeText(modelData.total)
                            : "Full · " + root.sizeText(modelData.total) + " total"
                        valueText: Math.round(100 * modelData.used / Math.max(1, modelData.used + modelData.avail)) + "%"
                        passive: true
                    }
                }
                ControlRow {
                    visible: Settings.systemMonitorCommand.length > 0
                    glyph: "󰄪"
                    title: "Open system monitor"
                    onActivated: root.openMonitor()
                }
            }
        }
    }

    InlinePicker { id: _batteryAbove; mirror: _batteryPicker }
    // closing a fold hands the keyboard back to the tile that opened it, as Home's other lists do
    function restoreFoldFocus(which: string): void {
        const parts = which === "cpu" ? [_cpu, _cpuAbove, _cpuPicker]
            : which === "memory" ? [_memory, _memoryAbove, _memoryPicker]
            : which === "disk" ? [_disk, _diskAbove, _diskPicker] : [_battery, _batteryAbove, _batteryPicker]
        parts[0].restoreFocusFrom(Metrics.barAtBottom ? parts[1] : parts[2])
    }

    // a desktop has no battery, but a mouse or keyboard on its own receiver does: the tile shows the lowest of those,
    // and its fold lists them all, where the bar shows one only once it runs low
    readonly property var _device: Battery.available ? null : Battery.lowPeripheralOf(Battery.peripherals, 100)
    property bool batteryShown: Battery.available || root._device !== null
    // a battery with no reading to add still opens for its charge limit switch; a battery UPower lost does not
    readonly property bool batteryOpenable: batteryShown
        && (Battery.hasDetails || BatteryLimit.devices.length > 0 || Battery.peripherals.length > 0)

    Vital {
        id: _battery
        live: root.active
        visible: root.batteryShown
        openable: root.batteryOpenable
        expandable: root.batteryOpenable
        expanded: root.openFold === "battery"
        foldName: "battery details"
        onActivated: root.foldToggled("battery")
        glyph: root._device ? root._device.glyph : Battery.icon
        label: root._device ? "Devices" : "Battery"
        captionReserve: "Full in 12h 59m"
        value: Battery.available ? Battery.label : root._device ? root._device.pct + "%" : "—"
        sub: root._device ? root._device.name : root.batteryDetail()
        progress: Battery.available ? Math.min(Battery.pct / 100, 1.0) : root._device ? root._device.pct / 100 : 0
        status: root._device ? (root._device.pct <= SystemAlerts.btLowPct ? 1 : 0)
            : Battery.critical ? 2 : (Battery.low ? 1 : 0)
        pulse: Battery.alertPulse
    }

    InlinePicker {
        id: _batteryPicker
        open: root.openFold === "battery" && root.batteryOpenable
        content: Component { BatteryDetails {} }
    }
}
