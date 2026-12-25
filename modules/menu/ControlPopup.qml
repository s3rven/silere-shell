pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// a bar widget's own dropdown: the network, Bluetooth, sound, the display's light, the battery or the system monitor,
// built from Home's rows, without the menu, and the window title's menu
FittedPopupWindow {
    id: win

    targetScreen: ControlPopupState.surfaceScreen
    open: ControlPopupState.open
    acceptsKeyboard: !win._yieldLayoutFocus
    layerNamespace: "silere-control"
    popupCard: card
    onDismissed: ControlPopupState.close()
    onEscapePressed: if (!card.dismissInline()) ControlPopupState.close()

    Connections {
        target: ControlPopupState
        function onOpenChanged() { if (ControlPopupState.open) card.takeFocus() }
    }

    readonly property string _kind: ControlPopupState.kind
    readonly property int _rowTextX: 14 + Metrics.glyphSlotWidth + 10
    property int _keyboardChoice: -1
    readonly property bool _yieldLayoutFocus: Compositor.caps.perWindowKeyboardLayout && win._keyboardChoice >= 0

    function _applyKeyboardChoice(): void {
        // with per-window layouts, wait until the compositor takes the keyboard back from the picker
        if (win._keyboardChoice < 0 || (win._yieldLayoutFocus && card.Window.active)) return
        const index = win._keyboardChoice
        win._keyboardChoice = -1
        ControlPopupState.close()
        Compositor.selectKeyboardLayout(index)
    }

    PopupShadow { card: card }

    FloatingPopupCard {
        id: card
        win: win
        open: ControlPopupState.open
        anchorX: ControlPopupState.effectiveAnchorX
        anchorWidth: ControlPopupState.effectiveAnchorWidth

        readonly property int pad: 8
        // as wide as Home's page at 100% type, so a network name and its signal fit as they do there
        readonly property int contentW: Math.max(320, Metrics.snap4(320 * Settings.fontSize / 12))
        readonly property int _heightLimit: Math.max(1,
            Metrics.snap4Down(winH - Metrics.snap4Up(_edgeY) - 8))
        width: Math.max(1, Math.min(contentW + pad * 2, Metrics.snap4Down(winW - 2 * _minX)))
        height: Math.min(_heightGlide.value, _heightLimit)
        SmoothGlide {
            id: _heightGlide
            target: Math.min(card._heightLimit, Metrics.snap4Up(_content.implicitHeight + card.pad * 2))
            gate: card.geometryMotionReady
            duration: Motion.normal
        }

        Component.onCompleted: if (open) takeFocus()
        // one level at a time, as Home does: what the user unfolded closes before the dropdown, so Escape from Join
        // no longer threw away a typed Wi-Fi password. The folds a dropdown opens with stay as they are
        function dismissInline(): bool {
            if (MenuState.settingsSelectOpen) {
                MenuState.closeSettingsSelect()
                return true
            }
            return !!_content.item && typeof _content.item.dismissInline === "function" && _content.item.dismissInline()
        }
        function takeFocus(): void {
            _viewport.scrollToTop()
            card.forceActiveFocus()
            if (win._kind === "network" && Network.connectivityIssue.length > 0)
                Qt.callLater(Network.recheckInternet)
        }
        // the card holds the focus as it opens, so the arrows reach the first or last row from here. A row that takes no
        // arrows hands them up to here as well, and they step on from that row: from the card, every Down went to the first
        Keys.onPressed: (e) => {
            if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
            if (e.key !== Qt.Key_Down && e.key !== Qt.Key_Up) return
            e.accepted = true
            const next = (card.Window.activeFocusItem ?? card).nextItemInFocusChain(e.key === Qt.Key_Down)
            if (next && next !== card) next.forceActiveFocus(Qt.TabFocusReason)
        }
        // a control that turns itself off under the focus leaves it on the window root, where no keys are handled
        Connections {
            target: card.Window.window
            function onActiveFocusItemChanged() {
                if (card.open && card.Window.activeFocusItem === card.Window.contentItem) card.forceActiveFocus()
            }
            function onActiveChanged() { win._applyKeyboardChoice() }
        }

        ShellFlickable {
            id: _viewport
            x: card.pad; y: card.pad
            width: Math.max(0, card.width - card.pad * 2)
            height: Math.max(0, card.height - card.pad * 2)
            contentWidth: width
            contentHeight: _content.implicitHeight
            followFocusOnLayout: true
            interactive: card.open && contentHeight > height
        }

        MenuScrollThumb {
            list: _viewport
            shown: card.open
            rightInset: -2
            trackInset: 4
        }

        // only the open kind's rows exist, so a brightness dropdown never starts a Wi-Fi scan
        Loader {
            id: _content
            parent: _viewport.contentItem
            width: _viewport.width
            sourceComponent: win._kind === "network" ? _network : win._kind === "bt" ? _bt
                : win._kind === "volume" || win._kind === "mic" ? _volume : win._kind === "brightness" ? _brightness
                : win._kind === "battery" ? _battery : win._kind === "system" ? _system
                : win._kind === "updates" ? _updates : win._kind === "keyboard" ? _keyboard
                : win._kind === "window" ? _window : null
        }

        // as Home's Connectivity card, without Bluetooth; the Wi-Fi list is always out here, so its row is only the switch
        Component {
            id: _network
            SettingsCard {
                id: _netCard
                property bool vpnOpen: false
                readonly property bool _wifi: Network.hasWifiDevice
                dividerIndent: win._rowTextX
                function dismissInline(): bool {
                    if (_wifiList.cancelPassword()) return true
                    if (!_netCard.vpnOpen) return false
                    _netCard.vpnOpen = false
                    return true
                }

                EthernetRow {}
                WifiRow {
                    visible: _netCard._wifi
                    expandable: false
                }
                WifiList {
                    id: _wifiList
                    visible: _netCard._wifi && Network.wifiEnabled
                    open: ControlPopupState.open && visible
                    lastRowRadius: !_signIn.wanted && !_address.wanted && !_vpn.wanted ? Theme.radiusCard : 0
                }
                SignInRow { id: _signIn }
                AddressRow {
                    id: _address
                    live: ControlPopupState.open
                }
                InlinePicker { id: _vpnAbove; mirror: _vpnPicker }
                VpnRow {
                    id: _vpn
                    expanded: _netCard.vpnOpen
                    onExpandToggled: _netCard.vpnOpen = !_netCard.vpnOpen
                }
                InlinePicker {
                    id: _vpnPicker
                    open: _netCard.vpnOpen && _vpn.expandable
                    content: Component {
                        VpnList {
                            id: _vpnList
                            open: _netCard.vpnOpen
                            // the card's last thing when it opens below its row, as the Wi-Fi list's last row is
                            EdgeRadius { column: _vpnList; radius: Metrics.barAtBottom ? 0 : Theme.radiusCard }
                        }
                    }
                }
            }
        }

        Component {
            id: _bt
            SettingsCard {
                dividerIndent: win._rowTextX
                BluetoothRow { expandable: false }
                BluetoothList {
                    visible: Bluetooth.enabled
                    open: ControlPopupState.open && Bluetooth.enabled
                    lastRowRadius: Theme.radiusCard
                }
            }
        }

        Component { id: _window; WindowCard { dividerIndent: win._rowTextX } }

        Component {
            id: _keyboard
            SettingsCard {
                dividerIndent: win._rowTextX
                Repeater {
                    model: Compositor.keyboardLayouts
                    InlineOptionRow {
                        required property string modelData
                        required property int index
                        glyph: "󰌌"
                        label: InputState.layoutName(modelData)
                        accessiblePrefix: "Keyboard layout"
                        selected: InputState.matchesLayout(modelData)
                        onTriggered: {
                            win._keyboardChoice = index
                            win._applyKeyboardChoice()
                        }
                    }
                }
            }
        }

        // the volume row Home folds, with its Output, Input and Apps choices out
        Component {
            id: _volume
            SettingsCard {
                dividerIndent: win._rowTextX
                VolumeRow {
                    id: _volumeRow
                    visible: Audio.ready
                    panelOpen: win.open
                    // with no choice to make and no mixer to open, the slider alone, without an empty fold under it
                    open: _volumeRow.expandable || Audio.hasSoundSettings
                    foldable: false
                    readonly property bool _forMic: win._kind === "mic"
                    on_ForMicChanged: tab = _forMic ? "input" : "output"
                    Component.onCompleted: if (_forMic) tab = "input"
                }
            }
        }

        // the reading, the power modes and the details with the last day's charge, as a laptop's battery applet has them
        Component {
            id: _battery
            SettingsCard {
                id: _batteryCard
                dividerIndent: win._rowTextX
                // on battery, what keeps the processor busy; read only while this is open
                readonly property bool _watching: ControlPopupState.open && Battery.available && Battery.onBattery
                on_WatchingChanged: SysInfo.requestProcesses(_batteryCard, _watching)
                Component.onCompleted: SysInfo.requestProcesses(_batteryCard, _watching)
                Component.onDestruction: SysInfo.requestProcesses(_batteryCard, false)
                function dismissInline(): bool {
                    if (!_busiest.expanded) return false
                    _busiest.expanded = false
                    _busiest.restorePickerFocus(_busiestFold)
                    return true
                }
                ControlRow {
                    visible: Battery.available
                    glyph: Battery.icon
                    title: "Battery"
                    status: Battery.estimateLabel || Battery.statusLabel.charAt(0).toUpperCase() + Battery.statusLabel.slice(1)
                    valueText: Battery.label
                    valueLeads: true
                    passive: true
                }
                BatteryHistory { nativePath: String(Battery.detailDevices[0]?.nativePath || "") }
                // the power modes as Home lists them, out: three chips wrapped two and one at this width
                Repeater {
                    model: PowerProfiles.available && PowerProfiles.choices.length > 1 ? PowerProfiles.choices : []
                    InlineOptionRow {
                        required property var modelData
                        glyph: modelData.glyph
                        label: modelData.label
                        accessiblePrefix: "Power Mode"
                        selected: PowerProfiles.profile === modelData.name
                        status: selected && !PowerProfiles.changing && PowerProfiles.degraded ? "Throttled" : ""
                        warning: status.length > 0
                        interactive: !PowerProfiles.changing
                        onTriggered: PowerProfiles.setProfile(modelData.name)
                    }
                }
                HintText {
                    visible: PowerProfiles.lastError.length > 0
                    text: PowerProfiles.lastError
                    textColor: Theme.menuTextWarning
                }
                ControlRow {
                    id: _busiest
                    readonly property var _top: SysInfo.processesByCpu[0] ?? null
                    visible: Battery.available && Battery.onBattery
                    onVisibleChanged: if (!visible) expanded = false
                    glyph: "󰍛"
                    title: "Busiest app"
                    status: _top && _top.cpu >= 0 ? _top.name : "Reading processes…"
                    valueText: _top && _top.cpu >= 0 ? _processes.cpuText(_top.cpu) + " CPU" : ""
                    chevronLast: true
                    expandable: true
                    onActivated: expanded = !expanded
                    onExpandToggled: expanded = !expanded
                }
                CollapsibleSection {
                    id: _busiestFold
                    expanded: _busiest.expanded
                    ProcessList { id: _processes; active: _batteryCard._watching && _busiest.expanded }
                }
                BatteryDetails { history: false }
            }
        }

        // the System card as Home has it, CPU's busiest processes open from the start: what the monitor's click was for
        Component {
            id: _system
            VitalsStrip {
                id: _sysCard
                active: ControlPopupState.open
                batteryShown: false
                dividerIndent: win._rowTextX
                property string fold: "cpu"
                openFold: _sysCard.fold
                onFoldToggled: which => _sysCard.fold = _sysCard.fold === which ? "" : which
            }
        }

        // the Packages card as Settings has it, the pending list open: what the count on the pill stands for
        Component {
            id: _updates
            SettingsCard {
                dividerIndent: win._rowTextX
                // the card outlives a close, so each opening dates the last check again
                Component.onCompleted: Updates.touchNow()
                Connections {
                    target: ControlPopupState
                    function onOpenChanged() { if (ControlPopupState.open) Updates.touchNow() }
                }
                PackageRows {
                    listOpen: true
                    animationActive: ControlPopupState.open
                    onUpgradeStarted: ControlPopupState.close()
                }
                ControlRow {
                    visible: Updates.restartNeeded
                    glyph: "󰑐"
                    title: "Reboot to finish updating"
                    status: Updates.restartReason === "kernel" ? "The running kernel was replaced" : "An update asked for one"
                    passive: true
                }
            }
        }

        // as Home's Audio & display card without the volume, then Night Light, as a desktop's brightness applet has it
        Component {
            id: _brightness
            SettingsCard {
                id: _lightCard
                property bool nightOpen: false
                dividerIndent: win._rowTextX
                function dismissInline(): bool {
                    if (_backlightRow.closeInline()) return true
                    if (!_lightCard.nightOpen) return false
                    _lightCard.nightOpen = false
                    return true
                }
                BrightnessRow { id: _backlightRow; visible: Brightness.controllable }
                HintText {
                    visible: Brightness.controllable && Brightness.lastError.length > 0
                    text: Brightness.lastError
                    textColor: Theme.withAlpha(Theme.error, 0.90)
                }
                Repeater {
                    // without a backlight, one slider per external display; with one they fold under its slider
                    model: Brightness.controllable ? []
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
                InlinePicker { id: _nightAbove; mirror: _nightPicker }
                NightLightRow {
                    expanded: _lightCard.nightOpen
                    onExpandToggled: _lightCard.nightOpen = !_lightCard.nightOpen
                }
                InlinePicker {
                    id: _nightPicker
                    open: _lightCard.nightOpen && NightLight.enabled
                    content: Component {
                        NightLightOptions {
                            id: _nightOptions
                            EdgeRadius { column: _nightOptions; radius: Metrics.barAtBottom ? 0 : Theme.radiusCard }
                        }
                    }
                }
            }
        }
    }
}
