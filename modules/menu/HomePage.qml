pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "controls"

PageShell {
    id: root

    implicitHeight: root._foot + _player.taken
    onPageShown: {
        if (Network.hasVpn) Network.refreshVpnAddress()
        Vpn.peek()
        CalendarEvents.requestToday()
    }
    onPageHidden: {
        _vpnRow.copied = false
        _picker = ""
    }

    // two columns where both have room for a whole row: each a level, its share of the switches and a strip, and a list
    // takes the other one than its opener's. In one column a list takes the switches' own place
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
    // where the volume and brightness sliders end, for the menu window's "still in view" (MenuState.homeLevelsShown); a
    // list in the other column covers one of them
    readonly property real levelsBottom: root.wide && root._picker.length > 0 ? 0
        : _display.wanted ? _display.y + _display.height : _volume.wanted ? _volume.y + _volume.height : 0
    // nothing to pick without a saved profile, so the row waits for one; a failed read leaves none, and the picker shows that error
    readonly property bool _vpnShown: _vpnRow.wanted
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
    // where each list's opener stands
    function _placeOf(which: string): Side {
        return ({ volume: _volume, brightness: _display, wifi: _wifi, vpn: _vpn, bt: _bt, nightlight: _night, dnd: _dnd,
            awake: _awake, power: _power })[which] ?? _readings
    }
    function _openerOf(which: string): Item { return root._placeOf(which).opener }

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
        case "battery": return Battery.available ? Battery.label + " · " + _vitals.readings.batteryDetail() : ""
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
    // a list that fits over the level and the switches leaves the strip under them where it is; once one has needed the
    // whole column it keeps it, or a scan finding and losing a network moved the card
    readonly property real _shortRoom: root._foot - _readings.height - root.gap - _detail.y
    readonly property bool _overflows: _detail.wanted > root._shortRoom
    property bool _tall: true
    on_OverflowsChanged: if (root._overflows) root._tall = true
    function _measureList(): void { root._tall = root._overflows }
    property real _tallness: root._tall ? 1 : 0
    MotionBehavior on _tallness { gate: root._turn > 0.9; NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }

    readonly property real _top: _header.height + root.gap
    // the switches go down the first column and on into the second, split where the two end closest to one line
    readonly property var _slots: [_wired, _wifi, _signIn, _vpn, _bt, _power, _night, _dnd, _awake].filter(slot => slot.wanted)
    readonly property var _plan: {
        // in large type a row of two lines outgrows its neighbours by a step: they follow it, so the columns stay in line
        const own = root._slots.map(slot => slot.row ? slot.row.naturalHeight : 0)
        const most = Math.max(0, ...own)
        const tall = own.map(h => h + 8 >= most ? most : h)
        const sum = (from, to) => tall.slice(from, to).reduce((all, h) => all + h, 0)
        const room = side => side.wanted ? side.height + root.gap : 0
        const left = root.wide ? room(_volume) + room(_capture) : 0
        const right = root.wide ? room(_display) + room(_readings) : 0
        let split = tall.length
        if (root.wide) for (let i = 0, best = Infinity; i <= tall.length; i++) {
            const apart = Math.abs(left + sum(0, i) - right - sum(i, tall.length))
            if (apart < best) { best = apart; split = i }
        }
        const height = Math.max(left + sum(0, split), right + sum(split, tall.length))
        return { split: split, height: height, tall: tall,
            leftCard: root.wide ? height - left : height, rightCard: height - right,
            leftSpare: height - left - sum(0, split), rightSpare: height - right - sum(split, tall.length) }
    }
    // what one column has over goes to its rows, so both cards are full
    function _extraFor(at: int): real {
        const right = at >= root._plan.split
        const count = right ? root._plan.tall.length - root._plan.split : root._plan.split
        const steps = Math.round((right ? root._plan.rightSpare : root._plan.leftSpare) / 4)
        return !root.wide || count <= 0 ? 0 : 4 * (Math.floor(steps / count) + ((right ? at - root._plan.split : at) < steps % count ? 1 : 0))
    }
    readonly property real _levelRowH: Metrics.rowHeightFor(56)
    readonly property real _switchTop: root.wide ? root._top + (_volume.wanted ? _volume.height + root.gap : 0)
        : (_display.wanted ? _display.y + _display.height : _volume.wanted ? _volume.y + _volume.height : root._top - root.gap) + root.gap
    readonly property real _switchTopRight: root._top + (_display.wanted ? _display.height + root.gap : 0)
    readonly property real _foot: root.wide ? root._top + root._plan.height
        : root._switchTop + root._plan.height + root.gap + _readings.height
    // a list opens in the other column than its opener's
    readonly property bool _listRight: !root._placeOf(_detail.shown).second

    // something in one of the two columns: it gives way while a list takes its place
    component Side: Item {
        id: _side
        property bool wanted: true
        // stands in the second column
        property bool second: false
        property bool yields: true
        // the strip at a column's foot gives way to a tall list alone
        property bool strip: false
        readonly property real _away: !_side.yields || root.wide && _side.second !== root._listRight ? 0
            : _side.strip ? root._tallness : 1
        // what opens a list from here, and takes the keyboard back
        property Item opener: _side.children[0] ?? null
        x: _side.second ? root._rightX : 0
        width: _side.second ? root.width - x : root._leftW
        height: _side.children[0]?.height ?? 0
        enabled: root._restLive || _side._away < 1
        opacity: 1 - (1 - root._restInk) * _side._away
        visible: _side.wanted && (_side.enabled || _side.opacity > 0.001)
        transform: Translate { x: (_side.second ? -1 : 1) * root.gap * root._turn * _side._away }
    }
    component Slot: Side {
        id: _slot
        readonly property ControlRow row: _slot.opener as ControlRow
        // read by the row, as from a card
        readonly property bool ample: true
        readonly property bool wells: true
        readonly property int at: root._slots.indexOf(_slot)
        readonly property bool _first: _slot.at === (_slot.second ? root._plan.split : 0)
        readonly property bool _last: _slot.at === (_slot.second || !root.wide ? root._plan.tall.length : root._plan.split) - 1
        second: root.wide && _slot.at >= root._plan.split
        y: {
            let top = _slot.second ? root._switchTopRight : root._switchTop
            for (let i = _slot.second ? root._plan.split : 0; i < _slot.at; i++) top += root._plan.tall[i] + root._extraFor(i)
            return top
        }
        Binding { target: _slot.row; property: "extraHeight"; value: (root._plan.tall[_slot.at] ?? 0) - _slot.row.naturalHeight + root._extraFor(_slot.at) }
        Binding { target: _slot.row; property: "topRadius"; value: _slot._first ? Theme.radiusCard : 0 }
        Binding { target: _slot.row; property: "bottomRadius"; value: _slot._last ? Theme.radiusCard : 0 }
    }
    component Switch: ControlRow {
        id: _switch
        opensBeside: true
        RowMark { row: _switch; active: _switch.expanded }
    }

    HomeHeader {
        id: _header
        live: root.active
        // inset like the cards' own text
        x: 4
        width: parent.width - 8
    }

    Side {
        id: _volume
        wanted: Audio.ready
        opener: _volumeRow
        yields: root.wide
        y: root._top
        SettingsCard {
            QuickSlider {
                id: _volumeRow
                height: root._levelRowH
                glyph: Audio.icon
                accessibleName: "Volume"
                wheelKey: "volume"
                interactionKey: Audio.sink ? String(Audio.sink.id) : ""
                value: Audio.uiVolume
                valueText: Audio.label
                adjustable: Audio.ready && !Audio.profileSwitching
                glyphClickable: adjustable
                muted: Audio.muted
                opensBeside: true
                expandable: true
                expanded: root._picker === "volume"
                onGlyphClicked: Audio.toggleMute()
                onExpandToggled: root._togglePicker("volume")
                onMoved: value => Audio.setVolume(value)
                RowMark { row: _volumeRow; active: _volumeRow.expanded }
            }
        }
    }
    Side {
        id: _display
        wanted: root._displayShown
        yields: root.wide
        second: root.wide
        y: root.wide || !_volume.wanted ? root._top : _volume.y + _volume.height + root.gap
        HomeBrightness {
            id: _brightness
            levelHeight: root._levelRowH
            reserveExpandSlot: !root.wide && _volume.wanted
            expanded: root._picker === "brightness"
            onExpandToggled: root._togglePicker("brightness")
            onBrightnessOpenableChanged: if (!brightnessOpenable && root._picker === "brightness") root._closePicker()
        }
    }

    // the cards the switches stand on
    Side {
        wanted: root._plan.split > 0
        y: root._switchTop
        SettingsCard { height: root._plan.leftCard }
    }
    Side {
        wanted: root.wide && root._plan.split < root._plan.tall.length
        second: true
        y: root._switchTopRight
        SettingsCard { height: root._plan.rightCard }
    }

    Slot {
        id: _wired
        wanted: root._wiredShown
        EthernetRow { id: _wiredRow; visible: root._wiredShown }
    }
    Slot {
        id: _wifi
        wanted: root._wifiAvailable
        WifiRow {
            id: _wifiRow
            opensBeside: true
            visible: root._wifiAvailable
            expanded: root._picker === "wifi"
            onExpandToggled: root._togglePicker("wifi")
            RowMark { row: _wifiRow; active: _wifiRow.expanded }
        }
    }
    Slot {
        id: _signIn
        wanted: root._signInShown
        SignInRow { id: _signInRow; visible: root._signInShown }
    }
    Slot {
        id: _vpn
        wanted: root._vpnShown
        VpnRow {
            id: _vpnRow
            opensBeside: true
            visible: root._vpnShown
            onExpandableChanged: if (!expandable && expanded) root._closePicker()
            expanded: root._picker === "vpn"
            onExpandToggled: root._togglePicker("vpn")
            RowMark { row: _vpnRow; active: _vpnRow.expanded }
        }
    }
    Slot {
        id: _bt
        wanted: root._btAvailable || root._btServiceOff
        BluetoothRow {
            id: _btRow
            opensBeside: true
            serviceOff: root._btServiceOff
            expanded: root._picker === "bt"
            onExpandToggled: root._togglePicker("bt")
            RowMark { row: _btRow; active: _btRow.expanded }
        }
    }
    Slot {
        id: _power
        wanted: PowerProfiles.available
        Switch {
            id: _powerRow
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
        }
    }
    Slot {
        id: _night
        wanted: NightLight.toolAvailable
        NightLightRow {
            id: _nightRow
            opensBeside: true
            expanded: root._picker === "nightlight"
            onExpandToggled: root._togglePicker("nightlight")
            RowMark { row: _nightRow; active: _nightRow.expanded }
        }
    }
    Slot {
        id: _dnd
        Switch {
            id: _dndRow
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
        }
    }
    Slot {
        id: _awake
        Switch {
            id: _awakeRow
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
        }
    }

    Side {
        id: _capture
        strip: true
        wanted: root.wide && _captureStrip.tiles.length > 0
        y: root._foot - height
        SettingsCard {
            CaptureStrip {
                id: _captureStrip
                x: 4
                width: parent.width - 8
                height: _vitals.height
                live: root.active && root.wide
                onLeaving: MenuState.close()
            }
        }
    }
    Side {
        id: _readings
        strip: true
        second: root.wide
        y: root._foot - height
        HomeReadings {
            id: _vitals
            active: root.active
            openFold: root._openerOf(root._picker) === _vitals ? root._picker : ""
            onFoldToggled: which => root._togglePicker(which)
            // a UPower restart takes the cell away: its details close with it, or Escape had nothing left to shut
            onBatteryOpenableChanged: if (!batteryOpenable && root._picker === "battery") root._closePicker()
        }
    }

    // at the foot: music that starts or ends while Home is open moves nothing over it. Built only once something plays
    Loader {
        id: _player
        property real come: Media.available ? 1 : 0
        MotionBehavior on come { gate: root.active; NumberAnimation { duration: Motion.medium; easing.type: Easing.InOutCubic } }
        readonly property real taken: _player.come * ((_player.item?.implicitHeight ?? 0) + root.gap)
        y: root._foot + root.gap
        width: parent.width
        height: Math.max(0, _player.taken - root.gap)
        active: _player.come > 0
        opacity: Math.max(0, 2 * _player.come - 1)
        sourceComponent: HomePlayer { live: root.active }
    }

    HomeDetail {
        id: _detail
        x: root._listRight ? root._rightX : 0
        y: root.wide ? root._top : root._switchTop
        width: root._listRight ? parent.width - x : root._leftW
        height: root._shortRoom + (root._foot - y - root._shortRoom) * root._tallness
        onShownChanged: Qt.callLater(root._measureList)
        opacity: Math.max(0, 2 * root._turn - 1)
        transform: Translate { x: (root._listRight ? 1 : -1) * root.gap * (1 - root._turn) }
        which: root._picker
        heading: root._names[shown] ?? ""
        note: root._noteOf(shown)
        content: root._lists[shown] ?? null
        onBack: root._closePicker()
    }

    Component {
        id: _volumeList
        VolumeRow {
            panelOpen: MenuState.homeActive
            sliderShown: false
        }
    }
    Component { id: _brightnessList; Column { width: parent ? parent.width : 0; LightRows {} } }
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
    Component { id: _diskPicker; VolumeList { onMonitorRequested: _vitals.readings.openMonitor() } }
    Component { id: _batteryPicker; BatteryDetails {} }
}
