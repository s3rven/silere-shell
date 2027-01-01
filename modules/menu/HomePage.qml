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
        root._openAsked()
    }
    function _openAsked(): void {
        const which = MenuState.homeList, opener = root._openerOf(which)
        MenuState.homeList = ""
        if (which === root._picker) return
        if (which === "battery" ? _vitals.batteryOpenable : which.length > 0 && opener.visible && (opener.expandable ?? opener.opens))
            root._togglePicker(which)
    }
    onPageHidden: _picker = ""
    // asked for by a card while Home is already up
    Connections {
        target: MenuState
        function onHomeListChanged() { if (MenuState.homeList.length > 0 && MenuState.homeActive) root._openAsked() }
    }

    // the switches as tiles over the system's readings, and beside them the levels as tall bars. A list takes the tiles'
    // side and leaves the bars as they are. On a narrow page the bars come first
    readonly property bool wide: width >= 600
    readonly property int gap: 12
    readonly property int _bars: _light.wanted ? 2 : 1
    readonly property int _tileW: root.wide
        ? Metrics.snap4Down((root.width - root._bars * (Metrics.snap4(76 * Metrics.typeGain) + root.gap) - root.gap) / 2) : root.width
    readonly property int _mainW: root.wide ? 2 * root._tileW + root.gap : root.width
    readonly property int _sideX: root.wide ? root._mainW + root.gap : 0
    // the page has no width yet while it is being built
    readonly property int _barW: Math.max(0, Metrics.snap4Down((root.width - root._sideX - (root._bars - 1) * root.gap) / root._bars))

    // the list that is out: a tile's, a level's or a reading's, or none
    property string _picker: ""
    signal controlRequested(Item control, Item choices)
    readonly property bool _displayShown: _light.wanted
    // where the volume and brightness bars end, for the menu window's "still in view" (MenuState.homeLevelsShown)
    readonly property real levelsBottom: _volumeSide.y + _volumeSide.height
    // nothing to pick without a saved profile, so the tile waits for one; a failed read leaves none, and the picker shows that error
    readonly property bool _vpnShown: _vpnRow.wanted
    property bool _wifiAvailable: Network.toolAvailable && Network.hasWifiDevice
    property bool _btAvailable: Bluetooth.available
    // the tile stays and says why rather than going missing
    property bool _btServiceOff: Bluetooth.serviceOff
    property bool _wiredShown: _wiredRow.wanted
    readonly property bool _signInShown: _signInRow.wanted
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
    // what opens each list, and takes the keyboard back from it
    function _openerOf(which: string): Item {
        return ({ volume: _volume, brightness: _light, wifi: _wifiRow, vpn: _vpnRow, bt: _btRow, nightlight: _nightRow,
            dnd: _dndRow, awake: _awakeRow, power: _powerRow })[which] ?? _vitals
    }

    function _togglePicker(which: string): void {
        if (_picker === which) {
            root._closePicker()
            return
        }
        // opened from the keyboard, the list takes the keys along
        let keyed = false
        for (let it = root.Window.activeFocusItem; it && !keyed; it = it.parent) keyed = it === root._openerOf(which)
        root._takeSprout(which)
        _picker = which
        if (keyed) Qt.callLater(_detail.takeFocus)
        // a list past the edge of a tall Home scrolls in, and no further than it must
        root.controlRequested(_detail, null)
    }

    // a hidden tile cannot take the keyboard back, so the tiles show again before the list lets go of it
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

    // the reading's own line, over its list
    function _noteOf(which: string): string {
        switch (which) {
        case "cpu": return SysInfo.cpuReady ? Math.round(SysInfo.cpuPct * 100) + "%" : ""
        case "memory": return Math.round(SysInfo.memPct * 100) + "% · " + SysInfo.sizeText(SysInfo.memTotalKb - SysInfo.memAvailKb) + " used"
        case "disk": return Math.round(SysInfo.diskPct * 100) + "%"
        case "awake": return Idle.keepAwakeUntilText
        case "dnd": return _dndRow.active || _dndRow.status !== "" ? _dndRow.status : ""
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

    // the card a list comes on grows out of the tile it was opened from, and shrinks back into it. A bar stays where it
    // is, so its list has no tile to come from and slides in
    property Item _sprout: null
    function _takeSprout(which: string): void {
        const opener = root._openerOf(which)
        root._sprout = opener === _vitals ? _vitals.cellOf(which) : opener.tile === true ? opener : null
    }
    // tiles out, then the list in, on one clock so either way can turn back midway
    property real _turn: root._picker.length > 0 ? 1 : 0
    MotionBehavior on _turn { NumberAnimation { duration: Motion.slow; easing.type: Easing.OutCubic } }

    readonly property real _top: _header.height + root.gap
    readonly property var _tiles: [[_wiredRow, root._wiredShown], [_wifiRow, root._wifiAvailable], [_signInRow, root._signInShown],
        [_vpnRow, root._vpnShown], [_btRow, root._btAvailable || root._btServiceOff], [_nightRow, NightLight.toolAvailable],
        [_dndRow, true], [_awakeRow, true], [_powerRow, PowerProfiles.available]].filter(t => t[1]).map(t => t[0])
    readonly property int _lines: root.wide ? Math.ceil(root._tiles.length / 2) : root._tiles.length
    // what the menu stands at with nothing to fill it
    property real leastHeight: 0
    // however few switches a machine has, a bar is worth reaching for and a list has room: the tiles grow into it
    readonly property int _tileH: Math.max(Metrics.snap4(64 * Metrics.typeGain), !root.wide ? 0
        : Metrics.snap4Up((Math.max(Metrics.snap4(264 * Metrics.typeGain), root.leastHeight - root._top) - _vitals.height) / root._lines - root.gap))
    readonly property int _mainH: root._lines * (root._tileH + root.gap) + _vitals.height
    readonly property real _mainY: root.wide ? root._top : root.levelsBottom + root.gap
    readonly property real _foot: root._mainY + root._mainH

    HomeHeader {
        id: _header
        live: root.active
        width: parent.width
    }

    Item {
        id: _main
        readonly property bool _live: root._picker.length === 0 || root._returning
        y: root._mainY
        width: root._mainW
        height: root._mainH
        enabled: _main._live
        opacity: Math.max(0, 1 - 2 * root._turn)
        visible: _main._live || opacity > 0.001
        transform: Translate { x: root._sprout ? 0 : -root.gap * root._turn }

        Flow {
            id: _grid
            // read by the rows, which are tiles in here
            readonly property bool tile: true
            readonly property int tileHeight: root._tileH
            // one too many for even lines: the first has a line to itself
            function tileWidth(row: Item): int { return root._tiles.length % 2 && row === root._tiles[0] ? root._mainW : root._tileW }
            width: parent.width
            spacing: root.gap

            EthernetRow { id: _wiredRow; visible: root._wiredShown }
            WifiRow {
                id: _wifiRow
                visible: root._wifiAvailable
                expanded: root._picker === "wifi"
                onExpandToggled: root._togglePicker("wifi")
            }
            SignInRow { id: _signInRow; visible: root._signInShown }
            VpnRow {
                id: _vpnRow
                visible: root._vpnShown
                onExpandableChanged: if (!expandable && expanded) root._closePicker()
                expanded: root._picker === "vpn"
                onExpandToggled: root._togglePicker("vpn")
            }
            BluetoothRow {
                id: _btRow
                visible: root._btAvailable || root._btServiceOff
                serviceOff: root._btServiceOff
                expanded: root._picker === "bt"
                onExpandToggled: root._togglePicker("bt")
            }
            NightLightRow {
                id: _nightRow
                expanded: root._picker === "nightlight"
                onExpandToggled: root._togglePicker("nightlight")
            }
            ControlRow {
                id: _dndRow
                active: Notifications.dnd
                glyph: Notifications.silencingActive ? "󰂛" : "󰂚"
                title: "Do Not Disturb"
                status: Notifications.dndUntil > 0 ? Notifications.dndUntilText
                    : Notifications.effectiveDnd && !Notifications.dnd ? "Quiet until " + DateTime.hourText(ShellSettings.dndTo)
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
            ControlRow {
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
            ControlRow {
                id: _powerRow
                visible: PowerProfiles.available
                available: PowerProfiles.profile !== "" && !PowerProfiles.changing
                active: PowerProfiles.profile !== "" && PowerProfiles.profile !== "balanced"
                glyph: PowerProfiles.glyph
                title: "Power Mode"
                status: PowerProfiles.controlLabel + (PowerProfiles.lastError.length > 0
                      ? " · " + PowerProfiles.lastError
                      : !PowerProfiles.changing && PowerProfiles.degraded ? " · Throttled" : "")
                statusColor: PowerProfiles.lastError.length > 0 ? Theme.error
                    : PowerProfiles.degraded ? Theme.warning : "transparent"
                expandable: PowerProfiles.choices.length > 1
                expanded: root._picker === "power"
                onActivated: root._togglePicker("power")
                onExpandToggled: root._togglePicker("power")
            }
        }

        HomeReadings {
            id: _vitals
            y: parent.height - height
            width: parent.width
            wide: root.wide
            gap: root.gap
            active: root.active
            openFold: root._openerOf(root._picker) === _vitals ? root._picker : ""
            onFoldToggled: which => root._togglePicker(which)
            // a UPower restart takes the cell away: its details close with it, or Escape had nothing left to shut
            onBatteryOpenableChanged: if (!batteryOpenable && root._picker === "battery") root._closePicker()
        }
    }

    component Side: Item {
        y: root._top
        width: root._barW
        height: root.wide ? root._mainH : Metrics.snap4(132 * Metrics.typeGain)
    }
    Side {
        id: _volumeSide
        x: root._sideX
        LevelBar {
            id: _volume
            upright: true
            glyph: Audio.icon
            accessibleName: "Volume"
            wheelKey: "home:volume"
            interactionKey: Audio.sink ? String(Audio.sink.id) : ""
            value: Audio.uiVolume
            valueText: Audio.label
            interactive: Audio.ready && !Audio.profileSwitching
            glyphClickable: interactive
            muted: Audio.muted
            opens: Audio.ready
            expanded: root._picker === "volume"
            onGlyphClicked: Audio.toggleMute()
            onOpened: root._togglePicker("volume")
            onChanged: value => Audio.setVolume(value)
        }
    }
    Side {
        id: _lightSide
        visible: _light.wanted
        x: root._sideX + root._barW + root.gap
        width: Math.max(0, root.width - x)
        HomeBrightness {
            id: _light
            expanded: root._picker === "brightness"
            onOpened: root._togglePicker("brightness")
            onOpensChanged: if (!opens && expanded) root._closePicker()
        }
    }

    // the panel lands, and what is in the tanks takes a moment longer
    Timer {
        running: root.active
        interval: Motion.normal / 2
        onTriggered: {
            _volume.stir(-10)
            _light.stir(-8)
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

    Rectangle {
        id: _growth
        readonly property real _k: root._turn
        // read as it starts: what it grows from does not move while it does
        readonly property rect _from: {
            void root._picker
            const at = root._sprout?.mapToItem(root, 0, 0) ?? Qt.point(0, 0)
            return Qt.rect(at.x, at.y, root._sprout?.width ?? 0, root._sprout?.height ?? 0)
        }
        function _mid(a: real, b: real): real { return a + (b - a) * _growth._k }
        visible: root._sprout !== null && _k > 0 && _k < 1
        x: _mid(_from.x, 0)
        y: _mid(_from.y, _detail.y)
        width: _mid(_from.width, _detail.width)
        height: _mid(_from.height, _detail.height)
        radius: Theme.radiusCard
        antialiasing: true
        color: Theme.menuCard
    }

    HomeDetail {
        id: _detail
        y: root._mainY
        width: root._mainW
        height: root._mainH
        opacity: Math.max(0, 2 * root._turn - 1)
        transform: Translate { x: root._sprout ? 0 : root.gap * (1 - root._turn) }
        which: root._picker
        heading: root._names[shown] ?? ""
        note: root._noteOf(shown)
        content: root._lists[shown] ?? null
        opener: ({ wifi: _wifiRow, bt: _btRow, nightlight: _nightRow, dnd: _dndRow, awake: _awakeRow })[shown] ?? null
        onBack: root._closePicker()
    }

    Component {
        id: _volumeList
        VolumeRow {
            panelOpen: MenuState.homeActive
            sliderShown: false
        }
    }
    Component { id: _brightnessList; WellRows { LightRows {} } }
    Component {
        id: _wifiPicker
        WifiList {
            Component.onCompleted: root._wifiList = this
            open: root._picker === "wifi"
            tallest: Infinity
            floorHeight: _detail.room
            AddressRow { live: root._picker === "wifi"; compact: true }
        }
    }
    Component {
        id: _vpnPicker
        WellRows {
            VpnRow { visible: Network.vpnAddress.length > 0; expandable: false }
            VpnList { open: root._picker === "vpn" }
        }
    }
    Component { id: _btPicker; BluetoothList { open: root._picker === "bt"; tallest: Infinity; floorHeight: _detail.room } }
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
        WellRows {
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
                glyph: "󰂛"
                label: "Until turned off"
                accessiblePrefix: "Do Not Disturb"
                selected: Notifications.dnd && Notifications.dndUntil <= 0
                onTriggered: {
                    Notifications.setDnd(true, 0)
                    root._closePicker()
                }
            }
            Repeater {
                model: [60, 120]
                TimedRow {
                    accessiblePrefix: "Do Not Disturb"
                    onTriggered: {
                        Notifications.setDnd(true, Notifications.dndEndFor(Date.now(), minutes))
                        root._closePicker()
                    }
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
                compact: true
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
        WellRows {
            InlineOptionRow {
                glyph: "󰅶"
                label: "Until turned off"
                accessiblePrefix: "Keep Awake"
                selected: Idle.keepAwake && Idle.keepAwakeUntil <= 0
                onTriggered: {
                    Idle.setKeepAwake(true, 0)
                    root._closePicker()
                }
            }
            Repeater {
                model: [30, 60, 120, 240]
                TimedRow {
                    accessiblePrefix: "Keep Awake"
                    onTriggered: {
                        Idle.keepAwakeFor(Date.now(), minutes)
                        root._closePicker()
                    }
                }
            }
            HintText {
                visible: AwakeApps.text.length > 0
                text: AwakeApps.text
            }
        }
    }
    Component {
        id: _powerPicker
        WellRows {
            PowerModes {}
            ToggleRow {
                compact: true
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
