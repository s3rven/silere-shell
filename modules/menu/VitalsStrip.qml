pragma ComponentBehavior: Bound

import QtQuick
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
    Component.onCompleted: if (root.active) root._introRows()
    VitalReadings { id: _data; active: root.active }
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
        root.batteryShown ? _battery.barFit : Infinity)

    component Vital: Item {
        id: tile

        required property QtObject reading
        property string glyph: tile.reading.glyph
        property string label: tile.reading.label
        property string value: tile.reading.value
        property string sub: tile.reading.sub
        // size the row for a typical caption so live readings and process names cannot move the controls below it
        property string captionReserve: ""
        property real   progress: tile.reading.progress
        property int    status: tile.reading.status
        property real   pulse: tile.reading.pulse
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

    InlinePicker { id: _cpuAbove; mirror: _cpuPicker }
    Vital {
        id: _cpu
        reading: _data.cpu
        live: root.active
        openable: true
        expandable: true
        expanded: root.openFold === "cpu"
        foldName: "the busiest processes"
        onActivated: root.foldToggled("cpu")
        captionReserve: "100° · Web Browser"
        activity: !SysInfo.cpuReady ? 0 : SysInfo.cpuPct >= 0.7 ? 1 : SysInfo.cpuPct >= 0.3 ? 0.5 : 0
    }
    InlinePicker {
        id: _cpuPicker
        open: root.openFold === "cpu"
        content: Component { ProcessList { sortBy: "cpu"; active: root.active } }
    }

    InlinePicker { id: _memoryAbove; mirror: _memoryPicker }
    Vital {
        id: _memory
        reading: _data.memory
        live: root.active
        openable: true
        expandable: true
        expanded: root.openFold === "memory"
        foldName: "what uses the most memory"
        onActivated: root.foldToggled("memory")
        // room for swap only while it shows: reserved at rest, it put Memory alone on two lines
        captionReserve: SysInfo.swapActive ? "999G used · 9.9G swap" : "999G used"
    }
    InlinePicker {
        id: _memoryPicker
        open: root.openFold === "memory"
        content: Component { ProcessList { sortBy: "memory"; active: root.active } }
    }

    InlinePicker { id: _diskAbove; mirror: _diskPicker }
    Vital {
        id: _disk
        reading: _data.disk
        live: root.active
        openable: true
        expandable: true
        expanded: root.openFold === "disk"
        foldName: "mounted filesystems"
        onActivated: root.foldToggled("disk")
        captionReserve: "999G free"
    }
    InlinePicker {
        id: _diskPicker
        open: root.active && root.openFold === "disk"
        content: Component { VolumeList { onMonitorRequested: _data.openMonitor() } }
    }

    InlinePicker { id: _batteryAbove; mirror: _batteryPicker }
    // closing a tile's list hands the keyboard back to it, as Home's other lists do
    function restorePickerFocus(picker: Item): void {
        ({ cpu: _cpu, memory: _memory, disk: _disk, battery: _battery })[root.openFold]?.restoreFocusFrom(picker)
    }

    property bool batteryShown: _data.batteryShown
    // a battery with no reading to add still opens for its charge limit switch; a battery UPower lost does not
    readonly property bool batteryOpenable: batteryShown
        && (Battery.hasDetails || BatteryLimit.devices.length > 0 || Battery.peripherals.length > 0)

    Vital {
        id: _battery
        reading: _data.battery
        live: root.active
        visible: root.batteryShown
        openable: root.batteryOpenable
        expandable: root.batteryOpenable
        expanded: root.openFold === "battery"
        foldName: "battery details"
        onActivated: root.foldToggled("battery")
        captionReserve: "Full in 12h 59m"
    }

    InlinePicker {
        id: _batteryPicker
        open: root.openFold === "battery" && root.batteryOpenable
        content: Component { BatteryDetails {} }
    }
}
