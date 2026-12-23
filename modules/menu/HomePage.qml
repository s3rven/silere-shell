pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "controls"

PageShell {
    id: root

    implicitHeight: _col.implicitHeight
    onPageShown: {
        if (Network.hasVpn) Network.refreshVpnAddress()
        Vpn.peek()
    }
    onPageHidden: {
        _vpnRow.copied = false
        _picker = ""
        _volumeRow.open = false
        _brightnessRow.open = false
    }

    property string _picker: ""
    signal controlRequested(Item control, Item choices)
    // a light or display that stopped answering keeps its place, or its error has nowhere to show; one switched off has no row
    readonly property bool _displayShown: _brightnessAvailable || KeyboardBrightness.ready
        || KeyboardBrightness.lastError.length > 0
        || DisplayBrightness.controllableDisplays.length > 0
        || (ShellSettings.ddcBrightnessEnabled && DisplayBrightness.lastError.length > 0)
    readonly property bool _avShown: Audio.ready || root._displayShown
    // where the volume and brightness sliders end, for the menu window's "still in view" (MenuState.homeLevelsShown)
    readonly property real levelsBottom: _avShown ? _avGroup.y + _avGroup.height : 0
    // nothing to pick without a saved profile, so the row waits for one; a failed read leaves none, and the picker shows that error
    readonly property bool _vpnShown: _vpnRow.wanted
    function _bottom(item, shown: bool): real {
        return item.y + (shown ? item.height : 0)
    }
    // icon inset + glyph slot + gap, where every Home row's text and slider begin
    readonly property int _rowTextX: 14 + Metrics.glyphSlotWidth + 10
    property bool _wifiAvailable: Network.toolAvailable && Network.hasWifiDevice
    property bool _btAvailable: Bluetooth.available
    // the row stays and says why rather than going missing
    property bool _btServiceOff: Bluetooth.serviceOff
    property bool _wiredShown: _wiredRow.wanted
    readonly property bool _signInShown: _signInRow.wanted
    readonly property bool _brightnessAvailable: Brightness.controllable
    readonly property bool _wifiPickerOpen: _picker === "wifi"
    readonly property bool _btPickerOpen: _picker === "bt"

    // switching lists, the old one folds on the new one's curve and only once the new one is laid out: a faster fold, or
    // one that started before the new list's first layout, a frame after its build, shrank the card up to 140 px before it grew
    property string _pickerLeaving: ""
    property TilePicker _pickerArriving: null
    Connections {
        target: root._pickerArriving
        function onFoldTargetChanged() { root._releaseLeaving() }
    }
    Timer { id: _leavingFallback; interval: 100; onTriggered: root._releaseLeaving() }
    function _releaseLeaving(): void {
        _leavingFallback.stop()
        root._pickerArriving = null
        root._pickerLeaving = ""
    }
    property bool _swapFold: false
    function _listOpen(which: string): bool { return root._picker === which || root._pickerLeaving === which }
    function _armSwapFold(): void {
        if (root._picker === "" && !_volumeRow.open && !_brightnessRow.open) return
        root._swapFold = true
        _swapFoldEnd.restart()
    }
    Timer { id: _swapFoldEnd; interval: Motion.medium + 60; onTriggered: root._swapFold = false }

    function _togglePicker(which: string): void {
        if (_picker === which) {
            root._closePicker()
            return
        }
        root._armSwapFold()
        root._pickerLeaving = root._picker
        root._closePicker()
        _picker = which
        const arriving = root._pickerParts(which)[1]
        if (root._pickerLeaving === "" || !arriving || arriving.foldTarget > 0) {
            root._releaseLeaving()
        } else {
            root._pickerArriving = arriving
            _leavingFallback.restart()
        }
        _volumeRow.closeInline()
        _brightnessRow.closeInline()
        // opened by hand or by a bar shortcut alike: a list past the edge of a tall Home scrolls in, and no further than it must
        const parts = root._pickerParts(which)
        if (parts[0]) root.controlRequested(parts[0], parts[1])
    }

    // a picker's tile and its list; the readings at the foot of the page hold their own
    function _pickerParts(which: string): var {
        switch (which) {
        case "wifi":       return [_wifiRow, _wifiPicker]
        case "vpn":        return [_vpnRow, _vpnPicker]
        case "bt":         return [_btRow, _btPicker]
        case "nightlight": return [_nightRow, _nightPicker]
        case "dnd":        return [_dndRow, _dndPicker]
        case "awake":      return [_awakeRow, _awakePicker]
        case "power":      return [_powerRow, _powerPicker]
        case "battery": case "cpu": case "memory": case "disk": return [_vitals, null]
        }
        return [null, null]
    }

    function _closePicker(): bool {
        if (root._picker === "") return false
        const parts = root._pickerParts(root._picker)
        if (parts[0] && parts[1]) parts[0].restorePickerFocus(parts[1])
        else if (parts[0] === _vitals) _vitals.restoreFoldFocus(root._picker)
        root._picker = ""
        return true
    }

    // one level at a time, as on Settings: an open dropdown (Bluetooth's Controller) folds before its list
    function dismissInline(): bool {
        if (MenuState.settingsSelectOpen) {
            MenuState.closeSettingsSelect()
            return true
        }
        if (_volumeRow.open) {
            _volumeRow.closeInline()
            return true
        }
        if (_brightnessRow.open) {
            _brightnessRow.closeInline()
            return true
        }
        return root._closePicker()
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

    Item {
        id: _col
        width: parent.width
        implicitHeight: _systemGroup.y + _systemGroup.height + 8

        // inset like the section labels, so all text outside the cards shares one edge
        HomeHeader {
            id: _header
            x: 4
            width: parent.width - 8
        }

        Column {
            id: _avGroup
            y: _header.height
            width: parent.width
            visible: root._avShown

            SectionLabel {
                label: Audio.ready && root._displayShown ? "Audio & Display"
                     : root._displayShown ? "Display"
                     : "Audio"
            }
            SettingsCard {
                dividerIndent: root._rowTextX

                VolumeRow {
                    id: _volumeRow
                    visible: Audio.ready
                    panelOpen: MenuState.homeActive
                    reserveExpandSlot: _brightnessRow.visible && _brightnessRow.expandable
                    symmetricFold: root._swapFold
                    onOpenChanged: if (open) {
                        root._armSwapFold()
                        root._closePicker()
                        _brightnessRow.closeInline()
                    }
                }
                BrightnessRow {
                    id: _brightnessRow
                    visible: root._brightnessAvailable
                    reserveExpandSlot: _volumeRow.visible && _volumeRow.expandable
                    symmetricFold: root._swapFold
                    onOpenChanged: if (open) {
                        root._armSwapFold()
                        root._closePicker()
                        _volumeRow.closeInline()
                    }
                }
                HintText {
                    visible: root._brightnessAvailable && Brightness.lastError.length > 0
                    text: Brightness.lastError
                    textColor: Theme.withAlpha(Theme.error, 0.90)
                }
                SliderRow {
                    visible: KeyboardBrightness.ready
                    glyph: "󰌌"
                    label: "Keyboard light"
                    min: 0; max: KeyboardBrightness.maximum; step: 1
                    value: KeyboardBrightness.currentLevel
                    displayValue: value === 0 ? "Off" : Math.round(100 * value / Math.max(1, max)) + "%"
                    interactionKey: KeyboardBrightness.key
                    onChanged: value => KeyboardBrightness.setLevel(value)
                }
                HintText {
                    visible: KeyboardBrightness.lastError.length > 0
                    text: KeyboardBrightness.lastError
                    textColor: Theme.menuTextWarning
                }
                Repeater {
                    // with a backlight they fold under its slider; without the scanned level, so a rescan that only read a
                    // new level does not rebuild a slider in use
                    model: root._brightnessAvailable ? []
                        : DisplayBrightness.controllableDisplays.map(d => ({ key: d.key, label: d.label }))
                    SliderRow {
                        required property var modelData
                        glyph: "󰍹"
                        label: modelData.label + " brightness"
                        min: 1; max: 100; step: 1
                        value: DisplayBrightness.levelFor(modelData.key)
                        displayValue: Math.round(shownValue) + "%"
                        interactionKey: modelData.key
                        commitOnRelease: true
                        onChanged: value => DisplayBrightness.setPercent(modelData.key, value)
                    }
                }
                HintText {
                    visible: ShellSettings.ddcBrightnessEnabled && DisplayBrightness.lastError.length > 0
                    text: DisplayBrightness.lastError
                }
            }
        }

        // the sign-in page a network asks for, over the switches: nothing works until it is done
        SettingsCard {
            id: _signInCard
            y: root._bottom(_avGroup, root._avShown) + Theme.gapSection
            visible: root._signInShown
            SignInRow { id: _signInRow; visible: root._signInShown }
        }

        SectionLabel {
            id: _tilesLabel
            y: root._signInShown ? _signInCard.y + _signInCard.height : root._bottom(_avGroup, root._avShown)
            label: "Controls"
        }

        // two to a line, in this order, with nothing left out of line by a missing radio: the last one of an odd count
        // takes the whole line. A tile's list unfolds under its line
        Item {
            id: _tiles
            objectName: "homeTiles"
            // two tiles on the 4 px grid leave this much between them, and the lines keep the same
            readonly property int gap: columns === 1 ? 8 : width - 2 * tileW
            readonly property int columns: Math.max(...shown.map(t => t.tileNeeds)) <= Metrics.snap4Down((width - 8) / 2) ? 2 : 1
            readonly property var shown: [[_wiredRow, root._wiredShown], [_wifiRow, root._wifiAvailable],
                [_btRow, root._btAvailable || root._btServiceOff], [_vpnRow, root._vpnShown],
                [_nightRow, NightLight.toolAvailable], [_dndRow, true], [_awakeRow, true],
                [_powerRow, PowerProfiles.available]].filter(t => t[1]).map(t => t[0])
            readonly property var pickers: [_wifiPicker, _btPicker, _vpnPicker, _nightPicker, _dndPicker, _awakePicker,
                _powerPicker]
            readonly property int lines: Math.ceil(shown.length / columns)
            readonly property int tileH: _dndRow.implicitHeight
            readonly property int tileW: columns === 1 ? width : Metrics.snap4Down((width - 8) / 2)

            function lineOf(tile): int { return Math.floor(Math.max(0, _tiles.shown.indexOf(tile)) / _tiles.columns) }
            function listsOf(line: int): real {
                return _tiles.pickers.reduce((h, p) => h + (_tiles.lineOf(p.tile) === line ? p.height : 0), 0)
            }
            function lineY(line: int): real {
                let y = Metrics.barAtBottom ? _tiles.listsOf(0) : 0
                for (let i = 1; i <= line; i++)
                    y += _tiles.tileH + _tiles.gap + _tiles.listsOf(Metrics.barAtBottom ? i : i - 1)
                return y
            }
            function xOf(tile): real { return _tiles.shown.indexOf(tile) % _tiles.columns === 1 ? width - _tiles.tileW : 0 }
            function widthOf(tile): real {
                const at = _tiles.shown.indexOf(tile)
                return at % _tiles.columns === 0 && at === _tiles.shown.length - 1 ? width : _tiles.tileW
            }
            // two lists of one line, one folding as the other opens, share its space in their own order
            function pickerY(picker): real {
                const line = _tiles.lineOf(picker.tile)
                let y = Metrics.barAtBottom ? _tiles.lineY(line) - _tiles.listsOf(line) : _tiles.lineY(line) + _tiles.tileH + _tiles.gap
                for (const p of _tiles.pickers) {
                    if (p === picker) break
                    if (_tiles.lineOf(p.tile) === line) y += p.height
                }
                return y
            }

            y: _tilesLabel.y + _tilesLabel.height
            width: parent.width
            height: _tiles.lineY(_tiles.lines - 1) + _tiles.tileH
                + (Metrics.barAtBottom ? 0 : Math.max(0, _tiles.listsOf(_tiles.lines - 1)))

            component HomePicker: TilePicker {
                id: _homePicker
                property string which: ""
                y: _tiles.pickerY(_homePicker)
                width: _tiles.width
                gap: _tiles.gap
                open: root._listOpen(_homePicker.which)
                symmetric: root._swapFold
            }

            EthernetRow {
                id: _wiredRow
                tile: true
                visible: root._wiredShown
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
            }

            WifiRow {
                id: _wifiRow
                tile: true
                visible: root._wifiAvailable
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
                expanded: root._wifiPickerOpen
                onExpandToggled: root._togglePicker("wifi")
            }
            HomePicker {
                id: _wifiPicker
                which: "wifi"
                tile: _wifiRow
                content: Component {
                    WifiList {
                        width: parent.width
                        open: root._wifiPickerOpen
                        lastRowRadius: Theme.radiusCard
                    }
                }
            }

            BluetoothRow {
                id: _btRow
                tile: true
                visible: root._btAvailable || root._btServiceOff
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
                serviceOff: root._btServiceOff
                expanded: root._btPickerOpen
                onExpandToggled: root._togglePicker("bt")
            }
            HomePicker {
                id: _btPicker
                which: "bt"
                tile: _btRow
                content: Component {
                    BluetoothList {
                        width: parent.width
                        open: root._btPickerOpen
                        lastRowRadius: Theme.radiusCard
                    }
                }
            }

            VpnRow {
                id: _vpnRow
                tile: true
                visible: root._vpnShown
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
                expanded: root._picker === "vpn"
                onExpandableChanged: if (!expandable && expanded) root._closePicker()
                onExpandToggled: root._togglePicker("vpn")
            }
            HomePicker {
                id: _vpnPicker
                which: "vpn"
                tile: _vpnRow
                content: Component { VpnList { open: root._picker === "vpn" } }
            }

            NightLightRow {
                id: _nightRow
                tile: true
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
                expanded: root._picker === "nightlight"
                onExpandToggled: root._togglePicker("nightlight")
            }
            HomePicker {
                id: _nightPicker
                which: "nightlight"
                tile: _nightRow
                content: Component {
                    NightLightOptions {
                        SunArc {
                            // not the picker's own state: the arc stays drawn while its picker folds away
                            shown: MenuState.open
                        }
                    }
                }
            }

            ControlRow {
                id: _dndRow
                tile: true
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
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
            HomePicker {
                id: _dndPicker
                which: "dnd"
                tile: _dndRow
                content: Component {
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
            }

            ControlRow {
                id: _awakeRow
                tile: true
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
                active: Idle.keepAwake
                glyph: Idle.keepAwake || Notifications.presentationMode ? "󰅶" : "󰛊"
                title: "Keep Awake"
                status: Idle.keepAwake || !Notifications.presentationMode ? Idle.keepAwakeUntilText
                    : "Presentation Mode"
                showSwitch: true
                expandable: true
                expanded: root._picker === "awake"
                onActivated: Idle.toggleKeepAwake()
                onExpandToggled: root._togglePicker("awake")
            }
            HomePicker {
                id: _awakePicker
                which: "awake"
                tile: _awakeRow
                content: Component {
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
            }

            ControlRow {
                id: _powerRow
                tile: true
                x: _tiles.xOf(this); y: _tiles.lineY(_tiles.lineOf(this)); width: _tiles.widthOf(this)
                visible: PowerProfiles.available
                available: PowerProfiles.profile !== "" && !PowerProfiles.changing
                active: PowerProfiles.profile !== "" && PowerProfiles.profile !== "balanced"
                glyph: PowerProfiles.glyph
                title: "Power Mode"
                status: PowerProfiles.controlLabel + (PowerProfiles.lastError.length > 0
                      ? " · " + PowerProfiles.lastError
                      : !PowerProfiles.changing && PowerProfiles.degraded ? " · Throttled" : "")
                accentColor: PowerProfiles.lastError.length > 0 || PowerProfiles.degraded
                    ? Theme.error : Theme.accent
                statusColor: PowerProfiles.lastError.length > 0 ? Theme.error
                    : PowerProfiles.degraded ? Theme.warning : "transparent"
                expandable: PowerProfiles.choices.length > 1
                expanded: root._picker === "power"
                onActivated: root._togglePicker("power")
                onExpandToggled: root._togglePicker("power")
            }
            HomePicker {
                id: _powerPicker
                which: "power"
                tile: _powerRow
                content: Component {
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
            }
        }

        Column {
            id: _systemGroup
            y: _tiles.y + _tiles.height
            width: parent.width

            SectionLabel { label: "System" }
            VitalsStrip {
                id: _vitals
                active: root.active
                dividerIndent: root._rowTextX
                width: parent.width
                openFold: root._pickerParts(root._picker)[0] === _vitals ? root._picker : ""
                onFoldToggled: which => root._togglePicker(which)
                // a UPower restart takes the row away: its details close with it, or Escape had nothing left to shut
                onBatteryOpenableChanged: if (!batteryOpenable && root._picker === "battery") root._closePicker()
            }
        }
    }
}
