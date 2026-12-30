pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "controls"

PageShell {
    id: root

    implicitHeight: _body.y + _body.height
    onPageShown: {
        if (Network.hasVpn) Network.refreshVpnAddress()
        Vpn.peek()
        CalendarEvents.requestToday()
    }
    onPageHidden: {
        _vpnRow.copied = false
        _picker = ""
    }

    // two columns where both have room for a whole row: the switches on the left never move, and what a row opens takes
    // the right one. In one column the list takes the rows' own place
    readonly property bool wide: width >= 600
    readonly property int gap: 12
    // on the 4 px grid, so the second column's outline stays crisp at 125%; the odd 4 px go to that one
    readonly property real _leftW: wide ? Metrics.snap4Down((width - gap) / 2) : width
    readonly property real _rightX: wide ? _leftW + gap : 0

    // the list that is out: a row's, a level's or a reading's, or none
    property string _picker: ""
    signal controlRequested(Item control, Item choices)
    // a light or display that stopped answering keeps its place, or its error has nowhere to show; one switched off has no row
    readonly property bool _displayShown: _brightnessAvailable || KeyboardBrightness.ready
        || KeyboardBrightness.lastError.length > 0
        || DisplayBrightness.controllableDisplays.length > 0
        || (ShellSettings.ddcBrightnessEnabled && DisplayBrightness.lastError.length > 0)
    readonly property bool _avShown: Audio.ready || root._displayShown
    // where the volume and brightness sliders end, for the menu window's "still in view" (MenuState.homeLevelsShown)
    readonly property real levelsBottom: _avShown ? _levels.y + _levels.height : 0
    // nothing to pick without a saved profile, so the row waits for one; a failed read leaves none, and the picker shows that error
    readonly property bool _vpnShown: _vpnRow.wanted
    readonly property bool _connShown: _wiredShown || _wifiAvailable || _btAvailable || _btServiceOff || _signInShown
        || _vpnShown
    // icon inset + glyph slot + gap, where every Home row's text and slider begin
    readonly property int _rowTextX: 14 + Metrics.glyphSlotWidth + 10
    property bool _wifiAvailable: Network.toolAvailable && Network.hasWifiDevice
    property bool _btAvailable: Bluetooth.available
    // the row stays and says why rather than going missing
    property bool _btServiceOff: Bluetooth.serviceOff
    property bool _wiredShown: _wiredRow.wanted
    readonly property bool _signInShown: _signInRow.wanted
    readonly property bool _brightnessAvailable: Brightness.controllable
    property WifiList _wifiList: null

    // asked the way the calendar asks, as Home opens; the 30-minute cache answers most
    readonly property bool _askWeather: ShellSettings.weatherEnabled && MenuState.homeActive
    on_AskWeatherChanged: if (root._askWeather) Weather.request(false)
    Component.onCompleted: if (root._askWeather) Weather.request(false)

    readonly property var _names: ({ volume: "Volume", brightness: "Brightness", wifi: "Wi-Fi", vpn: "VPN", bt: "Bluetooth",
        nightlight: "Night Light", dnd: "Do Not Disturb", awake: "Keep Awake", power: "Power Mode",
        cpu: "CPU", memory: "Memory", disk: "Disk", battery: "Battery" })
    readonly property var _lists: ({ volume: _volumeList, brightness: _brightnessList, wifi: _wifiPicker, vpn: _vpnPicker,
        bt: _btPicker, nightlight: _nightPicker, dnd: _dndPicker, awake: _awakePicker, power: _powerPicker,
        cpu: _cpuPicker, memory: _memoryPicker, disk: _diskPicker, battery: _batteryPicker })
    function _openerOf(which: string): Item {
        return ({ volume: _levels, brightness: _levels, wifi: _wifiRow, vpn: _vpnRow, bt: _btRow, nightlight: _nightRow,
            dnd: _dndRow, awake: _awakeRow, power: _powerRow })[which] ?? _vitals
    }

    function _togglePicker(which: string): void {
        if (_picker === which) {
            root._closePicker()
            return
        }
        // opened from the keyboard, the list takes the keys along; it can be a column away
        let keyed = false
        for (let it = root.Window.activeFocusItem; it && !keyed; it = it.parent) keyed = it === root._openerOf(which)
        _picker = which
        if (keyed) Qt.callLater(_detail.takeFocus)
        // a list past the edge of a tall Home scrolls in, and no further than it must
        root.controlRequested(_detail, null)
    }

    // a hidden row cannot take the keyboard back, so the rows show again before the list lets go of it
    property bool _returning: false
    function _closePicker(): bool {
        if (root._picker === "") return false
        root._returning = true
        root._openerOf(root._picker).restorePickerFocus(_detail)
        root._picker = ""
        root._returning = false
        return true
    }

    // one level at a time, as on Settings: an open dropdown (Bluetooth's Controller) folds before its list
    function dismissInline(): bool {
        if (root._picker === "wifi" && root._wifiList && root._wifiList.cancelPassword()) return true
        if (MenuState.settingsSelectOpen) {
            MenuState.closeSettingsSelect()
            return true
        }
        return root._closePicker()
    }

    // the reading whose row the list covers
    function _noteOf(which: string): string {
        switch (which) {
        case "cpu": return SysInfo.cpuReady ? Math.round(SysInfo.cpuPct * 100) + "%" : ""
        case "memory": return Math.round(SysInfo.memPct * 100) + "% · " + SysInfo.sizeText(SysInfo.memTotalKb - SysInfo.memAvailKb) + " used"
        case "disk": return Math.round(SysInfo.diskPct * 100) + "%"
        case "battery": return Battery.available ? Battery.label + " · " + _vitals.batteryDetail() : ""
        }
        return ""
    }

    Connections {
        target: Network
        enabled: root.active
        function onWifiEnabledChanged() {
            if (root._picker === "wifi" && !Network.wifiEnabled) root._closePicker()
        }
    }
    on_WifiAvailableChanged: if (root._picker === "wifi" && !root._wifiAvailable) root._closePicker()
    on_VpnShownChanged: if (root._picker === "vpn" && !root._vpnShown) root._closePicker()
    Connections {
        target: Bluetooth
        enabled: root.active
        function onEnabledChanged() {
            if (root._picker === "bt" && !Bluetooth.enabled) root._closePicker()
        }
        function onAvailableChanged() {
            if (root._picker === "bt" && !Bluetooth.available) root._closePicker()
        }
    }
    Connections {
        target: NightLight
        enabled: root.active
        function onEnabledChanged() {
            if (root._picker === "nightlight" && !NightLight.enabled) root._closePicker()
        }
        function onToolAvailableChanged() {
            if (root._picker === "nightlight" && !NightLight.toolAvailable) root._closePicker()
        }
    }
    Connections {
        target: PowerProfiles
        enabled: root.active
        function onAvailableChanged() {
            if (root._picker === "power" && !PowerProfiles.available) root._closePicker()
        }
    }
    Connections {
        target: Audio
        enabled: root.active
        function onReadyChanged() { if (root._picker === "volume" && !Audio.ready) root._closePicker() }
    }

    // rows out, then the list in, on one clock so either way can turn back midway
    property real _turn: root._picker.length > 0 ? 1 : 0
    MotionBehavior on _turn { NumberAnimation { duration: Motion.slow; easing.type: Easing.OutCubic } }
    readonly property real _restInk: Math.max(0, 1 - 2 * root._turn)
    readonly property bool _restLive: root._picker.length === 0 || root._returning
    // a list that fits over the system readings leaves them where they are; once one has needed the whole side it keeps
    // it, or a scan finding and losing a network moved the card
    readonly property real _shortRoom: _vitals.y - root.gap
    readonly property bool _overflows: !root.wide || _detail.wanted > root._shortRoom
    property bool _tall: true
    on_OverflowsChanged: if (root._overflows) root._tall = true
    function _measureList(): void { root._tall = root._overflows }
    property real _tallness: root._tall ? 1 : 0
    MotionBehavior on _tallness { gate: root._turn > 0.9; NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
    readonly property real _vitalsInk: 1 - (1 - root._restInk) * root._tallness

    HomeHeader {
        id: _header
        visible: !root.wide
        // inset like the cards' own text
        x: 4
        width: parent.width - 8
    }

    HomeLevels {
        id: _levels
        y: root.wide ? 0 : _header.height + root.gap
        visible: root._avShown
        wide: root.wide
        leftWidth: root._leftW
        rightX: root._rightX
        dividerIndent: root._rowTextX
        openFold: root._picker
        brightnessShown: root._brightnessAvailable
        onFoldToggled: which => root._togglePicker(which)
        onBrightnessOpenableChanged: if (!brightnessOpenable && root._picker === "brightness") root._closePicker()
    }

    Item {
        id: _body
        y: root._avShown ? _levels.y + _levels.height + root.gap : _levels.y
        width: parent.width
        // both columns end on one line, the shorter one's slack in the second's first card
        height: root.wide ? Math.max(_left.height, _today.minHeight + root.gap + _player.taken + _vitals.height)
            : _left.height + root.gap + _vitals.height

        Column {
            id: _left
            spacing: root.gap
            width: root._leftW
            enabled: root.wide || root._restLive
            opacity: root.wide ? 1 : root._restInk
            visible: enabled || opacity > 0.001
            transform: Translate { x: root.wide ? 0 : -root.gap * root._turn }

            SettingsCard {
                visible: root._connShown
                title: "Connect"
                dividerIndent: root._rowTextX

                EthernetRow {
                    id: _wiredRow
                    visible: root._wiredShown
                }
                WifiRow {
                    id: _wifiRow
                    opensBeside: true
                    visible: root._wifiAvailable
                    expanded: root._picker === "wifi"
                    onExpandToggled: root._togglePicker("wifi")
                    RowMark { row: _wifiRow; active: _wifiRow.expanded }
                }
                SignInRow {
                    id: _signInRow
                    visible: root._signInShown
                }
                VpnRow {
                    id: _vpnRow
                    opensBeside: true
                    visible: root._vpnShown
                    onExpandableChanged: if (!expandable && expanded) root._closePicker()
                    expanded: root._picker === "vpn"
                    onExpandToggled: root._togglePicker("vpn")
                    RowMark { row: _vpnRow; active: _vpnRow.expanded }
                }
                BluetoothRow {
                    id: _btRow
                    opensBeside: true
                    visible: root._btAvailable || root._btServiceOff
                    serviceOff: root._btServiceOff
                    expanded: root._picker === "bt"
                    onExpandToggled: root._togglePicker("bt")
                    RowMark { row: _btRow; active: _btRow.expanded }
                }
            }

            SettingsCard {
                title: "Modes"
                dividerIndent: root._rowTextX

                NightLightRow {
                    id: _nightRow
                    opensBeside: true
                    expanded: root._picker === "nightlight"
                    onExpandToggled: root._togglePicker("nightlight")
                    RowMark { row: _nightRow; active: _nightRow.expanded }
                }
                ControlRow {
                    id: _dndRow
                    opensBeside: true
                    active: Notifications.dnd
                    glyph: Notifications.silencingActive ? "󰂛" : "󰂚"
                    title: "Do Not Disturb"
                    status: Notifications.dndUntil > 0 ? Notifications.dndUntilText
                        : Notifications.effectiveDnd && !Notifications.dnd ? "Quiet hours until " + DateTime.hourText(ShellSettings.dndTo)
                        : Notifications.quietHoursPaused && Notifications.inQuietHours && !Notifications.dnd ? "Quiet hours paused"
                        : Notifications.fullscreenSilenced ? "Fullscreen"
                        : Notifications.callSilenced ? "In a call"
                        : Notifications.presentationMode ? "Presentation Mode"
                        : Notifications.screenShareSilenced ? "Sharing screen"
                        : ""
                    showSwitch: true
                    expandable: true
                    expanded: root._picker === "dnd"
                    badgeCount: Notifications.missedShown
                    onActivated: Notifications.toggleDnd()
                    onExpandToggled: root._togglePicker("dnd")
                    onBadgeActivated: MenuState.showTab(MenuState.recentTab)
                    RowMark { row: _dndRow; active: _dndRow.expanded }
                }
                ControlRow {
                    id: _awakeRow
                    opensBeside: true
                    active: Idle.keepAwake
                    glyph: Idle.keepAwake || Notifications.presentationMode ? "󰅶" : "󰛊"
                    title: "Keep Awake"
                    status: Idle.keepAwake ? Idle.keepAwakeUntilText
                        : Notifications.presentationMode ? "Presentation Mode" : AwakeApps.text
                    showSwitch: true
                    expandable: true
                    expanded: root._picker === "awake"
                    onActivated: Idle.toggleKeepAwake()
                    onExpandToggled: root._togglePicker("awake")
                    RowMark { row: _awakeRow; active: _awakeRow.expanded }
                }
                ControlRow {
                    id: _powerRow
                    opensBeside: true
                    visible: PowerProfiles.available
                    available: PowerProfiles.profile !== "" && !PowerProfiles.changing
                    active: PowerProfiles.profile !== "" && PowerProfiles.profile !== "balanced"
                    glyph: PowerProfiles.glyph
                    title: "Power Mode"
                    // the mode reads as a subtitle, as Bluetooth's device does: a value is wider than
                    // a switch and pushed this chevron out of the column the rows above share
                    status: PowerProfiles.controlLabel + (PowerProfiles.lastError.length > 0
                          ? " · " + PowerProfiles.lastError
                          : !PowerProfiles.changing && PowerProfiles.degraded ? " · Throttled" : "")
                    reserveSwitchSlot: true
                    accentColor: PowerProfiles.lastError.length > 0 || PowerProfiles.degraded
                        ? Theme.error : Theme.accent
                    statusColor: PowerProfiles.lastError.length > 0 ? Theme.error
                        : PowerProfiles.degraded ? Theme.warning : "transparent"
                    expandable: PowerProfiles.choices.length > 1
                    expanded: root._picker === "power"
                    onActivated: root._togglePicker("power")
                    onExpandToggled: root._togglePicker("power")
                    RowMark { row: _powerRow; active: _powerRow.expanded }
                }
            }

            SettingsCard {
                visible: root.wide && _capture.tiles.length > 0

                CaptureStrip {
                    id: _capture
                    x: 4
                    width: parent.width - 8
                    live: root.active && root.wide
                    onLeaving: MenuState.close()
                }
            }
        }

        Item {
            id: _rest
            x: root._rightX
            y: root.wide ? 0 : _left.height + root.gap
            width: parent.width - x
            height: parent.height - y

            Item {
                id: _above
                width: parent.width
                height: parent.height
                enabled: root._restLive
                opacity: root._restInk
                visible: enabled || opacity > 0.001
                transform: Translate { x: -root.gap * root._turn }

                HomeToday {
                    id: _today
                    readonly property real _free: _left.height - _vitals.height - root.gap - Metrics.rowHeightFor(160)
                    visible: root.wide
                    height: _vitals.y - _player.taken - root.gap
                    roomy: _free >= 0
                    roomyBeside: _free >= playerRoom
                    playerRoom: _player.implicitHeight + root.gap
                    squeeze: _player.come
                }
                // the day makes room, and the card opens and fades in within it; the other way round as it goes
                HomePlayer {
                    id: _player
                    property real come: Media.available ? 1 : 0
                    MotionBehavior on come { gate: root.active; NumberAnimation { duration: Motion.medium; easing.type: Easing.InOutCubic } }
                    readonly property real taken: _player.come * (implicitHeight + root.gap)
                    height: Math.max(0, _player.taken - root.gap)
                    visible: root.wide && _player.come > 0
                    opacity: Math.max(0, 2 * _player.come - 1)
                    y: _vitals.y - root.gap - height
                    live: root.active
                }
            }
            Item {
                width: parent.width
                height: parent.height
                enabled: root._restLive || root.wide && !root._tall
                opacity: root._vitalsInk
                visible: enabled || opacity > 0.001
                transform: Translate { x: -root.gap * root._turn * root._tallness }

                VitalsStrip {
                    id: _vitals
                    y: parent.height - height
                    title: "System"
                    summary: root.wide && SysInfo.uptimeSecs > 0 ? "up " + SysInfo.uptimeLabel : ""
                    active: root.active
                    dividerIndent: root._rowTextX
                    unfolds: false
                    openFold: root._openerOf(root._picker) === _vitals ? root._picker : ""
                    onFoldToggled: which => root._togglePicker(which)
                    // a UPower restart takes the row away: its details close with it, or Escape had nothing left to shut
                    onBatteryOpenableChanged: if (!batteryOpenable && root._picker === "battery") root._closePicker()
                }
            }
        }

        HomeDetail {
            id: _detail
            x: root._rightX
            width: parent.width - x
            height: root._shortRoom + (parent.height - root._shortRoom) * root._tallness
            onShownChanged: Qt.callLater(root._measureList)
            opacity: Math.max(0, 2 * root._turn - 1)
            transform: Translate { x: root.gap * (1 - root._turn) }
            which: root._picker
            heading: root._names[shown] ?? ""
            note: root._noteOf(shown)
            content: root._lists[shown] ?? null
            onBack: root._closePicker()
        }
    }

    Component {
        id: _volumeList
        VolumeRow {
            panelOpen: MenuState.homeActive
            open: true
            foldable: false
            sliderShown: false
        }
    }
    Component {
        id: _brightnessList
        Column {
            width: parent ? parent.width : 0

            Repeater {
                // a choice only among several
                model: Brightness.devices.length > 1 ? Brightness.deviceChoices : []
                InlineOptionRow {
                    required property var modelData
                    glyph: modelData.value === "" ? "󰘸" : "󰃟"
                    label: modelData.label
                    selected: modelData.value === Brightness.deviceChoice
                    accessiblePrefix: "Brightness display"
                    onTriggered: ShellSettings.brightnessDevice = modelData.value
                }
            }
            LightRows { displays: _levels.displaysBeside }
        }
    }
    Component {
        id: _wifiPicker
        WifiList {
            Component.onCompleted: root._wifiList = this
            open: root._picker === "wifi"
            tallest: Infinity
        }
    }
    Component { id: _vpnPicker; VpnList { open: root._picker === "vpn" } }
    Component { id: _btPicker; BluetoothList { open: root._picker === "bt"; tallest: Infinity } }
    Component {
        id: _nightPicker
        NightLightOptions {
            SunArc {
                // not the picker's own state: the arc stays drawn while its picker leaves
                shown: MenuState.open
            }
        }
    }
    Component {
        id: _dndPicker
        Column {
            width: parent ? parent.width : 0

            // as Quick actions has it: popups through for the rest of tonight's quiet hours, or back
            InlineOptionRow {
                visible: Notifications.inQuietHours && !Notifications.dnd
                glyph: Notifications.quietHoursPaused ? "󰂠" : "󰂞"
                label: Notifications.quietHoursPaused ? "Resume quiet hours" : "Pause quiet hours"
                accessiblePrefix: "Do Not Disturb"
                onTriggered: {
                    Notifications.toggleQuietHoursPause()
                    root._closePicker()
                }
            }
            InlineOptionRow {
                glyph: "󰔛"
                label: "For 1 hour"
                accessiblePrefix: "Do Not Disturb"
                onTriggered: {
                    Notifications.setDnd(true, Notifications.dndEndFor(Date.now(), 60))
                    root._closePicker()
                }
            }
            InlineOptionRow {
                glyph: "󰖔"
                label: "Until " + DateTime.hourText(ShellSettings.dndTo)
                accessiblePrefix: "Do Not Disturb"
                onTriggered: {
                    Notifications.setDnd(true,
                        Notifications.dndEndAtHour(Date.now(), ShellSettings.dndTo))
                    root._closePicker()
                }
            }
            ToggleRow {
                glyph: "󰐨"
                label: "Presentation Mode"
                description: "Hides popups, keeps the screen awake"
                checked: Notifications.presentationMode
                onToggled: nextChecked => Notifications.presentationMode = nextChecked
            }
        }
    }
    Component {
        id: _awakePicker
        Column {
            width: parent ? parent.width : 0

            Repeater {
                model: [1, 2]

                InlineOptionRow {
                    required property int modelData
                    glyph: "󰔛"
                    label: "For " + modelData + (modelData === 1 ? " hour" : " hours")
                    accessiblePrefix: "Keep Awake"
                    onTriggered: {
                        Idle.keepAwakeFor(Date.now(), modelData * 60)
                        root._closePicker()
                    }
                }
            }
        }
    }
    Component {
        id: _powerPicker
        Column {
            width: parent ? parent.width : 0

            Repeater {
                model: PowerProfiles.choices

                InlineOptionRow {
                    required property var modelData
                    glyph: modelData.glyph
                    label: modelData.label
                    accessiblePrefix: "Power Mode"
                    selected: PowerProfiles.profile === modelData.name
                    interactive: !PowerProfiles.changing
                    onTriggered: PowerProfiles.setProfile(modelData.name)
                }
            }
            ToggleRow {
                visible: Battery.available
                glyph: "󰚥"
                label: "Remember per power source"
                checked: ShellSettings.powerProfileRemember
                onToggled: nextChecked => ShellSettings.powerProfileRemember = nextChecked
            }
        }
    }
    Component { id: _cpuPicker; ProcessList { sortBy: "cpu"; active: root._picker === "cpu" } }
    Component { id: _memoryPicker; ProcessList { sortBy: "memory"; active: root._picker === "memory" } }
    Component { id: _diskPicker; VolumeList { onMonitorRequested: _vitals.openMonitor() } }
    Component { id: _batteryPicker; BatteryDetails {} }
}
