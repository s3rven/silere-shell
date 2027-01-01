pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth as Bt
import Quickshell.Networking as Net
import Quickshell.Services.UPower as Up
import "config"
import "services/DefaultApps.js" as Mime
import "services"
import "modules/bar"
import "modules/common"
import "modules/bar/widgets"
import "modules/menu/controls"
import "modules/menu/settings"
import "services/SettingsMigrations.js" as SettingsMigrations
import "services/NiriEvents.js" as NiriEvents
import "services/WaylandWorkspaces.js" as WaylandWorkspaces
import "modules/notifications/StackLayout.js" as StackLayout

// Services behind the surfaces: network, Bluetooth, sound, updates, power, sensors, sessions and helpers.
LogicProbe {
    id: root

    checks: [
        root._checkWifiScanners,
        root._checkDiscoveryRequests,
        root._checkSandboxWritesNoDevice,
        root._checkWifiDraft,
        root._checkEndProcess,
        root._checkDefaultApps,
        root._checkAwakeApps,
        root._checkInputRecovery,
        root._checkBluetoothRowRelease,
        root._checkBrightnessChoices,
        root._checkProcessOrderWaits,
        root._checkAppHandoffs,
        root._checkBluetoothPairing,
        root._checkConnectivityConfirmations,
        root._checksRailScrollAndMic,
        root._checksCountdownsAndClockSteps,
        root._checksConfirmButtonsAndCpuSensors,
        root._checksWindowTextAndToolOutput,
        root._checkPolkitPrompt,
        root._checksAudioAndSliders,
        root._checksUpdatesSysInfoAndGestures,
        root._checksShellUpdate,
        root._checksPowerModeAndPresentation,
        root._checksNightLightAndSensors,
        root._checksBatteryAndHooks,
        root._checksDispatchAndNotificationOwner,
        root._checksDisplayIdentityAndBluetoothDiscovery,
        root._checksBluetoothBrightnessAndHookQueue
    ]
    waits: [
        root._runProcessChecks
    ]
    settled: root._ignoredUpdatesDone
        && root._meteredUpdatesDone
        && root._helperUpdatesDone
        && root._aptUpdatesDone
        && root._updateWidthDone
        && root._launchEnvDone
    function _closing(): void {
        root._check(root._ignoredUpdatesDone, "the ignored AUR package check completes")
        root._check(root._meteredUpdatesDone, "the metered package check completes")
        root._check(root._helperUpdatesDone, "the helper-only update split check completes")
        root._check(root._aptUpdatesDone, "the apt simulation check completes")
        root._check(root._updateWidthDone, "the package checker width check completes")
        root._check(root._launchEnvDone, "the launch fallback environment check completes")
    }

    property int _confirmActions: 0
    property bool _ignoredUpdatesDone: false
    property bool _meteredUpdatesDone: false
    property bool _helperUpdatesDone: false
    property bool _aptUpdatesDone: false
    property bool _updateWidthDone: false
    property bool _launchEnvDone: false
    Component { id: requestSetFactory; RequestSet {} }

    // a program that will not close when asked to, under a name nothing else runs by
    Process {
        id: stubborn
        property bool deaf: false
        command: ["sh", "-c", "echo silere-stubborn > /proc/self/comm; trap '' TERM; echo deaf; while sleep 0.1; do :; done"]
        stdout: SplitParser { onRead: stubborn.deaf = true }
    }

    Component { id: perimeterFactory; PerimeterProgress { width: 320; height: 100 } }

    Component {
        id: confirmButtonFactory
        ConfirmButton { label: "Probe confirm"; onConfirmed: root._confirmActions++ }
    }

    Component { id: sliderRowFactory; SliderRow { width: 320; label: "Probe slider"; glyph: "󰕰" } }

    Component {
        id: bluetoothDeviceFixture
        QtObject {
            property string address: "__silere_pairing_probe__"
            property string name: "Pairing probe"
            property string deviceName: name
            property string icon: ""
            property bool batteryAvailable: false
            property real battery: 0
            property bool paired: false
            property bool trusted: false
            property bool connected: false
            property bool pairing: true
            property int state: Bt.BluetoothDeviceState.Connecting
        }
    }

    Component {
        id: scrollListFactory
        ShellListView {
            width: 100; height: 96
            model: 20
            delegate: Rectangle { width: 100; height: 24 }
        }
    }

    Component { id: niriBackendFactory; CompositorNiri {} }
    Component { id: umbrielBackendFactory; CompositorUmbriel {} }

    Component {
        id: notificationSlotFactory
        QtObject { property real height: 0; property bool shouldLoad: true }
    }

    QtObject {
        id: stackLayoutProbe
        property var slots: []
        readonly property int count: slots.length
        property bool newestFirst: true
        readonly property var layout: StackLayout.measure(stackLayoutProbe, newestFirst)
        function itemAt(index: int): var { return slots[index] }
    }

    Component { id: supervisedProcessFactory; SupervisedProcess {} }
    Component { id: shellUpdateWidgetFactory; ShellUpdateWidget { screen: null } }
    property var _timeoutProbe: null
    property var _killProbe: null
    property var _orphanCheck: null
    property var _missingProbe: null
    property var _missingSupervised: null
    property int _missingExit: -1

    readonly property string _orphanPidFile:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp")
        + "/silere-bounded-orphan-" + Quickshell.processId

    function _checkWifiScanners(): void {
        let writes = 0
        const adapter = () => {
            let scanning = false
            return {
                type: Net.DeviceType.Wifi,
                get scannerEnabled() { return scanning },
                set scannerEnabled(value) { scanning = value; writes++ }
            }
        }
        const first = adapter()
        const wired = { type: Net.DeviceType.Wired, scannerEnabled: false }
        Network._applyScannerState([null, first, wired], true)
        root._check(first.scannerEnabled && !wired.scannerEnabled && writes === 1,
            "Wi-Fi discovery enables only Wi-Fi adapters")
        Network._applyScannerState([first, wired], true)
        root._check(writes === 1,
            "re-enumerating an unchanged adapter avoids a repeated scanner write")
        const second = adapter()
        Network._applyScannerState([first, second, wired], true)
        root._check(first.scannerEnabled && second.scannerEnabled && writes === 2,
            "a second Wi-Fi adapter joins ongoing discovery without restarting the first")
        const replacement = adapter()
        Network._applyScannerState([replacement, second], true)
        root._check(replacement.scannerEnabled && second.scannerEnabled && writes === 3,
            "a replacement Wi-Fi adapter inherits ongoing discovery")
        Network._applyScannerState([replacement, second, wired], false)
        root._check(!replacement.scannerEnabled && !second.scannerEnabled && writes === 5,
            "closing discovery stops every current Wi-Fi adapter")
        Network._applyScannerState([replacement, second], false)
        const closed = adapter()
        Network._applyScannerState([replacement, second, closed], false)
        root._check(writes === 5 && !closed.scannerEnabled,
            "enumeration with discovery closed leaves scanners stopped without writes")
    }

    function _checkDiscoveryRequests(): void {
        const requests = requestSetFactory.createObject(root)
        const first = {}
        const second = {}
        root._check(!requests.active && !requests.set(null, true) && !requests.set(first, false),
            "discovery demand ignores missing owners and unmatched releases")
        requests.set(first, true)
        root._check(requests.active && !requests.set(first, true),
            "a repeated open from one list does not add a second request")
        requests.set(second, true)
        requests.set(first, false)
        requests.set(first, false)
        root._check(requests.active,
            "closing or destroying an old list cannot release a replacement list's request")
        requests.set(second, false)
        root._check(!requests.active, "discovery demand stops when its last list releases it")
        requests.destroy()

        const scannerWas = Network._scannerWanted
        const bluetoothScanWas = Bluetooth._scanRequested
        const bluetoothErrorWas = Bluetooth.errorAddr
        const bluetoothKindWas = Bluetooth.errorKind
        const wifiErrorWas = Network.wifiError
        const wifiReasonWas = Network.wifiErrorReason
        for (const kind of ["Wifi", "Bluetooth", "Vpn"]) {
            const component = Qt.createComponent((kind === "Vpn" ? "modules/menu/" : "modules/menu/controls/") + kind + "List.qml")
            const oldList = component.status === Component.Ready
                ? component.createObject(barFixtureHost, { width: 320, open: false }) : null
            const newList = component.status === Component.Ready
                ? component.createObject(barFixtureHost, { width: 320, open: false }) : null
            root._check(oldList !== null && newList !== null, kind + " list handover fixtures build")
            if (oldList && newList) {
                // Seed demand without enabling real radios; exercise each list's actual teardown.
                const demand = kind === "Wifi" ? Network._scanRequests
                    : kind === "Bluetooth" ? Bluetooth._scanRequests : Vpn._requests
                demand.set(oldList, true)
                demand.set(newList, true)
                if (kind === "Wifi") Network._scannerWanted = true
                if (kind === "Bluetooth") {
                    Bluetooth._scanRequested = true
                    Bluetooth.errorAddr = "__handover__"
                    Bluetooth.errorKind = "pair"
                }
                oldList.destroy()
                discoveryClock.wait(1)
                root._check(demand.active
                        && (kind !== "Wifi" || Network._scannerWanted)
                        && (kind !== "Bluetooth" || (Bluetooth._scanRequested && Bluetooth.errorAddr === "__handover__"))
                        && (kind !== "Vpn" || Vpn.requested),
                    kind + " list destruction preserves its replacement's updates and state")
                newList.destroy()
                discoveryClock.wait(1)
                root._check(!demand.active
                        && (kind !== "Wifi" || !Network._scannerWanted)
                        && (kind !== "Bluetooth" || (!Bluetooth._scanRequested && Bluetooth.errorAddr === ""))
                        && (kind !== "Vpn" || !Vpn.requested),
                    kind + " list destruction releases the final request")
            } else {
                if (oldList) oldList.destroy()
                if (newList) newList.destroy()
            }
            component.destroy()
        }
        Network._scannerWanted = scannerWas
        const attempt = () => { Bluetooth._pendingAddr = "__attempt__"; Bluetooth._pendingKind = "pair" }
        Bluetooth._scanRequests.set(root, true)
        attempt()
        Bluetooth._failAttempt()
        const markedOpen = Bluetooth.errorAddr === "__attempt__" && Bluetooth._pendingAddr === ""
        attempt()
        Bluetooth.requestScan(root, false)
        root._check(markedOpen && Bluetooth._pendingAddr === "__attempt__" && Bluetooth.errorAddr === "",
            "closing the Bluetooth list leaves a pairing running, so it can still connect, and clears the old mark")
        Bluetooth._failAttempt()
        root._check(Bluetooth._pendingAddr === "" && Bluetooth.errorAddr === "",
            "one that fails with no list open leaves no mark for the next open")
        Bluetooth._scanRequested = bluetoothScanWas
        Bluetooth.errorAddr = bluetoothErrorWas
        Bluetooth.errorKind = bluetoothKindWas
        Network.wifiError = wifiErrorWas
        Network.wifiErrorReason = wifiReasonWas
    }

    function _checkSandboxWritesNoDevice(): void {
        // the probe runs as every test does, sandboxed and not a preview: nothing it drives may reach the desk's hardware
        root._check(Quickshell.env("SILERE_SANDBOX") === "1" && !SystemTools.preview && !SystemTools.writesDevices,
            "a sandboxed test shell writes no device: brightness, Wi-Fi, Bluetooth and power mode refuse its changes")
    }

    function _checkWifiDraft(): void {
        const motionWas = ShellSettings.reduceMotion
        const errorWas = Network.wifiError
        const reasonWas = Network.wifiErrorReason
        const scannerWas = Network._scannerWanted
        const connectingWas = Network.wifiConnecting
        ShellSettings.reduceMotion = true
        const component = Qt.createComponent("modules/menu/controls/WifiList.qml")
        const picker = component.status === Component.Ready
            ? component.createObject(root, { width: 320, open: true }) : null
        root._check(picker !== null, "the Wi-Fi picker builds for draft retention checks")
        if (picker) {
            const row = { ssid: "__silere_draft_probe__", label: "Draft probe", glyph: "",
                secured: true, psk: true, passwordless: false, profileOnly: false,
                active: false, known: false }
            picker._selected = row.ssid
            picker._networks = [row]
            picker._passwordDraft = "draft before scrolling"
            const list = root._findTrayNode(picker, item => typeof item.positionViewAtIndex === "function")
            if (list) list.forceLayout()
            let entry = root._findTrayNode(picker, item => item.index === 0 && item._sel === true)
            let input = root._findTrayNode(entry, item => item.echoMode === TextInput.Password)
            root._check(input !== null && input.text === "draft before scrolling",
                "the selected Wi-Fi row displays its picker's password draft")
            if (input) {
                input.clear()
                input.insert(0, "typed draft")
                root._check(picker._passwordDraft === "typed draft",
                    "editing a Wi-Fi password updates the draft outside its delegate")
            }
            picker._networks = []
            if (list) list.forceLayout()
            picker._networks = [Object.assign({}, row)]
            if (list) list.forceLayout()
            entry = root._findTrayNode(picker, item => item.index === 0 && item._sel === true)
            input = root._findTrayNode(entry, item => item.echoMode === TextInput.Password)
            root._check(input !== null && input.text === "typed draft",
                "recreating a scrolled Wi-Fi row restores the typed password")
            const reveal = root._findTrayNode(entry, item => item.Accessible.name === "Show Wi-Fi password")
            root._check(reveal !== null, "the Wi-Fi password field offers an accessible reveal control")
            if (reveal && input) {
                reveal.Accessible.pressAction()
                root._check(input.echoMode === TextInput.Normal && input.text === "typed draft"
                        && picker._passwordVisible && reveal.Accessible.checked,
                    "revealing a Wi-Fi password preserves its draft and reports its state")
                reveal.Accessible.pressAction()
                root._check(input.echoMode === TextInput.Password && !picker._passwordVisible,
                    "the Wi-Fi password can be masked again")
                Network.wifiConnecting = row.ssid
                reveal.Accessible.pressAction()
                root._check(input.readOnly && !picker._passwordVisible,
                    "an in-progress Wi-Fi connection freezes password edits and revelation")
                Network.wifiConnecting = ""
                picker._selected = row.ssid
                picker._networks = [row]
                if (list) list.forceLayout()
                entry = root._findTrayNode(picker, item => item.index === 0 && item._sel === true)
                picker._passwordDraft = "typed draft"
                picker._passwordVisible = true
            }
            Network.wifiError = row.ssid
            root._check(picker._passwordDraft === "" && !picker._passwordVisible,
                "a failed Wi-Fi attempt clears and remasks its selected password draft")
            picker._passwordDraft = "another draft"
            picker._selected = "another network"
            root._check(picker._passwordDraft === "",
                "selecting another Wi-Fi network clears the previous password draft")
            picker._passwordDraft = "new network draft"
            if (entry) entry._submitPassword()
            root._check(picker._passwordDraft === "new network draft",
                "a stale Wi-Fi row cannot consume another network's password draft")
            picker._passwordDraft = "closing draft"
            picker.open = false
            root._check(picker._passwordDraft === "" && picker._selected === "",
                "closing the Wi-Fi picker clears both its draft and selection")
            picker._networks = [row]
            const rows = root._findTrayNode(picker, item => typeof item.positionViewAtIndex === "function")
            root._check(rows !== null && rows.count === 1,
                "a closed Wi-Fi picker keeps its rows drawn: Home unloads it once its fold ends, not before")
            // a saved network whose key is refused opens its field by itself, unless another one is being typed into
            picker.open = true
            picker._networks = [Object.assign({}, row, { known: true })]
            rows.forceLayout()
            Network.wifiError = row.ssid
            Network.wifiKeyAsked("somewhere else")
            const ignored = picker._selected === ""
            Network.wifiKeyAsked(row.ssid)
            root._check(ignored && picker._selected === row.ssid && picker._askedFor === "",
                "a refused saved key opens that network's password field")
            picker._selected = "being typed"
            Network.wifiKeyAsked(row.ssid)
            root._check(picker._selected === "being typed", "a refused key never closes a field being typed into")
            picker._selected = ""
            Network.wifiError = ""
            picker.open = false
            // an enterprise network the shell can't collect credentials for: a dead row only where no editor can set it up
            const toolsWas = SystemTools._tools
            const enterprise = Object.assign({}, row, { ssid: "__silere_eap_probe__", psk: false, profileOnly: true })
            const eapRow = () => {
                if (rows) rows.forceLayout()
                const at = root._findTrayNode(picker, item => item.index === 0 && item.modelData?.ssid === enterprise.ssid)
                return root._findTrayNode(at, item => typeof item._activate === "function")
            }
            picker.open = true
            picker._networks = [enterprise]
            SystemTools._tools = Object.assign({}, toolsWas, { "nm-connection-editor": false, nmtui: false })
            let eap = eapRow()
            root._check(eap !== null && eap.status === "Not supported" && !eap.interactive,
                "an unknown enterprise network reads Not supported with no network editor to set it up")
            SystemTools._tools = Object.assign({}, toolsWas, { "nm-connection-editor": true })
            eap = eapRow()
            root._check(eap !== null && eap.status === "Set up" && eap.interactive,
                "an unknown enterprise network offers the network editor that can set it up")
            SystemTools._tools = toolsWas
            picker.destroy()
        }
        component.destroy()
        if (scannerWas) Network.scanWifi()
        Network.wifiError = errorWas
        Network.wifiErrorReason = reasonWas
        Network.wifiConnecting = connectingWas
        ShellSettings.reduceMotion = motionWas
    }

    function _checkConnectivityBarActions(): void {
        const was = { open: MenuState.open, tab: MenuState.activeTab, previous: MenuState.previousTab,
            anchor: MenuState.anchorSource, x: MenuState.anchorX, screen: MenuState.triggerScreen }
        const screen = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        const wifiWas = Network.wifiEnabled
        const btWas = Bluetooth.enabled
        // each opens its own dropdown of that kind
        const targets = { NetworkWidget: "network", BluetoothWidget: "bt", BrightnessWidget: "brightness",
            BatteryWidget: "battery", SystemWidget: "system", UpdatesWidget: "updates" }
        for (const name of Object.keys(targets)) {
            const what = targets[name]
            const component = Qt.createComponent("modules/bar/widgets/" + name + ".qml")
            const widget = component.status === Component.Ready
                ? component.createObject(barFixtureHost, { screen: screen }) : null
            root._check(widget !== null && widget.interactive === widget.show,
                name + " offers its click whenever its status is shown")
            if (widget && name === "BatteryWidget")
                root._check(widget.restText(false, "58%", "") === "" && widget.restText(true, "58%", "") === "58%"
                        && widget.restText(false, "58%", "31m") === "58% · 31m",
                    "the battery shows its time left at rest once it is short, with or without values on hover")
            if (widget) {
                // exercise routing without requiring physical devices in CI
                widget.interactive = true
                widget.collapsed = false
                widget.visible = true
                MenuState.close()
                ControlPopupState.close()
                MenuState.selectTab(MenuState.settingsTab)
                widget.Accessible.pressAction()
                root._check(ControlPopupState.open && ControlPopupState.kind === what && !MenuState.open
                        && ControlPopupState.anchorSource === widget && ControlPopupState.triggerScreen === screen
                        && Network.wifiEnabled === wifiWas && Bluetooth.enabled === btWas,
                    name + " drops down its own controls on its own screen without changing either radio")
                widget.Accessible.pressAction()
                root._check(!ControlPopupState.open, name + " closes its dropdown on a second click")
                widget.barActive = false
                widget.activated()
                root._check(!MenuState.open && !ControlPopupState.open, name + " rejects activation while its bar is inactive")
                widget.barActive = true
                widget.visible = false
                widget.activated()
                root._check(!MenuState.open && !ControlPopupState.open, name + " rejects activation after it is hidden")
                widget.destroy()
            }
            component.destroy()
        }
        // the pill's right-click goes to the app Home's own "settings" rows open, and is offered only where one is installed
        const secondTools = SystemTools._tools
        const owners = { NetworkWidget: "nm-connection-editor", BluetoothWidget: "blueman-manager", SystemWidget: "missioncenter" }
        for (const name of Object.keys(owners)) {
            const component = Qt.createComponent("modules/bar/widgets/" + name + ".qml")
            const widget = component.status === Component.Ready ? component.createObject(barFixtureHost, { screen: screen }) : null
            SystemTools._tools = {}
            const without = widget !== null && !widget.hasSecondary
            SystemTools._tools = { [owners[name]]: true }
            root._check(without && widget.hasSecondary,
                name + " offers its right-click only where " + owners[name] + " is installed")
            if (widget) widget.destroy()
            component.destroy()
        }
        SystemTools._tools = secondTools
        const netComponent = Qt.createComponent("modules/bar/widgets/NetworkWidget.qml")
        const net = netComponent.status === Component.Ready ? netComponent.createObject(barFixtureHost, { screen: screen }) : null
        root._check(net !== null && ["Wired connection 1", "Ethernet", "eth0", "enp2s0", "eno1", "ens3", "enx00e04c680001",
                "end0", "enP1p1s0", "enxaabbccddeeff"].every(n => Network.genericWiredName(n))
                && !["Home LAN", "Office", "en", "eth", "Endpoint", "Ensuite"].some(n => Network.genericWiredName(n)),
            "the network pill says Wired for default profile and interface names, and keeps a name someone chose")
        root._check(Network.radioOffFor(true, false, false, true) && Network.radioOffFor(true, true, true, true)
                && !Network.radioOffFor(true, false, false, false) && !Network.radioOffFor(false, false, false, true)
                && !Network.radioOffFor(true, true, false, true),
            "a lost cable under a switched-off Wi-Fi radio still reads as a lost connection; Wi-Fi switched off does not")
        if (net) net.destroy()
        netComponent.destroy()
        const btComponent = Qt.createComponent("modules/bar/widgets/BluetoothWidget.qml")
        const bt = btComponent.status === Component.Ready ? btComponent.createObject(barFixtureHost, { screen: screen }) : null
        root._check(bt !== null && bt.restText(false, 64) === "64%" && bt.restText(false, 0) === "0%"
                && bt.restText(true, 64) === "" && bt.restText(false, -1) === ""
                && bt.restText(true, SystemAlerts.btLowPct) === SystemAlerts.btLowPct + "%" && bt.restText(true, -1) === "",
            "with values shown at rest, Bluetooth reads one device's charge beside its glyph; a hover-only bar shows only a low one")
        root._check(bt !== null && bt.lowCharge(SystemAlerts.btLowPct) && !bt.lowCharge(SystemAlerts.btLowPct + 1)
                && !bt.lowCharge(-1),
            "a Bluetooth device's glyph warns from the charge its low-battery alert fires at")
        if (bt) bt.destroy()
        btComponent.destroy()
        const volComponent = Qt.createComponent("modules/bar/widgets/Volume.qml")
        const vol = volComponent.status === Component.Ready ? volComponent.createObject(barFixtureHost) : null
        root._check(vol !== null && vol.outputLow(SystemAlerts.btLowPct) && !vol.outputLow(SystemAlerts.btLowPct + 1)
                && !vol.outputLow(-1),
            "the volume glyph warns from the same mark when its output is a Bluetooth device")
        if (vol) vol.destroy()
        volComponent.destroy()
        const audioWidgets = ["Volume", "MicWidget"].map(name =>
            Qt.createComponent("modules/bar/widgets/" + name + ".qml").createObject(barFixtureHost,
                { collapsed: false, visible: true, hoverActive: true }))
        const audioWas = Audio._profilePresentation
        Audio._profilePresentation = { ready: true, micReady: true, muted: true, micMuted: true,
            volume: 0, micVolume: 0, effectiveVolume: 0.43, micEffectiveVolume: 0.62,
            name: "Probe speakers", sourceName: "Probe microphone" }
        const mutedDetails = audioWidgets.every(widget => widget.text.split(" · ")[0] === "Muted")
        Audio._profilePresentation = Object.assign({}, Audio._profilePresentation,
            { muted: false, micMuted: false, volume: 0, micVolume: 0 })
        root._check(mutedDetails && audioWidgets.every(widget => widget.text.split(" · ")[0] === "0%"),
            "speaker and microphone hover distinguish a muted control from an unmuted zero level")
        const valuesWas = { hover: ShellSettings.valuesOnHover, bar: ShellSettings.hoverLevelBar }
        ShellSettings.valuesOnHover = true
        ShellSettings.hoverLevelBar = true
        const hoveredReadings = audioWidgets.every(widget => !widget.levelVisible && widget.text.length > 0)
        Audio._profilePresentation = Object.assign({}, Audio._profilePresentation, { muted: true })
        const closingTexts = []
        audioWidgets[0].textChanged.connect(() => closingTexts.push(audioWidgets[0].text))
        audioWidgets.forEach(widget => widget.hoverActive = false)
        root._check(hoveredReadings && audioWidgets.every(widget => widget.levelVisible && widget.text === "")
                && closingTexts.length === 1 && closingTexts[0] === "",
            "values on hover: a level bar at rest, the reading on hover, a muted volume closing straight to its glyph")
        ShellSettings.valuesOnHover = false
        root._check(audioWidgets.every(widget => !widget.levelVisible && widget.text.length > 0),
            "values shown at rest: the reading and no level bar")
        ShellSettings.valuesOnHover = valuesWas.hover
        ShellSettings.hoverLevelBar = valuesWas.bar
        Audio._profilePresentation = audioWas
        audioWidgets.forEach(widget => widget.destroy())
        MenuState.selectTab(was.tab)
        MenuState._previousTab = was.previous
        if (was.open) MenuState.openAt(was.x, was.screen, was.anchor)
    }

    function _checkEndProcess(): void {
        // the offer comes with the second reading, two seconds on, and a busy machine skips one now and then
        const settled = test => { for (let i = 0; i < 200 && !test(); i++) discoveryClock.wait(50); return test() }
        SysInfo.requestProcesses(root, true)
        stubborn.running = true
        settled(() => stubborn.deaf)
        const row = { key: "silere-stubborn", endable: true, pids: [stubborn.processId] }
        SysInfo.endProcesses(row, false)
        const told = settled(() => SysInfo.ending === row.key) && SysInfo.endAsked === ""
        root._check(told && settled(() => SysInfo.endAsked === row.key) && SysInfo.ending === "",
            "a program asked to close is offered the forced stop only once it is still running a moment later")
        SysInfo.endProcesses(row, true)
        root._check(settled(() => !stubborn.running && SysInfo.endAsked === ""),
            "the forced stop ends it, and the next program of that name starts with a plain End")
        SysInfo.requestProcesses(root, false)
    }

    function _checkBrightnessChoices(): void {
        const labels = list => Brightness.choicesFor(list.map(name => ({ name: name, type: "raw" })))
            .map(c => c.label).join("|")
        root._check(labels(["amdgpu_bl2", "nvidia_0"]) === "Automatic|AMD graphics|NVIDIA graphics"
                && labels(["ddcci5"]) === "Automatic|External display"
                && labels(["weird_bl"]) === "Automatic|weird_bl",
            "backlight choices read as the hardware they drive")
        root._check(labels(["acpi_video0", "acpi_video1", "intel_backlight"])
                === "Automatic|acpi_video0|acpi_video1|Intel graphics",
            "two backlights of one kind keep their own names")
        const names = raw => Brightness.parseDevices(raw).map(d => d.name).join("|")
        root._check(names("amdgpu_bl2\traw\t65535\t0\nnvidia_0\traw\t100\t1\n") === "amdgpu_bl2"
                && names("amdgpu_bl1\traw\t255\t1\nnvidia_0\traw\t100\t0\n") === "nvidia_0"
                && names("amdgpu_bl2\traw\t65535\t1\nnvidia_0\traw\t100\t1\n") === "amdgpu_bl2|nvidia_0"
                && names("acpi_video0\tfirmware\t15\nbad name\traw\t9\t0\nzero\traw\t0\t0\n") === "acpi_video0",
            "a backlight whose panel is disconnected is not offered unless every backlight is")
        root._check(Brightness.parseDevices("amdgpu_bl1\traw\t255\t0\t1\n")[0].panel
                && !Brightness.parseDevices("ddcci5\traw\t100\t0\t0\n")[0].panel
                && Brightness.panelOffFor(true, ["DP-1"]) && !Brightness.panelOffFor(true, ["DP-1", "eDP-1"])
                && !Brightness.panelOffFor(false, ["DP-1"]) && !Brightness.panelOffFor(true, [])
                && !Brightness.panelOffFor(true, ["WAYLAND-1"]),
            "with the lid closed on a docked laptop, brightness is the monitor's, never the hidden panel's")
    }

    function _checkBluetoothRowRelease(): void {
        const connecting = Bt.BluetoothDeviceState.Connecting
        const disconnecting = Bt.BluetoothDeviceState.Disconnecting
        const connected = Bt.BluetoothDeviceState.Connected
        root._check(Bluetooth.deviceBusy(connecting, false, false)
                && Bluetooth.deviceBusy(disconnecting, false, false)
                && !Bluetooth.deviceBusy(connected, false, false),
            "a Bluetooth row is busy only while its device is changing state")
        root._check(!Bluetooth.deviceBusy(connecting, false, true),
            "a timed-out Bluetooth attempt releases its row even if the device still says connecting")
        root._check(!Bluetooth.deviceBusy(connecting, true, false),
            "a pairing row stays usable so it can be cancelled")
        const charged = (name, battery, connected) => ({ name: name, connected: connected, batteryAvailable: battery >= 0, battery: battery / 100 })
        root._check(Bluetooth.connectedText([charged("Headphones", 64, true), charged("Mouse", -1, true), charged("Speaker", 90, false)])
                    === "Headphones 64%, Mouse"
                && Bluetooth.connectedText([charged("Headphones", 64, true)]) === "Headphones · 64%"
                && Bluetooth.connectedText([charged("Speaker", 90, false)]) === "Not connected",
            "Bluetooth's line names every connected device with its charge")
        const dev = (name, paired, connected, pairing) => ({ address: "4E:5B:85:24:93:E7",
            deviceName: name, paired: paired, connected: connected, pairing: pairing })
        root._check(!Bluetooth.listed(dev("", false, false, false))
                && !Bluetooth.listed(dev("4E-5B-85-24-93-E7", false, false, false))
                && Bluetooth.listed(dev("Desk Speaker", false, false, false)),
            "the Bluetooth picker leaves out an unpaired device known only by its address")
        root._check(Bluetooth.listed(dev("", true, false, false))
                && Bluetooth.listed(dev("", false, true, false))
                && Bluetooth.listed(dev("", false, false, true)),
            "a nameless device stays listed while paired, connected or pairing")
    }

    // the CPU list stood by memory until its second read, and its rows changed places 300 ms after they showed
    function _checkProcessOrderWaits(): void {
        const was = [SysInfo.processesByCpu, SysInfo.processesByMemory]
        const row = (name, cpu) => ({ key: name, name: name, owner: "", cpu: cpu, memKb: 1000, count: 1, pids: [1], endable: true, appId: "" })
        const list = Qt.createComponent("modules/menu/ProcessList.qml")
            .createObject(root, { width: 320, active: false })
        const slots = () => Array.prototype.filter.call(list.children, item => item.row !== undefined)
        const reads = cpu => { SysInfo.processesByCpu = ["a", "b", "c", "d", "e"].map(name => row(name, cpu)) }
        SysInfo.processesByCpu = []
        const empty = slots().length
        reads(-1)
        const waiting = slots(), hidden = waiting.length === 5 && waiting.every(slot => !slot.enabled)
        reads(0.1)
        const shown = slots()
        root._check(empty === 5 && hidden && shown.length === 5 && shown.every((slot, i) => slot === waiting[i] && slot.enabled),
            "the processes by CPU keep their room and show once there is an order to show")
        reads(-1)
        list.sortBy = "memory"
        SysInfo.processesByMemory = []
        const held = slots().length === 5 && !slots()[0].enabled
        SysInfo.processesByMemory = [row("a", -1)]
        root._check(held && slots().length === 1 && slots()[0].enabled, "the processes by memory show with the first read")
        list.destroy()
        SysInfo.processesByCpu = was[0]
        SysInfo.processesByMemory = was[1]
    }

    function _checkAppHandoffs(): void {
        const toolsWas = SystemTools._tools
        SystemTools._tools = { kitty: true, btop: true, nmtui: true }
        root._check(Settings.systemMonitorCommand.join(" ") === "kitty btop"
                && Settings.networkSettingsCommand.join(" ") === "kitty nmtui",
            "without xdg-terminal-exec a terminal app opens in the first common terminal found")
        SystemTools._tools = { "xdg-terminal-exec": true, kitty: true, htop: true, missioncenter: true }
        root._check(Settings.systemMonitorCommand.join(" ") === "missioncenter"
                && Settings.inTerminal(["htop"]).join(" ") === "xdg-terminal-exec htop",
            "a desktop system monitor wins, and xdg-terminal-exec keeps the user's own terminal")
        SystemTools._tools = { btop: true }
        root._check(Settings.systemMonitorCommand.length === 0 && Settings.inTerminal(["btop"]).length === 0,
            "a terminal monitor with no terminal to host it offers no action")
        SystemTools._tools = toolsWas
    }

    function _checkInputRecovery(): void {
        const lookup = InputState._capsLookup
        const was = { enabled: ShellSettings.barShowKeyboard, command: lookup.command.slice(),
            path: InputState._capsPath, caps: InputState.capsLock, failures: InputState._capsFailures }
        const settle = function() {
            const deadline = Date.now() + 3000
            while (lookup.running && Date.now() < deadline) discoveryClock.wait(10)
        }
        ShellSettings.barShowKeyboard = false
        settle()
        lookup.command = ["/nonexistent/silere-probe-caps-lookup"]
        InputState._capsPath = ""
        InputState._capsFailures = 0
        ShellSettings.barShowKeyboard = true
        settle()
        root._check(!lookup.running && InputState._capsFailures === 1
                && InputState._capsRetry.running && InputState._capsRetry.interval === 5000,
            "a missing Caps Lock sensor schedules rediscovery without opening the menu")
        InputState._capsRetry.triggered()
        settle()
        root._check(!lookup.running && InputState._capsFailures === 2
                && InputState._capsRetry.running && InputState._capsRetry.interval === 10000,
            "a failed Caps Lock retry backs off instead of continuously spawning discovery")
        InputState._capsFailures = 5
        root._check(InputState._capsRetry.interval === 60000,
            "Caps Lock discovery retries stay bounded to one minute")
        InputState._capsPath = "/sys/class/leds/silere-probe::capslock/brightness"
        InputState.capsLock = true
        InputState._capsReadFailed()
        root._check(!InputState.capsAvailable && !InputState.capsLock && InputState._capsRetry.running,
            "an unplugged Caps Lock sensor clears its stale state and resumes discovery")
        const overviewWas = OverviewState._hyprActive
        OverviewState._hyprActive = true
        const overviewQuiet = OverviewState.active && !InputState._wanted && !InputState._capsRetry.running
        OverviewState._hyprActive = overviewWas
        settle()
        root._check(overviewQuiet && InputState._wanted && InputState._capsRetry.running,
            "the Caps Lock light is not read while the overview hides the bar, as the bar's other readings are not")
        ShellSettings.barShowKeyboard = false
        InputState.refreshCaps()
        root._check(!lookup.running && !InputState._capsRetry.running,
            "a hidden keyboard widget stops discovery retries and ignores refresh requests")
        InputState._capsPath = "/sys/class/leds/silere-probe::capslock/brightness"
        InputState.capsLock = true
        InputState._capsReadFailed()
        root._check(InputState.capsAvailable && InputState.capsLock,
            "a read invalidated while the widget is hidden preserves its cached keyboard path")
        lookup.command = was.command
        InputState._capsPath = was.path
        InputState.capsLock = was.caps
        InputState._capsFailures = was.failures
        ShellSettings.barShowKeyboard = was.enabled

        const codesWas = InputState._layoutCodes
        InputState._layoutCodes = ({})
        root._check(InputState.shortLabel("French") === "FR" && InputState.shortLabel("Ukrainian") === "UK",
            "without the xkb registry, layout labels come from the language name")
        InputState._layoutCodes = InputState.layoutCodesFrom("! model\n  pc105           Generic 105-key PC\n\n"
            + "! layout\n  us              English (US)\n  ee              Estonian\n  ua              Ukrainian\n\n"
            + "! variant\n  intl            us: English (US, intl., with dead keys)\n  us              ba: Bosnian (US)\n\n"
            + "! option\n  grp             Switching to another layout\n")
        root._check(InputState.shortLabel("Ukrainian") === "UA" && InputState.shortLabel("Estonian") === "EE"
                && InputState.shortLabel("English (US, intl., with dead keys)") === "US"
                && InputState.shortLabel("Bosnian (US)") === "BA"
                && InputState.shortLabel("Generic 105-key PC") === "GE"
                && InputState.shortLabel("constructor") === "CO",
            "layout labels use the xkb code of the layout or variant, never a model, option or prototype name")
        root._check(InputState.duplicateMark(["us", "us(intl)"], "English (US, intl., with dead keys)") === "₂"
                && InputState.duplicateMark(["us", "us(intl)"], "English (US)") === "₁"
                && InputState.duplicateMark(["English (US)", "English (US, intl., with dead keys)"], "English (US)") === "₁"
                && InputState.duplicateMark(["us", "ee"], "English (US)") === ""
                && InputState.duplicateMark([], "English (US)") === "",
            "two layouts of one language are told apart by their place, from Hyprland's codes or niri's names; others get no mark")
        root._check(InputState.layoutName("us(intl)") === "English (US, intl., with dead keys)"
                && InputState.layoutName("Estonian") === "Estonian" && InputState.layoutName("custom") === "custom",
            "the layout picker expands XKB codes and keeps names supplied by the compositor")
        InputState._layoutCodes = codesWas
    }

    function _checkAwakeApps(): void {
        const held = AwakeApps.names([{ class: "Player", inhibitingIdle: true }, { class: "Editor", inhibitingIdle: false },
                { class: "steam_app_1", title: "Some Game", inhibitingIdle: true }, { class: "Player", inhibitingIdle: true }],
            [["sleep", "Radio", "turn off the radio", "delay", 0, 1], ["idle:sleep", "Movie Box", "playing", "block", 1000, 2],
                ["shutdown", "Installer", "writing", "block", 0, 3], ["handle-lid-switch", "Dock", "docked", "block", 0, 4]])
        root._check(held.join() === "Player,Some Game,Movie Box" && AwakeApps.names(null, undefined).length === 0,
            "Keep Awake names each program that holds the screen or sleep once, not one that only delays it: " + held.join())
    }

    function _checkDefaultApps(): void {
        const read = Mime.parse("[MIME Cache]\nimage/png=viewer.desktop;browser.desktop;\nimage/avif=viewer.desktop;\n"
            + "image/x-xcf=editor.desktop;\ntext/plain=edit.desktop;\ntext/html=browser.desktop;edit.desktop;\n"
            + "text/x-python=edit.desktop;\napplication/zip=ark.desktop;\napplication/x-xz-compressed-tar=ark.desktop;\n"
            + "application/x-yaml=ark.desktop;\nimage/png=browser.desktop;-x.desktop;../a/b.desktop;other;\n"
            + "@image/png viewer.desktop\n@inode/directory \n")
        const types = (id, app) => Mime.typesFor(Mime.kind(id), app, read.apps).sort().join(" ")
        root._check(read.apps["image/png"].join(" ") === "viewer.desktop browser.desktop",
            "apps claiming a type merge across folders, each once, and nothing that could pass for an option or a path")
        root._check(read.current["image/png"] === "viewer.desktop" && read.current["inode/directory"] === "",
            "what opens a type now reads back, or as empty where nothing does")
        root._check(types("images", "viewer.desktop") === "image/avif image/png"
                && types("images", "browser.desktop") === "image/png",
            "a pick covers every type of its kind the app says it opens, and none it does not")
        root._check(types("text", "edit.desktop") === "text/plain text/x-python"
                && types("browser", "browser.desktop") === "text/html"
                && types("archives", "ark.desktop") === "application/x-xz-compressed-tar application/zip",
            "a text editor does not take web pages, and archives take only archive types")
        root._check(Mime.kinds.every(kind => kind.covers.test(kind.probe)),
            "every kind covers the type that stands for it")
    }

    function _checkBluetoothPairing(): void {
        const component = Qt.createComponent("modules/menu/controls/BluetoothList.qml")
        const picker = component.status === Component.Ready
            ? component.createObject(root, { width: 320 }) : null
        const device = bluetoothDeviceFixture.createObject(root)
        root._check(picker !== null, "the Bluetooth picker builds for pairing cancellation checks")
        if (picker) {
            const list = root._findTrayNode(picker, item => item.objectName === "bluetooth-devices")
            if (list) {
                list.visible = true
                list.model = [device]
                list.forceLayout()
            }
            const row = root._findTrayNode(picker, item => item.modelData === device)
            root._check(row !== null, "a pairing Bluetooth device creates an actionable row")
            if (row) {
                let actions = 0
                row.triggered.connect(() => actions++)
                const shown = [row.status]
                for (let i = 0; i < 2; i++) { row.Accessible.pressAction(); shown.push(row.status) }
                picker._confirm.armedAtMs -= 1000
                row.Accessible.pressAction()
                shown.push(row.status)
                root._check(shown.join(" ") === "Pairing… Cancel? Cancel? Pairing…" && !row.busy && actions === 3,
                    "a device that is pairing says so, and a click asks before one more calls it off, a double click not (" + shown.join(" ") + ")")
                device.pairing = false
                row.Accessible.pressAction()
                root._check(row.busy && actions === 3,
                    "an ordinary Bluetooth connection still blocks repeat actions")
            }
            picker.destroy()
        }
        device.destroy()
        component.destroy()
        const bonded = bluetoothDeviceFixture.createObject(root, {
            paired: true, connected: true, pairing: false, state: -1 })
        const stranger = bluetoothDeviceFixture.createObject(root, {
            paired: false, connected: true, pairing: false, state: -1 })
        Bluetooth._trustDevice(bonded, false)
        Bluetooth._trustDevice(stranger, false)
        root._check(bonded.trusted && !stranger.trusted,
            "a successful connect trusts a paired device so it can reconnect by itself, never an unpaired one")
        const elsewhere = bluetoothDeviceFixture.createObject(root, {
            paired: true, connected: true, pairing: false, state: -1 })
        const idle = bluetoothDeviceFixture.createObject(root, {
            paired: true, connected: false, pairing: false, state: -1 })
        stranger.trusted = false
        Bluetooth._trustConnected([elsewhere, idle, stranger, null])
        root._check(elsewhere.trusted && !idle.trusted && !stranger.trusted,
            "a paired device connected by another tool is trusted, a disconnected or unpaired one is not")
        elsewhere.destroy()
        idle.destroy()
        bonded.destroy()
        stranger.destroy()

        const focusComponent = Qt.createComponent("modules/menu/controls/BluetoothList.qml")
        const keyHost = keyboardFixtureFactory.createObject(root)
        const focusPicker = focusComponent.createObject(keyHost.contentItem, { width: 320 })
        const named = (address, connected) => bluetoothDeviceFixture.createObject(root, {
            address: address, name: address, pairing: false, paired: true, connected: connected, state: -1 })
        const headset = named("headset", true), mouse = named("mouse", false), speaker = named("speaker", false)
        keyHost.requestActivate()
        keyHost.input.wait(80)
        const focusedDevice = () => {
            for (let item = keyHost.activeFocusItem; item; item = item.parent) if (item.modelData) return item.modelData.address
            return ""
        }
        const deviceList = root._findTrayNode(focusPicker, item => item.objectName === "bluetooth-devices")
        const showDevices = devices => { deviceList.source = devices }
        const focusOn = index => {
            deviceList.currentIndex = index
            deviceList.forceLayout()
            deviceList.currentItem.forceActiveFocus(Qt.TabFocusReason)
        }
        deviceList.visible = true
        showDevices([headset, mouse])
        focusOn(1)
        const focusStart = focusedDevice()
        showDevices([headset, speaker, mouse])
        const focusFound = focusedDevice()
        showDevices([mouse, headset, speaker])
        const focusMoved = focusedDevice()
        showDevices([headset, mouse])
        focusOn(1)
        showDevices([headset, speaker])
        root._check(focusStart === "mouse" && focusFound === "mouse" && focusMoved === "mouse"
                && focusedDevice() === "speaker",
            "a Bluetooth row keeps keyboard focus as devices appear or re-sort, and a vanished one hands it to the nearest row ("
                + [focusStart, focusFound, focusMoved, focusedDevice()].join(", ") + ")")
        showDevices([headset, mouse])
        focusOn(1)
        const holdsMouse = () => focusedDevice() === "mouse" && deviceList.currentItem.Accessible.focusable
        keyHost.input.keyClick(Qt.Key_Return)
        mouse.state = Bt.BluetoothDeviceState.Connecting
        const connectingHeld = holdsMouse()
        showDevices([headset, speaker, mouse])
        keyHost.input.wait(1)
        const rebuiltHeld = holdsMouse()
        mouse.state = -1
        const settledHeld = holdsMouse()
        const below = deviceList.rows.map(d => d.address).join()
        keyHost.input.keyClick(Qt.Key_Down)
        keyHost.input.wait(20)
        root._check(connectingHeld && rebuiltHeld && settledHeld && below === "headset,mouse,speaker" && focusedDevice() === "speaker",
            "a device connecting after Enter keeps a working keyboard focus while another device appears below it and once it connects ("
                + [connectingHeld, rebuiltHeld, settledHeld, focusedDevice()].join(", ") + ")")
        focusPicker.destroy()
        keyHost.destroy()
        focusComponent.destroy()
        headset.destroy()
        mouse.destroy()
        speaker.destroy()
    }

    function _checkConnectivityConfirmations(): void {
        const device = bluetoothDeviceFixture.createObject(root, {
            pairing: false, paired: true, connected: true, state: -1
        })
        const cases = [
            { name: "Wi-Fi", path: "modules/menu/controls/WifiList.qml", identity: "__silere_confirmation_probe__" },
            { name: "Bluetooth", path: "modules/menu/controls/BluetoothList.qml", identity: device.address }
        ]
        for (const test of cases) {
            const component = Qt.createComponent(test.path)
            const picker = component.status === Component.Ready
                ? component.createObject(root, { width: 320 }) : null
            root._check(picker !== null, test.name + " builds for confirmation deadline checks")
            if (picker) {
                const list = root._findTrayNode(picker, item => test.name === "Bluetooth"
                    ? item.objectName === "bluetooth-devices"
                    : item.model !== undefined && typeof item.forceLayout === "function")
                for (const disconnect of [true, false]) {
                    device.connected = disconnect
                    const entry = test.name === "Bluetooth" ? device : {
                        ssid: test.identity, label: "Confirmation probe", glyph: "",
                        secured: true, psk: true, passwordless: false, profileOnly: false,
                        active: disconnect, known: true
                    }
                    list.visible = true
                    list.model = [entry]
                    list.forceLayout()
                    const row = root._findTrayNode(picker, item => typeof item._forgetTap === "function")
                    root._check(row !== null, test.name + " creates its confirmation row")
                    if (!row) continue
                    const arm = picker._confirm
                    const key = (disconnect ? "disconnect:" : "forget:") + test.identity
                    const request = () => disconnect ? row._activate() : row._forgetTap()
                    const label = test.name + (disconnect ? " disconnect" : " forget")
                    request()
                    request()
                    root._check(arm.key === key,
                        label + " arms and rejects an immediate double-click")
                    for (const offset of [-3001, 1000]) {
                        arm.armedAtMs = Date.now() + offset
                        request()
                        root._check(arm.key === key
                                && arm.armedAtMs <= Date.now()
                                && Date.now() - arm.armedAtMs < Metrics.confirmGuardMs,
                            label + " rearms an expired or future-dated confirmation without running its action")
                    }
                    arm.armedAtMs = Date.now() - Metrics.confirmGuardMs - 1
                    const fired = arm.press(key)
                    root._check(fired && arm.key === "",
                        label + " runs on a second press inside the window and disarms")
                    if (test.name === "Bluetooth") {
                        arm.press(key)
                        Bluetooth.adapterChanged()
                        root._check(arm.key === "", label + " clears when its Bluetooth controller changes")
                        arm.clear()
                    }
                    if (disconnect) continue
                    const keyHost = keyboardFixtureFactory.createObject(root)
                    const pickerParent = picker.parent
                    picker.parent = keyHost.contentItem
                    keyHost.requestActivate()
                    keyHost.input.wait(80)
                    row.forceActiveFocus(Qt.TabFocusReason)
                    keyHost.input.keyClick(Qt.Key_Delete)
                    root._check(arm.key === key, label + " arms from the Delete key")
                    arm.clear()
                    // the row itself stays out of it: a tap on it would reach the real radio
                    const forgets = row.data.filter(item => item instanceof TapHandler && (item.acceptedButtons & Qt.RightButton))
                    root._check(forgets.length === 1 && !(forgets[0].acceptedDevices & PointerDevice.TouchScreen),
                        label + " is the mouse's right click, not a finger's tap, which has no button")
                    picker.parent = pickerParent
                    keyHost.destroy()
                }
                picker.destroy()
            }
            component.destroy()
        }
        device.destroy()
    }

    function _checksRailScrollAndMic(): void {
        root._check(MenuState.adjacentTab(MenuState.homeTab, false, 1) === MenuState.recentTab
                && MenuState.adjacentTab(MenuState.recentTab, false, 1) === MenuState.homeTab
                && MenuState.adjacentTab(MenuState.homeTab, false, -1) === MenuState.recentTab
                && MenuState.adjacentTab(MenuState.recentTab, true, 1) === MenuState.mediaTab
                && MenuState.adjacentTab(MenuState.homeTab, true, -1) === MenuState.mediaTab
                && MenuState.adjacentTab(MenuState.mediaTab, false, 1) === MenuState.recentTab,
            "Ctrl+Tab walks the panel's tabs in the rail's order, around the ends, past Now Playing when nothing plays and never into Settings")
        root._checkConnectivityBarActions()
        const pageMovedWas = Scroll._page.movedAt
        const scrollList = scrollListFactory.createObject(root)
        Scroll._page.movedAt = 0
        scrollList.contentY = 24
        root._check(Scroll._page.movedAt === 0 && !Scroll.wheelBelongsToPage(0),
            "a list moved by code leaves the wheel with a slider under the pointer")
        Scroll._page.movedAt = Date.now() - Scroll.pageLatchMs - 1
        root._check(!Scroll.wheelBelongsToPage(0),
            "a settled list releases its scroll gesture for deliberate slider adjustment")
        const latchedAt = Date.now() - Scroll.pageLatchMs / 2
        Scroll._page.movedAt = latchedAt
        root._check(Scroll.wheelBelongsToPage(0) && Scroll._page.movedAt > latchedAt,
            "a wheel query renews the page latch while the page holds the gesture")
        Scroll._page.movedAt = 0
        root._check(Scroll.wheelBelongsToPage(Date.now()) && Scroll._page.movedAt === 0,
            "a hover that has not rested passes the wheel on without starting a page latch")
        scrollList.destroy()
        Scroll._page.movedAt = pageMovedWas
        const palette = MatugenTheme._parsePalette(
            "{\"background\":\"#101116\",\"surface\":\"#1d1f26\","
            + "\"text\":\"#e9eaf0\",\"subtext\":\"#a0a4b0\","
            + "\"accent\":\"#ffffff\",\"error\":\"#dd92a2\","
            + "\"warning\":\"#d4ad77\",\"success\":\"#94bd8b\"}")
        root._check(palette !== null && palette.accent === "#ffffff"
                && MatugenTheme._parsePalette("{\"accent\":\"#ffffff\"}") === null
                && MatugenTheme._parsePalette("{\"accent\":\"red\"}") === null,
            "matugen palette accepts only complete six-digit hex role sets")
        const paletteEverWas = MatugenTheme._everLoaded
        const paletteStateWas = MatugenTheme.loadState
        const paletteWas = MatugenTheme._palette
        MatugenTheme._everLoaded = false
        MatugenTheme._load("partial write")
        root._check(MatugenTheme.loadState === "invalid" && !MatugenTheme.paletteStale
                && MatugenTheme.usingFallback,
            "a malformed first palette is reported while bundled colors are applied")
        MatugenTheme._load(JSON.stringify(palette))
        const loadedPalette = MatugenTheme._palette
        MatugenTheme._load(JSON.stringify(Object.assign({}, palette, { accent: "#FFFFFF" })))
        root._check(MatugenTheme.loadState === "ready" && !MatugenTheme.usingFallback
                && MatugenTheme._palette === loadedPalette,
            "rereading equivalent colors keeps the live palette in place")
        MatugenTheme._load("{}")
        root._check(MatugenTheme.loadState === "invalid" && MatugenTheme.paletteStale
                && MatugenTheme._palette === loadedPalette,
            "an invalid update reports retained colors and preserves the whole last good palette")
        MatugenTheme._palette = paletteWas
        MatugenTheme._everLoaded = paletteEverWas
        MatugenTheme._loadState = paletteStateWas

        root._check(XdgPaths.resolveHome("/tmp/config ", "/home/probe", ".config")
                === "/tmp/config ",
            "an absolute XDG path keeps significant trailing whitespace")
        root._check(XdgPaths.resolveHome("relative", "/home/probe user", ".config")
                === "/home/probe user/.config",
            "a relative XDG path falls back to the absolute home without rewriting it")
        root._check(XdgPaths.resolveHome("relative", "relative-home", ".config") === "",
            "XDG path resolution rejects two relative roots")
        root._check(XdgPaths.resolveAbsolute("/run/user/probe ") === "/run/user/probe ",
            "an absolute XDG runtime path keeps significant trailing whitespace")
        root._check(XdgPaths.resolveAbsolute("relative-runtime") === "",
            "XDG runtime path resolution rejects a relative directory")
        root._check(ConfigStore.directoryRetryDelay(0) === 1000
                && ConfigStore.directoryRetryDelay(1) === 1000
                && ConfigStore.directoryRetryDelay(2) === 2000
                && ConfigStore.directoryRetryDelay(20) === 8000,
            "configuration directory retries use bounded exponential delays")
        root._check(ConfigStore.directoryError(3, false).endsWith(" is read-only or another user's, so settings cannot be saved.")
                && ConfigStore.directoryError(2, false).startsWith("Could not create ")
                && ConfigStore.directoryError(4, false).indexOf("links to a folder") > 0
                && ConfigStore.directoryError(0, true).indexOf("took too long") > 0,
            "a config folder that exists but cannot be taken over is not reported as one that could not be created")
        root._check(Updates.sourceIdentity("pacman", true, true, false) === "pacman|paru"
                && Updates.sourceIdentity("pacman", true, false, true) === "pacman|yay"
                && Updates.sourceIdentity("pacman", false, true, true) === "pacman|"
                && Updates.sourceIdentity("aur", true, false, true) === "aur|yay",
            "update source identity follows package-manager and helper changes")
        const updateCheckedAt = 10000000
        root._check(!Updates.backgroundCheckDue(updateCheckedAt, false, updateCheckedAt + 3599999)
                && Updates.backgroundCheckDue(updateCheckedAt, false, updateCheckedAt + 3600000),
            "reconnecting rechecks an hour-old package result while keeping a recent successful one")
        root._check(Updates.backgroundCheckDue(updateCheckedAt, true, updateCheckedAt + 1)
                && Updates.backgroundCheckDue(0, false, updateCheckedAt)
                && Updates.backgroundCheckDue(updateCheckedAt, false, updateCheckedAt - 1),
            "package checks resume after a failure, an uncompleted first check, or a clock rollback")

        const providerWas = ShellSettings.lockProvider
        ShellSettings.lockProvider = "gtklock"
        root._check(SystemTools.hasGtklock
                ? Settings.lockCommand.length === 1
                : Settings.lockCommand.length === 0,
            "a named lock provider resolves only when that program is installed")
        ShellSettings.lockProvider = "custom"
        const customWas = ShellSettings.lockCommandCustom
        ShellSettings.lockCommandCustom = "swaylock -f  --color 000000"
        root._check(Settings.lockCommand.length === 4
                && Settings.lockCommand[0] === "swaylock"
                && Settings.lockCommand[3] === "000000",
            "a custom lock command splits on whitespace runs")
        ShellSettings.lockCommandCustom = "   "
        root._check(Settings.lockCommand.length === 0,
            "a blank custom lock command leaves the lock action off")
        root._check(Settings.splitCommand('"" --flag').length === 0
                && Settings.splitCommand("swaylock \\").length === 0
                && Settings.splitCommand("swaylock 'unclosed").length === 0,
            "empty program names and incomplete quoting never enable a lock command")
        root._check(JSON.stringify(Settings.splitCommand('swaylock --image "/home/me/Lock screen.png"'))
                === JSON.stringify(["swaylock", "--image", "/home/me/Lock screen.png"])
                && JSON.stringify(Settings.splitCommand('program ""')) === JSON.stringify(["program", ""]),
            "custom commands preserve quoted paths and intentional empty arguments")
        ShellSettings.lockCommandCustom = customWas
        ShellSettings.lockProvider = providerWas

        const nlWas = ShellSettings.nightLightProvider
        ShellSettings.nightLightProvider = "wlsunset"
        const wl = Settings.nightLightCommand(3400)
        root._check(SystemTools.hasWlsunset
                ? wl.length > 0 && wl[0] === "wlsunset"
                    && wl.indexOf("3400") > 0 && wl.indexOf("3399") > 0
                : wl.length === 0,
            "wlsunset holds one temperature by pairing it with a lower night value")
        ShellSettings.nightLightProvider = "hyprsunset"
        const hs = Settings.nightLightCommand(3400)
        // hyprsunset talks to Hyprland, so outside a Hyprland session it stays off even when installed
        root._check(SystemTools.hasHyprsunset && Compositor.caps.hyprTools
                ? hs.length === 3 && hs[0] === "hyprsunset" && hs[2] === "3400"
                : hs.length === 0,
            "a named night light provider resolves only when that program is installed")
        root._check(Settings.nightLightProviderArgv("hyprsunset", 10).length === 0
                || Settings.nightLightProviderArgv("hyprsunset", 10)[2] === "1000",
            "a night light temperature is clamped before it reaches the command")
        root._check(Settings.hyprsunsetNeutral(6500) && Settings.hyprsunsetNeutral(99999)
                && !Settings.hyprsunsetNeutral(6499) && !Settings.hyprsunsetNeutral(3400),
            "daylight runs hyprsunset's identity matrix, every warmer step a temperature")
        const hsDay = Settings.nightLightProviderArgv("hyprsunset", 6500)
        root._check(hsDay.length === 0 || (hsDay.length === 2 && hsDay[1] === "-i"),
            "night light starts hyprsunset neutral at daylight")
        root._check(Settings.nightLightProviderArgv("nonesuch", 4000).length === 0,
            "an unknown night light provider resolves to no command")
        const wlFloor = Settings.nightLightProviderArgv("wlsunset", 1000)
        root._check(wlFloor.length === 0
                || (wlFloor[2] === "1001" && wlFloor[4] === "1000"),
            "wlsunset keeps its day above its night at the coldest setting")
        ShellSettings.nightLightProvider = nlWas

        root._check(Brightness.notchLevel(13, 2, 15, 5) === 3
                && Brightness.notchLevel(20, 3, 15, -5) === 2
                && Brightness.notchLevel(13, 2, 15, -5) === 1,
            "a brightness notch on a 15-level backlight always moves one level")
        root._check(Brightness.notchLevel(45, 29491, 65535, 5) === 32768
                && Brightness.notchLevel(47, 30801, 65535, -5) === 29491,
            "a brightness notch on a fine backlight lands on the 5% grid")
        root._check(Brightness.notchLevel(100, 15, 15, 5) === 15
                && Brightness.notchLevel(7, 1, 15, -5) === 1,
            "a brightness notch stops at full and never turns the backlight off")

        root._check(Audio.deviceClass(null) === ""
                && Settings.soundSettingsCommand.length
                    === (SystemTools.hasPwvucontrol || SystemTools.hasPavucontrol ? 1 : 0),
            "the sound settings hand-off resolves to one mixer, or to none")

        const speakerNode = { id: 1 }
        const builtInMic = { id: 2 }
        const usbMic = { id: 3 }
        const playbackNode = { id: 4 }
        const recordingNode = { id: 5 }
        const trackedAudio = Audio.trackedNodes(speakerNode, builtInMic, [speakerNode],
            [builtInMic, usbMic], [playbackNode], [recordingNode])
        root._check(trackedAudio.length === 5 && trackedAudio.indexOf(usbMic) >= 0
                && trackedAudio.indexOf(playbackNode) >= 0 && trackedAudio.indexOf(recordingNode) >= 0,
            "audio tracking binds non-default microphones as well as devices and application streams")
        root._check(trackedAudio.filter(node => node === speakerNode).length === 1
                && trackedAudio.filter(node => node === builtInMic).length === 1,
            "default devices and repeated node roles bind only once")
        const replacedNode = { name: "headset" }
        root._check(Audio.namesake("headset", [{ name: "speaker" }, replacedNode]) === replacedNode
                && Audio.namesake("headset", [{ name: "speaker" }]) === null
                && Audio.namesake("", [{ name: "" }]) === null,
            "a default device replaced under its own name is found by that name; no name finds nothing")
        OsdBarState._clearEntries()
        OsdBarState._updateVolume()
        root._check(!Audio.ready && OsdBarState.activeCount === 0,
            "an output that is not there claims no mute on the OSD")
        root._check(Audio.trackedNodes(null, null, [null], [], [], []).length === 0,
            "a disconnected PipeWire graph leaves no tracked devices")
        const replacementMic = { id: 3 }
        const replacedAudio = Audio.trackedNodes(speakerNode, replacementMic, [speakerNode],
            [replacementMic], [], [])
        root._check(replacedAudio.indexOf(replacementMic) >= 0 && replacedAudio.indexOf(usbMic) < 0
                && replacedAudio.indexOf(builtInMic) < 0,
            "a microphone replacement tracks the new object and releases retired inputs")
        let metadataReads = 0
        const unboundMic = { get properties() { metadataReads++; return {} } }
        Audio.trackedNodes(null, null, [], [unboundMic], [], [])
        root._check(metadataReads === 0,
            "choosing nodes to track never depends on metadata that tracking itself populates")

        const cap = (p) => Audio.capturesOutput(p)
        root._check(cap({ "stream.capture.sink": true })
                && cap({ "stream.capture.sink": "true" })
                && cap({ "target.object": "alsa_output.pci-0000_06_00.6.analog-stereo.monitor" })
                && cap({ "node.target": "combined.monitor" }),
            "a stream recording system output is not a microphone in use")
        root._check(!cap({})
                && !cap(null)
                && !cap({ "stream.capture.sink": false })
                && !cap({ "target.object": "alsa_input.pci-0000_06_00.6.analog-stereo" })
                && !cap({ "target.object": "bluez_input.0A_1B_2C_3D_4E_5F.0" }),
            "a stream recording a real source still counts as a microphone in use")
        root._check(Audio.isLevelMeter({ "stream.monitor": "true" }) && Audio.isLevelMeter({ "stream.monitor": true })
                && !Audio.isLevelMeter({}) && !Audio.isLevelMeter(null) && !Audio.isLevelMeter({ "stream.monitor": "false" }),
            "a mixer's level meter on a microphone is not an app listening")
    }

    function _checksCountdownsAndClockSteps(): void {
        const notificationCard = notificationCardFactory.createObject(root)
        const clock = Qt.createQmlObject("import QtQuick; QtObject { signal tick() }", root)
        const ownWas = notificationCard._ownCountdown.running
        notificationCard.countdownClock = clock
        const ownWithClock = notificationCard._ownCountdown.running
        notificationCard._timeoutProgress = 0.123
        clock.tick()
        root._check(ownWas && !ownWithClock && notificationCard._timeoutProgress !== 0.123,
            "a card in a stack follows the shared countdown tick instead of a timer of its own")
        notificationCard.countdownClock = null
        clock.destroy()
        const rim = perimeterFactory.createObject(root, {
            arcWidth: notificationCard._borderWidth, inset: notificationCard._borderWidth / 2,
            cornerRadius: 15, progress: 0.5
        })
        root._check(Math.abs(rim._arcInset - rim._arcStroke / 2) < 0.001
                && rim._pathWidth === rim.width - rim._arcStroke,
            "the countdown follows the same inset and width as the notification outline")
        rim.width = 320; rim.height = 90
        rim._shownProgress = 0.4
        const arc = rim.data[1]
        const mid = ((arc.trim.offset + arc.trim.end / 2) % 1 + 1) % 1
        root._check(Math.abs(arc.trim.end - 0.4) < 1e-6 && Math.abs(mid - rim._topCentre) < 1e-6,
            "the countdown arc stays centred on the top edge as it shrinks")
        rim._shownProgress = 1
        root._check(arc.trim.end === 1 && arc.trim.offset === 0,
            "a full countdown ring is drawn untrimmed, so its translucent caps never overlap")
        rim.destroy()
        notificationCard._updateTime()
        root._check(notificationCard._timeUpdateMs > 30000 && notificationCard._timeUpdateMs <= 60000,
            "a new notification schedules its age label for the next minute boundary")
        root._check(notificationCard !== null, "a notification card builds")
        const cardInitial = root._findTrayNode(notificationCard, item => item.objectName === "notification-initial")
        root._check(cardInitial && cardInitial.visible, "a notification with no app icon shows its initial")
        const iconless = notificationCard.notification
        notificationCard.notification = Object.assign({}, iconless, { appIcon: "/usr/share/icons/silere-probe-missing.svg" })
        const cardIcon = root._findTrayNode(notificationCard, item => item instanceof Image && item.status === Image.Loading)
        root._check(cardIcon && cardInitial && !cardInitial.visible,
            "a notification app icon that is still loading shows no initial in its place")
        notificationCard.notification = iconless
        root._check(notificationCard.actionColumns(400, 80, 4) === 4
                && notificationCard.actionColumns(232, 90, 4) === 2
                && notificationCard.actionColumns(160, 120, 3) === 1
                && notificationCard.actionColumns(0, 120, 4) === 1
                && notificationCard.actionColumns(400, 90, 0) === 1,
            "notification actions use only as many columns as their labels and card width allow")
        root._check(notificationCard.actionColumns(330, 90, 4) === 2
                && notificationCard.actionsInRow(0, 3, 2) === 2
                && notificationCard.actionsInRow(2, 3, 2) === 1
                && notificationCard.actionsInRow(3, 4, 2) === 2
                && notificationCard.actionsInRow(0, 1, 1) === 1,
            "wrapped notification actions balance their rows and stretch a short last row")
        root._sentInlineReply = ""
        root._check(notificationCard.hasInlineReply
                && notificationCard._sendInlineReply("  hello  ")
                && root._sentInlineReply === "hello",
            "an inline notification reply is trimmed and sent through its live object")
        root._sentInlineReply = ""
        root._check(!notificationCard._sendInlineReply("   ")
                && root._sentInlineReply.length === 0,
            "an empty inline notification reply is not sent")
        const named = notificationCard._buttons.map(button => notificationCard._actionText(button))
        root._check(named[0] === "Reply" && named.length === notificationCard.actionList.length + 1,
            "Reply is the first of a card's buttons, in one row with the sender's own")
        const codes = ["Your verification code is 482913", "482 913 is your Example code", "Example\nG-482913 is your code",
            "Your PIN is 4821", "Your code 482913 expires in 5 minutes", "Sinu kood on 4829", "Ваш код: 482913"]
        const noCodes = ["Fix the code in PR 48213", "Tests pass, code owners asked on 48213",
            "Exit code: 1234", "Order 482913 shipped", "PR #48213: fix code path", "Your year in code 2026",
            "Code: 12345 tokens used", "Use promo code 482913", "Call 555-123-4567 for your code", "Barcode 482913"]
        root._check(codes.map(text => Notifications.loginCode(text)).join() === "482913,482913,482913,4821,482913,4829,482913"
                && noCodes.every(text => Notifications.loginCode(text) === ""),
            "a card reads the login code a message names, and no error code, order, year or count: "
                + noCodes.filter(text => Notifications.loginCode(text) !== "").join("; "))
        const loginCard = actions => {
            const made = notificationCardFactory.createObject(root, {
                notification: Object.assign({}, notificationCard.notification, {
                    summary: "Example", body: "Your code: 482913", hasInlineReply: false, expireTimeout: 0, actions: actions })
            })
            const names = made._buttons.map(button => made._actionText(button)).join()
            made.destroy()
            return names
        }
        root._check(loginCard([]) === "Copy 482913"
                && loginCard([{ identifier: "copy", text: "Copy \"482913\"", invoke: function() {} }]) === "Copy \"482913\"",
            "a login message offers to copy its code, once")
        const plainReply = notificationCard.notification
        const ownPlaceholder = notificationCard.replyPlaceholder
        notificationCard.notification = Object.assign({}, plainReply,
            { inlineReplyPlaceholder: "Reply", hints: { "x-kde-reply-placeholder-text": "Reply to Bob…" } })
        root._check(ownPlaceholder === "Write a reply" && notificationCard.replyPlaceholder === "Reply to Bob…",
            "a reply field names the chat a KDE app's hint says the answer goes to")
        notificationCard.notification = plainReply
        const upperAction = { identifier: "Default", text: "Capitalized action", invoke: function() {} }
        const exactAction = { identifier: "default", text: "Open", invoke: function() {} }
        const actionCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, notificationCard.notification, {
                actions: [upperAction, exactAction], expireTimeout: 0, resident: true
            })
        })
        root._check(actionCard._defaultAction.identifier === "default"
                && actionCard.actionList.length === 1
                && actionCard.actionList[0].identifier === "Default",
            "only the exact default action key is reserved for clicking the notification")
        actionCard.notification = Object.assign({}, actionCard.notification, { actions: [upperAction] })
        root._check(actionCard._defaultAction === null && actionCard.actionList.length === 1,
            "a capitalized action key remains a visible button without becoming the primary action")
        actionCard.destroy()
        let reloadAlertInvoked = false
        const reloadCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, notificationCard.notification, {
                appName: "Silere Shell", hints: { "x-silere-click": "reload" }, expireTimeout: 0,
                actions: [{ identifier: "default", text: "Open", invoke: function() { reloadAlertInvoked = true } }]
            })
        })
        const reloadPendingWas = MenuState.reloadPending
        reloadCard.activatePrimary()
        const reloadAsked = MenuState.reloadPending && !reloadPendingWas
        // the fallback timer's reloadNow stands down on this, so the probe itself never reloads
        MenuState.reloadPending = reloadPendingWas
        root._check(reloadAsked && reloadCard._leaving && !reloadAlertInvoked,
            "clicking Silere's own panel alert reloads the shell and closes the alert instead of running the sender's action")
        reloadCard.destroy()
        MenuState.close()
        const restartCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, notificationCard.notification, {
                appName: "Silere Shell", hints: { "x-silere-click": SystemAlerts.updateCard(3, "kernel")[3] }, expireTimeout: 0 })
        })
        restartCard.activatePrimary()
        const powerAsked = MenuState.takePowerRequest()
        root._check(powerAsked && MenuState.open && MenuState.homeActive,
            "clicking the card that asks for a restart opens the menu on its power list")
        MenuState.close()
        const joinCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, notificationCard.notification, {
                appName: "Silere Shell", hints: { "x-silere-click": "home:wifi" }, expireTimeout: 0 })
        })
        joinCard.activatePrimary()
        root._check(MenuState.homeActive && MenuState.homeList === "wifi",
            "clicking the card about a failed Wi-Fi join asks Home for its network list")
        MenuState.homeList = ""
        joinCard.destroy()
        MenuState.close()
        MenuState.showTabUnanchored(MenuState.settingsTab)
        const settingsUp = MenuState.settingsActive
        MenuState.showPower()
        root._check(settingsUp && MenuState.menuOpen && MenuState.homeActive && MenuState.takePowerRequest(),
            "the power list asked for while Settings is up takes its place")
        MenuState.close()
        restartCard.destroy()

        root._check(notificationCard.swipeOffset(120, 1) === 120
                && notificationCard.swipeOffset(-120, -1) === -120
                && notificationCard.swipeOffset(-400, 1) < 0
                && notificationCard.swipeOffset(-400, 1) > -16
                && Math.abs(notificationCard.swipeOffset(400, 0)) < 16
                && notificationCard.swipeOffset(0, 1) === 0,
            "a swiped notification follows the pointer freely only toward its own screen edge")
        root._check(notificationCard.swipeDismisses(140, 0, 400)
                && notificationCard.swipeDismisses(-140, 0, 400)
                && !notificationCard.swipeDismisses(120, 0, 400)
                && notificationCard.swipeDismisses(40, 1.2, 400)
                && !notificationCard.swipeDismisses(40, -1.2, 400)
                && !notificationCard.swipeDismisses(12, 2, 400),
            "a swiped notification lets go past a third of its width or on a fling the same way")
        const swipeMotionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        const swipeCard = notificationCardFactory.createObject(root, {
            width: 300, slideDir: 1,
            notification: Object.assign({}, notificationCard.notification, { expireTimeout: 0 })
        })
        let swipeDismissals = 0
        swipeCard.dismissRequested.connect((id, note, expired) => { if (!expired) swipeDismissals++ })
        swipeCard._beginSwipe(0)
        swipeCard._moveSwipe(60)
        const leaning = swipeCard.pull
        swipeCard._moveSwipe(120)
        const past = swipeCard.pull
        swipeCard._moveSwipe(60)
        const back = swipeCard.pull
        swipeCard._endSwipe(false)
        root._check(leaning > 4 && past === 0 && back === leaning && swipeCard.pull === 0,
            "a swiped card pulls the ones beside it until letting go would dismiss it")
        root._check(swipeCard.enabled && !swipeCard._swiping && swipeDismissals === 0,
            "a cancelled swipe returns the notification to the stack")
        swipeCard._beginSwipe(0)
        swipeCard._moveSwipe(-200)
        swipeCard._swipeStamp = 0
        swipeCard._endSwipe(true)
        root._check(!swipeCard.enabled && !swipeCard._swiping && swipeDismissals === 1,
            "a notification swiped past a third of its width is dismissed, not expired")
        swipeCard.destroy()
        const wheelCard = notificationCardFactory.createObject(root, {
            width: 300, slideDir: 1,
            notification: Object.assign({}, notificationCard.notification, { expireTimeout: 0 })
        })
        let wheelDismissals = 0
        wheelCard.dismissRequested.connect((id, note, expired) => { if (!expired) wheelDismissals++ })
        const upright = !wheelCard.wheelSwipe(true, Qt.ScrollBegin, 0, 0, false)
            && !wheelCard.wheelSwipe(true, Qt.ScrollUpdate, 4, -30, false)
            && !wheelCard.wheelSwipe(true, Qt.ScrollUpdate, -60, 0, false) && !wheelCard._swiping
        wheelCard.wheelSwipe(true, Qt.ScrollEnd, 0, 0, false)
        const mouseWheel = !wheelCard.wheelSwipe(false, Qt.NoScrollPhase, -120, 0, false) && !wheelCard._swiping
        wheelCard.wheelSwipe(true, Qt.ScrollBegin, 0, 0, false)
        const took = wheelCard.wheelSwipe(true, Qt.ScrollUpdate, -40, 2, false) && wheelCard._swiping
        wheelCard._swipeStamp = 0
        wheelCard.wheelSwipe(true, Qt.ScrollEnd, 0, 0, false)
        const snappedBack = wheelDismissals === 0 && !wheelCard._swiping && wheelCard.enabled
        wheelCard.wheelSwipe(true, Qt.ScrollBegin, 0, 0, true)
        for (let i = 0; i < 6; i++) wheelCard.wheelSwipe(true, Qt.ScrollUpdate, 30, 1, true)
        wheelCard.wheelSwipe(true, Qt.ScrollEnd, 0, 0, true)
        root._check(upright && mouseWheel && took && snappedBack && wheelDismissals === 1 && !wheelCard.enabled,
            "two fingers sideways on a touchpad dismiss a card past a third of its width; a short swipe snaps back, "
                + "and an upright gesture or a mouse wheel is left to the stack")
        wheelCard.destroy()
        // the stack reflows mid-gesture: the card that moved away snaps back, the one that slid under the fingers stays
        const movedCard = notificationCardFactory.createObject(root, {
            width: 300, slideDir: 1,
            notification: Object.assign({}, notificationCard.notification, { expireTimeout: 0 })
        })
        const slidUnder = notificationCardFactory.createObject(root, {
            width: 300, slideDir: 1,
            notification: Object.assign({}, notificationCard.notification, { expireTimeout: 0 })
        })
        let strayDismissals = 0
        slidUnder.dismissRequested.connect((id, note, expired) => { if (!expired) strayDismissals++ })
        // an upright gesture it saw earlier ends there: it is no claim on the next one
        slidUnder.wheelSwipe(true, Qt.ScrollBegin, 0, 0, false)
        slidUnder.wheelSwipe(true, Qt.ScrollUpdate, 0, -30, false)
        slidUnder.wheelSwipe(true, Qt.ScrollEnd, 0, 0, false)
        slidUnder.wheelSwipe(false, Qt.NoScrollPhase, 0, -120, false)
        movedCard.wheelSwipe(true, Qt.ScrollBegin, 0, 0, false)
        movedCard.wheelSwipe(true, Qt.ScrollUpdate, -40, 0, false)
        const halfway = movedCard._swiping
        movedCard._wheelLeft()
        const settled = !movedCard._swiping && movedCard.enabled
        const stray = slidUnder.wheelSwipe(true, Qt.ScrollUpdate, -200, 0, false)
        slidUnder._swipeStamp = Date.now()
        slidUnder.wheelSwipe(true, Qt.ScrollEnd, 0, 0, false)
        root._check(halfway && settled && !stray && !slidUnder._swiping && strayDismissals === 0 && slidUnder.enabled,
            "a card the stack moves out from under a touchpad swipe snaps back, and the card that slides under the fingers "
                + "takes none of that gesture")
        movedCard.destroy()
        slidUnder.destroy()
        // let go, a card starts from where the hand left it and with the hand's speed, gone or back to its place
        const flingUnseenWas = Motion.unseen
        ShellSettings.reduceMotion = false
        Motion.unseen = false
        const letGo = (dx, speed, steps) => {
            const flung = notificationCardFactory.createObject(root, {
                width: 300, slideDir: 1, notification: Object.assign({}, notificationCard.notification, { expireTimeout: 0 })
            })
            const flight = Array.prototype.find.call(flung.resources, item => item.displace !== undefined)
            flung._beginSwipe(0)
            flung._moveSwipe(dx)
            flung._swipeVelocity = speed
            flung._swipeStamp = Date.now()
            flung._endSwipe(true)
            const seen = [flung.enabled, flight.value, flight._velocity, flight.target]
            const body = root._findTrayNode(flung, item => item.enter !== undefined)
            for (let i = 0; i < steps; i++) flight._advance(1 / 240)
            seen.push(body.x)
            flung.destroy()
            return seen
        }
        const thrown = letGo(40, 1.5, 4), released = letGo(20, 0.2, 240)
        root._check(!thrown[0] && thrown[1] === 40 && thrown[2] === 1500 && thrown[3] === 316 && thrown[4] > 60
                && released[0] && released[1] === 20 && released[2] === 200 && released[3] === 0 && released[4] === 0,
            "a card let go keeps the hand's place and speed, out of the screen or back to its own (" + [thrown, released].join(" | ") + ")")
        // the slot opens only to push others down: a card arriving by itself was cut by it from below
        const arrive = (alone, slideDir) => {
            const arriving = notificationCardFactory.createObject(root, {
                width: 300, slideDir: slideDir, alone: alone, collapseRatio: 1, notification: notificationCard.notification
            })
            root._findTrayNode(arriving, item => item.enter !== undefined).enter()
            const seen = [arriving.collapseRatio, arriving.clip]
            arriving.destroy()
            return seen.join()
        }
        const arrivals = [arrive(true, 0), arrive(true, 1), arrive(false, 1), arrive(false, 0)]
        root._check(arrivals.join(" ") === "1,false 1,false 0,false 0,true",
            "a card arriving alone takes its whole room at once, and only one unfolding in place is cut (" + arrivals.join(" ") + ")")
        Motion.unseen = flingUnseenWas
        ShellSettings.reduceMotion = swipeMotionWas

        const idleMotionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        const idleTemplate = Object.assign({}, notificationCard.notification, { expireTimeout: 0 })
        const persistentIdleCard = notificationCardFactory.createObject(root, { notification: idleTemplate })
        const criticalIdleCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, idleTemplate, { urgency: 2, expireTimeout: -1 })
        })
        const ordinaryIdleCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, idleTemplate, { expireTimeout: 5000 })
        })
        const timedCriticalIdleCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, idleTemplate, { urgency: 2, expireTimeout: 5000 })
        })
        let persistentIdleDismissals = 0
        let timedIdleDismissals = 0
        persistentIdleCard.dismissRequested.connect(() => { persistentIdleDismissals++ })
        criticalIdleCard.dismissRequested.connect(() => { persistentIdleDismissals++ })
        ordinaryIdleCard.dismissRequested.connect((id, note, expired) => { if (expired) timedIdleDismissals++ })
        timedCriticalIdleCard.dismissRequested.connect((id, note, expired) => { if (expired) timedIdleDismissals++ })
        persistentIdleCard.beginReply()
        criticalIdleCard.beginReply()
        const missedWas = Notifications.missedCount
        ordinaryIdleCard._arrivedAway = true
        persistentIdleCard._arrivedAway = true
        for (const item of [persistentIdleCard, criticalIdleCard, ordinaryIdleCard, timedCriticalIdleCard])
            item._handleIdle(true)
        root._check(MenuState.recentActive || Notifications.missedCount === missedWas + 1,
            "a card that came while you were away and is filed at idle counts as missed; one you were there for does not")
        Notifications.missedCount = missedWas
        root._check(persistentIdleCard.enabled && criticalIdleCard.enabled && persistentIdleDismissals === 0,
            "entering idle preserves zero-timeout and default-critical notifications")
        root._check(!persistentIdleCard._replyOpen && !criticalIdleCard._replyOpen,
            "persistent notifications release an abandoned reply when the session goes idle")
        root._check(!ordinaryIdleCard.enabled && !timedCriticalIdleCard.enabled && timedIdleDismissals === 2,
            "idle still expires ordinary notifications and critical alerts with an explicit timeout")
        persistentIdleCard._handleIdle(false)
        criticalIdleCard._handleIdle(false)
        root._check(persistentIdleCard.enabled && criticalIdleCard.enabled,
            "persistent notifications remain available when the session wakes")
        const handsOffCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, idleTemplate, { expireTimeout: 5000 })
        })
        const watchedWhileShown = Idle._handsOffWatch._owners.indexOf(handsOffCard) >= 0
            && Idle._handsOffWatch._owners.indexOf(persistentIdleCard) < 0
        handsOffCard._browserPlaying = true
        const releasedForBrowser = Idle._handsOffWatch._owners.indexOf(handsOffCard) < 0 && !handsOffCard._handsOff
        handsOffCard._browserPlaying = false
        root._check(releasedForBrowser && Idle._handsOffWatch._owners.indexOf(handsOffCard) >= 0
                && Media.isBrowserEntry({ categories: ["Network", "WebBrowser"] })
                && !Media.isBrowserEntry({ categories: ["AudioVideo", "Player"] }) && !Media.isBrowserEntry(null),
            "a card keeps its timer while a web browser plays, whose wake lock the compositor never sees")
        handsOffCard.enabled = false
        const releasedWhenGone = Idle._handsOffWatch._owners.indexOf(handsOffCard) < 0
        root._check(watchedWhileShown && releasedWhenGone
                && handsOffCard._returnTopUp(5000, 4800, 0, true, 5000) === 1800
                && handsOffCard._returnTopUp(5000, 4800, 0, false, 5000) === 0
                && handsOffCard._returnTopUp(5000, 1000, 0, true, 5000) === 0
                && handsOffCard._returnTopUp(5000, 4800, 0, true, 60000) === 7800,
            "a timed card watches for hands off the keyboard while shown, and after waiting for your return keeps two seconds, eight after a longer absence")
        root._check(handsOffCard.unseenAtIdle(false, true, 60000) && !handsOffCard.unseenAtIdle(false, true, 601000)
                && !handsOffCard.unseenAtIdle(false, false, 60000) && handsOffCard.unseenAtIdle(true, false, 601000),
            "a card still waiting for your return at idle that came after the last input counts as missed")
        handsOffCard.destroy()
        for (const item of [persistentIdleCard, criticalIdleCard, ordinaryIdleCard, timedCriticalIdleCard])
            item.destroy()
        ShellSettings.reduceMotion = idleMotionWas
        let dismissCompletions = 0
        notificationCard.dismissRequested.connect(function() { dismissCompletions++ })
        notificationCard._leaving = true
        notificationCard._completeDismiss()
        notificationCard._completeDismiss()
        root._check(dismissCompletions === 1 && !notificationCard._leaving,
            "an interrupted notification exit completes exactly once")
        notificationCard.destroy()

        root._check(OsdBarState._presentationAllowed(false, true)
                && !OsdBarState._presentationAllowed(true, true)
                && !OsdBarState._presentationAllowed(false, false),
            "OSD presentation is disabled while idle or globally switched off")
        const stepNow = Date.now()
        const steppedAhead = stepNow + 3 * 3600 * 1000
        root._check(OsdBarState._due(stepNow, stepNow) && !OsdBarState._due(stepNow + 500, stepNow)
                && OsdBarState._due(steppedAhead, stepNow),
            "an OSD deadline set before the wall clock stepped back is due rather than hours away")
        const steppedCard = notificationCardFactory.createObject(root, {
            notification: Object.assign({}, idleTemplate, { expireTimeout: 5000 })
        })
        steppedCard.timeoutStartedAt = steppedAhead
        const steppedTimer = root._notificationExpiryTimer(steppedCard)
        root._check(steppedTimer !== null && steppedTimer.interval <= 5000,
            "a notification stamped before the wall clock stepped back keeps its own timeout")
        steppedCard.destroy()
    }

    // the notification column and an open card on a 2048 x 1280 screen, on each bar edge
    function _checkRoomBesideCard(): void {
        const place = (card, column, atBottom) => {
            const p = StackLayout.besideCard(card, column, 1280, atBottom === true)
            return [p.shift, p.room, p.tight].join(" ")
        }
        const top = { x: 1638, width: 400, start: 44, room: 1200 }
        const calendar = Qt.rect(1690, 40, 304, 382)
        root._check(place(null, top) === "0 1200 false" && place(Qt.rect(0, 0, 0, 0), top) === "0 1200 false"
                && place(Qt.rect(4, 40, 916, 580), top) === "0 1200 false",
            "notifications stay put with no card open, and beside a menu at the far side")
        root._check(place(Qt.rect(1326, 40, 300, 382), top) === "0 1200 false"
                && place(Qt.rect(1327, 40, 300, 382), top) !== "0 1200 false",
            "a card within 12 px of the notification column is in its way, one further off is not")
        root._check(place(calendar, top) === "388 812 false", "under a top bar the stack starts past the open card")
        root._check(place(Qt.rect(1690, 1280 - 40 - 382, 304, 382), top, true) === "388 812 false",
            "over a bottom bar the stack starts past the open card, upward")
        const right = { x: 1598, width: 400, start: 14, room: 1240 }
        const left = { x: 50, width: 400, start: 14, room: 1240 }
        root._check(place(Qt.rect(1700, 890, 304, 382), right) === "0 868 false"
                && place(Qt.rect(44, 890, 304, 382), left) === "0 868 false",
            "beside a side bar the stack ends before a card further along it")
        root._check(place(Qt.rect(1280, 8, 724, 512), right) === "516 724 false"
                && place(Qt.rect(44, 60, 304, 382), left) === "436 804 false",
            "beside a side bar the stack starts past a card that covers its first cards")
        const small = { x: 616, width: 400, start: 44, room: 520 }
        root._check(place(Qt.rect(4, 40, 916, 380), small) === "384 136 false"
                && place(Qt.rect(4, 40, 916, 420), small) === "400 120 true"
                && place(Qt.rect(4, 150, 916, 500), small) === "0 120 true",
            "with under 120 px left on either side the stack has no room, and critical cards get the side with more")
        // three cards of 80, 100 and 90 with 12 between, the newest first and last; a fourth waits unloaded
        const down = { tops: [294, 204, 92, 0], height: 294 }, up = { tops: [0, 0, 92, 204], height: 294 }
        const fit = (layout, atBottom) => [300, 294, 293, 192, 191, 60].map(room => StackLayout.wholeCards(layout, room, atBottom)).join(" ")
        root._check(fit(down, false) === "294 294 192 192 80 60" && fit(up, true) === "294 294 202 90 90 60",
            "beside an open card the stack ends on a whole card, and only a card taller than the room is cut")
    }

    // a card says who and when before what, a capped list ends on a whole row, and Update stands out beside Check
    function _checkPanelLayouts(): void {
        const note = notificationCardFactory.createObject(root, { width: 420, notification: ({
            actions: [], hints: ({}), appIcon: "", image: "", appName: "Probe", desktopEntry: "", summary: "Title",
            body: "Body", urgency: 1, expireTimeout: 0, resident: false, transient: false, hasInlineReply: false }) })
        const line = text => root._findTrayNode(note, item => item.text === text)
        const top = text => { const item = line(text); return item ? item.parent.y + item.y : -1 }
        root._check(line("Probe") !== null && top("Probe") < top("Title"), "a notification names its app over its title, as History does")
        note.destroy()

        const listType = Qt.createComponent("modules/menu/controls/EntryList.qml")
        const rows = Array.from({ length: 40 }, (_, i) => ({ name: "Entry " + i }))
        const list = listType.createObject(barFixtureHost, { width: 300, textRole: "name", model: rows })
        const capped = list.height
        list.maxHeight = 200
        root._check(capped <= 256 && capped > 200 && capped % list._entryH === 0 && list.height <= 200 && list.height % list._entryH === 0,
            "a list too long for its card ends on a whole row: " + capped + " and " + list.height + " in rows of " + list._entryH)
        list.destroy()

        const card = updateStatusFactory.createObject(barFixtureHost, { primaryLabel: "Check", secondaryText: "Update", secondaryShown: true })
        const button = label => root._findTrayNode(card, item => item.label === label && item.emphasis !== undefined)
        const update = button("Update").emphasis && !button("Check").emphasis
        card.primaryEmphasis = true
        root._check(update && button("Check").emphasis && !button("Update").emphasis, "an update card fills one button: Update beside Check, or Install")
        card.destroy()
    }

    function _checksConfirmButtonsAndCpuSensors(): void {
        const confirmButton = confirmButtonFactory.createObject(root)
        root._confirmActions = 0
        confirmButton.request()
        root._check(confirmButton.armed && root._confirmActions === 0,
            "a confirmation button arms before running its action")
        confirmButton.request()
        root._check(confirmButton.armed && root._confirmActions === 0,
            "a double-click cannot confirm a destructive action")
        confirmButton._armedAtMs = Date.now() - 3001
        confirmButton.request()
        root._check(confirmButton.armed && root._confirmActions === 0
                && Date.now() - confirmButton._armedAtMs < Metrics.confirmGuardMs,
            "an expired confirmation rearms when its cleanup timer has not fired yet")
        confirmButton._armedAtMs = Date.now() + 1000
        confirmButton.request()
        root._check(confirmButton.armed && root._confirmActions === 0
                && confirmButton._armedAtMs <= Date.now(),
            "a backwards clock change restarts the confirmation window")
        confirmButton._armedAtMs = Date.now() - Metrics.confirmGuardMs - 1
        confirmButton.request()
        root._check(!confirmButton.armed && root._confirmActions === 1,
            "a deliberate second request confirms exactly once")
        confirmButton.request()
        confirmButton._armLeft = 0.2
        confirmButton.disarm()
        confirmButton.request()
        root._check(confirmButton.armed && confirmButton._armLeft === 1 && root._confirmActions === 1,
            "rearming starts the confirmation window full again")
        confirmButton._armLeft = 0.4
        const confirmArc = root._findTrayNode(confirmButton, item => item.arcColor !== undefined)
        root._check(confirmArc !== null && confirmArc.progress === 0.4
                && confirmArc.cornerRadius === confirmButton.radius,
            "an armed confirm button runs its window out around its outline")
        confirmButton.disarm()
        root._check(root._findTrayNode(confirmButton, item => item.arcColor !== undefined) === null,
            "a confirm button at rest draws no countdown")
        confirmButton.needsConfirm = false
        confirmButton.request()
        root._check(!confirmButton.armed && root._confirmActions === 2,
            "a button for an action nothing is lost to fires on the first request")
        confirmButton.needsConfirm = true
        root._confirmActions = 1
        confirmButton.shown = false
        confirmButton.request()
        root._check(!confirmButton.armed && !confirmButton._interactive
                && root._confirmActions === 1,
            "a fading-out confirmation button rejects accessibility activation")
        confirmButton.shown = true
        confirmButton.visible = false
        confirmButton.request()
        root._check(!confirmButton.armed && !confirmButton._interactive
                && root._confirmActions === 1,
            "an invisible confirmation button cannot arm through accessibility")
        confirmButton.visible = true
        confirmButton.request()
        confirmButton.busy = true
        confirmButton.request()
        root._check(!confirmButton.armed && root._confirmActions === 1,
            "a busy confirmation button disarms and rejects new requests")
        confirmButton.busy = false
        confirmButton.request()
        confirmButton.enabled = false
        confirmButton.request()
        root._check(!confirmButton.armed && root._confirmActions === 1,
            "a disabled confirmation button disarms and rejects new requests")
        confirmButton.destroy()

        // available is temp>0, which drops to 0 every time the service is
        // released; a control gated on it flickers on every menu open
        const tempPathWas = CpuTemp._sensorPath
        const tempProbeWas = CpuTemp._probeComplete
        CpuTemp._sensorPath = ""
        CpuTemp._probeComplete = false
        root._check(!CpuTemp.sensorMissing,
            "temperature controls stay put until the sensor probe answers")
        CpuTemp._probeComplete = true
        root._check(CpuTemp.sensorMissing,
            "a finished probe that found nothing hides the temperature controls")
        root._check(!CpuTemp._needsSensorDetection(),
            "sensorless demand reuses the completed discovery result")
        CpuTemp._sensorPath = "/sys/class/hwmon/hwmon0/temp1_input"
        root._check(!CpuTemp.sensorMissing,
            "a detected sensor keeps its controls whatever the current reading")
        CpuTemp._sensorPath = tempPathWas
        CpuTemp._probeComplete = tempProbeWas

        const badSensorsWas = CpuTemp._badSensorPaths
        CpuTemp._badSensorPaths = ""
        CpuTemp._rejectSensor("/sys/class/hwmon/hwmon1/temp1_input")
        CpuTemp._rejectSensor("/sys/class/thermal/thermal_zone0/temp")
        CpuTemp._rejectSensor("/sys/class/hwmon/hwmon1/temp1_input")
        CpuTemp._rejectSensor("")
        root._check(CpuTemp._badSensorPaths
            === ":/sys/class/hwmon/hwmon1/temp1_input:/sys/class/thermal/thermal_zone0/temp:",
            "every failed sensor stays skipped, so two bad sensors cannot ping-pong")
        CpuTemp._badSensorPaths = badSensorsWas

        const tempStartedWas = CpuTemp._started
        const tempGenerationWas = CpuTemp._detectGeneration
        const tempWarningWas = ShellSettings.osdTempWarn
        CpuTemp._started = false
        CpuTemp._sensorPath = ""
        CpuTemp._probeComplete = true
        CpuTemp._rejectSensor("/sys/class/hwmon/hwmon1/temp1_input")
        root._check(!CpuTemp._sensorRetry.running,
            "missing CPU sensors do not poll while temperature monitoring is inactive")
        CpuTemp._sensorRetry.triggered()
        root._check(CpuTemp.sensorMissing && CpuTemp._badSensorPaths === "",
            "a delayed sensor retry reconsiders failed paths without flashing temperature controls")
        ShellSettings.osdTempWarn = true
        CpuTemp._started = true
        root._check(CpuTemp._sensorRetry.running,
            "missing CPU sensors schedule recovery while temperature warnings need readings")
        CpuTemp._sensorRetries = 5
        CpuTemp._reading = true
        CpuTemp._finishSensorRead("45000")
        root._check(CpuTemp._sensorRetries === 0 && !CpuTemp._reading,
            "a CPU sensor that reads again gets its five retries back")
        CpuTemp._started = false
        root._check(!CpuTemp._sensorRetry.running,
            "stopping temperature monitoring cancels the sensor recovery timer")
        CpuTemp._sensorPath = tempPathWas
        CpuTemp._probeComplete = tempProbeWas
        CpuTemp._badSensorPaths = badSensorsWas
        CpuTemp._detectGeneration = tempGenerationWas
        ShellSettings.osdTempWarn = tempWarningWas
        CpuTemp._started = tempStartedWas

        const sampleWas = { temp: CpuTemp.temp, reading: CpuTemp.reading, recent: CpuTemp._recent,
            warmed: CpuTemp._warmedUp, hot: CpuTemp.hot, critical: CpuTemp.critical,
            hotCount: CpuTemp._hotCount, criticalCount: CpuTemp._criticalCount }
        CpuTemp._warmedUp = false
        CpuTemp._clearSampleState()
        for (const t of [71, 59, 82, 74]) CpuTemp._sample(t)
        root._check(CpuTemp.temp === 74 && Math.round(CpuTemp.reading) === 72 && CpuTemp._recent.length === 3,
            "a jumpy CPU sensor reads as the mean of its last three samples, while the alert logic keeps the raw one")
        CpuTemp._clearSampleState()
        CpuTemp._sample(60)
        root._check(CpuTemp.reading === 60,
            "a released temperature starts its mean afresh rather than averaging in a stale read")
        const hotLineWas = ShellSettings.tempHotThreshold
        ShellSettings.tempHotThreshold = 80
        CpuTemp._clearSampleState()
        CpuTemp._warmedUp = true
        for (const t of [90, 90, 90]) CpuTemp._sample(t)
        const hotOnRaw = CpuTemp.hot
        CpuTemp._sample(70)
        root._check(hotOnRaw && !CpuTemp.hot && CpuTemp.reading > 75,
            "a CPU temperature alert ends on the raw reading while the shown mean is still over its line")
        ShellSettings.tempHotThreshold = hotLineWas
        CpuTemp.temp = sampleWas.temp
        CpuTemp.reading = sampleWas.reading
        CpuTemp._recent = sampleWas.recent
        CpuTemp._warmedUp = sampleWas.warmed
        CpuTemp.hot = sampleWas.hot
        CpuTemp.critical = sampleWas.critical
        CpuTemp._hotCount = sampleWas.hotCount
        CpuTemp._criticalCount = sampleWas.criticalCount
    }

    function _checksWindowTextAndToolOutput(): void {
        const longWindowText = "x".repeat(Compositor.maxWindowTitleChars + 20)
        const boundedWindowText = SafeText.singleLineText(
            longWindowText, Compositor.maxWindowTitleChars)
        root._check(boundedWindowText.length === Compositor.maxWindowTitleChars
                && boundedWindowText.endsWith("…"),
            "compositor bounds client-controlled window text")
        root._check(SafeText.singleLineText("Editor\nspoof\u202E", 64)
                === "Editor spoof",
            "compositor sanitizes client-controlled window text")
        root._check(Compositor.windowTitle("\u25D0 build") === "build"
                && Compositor.windowTitle("\u280B cargo test") === "cargo test"
                && Compositor.windowTitle("\u2733 npm run dev") === "npm run dev",
            "a terminal's spinner glyph is not part of its window title")
        root._check(Compositor.windowTitle("\u25CF main.ts") === "\u25CF main.ts"
                && Compositor.windowTitle("* notes") === "* notes"
                && Compositor.windowTitle("\u2733") === "\u2733",
            "unsaved markers and a lone glyph stay in the window title")
        const hypr = Compositor.backend === "hyprland" ? Compositor._be : null
        if (hypr) {
            const keyboardWas = { layout: hypr.keyboardLayout, revision: hypr._keyboardRevision, count: hypr.keyboardLayoutCount,
                layouts: hypr.keyboardLayouts }
            const keyboardSnapshot = JSON.stringify({ keyboards: [null,
                { main: false, active_keymap: "English (US)" },
                { main: true, active_keymap: "French" }] })
            hypr._acceptKeyboardSnapshot(keyboardSnapshot, hypr._keyboardRevision)
            root._check(hypr.keyboardLayout === "French",
                "the keyboard snapshot selects the main keyboard and tolerates a missing entry")
            {
                const capsWas = { path: InputState._capsPath, caps: InputState.capsLock, shown: ShellSettings.barShowKeyboard }
                InputState._capsPath = "/sys/class/leds/silere-probe::capslock/brightness"
                InputState.capsLock = true
                ShellSettings.barShowKeyboard = true
                hypr._acceptKeyboardSnapshot(JSON.stringify({ keyboards: [{ main: true,
                    active_keymap: "English (US, international with dead keys, alternative layout)" }] }), hypr._keyboardRevision)
                const keys = Qt.createComponent("modules/bar/widgets/KeyboardWidget.qml").createObject(barFixtureHost)
                // no wait: the fake LED path fails its first read, which turns Caps Lock off
                keys.hoverActive = true
                const shown = root._findTrayNode(keys, item => item.text === keys.text && item.truncated !== undefined)
                root._check(keys.expanded && keys.text.endsWith("… CAPS") && shown && !shown.truncated,
                    "hovering a long keyboard layout with Caps Lock on cuts the name, not the CAPS (" + keys.text + ")")
                keys.destroy()
                InputState._capsPath = capsWas.path
                InputState.capsLock = capsWas.caps
                ShellSettings.barShowKeyboard = capsWas.shown
                hypr._acceptKeyboardSnapshot(keyboardSnapshot, hypr._keyboardRevision)
            }
            let activations = 0
            const onActivated = () => activations++
            hypr.workspaceActivated.connect(onActivated)
            hypr._eventConn.onRawEvent({ name: "focusedmonv2", data: String(hypr.focusedMonitor) + ",1" })
            hypr.workspaceActivated.disconnect(onActivated)
            root._check(activations === 0,
                "the pointer moving to another monitor is not a workspace switch, so the popup open there stays")
            // measured on 0.57.2: a start per captured window, its stop half a second later, the same events as a share
            const own = { due: 2, until: 2000, open: 0 }
            const dropped = [hypr.ownCast(own, "1,window", 1000), hypr.ownCast(own, "1,monitor", 1001),
                hypr.ownCast(own, "1,1", 1002), hypr.ownCast(own, "1,window", 1003),
                hypr.ownCast(own, "0,monitor", 1400), hypr.ownCast(own, "0,window", 1500),
                hypr.ownCast(own, "0,1", 1501), hypr.ownCast(own, "0,window", 1502)]
            root._check(dropped.join() === "true,false,true,false,false,true,true,false" && own.open === 0,
                "the preview's window captures never count as a share, and a real one beside them still does")
            root._check(!hypr.ownCast({ due: 1, until: 2000, open: 0 }, "1,window", 2000),
                "a capture that never came stops covering for a real share after a second")

            root._check(!hypr.focusedMonLosesWorkspace("DP-2,3", [{ name: "1" }, { name: "3" }])
                    && hypr.focusedMonLosesWorkspace("DP-2,26", [{ name: "d2" }])
                    && hypr.focusedMonLosesWorkspace("DP-2,26", [])
                    && hypr.focusedMonLosesWorkspace("DP-2", [{ name: "DP-2" }])
                    && !hypr.focusedMonLosesWorkspace("HDMI-A-1,name:web", [{ name: "name:web" }]),
                "focusedmon asks for the monitors only when no workspace carries the name it gives (quickshell#1427)")
            const submapWas = hypr.submap
            hypr._eventConn.onRawEvent({ name: "submap", data: "resize" })
            const submapEntered = hypr.submap === "resize" && Compositor.submap === "resize"
            hypr._eventConn.onRawEvent({ name: "submap", data: "(r)esize\n  (m)ove" })
            const submapOneLine = hypr.submap === "(r)esize (m)ove"
            hypr._eventConn.onRawEvent({ name: "submap", data: "default" })
            const submapDefault = hypr.submap === ""
            hypr._eventConn.onRawEvent({ name: "submap", data: "resize" })
            hypr._eventConn.onRawEvent({ name: "submap", data: "" })
            root._check(submapEntered && submapOneLine && submapDefault && hypr.submap === "" && Compositor.submap === "",
                "a submap's name follows hyprland's events on one line, and the normal keymap shows none")
            const askedAt = hypr._submapRevision
            hypr._acceptSubmapSnapshot('"resize"', askedAt)
            const startedInMode = hypr.submap === "resize"
            hypr._acceptSubmapSnapshot('"default"', askedAt)
            const startedNormal = hypr.submap === ""
            hypr._acceptSubmapSnapshot("unknown request", askedAt)
            hypr._acceptSubmapSnapshot("[]", askedAt)
            const oddReplies = hypr.submap === ""
            hypr._eventConn.onRawEvent({ name: "submap", data: "move" })
            hypr._acceptSubmapSnapshot('"resize"', askedAt)
            root._check(startedInMode && startedNormal && oddReplies && hypr.submap === "move",
                "a shell started inside a submap reads it once, and an event that lands first wins over that late answer")
            hypr.submap = submapWas
            const beforeLayoutEvent = hypr._keyboardRevision
            hypr.keyboardLayoutCount = 0
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "at-keyboard,English (US, intl.)" })
            hypr._acceptKeyboardSnapshot(JSON.stringify({ keyboards: [
                { main: true, layout: "us,fr", active_keymap: "French" }] }), beforeLayoutEvent)
            root._check(hypr.keyboardLayout === "English (US, intl.)" && hypr.keyboardLayoutCount === 2,
                "a layout event wins over an older devices snapshot while its layout count still arrives")
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "missing delimiter" })
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "at-keyboard," })
            hypr._acceptKeyboardSnapshot('{"keyboards":{}}', hypr._keyboardRevision)
            hypr._acceptKeyboardSnapshot("not JSON", hypr._keyboardRevision)
            root._check(hypr.keyboardLayout === "English (US, intl.)"
                    && hypr._keyboardRevision === beforeLayoutEvent + 1,
                "malformed keyboard events and snapshots preserve the last known layout")
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "hl-virtual-keyboard-wtype,error" })
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "hl-virtual-keyboard,English (US)" })
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "some-headphones-(avrcp),English (US)" })
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "usb-receiver-consumer-control,English (US)" })
            hypr._acceptKeyboardSnapshot(JSON.stringify({ keyboards: [
                { name: "hl-virtual-keyboard-wtype", main: true, active_keymap: "error" },
                { name: "at-translated-set-2-keyboard", main: false, active_keymap: "French" }] }),
                hypr._keyboardRevision)
            root._check(hypr.keyboardLayout === "French" && hypr._keyboardRevision === beforeLayoutEvent + 1,
                "a virtual keyboard's own keymap never replaces the physical keyboard's layout")
            hypr._eventConn.onRawEvent({ name: "activelayout", data: "launcher-snippet-virtual-keyboard,error" })
            hypr._acceptKeyboardSnapshot(JSON.stringify({ keyboards: [
                { name: "launcher-snippet-virtual-keyboard", main: true, layout: "us", active_keymap: "error" },
                { name: "at-translated-set-2-keyboard", main: false, layout: "fr", active_keymap: "French" }] }),
                hypr._keyboardRevision)
            root._check(hypr.keyboardLayout === "French" && hypr.keyboardLayoutCount === 1,
                "a client-named virtual keyboard is skipped too, and one layout counts as one")
            const layoutWidgetWas = ShellSettings.barShowKeyboard
            ShellSettings.barShowKeyboard = true
            const layoutWidget = Qt.createComponent("modules/bar/widgets/KeyboardWidget.qml").createObject(barFixtureHost)
            root._check(!layoutWidget.interactive, "the keyboard pill is passive with one layout")
            hypr._acceptKeyboardSnapshot(JSON.stringify({ keyboards: [
                { name: "at-translated-set-2-keyboard", main: true, layout: "us,fr,", active_keymap: "English (US)" }] }),
                hypr._keyboardRevision)
            root._check(hypr.keyboardLayoutCount === 2 && layoutWidget.interactive && !layoutWidget.hasSecondary,
                "the main keyboard's two configured layouts keep the one-click switch")
            hypr._acceptKeyboardSnapshot(JSON.stringify({ keyboards: [{ name: "at-translated-set-2-keyboard", main: true,
                layout: "us,us,de", variant: ",dvorak", active_keymap: "English (Dvorak)" }] }), hypr._keyboardRevision)
            root._check(JSON.stringify(hypr.keyboardLayouts) === '["us","us(dvorak)","de"]' && hypr.keyboardLayoutCount === 3,
                "each configured layout carries its variant, so two of one language can be told apart")
            layoutWidget.activated()
            root._check(layoutWidget.hasSecondary && ControlPopupState.open && ControlPopupState.kind === "keyboard"
                    && ControlPopupState.anchorSource === layoutWidget,
                "three keyboard layouts open an anchored picker and offer a way to cycle")
            ControlPopupState.close()
            layoutWidget.destroy()
            ShellSettings.barShowKeyboard = layoutWidgetWas
            hypr._acceptKeyboardSnapshot('{"keyboards":[]}', hypr._keyboardRevision)
            root._check(hypr.keyboardLayout === "",
                "a valid snapshot with no keyboard clears its removed layout")
            const keyboardProbe = hypr._keyboardProbe
            const keyboardCommandWas = keyboardProbe.command.slice()
            hypr._keyboardWanted = false
            const keyboardDeadline = Date.now() + 4000
            while (keyboardProbe.running && Date.now() < keyboardDeadline) discoveryClock.wait(10)
            keyboardProbe.command = ["sleep", "0.1"]
            let keyboardReads = 0
            const countKeyboardRead = () => { if (keyboardProbe.running) keyboardReads++ }
            keyboardProbe.runningChanged.connect(countKeyboardRead)
            hypr._keyboardWanted = true
            const refreshedKeyboard = JSON.stringify({ keyboards: [
                { main: true, layout: "us,fr,de", active_keymap: "German" }] })
            keyboardProbe.command = ["printf", "%s", refreshedKeyboard]
            hypr._refreshKeyboard()
            hypr._refreshKeyboard()
            const refreshDeadline = Date.now() + 3000
            while ((keyboardReads < 2 || keyboardProbe.running) && Date.now() < refreshDeadline) discoveryClock.wait(10)
            root._check(keyboardReads === 2 && !keyboardProbe.running
                    && hypr.keyboardLayout === "German" && hypr.keyboardLayoutCount === 3,
                "keyboard refreshes during an in-flight devices read coalesce into one follow-up read")
            keyboardProbe.command = ["sh", "-c", "sleep 0.1; exit 1"]
            hypr._refreshKeyboard()
            keyboardProbe.command = ["printf", "%s", JSON.stringify({ keyboards: [
                { main: true, layout: "fr", active_keymap: "French" }] })]
            hypr._refreshKeyboard()
            const failedRefreshDeadline = Date.now() + 3000
            while ((keyboardReads < 4 || keyboardProbe.running) && Date.now() < failedRefreshDeadline) discoveryClock.wait(10)
            root._check(keyboardReads === 4 && !keyboardProbe.running
                    && hypr.keyboardLayout === "French" && hypr.keyboardLayoutCount === 1,
                "a failed devices read still services the keyboard refresh requested while it was running")
            keyboardProbe.command = ["sleep", "0.1"]
            hypr._refreshKeyboard()
            hypr._refreshKeyboard()
            hypr._keyboardWanted = false
            const hiddenKeyboardDeadline = Date.now() + 3000
            while (keyboardProbe.running && Date.now() < hiddenKeyboardDeadline) discoveryClock.wait(10)
            discoveryClock.wait(20)
            root._check(keyboardReads === 5 && !keyboardProbe.running,
                "hiding the keyboard widget drops its queued devices read")
            if (keyboardProbe.running) keyboardProbe.running = false
            keyboardProbe.runningChanged.disconnect(countKeyboardRead)
            keyboardProbe.command = keyboardCommandWas
            hypr._keyboardWanted = Qt.binding(() => ShellSettings.barShowKeyboard)
            hypr.keyboardLayout = keyboardWas.layout
            hypr._keyboardRevision = keyboardWas.revision
            hypr.keyboardLayoutCount = keyboardWas.count
            hypr.keyboardLayouts = keyboardWas.layouts
            root._check(hypr.blurBlockerFrom('{"version": "0.55.4"}{"bool": true}') === "Needs Hyprland 0.56"
                    && hypr.blurBlockerFrom('{"tag": "v0.54.0"}') === "Needs Hyprland 0.56",
                "a Hyprland without the blur protocol is named on the blur row")
            root._check(hypr.blurBlockerFrom('{"version": "0.56.2"}{"option": "decoration:blur:enabled", "bool": false}') === "Off in Hyprland"
                    && hypr.blurBlockerFrom('{"version": "0.56.2"}{"bool": true}') === ""
                    && hypr.blurBlockerFrom('{"version": "1.0.0"}{"bool": true}') === ""
                    && hypr.blurBlockerFrom("") === "",
                "Hyprland's own blur switch is read, and an unreadable answer blames nothing")
            root._check(hypr.enforcesPermissions('{"option": "ecosystem:enforce_permissions", "bool": true, "set": true }')
                    && !hypr.enforcesPermissions('{"option": "ecosystem:enforce_permissions", "bool": false, "set": false }')
                    && !hypr.enforcesPermissions('{"option": "decoration:blur:enabled", "bool": true}')
                    && !hypr.enforcesPermissions(""),
                "the workspace preview knows when Hyprland would stop a capture to ask")
            const seqWas = hypr._eventSeq
            hypr._seqAtFlip = -1
            hypr._silentFlips = 0
            for (let i = 0; i < 4; i++) {
                hypr._eventSeq++
                hypr._noteFocusFlip()
            }
            const liveOk = !hypr._socketDead && !hypr._socketConfirm.running
            for (let i = 0; i < 3; i++) hypr._noteFocusFlip()
            const armedOnly = hypr._socketConfirm.running && !hypr._socketDead
            hypr._eventSeq++
            hypr._socketConfirm.stop()
            hypr._socketConfirm.triggered()
            const lateOk = !hypr._socketDead
            hypr._seqAtFlip = -1
            hypr._silentFlips = 0
            for (let i = 0; i < 4; i++) hypr._noteFocusFlip()
            hypr._socketConfirm.stop()
            hypr._socketConfirm.triggered()
            root._check(liveOk && armedOnly && lateOk && hypr._socketDead,
                "focus flips with socket events stay healthy; events landing after three silent flips keep the shell up, silence after them marks the socket dead")
            root._check(hypr.eventsLost === !hypr._unitRunsHere && Compositor.eventsLost === hypr.eventsLost,
                "a dead event socket that no unit restarts is reported, so the shell can say so instead of only logging it")
            hypr._socketConfirm.stop()
            hypr._socketDead = false
            hypr.eventsLost = false
            hypr._silentFlips = 0
            hypr._seqAtFlip = -1
            // the queued events land, then one more flip comes just before the deadline, its own event not yet read
            for (let i = 0; i < 4; i++) hypr._noteFocusFlip()
            hypr._eventSeq++
            hypr._noteFocusFlip()
            hypr._socketConfirm.stop()
            hypr._socketConfirm.triggered()
            root._check(!hypr._socketDead,
                "events that arrived during the confirmation keep the shell up, even with a flip right before its end")
            hypr._socketConfirm.stop()
            hypr._socketDead = false
            hypr._silentFlips = 0
            hypr._seqAtFlip = -1
            hypr._eventSeq = seqWas
            const tickWas = hypr._layoutTick
            hypr._eventConn.onRawEvent({ name: "workspace", data: "1" })
            const afterV1 = hypr._layoutTick
            hypr._eventConn.onRawEvent({ name: "workspacev2", data: "1,1" })
            root._check(afterV1 === tickWas && hypr._layoutTick === tickWas + 1,
                "a workspace switch rebuilds the models once, on the v2 event only")
            const twinTick = hypr._layoutTick
            for (const twin of ["focusedmonv2", "moveworkspace", "activespecialv2"])
                hypr._eventConn.onRawEvent({ name: twin, data: "1,x,PROBE-0" })
            root._check(hypr._layoutTick === twinTick && hypr._specialHeard["PROBE-0"] !== true,
                "a monitor crossing, a workspace move or a scratchpad toggle rebuilds the models once, not per twin event")
            hypr._eventSeq = seqWas
            root._check(hypr._workspaceId({ id: 3, name: "3" }) === 3
                    && hypr._workspaceId({ id: -1, name: "mail" }) === hypr.namedWorkspaceId
                    && hypr.namedWorkspaceId < -1337
                    && hypr._workspaceId({ id: -1340, name: "mail" }) === -1340
                    && hypr._workspaceId({ id: -1, name: "" }) === -1
                    && hypr._workspaceId(null) === -1,
                "a 0.57 named workspace reads as named, and only a missing one as no data")
            const specialMons = [
                { name: "DP-1", lastIpcObject: { specialWorkspace: { id: -98, name: "special:magic" } } },
                { name: "DP-2", lastIpcObject: { specialWorkspace: { id: 0, name: "" } } },
                { name: "DP-3", lastIpcObject: { specialWorkspace: { id: -97, name: "special:term" } } },
                { name: "DP-4", lastIpcObject: {} }, null]
            root._check(JSON.stringify(hypr.serialsFrom([
                    { lastIpcObject: { name: "eDP-1", serial: " 0x00001234 " } },
                    { lastIpcObject: { name: "DP-1", serial: "" } }, { lastIpcObject: { name: "DP-2" } },
                    { lastIpcObject: null }, null])) === '{"eDP-1":"0x00001234"}',
                "hyprland's monitor replies give a serial only where one was reported")
            const rules = hypr.rulesFrom(JSON.stringify([
                { workspaceString: "6", monitor: "desc:Acme Display 0x1234" }, { workspaceString: "7", monitor: "HDMI-A-1" },
                { workspaceString: "r[1-5]", monitor: "DP-1" }, { workspaceString: "name:web", monitor: "DP-1" },
                { workspaceString: "8" }, { workspaceString: "07", monitor: "DP-1" }, { workspaceString: "9", monitor: " DP-1 " },
                { workspaceString: "7", monitor: "DP-1" }, null]))
            root._check(JSON.stringify(rules) === '[{"id":6,"monitor":"desc:Acme Display 0x1234"},{"id":7,"monitor":"HDMI-A-1"},'
                    + '{"id":9,"monitor":"DP-1"},{"id":7,"monitor":"DP-1"}]'
                    && hypr.rulesFrom("not json").length === 0 && hypr.rulesFrom("{}").length === 0,
                "only a numbered workspace rule with a monitor homes an id")
            const outputs = [{ name: "DP-1", description: "Acme Display 0x1234 (DP-1)", make: "Acme", model: "Display", serial: "" },
                { name: "eDP-1", description: "", make: "Panel Co", model: "X1", serial: "A7" }]
            root._check(hypr.monitorMatches("DP-1", outputs[0]) && !hypr.monitorMatches("dp-1", outputs[0])
                    && hypr.monitorMatches("desc:Acme Display", outputs[0]) && hypr.monitorMatches("desc: Panel Co X1 A7", outputs[1])
                    && !hypr.monitorMatches("desc:", outputs[0]) && !hypr.monitorMatches("desc:Display", outputs[0])
                    && !hypr.monitorMatches("DP-1", null),
                "a rule names its monitor by output name or by the start of its description, as Hyprland matches")
            root._check(JSON.stringify(hypr.homesFrom(rules, outputs)) === '{"6":"DP-1","7":"DP-1","9":"DP-1"}'
                    && Object.keys(hypr.homesFrom(rules, [])).length === 0,
                "rules home ids on connected monitors only, and a later rule for an id wins")
            root._check(JSON.stringify(hypr.specialFromMonitors(specialMons, { "DP-3": true })) === '{"DP-1":"special:magic"}',
                "the first monitor read marks a special workspace shown before startup, unless an event spoke since")
            const specialWas = hypr._specialOn
            const heardWas = Object.assign({}, hypr._specialHeard)
            hypr._specialOn = { "DP-1": true, "DP-3": true }
            hypr._eventConn.onRawEvent({ name: "monitorremoved", data: "DP-1" })
            root._check(JSON.stringify(hypr._specialOn) === '{"DP-3":true}'
                    && hypr.specialFromMonitors(specialMons, hypr._specialHeard)["DP-1"] === undefined,
                "a disconnected output loses its special marker and a late startup snapshot cannot restore it")
            hypr._eventConn.onRawEvent({ name: "monitorremovedv2", data: "2,DP-3,Screen, with comma" })
            root._check(Object.keys(hypr._specialOn).length === 0,
                "the v2 monitor removal clears the correct output even when its description contains commas")
            hypr._specialOn = specialWas
            for (const key of Object.keys(hypr._specialHeard)) delete hypr._specialHeard[key]
            Object.assign(hypr._specialHeard, heardWas)
            hypr._eventSeq = seqWas
            const onNamed = { ref: "0xa", wsId: hypr.namedWorkspaceId, wsRef: hypr.namedWorkspaceId, focusRank: 2 }
            const noWorkspace = { ref: "0xb", wsId: -1, wsRef: -1, focusRank: 0 }
            root._check(WindowActions._chooseSource([noWorkspace, onNamed]) === onNamed
                    && WindowActions._chooseSource([noWorkspace]) === null,
                "a window on a named or special workspace can be found, and one on no workspace cannot")
            root._check(hypr._wsNumber({ id: 3, name: "3" }) === 3
                    && hypr._wsNumber({ id: -98, name: "special:magic" }) === -98
                    && hypr._wsNumber({ address: "4", name: "4" }) === 4
                    && hypr._wsNumber({ address: "special:magic", name: "special:magic" }) === -1
                    && hypr._wsNumber(null) === -1,
                "a window's workspace resolves from a numeric id or a 0.57 numbered address")
            root._check(hypr._missingWorkspaceId([{ id: 1 }, { id: 2 }],
                        [{ lastIpcObject: { workspace: { id: 2 } } },
                         { lastIpcObject: { workspace: { address: "4", name: "4" } } }]) === 4
                    && hypr._missingWorkspaceId([{ id: 1 }, { id: 4 }],
                        [{ lastIpcObject: { workspace: { id: 4 } } },
                         { lastIpcObject: { workspace: { id: -98, name: "special:magic" } } }, null]) === -1,
                "a window on a numbered workspace the model lacks is found; known and special ones are not")
            const closedWas = hypr._closedAddrs
            hypr._closedAddrs = ({})
            hypr._eventConn.onRawEvent({ name: "closewindow", data: "5561ab" })
            const ghost = { address: "5561ab", lastIpcObject: { address: "0x5561ab", workspace: { id: 2 } } }
            const live = { address: "77aa", lastIpcObject: { address: "0x77aa", workspace: { id: 1 } } }
            const kept = hypr._withoutClosed([ghost, live], hypr._closedAddrs)
            root._check(kept.length === 1 && kept[0] === live
                    && hypr._missingWorkspaceId([{ id: 1 }], hypr._withoutClosed([ghost, live], hypr._closedAddrs)) === -1,
                "a window hyprland closed stays off the bar when a stale client snapshot brings it back")
            hypr._eventConn.onRawEvent({ name: "openwindow", data: "5561ab,2,kitty,title" })
            root._check(hypr._withoutClosed([ghost], hypr._closedAddrs).length === 1,
                "a new window at a closed window's address shows again")
            for (let i = 0; i < 70; i++) hypr._eventConn.onRawEvent({ name: "closewindow", data: "f" + i })
            root._check(Object.keys(hypr._closedAddrs).length === 64
                    && hypr._closedAddrs["0xf69"] === true && hypr._closedAddrs["0xf0"] === undefined,
                "closed windows are remembered up to the newest 64")
            root._check(hypr._evictable(["0xa", "0xb", "0xc"], [{ address: "a" }, null]) === "0xb"
                    && hypr._evictable(["0xa", "0xb"], [{ address: "a" }, { address: "b" }]) === "0xa",
                "the closed-window memory forgets a window quickshell already dropped before a ghost it still lists")
            hypr._closedAddrs = closedWas
            const activeWas = hypr._activeAddr
            const unfocusedWas = hypr._unfocused
            const settleWas = hypr._refreshSettleTimer.running
            hypr._refreshSettleTimer.stop()
            const focusTickWas = hypr._layoutTick
            hypr._eventConn.onRawEvent({ name: "activewindowv2", data: "fa01" })
            hypr._eventConn.onRawEvent({ name: "activewindowv2", data: "fb02" })
            hypr._eventConn.onRawEvent({ name: "activewindowv2", data: "fa01" })
            const focusAsked = hypr._refreshSettleTimer.running || hypr._layoutTick !== focusTickWas
            const focusOrdered = hypr._focusOrder["fa01"] > hypr._focusOrder["fb02"]
            hypr._eventConn.onRawEvent({ name: "closewindow", data: "fb02" })
            root._check(!focusAsked && focusOrdered && hypr._focusOrder["fb02"] === undefined,
                "a focus change ranks windows from its own events, rebuilding nothing quickshell's own update did not")
            const stale = { address: "0xfa01", focusHistoryID: 0 }
            root._check(hypr.focusRankOf("fa01", stale) < hypr.focusRankOf("fc03", { address: "0xfc03", focusHistoryID: 0 })
                    && hypr.focusRankOf("fc03", { focusHistoryID: 2 }) === 2 && hypr.focusRankOf("fc03", null) === 9999
                    && hypr.focusRankOf("fc03", null, true) < hypr.focusRankOf("fa01", stale),
                "the focused window ranks first, then the ones focused this session, then hyprland's last listing")
            delete hypr._focusOrder["fa01"]
            hypr._refreshSettleTimer.stop()
            hypr._refreshAgain = false
            hypr._eventConn.onRawEvent({ name: "createworkspacev2", data: "7,7" })
            const createArmed = hypr._refreshSettleTimer.running
            hypr._eventConn.onRawEvent({ name: "createworkspacev2", data: "8,8" })
            root._check(createArmed && hypr._refreshAgain === false,
                "a new workspace runs the workspace checks without asking hyprland for every client")
            hypr._refreshSettleTimer.stop()
            hypr._refreshAgain = false
            hypr._closedAddrs = closedWas
            hypr._activeAddr = activeWas
            hypr._unfocused = unfocusedWas
            if (settleWas) hypr._refreshSettleTimer.restart()
            hypr._eventSeq = seqWas
            const refreshKeyWas = hypr._workspaceRefreshKey
            const refreshTriesWas = hypr._workspaceRefreshTries
            hypr._workspaceRefreshKey = ""
            hypr._eventConn.onRawEvent({ name: "changeworkspaceid", data: "3,5" })
            const idChangeRefreshes = hypr._workspaceRefreshKey === "id:3,5"
                && hypr._workspaceRefreshTries === 1
            for (let i = 0; i < 4; i++) hypr._requestWorkspaceRefresh("id:3,5")
            root._check(idChangeRefreshes && hypr._workspaceRefreshTries === 3,
                "a workspace id change asks for a fresh workspace list, at most three times for one gap")
            hypr._workspaceRefreshKey = refreshKeyWas
            hypr._workspaceRefreshTries = refreshTriesWas
            hypr._eventSeq = seqWas
            const replyWindows = [0, 1, 2].map(i => Qt.createQmlObject(
                "import QtQuick; QtObject { property string address: \"c" + i + "\"; property var lastIpcObject: ({}) }", root))
            let copyRebuilds = 0
            const countCopyRebuild = () => copyRebuilds++
            hypr._ipcCopiesChanged.connect(countCopyRebuild)
            const watchModelWas = hypr._ipcWatch.model
            hypr._ipcWatch.model = replyWindows
            discoveryClock.wait(1)
            const listRebuilds = copyRebuilds
            for (const w of replyWindows) w.lastIpcObject = { address: "0x" + w.address, focusHistoryID: 1 }
            const rebuiltInReply = copyRebuilds - listRebuilds
            discoveryClock.wait(1)
            hypr._ipcCopiesChanged.disconnect(countCopyRebuild)
            hypr._ipcWatch.model = watchModelWas
            discoveryClock.wait(1)
            for (const w of replyWindows) w.destroy()
            root._check(listRebuilds === 1 && rebuiltInReply === 0 && copyRebuilds === 2,
                "a new window list and a burst of window replies each rebuild the shared window copies once, after the event")
            const liveIpc = { address: "0xa1", workspace: { id: 2, name: "2" }, focusHistoryID: 3 }
            const copied = hypr.ipcCopiesOf([{ address: "a1", lastIpcObject: liveIpc }, null,
                { address: "", lastIpcObject: { address: "0x0" } }, { address: "b2", lastIpcObject: null }])
            root._check(Object.keys(copied).join() === "a1,b2" && copied.a1 !== liveIpc
                    && copied.a1.workspace.id === 2 && copied.a1.focusHistoryID === 3 && copied.b2 === null,
                "each window's IPC map is copied once, as plain data, under its address")
            const unsynced = { address: "d4" }
            const addressWas = hypr._addr(unsynced)
            hypr._addressOf.set(unsynced, "d4")
            const addressSynced = hypr._addr(unsynced)
            hypr._syncIpcCopies()
            root._check(addressWas === "" && addressSynced === "d4" && hypr._addr(unsynced) === "" && hypr._addr(null) === "",
                "the window models learn an address from the copy sync, never by reading the window, which signals it on every reply")
            hypr._addressOf.set(unsynced, "d4")
            const revWas = hypr._addressRev
            hypr._syncIpcCopies()
            const revOnChange = hypr._addressRev
            hypr._syncIpcCopies()
            root._check(revOnChange === revWas + 1 && hypr._addressRev === revOnChange,
                "a sync that changes the windows tells the active window and urgency to look again, and a reply with the same windows does not")
            const oddClass = "kit\u202Ety\n\u0007app"
            const cleaned = hypr._identity(oddClass)
            for (let i = 0; i < 300; i++) hypr._identity("probe-class-" + i)
            root._check(cleaned === SafeText.singleLineText(oddClass, Compositor.maxWindowIdentityChars)
                    && hypr._identity(oddClass) === cleaned && hypr._identity("__proto__") === "__proto__"
                    && hypr._identity(null) === "" && Object.keys(hypr._identities).length <= 256,
                "a window identity is cleaned once and remembered, any name included, in a bounded cache")
            root._check(hypr.monitorlessWorkspaceId([{ id: 2, monitor: { name: "A" } }, null, { id: -98, monitor: null },
                    { id: 4, monitor: null }]) === 4
                    && hypr.monitorlessWorkspaceId([{ id: 2, monitor: { name: "A" } }, { id: -98, monitor: null }]) === -1,
                "a numbered workspace with no monitor is found, so the bar asks for the workspace list again")
            root._check(!hypr._shortcuts.owns && hypr._shortcuts._held.length === 0,
                "a shell silere run did not start claims no Hyprland global shortcut")
        }
        root._check(SafeText.lastNonEmptyLine("warning: retrying\n\nfatal: no route\n\n", "fallback") === "fatal: no route",
            "lastNonEmptyLine skips trailing blank lines")
        root._check(SafeText.lastNonEmptyLine("fatal: no route\n\u202E\u0000\n", "fallback") === "fatal: no route"
                && SafeText.lastNonEmptyLine("\u202E\u0000", "fallback") === "fallback",
            "error summaries skip lines that become empty after sanitizing control characters")
        root._check(SafeText.lastNonEmptyLine("old\r\n  failed\r\n\t\r\n", "fallback") === "failed"
                && SafeText.lastNonEmptyLine("failed", "fallback") === "failed",
            "error summaries preserve Windows line endings and an unterminated final line")
        root._check(SafeText.lastNonEmptyLine("noise\n".repeat(10000) + "final failure\n", "fallback") === "final failure",
            "a long tool log still reports its final non-empty error")
        root._check(SafeText.lastNonEmptyLine("", "fallback") === "fallback"
                && SafeText.lastNonEmptyLine("   \n  \n", "fallback") === "fallback",
            "lastNonEmptyLine falls back on blank output")
    }

    // the probe shares the real system bus: it must never take the session's agent slot
    function _checkPolkitPrompt(): void {
        root._check(!PolkitPrompt.allowed && PolkitPrompt.agent === null && !PolkitPrompt.open,
            "a sandboxed shell leaves password prompts to the session's own agent")
        PolkitPrompt.decide(true)
        root._check(!PolkitPrompt._agentWanted && PolkitPrompt.agent === null && PolkitPrompt.looked,
            "another agent running keeps Silere's out for the session")
        root._check(PolkitPrompt.agentName("1297 /usr/lib/polkit-kde-authentication-agent-1") === "polkit-kde"
                && PolkitPrompt.agentName("44 /usr/libexec/hyprpolkitagent") === "hyprpolkitagent"
                && PolkitPrompt.agentName("") === "",
            "Devices names the agent that keeps password prompts by its program")
    }

    function _checksAudioAndSliders(): void {
        const near = (a, b) => Math.abs(a - b) < 0.0001
        root._check(near(Audio._out._stepFrom(0.43, 0.05), 0.45)
                && near(Audio._out._stepFrom(0.43, -0.05), 0.40)
                && near(Audio._out._stepFrom(0.45, 0.10), 0.55)
                && near(Audio._out._stepFrom(0.45, -0.05), 0.40),
            "a volume notch lands on the step grid from any starting level")
        // 64/127 from a headset's own buttons, 0.5027 from another mixer: a step to 0.50 would be dropped as no change
        root._check(near(Audio._out._stepFrom(64 / 127, -0.05), 0.45)
                && near(Audio._out._stepFrom(0.4973, 0.05), 0.55)
                && near(Audio._out._stepFrom(0.5027, -0.05), 0.45)
                && near(Audio._out._stepFrom(0.494, 0.05), 0.50),
            "a level just off a grid line steps past it, so a notch is never swallowed as no change")
        root._check(near(Audio._out._channelLimit({ volumes: [1.0, 0.8], volume: 0.9 }), 0.9)
                && Audio._out._channelLimit({ volumes: [0.5, 0.5], volume: 0.5 }) === 1
                && Audio._out._channelLimit({ volumes: [0.7], volume: 0.7 }) === 1
                && Audio._out._channelLimit({ volumes: [0, 0], volume: 0 }) === 1,
            "the volume cap holds for the louder channel of an unbalanced output, not only the average")
        root._check(CpuTemp.temperatureDemand(false, true, false, false)
                && !CpuTemp.temperatureDemand(false, true, true, false)
                && CpuTemp.temperatureDemand(true, false, true, false)
                && CpuTemp.temperatureDemand(false, false, true, true),
            "temperature polling sleeps for a hidden underline without silencing alerts")
        root._check(Audio.sinkLabel({ description: "s".repeat(300) }).length === 256,
            "audio service bounds PipeWire sink labels")
        const btSink = profile => ({ description: "Headset", isSink: true,
            properties: { "api.bluez5.profile": profile } })
        root._check(Audio.sinkLabel(btSink("headset-head-unit")) === "Headset · Call mode"
                && Audio.sinkLabel(btSink("a2dp-sink")) === "Headset"
                && Audio.sinkLabel({ description: "Headset", isSink: false,
                    properties: { "api.bluez5.profile": "headset-head-unit" } }) === "Headset"
                && Audio.sinkLabel({ description: "Speakers" }) === "Speakers",
            "a bluetooth output on its hands-free profile is named as call mode, a microphone never is")
        const alsa = (desc, profile) => ({ description: desc, isSink: true,
            properties: { "device.profile.description": profile } })
        const analog = alsa("Ryzen HD Audio Controller Analog Stereo", "Analog Stereo")
        const digital = alsa("Ryzen HD Audio Controller Digital Stereo (IEC958)", "Digital Stereo (IEC958)")
        root._check(Audio.sinkLabel(analog, [analog]) === "Ryzen HD Audio Controller"
                && Audio.sinkLabel(alsa("Analog Stereo", "Analog Stereo"), []) === "Analog Stereo",
            "an ALSA output drops its profile from its name")
        const sofCard = "Tiger Lake-LP Smart Sound Technology Audio Controller"
        const sofSpeaker = alsa(sofCard + " Speaker + Headphones", "Speaker + Headphones")
        const sofHdmi = alsa(sofCard + " HDMI / DisplayPort 3 Output", "HDMI / DisplayPort 3 Output")
        root._check(Audio.sinkLabel(analog, [analog, digital]) === "Analog Stereo · Ryzen HD Audio Controller"
                && Audio.sinkLabel(digital, [analog, digital]) === "Digital Stereo (IEC958) · Ryzen HD Audio Controller"
                && Audio.sinkLabel(sofHdmi, [sofSpeaker, sofHdmi]) === "HDMI / DisplayPort 3 Output · " + sofCard
                && Audio.sinkLabel(sofSpeaker, [sofSpeaker]) === sofCard,
            "two outputs of one card lead with what sets them apart, so a cut row still tells them apart")
        const sofNew = more => alsa(sofCard + " HDMI / DisplayPort 3 Output" + more, "HDMI / DisplayPort 3 Output")
        root._check(Audio.sinkLabel(sofNew(" (Stereo)"), [sofSpeaker, sofNew(" (Stereo)")]) === "HDMI / DisplayPort 3 Output · " + sofCard
                && Audio.sinkLabel(sofNew(" [Some Monitor 27] (5.1 Surround)"), []) === "Some Monitor 27",
            "what newer WirePlumber writes behind the profile does not put the card first again, and a monitor goes by its name")

        const audioStatus = JSON.parse(Audio._ipc.status())
        root._check(audioStatus.output.ready === Audio.ready
                && audioStatus.input.ready === Audio.micReady
                && audioStatus.output.name === Audio.sinkName
                && audioStatus.input.name === Audio.sourceName
                && audioStatus.output.volume >= 0 && audioStatus.output.volume <= 100
                && audioStatus.input.volume >= 0 && audioStatus.input.volume <= 100,
            "audio IPC reports bounded output and microphone state without opening a surface")
        const audioVolumeWas = Audio._out.targetVolume
        const micVolumeWas = Audio._in.targetVolume
        const headsetProfiles = [{ id: 77, type: "PipeWire:Interface:Device", info: { params: {
            EnumProfile: [{ index: 1, name: "a2dp-sink", priority: 10 },
                { index: 2, name: "a2dp-sink-sbc_xq", priority: 20 },
                { index: 3, name: "headset-head-unit", priority: 1 },
                { index: 4, name: "headset-head-unit-msbc", priority: 2 },
                { index: 5, name: "headset-head-unit", priority: 50, available: "no" },
                { index: -1, name: "a2dp-sink", priority: 100 },
                { index: "9", name: "a2dp-sink", priority: 100 }], Profile: [{ index: 1 }]
        } } }]
        const headsetModes = AudioMode.profilesFor(headsetProfiles, "77")
        root._check(headsetModes.listening === 2 && headsetModes.calls === 4 && headsetModes.active === "listening"
                && AudioMode.profilesFor(headsetProfiles, "78").calls === -1
                && AudioMode.profilesFor({}, "77").listening === -1,
            "headset mode discovery prefers supported profiles and rejects malformed indices or another device")
        root._check(AudioMode.kindOf("bap-sink") === "listening" && AudioMode.kindOf("bap-duplex") === "calls"
                && AudioMode.kindOf("off") === ""
                && AudioMode.deviceId({ ready: true, properties: { "device.api": "alsa", "device.id": 77 } }) === ""
                && AudioMode.deviceIdentity({ properties: { "api.bluez5.address": "AA_BB_CC_DD_EE_FF" } }) === "aa:bb:cc:dd:ee:ff",
            "headset modes cover classic and LE Audio while limiting switching to identified Bluetooth devices")
        root._check(Audio.bluetoothAddress({ name: "bluez_output.0A_1B_2C_3D_4E_5F.1", properties: {} }) === "0a:1b:2c:3d:4e:5f"
                && Audio.bluetoothAddress({ name: "alsa_output.pci", properties: { "api.bluez5.address": "junk" } }) === ""
                && Audio.bluetoothAddress(null) === ""
                && Bluetooth.batteryForAddress("0a:1b:2c:3d:4e:5f", [
                    { address: "AA:BB:CC:DD:EE:FF", connected: true, batteryAvailable: true, battery: 0.9 },
                    { address: "0A:1B:2C:3D:4E:5F", connected: true, batteryAvailable: true, battery: 0.1 }]) === 10
                && Bluetooth.batteryForAddress("0a:1b:2c:3d:4e:5f", [
                    { address: "0A:1B:2C:3D:4E:5F", connected: false, batteryAvailable: true, battery: 0.1 }]) === -1
                && Bluetooth.batteryForAddress("", [{ address: "", connected: true, batteryAvailable: true, battery: 0.5 }]) === -1,
            "an output's charge comes from the connected Bluetooth device its sink names, and from no other")
        const dropped = (wasHeadset, wasName, nextName, nextHeadset, wasListed, switching) =>
            Audio.headphonesDropped(wasHeadset, wasName, nextName, nextHeadset, wasListed, switching)
        root._check(dropped(true, "bluez_output.AA_BB_CC_DD_EE_FF.1", "alsa_output.speaker", false, false, false)
                && !dropped(true, "bluez_output.AA_BB_CC_DD_EE_FF.1", "alsa_output.speaker", false, true, false)
                && !dropped(true, "bluez_output.AA_BB_CC_DD_EE_FF.1", "usb_headset", true, false, false)
                && !dropped(false, "alsa_output.hdmi", "alsa_output.speaker", false, false, false)
                && !dropped(true, "bluez_output.AA_BB_CC_DD_EE_FF.1", "alsa_output.speaker", false, false, true)
                && !dropped(true, "bluez_output.AA_BB_CC_DD_EE_FF.1", "bluez_output.AA_BB_CC_DD_EE_FF.1", false, false, false)
                && !dropped(true, "", "alsa_output.speaker", false, false, false),
            "only headphones that vanish for a non-headset output count as dropped, never a switch the user made or a mode change")
        root._check(Bluetooth.connectedDevice("aa:bb:cc:dd:ee:ff", [{ address: "AA:BB:CC:DD:EE:FF", connected: true }]) !== null
                && Bluetooth.connectedDevice("aa:bb:cc:dd:ee:ff", [{ address: "AA:BB:CC:DD:EE:FF", connected: false }]) === null
                && Bluetooth.connectedDevice("", [{ address: "", connected: true }]) === null,
            "a lost headset counts as gone once BlueZ no longer lists it connected")
        const pauseWas = ShellSettings.mediaPauseOnDisconnect
        const pauses = []
        const fakePlayer = (name, playing, canPause) => ({ dbusName: name, isPlaying: playing, canPause: canPause,
            pause: () => pauses.push(name) })
        const lostPlayers = [fakePlayer("org.mpris.MediaPlayer2.spotify", true, true),
            fakePlayer("org.mpris.MediaPlayer2.playerctld", true, true),
            fakePlayer("org.mpris.MediaPlayer2.kdeconnect.mpris_000001", true, true),
            fakePlayer("org.mpris.MediaPlayer2.firefox", false, true),
            fakePlayer("org.mpris.MediaPlayer2.stream", true, false)]
        ShellSettings.mediaPauseOnDisconnect = true
        const pausedOn = Audio.pauseForSpeakers(lostPlayers)
        const pausedNames = pauses.join(",")
        ShellSettings.mediaPauseOnDisconnect = false
        const pausedOff = Audio.pauseForSpeakers(lostPlayers)
        ShellSettings.mediaPauseOnDisconnect = pauseWas
        root._check(pausedOn === 1 && pausedNames === "org.mpris.MediaPlayer2.spotify" && pausedOff === 0 && pauses.length === 1
                && ShellSettings._defaults.mediaPauseOnDisconnect === true,
            "headphone loss pauses each playing player that can pause, not playerctld's mirror or a phone's player, and nothing once switched off")
        Audio.beginProfileSwitch()
        root._check(Audio.profileSwitching && !Audio._out.enabled && !Audio._in.enabled
                && Audio.ready === audioStatus.output.ready && Audio.sinkName === audioStatus.output.name,
            "headset switching preserves the presented audio state and suspends queued volume writes")
        Audio._profilePresentation = Object.assign({}, Audio._profilePresentation, { muted: true, volume: 0, effectiveVolume: 0.43 })
        root._check(JSON.parse(Audio._ipc.status()).output.volume === 43 && Audio.uiVolume === 0,
            "audio status preserves the remembered level while a muted headset changes modes")
        root._check([Audio._ipc.setVolume(50), Audio._ipc.volumeUp(), Audio._ipc.volumeDown(), Audio._ipc.toggleMute(),
                Audio._ipc.setMicVolume(50), Audio._ipc.micUp(), Audio._ipc.toggleMicMute(), Audio._ipc.cycleInput(),
                Audio._ipc.cycleOutput()].every(reply => reply === "error: audio device is changing"),
            "audio IPC rejects edits during a headset transition instead of targeting a temporary fallback")
        Audio.endProfileSwitch()
        Audio._releaseProfilePresentation()
        root._check(!Audio.profileSwitching && Audio._profilePresentation === null,
            "finishing a headset transition releases its temporary presentation state")
        const keyboardRows = KeyboardBrightness.parseDevices("/org/freedesktop/UPower/KbdBacklight/led0\t0\t2\tfixture\n"
            + "/org/freedesktop/UPower/KbdBacklight/led1\t1\t0\tfixture\n"
            + "/org/freedesktop/UPower/KbdBacklight/led2\t3\t2\tfixture\n"
            + "/org/other\t1\t2\tfixture\n"
            + "/org/freedesktop/UPower/KbdBacklight/led3\t1\t2147483648\tfixture\n")
        root._check(keyboardRows.length === 1 && keyboardRows[0].level === 0 && keyboardRows[0].maximum === 2,
            "keyboard lighting accepts off and hides invalid or unsupported hardware levels")
        root._check(KeyboardBrightness.levelFile('s "/sys/devices/platform/x/leds/asus::kbd_backlight"') === "/sys/devices/platform/x/leds/asus::kbd_backlight/brightness"
                && ['s ""', "unknown", 's "/dev/leds/x"', 's "asus::kbd_backlight"'].every(id => KeyboardBrightness.levelFile(id) === ""),
            "a keyboard light's level is read from its own file, and through UPower where it names none")
        root._check(KeyboardBrightness.lightName('s "/sys/devices/platform/asus-nb-wmi/leds/asus::kbd_backlight"') === "asus"
                && KeyboardBrightness.lightName('s "tpacpi::kbd_backlight"') === "tpacpi"
                && KeyboardBrightness.lightName('s ":rgb:kbd_backlight"') === "rgb"
                && KeyboardBrightness.lightName('s ""') === "" && KeyboardBrightness.lightName("unknown") === ""
                && KeyboardBrightness.lightName('s "evil\\"$(x)::kbd"') === "evilx",
            "a keyboard light is named by its LED's device, and nothing but name characters reaches the label")
        const namedLights = KeyboardBrightness.choicesFor([{ key: "a", identity: 's "asus::kbd_backlight"' },
            { key: "b", identity: 's "dell::kbd_backlight"' }, { key: "c", identity: "unknown" }]).map(c => c.label)
        const twinLights = KeyboardBrightness.choicesFor([{ key: "a", identity: 's "asus::kbd_backlight"' },
            { key: "b", identity: 's "asus::kbd_backlight_1"' }]).map(c => c.label)
        root._check(KeyboardBrightness.choicesFor([{ key: "all", identity: 's ""' }, { key: "a", identity: 's "asus::kbd_backlight"' }])[0].label
                    === "All keyboard lights", "UPower's light for every keyboard light says so")
        root._check(namedLights.join("|") === "Keyboard light · asus|Keyboard light · dell|Keyboard light 3"
                && twinLights.join("|") === "Keyboard light 1|Keyboard light 2",
            "several keyboard lights are told apart by name, and a nameless or repeated one keeps its number")
        root._check(Audio._ipc.setVolume(-1).indexOf("error:") === 0
                && Audio._ipc.setVolume(101).indexOf("error:") === 0
                && Audio._ipc.setMicVolume(-1).indexOf("error:") === 0
                && Audio._ipc.setMicVolume(101).indexOf("error:") === 0
                && Audio._out.targetVolume === audioVolumeWas && Audio._in.targetVolume === micVolumeWas,
            "audio IPC rejects out-of-range percentages before changing either device")
        if (!Audio.ready) {
            root._check([Audio._ipc.setVolume(50), Audio._ipc.volumeUp(),
                    Audio._ipc.volumeDown(), Audio._ipc.toggleMute()].every(reply => reply.indexOf("error:") === 0),
                "audio IPC reports an unavailable output without pretending to change it")
        }
        if (!Audio.micReady) {
            root._check([Audio._ipc.setMicVolume(50), Audio._ipc.micUp(),
                    Audio._ipc.micDown(), Audio._ipc.toggleMicMute()].every(reply => reply.indexOf("error:") === 0),
                "audio IPC reports an unavailable microphone without pretending to change it")
        }
        if (Audio.sinks.length < 2 && Audio.sources.length < 2) {
            root._check(Audio._ipc.cycleOutput().indexOf("error:") === 0
                    && Audio._ipc.cycleInput().indexOf("error:") === 0,
                "audio IPC explains when there is no alternative device to cycle to")
        }

        const track = sliderTrackFactory.createObject(root, {
            width: 100, value: 0.5, min: 0, max: 1, step: 0.1
        })
        let trackChanged = -1
        track.changed.connect(value => trackChanged = value)
        track.nudge(1, 10)
        root._check(track.shownValue === 1 && trackChanged === 1,
            "slider scroll steps stop at the maximum")
        track.nudge(-1, 10)
        root._check(track.shownValue === 0 && trackChanged === 0,
            "slider scroll steps stop at the minimum")
        root._check(track._posToVal(0) === 0 && track._posToVal(100) === 1,
            "slider inset endpoints preserve the full range")
        track.nudge(1, 5)
        track._press(track._thumbCenter + 5)
        const heldOnGrab = track.shownValue === 0.5
        track._drag(track._thumbCenter + 5 + 8.6)
        const draggedFromGrab = track.shownValue === 0.6
        track._press(95)
        root._check(heldOnGrab && draggedFromGrab && track.shownValue === 1,
            "pressing the slider handle off centre holds its value, and a press on the rail still jumps")
        track._release()
        track.nudge(-1, 10)
        const limited = sliderTrackFactory.createObject(root, { width: 100, value: 0.01 })
        let requestedLevel = -1
        limited.changed.connect(value => {
            requestedLevel = value
            limited.value = Math.max(0.01, value)
        })
        limited._press(limited.width / 2)
        limited._drag(0)
        limited._release()
        root._check(requestedLevel === 0 && limited.value === 0.01 && limited.shownValue === 0.01,
            "releasing a live slider settles the thumb at the backing device's actual floor")
        limited.commitOnRelease = true
        requestedLevel = -1
        limited._press(limited.width / 2)
        limited._drag(0)
        limited._release()
        root._check(requestedLevel === 0 && limited.shownValue === limited.value && !limited.previewing,
            "releasing a deferred slider shows the actual level when the device keeps its old value")
        limited.value = 0.02
        limited.value = 0.01
        requestedLevel = -1
        limited.nudge(-1, 1)
        limited._settleSteps()
        root._check(requestedLevel === 0 && limited.shownValue === limited.value && !limited.previewing,
            "settling a deferred slider step shows the actual level when the device keeps its old value")
        limited.destroy()
        track.min = 0.5; track.max = 3; track.step = 0.05
        root._check(track.minimumValue === 0.5 && track.maximumValue === 3
                && track.stepSize === 0.05,
            "slider accessibility exposes its live bounds and increment")
        root._check(String(track._snap(1.9)) === "1.9" && String(track._snap(0.96)) === "0.95",
            "slider steps land on the grid without float residue")
        track.min = 0; track.max = 1; track.step = 0.1
        track.Accessible.increaseAction()
        root._check(track.shownValue === 0.1 && trackChanged === 0.1,
            "accessible slider increase uses the configured increment")
        track.Accessible.decreaseAction()
        root._check(track.shownValue === 0 && trackChanged === 0,
            "accessible slider decrease uses the configured increment")
        track.step = 0.3
        track.value = 1
        track.nudge(-1, 1)
        root._check(near(track.shownValue, 0.9),
            "stepping back from an uneven slider maximum reaches the nearest grid point")
        track.nudge(-1, 2)
        root._check(near(track.shownValue, 0.3),
            "larger slider nudges count grid steps after leaving an uneven endpoint")
        track.value = 0
        track.step = 0
        track.max = 200
        track.Accessible.increaseAction()
        root._check(track.stepSize === 2 && track.shownValue === 2 && trackChanged === 2,
            "continuous slider accessibility reports the effective nudge increment")
        track.Accessible.decreaseAction()
        track.max = 1; track.value = 0.5
        track.nudgeStep = 5 / 7200
        track.Accessible.increaseAction()
        root._check(near((track.shownValue - 0.5) * 7200, 5)
                && near(track._posToVal(track.endInset + track._railWidth * 0.12345), 0.12345),
            "continuous playback controls move five seconds on a long track while pointer seeking stays exact")
        track.nudge(-1, 10)
        root._check(near(track.shownValue * 7200, 3555),
            "a larger continuous seek counts ten time increments rather than ten percent of the track")
        track.nudgeStep = 0
        track.value = 0
        track.max = 1; track.step = 0.1
        track.enabled = false
        trackChanged = -1
        track.Accessible.increaseAction()
        root._check(track.shownValue === 0 && trackChanged === -1,
            "disabled slider ignores accessibility and programmatic nudges")
        track.enabled = true
        track.interactive = false
        track.nudge(1, 1)
        root._check(track.shownValue === 0,
            "non-interactive slider ignores scroll steps")
        track.interactive = true
        track.commitOnRelease = true
        track.value = 0.25
        trackChanged = -1
        track._press(track._thumbCenter)
        track._drag(track._thumbCenter + 1)
        track.value = 0.3
        track._release()
        root._check(trackChanged === -1 && track.shownValue === 0.3 && !track.dragging,
            "holding a seek handle still lets playback advance without seeking back on release")
        track.value = 0.15
        track.nudge(1, 1)
        const pendingAtGrab = track.shownValue
        track._press(track._thumbCenter)
        track.value = 0.16
        track._release()
        root._check(trackChanged === pendingAtGrab && !track._stepPending,
            "grabbing a seek handle after a keyboard step preserves that pending seek until release")
        track.value = 0.25
        trackChanged = -1
        track.interactionKey = "first track"
        track._press(85)
        root._check(track.dragging && trackChanged === -1 && track.shownValue > 0.8,
            "a playback seek previews its destination without changing playback before release")
        track.wheelKey = "probe-slider-target"
        Scroll._processDelta(60, track.wheelKey, 120, 2, 0)
        track.interactionKey = "next track"
        root._check(Scroll._processDelta(60, track.wheelKey, 120, 2, 0) === 0,
            "changing a slider target also discards the previous wheel remainder")
        track._drag(95)
        track._release()
        root._check(!track.dragging && trackChanged === -1 && track.shownValue === track.value,
            "changing tracks cancels a seek so its release cannot reposition the new track")
        track._press(85)
        track._release()
        root._check(trackChanged > 0.8 && !track.dragging,
            "a fresh seek after a track change commits normally")
        trackChanged = -1
        track.value = 0.15
        track.nudge(1, 1)
        const steppedTo = track.shownValue
        track.value = 0.16
        const seekWaits = trackChanged === -1 && track.shownValue === steppedTo && steppedTo > 0.16
        discoveryClock.wait(Scroll.sliderRestMs + 60)
        const seekLanded = trackChanged === steppedTo
        trackChanged = -1
        track.nudge(1, 1)
        track._press(85)
        discoveryClock.wait(Scroll.sliderRestMs + 60)
        const dragHeld = trackChanged === -1
        track._release()
        root._check(seekWaits && seekLanded && dragHeld && trackChanged > 0.8,
            "a stepped seek holds its target while playback moves and seeks there once the steps rest, unless a drag takes over")
        trackChanged = -1
        track._press(85)
        track.visible = false
        track._release()
        track.nudge(1, 1)
        root._check(!track.dragging && trackChanged === -1,
            "hiding a slider cancels unfinished input and rejects accessibility changes")
        track.visible = true
        track._press(85)
        track.interactive = false
        track._release()
        root._check(trackChanged === -1 && track.shownValue === track.value,
            "losing seek capability cancels its preview without committing")
        track.interactive = true
        for (const rangeChange of [{ key: "max", value: 2 },
                { key: "min", value: 0.1 }, { key: "step", value: 0.2 }]) {
            trackChanged = -1
            track._press(85)
            Scroll._processDelta(60, track.wheelKey, 120, 2, 0)
            track[rangeChange.key] = rangeChange.value
            track._drag(95)
            track._release()
            root._check(!track.dragging && trackChanged === -1
                    && track.shownValue === track.value
                    && Scroll._processDelta(60, track.wheelKey, 120, 2, 0) === 0,
                "changing slider " + rangeChange.key + " cancels its drag and wheel remainder")
            Scroll.resetControl(track.wheelKey)
        }
        track.wheelKey = "probe-slider-old-key"
        Scroll._processDelta(60, track.wheelKey, 120, 2, 0)
        track.wheelKey = "probe-slider-new-key"
        root._check(Scroll._processDelta(60, "probe-slider-old-key", 120, 2, 0) === 0,
            "changing a slider wheel key clears the old control's unfinished gesture")
        Scroll.resetControl("probe-slider-old-key")
        const stopsFor = (min, max, step) => {
            track.min = min; track.max = max; track.step = step
            return track._stopCount
        }
        root._check(stopsFor(1, 10, 1) === 8 && stopsFor(0, 24, 4) === 5 && stopsFor(50, 105, 5) === 10
                && stopsFor(0, 1, 0.3) === 3 && stopsFor(0, 1, 0.05) === 0 && stopsFor(0, 1, 0) === 0,
            "a slider marks the inner stops of a short grid and leaves a fine or continuous one plain")
        track.destroy()
        const spineScaleWas = ShellSettings.uiScale
        const spineSlider = sliderRowFactory.createObject(barFixtureHost)
        const spineToggle = toggleRowFactory.createObject(barFixtureHost, { glyph: "󰕰" })
        const labelX = (row, text) => {
            const label = root._findTrayNode(row, item => item.text === text && item.font !== undefined)
            return label ? label.mapToItem(row, 0, 0).x : -1
        }
        const spines = []
        for (const scale of [1, 1.5]) {
            ShellSettings.uiScale = scale
            spines.push([labelX(spineSlider, "Probe slider"), labelX(spineToggle, "Probe toggle")])
        }
        ShellSettings.uiScale = spineScaleWas
        root._check(spines.every(pair => pair[0] > 0 && pair[0] === pair[1]) && spines[1][0] > spines[0][0],
            "a slider row's label stays on the toggle rows' column when large type widens the glyph slot")
        // a page goes invisible as its fade ends: a row laid out by its own effective visibility shifted then, and back
        const shade = drawerContentFactory.createObject(barFixtureHost)
        spineSlider.parent = shade
        const labelShown = labelX(spineSlider, "Probe slider")
        shade.visible = false
        const labelHidden = labelX(spineSlider, "Probe slider")
        spineSlider.parent = barFixtureHost
        shade.destroy()
        root._check(labelShown > 0 && labelHidden === labelShown,
            "a row keeps its glyph slot while its page is out of sight, so showing the page relays nothing out")
        spineSlider.destroy()
        spineToggle.destroy()

        const deviceSlider = quickSliderFactory.createObject(barFixtureHost, {
            width: 320, value: 0.25, accessibleName: "Probe device"
        })
        const deviceTrack = deviceSlider.children.find(child => typeof child._press === "function")
        let deviceMoves = 0
        deviceSlider.moved.connect(value => { deviceMoves++; deviceSlider.value = value })
        const hasInteractionKey = typeof deviceSlider.interactionKey === "string"
        if (hasInteractionKey) deviceSlider.interactionKey = "device-a"
        deviceTrack._press(deviceTrack.width * 0.8)
        root._check(deviceTrack.dragging && deviceMoves > 0,
            "a device slider accepts a drag on the original target")
        deviceMoves = 0
        deviceSlider.value = 0.1
        if (hasInteractionKey) deviceSlider.interactionKey = "device-b"
        deviceTrack._drag(deviceTrack.width * 0.9)
        deviceTrack._release()
        root._check(deviceMoves === 0 && !deviceTrack.dragging
                && Math.abs(deviceTrack.shownValue - 0.1) < 0.0001,
            "a device change through the menu wrapper cancels the old drag")
        let glyphActions = 0, expandActions = 0
        deviceSlider.glyphClickable = true
        deviceSlider.expandable = true
        deviceSlider.glyphClicked.connect(() => glyphActions++)
        deviceSlider.expandToggled.connect(() => expandActions++)
        const deviceGlyph = root._findTrayNode(deviceSlider, child => child.Accessible.name === "Mute probe device")
        deviceSlider.visible = false
        if (deviceGlyph) deviceGlyph.Accessible.pressAction()
        deviceSlider._requestExpand()
        root._check(deviceGlyph && !deviceGlyph.Accessible.focusable
                && glyphActions === 0 && expandActions === 0,
            "hidden device controls reject mute and expansion actions")
        deviceSlider.visible = true
        if (deviceGlyph) deviceGlyph.Accessible.pressAction()
        deviceSlider._requestExpand()
        root._check(glyphActions === 1 && expandActions === 1,
            "showing device controls restores their guarded actions")
        deviceSlider.destroy()
        const appSliderA = quickSliderFactory.createObject(barFixtureHost, {
            width: 320, wheelKey: "appvolume", interactionKey: "app-a"
        })
        const appSliderB = quickSliderFactory.createObject(barFixtureHost, {
            width: 320, wheelKey: "appvolume", interactionKey: "app-b"
        })
        const appTrackA = appSliderA.children.find(child => typeof child._press === "function")
        const appTrackB = appSliderB.children.find(child => typeof child._press === "function")
        root._check(appTrackA.wheelKey !== appTrackB.wheelKey
                && Scroll._processDelta(30, appTrackA.wheelKey, 60, 1, 0) === 0
                && Scroll._processDelta(30, appTrackB.wheelKey, 60, 1, 0) === 0
                && Scroll._processDelta(30, appTrackA.wheelKey, 60, 1, 0) === 1
                && Scroll._processDelta(30, appTrackB.wheelKey, 60, 1, 0) === 1,
            "each app slider accumulates touchpad steps only for its own target")
        appSliderA.destroy()
        appSliderB.destroy()
        const iconSlider = quickSliderFactory.createObject(barFixtureHost, { width: 320, glyph: "󰕾" })
        const sliderGlyph = root._findTrayNode(iconSlider, item => item.text === "󰕾")
        root._check(sliderGlyph && sliderGlyph.visible, "a slider with no icon shows its glyph")
        iconSlider.glyphSource = "file:///usr/share/icons/silere-probe-missing.svg"
        root._check(root._findTrayNode(iconSlider, item => item.status === Image.Loading) && sliderGlyph && !sliderGlyph.visible,
            "a slider icon that is still loading shows no glyph in its place")
        iconSlider.destroy()

    }

    function _checksUpdatesSysInfoAndGestures(): void {
        const toolsWas = SystemTools._tools
        const familyWas = SystemTools.packageFamily
        const readyWas = SystemTools.ready
        const includeAurWas = ShellSettings.updatesIncludeAur
        ShellSettings.updatesIncludeAur = true
        const updateCommand = function(family, tools) {
            SystemTools.packageFamily = family
            SystemTools._tools = tools
            SystemTools.ready = true
            return Updates._cmd()
        }
        root._check(updateCommand("pacman", { checkupdates: true }).includes("checkupdates"),
            "package updates build the pacman command")
        root._check(!SystemTools.hasTimeout
                || Updates._limit(10, "checker").startsWith("timeout -k 2 10 "),
            "package update timeouts force helpers down after the TERM grace")
        const pacmanAurCommand = updateCommand("pacman", { checkupdates: true, paru: true })
        root._check(pacmanAurCommand.includes("aurrc=$?")
                && pacmanAurCommand.includes('[ "$aurrc" -ne 1 ]'),
            "package updates distinguish an empty AUR result from helper failure")
        root._check(updateCommand("pacman", { paru: true }).includes("paru -Qu"),
            "package updates build the AUR fallback command")
        root._check(Updates._cmd().includes('[ "$rc" -ne 1 ]'),
            "the AUR-only checker treats timeouts as failures")
        const trackingWas = ShellSettings.updatesWidget
        ShellSettings.updatesWidget = false
        ShellSettings.updatesIncludeAur = false
        updateCommand("pacman", { paru: true })
        const sectionType = Qt.createComponent(Qt.resolvedUrl("modules/menu/settings/SettingsUpdatesSection.qml"))
        const section = sectionType.createObject(barFixtureHost, { width: 420 })
        const track = root._findTrayNode(section, item => item.key === "updatesWidget")
        const aur = root._findTrayNode(section, item => item.key === "updatesIncludeAur")
        root._check(track && aur && !track._canToggle && aur._canToggle
                && track.dependsNote.includes("AUR"),
            "the Updates page offers the AUR option before tracking when the helper is the only checker")
        if (aur) aur._activate()
        root._check(track && track._canToggle && Updates.manager === "aur" && !ShellSettings.updatesWidget,
            "including AUR packages unlocks tracking without turning it on")
        if (section) section.destroy()
        ShellSettings.updatesIncludeAur = false
        updateCommand("pacman", { checkupdates: true, paru: true })
        const repoSection = sectionType.createObject(barFixtureHost, { width: 420 })
        const repoAur = root._findTrayNode(repoSection, item => item.key === "updatesIncludeAur")
        let repoFold = repoAur ? repoAur.parent : null
        while (repoFold && repoFold.expanded === undefined) repoFold = repoFold.parent
        const foldedOff = repoFold && repoFold.expanded === false && !Updates.aurOnly
        ShellSettings.updatesWidget = true
        root._check(foldedOff && repoFold.expanded === true,
            "with a repository checker, the AUR option folds under tracking like other dependent rows")
        const updateButton = root._findTrayNode(repoSection, item => item.accessibleName === "Update")
        const countWas = Updates.count
        Updates.count = 3
        root._check(updateButton && !updateButton.visible && Settings.terminalPrefix.length === 0,
            "the package Update button hides when no terminal is available")
        SystemTools._tools = { checkupdates: true, paru: true, kitty: true }
        root._check(updateButton?.visible, "the package Update button appears with a terminal and pending packages")
        const repoCountWas = Updates.repoCount
        const aurCountWas = Updates.aurCount
        const flatpakCountWas = Updates.flatpakCount
        Updates.repoCount = 0
        Updates.aurCount = 0
        Updates.flatpakCount = 1
        const flatpakOnly = Updates.upgradeArgv[2]?.includes("TERM; flatpak update;")
        Updates.repoCount = 2
        const mixed = Updates.upgradeArgv[2]?.includes("sudo pacman -Syu && flatpak update;")
        Updates.repoCount = repoCountWas
        Updates.aurCount = aurCountWas
        Updates.flatpakCount = flatpakCountWas
        root._check(flatpakOnly && mixed,
            "a Flatpak-only list updates Flatpaks directly and a mixed list updates system packages first")
        Updates.count = 0
        root._check(updateButton && !updateButton.visible, "the package Update button hides at zero packages")
        Updates.count = countWas
        ShellSettings.updatesWidget = false
        if (repoSection) repoSection.destroy()
        // a list closing under its row keeps its entries while it folds: emptied first, the fold animated a blank card
        const recentWas = ShellUpdate.recentCommits
        const foldMotionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        ShellUpdate.recentCommits = [{ subject: "probe recent fold", hash: "abc1234" }]
        // a window of its own: off-window, the list never lays out and the section has no height to fold
        const foldHost = keyboardFixtureFactory.createObject(root)
        const foldSection = sectionType.createObject(foldHost.contentItem, { width: 420 })
        foldHost.input.wait(20)
        const recentRows = () => root._findTrayNode(foldSection, item => item.textRole === "subject"
            && item.model !== undefined && item.model.length > 0 && item.model[0].subject === "probe recent fold")
        const recentClosedEmpty = recentRows() === null
        foldSection._recentOpen = true
        foldHost.input.wait(Motion.medium + 80)
        const recentOpenRows = recentRows() !== null
        foldSection._recentOpen = false
        const recentFoldingRows = recentRows() !== null
        foldHost.input.wait(Motion.fast + 150)
        root._check(recentClosedEmpty && recentOpenRows && recentFoldingRows && recentRows() === null,
            "an Updates list keeps its entries while it folds shut and frees them once folded")
        foldSection.destroy()
        foldHost.destroy()
        ShellUpdate.recentCommits = recentWas
        ShellSettings.reduceMotion = foldMotionWas
        ShellSettings.updatesIncludeAur = false
        updateCommand("", { apt: true, paru: true })
        root._check(Updates.manager === "apt" && !Updates.canConfigureAur,
            "an unidentified distro prefers its available repository checker")
        updateCommand("", { yay: true })
        root._check(Updates.canConfigureAur && !Updates.supported,
            "a fallback AUR checker is available to configure and waits for opt-in")
        ShellSettings.updatesIncludeAur = true
        root._check(Updates.manager === "aur", "the fallback helper is selected after opting in")
        Updates.count = 2
        Updates.repoCount = 2
        Updates.lastFailed = true
        ShellSettings.updatesIncludeAur = false
        root._check(!Updates.supported && Updates.count === 0 && !Updates.lastFailed,
            "turning off the sole checker clears the package badge and its previous error")
        ShellSettings.updatesIncludeAur = true
        updateCommand("apt", { apt: true })
        ShellSettings.updatesWidget = trackingWas
        root._check(updateCommand("apt", { apt: true }).includes("LC_ALL=C apt-get -s -q upgrade --with-new-pkgs"),
            "package updates simulate apt upgrade including new dependencies")
        root._check(updateCommand("dnf", { dnf: true }).includes("dnf -q check-update"),
            "package updates build the dnf command")
        root._check(updateCommand("zypper", { zypper: true }).includes("zypper -q list-updates"),
            "package updates build the zypper command")
        root._check(updateCommand("xbps", { "xbps-install": true }).includes("xbps-install -Mun"),
            "package updates build the XBPS command")
        const parseUpgrade = (events, total, state = Updates._emptyUpgrade) => events.reduce((next, event) =>
            Updates.parseUpgradeLine("[2026-01-01T10:00:00+0000] " + event, next, total), state)
        const sync = "[PACMAN] synchronizing package lists"
        const prepare = "[PACMAN] starting full system upgrade"
        const install = "[ALPM] transaction started"
        const complete = "[ALPM] transaction completed"
        const hook = "[ALPM] running 'example.hook'..."
        const syncing = parseUpgrade([sync], 3)
        root._check(syncing.phase === "Syncing" && !syncing.transaction, "a pacman sync reports Syncing")
        const aborted = parseUpgrade([sync, prepare], 3)
        root._check(aborted.phase === "Preparing" && aborted.total === 3 && !aborted.transaction,
            "a full upgrade aborted at its prompt remains in Preparing without a transaction")
        const single = parseUpgrade([install, "[ALPM] installed alpha (1.0)"], 3)
        root._check(single.phase === "Installing" && single.done === 1 && single.total === 0,
            "a standalone install counts packages without a full-upgrade total")
        const repoEvents = [install, "[ALPM] upgraded alpha (1.0 -> 2.0)",
            "[ALPM] installed beta (1.0)", "[ALPM] removed gamma (1.0)"]
        const repo = parseUpgrade([sync, prepare].concat(repoEvents), 3)
        root._check(repo.phase === "Installing" && repo.done === 3 && repo.total === 3 && repo.name === "gamma",
            "a repository upgrade counts three package operations and records the last package name")
        const hooked = parseUpgrade([hook], 3, repo)
        root._check(hooked.phase === "Finishing" && hooked.done === 3
                && parseUpgrade([complete, hook], 3, hooked).phase === "Completed",
            "hooks after the last package show Finishing and leave the completed transaction intact")
        const helper = parseUpgrade([sync, prepare].concat(repoEvents, [hook, complete, install,
            "[ALPM] reinstalled delta (1.0)", "[ALPM] downgraded epsilon (2.0 -> 1.0)", complete]), 5)
        root._check(helper.phase === "Completed" && helper.done === 5 && helper.total === 5,
            "a paru upgrade keeps counting across its repository and AUR transactions")
        const success = Updates.upgradeOutcome(0, true)
        root._check(success.refresh && success.error === "", "exit zero requests a package refresh")
        const failed = Updates.upgradeOutcome(7, repo.transaction)
        root._check(failed.refresh && failed.error === "Update failed (exit 7)",
            "a nonzero exit after a transaction reports the upgrade failure and counts again what is left")
        const stopped = Updates.upgradeOutcome(1, aborted.transaction)
        root._check(!stopped.refresh && stopped.error === "Update stopped (exit 1)",
            "exit before a transaction reports that the command stopped")
        root._check([129, 130, 143].every(code => Updates.upgradeOutcome(code, false).error === ""),
            "closing the terminal or interrupting before a transaction returns quietly")
        root._check(Updates._countFrom("42\npackage") === 42
                && Updates._countFrom("42oops") === -1
                && Updates._countFrom("-1") === -1
                && Updates._countFrom("999999") === -1,
            "package updates reject malformed or implausible counts")
        const updatesWidgetWas = ShellSettings.updatesWidget
        // No package command should launch while exercising result publication.
        SystemTools.ready = false
        ShellSettings.updatesWidget = true
        Updates._acceptCheckResult(0, "3\none 1 -> 2\n")
        const lastGoodPackages = Updates.packages
        root._check(Updates.count === 3 && Updates.packages.length === 1
                && !Updates.lastFailed && Updates._failStreak === 0,
            "a successful package checker publishes its count and details")
        const lastPackageCheck = Updates.lastCheckMs
        const wasAutomatic = Updates._automaticCheck
        Updates._automaticCheck = true
        Updates._acceptCheckResult(0, "DEFER metered\n")
        root._check(Updates.backgroundDeferred && Updates.lastCheckMs === lastPackageCheck
                && Updates.packages === lastGoodPackages && !Updates.lastFailed && Updates._failStreak === 0,
            "a deferred automatic check preserves the package list, timestamp, and failure state")
        Updates._acceptCheckResult(0, "3\none 1 -> 2\n")
        root._check(!Updates.backgroundDeferred && Updates.count === 3,
            "a completed automatic check clears the metered pause")
        Updates._automaticCheck = wasAutomatic
        const day = 86400000
        const fetched = days => "0\nLISTS " + Math.floor((Date.now() - days * day) / 1000) + "\n"
        const listsWas = [Updates.count, Updates.packages, Updates.listsFetchedMs]
        const listsTools = [SystemTools.ready, SystemTools.packageFamily, SystemTools._tools]
        SystemTools.ready = true
        SystemTools.packageFamily = "apt"
        SystemTools._tools = { apt: true }
        Updates._acceptCheckResult(0, fetched(12))
        const staleSection = sectionType.createObject(barFixtureHost, { width: 420 })
        const staleCard = root._findTrayNode(staleSection, item => item.title === "Packages")
        const stale = [Updates.statusText, Updates.canUpgrade, Updates.available, staleCard?.detail.startsWith("Fetched 12 days ago")].join()
        if (staleSection) staleSection.destroy()
        Updates._acceptCheckResult(0, fetched(2))
        const fresh = [Updates.statusText, Updates.canUpgrade].join()
        root._check(stale === "Package lists are old,true,false,true" && fresh === "Up to date,false"
                && Updates.listsFetched("0\nLISTS \n") === 0 && Updates.listsFetched("0\n") === 0,
            "package lists nobody has fetched for a week are not called up to date, and Update can fetch them: " + stale + " / " + fresh)
        SystemTools._tools = listsTools[2]; SystemTools.packageFamily = listsTools[1]; SystemTools.ready = listsTools[0]
        Updates.count = listsWas[0]; Updates.packages = listsWas[1]; Updates.listsFetchedMs = listsWas[2]
        const resumedPackages = Updates.packages
        const successfulCheckAt = Date.now() - 60000
        Updates.lastCheckMs = successfulCheckAt
        Updates.upgradeError = stopped.error
        const stoppedSection = sectionType.createObject(barFixtureHost, { width: 420 })
        const stoppedCard = root._findTrayNode(stoppedSection, item => item.title === "Packages")
        root._check(stoppedCard?.status === stopped.error
                && root._findTrayNode(stoppedSection, item => item.title === "Pending packages") !== null,
            "Overview explains a stopped update over the packages still pending")
        if (stoppedSection) stoppedSection.destroy()
        Updates.upgradeError = ""
        Updates._acceptCheckResult(9, "0\n")
        root._check(Updates.count === 3 && Updates.packages === resumedPackages
                && Updates.lastFailed && Updates._failStreak === 1
                && Updates.lastError === "Package check failed (exit 9)"
                && Updates.lastCheckMs === successfulCheckAt,
            "a failed package checker keeps the last successful results and timestamp")
        const resultsSection = sectionType.createObject(barFixtureHost, { width: 420 })
        const packageCard = root._findTrayNode(resultsSection, item => item.title === "Packages")
        const cachedList = root._findTrayNode(resultsSection, item => item.title === "Last known updates")
        root._check(root._findTrayNode(resultsSection, item => item.listOpen !== undefined)?._packagesAvailable
                && cachedList !== null
                && packageCard?.detail.includes("Last successful check"),
            "Overview offers the cached package details and dates them after a failed refresh")
        if (resultsSection) resultsSection.destroy()
        Updates._acceptCheckResult(127, "")
        root._check(Updates.count === 3 && Updates._failStreak === 2
                && Updates.lastError === "Package check failed (exit 127)",
            "a package checker that fails to start reports its exit status")
        Updates._acceptCheckResult(0, "ERR helper unavailable\n")
        root._check(Updates.count === 3 && Updates.lastFailed
                && Updates.lastError === "helper unavailable",
            "a wrapper's explicit package error remains a failure even with exit zero")
        Updates._acceptCheckResult(0, "not a count\n")
        root._check(Updates.count === 3 && Updates.lastFailed
                && Updates.lastError === "Package check returned an invalid count",
            "a successful package process still needs a valid count")
        Updates._acceptCheckResult(0, "2\nSPLIT 2 0\none 1 -> 2\ntwo 1 -> 2\nFLATPAK 2\norg.mozilla.firefox\tFirefox\t130.0\n"
            + "org.gnome.Platform\tGNOME Application Platform version 50\n")
        const flatpakCounted = Updates.count === 4 && Updates.repoCount === 2 && Updates.flatpakCount === 2
            && Updates.packages.length === 4 && Updates.packages[2].name === "Firefox" && Updates.packages[2].to === "130.0"
            && Updates.packages[3].name === "GNOME Application Platform version 50" && Updates.packages[3].to === "update"
            && Updates._flatpakPart().includes("--columns=application,name,version")
            && Updates.sourcesText === "2 from repos, 2 from Flatpak"
        const flatpakCheckedWas = Updates._flatpakCheckedMs
        Updates._flatpakCheckedMs = Date.now()
        Updates._noteLocalChange(true)
        const localNoted = Updates._localChangeTimer.running && Updates._flatpakCheckedMs === 0
        Updates._localChangeTimer.stop()
        Updates._flatpakCheckedMs = flatpakCheckedWas
        const watched = Updates.enabled && (Updates.manager !== "pacman" || Updates._localLog === "/var/log/pacman.log")
            && Updates._userFlatpakMark.endsWith("/flatpak/.changed")
        root._check(localNoted && watched,
            "an update run in a terminal or by flatpak queues one check with Flatpak's part, off the files the run writes")
        Updates._restartCheckedAt = Date.now() - 1000
        const restartMark = Updates._restartCheckedAt
        Updates._restartTick.triggered()
        SystemAlerts._dfAt = Date.now() - 1000
        const diskMark = SystemAlerts._dfAt
        SystemAlerts._diskTick.triggered()
        root._check(Updates._restartCheckedAt === restartMark && SystemAlerts._dfAt === diskMark,
            "coming back from idle within the hour asks again neither whether a restart is needed nor how full the disk is")
        root._check(Updates.restartReasonFrom("kernel\n") === "kernel" && Updates.restartReasonFrom("update") === "update"
                && Updates.restartReasonFrom("restart") === "" && Updates.restartReasonFrom("") === "",
            "a restart is named as the kernel's only when the kernel was replaced; Ubuntu's marker for libc or dbus is an update's")
        const repeatSteps = []
        const repeatWatch = () => repeatSteps.push(Updates.count)
        Updates.countChanged.connect(repeatWatch)
        Updates._acceptCheckResult(0, "2\nSPLIT 2 0\none 1 -> 2\ntwo 1 -> 2\n")
        Updates.countChanged.disconnect(repeatWatch)
        root._check(Updates.count === 4 && repeatSteps.length === 0,
            "a repeat check with Flatpak updates pending leaves the count alone, so the update hook does not fire again (steps "
                + repeatSteps.join(",") + ")")
        Updates._acceptCheckResult(0, "1\none 1 -> 2\n")
        root._check(flatpakCounted && Updates.count === 3 && Updates.flatpakCount === 2 && Updates.packages.length === 3,
            "Flatpak updates, a runtime without a version too, add to the package count and list, and stand between their own slower checks")
        Updates._acceptCheckResult(0, "0\nFLATPAK 1\n\u001b[?25h\norg.mozilla.firefox\tFirefox\t131.0\n")
        root._check(Updates.count === 1 && Updates.packages.length === 1 && Updates.packages[0].name === "Firefox",
            "a Flatpak row needs its tab, so a terminal escape is never listed")
        Updates._acceptCheckResult(0, "0\nFLATPAK 0\n")
        Updates._acceptCheckResult(0, "0\n")
        root._check(Updates.count === 0 && Updates.packages.length === 0
                && !Updates.lastFailed && Updates.lastError === ""
                && Updates._failStreak === 0 && Updates.ready,
            "a completed package check recovers from previous failures")
        ShellSettings.updatesWidget = false
        Updates._acceptCheckResult(0, "8\n")
        root._check(Updates.count === 0 && !Updates.lastFailed && !Updates.ready && Updates.lastCheckMs === 0,
            "a late package result cannot repopulate a disabled widget")
        const reconnect = Updates._reconnectTimer
        root._check(reconnect !== null, "the internet recovery fixture finds the package retry timer")
        if (reconnect) {
            const issueWas = Network.connectivityIssue
            const checkedWas = Updates.lastCheckMs
            ShellSettings.updatesWidget = true
            SystemTools.packageFamily = "pacman"
            SystemTools._tools = { checkupdates: true }
            SystemTools.ready = true
            Updates._automaticCheck = true
            Updates._acceptCheckResult(0, "DEFER metered\n")
            root._check(Updates.statusText === "Paused on metered connection" && !Updates.ready,
                "tracking resumed on a metered connection waits for its first result")
            Updates._automaticCheck = wasAutomatic
            Updates.backgroundDeferred = false
            Updates.ready = true
            Updates.lastFailed = true
            Updates.lastCheckMs = Date.now()
            for (const issue of ["portal", "limited"]) {
                reconnect.stop()
                Network.connectivityIssue = issue
                root._check(!reconnect.running,
                    "an internet issue does not queue a background package retry: " + issue)
                Network.connectivityIssue = ""
                root._check(reconnect.running === (Network.connected && !Idle.isIdle),
                    "internet recovery queues a failed package check without a link change: " + issue)
            }
            reconnect.stop()
            Updates.lastFailed = false
            Network.connectivityIssue = "portal"
            Network.connectivityIssue = ""
            root._check(!reconnect.running,
                "internet recovery keeps a recent successful package result")
            Updates.ready = false
            Network.connectivityIssue = "limited"
            Network.connectivityIssue = ""
            root._check(reconnect.running === (Network.connected && !Idle.isIdle),
                "internet recovery queues a check when its package sources changed since the last success")
            Network.connectivityIssue = issueWas
            ShellSettings.updatesWidget = false
            SystemTools.ready = false
            Updates.lastCheckMs = checkedWas
        }
        ShellSettings.updatesWidget = updatesWidgetWas
        SystemTools.ready = true
        SystemTools.packageFamily = "pacman"
        SystemTools._tools = { checkupdates: true, paru: true }
        ShellSettings.updatesIncludeAur = false
        root._check(!Updates._cmd().includes("paru -Qua")
                && Updates.managerLabel === "pacman",
            "package updates honor the disabled AUR source")
        const automatic = Updates._checkCommand(true)
        const meteredScript = "busctl() { [ \"$kind\" = fallback ] && return 1; printf 'v u %s\\n' \"$kind\"; }; "
            + "nmcli() { printf 'yes (guessed)\\n'; }; "
            + "checkupdates() { printf 'core 1-1 -> 1-2\\n'; }; "
            // the Flatpak part would fetch flathub's summary for real on a machine with Flatpak apps
            + "flatpak() { :; }; "
            + "check() { out=$(" + automatic[2] + "); [ \"${out%%$'\\n'*}\" = \"$expect\" ]; }; "
            + "kind=1 expect='DEFER metered' check \"$1\" && kind=3 expect='DEFER metered' check \"$1\" "
            + "&& kind=fallback expect='DEFER metered' check \"$1\" "
            + "&& kind=2 expect=1 check \"$1\" && kind=0 expect=1 check \"$1\" "
            + "&& out=$(kind=3; " + Updates._checkCommand(false)[2] + ") && [ \"${out%%$'\\n'*}\" = 1 ] "
            + "&& [ \"${out##*$'\\n'}\" = 'FLATPAK 0' ]"
        const meteredRun = processFactory.createObject(root, { command: ["bash", "-c", meteredScript,
            automatic[3], automatic[4]] })
        meteredRun.exited.connect(function(code) {
            root._check(code === 0, "automatic package checks defer explicit and inferred metering, with a manual override,"
                + " and a check with no Flatpak app left counts none from it")
            root._meteredUpdatesDone = true
            meteredRun.destroy()
        })
        meteredRun.running = true
        ShellSettings.updatesIncludeAur = true
        // the generated check, run as written: paru tags a package held in IgnorePkg, in German unless LC_ALL=C
        const ignoredStubs = "checkupdates() { printf 'core 1-1 -> 1-2\\n'; }; "
            + "paru() { [ \"$LC_ALL\" = C ] && t='[ignored]' || t='[ignoriert]'; "
            + "printf 'aurpkg 1-1 -> 1-2\\npinned 1-1 -> 1-2 %s\\n' \"$t\"; }; "
        const ignoredRun = processFactory.createObject(root, { command: ["bash", "-c",
            "out=$(" + ignoredStubs + Updates._cmd() + "); [ \"$(printf '%s\\n' \"$out\" | sed -n 2p)\" = 'SPLIT 1 1' ]"] })
        ignoredRun.exited.connect(function(code) {
            root._check(code === 0, "an AUR package held back by IgnorePkg is not counted as an update")
            root._ignoredUpdatesDone = true
            ignoredRun.destroy()
        })
        ignoredRun.running = true
        // without checkupdates, paru -Qu lists both sources; only a foreign package is the AUR's
        SystemTools._tools = { paru: true }
        const helperStubs = "paru() { printf 'core 1-1 -> 1-2\\naurpkg 3-1 -> 3-2\\n'; }; "
            + "pacman() { [ \"$*\" = -Qqm ] && printf 'aurpkg\\nunrelated\\n'; }; "
        const helperRun = processFactory.createObject(root, { command: ["bash", "-c",
            "out=$(" + helperStubs + Updates._cmd() + "); "
            + "[ \"$out\" = \"$(printf '2\\nSPLIT 1 1\\ncore 1-1 -> 1-2\\nDETAIL AUR\\naurpkg 3-1 -> 3-2')\" ]"] })
        helperRun.exited.connect(function(code) {
            root._check(code === 0, "a helper-only update check splits repository and AUR packages")
            root._helperUpdatesDone = true
            helperRun.destroy()
        })
        helperRun.running = true
        // POSIX sh needs a function name without the hyphen in apt-get.
        const stubApt = command => command.replace("apt-get ", "apt_get ")
        // every provider's generated check, each tool printing one runaway line beside a real one
        const widthStubs = "long=$(head -c 5000 /dev/zero | tr '\\0' x); "
            + "checkupdates() { printf 'core 1-1 -> 1-2\\n%s 1 -> 2\\n' \"$long\"; }; "
            + "paru() { if [ \"$1\" = -Qua ]; then printf 'aurpkg 1-1 -> 1-2\\n%s 1 -> 2\\n' \"$long\"; "
            + "else printf 'core 1-1 -> 1-2\\naurpkg 3-1 -> 3-2\\n%s 1 -> 2\\n' \"$long\"; fi; }; "
            + "pacman() { [ \"$*\" = -Qqm ] && printf 'aurpkg\\n'; }; "
            + "apt_get() { printf 'Inst alpha [1.0] (2.0 stable [amd64])\\nInst %s (1 stable [all])\\n' \"$long\"; }; "
            + "dnf() { printf 'alpha.x86_64 2.4-1 updates\\n%s.x86_64 1 updates\\n' \"$long\"; return 100; }; "
            + "zypper() { printf 'v | repo | alpha | 1.0 | 2.0 | x86_64\\nv | repo | %s | 1 | 2 | x86_64\\n' \"$long\"; }; "
            + "xbps-install() { printf 'alpha-2.0_1 update x86_64 https://r 1 2\\n%s-1_1 update x86_64 https://r 1 2\\n' \"$long\"; }; "
            + "ok() { printf '%s\\n' \"$1\" | awk 'length > 1024 { bad = 1 } END { exit bad }' "
            + "&& printf '%s\\n' \"$1\" | grep -qxF -- \"$2\" && [ \"$(printf '%s\\n' \"$1\" | sed -n 1p)\" = \"$3\" ]; }; fail=0; "
        const widthFamilyWas = SystemTools.packageFamily
        const widthToolsWas = SystemTools._tools
        const widthCases = [
            ["pacman", { checkupdates: true, paru: true }, "core 1-1 -> 1-2", "4"],
            ["pacman", { paru: true }, "aurpkg 3-1 -> 3-2", "3"],
            ["apt", { apt: true }, "Inst alpha [1.0] (2.0 stable [amd64])", "2"],
            ["dnf", { dnf: true }, "alpha.x86_64 2.4-1 updates", "2"],
            ["zypper", { zypper: true }, "v | repo | alpha | 1.0 | 2.0 | x86_64", "2"],
            ["xbps", { "xbps-install": true }, "alpha-2.0_1 update x86_64 https://r 1 2", "2"]
        ]
        const widthScript = widthStubs + widthCases.map((c, i) => "o=$(" + updateCommand(c[0], c[1]) + "); ok \"$o\" '"
            + c[2] + "' '" + c[3] + "' || fail=$((fail | " + (1 << i) + ")); ").join("") + "exit $fail"
        SystemTools.packageFamily = widthFamilyWas
        SystemTools._tools = widthToolsWas
        const widthRun = processFactory.createObject(root, { command: ["bash", "-c", stubApt(widthScript)] })
        widthRun.exited.connect(function(code) {
            root._check(code === 0, "every package checker caps its line width and still reports its count and packages (failed mask "
                + code + ": pacman 1, aur 2, apt 4, dnf 8, zypper 16, xbps 32)")
            root._updateWidthDone = true
            widthRun.destroy()
        })
        widthRun.running = true
        Updates.count = 2
        Updates._parseDetail("2\nSPLIT 1 1\ncore 1-1 -> 1-2\nDETAIL AUR\naurpkg 3-1 -> 3-2")
        root._check(Updates.manager === "aur" && Updates.repoCount === 1 && Updates.aurCount === 1
                && !Updates.packages[0].aur && Updates.packages[1].aur,
            "a helper-only update list tags only its AUR packages as AUR")
        Updates.count = 1
        Updates._parseDetail("1\naurpkg 3-1 -> 3-2")
        root._check(Updates.aurCount === 1 && Updates.packages[0].aur,
            "an unsplit helper-only list still reads as the helper's")
        SystemTools._tools = { checkupdates: true, paru: true }
        Updates.count = 3
        Updates._parseDetail("3\nSPLIT 2 1\none 1 -> 2\ntwo 2 -> 3\naur 4 -> 5")
        root._check(Updates.repoCount === 2 && Updates.aurCount === 1
                && Updates.packages.length === 3 && Updates.packages[2].aur,
            "package updates split repository and AUR details")
        const crowded = ["91", "SPLIT 90 1"]
        for (let i = 0; i < Updates._maxDetail; i++)
            crowded.push("repo" + i + " 1 -> 2")
        crowded.push("DETAIL AUR", "foreign 3 -> 4")
        Updates.count = 91
        Updates._parseDetail(crowded.join("\n"))
        root._check(Updates.packages.length === Updates._maxDetail
                && Updates.packages[Updates.packages.length - 1].name === "foreign"
                && Updates.packages[Updates.packages.length - 1].aur,
            "package details reserve and label the AUR tail after repo truncation")
        SystemTools.packageFamily = "apt"
        SystemTools._tools = { apt: true }
        const aptRows = "Inst phased-security [1] (3 unstable-updates [all])\n"
            + "Inst phased-security-same [1] (3 unstable-security, unstable-updates [all])\n"
            + "Inst libssl3t64 [3.0.13-0ubuntu3.4] (3.0.13-0ubuntu3.5 Ubuntu:24.04/noble-security, Ubuntu:24.04/noble-updates [amd64])\n"
            + "Inst linux-image-6.8.0-52-generic (6.8.0-52.53 Ubuntu:24.04/noble-updates [amd64])"
        const aptSample = "NOTE: This is only a simulation!\n"
            + "      apt-get needs root privileges for real execution.\n"
            + "      Keep also in mind that locking is deactivated,\n"
            + "      so don't depend on the relevance to the real current situation!\n"
            + "Reading package lists...\nBuilding dependency tree...\nReading state information...\nCalculating upgrade...\n"
            + "The following upgrades have been deferred due to phasing:\n  phased phased-dep phased-depends-ready-dep\n"
            + "The following packages have been kept back:\n  depends-phased-dep depends-phased-new ready-dep\n"
            + "The following NEW packages will be installed:\n  linux-image-6.8.0-52-generic\n"
            + "The following packages will be upgraded:\n  phased-security phased-security-same\n"
            + "2 upgraded, 1 newly installed, 0 to remove and 6 not upgraded.\n" + aptRows + "\n"
            + "Conf phased-security (3 unstable-updates [all])\n"
            + "Conf phased-security-same (3 unstable-security, unstable-updates [all])"
        const aptExpected = "4\n" + aptRows
        const aptRun = processFactory.createObject(root, { command: ["sh", "-c",
            "sample=$1; apt_get() { printf '%s\\n' \"$sample\"; }; out=$(" + stubApt(Updates._cmd())
            + "); [ \"${out%?LISTS *}\" = \"$2\" ]", "apt-check", aptSample, aptExpected] })
        aptRun.exited.connect(function(code) {
            root._check(code === 0, "apt counts only planned installs and skips deferred and kept-back packages")
            root._aptUpdatesDone = true
            aptRun.destroy()
        })
        aptRun.running = true
        Updates._parseDetail(aptExpected)
        const aptDetails = [
            ["phased-security", "1", "3"],
            ["phased-security-same", "1", "3"],
            ["libssl3t64", "3.0.13-0ubuntu3.4", "3.0.13-0ubuntu3.5"],
            ["linux-image-6.8.0-52-generic", "", "6.8.0-52.53"]
        ]
        root._check(Updates.repoCount === 4 && Updates.packages.length === 4
                && Updates.packages.every((p, i) => p.name === aptDetails[i][0]
                    && p.from === aptDetails[i][1] && p.to === aptDetails[i][2] && !p.aur),
            "apt details show both versions for upgrades and only the new version for new dependencies")
        SystemTools.packageFamily = "dnf"
        SystemTools._tools = { dnf: true }
        Updates.count = 1
        Updates._parseDetail("1\nalpha.x86_64 2.4-1 updates")
        root._check(Updates.packages.length === 1
                && Updates.packages[0].name === "alpha"
                && Updates.packages[0].to === "2.4-1",
            "package updates parse dnf details")
        SystemTools.packageFamily = "zypper"
        SystemTools._tools = { zypper: true }
        Updates.count = 1
        Updates._parseDetail("1\nv | repo | alpha | 1.0 | 2.0 | x86_64")
        root._check(Updates.packages.length === 1
                && Updates.packages[0].from === "1.0"
                && Updates.packages[0].to === "2.0",
            "package updates parse zypper details")
        SystemTools.packageFamily = "xbps"
        SystemTools._tools = { "xbps-install": true }
        Updates.count = 1
        // xbps-install -n prints: pkgver action arch repository installed-size download-size
        Updates._parseDetail("1\nalpha-2.0_1 update x86_64 https://repo-default.voidlinux.org/current 1024 512\n"
            + "beta-lib-3.1_2 install x86_64 https://repo-default.voidlinux.org/current 10 5")
        root._check(Updates.packages.length === 1
                && Updates.packages[0].name === "alpha"
                && Updates.packages[0].to === "2.0_1",
            "package updates parse XBPS details and skip new dependencies")
        const checkingWas = SystemTools.checking
        const lastErrorWas = SystemTools.lastError
        const revisionWas = SystemTools._scanRevision
        SystemTools.ready = false
        SystemTools.checking = true
        SystemTools._tools = { hyprctl: true }
        SystemTools._retryDelayMs = 0
        SystemTools._scanFailed("scan gave up")
        root._check(SystemTools.ready && !SystemTools.checking
                && SystemTools.lastError === "scan gave up"
                && SystemTools._tools.hyprctl === true
                && SystemTools._retryDelayMs === SystemTools._minRetryDelayMs
                && SystemTools._scanRevision === revisionWas + 1,
            "a capability scan that gives up keeps the last-known tools and arms a retry")
        root._check(SystemTools._repairOutcome(0, false) === "done"
                && SystemTools._repairOutcome(1, false) === "failed"
                && SystemTools._repairOutcome(0, true) === "failed",
            "a timed-out Matugen repair cannot be overwritten as successful on exit")
        root._check(SystemTools._repairReason("  ::  rewiring\n    error   matugen is not installed\n\n")
                    === "matugen is not installed"
                && SystemTools._repairReason("") === "",
            "a failed Matugen repair names the installer's own error, not a script path to run")
        SystemTools.checking = checkingWas
        SystemTools.lastError = lastErrorWas
        SystemTools._scanRevision = revisionWas
        {
            const idleDeadline = Date.now() + 15000
            while (SystemTools.checking && Date.now() < idleDeadline) discoveryClock.wait(20)
            const railType = Qt.createComponent("modules/menu/PowerRailContent.qml")
            SystemTools._lastScanMs = Date.now() - 60000
            const stale = railType.createObject(barFixtureHost, { active: true, width: 240 })
            const rescanned = SystemTools.checking
            const doneDeadline = Date.now() + 15000
            while (SystemTools.checking && Date.now() < doneDeadline) discoveryClock.wait(20)
            const fresh = railType.createObject(barFixtureHost, { active: true, width: 240 })
            root._check(stale && rescanned && fresh && !SystemTools.checking,
                "opening the power list rescans stale tools, so Lock finds a locker installed since, and leaves a fresh scan alone")
            if (stale) stale.destroy()
            if (fresh) fresh.destroy()
            railType.destroy()
        }
        const cpuActiveWas = SysInfo._active
        const cpuTotalWas = SysInfo._lastCpuTotal
        const cpuIdleWas = SysInfo._lastCpuIdle
        const cpuPctWas = SysInfo.cpuPct
        const cpuReadyWas = SysInfo.cpuReady
        const cpuHighWas = SysInfo.cpuHigh
        const cpuBusyWas = SysInfo._cpuBusySamples
        SysInfo._active = true
        SysInfo.cpuReady = false
        SysInfo._lastCpuTotal = 0
        SysInfo._lastCpuIdle = 0
        // nonzero iowait: it counts as idle, and a sample without it proves nothing
        SysInfo._applyCpuStat("cpu  100 0 100 800 100 0 0 0 0 0\n")
        root._check(!SysInfo.cpuReady,
            "the Now page waits for a CPU delta before showing a percentage")
        SysInfo._applyCpuStat("cpu  150 0 150 900 150 0 0 0 0 0\n")
        root._check(SysInfo.cpuReady && Math.abs(SysInfo.cpuPct - 0.4) < 0.001,
            "cpu load counts iowait as idle, not as busy")
        // guest and guest_nice are already counted inside user and nice
        SysInfo._lastCpuTotal = 0
        SysInfo._lastCpuIdle = 0
        SysInfo._applyCpuStat("cpu  100 0 100 800 0 0 0 0 500 500\n")
        SysInfo._applyCpuStat("cpu  150 0 150 900 0 0 0 0 900 900\n")
        root._check(Math.abs(SysInfo.cpuPct - 0.5) < 0.001,
            "cpu load leaves out guest time already counted in user")
        SysInfo._applyCpuStat("cpu  1 0 1 8 0 0 0 0\n")
        root._check(!SysInfo.cpuReady && SysInfo.cpuPct === 0,
            "CPU counter rollback discards the stale percentage and re-primes")
        SysInfo._applyCpuStat("cpu  2 0 2 16 0 0 0 0\n")
        root._check(SysInfo.cpuReady && Math.abs(SysInfo.cpuPct - 0.2) < 0.001,
            "CPU readings recover after a counter reset")
        SysInfo._applyCpuStat("cpu  4 0 4 15 0 0 0 0\n")
        root._check(!SysInfo.cpuReady && SysInfo.cpuPct === 0,
            "an idle-counter rollback cannot flash a bogus 100 percent CPU load")
        SysInfo._applyCpuStat("cpu  broken 0 3 14 0 0 0 0\n")
        root._check(!SysInfo.cpuReady && SysInfo._lastCpuTotal === 0,
            "malformed CPU counters clear the sample rather than partially parsing it")
        SysInfo._applyCpuStat("cpu  10 0 10 80 0 0 0 0\n")
        root._check(!SysInfo.cpuReady,
            "the first valid CPU sample after a failed read is a baseline")
        SysInfo._lastCpuTotal = cpuTotalWas
        SysInfo._lastCpuIdle = cpuIdleWas
        SysInfo.cpuPct = cpuPctWas
        SysInfo.cpuReady = cpuReadyWas
        SysInfo.cpuHigh = cpuHighWas
        SysInfo._cpuBusySamples = cpuBusyWas
        SysInfo._active = cpuActiveWas

        const memTotalWas = SysInfo.memTotalKb, memAvailWas = SysInfo.memAvailKb, vmstatWas = SysInfo._vmstat
        SysInfo._active = true
        // this machine's own reclaimable GPU memory would be added to the made-up readings
        SysInfo._vmstat = ""
        SysInfo._applyMeminfo("MemTotal: 100 kB\nMemAvailable: 150 kB\n")
        root._check(SysInfo.memPct === 0 && SysInfo.memAvailKb === 100,
            "inconsistent memory samples cannot produce a negative percentage")
        SysInfo._applyMeminfo("MemTotal: 100 kB\n")
        root._check(SysInfo.memTotalKb === 0 && SysInfo.memPct === 0,
            "missing memory fields retire the previous reading")
        const memSeen = []
        const watchMem = () => memSeen.push(SysInfo.memPct)
        SysInfo.memPctChanged.connect(watchMem)
        SysInfo._applyMeminfo("MemTotal: 16000000 kB\nMemAvailable: 12000000 kB\n")
        SysInfo._applyMeminfo("MemTotal: 100 kB\n")
        SysInfo.memPctChanged.disconnect(watchMem)
        root._check(memSeen.length > 0 && memSeen.every(p => p < 0.5),
            "a first memory reading, and one that fails, never pass through 100% used on the way")
        const swapWas = [SysInfo.swapTotalKb, SysInfo.swapUsedKb, SysInfo.memPressure, SysInfo._memStalled]
        const pressureLine = value => "some avg10=" + value + " avg60=0.00 avg300=0.00 total=1943\n"
            + "full avg10=99.00 avg60=0.00 avg300=0.00 total=1662\n"
        SysInfo._applyPressure(pressureLine("0.00"))
        SysInfo._applyMeminfo("MemTotal: 16000000 kB\nMemAvailable: 9000000 kB\n"
            + "SwapCached: 900000 kB\nSwapTotal: 16000000 kB\nSwapFree: 14000000 kB\n")
        root._check(SysInfo.swapUsedKb === 2000000 && !SysInfo.swapActive,
            "swap sitting in zram with nothing stalled stays out of the memory line")
        SysInfo._applyPressure(pressureLine("12.50"))
        root._check(SysInfo.memPressure === 12.5 && SysInfo.swapActive,
            "swap shows once the kernel reports tasks stalled on memory")
        SysInfo._applyPressure(pressureLine("6.00"))
        const heldWhileEasing = SysInfo.swapActive
        SysInfo._applyPressure(pressureLine("4.99"))
        root._check(heldWhileEasing && !SysInfo.swapActive,
            "a stall holds the swap figure until the pressure has really eased")
        SysInfo._applyPressure(pressureLine("6.00"))
        root._check(!SysInfo.swapActive,
            "easing pressure alone does not bring the swap figure back")
        SysInfo._applyPressure(pressureLine("50.00"))
        SysInfo._applyPressure("")
        root._check(SysInfo.memPressure === 0 && !SysInfo.swapActive,
            "a kernel without pressure accounting leaves swap unreported")
        SysInfo._applyPressure(pressureLine("50.00"))
        SysInfo._applyMeminfo("MemTotal: 16000000 kB\nMemAvailable: 9000000 kB\n"
            + "SwapTotal: 0 kB\nSwapFree: 0 kB\n")
        root._check(SysInfo.swapUsedKb === 0 && !SysInfo.swapActive,
            "memory pressure on a machine with no swap names no swap figure")
        SysInfo.swapTotalKb = swapWas[0]
        SysInfo.swapUsedKb = swapWas[1]
        SysInfo.memPressure = swapWas[2]
        SysInfo._memStalled = swapWas[3]
        SysInfo.memTotalKb = memTotalWas
        SysInfo.memAvailKb = memAvailWas
        SysInfo._vmstat = vmstatWas
        SysInfo._active = cpuActiveWas

        const diskWas = [SysInfo.diskTotalKb, SysInfo.diskUsedKb, SysInfo.diskAvailKb,
            SysInfo._lastDiskReadMs, SysInfo.diskMount]
        SysInfo._active = true
        root._check(SysInfo._applyDiskStat("Filesystem 1024-blocks Used Available Capacity Mounted on\n"
                + "/dev/root 10000000 2000000 7500000 22% /\n")
                && SysInfo.diskTotalKb === 10000000 && SysInfo.diskUsedKb === 2000000
                && SysInfo.diskAvailKb === 7500000
                && Math.abs(SysInfo.diskPct - 2000000 / 9500000) < 0.0001,
            "disk readings preserve reserved blocks when parsing df directly")
        root._check(SysInfo._applyDiskStat("Filesystem 1024-blocks Used Available Capacity Mounted on\n"
                + "/dev/a 50000000 20000000 30000000 40% /\n/dev/b 80000000 77000000 3000000 97% /home\n")
                && SysInfo.diskAvailKb === 3000000 && SysInfo.diskMount === "/home"
                && SysInfo._applyDiskStat("/dev/a 50000000 20000000 30000000 40% /\n/dev/a 50000000 20000000 30000000 40% /\n")
                && SysInfo.diskAvailKb === 30000000 && SysInfo.diskMount === "/"
                && SysInfo._applyDiskStat("composefs 6000 6000 0 100% /\n/dev/c 90000000 9000000 81000000 10% /var/home\n")
                && SysInfo.diskMount === "/var/home",
            "Home's disk is the fuller of root and the home folder's own filesystem, one row per device, a tiny image skipped")
        root._check(!SysInfo._applyDiskStat("composefs 6000 6000 0 100% /\n") && SysInfo.diskMount === "/var/home",
            "a filesystem under a gigabyte alone is no reading, so the last one stays")
        const mounted = SystemAlerts.dfRows("/dev/root 50000000 20000000 30000000 40% /\n"
            + "/dev/root 50000000 20000000 30000000 40% /home\n/dev/sda1 524288 0 524288 0% /media/My Disk\n"
            + "Tool.AppImage 349000 349000 0 100% /tmp/.mount_Toolab12\n", 1)
        root._check(JSON.stringify(mounted.map(row => row.mount)) === '["/","/media/My Disk"]'
                && mounted[1].avail === 524288,
            "the disk list includes small volumes and spaces in mount paths, not one device twice, nor a running AppImage")
        root._check(SysInfo._applyDiskStat("device with spaces 5000000000 3000000000 1900000000 62% /\n")
                && SysInfo.diskTotalKb === 5000000000 && SysInfo.diskUsedKb === 3000000000
                && SysInfo.diskAvailKb === 1900000000,
            "disk readings accept large filesystems and device names with spaces")
        root._check(Eject.removable("/run/media/me/STICK") && Eject.removable("/media/me/My Card")
                && !Eject.removable("/") && !Eject.removable("/boot") && !Eject.removable("/run/media/")
                && !Eject.removable("/home/me/media/x")
                && Eject.nameOf("/run/media/me/My Card") === "My Card" && Eject.nameOf("/boot") === "/boot",
            "only a drive mounted for the session can be ejected, and it goes by its own name")
        Eject.start({ mount: "/run/media/me/STICK", device: "/dev/null" })
        root._check(Eject.ejecting === ""
                && Eject.failureText("Error unmounting /dev/sdb1: target is busy").startsWith("In use")
                && Eject.failureText("not authorized") === "Could not be ejected",
            "a test shell ejects nothing, and a drive in use says so")
        Eject.shown = true
        const ejected = code => {
            Eject.ejecting = "/run/media/me/STICK"
            Eject._finish(code, "")
            return Eject.notice
        }
        root._check(ejected(0) === "STICK can be unplugged." && Eject.ejecting === ""
                && !/can be unplugged/.test(ejected(3)) && ejected(3).length > 0 && ejected(1) === ""
                && Eject.failed === "/run/media/me/STICK",
            "a drive with another part still mounted is not called safe to unplug, and a failure stays on its row")
        Eject.shown = false
        const volumeFactory = Qt.createComponent("modules/menu/VolumeList.qml")
        const volumes = volumeFactory.status === Component.Ready ? volumeFactory.createObject(barFixtureHost) : null
        root._check(volumes !== null && Eject.shown && Eject.failed === "", "the Disk list opens clear of the last eject")
        Eject.ejecting = "/run/media/me/STICK"
        volumes?.destroy()
        discoveryClock.wait(20)
        root._check(!Eject.shown && Eject.ejecting === "/run/media/me/STICK", "closing the Disk list leaves an eject running")
        Eject.ejecting = ""
        const diskReadAt = SysInfo._lastDiskReadMs
        root._check(!SysInfo._applyDiskStat("/dev/root 10000000 broken 750 22% /\n")
                && !SysInfo._applyDiskStat("/dev/root 10000000 200 750 /\n")
                && !SysInfo._applyDiskStat("")
                && SysInfo.diskTotalKb === 5000000000 && SysInfo._lastDiskReadMs === diskReadAt,
            "failed or unrelated disk samples leave the last valid reading and freshness intact")
        SysInfo._active = false
        root._check(!SysInfo._applyDiskStat("/dev/root 1000 200 750 22% /\n")
                && SysInfo.diskTotalKb === 5000000000,
            "a disk result arriving after Home closes cannot update its cached sample")
        SysInfo.diskTotalKb = diskWas[0]
        SysInfo.diskUsedKb = diskWas[1]
        SysInfo.diskAvailKb = diskWas[2]
        SysInfo._lastDiskReadMs = diskWas[3]
        SysInfo.diskMount = diskWas[4]
        SysInfo._active = cpuActiveWas

        const brightnessReadWas = {
            level: Brightness.currentBrightness, pending: Brightness.pendingPercent,
            currentValid: Brightness._currentValid, maxValid: Brightness._maxValid,
            ready: Brightness.ready, attempts: Brightness._reprobeAttempts
        }
        Brightness.currentBrightness = 50
        Brightness._currentValid = true
        Brightness._maxValid = true
        Brightness._syncReady()
        Brightness._applyDebounceTimer.restart()
        Brightness._applyBrightnessRead(20)
        root._check(Brightness.currentBrightness === 50 && Brightness.ready,
            "an old brightness read cannot overwrite scroll steps waiting to be written")
        Brightness._applyBrightnessRead(-1)
        root._check(Brightness.currentBrightness === 50 && Brightness.ready,
            "a late failed read cannot disable brightness while a new level is queued")
        Brightness._applyDebounceTimer.stop()
        Brightness._applyBrightnessRead(70)
        root._check(Brightness.currentBrightness === 70 && Brightness.ready,
            "brightness readback resumes once queued writes have finished")
        const vanishWas = { max: Brightness.maxBrightness, armed: OsdBarState._armed }
        OsdBarState._armed = true
        Idle._returned.stop()
        Brightness.maxBrightness = 100
        Brightness._reprobeAttempts = 3
        OsdBarState._clearEntries()
        Brightness._applyBrightnessRead(40)
        const liveOsd = OsdBarState._entryIndex("brightness") >= 0
        OsdBarState._clearEntries()
        Brightness._applyBrightnessRead(-1)
        const lostQuiet = !Brightness.ready && OsdBarState._entryIndex("brightness") < 0
        Brightness._applyBrightnessRead(40)
        root._check(liveOsd && lostQuiet && Brightness.ready && OsdBarState._entryIndex("brightness") < 0,
            "a backlight that stops answering and comes back shows no brightness OSD, a change while it answers does")
        OsdBarState._clearEntries()
        OsdBarState._armed = vanishWas.armed
        Brightness.maxBrightness = vanishWas.max
        Brightness.currentBrightness = brightnessReadWas.level
        Brightness.pendingPercent = brightnessReadWas.pending
        Brightness._currentValid = brightnessReadWas.currentValid
        Brightness._maxValid = brightnessReadWas.maxValid
        Brightness.ready = brightnessReadWas.ready
        Brightness._reprobeAttempts = brightnessReadWas.attempts

        const brightnessToolsWas = SystemTools._tools
        const brightnessErrorWas = Brightness.lastError
        const brightnessQueuedWas = Brightness._applyQueued
        SystemTools._tools = Object.assign({}, brightnessToolsWas, { brightnessctl: true })
        Brightness.lastError = "Current display error"
        Brightness._applyQueued = true
        Brightness._acceptWriteResult(Brightness._device + "-old", 1, false, "Old display error")
        root._check(Brightness.lastError === "Current display error" && Brightness._applyQueued,
            "a completed write to the old display cannot overwrite the new display's status")
        Brightness._acceptWriteResult(Brightness._device + "-old", -1, true, "")
        root._check(Brightness.lastError === "Current display error" && Brightness._applyQueued,
            "an old display's timeout preserves the new display's queued brightness write")
        Brightness._acceptWriteResult(Brightness._device, 1, false, "Permission denied\n")
        root._check(Brightness.lastError === "Permission denied",
            "brightness failures on the current display remain visible")
        Brightness._acceptWriteResult(Brightness._device, -1, true, "")
        root._check(Brightness.lastError === "Brightness write timed out",
            "a timeout on the current display remains a failure")
        Brightness._acceptWriteResult(Brightness._device, 0, false, "")
        root._check(Brightness.lastError === "",
            "a successful write on the current display clears its previous error")
        Brightness.lastError = brightnessErrorWas
        Brightness._applyQueued = brightnessQueuedWas
        SystemTools._tools = brightnessToolsWas

        // Umbriel sends whole lists; the fields are 1.1.0's own
        const umbriel = umbrielBackendFactory.createObject(root)
        const umbrielSays = (event, data) => umbriel._onLine(JSON.stringify({ event: event, data: data }))
        const umbrielWs = (id, index, output, more) => Object.assign({ id: id, index: index, output: output, name: String(index),
            named: false, active: false, focused: false, occupied: false, urgent: false, focused_window: "" }, more)
        const umbrielWin = (id, workspace, title, more) => Object.assign({ id: id, workspace: workspace, title: title,
            app_id: "probe." + id, pid: 5, output: "DP-1", active: false, floating: false, fullscreen: false, pinned: false,
            urgent: false, x: 0 }, more)
        const umbrielSwitches = []
        umbriel.workspaceActivated.connect(output => umbrielSwitches.push(output))
        umbrielSays("outputs", [{ name: "DP-1", scale: 1.25, serial: " 0x0A1B " }, { name: "HDMI-A-1", scale: 1, serial: "" }])
        root._check(umbriel.monitorScale({ name: "DP-1" }) === 1.25 && umbriel.monitorScale(null) === 0
                && JSON.stringify(umbriel.monitorSerials) === JSON.stringify({ "DP-1": "0x0A1B" }),
            "Umbriel's outputs give each monitor its scale and serial, and an empty serial names none")
        umbrielSays("workspaces", [umbrielWs("ws-1", 1, "DP-1", { active: true, focused: true, occupied: true, focused_window: "b" }),
            umbrielWs("ws-7", 2, "DP-1", { name: "mail", named: true, occupied: true, urgent: true }),
            umbrielWs("ws-3", 1, "HDMI-A-1", { name: "5", named: true, active: true }), umbrielWs("ws-9", null, null)])
        umbrielSays("windows", [umbrielWin("b", "ws-1", "front", { active: true }),
            umbrielWin("a", "ws-7", "behind", { urgent: true, floating: true }), umbrielWin("s", "", "kept away")])
        root._check(JSON.stringify(umbriel.workspaces.map(ws => [ws.wsId, ws.name, ws.label, ws.output, ws.occupied, ws.ref]))
                === JSON.stringify([[1, "", "1", "DP-1", true, 1], [2, "mail", "", "DP-1", true, 7], [1, "5", "5", "HDMI-A-1", false, 3]])
                && umbriel.focusedMonitor === "DP-1" && umbriel.focusedWorkspaceRef === 1,
            "Umbriel's workspaces keep their place, show the number they are named by, and the one with no monitor stays out")
        root._check(umbriel.toplevels.map(w => w.wsId + ":" + w.wsRef + ":" + w.focusRank).join(" ") === "1:1:0 2:7:1 -1:-1:2"
                && umbriel.urgentRefs.join() === "a" && umbriel.windowState({ ref: "a" }).floating
                && !umbriel.windowState({ ref: "gone" }).floating,
            "Umbriel's windows know their workspace, latest focused first, and a scratchpad's is on none")
        umbrielSays("windows", [umbrielWin("b", "ws-1", "front"), umbrielWin("a", "ws-7", "behind", { urgent: true, floating: true }),
            umbrielWin("s", "", "kept away")])
        root._check(umbriel.activeToplevel?.title === "front" && !umbriel.toplevels[0].focused,
            "a popup holding the keyboard on Umbriel leaves the workspace's own window in front")
        const umbrielListWas = umbriel._windows
        umbriel._titles.stop()
        umbrielSays("windows", [umbrielWin("b", "ws-1", "front, renamed", { x: 40 }),
            umbrielWin("a", "ws-7", "behind", { urgent: true, floating: true }), umbrielWin("s", "", "kept away")])
        root._check(umbriel._windows === umbrielListWas && umbriel.activeToplevel.title === "front",
            "a title change or a dragged window on Umbriel does not rebuild the window list")
        umbriel.syncTitles()
        root._check(umbriel.activeToplevel.title === "front, renamed" && umbriel.toplevels[0].title === "front, renamed",
            "a window action reads Umbriel's latest titles on demand")
        umbrielSays("workspaces", [umbrielWs("ws-1", 1, "DP-1"), umbrielWs("ws-7", 2, "DP-1", { active: true, focused: true }),
            umbrielWs("ws-3", 1, "HDMI-A-1", { active: true })])
        umbrielSays("workspaces", [umbrielWs("ws-1", 1, "DP-1"), umbrielWs("ws-7", 2, "DP-1", { active: true }),
            umbrielWs("ws-3", 1, "HDMI-A-1", { active: true, focused: true })])
        root._check(umbrielSwitches.join() === "DP-1",
            "only a monitor that turned to another workspace closes its popups on Umbriel, not one the focus moved to")
        umbrielSays("keyboard_layout", { names: ["English (US)", "German"], current_index: 1 })
        umbrielSays("submap", "resize")
        umbrielSays("overview", { open: true, mode: "switcher" })
        const umbrielSwitcher = umbriel.overviewActive
        umbrielSays("overview", { open: true, mode: "spread" })
        root._check(umbriel.keyboardLayout === "German" && umbriel.keyboardLayoutCount === 2 && umbriel.submap === "resize"
                && !umbrielSwitcher && umbriel.overviewActive,
            "Umbriel's layout, submap and overview are read, and its Alt+Tab switcher does not hide the bar")
        umbrielSays("keyboard_layout", null)
        umbrielSays("submap", null)
        umbriel._onLine("not json")
        umbriel._onLine("null")
        root._check(umbriel.keyboardLayoutCount === 0 && umbriel.keyboardLayout === "" && umbriel.submap === "",
            "no keyboard and no submap on Umbriel read as none, and a broken line changes nothing")
        umbriel.destroy()

        const niri = niriBackendFactory.createObject(root)
        const niriOutputs = JSON.stringify({
            "eDP-1": { name: "eDP-1", make: "BOE", model: "NE160QDM", serial: " 0x0A1B " },
            "DP-1": { name: "DP-1", make: "Dell", model: "U2723QE", serial: null },
            "HDMI-A-1": { name: "HDMI-A-1", make: "LG", model: "27GL850", serial: "  " }
        })
        const niriSerials = niri.serialsFrom(niriOutputs)
        root._check(JSON.stringify(niriSerials) === JSON.stringify({ "eDP-1": "0x0A1B" })
                && Object.keys(niri.serialsFrom("not json")).length === 0
                && Object.keys(niri.serialsFrom("[1,2]")).length === 0,
            "niri's output list yields each monitor's serial by connector, and nothing from a missing or broken one")
        const niriScales = niri.scalesFrom(JSON.stringify({
            "eDP-1": { name: "eDP-1", logical: { x: 0, y: 0, width: 2048, height: 1280, scale: 1.25 } },
            "DP-1": { name: "DP-1", logical: null },
            "HDMI-A-1": { name: "HDMI-A-1", logical: { scale: "big" } }
        }))
        root._check(JSON.stringify(niriScales) === JSON.stringify({ "eDP-1": 1.25 })
                && Object.keys(niri.scalesFrom("not json")).length === 0
                && niri.monitorScale({ name: "eDP-1" }) === 0 && niri.monitorScale(null) === 0,
            "the diagnostics report takes niri's own output scale, not Qt's rounded one, and nothing it did not give")
        {
            // niri itself is not here: a stand-in prints the list as niri msg --json outputs does
            const reader = niri._outputsReader
            reader.command = ["sh", "-c", "printf '%s' \"$1\"", "niri", niriOutputs]
            reader.running = true
            const readDeadline = Date.now() + 3000
            while (reader.running && Date.now() < readDeadline) discoveryClock.wait(10)
            root._check(niri.monitorSerials["eDP-1"] === "0x0A1B" && niri.monitorSerials["DP-1"] === undefined,
                "the niri backend publishes the serials it reads, so display choices follow the monitor on niri too")
        }
        niri._onLine(JSON.stringify({ WorkspacesChanged: { workspaces: [
            { id: 11, idx: 1, output: "DP-1", is_active: true,  is_focused: true },
            { id: 22, idx: 2, output: "DP-1", is_active: false, is_focused: false }
        ]}}))
        niri._onLine(JSON.stringify({ WindowsChanged: { windows: [
            { id: 90, workspace_id: 22, app_id: "probe.app", title: "t", pid: 1 }
        ]}}))
        const niriWs = niri.workspaces
        const niriById = {}
        for (let i = 0; i < niriWs.length; i++) niriById[niriWs[i].wsId] = niriWs[i]
        root._check(niriById[2] !== undefined && niriById[2].occupied === true,
            "a niri workspace holding an unfocused window reads as occupied")
        root._check(niriById[1] !== undefined && niriById[1].occupied === false,
            "a niri workspace holding no window reads as empty")
        const niriSourcesWas = NotificationSources._sources
        NotificationSources._sources = niri.toplevels.map(w => ({ id: 7, ref: w.ref, pid: w.pid, cls: w.cls }))
        root._check(NotificationSources.marked([7], niri.workspaceToplevels, [11]).join() === "22",
            "a notification marks its window's workspace from the list niri gives the bar")
        NotificationSources._sources = niriSourcesWas
        const titleSettingWas = ShellSettings.showWindowTitle
        ShellSettings.showWindowTitle = true
        niri._titles.frontTimer.stop()
        niri._titles.allTimer.stop()
        niri._onLine(JSON.stringify({ WindowOpenedOrChanged: { window:
            { id: 90, workspace_id: 22, app_id: "probe.app", title: "background", pid: 1 }
        }}))
        root._check(niri._titles.allTimer.running
                && !niri._titles.frontTimer.running,
            "a background niri title waits for the batched title snapshot")
        niri._titles.allTimer.stop()
        niri._onLine(JSON.stringify({ WindowOpenedOrChanged: { window:
            { id: 90, workspace_id: 22, app_id: "probe.app", title: "focused", pid: 1,
              is_focused: true }
        }}))
        niri._titles.frontTimer.stop()
        niri._onLine(JSON.stringify({ WindowOpenedOrChanged: { window:
            { id: 90, workspace_id: 22, app_id: "probe.app", title: "focused again", pid: 1,
              is_focused: true }
        }}))
        root._check(niri._titles.frontTimer.running
                && !niri._titles.allTimer.running,
            "the focused niri title keeps the responsive title path")
        ShellSettings.showWindowTitle = false
        const titleBeforeAction = niri.toplevels[0].title
        const actionTitleEvent = Object.assign({}, niri._winRaw[0],
            { title: "new media title" })
        niri._onLine(JSON.stringify({ WindowOpenedOrChanged: { window: actionTitleEvent } }))
        root._check(niri.toplevels[0].title === titleBeforeAction,
            "a hidden niri title does not rebuild the window list on each event")
        niri.syncTitles()
        root._check(niri.toplevels[0].title === "new media title",
            "a window action refreshes the latest niri title on demand")
        ShellSettings.showWindowTitle = titleSettingWas

        // niri idx values are per-output, so both monitors carry an idx 1 and every
        // per-workspace event has to be scoped by output rather than by id alone
        niri._onLine(JSON.stringify({ WorkspacesChanged: { workspaces: [
            { id: 10, idx: 1, output: "DP-1", is_active: true,  is_focused: true },
            { id: 11, idx: 2, output: "DP-1", is_active: false, is_focused: false },
            { id: 20, idx: 1, output: "HDMI-A-1", is_active: true, is_focused: false }
        ]}}))
        const _niriByOutput = function() {
            const out = {}
            const list = niri.workspaces
            for (let i = 0; i < list.length; i++) {
                const w = list[i]
                if (w.active) out[w.output] = w.wsId
            }
            return out
        }
        niri._onLine(JSON.stringify({ WorkspaceActivated: { id: 11, focused: true } }))
        const niriActive = _niriByOutput()
        root._check(niriActive["DP-1"] === 2,
            "activating a niri workspace moves its own output to it")
        root._check(niriActive["HDMI-A-1"] === 1,
            "activating a niri workspace leaves the other output's active workspace alone")

        root._check(niri._workspaceRef(1, "DP-1")?.Id === 10
                && niri._workspaceRef(1, "HDMI-A-1")?.Id === 20,
            "niri resolves identical workspace numbers to distinct IPC ids on each monitor")
        root._check(niri._workspaceRef(1, "")?.Id === 10
                && niri._workspaceRef(2, "HDMI-A-1") === null
                && niri._workspaceRef(1, "DP-2") === null,
            "niri defaults to the focused monitor and ignores workspaces absent from the selected monitor")

        niri._onLine(JSON.stringify({ WorkspaceUrgencyChanged: { id: 20, urgent: true } }))
        const niriUrgent = niri.workspaces
        let urgentCount = 0
        let urgentOutput = ""
        for (let i = 0; i < niriUrgent.length; i++)
            if (niriUrgent[i].urgent) { urgentCount++; urgentOutput = niriUrgent[i].output }
        root._check(urgentCount === 1 && urgentOutput === "HDMI-A-1",
            "a niri urgency flag lands on the one workspace it names")

        niri._onLine(JSON.stringify({ WindowsChanged: { windows: [
            { id: 90, workspace_id: 11, app_id: "probe.app", title: "t", pid: 1 },
            { id: 91, workspace_id: 20, app_id: "probe.app", title: "u", pid: 1 }
        ]}}))
        niri._onLine(JSON.stringify({ WindowUrgencyChanged: { id: 91, urgent: true } }))
        const urgentAfterEvent = niri.urgentRefs.join()
        niri._onLine(JSON.stringify({ WindowOpenedOrChanged: { window:
            { id: 90, workspace_id: 11, app_id: "probe.app", title: "t", pid: 1, is_urgent: true } } }))
        const urgentAfterChange = niri.urgentRefs.slice().sort().join()
        niri._onLine(JSON.stringify({ WindowUrgencyChanged: { id: 91, urgent: false } }))
        root._check(urgentAfterEvent === "91" && urgentAfterChange === "90,91" && niri.urgentRefs.join() === "90",
            "a niri window turning urgent, by its own event or a changed window, is the one a notification click follows")
        const niriShots = []
        const onNiriShot = path => niriShots.push(path)
        niri.screenshotTaken.connect(onNiriShot)
        niri._onLine(JSON.stringify({ ScreenshotCaptured: { path: "/home/u/Pictures/Screenshots/a.png" } }))
        niri._onLine(JSON.stringify({ ScreenshotCaptured: { path: null } }))
        niri.screenshotTaken.disconnect(onNiriShot)
        const shotWas = [Screenshot._lastFile, Screenshot._lastTime, Screenshot._lastFlashTime]
        let shotFlashes = 0
        const onShotFlash = () => shotFlashes++
        Screenshot.flashed.connect(onShotFlash)
        Screenshot._lastFlashTime = 0
        Screenshot.captured("/home/u/Pictures/Screenshots/b.png")
        Screenshot._lastFlashTime = 0
        Screenshot._maybeFlash("/home/u/Pictures/Screenshots/b.png")
        Screenshot._lastFlashTime = 0
        Screenshot._maybeFlash("/home/u/Pictures/Screenshots/c.png")
        Screenshot._lastFlashTime = 0
        Screenshot.captured("/home/u/Pictures/Screenshots/c.png")
        Screenshot._lastFlashTime = 0
        Screenshot.captured("")
        Screenshot.flashed.disconnect(onShotFlash)
        Screenshot._lastFile = shotWas[0]; Screenshot._lastTime = shotWas[1]; Screenshot._lastFlashTime = shotWas[2]

        root._check(Capture.clockText(0) === "0:00" && Capture.clockText(65999) === "1:05"
                && Capture.clockText(3723000) === "1:02:03",
            "a recording's length reads m:ss, and h:mm:ss past an hour")
        const captureToolsWas = SystemTools._tools
        SystemTools._tools = Object.assign({}, captureToolsWas, { "wf-recorder": false, grim: false, hyprpicker: false })
        root._check(!Capture.canRecord && !Capture.canScreenshot && !Capture.canPick && !Capture.canCopyText
                && Capture.toggleRecording().startsWith("error:") && Capture.toggleRecordingWithSound().startsWith("error:")
                && !Capture.recording
                && Capture.screenshot().startsWith("error:") && Capture.pickColor().startsWith("error:")
                && Capture.copyText().startsWith("error:"),
            "without their tools the capture rows hide and their calls answer an error, starting nothing")
        SystemTools._tools = captureToolsWas
        const shotsWas = Capture._saved
        const shot = "file:///home/u/Pictures/Screenshots/Screenshot 1%.png"
        Capture._saved = ["/home/u/Pictures/Screenshots/Screenshot 1%.png"]
        root._check(Capture.shotSource(shot) === "file:///home/u/Pictures/Screenshots/Screenshot%201%25.png"
                && Notifications.notificationImageSource(shot) === Capture.shotSource(shot)
                && Capture.shotSource("file:///home/u/Pictures/Screenshots/other.png") === ""
                && Capture.shotSource("/home/u/Pictures/Screenshots/Screenshot 1%.png") === ""
                && Capture.shotSource("file:////home/u/Pictures/Screenshots/Screenshot 1%.png") === ""
                && Notifications.notificationImageSource("file:///home/u/Pictures/Screenshots/other.png") === "",
            "a card shows a screenshot Silere saved, and still no other file outside the icon folders")
        Capture._saved = shotsWas
        root._check(niriShots.join("|") === "/home/u/Pictures/Screenshots/a.png|" && shotFlashes === 3,
            "a niri screenshot flashes once even when the folder watcher sees it too, and a clipboard-only one flashes")
        niri._onLine(JSON.stringify({ WindowClosed: { id: 90 } }))
        const niriClosed = niri.workspaces
        let closedEmpty = false
        for (let i = 0; i < niriClosed.length; i++)
            if (niriClosed[i].output === "DP-1" && niriClosed[i].wsId === 2)
                closedEmpty = niriClosed[i].occupied === false
        root._check(closedEmpty,
            "closing the last niri window empties the workspace that held it")

        niri._onLine(JSON.stringify({ WindowFocusChanged: { id: 91 } }))
        const niriTops = niri.toplevels
        let focusedCount = 0
        for (let i = 0; i < niriTops.length; i++)
            if (niriTops[i].focused) focusedCount++
        root._check(focusedCount === 1,
            "niri focus lands on exactly one window")

        niri._onLine(JSON.stringify({ OverviewOpenedOrClosed: { is_open: true } }))
        const overviewOpened = niri.overviewActive
        niri._onLine(JSON.stringify({ OverviewOpenedOrClosed: { is_open: false } }))
        root._check(overviewOpened && !niri.overviewActive,
            "the niri overview flag follows the event both ways")

        niri._onLine(JSON.stringify({ KeyboardLayoutsChanged: { keyboard_layouts: {
            names: ["English (US)", "French"], current_idx: 0
        }}}))
        niri._onLine(JSON.stringify({ KeyboardLayoutSwitched: { idx: 1 } }))
        root._check(niri.keyboardLayout === "French", "niri layout events update the active input language")
        const sharingEvents = []
        niri.sharingState.connect(active => sharingEvents.push(active))
        niri._onLine(JSON.stringify({ CastsChanged: { casts: [] } }))
        niri._onLine(JSON.stringify({ CastStartedOrChanged: { cast: { stream_id: 1 } } }))
        niri._onLine(JSON.stringify({ CastStartedOrChanged: { cast: { stream_id: 1 } } }))
        niri._onLine(JSON.stringify({ CastStartedOrChanged: { cast: { stream_id: 2 } } }))
        niri._onLine(JSON.stringify({ CastStopped: { stream_id: 1 } }))
        root._check(niri.sharingSupported && niri._castIds.length === 1 && sharingEvents[sharingEvents.length - 1],
            "niri sharing counts streams by identity and stays private while another cast is active")
        niri._onLine(JSON.stringify({ CastStopped: { stream_id: 2 } }))
        root._check(!sharingEvents[sharingEvents.length - 1], "niri sharing ends when its last stream stops")

        niri._overview = true
        niri._titles.frontTimer.start()
        niri._titles.allTimer.start()
        niri._resetDisconnectedState()
        root._check(niri.workspaces.length === 0 && niri.toplevels.length === 0
                && niri.workspaceToplevels.length === 0 && niri.activeToplevel === null
                && niri.focusedMonitor === "" && niri.focusedWorkspaceRef === -1
                && !niri.overviewActive,
            "a dropped niri socket clears stale windows, workspaces and overview state")
        root._check(!niri._titles.frontTimer.running && !niri._titles.allTimer.running,
            "a dropped niri socket cancels queued title snapshots")
        niri._onLine(JSON.stringify({ WorkspacesChanged: { workspaces: [
            { id: 30, idx: 1, output: "DP-2", is_active: true, is_focused: true }
        ]}}))
        niri._onLine(JSON.stringify({ WindowsChanged: { windows: [
            { id: 92, workspace_id: 30, app_id: "probe.reconnected", is_focused: true }
        ]}}))
        root._check(niri.workspaces.length === 1 && niri.workspaces[0].occupied
                && niri.activeToplevel.ref === 92 && niri.focusedMonitor === "DP-2",
            "fresh niri snapshots repopulate state after a disconnect")
        root._check(niri.workspaceToplevels.length === 1 && niri.workspaceToplevels[0].ref === 92
                && niri.workspaceToplevels[0].output === "DP-2",
            "niri workspace windows carry the id the urgent arrow matches on a bar-less monitor")
        niri._onLine(JSON.stringify({ WorkspaceActiveWindowChanged: { workspace_id: 30, active_window_id: 92 } }))
        niri._onLine(JSON.stringify({ WindowFocusChanged: { id: null } }))
        root._check(niri.activeToplevel !== null && niri.activeToplevel.ref === 92,
            "with a layer surface holding niri's keyboard (a popup, a launcher) the window in front keeps the title")
        const liveTitlesWas = ShellSettings.showWindowTitle
        ShellSettings.showWindowTitle = true
        niri._titles.frontTimer.stop()
        niri._titles.allTimer.stop()
        niri._onLine(JSON.stringify({ WindowOpenedOrChanged: { window:
            { id: 92, workspace_id: 30, app_id: "probe.reconnected", title: "renamed", is_focused: false } } }))
        root._check(niri._titles.frontTimer.running && !niri._titles.allTimer.running,
            "the window kept in front syncs a new title on the focused window's pace, not the background one")
        niri._titles.frontTimer.stop()
        ShellSettings.showWindowTitle = liveTitlesWas
        niri._onLine(JSON.stringify({ WorkspaceActiveWindowChanged: { workspace_id: 30, active_window_id: null } }))
        root._check(niri.activeToplevel === null, "an empty focused niri workspace has no active window")

        niri.destroy()

        // nmcli -t escapes a colon inside a name; the VPN row is the only reader left
        const nmFields = Network.splitNmcliLine("home\\:vpn:vpn:activated")
        root._check(nmFields.length === 3 && nmFields[0] === "home:vpn"
                && nmFields[1] === "vpn" && nmFields[2] === "activated",
            "an escaped colon stays inside one nmcli field")
        const nmSlash = Network.splitNmcliLine("back\\\\slash:vpn")
        root._check(nmSlash.length === 2 && nmSlash[0] === "back\\slash",
            "an escaped backslash ends its own escape")
        const nmEmpty = Network.splitNmcliLine("a::b")
        root._check(nmEmpty.length === 3 && nmEmpty[1] === "",
            "an empty nmcli field is kept in place")
        const wifiAp = { name: "Probe Wi-Fi", connected: true, signalStrength: 0.79 }
        const wifiLink = { type: Net.DeviceType.Wifi, connected: true, networks: { values: [wifiAp] } }
        const ethernet = { type: Net.DeviceType.Wired, connected: true, hasLink: true, network: { name: "Office LAN" } }
        const docked = Network.linkStateFor([wifiLink, ethernet])
        const unplugged = Network.linkStateFor([Object.assign({}, ethernet, { hasLink: false }), wifiLink])
        root._check(docked.best.device === ethernet && docked.wifiLink.network === wifiAp && docked.hasWifi
                && unplugged.best.device === wifiLink && Network.linkStateFor([ethernet]).wifiLink === null,
            "the wired route and connected Wi-Fi retain independent status on a docked machine")
        root._check(Network.linkSpeedText(1000) === "1 Gb/s" && Network.linkSpeedText(2500) === "2.5 Gb/s"
                && Network.linkSpeedText(100) === "100 Mb/s" && Network.linkSpeedText(0) === "" && Network.linkSpeedText(undefined) === "",
            "a cable's speed reads as its box says it, and an unknown one not at all")
        // iwd in place of NetworkManager: the same shape, from its own bus service
        const iwdFace = props => {
            const face = {}
            for (const name in props) face[name] = { type: "s", data: props[name] }
            return face
        }
        const iwdRead = (state, dbm) => "objects\t" + JSON.stringify({ type: "a{oa{sa{sv}}}", data: [{
            "/net/connman/iwd/0": { "net.connman.iwd.Adapter": iwdFace({ Powered: true }) },
            "/net/connman/iwd/0/3": { "net.connman.iwd.Device": iwdFace({ Name: "wlan9", Powered: true, Adapter: "/net/connman/iwd/0", Mode: "station" }),
                "net.connman.iwd.Station": iwdFace({ State: state }) },
            "/net/connman/iwd/0/3/a_psk": { "net.connman.iwd.Network": iwdFace({ Name: "Tab\there", Type: "psk", Device: "/net/connman/iwd/0/3",
                Connected: state === "connected", KnownNetwork: "/net/connman/iwd/a_psk" }) },
            "/net/connman/iwd/0/3/b_8021x": { "net.connman.iwd.Network": iwdFace({ Name: "Office", Type: "8021x", Device: "/net/connman/iwd/0/3", Connected: false }) }
        }] }) + "\nrange\t" + JSON.stringify({ data: [[["/net/connman/iwd/0/3/a_psk", dbm * 100], ["/net/connman/iwd/0/3/b_8021x", -9500]]] })
            + "\nwired\teth9\tdown\n"
        const iwdWas = { running: Iwd.running, powered: Iwd.powered }
        Iwd.adopt(Iwd.parse(iwdRead("disconnected", -70)))
        const iwdCard = Iwd.devices.find(d => d.type === Net.DeviceType.Wifi)
        const iwdNet = iwdCard?.networks.values.find(n => n.name === "Tab\there")
        const iwdIdle = Network.linkStateFor(Iwd.devices).best === null && Network.linkStateFor(Iwd.devices).hasWifi && Iwd.powered
            && iwdNet?.known === true && iwdNet.signalStrength === 0.5
            && iwdCard.networks.values.find(n => n.name === "Office").security === Net.WifiSecurityType.Wpa2Eap
        Iwd.adopt(Iwd.parse(iwdRead("connected", -40)))
        const iwdLink = Network.linkStateFor(Iwd.devices).best
        root._check(iwdIdle && iwdLink?.network === iwdNet && iwdLink.device === iwdCard && iwdNet.signalStrength === 1
                && Iwd.parse("").cards.length === 0,
            "iwd's cards and networks read as NetworkManager's do, and stay the same objects from one read to the next")
        Iwd.adopt(Iwd.parse(""))
        root._check(Iwd.devices.length === 0 && !Iwd.powered, "a card that leaves takes its networks with it")
        Iwd.running = iwdWas.running
        Iwd.powered = iwdWas.powered
        const iwdHeard = n => "Passphrase: " + "x\b*".repeat(n)
        root._check(Iwd.nextKey("Type the network", "a*c", 0) === "" && Iwd.nextKey(iwdHeard(0), "a*c", 0) === "a"
                && Iwd.nextKey(iwdHeard(1) + "*", "a*c", 1) === "*" && Iwd.nextKey(iwdHeard(1), "a*c", 2) === ""
                && Iwd.nextKey(iwdHeard(3), "a*c", 3) === "\n" && Iwd.nextKey(iwdHeard(3), "a*c", 4) === "",
            "a Wi-Fi key is typed into iwctl one character at a time, each after its star")

        const netDev = "Inter-|   Receive |  Transmit\n face |bytes    packets\n"
            + "  wlo1: 1 2 3\n    lo: 4 5 6\n  tun0: 7 8 9\n"
        root._check(Network.interfaceNames(netDev) === "lo tun0 wlo1"
                && Network.interfaceNames(netDev.replace("  tun0: 7 8 9\n", "")) === "lo wlo1"
                && Network.interfaceNames("") === "",
            "the interface list names every interface and skips the header")
        const interfacesWas = Network._interfaceNames
        Network._vpnSettleTimer.stop()
        Network._interfaceNames = "lo wlo1"
        Network._applyInterfaceNames("  wlo1: 1\n  lo: 2\n")
        const unchangedArmed = Network._vpnSettleTimer.running
        Network._applyInterfaceNames("  wlo1: 1\n  lo: 2\n  wg0: 3\n")
        const tunnelArmed = Network._vpnSettleTimer.running
        const tunnelNames = Network._interfaceNames
        Network._vpnSettleTimer.stop()
        Network._interfaceNames = interfacesWas
        root._check(!unchangedArmed && tunnelArmed && tunnelNames === "lo wg0 wlo1",
            "a tunnel interface appearing rechecks the VPN, an unchanged list does not")

        const savedWeak = { active: false, known: true, signal: 20, ssid: "b" }
        const strangerStrong = { active: false, known: false, signal: 95, ssid: "a" }
        const joined = { active: true, known: false, signal: 10, ssid: "c" }
        root._check(Network._compareWifi(savedWeak, strangerStrong) < 0
                && Network._compareWifi(joined, savedWeak) < 0
                && Network._compareWifi(strangerStrong, savedWeak) > 0,
            "the Wi-Fi list ranks the connected network, then saved ones, then signal")

        const weakSavedAp = { connected: false, known: true, signalStrength: 0.3 }
        const strongUnknownAp = { connected: false, known: false, signalStrength: 0.9 }
        const connectedAp = { connected: true, known: false, signalStrength: 0.1 }
        root._check(Network._preferWifiNetwork(weakSavedAp, strongUnknownAp)
                && !Network._preferWifiNetwork(strongUnknownAp, weakSavedAp)
                && Network._preferWifiNetwork(connectedAp, weakSavedAp)
                && Network._preferWifiNetwork(
                    { connected: false, known: true, signalStrength: 0.8 }, weakSavedAp),
            "duplicate SSIDs choose connected, then saved, then strongest access point")
        root._check(!Network._wifiInRange({ known: true, connected: false, stateChanging: false, signalStrength: 0 })
                && Network._wifiInRange({ known: true, connected: false, stateChanging: false, signalStrength: 0.2 })
                && Network._wifiInRange({ known: true, connected: false, stateChanging: true, signalStrength: 0 })
                && Network._wifiInRange({ known: false, connected: false, stateChanging: false, signalStrength: 0 }),
            "a saved network with no access point in range stays off the Wi-Fi list unless it is joining")
        root._check(Network.pskRefused("short") && Network.pskRefused("x".repeat(65))
                && Network.pskRefused("g".repeat(64)) && !Network.pskRefused("a".repeat(64))
                && !Network.pskRefused("password") && !Network.pskRefused("p\u00e4ssw\u00f6"),
            "a WPA key NetworkManager would refuse unseen is caught at once, a short non-ASCII one is left to it")

        const publishedWifiWas = Network._publishedWifiNetworks
        Network._publishedWifiNetworks = [{
            ssid: "probe", label: "Probe", glyph: "tier-2",
            secured: true, active: false, known: true
        }]
        const stableWifiModel = Network.wifiNetworks
        const equivalentWifiPublished = Network._publishWifiNetworks([{
            ssid: "probe", label: "Probe", glyph: "tier-2",
            secured: true, active: false, known: true
        }])
        root._check(!equivalentWifiPublished
                && Network.wifiNetworks === stableWifiModel,
            "unchanged visible Wi-Fi roles keep the published model identity")
        const changedWifiPublished = Network._publishWifiNetworks([{
            ssid: "probe", label: "Probe", glyph: "tier-3",
            secured: true, active: false, known: true
        }])
        root._check(changedWifiPublished
                && Network.wifiNetworks !== stableWifiModel,
            "a visible Wi-Fi tier change publishes a fresh model")
        Network._publishedWifiNetworks = publishedWifiWas

        const wifiConnectingWas = Network.wifiConnecting
        const wifiErrorWas = Network.wifiError
        const wifiReasonWas = Network.wifiErrorReason
        Network.wifiError = "probe failure"
        Network.wifiErrorReason = Net.ConnectionFailReason.WifiAuthTimeout
        root._check(Network.wifiErrorText === "Wrong password" && Network.wifiErrorNeedsSecret,
            "an authentication timeout offers a password retry")
        Network.wifiErrorReason = Net.ConnectionFailReason.NoSecrets
        root._check(Network.wifiErrorText === "Wrong password" && Network.wifiErrorNeedsSecret,
            "a refused key reads as a wrong password, the way NetworkManager reports a mistyped one")
        const saved = flags => ({ nmSettings: [{ read: () => ({ "802-11-wireless-security": flags === null ? {} : { "psk-flags": flags } }) }] })
        root._check([1, 2, 3].every(flags => Network.keyKeptElsewhere(saved(flags)) !== null)
                && [null, 0, 4].every(flags => Network.keyKeptElsewhere(saved(flags)) === null)
                && Network.keyKeptElsewhere({ nmSettings: [{ read: () => ({}) }] }) === null && Network.keyKeptElsewhere(null) === null,
            "a saved network whose key stays with the user's wallet, or is asked for each time, is known as such")
        Network.wifiNeedsRestart = true
        root._check(Network.wifiErrorText === "Restart first" && !Network.wifiErrorNeedsSecret,
            "with the kernel's Wi-Fi cipher gone, a refused key asks for a restart, not for another password")
        Network.wifiNeedsRestart = false
        Network.wifiErrorReason = Net.ConnectionFailReason.WifiNetworkLost
        root._check(Network.wifiErrorText === "Out of range" && !Network.wifiErrorNeedsSecret,
            "a lost Wi-Fi network says it is out of range rather than offering a password retry")
        root._check(Network.wifiErrorOutlived(true, true, true) && Network.wifiErrorOutlived(false, true, false)
                && !Network.wifiErrorOutlived(false, true, true) && !Network.wifiErrorOutlived(false, false, false),
            "a failed join's error goes once Wi-Fi settles elsewhere with the list closed, and stays while it is open")
        Network.wifiErrorReason = Net.ConnectionFailReason.WifiClientDisconnected
        root._check(Network.wifiErrorText === "Failed" && !Network.wifiErrorNeedsSecret,
            "an interrupted Wi-Fi connection reports a plain failure")
        const cardWas = { scan: Network._scanRequests.active, home: MenuState.homeActive }
        const plain = Network.joinCard()
        Network.wifiErrorReason = Net.ConnectionFailReason.NoSecrets
        const wrongKey = Network.joinCard()
        Network._scanRequests.set(root, true)
        const onList = Network.joinCard()
        Network._scanRequests.set(root, false)
        root._check(!cardWas.scan && !cardWas.home && plain?.join("|") === "Could not connect to probe failure|Click to try again."
                && wrongKey?.[1] === "Wrong password. Click to try again." && onList === null,
            "a Wi-Fi join that fails with its list closed gets a card that says why; an open list's row says it: " + [plain, wrongKey, onList].join(" / "))
        Network.clearWifiError()
        root._check(Network.joinCard() === null, "no Wi-Fi card without a failure")
        root._check(Network.wifiErrorText === "" && !Network.wifiErrorNeedsSecret,
            "clearing a Wi-Fi error also removes its status")
        Network.wifiConnecting = "probe replacement AP"
        Network.wifiError = "old failure"
        root._check(!Network._acceptWifiLink({ name: "another network", connected: true })
                && !Network._acceptWifiLink({ name: "probe replacement AP", connected: false })
                && !Network._acceptWifiLink(null)
                && Network.wifiConnecting === "probe replacement AP",
            "an unrelated, disconnected or missing access point cannot finish a Wi-Fi attempt")
        root._check(Network._acceptWifiLink({ name: "probe replacement AP", connected: true })
                && Network.wifiConnecting === "" && Network.wifiError === ""
                && Network._pendingNetwork === null,
            "a replacement access point confirms Wi-Fi success and clears stale errors")
        root._check(!Network._acceptWifiLink({ name: "probe replacement AP", connected: true }),
            "a settled Wi-Fi attempt cannot be completed twice")
        Network.wifiConnecting = wifiConnectingWas
        Network.wifiError = wifiErrorWas
        Network.wifiErrorReason = wifiReasonWas

        const vpnStateWas = Network._vpnState
        Network._vpnState = ({ active: true, name: "stale probe VPN" })
        const vpnAddressForWas = Network._vpnAddressFor
        Network._vpnAddressFor = "probe-uuid"
        Network.vpnAddress = "10.10.14.2"
        Network._clearVpnState()
        root._check(!Network.hasVpn && Network.vpnName.length === 0, "losing VPN detection clears the tunnel's state")
        const tunnel = Network.vpnFrom("802-11-wireless::u1:Home\ntun:bridge:u2:vnet0\nvpn::u3:Work\\:Lab\nwireguard::u4:wg0\n")
        root._check(tunnel.active && tunnel.name === "Work:Lab" && tunnel.uuid === "u3"
                && !Network.vpnFrom("tun:bridge:u2:vnet0\nloopback::u0:lo\n").active
                && Network.vpnFrom("tun::u5:tailscale0").name === "tailscale0" && !Network.vpnFrom("").active,
            "a tunnel is a VPN, a virtual machine's port on a bridge is not")
        root._check(Network.vpnAddress.length === 0 && Network._vpnAddressFor.length === 0,
            "a VPN going away takes its address off the Connectivity card")
        Network._vpnAddressFor = ""
        Network._vpnState = ({ active: true, name: "probe VPN", uuid: "probe-up-uuid" })
        root._check(Network._vpnAddressFor === "probe-up-uuid",
            "a tunnel coming up asks for its address from the state change itself")
        Network._vpnState = vpnStateWas
        Network._vpnAddressFor = vpnAddressForWas
        root._check(Network.vpnAddressFrom("10.10.14.23/23\n") === "10.10.14.23"
                && Network.vpnAddressFrom("10.8.0.2/24 | 10.8.0.3/24") === "10.8.0.2"
                && Network.vpnAddressFrom("") === ""
                && Network.vpnAddressFrom("fe80::1/64") === "",
            "the VPN row shows the tunnel's first IPv4 address without its prefix")
        root._check(Network.vpnAddressFrom("\nfd00:1234::2/64\n") === "fd00:1234::2"
                && Network.vpnAddressFrom("2001:db8::1/128 | 2001:db8::2/64") === "2001:db8::1"
                && Network.vpnAddressFrom("2001:db8:0:1:2:3:4:5/64") === "2001:db8:0:1:2:3:4:5"
                && Network.vpnAddressFrom("::ffff:192.0.2.1/128") === "::ffff:192.0.2.1",
            "IPv6-only VPNs expose compressed, full and IPv4-mapped tunnel addresses")
        root._check(Network.vpnAddressFrom("fd00::2/64\n10.8.0.2/24\n") === "10.8.0.2"
                && Network.vpnAddressFrom("10.8.0.2/24\nfd00::2/64\n") === "10.8.0.2",
            "dual-stack VPNs keep their IPv4 address regardless of field order")
        root._check(Network.vpnAddressFrom("not-an-address\nfd00::2/64\nfe80::1/64") === "fd00::2"
                && Network.vpnAddressFrom("fe80::1/64\nfd00::2/64") === "fd00::2",
            "a malformed line or a link-local address cannot hide the tunnel's routable address")
        {
            const addressType = Qt.createComponent("modules/menu/AddressRow.qml")
            const addressWas = [Network.localAddress, Network.localAddressMissing, Quickshell.clipboardText, SystemTools._tools]
            // without nmcli nothing can be read, whatever link this machine has
            SystemTools._tools = Object.assign({}, addressWas[3], { nmcli: false })
            const addressRow = addressType.status === Component.Ready ? addressType.createObject(root, { width: 300, live: true }) : null
            const asked = addressRow !== null && Network._localAddressRequests.active
            const away = addressRow !== null && !addressRow.wanted && !addressRow.visible
            Network.localAddress = "192.0.2.7"
            const shown = addressRow !== null && addressRow.valueText === "192.0.2.7" && !addressRow.passive
            if (addressRow) addressRow.activated()
            const copied = addressRow !== null && addressRow.status === "Address copied"
                && Quickshell.clipboardText === "192.0.2.7"
            if (addressRow) addressRow.live = false
            root._check(asked && away && shown && copied && !Network._localAddressRequests.active
                    && Network.localAddress === "192.0.2.7",
                "the network dropdown's address row asks for this machine's address only while open, keeps the last one, "
                    + "and a click copies it and says so")
            if (addressRow) addressRow.destroy()
            addressType.destroy()
            SystemTools._tools = addressWas[3]
            Quickshell.clipboardText = addressWas[2]
            Network.localAddress = addressWas[0]; Network.localAddressMissing = addressWas[1]
        }

        const wheelKey = "probe-scroll"
        root._check(Scroll._processDelta(60, wheelKey, 120, 2, 0) === 0,
            "a half-notch wheel step emits nothing on its own")
        root._check(Scroll._processDelta(60, wheelKey, 120, 2, 0) === 1,
            "two half-notches accumulate into one step")
        root._check(Scroll._processDelta(600, wheelKey, 120, 2, 0) === 2,
            "one wheel burst emits at most the step ceiling")
        root._check(Scroll._processDelta(1, wheelKey, 120, 2, 0) === 0,
            "a capped wheel burst leaves no queued whole steps for the next movement")
        const remainderKey = "probe-scroll-remainder"
        root._check(Scroll._processDelta(660, remainderKey, 120, 2, 0) === 2
                && Scroll._processDelta(59, remainderKey, 120, 2, 0) === 0
                && Scroll._processDelta(1, remainderKey, 120, 2, 0) === 1,
            "a capped wheel burst retains its fractional notch")
        const negativeKey = "probe-scroll-negative"
        root._check(Scroll._processDelta(-660, negativeKey, 120, 2, 0) === -2
                && Scroll._processDelta(-59, negativeKey, 120, 2, 0) === 0
                && Scroll._processDelta(-1, negativeKey, 120, 2, 0) === -1,
            "negative wheel bursts discard excess whole steps and retain their fraction")
        const reverseKey = "probe-scroll-reverse"
        root._check(Scroll._processDelta(60, reverseKey, 60, 1, 0) === 1,
            "a touchpad can emit a complete notch with no remainder")
        Scroll._lastSteps[reverseKey] = Date.now()
        root._check(Scroll._processDelta(-60, reverseKey, 60, 1, 1000) === -1,
            "a touchpad direction reversal bypasses throttling even with no remainder")
        Scroll._lastSteps[reverseKey] = Date.now()
        root._check(Scroll._processDelta(20, reverseKey, 60, 1, 1000) === 0
                && Scroll._processDelta(40, reverseKey, 60, 1, 1000) === 1,
            "a touchpad reversal split across events bypasses the previous direction's throttle")
        const throttleKey = "probe-scroll-throttle"
        Scroll._lastSteps[throttleKey] = Date.now()
        root._check(Scroll._processDelta(180, throttleKey, 60, 1, 1000) === 0,
            "touchpad input respects the interval between steps")
        Scroll._lastSteps[throttleKey] = Date.now() - 2000
        root._check(Scroll._processDelta(1, throttleKey, 60, 1, 1000) === 1
                && Scroll._accums[throttleKey] === 1,
            "a throttled touchpad burst resumes with one step and no whole-step backlog")
        const expiredKey = "probe-scroll-expired"
        Scroll._processDelta(60, expiredKey, 120, 2, 0)
        Scroll._expires[expiredKey] = Date.now() - 1
        root._check(Scroll._processDelta(60, expiredKey, 120, 2, 0) === 0,
            "input arriving before a delayed cleanup does not reuse an expired half-notch")
        const rollbackKey = "probe-scroll-clock-rollback"
        Scroll._processDelta(60, rollbackKey, 120, 2, 0)
        Scroll._expires[rollbackKey] = Date.now() + 3600000
        root._check(Scroll._processDelta(60, rollbackKey, 120, 2, 0) === 0,
            "a clock rollback discards a previous wheel gesture's half-notch")
        Scroll._lastSteps[rollbackKey] = Date.now() + 3600000
        Scroll._expires[rollbackKey] = Date.now() + 3600000
        root._check(Scroll._processDelta(120, rollbackKey, 120, 2, 1000) === 1,
            "a clock rollback cannot leave wheel steps throttled until the old time returns")
        Scroll._expires[rollbackKey] = Date.now() + 3600000
        Scroll._expireKeys(Date.now())
        root._check(Scroll._expires[rollbackKey] === undefined
                && Scroll._lastSteps[rollbackKey] === undefined,
            "shared wheel cleanup removes gestures stamped before a clock rollback")
        const rollbackPageWas = Scroll._page.movedAt
        Scroll._page.movedAt = Date.now() + 3600000
        root._check(!Scroll.wheelBelongsToPage(Date.now() + 3600000),
            "future page and hover timestamps cannot keep a slider's wheel input on the page")
        Scroll._page.movedAt = rollbackPageWas
        const cleanupTime = Date.now()
        const retainedKey = "probe-scroll-retained"
        Scroll._processDelta(40, retainedKey, 120, 2, 0)
        Scroll._expires[expiredKey] = cleanupTime
        Scroll._expires[retainedKey] = cleanupTime + Scroll.resetMs
        root._check(Scroll._expireKeys(cleanupTime) > 0
                && Scroll._accums[expiredKey] === undefined
                && Scroll._directions[expiredKey] === undefined
                && Scroll._lastSteps[expiredKey] === undefined
                && Scroll._expires[expiredKey] === undefined
                && Scroll._accums[retainedKey] === 40,
            "wheel cleanup removes expired state while preserving another control's gesture")
        root._check(Scroll._processDelta(80, retainedKey, 120, 2, 0) === 1,
            "a gesture retained by shared cleanup finishes its own notch")
        for (const reservedKey of ["__proto__", "constructor", "toString"]) {
            root._check(Scroll._processDelta(60, reservedKey, 120, 2, 0) === 0
                    && Scroll._processDelta(60, reservedKey, 120, 2, 0) === 1,
                "wheel keys remain independent for " + reservedKey)
        }
        Scroll._expireKeys(Date.now() + 2000)
        root._check(Object.keys(Scroll._expires).length === 0
                && Object.keys(Scroll._accums).length === 0
                && Object.keys(Scroll._directions).length === 0
                && Object.keys(Scroll._lastSteps).length === 0,
            "completed wheel gestures leave no retained control state")
        const notchUp = inverted => ({ angleDelta: { x: 0, y: 120 }, inverted: inverted })
        root._check(Scroll.processLevelWheel(notchUp(false), "probe-level-a") === 1
                && Scroll.processLevelWheel(notchUp(true), "probe-level-b") === -1
                && Scroll.processControlWheel(notchUp(true), "probe-level-c") === 1,
            "natural scrolling flips a level control but not content navigation")
        const pad = (x, y) => ({ angleDelta: { x: x, y: y }, pixelDelta: { x: x / 8, y: y / 8 },
            device: { type: PointerDevice.TouchPad } })
        const phaseKey = "probe-gesture-phase"
        Scroll.processControlWheel(pad(0, 40), phaseKey)
        Scroll.processControlWheel(Object.assign(pad(0, 0), { phase: Qt.ScrollEnd }), phaseKey)
        root._check(Scroll.processControlWheel(pad(0, 20), phaseKey) === 0,
            "a completed touchpad gesture cannot lend its remainder to the next gesture")
        Scroll.processControlWheel(Object.assign(pad(0, 40), { phase: Qt.ScrollBegin }), phaseKey)
        root._check(Scroll._accums[phaseKey] === 40,
            "a touchpad begin discards old state while retaining its own delta")
        Scroll.resetControl(phaseKey)
        const trayPhaseKey = "probe-tray-gesture-phase"
        Scroll.processTrayWheel(pad(0, 40), trayPhaseKey)
        Scroll.processTrayWheel(pad(40, 0), trayPhaseKey)
        Scroll.processTrayWheel(Object.assign(pad(0, 0), { phase: Qt.ScrollEnd }), trayPhaseKey)
        root._check(Scroll.processTrayWheel(pad(0, 20), trayPhaseKey).steps === 0
                && Scroll.processTrayWheel(pad(20, 0), trayPhaseKey).steps === 0,
            "a tray gesture end clears both axis remainders")
        Scroll.resetControl(trayPhaseKey + ":h")
        Scroll.resetControl(trayPhaseKey + ":v")
        for (const axes of [[80, 0], [80, 10]]) {
            const key = "probe-horizontal:" + axes[1]
            Scroll.processControlWheel(pad(0, 40), key)
            const rejected = Scroll.processControlWheel(pad(axes[0], axes[1]), key)
            root._check(rejected === 0 && Scroll._accums[key] === undefined
                    && Scroll._directions[key] === undefined && Scroll._lastSteps[key] === undefined
                    && Scroll._expires[key] === undefined
                    && Scroll.processControlWheel(pad(0, 20), key) === 0,
                "a horizontal touchpad gesture discards the previous control remainder (vertical " + axes[1] + ")")
            Scroll.resetControl(key)
        }
        const horizontalThrottleKey = "probe-horizontal-throttle"
        Scroll.processControlWheel(pad(0, 60), horizontalThrottleKey)
        Scroll._lastSteps[horizontalThrottleKey] = Date.now() + 1000
        Scroll.processControlWheel(pad(80, 10), horizontalThrottleKey)
        root._check(Scroll.processControlWheel(pad(0, 60), horizontalThrottleKey) === 1,
            "returning from a horizontal gesture starts a new control step without the old throttle")
        Scroll.resetControl(horizontalThrottleKey)
        let padSteps = 0
        for (let i = 0; i < 12; i++) padSteps += Scroll.processTrayWheel(pad(0, 12), "probe-tray-a").steps
        const trayNotch = Scroll.processTrayWheel(notchUp(false), "probe-tray-b")
        const trayLeft = Scroll.processTrayWheel({ angleDelta: { x: -120, y: 0 } }, "probe-tray-c")
        root._check(padSteps === 1 && trayNotch.steps === 1 && !trayNotch.horizontal
                && trayLeft.steps === -1 && trayLeft.horizontal,
            "a touchpad flick reaches a tray app as one step, not one call per event")

        SystemTools._tools = toolsWas
        SystemTools.packageFamily = familyWas
        SystemTools.ready = readyWas
        ShellSettings.updatesIncludeAur = includeAurWas
    }

    function _checksShellUpdate(): void {
        const commitLines = []
        for (let i = 0; i < ShellUpdate.maxCommitDetail + 20; i++)
            commitLines.push("abcdef" + i + " " + "subject".repeat(100))
        const parsedCommits = ShellUpdate._parseCommits(commitLines.join("\n"))
        root._check(parsedCommits.length === ShellUpdate.maxCommitDetail,
            "shell update caps commit detail models")
        root._check(parsedCommits[0].subject.length === ShellUpdate.maxCommitSubjectChars,
            "shell update bounds commit subjects")
        const parsedKv = ShellUpdate._parseKv("__proto__=spoof\nsupported=1")
        root._check(Object.getPrototypeOf(parsedKv) === null && parsedKv.supported === "1",
            "shell update parses status into a prototype-safe map")
        ShellUpdate._parse("1\ntarget abc1234 v1.2.3 verified\nabc1234 signed release")
        root._check(ShellUpdate.targetVerified && ShellUpdate.targetTag === "v1.2.3",
            "shell update recognizes an explicitly verified release target")
        ShellUpdate._parseReleaseNotes("target v1.2.3\nAdded\tA **bounded** `summary`\nFixed\tA [bug](https://example.invalid)")
        root._check(ShellUpdate.releaseNotes.length === 2
                && ShellUpdate.releaseNotes[0].category === "Added"
                && ShellUpdate.releaseNotes[0].subject === "A bounded summary"
                && ShellUpdate.releaseNotes[1].subject === "A bug",
            "shell update parses categorized notes for the verified target")
        ShellUpdate._parseReleaseNotes("target v1.2.4\nAdded\tWrong release")
        root._check(ShellUpdate.releaseNotes.length === 0,
            "shell update rejects cached notes for another release")
        ShellUpdate._parseReleaseNotes("target v1.2.3\nForged\tUnknown category")
        root._check(ShellUpdate.releaseNotes.length === 0,
            "shell update rejects unknown release-note categories")
        const wordy = "# Silere Shell 1.2.3\n\n## Fixed\n\n" + "- One more\n".repeat(250)
        root._check(ShellUpdate.noteRows(ShellUpdate.releaseNoteLines(wordy)).length === 250,
            "a long release lists every one of its notes")
        const installedNotes = ShellUpdate.noteRows(ShellUpdate.releaseNoteLines("# Silere Shell 1.2.3\n\n**Upgrading:** none.\n\n"
            + "## Added\n\n- A **new** row in\n  Settings, wrapped\n- Second `item`\n### Bar\n- Under a subsection\n"
            + "## Upgrading\n- Not a note\n## Fixed\n\n- A [bug](https://example.invalid) fixed\n\n[Compare](https://example.invalid)\n"))
        root._check(installedNotes.length === 4 && installedNotes[0].subject === "A new row in Settings, wrapped"
                && installedNotes[1].subject === "Second item" && installedNotes[2].category === "Added"
                && installedNotes[3].category === "Fixed" && installedNotes[3].subject === "A bug fixed",
            "the installed release's notes read as the updater reads them: wrapped items joined, other sections left out")
        root._check(ShellUpdate.releaseLead("# Silere Shell 1.2.3\n\nReleased 2026-01-01.\n\nFirst `para`\nwraps.\n\n"
                + "Second [link](https://example.invalid).\n\n**Upgrading:** none.\n\n## Added\n\n- An item\n")
                    === "First para wraps.\n\nSecond link."
                && ShellUpdate.releaseLead("# Silere Shell 1.2.3\n\nReleased 2026-01-01.\n\n**Upgrading:** none.\n") === "",
            "the notes' opening paragraphs read as plain text, kept apart, and a release without them shows none")
        const fiftyNotes = "## Fixed\n\n" + Array.from({ length: 50 }, (_, i) => "- Fix " + i).join("\n") + "\n"
        root._check(ShellUpdate.noteRows(ShellUpdate.releaseNoteLines(fiftyNotes)).length === 50,
            "a monthly release's fifty notes list whole")
        ShellUpdate._parse("1\ntarget abc1234 v1.2.3\nabc1234 legacy update")
        root._check(!ShellUpdate.targetVerified,
            "shell update rejects legacy status without a verification marker")
        ShellUpdate._parse("7changes\ntarget abc1234 v1.2.3 verified extra\nabc1234 forged status")
        root._check(ShellUpdate.count === 0 && !ShellUpdate.targetVerified
                && ShellUpdate.targetTag.length === 0 && ShellUpdate._flagMalformed
                && ShellUpdate.statusText === "Status unavailable" && !ShellUpdate.upToDate,
            "shell update warns on partial counts and rejects inexact verification metadata")
        ShellUpdate._parse("100001\ntarget abc1234 v1.2.3 verified\nabc1234 oversized status")
        root._check(ShellUpdate.count === 0 && ShellUpdate._flagMalformed,
            "shell update warns on oversized cached pending counts")
        root._check(ShellUpdate._epochMsFrom("1234seconds") === 0
                && ShellUpdate._epochMsFrom("1234") === 1234000,
            "shell update accepts only whole epoch timestamps")
        const persistedErrorWas = ShellUpdate.persistedCheckError
        const persistedErrorMsWas = ShellUpdate.persistedCheckErrorMs
        const errorMalformedWas = ShellUpdate._errorMalformed
        ShellUpdate._parsePersistedError("1234\nfetch failed\ntry again")
        root._check(ShellUpdate.persistedCheckErrorMs === 1234000
                && ShellUpdate.persistedCheckError === "fetch failed try again"
                && !ShellUpdate._errorMalformed,
            "shell update safely parses persisted unattended failures")
        ShellUpdate._parsePersistedError("yesterday\nfetch failed")
        root._check(ShellUpdate.persistedCheckError.length === 0
                && ShellUpdate._errorMalformed,
            "shell update rejects malformed persisted failure state")
        const liveCheckErrorWas = ShellUpdate.lastCheckError
        const nowWas = ShellUpdate._nowMs
        ShellUpdate._parsePersistedError("1234\nfetch failed")
        ShellUpdate.lastCheckError = ""
        ShellUpdate._nowMs = 1234000 + 7200000
        root._check(ShellUpdate.checkErrorAge === "2 h ago",
            "a persisted update failure reports how long ago it happened")
        ShellUpdate.lastCheckError = "Update check failed"
        root._check(ShellUpdate.checkErrorAge === "",
            "a failure from this session is not stamped with the persisted age")
        ShellUpdate.lastCheckError = liveCheckErrorWas
        ShellUpdate._nowMs = nowWas
        ShellUpdate.persistedCheckError = persistedErrorWas
        ShellUpdate.persistedCheckErrorMs = persistedErrorMsWas
        ShellUpdate._errorMalformed = errorMalformedWas
        ShellUpdate._parse("")
        const checkedLoadedWas = ShellUpdate._checkedLoaded
        const flagLoadedWas = ShellUpdate._flagLoaded
        const flagReadErrorWas = ShellUpdate._flagReadError
        const flagMalformedWas = ShellUpdate._flagMalformed
        const checkedReadErrorWas = ShellUpdate._checkedReadError
        const errorLoadedWas = ShellUpdate._errorLoaded
        const errorReadErrorWas = ShellUpdate._errorReadError
        const lastCheckWas = ShellUpdate.lastCheckMs
        ShellUpdate._flagLoaded = false
        ShellUpdate._checkedLoaded = false
        ShellUpdate._errorLoaded = false
        ShellUpdate.lastCheckMs = 0
        root._check(ShellUpdate.statusText === "Reading status" && !ShellUpdate.upToDate,
            "shell update does not claim success before both status files load")
        ShellUpdate._flagLoaded = true
        ShellUpdate._checkedLoaded = true
        ShellUpdate._errorLoaded = true
        root._check(ShellUpdate.statusText === "Not checked yet" && !ShellUpdate.upToDate,
            "shell update does not call a missing check timestamp up to date")
        ShellUpdate._checkedReadError = true
        root._check(ShellUpdate.statusText === "Status unavailable" && !ShellUpdate.upToDate,
            "an unreadable update status cannot appear up to date")
        ShellUpdate.lastCheckMs = lastCheckWas
        ShellUpdate._flagLoaded = flagLoadedWas
        ShellUpdate._checkedLoaded = checkedLoadedWas
        ShellUpdate._flagReadError = flagReadErrorWas
        ShellUpdate._flagMalformed = flagMalformedWas
        ShellUpdate._checkedReadError = checkedReadErrorWas
        ShellUpdate._errorLoaded = errorLoadedWas
        ShellUpdate._errorReadError = errorReadErrorWas

        // a checkout demoted to development after an earlier managed check keeps its old
        // lastCheckMs forever (nothing clears it) — upToDate must not read that as current
        const installationModeWas = ShellUpdate.installationMode
        ShellUpdate._flagLoaded = true
        ShellUpdate._checkedLoaded = true
        ShellUpdate._errorLoaded = true
        ShellUpdate.lastCheckMs = 1234000
        ShellUpdate.installationMode = "development"
        root._check(!ShellUpdate.upToDate && ShellUpdate.statusDetail === "Managed with Git",
            "a stale check timestamp from before a checkout became development is not reported as up to date")
        ShellUpdate.installationMode = installationModeWas
        ShellUpdate.lastCheckMs = lastCheckWas
        ShellUpdate._flagLoaded = flagLoadedWas
        ShellUpdate._checkedLoaded = checkedLoadedWas
        ShellUpdate._errorLoaded = errorLoadedWas

        const checkoutStateWas = {
            versionReady: ShellUpdate.versionReady, versionError: ShellUpdate.versionError,
            installationMode: ShellUpdate.installationMode, packaged: ShellUpdate.packaged,
            count: ShellUpdate.count,
            lastCheckMs: ShellUpdate.lastCheckMs, _flagLoaded: ShellUpdate._flagLoaded,
            _checkedLoaded: ShellUpdate._checkedLoaded, _errorLoaded: ShellUpdate._errorLoaded
        }
        ShellUpdate._flagLoaded = true
        ShellUpdate._checkedLoaded = true
        ShellUpdate._errorLoaded = true
        ShellUpdate.lastCheckMs = 1234000
        ShellUpdate.installationMode = "managed"
        ShellUpdate.packaged = false
        ShellUpdate.versionReady = false
        ShellUpdate.versionError = ""
        root._check(!ShellUpdate.upToDate && ShellUpdate.statusText === "Reading checkout",
            "a cached successful check waits for the checkout state before claiming up to date")
        ShellUpdate.versionError = "The checkout state check timed out"
        root._check(!ShellUpdate.upToDate && ShellUpdate.statusText === "Status unavailable"
                && ShellUpdate.statusReadError === ShellUpdate.versionError,
            "a failed checkout verification is reported instead of a cached up-to-date result")
        const checkedNowWas = ShellUpdate._nowMs
        ShellUpdate.versionError = ""
        ShellUpdate.versionReady = true
        ShellUpdate._nowMs = 10 * 86400000
        ShellUpdate.lastCheckMs = ShellUpdate._nowMs - 3600000
        const freshDetail = ShellUpdate.statusDetail
        ShellUpdate.lastCheckMs = ShellUpdate._nowMs - 3 * 86400000
        root._check(freshDetail === "Up to date · checked 1 h ago" && ShellUpdate.checkStale
                && ShellUpdate.statusDetail === "No update found 3 days ago",
            "an update check two days old says when it found nothing instead of up to date, as silere status does")
        ShellUpdate._nowMs = checkedNowWas
        ShellUpdate.lastCheckMs = 1234000
        ShellUpdate.versionReady = false
        const shellUpdateShownWas = ShellSettings.barShowShellUpdate
        ShellSettings.barShowShellUpdate = true
        ShellUpdate.versionError = ""
        ShellUpdate.count = 1
        const shellUpdatePill = shellUpdateWidgetFactory.createObject(barFixtureHost)
        root._check(shellUpdatePill !== null, "the shell update widget builds for installation-mode checks")
        if (shellUpdatePill) {
            root._check(shellUpdatePill.show, "a managed checkout shows its pending release in the bar")
            ShellUpdate.packaged = true
            root._check(!shellUpdatePill.show, "a package install hides stale self-update cache entries")
            const notesWas = ShellUpdate.installedNotes, tagWas = ShellUpdate._packagedNotesTag
            ShellUpdate.installedNotes = installedNotes
            ShellUpdate._packagedNotesTag = "v1.2.3"
            const overview = Qt.createComponent("modules/menu/settings/SettingsUpdatesSection.qml")
                .createObject(barFixtureHost, { width: 440 })
            const notes = root._findTrayNode(overview, item => item.title === "Release notes")
            ShellUpdate.notesWanted = true
            root._check(notes && notes.visible && notes.expanded && notes.status === "v1.2.3, installed"
                    && overview._notes[0]?.subject === installedNotes[0].subject,
                "a packaged update notice opens the installed release notes even with a pending Git update in the cache")
            overview.destroy()
            ShellUpdate._packagedNotesTag = tagWas
            ShellUpdate.installedNotes = notesWas
            ShellUpdate.packaged = false
            ShellUpdate.installationMode = "development"
            root._check(!shellUpdatePill.show, "a development checkout hides stale self-update cache entries")
            shellUpdatePill.destroy()
        }
        ShellSettings.barShowShellUpdate = shellUpdateShownWas
        for (const key of Object.keys(checkoutStateWas)) ShellUpdate[key] = checkoutStateWas[key]
    }

    function _checkPowerProfileReconnect(): void {
        const was = { tools: SystemTools._tools, seen: PowerProfiles._seenProfile,
            osdProfile: OsdBarState._powerProfile, armed: OsdBarState._armed,
            enabled: ShellSettings.osdEnabled }
        SystemTools._tools = { busctl: true, "@powerprofiles": true }
        OsdBarState._armed = true
        ShellSettings.osdEnabled = true
        // The new daemon can restore a different mode. Neither its initial read
        // nor loss of the old daemon is a new choice made by the user.
        const current = PowerProfiles.profile
        const previous = current === "balanced" ? "performance" : "balanced"
        PowerProfiles._seenProfile = previous
        OsdBarState._powerProfile = previous
        OsdBarState._clearEntries()
        SystemTools._tools = { busctl: true }
        root._check(PowerProfiles.profile === "" && PowerProfiles._seenProfile === ""
                && OsdBarState._powerProfile === "",
            "losing the power service clears the previous mode in both change watchers")
        SystemTools._tools = { busctl: true, "@powerprofiles": true }
        root._check(current.length > 0 && PowerProfiles._seenProfile === current
                && OsdBarState._powerProfile === current && OsdBarState._entryIndex("power") < 0,
            "a returning power service establishes a fresh baseline without announcing a mode change")
        SystemTools._tools = was.tools
        PowerProfiles._seenProfile = was.seen
        OsdBarState._powerProfile = was.osdProfile
        OsdBarState._armed = was.armed
        ShellSettings.osdEnabled = was.enabled
        OsdBarState._clearEntries()
    }

    // what the shell says by itself: an update that went through, a charger, a VPN that went down, a stick, headphones
    function _checkOwnNews(): void {
        const was = { tools: SystemTools._tools, reason: Updates.restartReason, asked: Updates._restartAsked,
            armed: OsdBarState._armed, enabled: ShellSettings.osdEnabled, woke: OsdBarState._wokeAt,
            open: MenuState.open, turned: Object.assign({}, Scroll._turned), known: UsbDrives._known,
            lost: Network._vpnLost, seen: Network._vpnSeenAt, due: Network._vpnLostDue }
        // nothing here may reach a notification server
        SystemTools._tools = {}
        const said = []
        const onUpgraded = count => said.push("upgraded " + count + " " + Updates.restartReason)
        const onKernel = () => said.push("kernel")
        Updates.upgraded.connect(onUpgraded)
        Updates.kernelReplaced.connect(onKernel)
        const after = (count, reason) => {
            Updates._upgradedCount = count
            Updates._acceptRestart(true, reason)
        }
        after(-1, "")
        after(12, "")
        after(-1, "")
        after(12, "kernel")
        after(-1, "kernel")
        after(-1, "")
        after(-1, "kernel")
        Updates.upgraded.disconnect(onUpgraded)
        Updates.kernelReplaced.disconnect(onKernel)
        Updates.restartReason = was.reason
        Updates._restartAsked = was.asked
        root._check(said.join() === "upgraded 12 ,upgraded 12 kernel,kernel"
                && SystemAlerts.updateCard(12, "").slice(0, 2).join() === "Updates installed,12 packages"
                && SystemAlerts.updateCard(1, "")[1] === "1 package" && SystemAlerts.updateCard(0, "")[1] === ""
                && SystemAlerts.updateCard(12, "update")[0] === "Restart to finish the update",
            "an update run from Silere says once that it is through, or that a restart is due (" + said.join() + ")")
        SystemTools._tools = was.tools

        MenuState.close()
        OsdBarState._armed = true
        ShellSettings.osdEnabled = true
        OsdBarState._wokeAt = 0
        const plugged = (onAc, charging) => {
            OsdBarState._clearEntries()
            OsdBarState._sayPlugged(onAc, charging, "", 62.4)
            const at = OsdBarState._entryIndex("charge")
            return at < 0 ? "" : OsdBarState.entries.get(at).label
        }
        const lines = [plugged(true, true), plugged(true, false), plugged(false, false)]
        ShellSettings.osdEnabled = false
        lines.push(plugged(true, true))
        ShellSettings.osdEnabled = true
        DateTime.woke(60000)
        lines.push(plugged(true, true))
        root._check(lines.join("|") === "Charging · 62%|Plugged in · 62%|||",
            "a charger going in says so on the OSD, not with the OSD off nor right after a sleep (" + lines.join("|") + ")")

        // the wheel on a bar pill
        const notch = { angleDelta: { x: 0, y: 120 } }
        const shown = kind => {
            OsdBarState.show(kind, "", 0.5, "50%", false)
            return OsdBarState._entryIndex(kind) >= 0
        }
        OsdBarState._clearEntries()
        Scroll.processLevelWheel(notch, "audio:probe-pill:1")
        const quiet = !shown("volume") && shown("brightness")
        Scroll._turned.at -= 900
        const later = shown("volume")
        Scroll.processLevelWheel(notch, "audio:probe-pill:2")
        OsdBarState.show("volume", "", 0.6, "60%", false)
        const follows = OsdBarState.entries.get(OsdBarState._entryIndex("volume")).label === "60%"
        OsdBarState._clearEntries()
        Scroll._turned.at = 0
        Scroll.noteTurned("audio")
        const clicked = !shown("volume")
        Scroll.processLevelWheel(notch, "osd:volume")
        root._check(quiet && later && follows && clicked && shown("volume"),
            "a wheel or a mute click on a bar pill raises no OSD over its own number, and one that is up goes on with it")
        OsdBarState._clearEntries()
        Object.assign(Scroll._turned, was.turned)
        OsdBarState._armed = was.armed
        OsdBarState._wokeAt = was.woke
        ShellSettings.osdEnabled = was.enabled
        if (was.open) MenuState.open = true

        const none = Network.vpnFrom("")
        const lostAfter = (line, next) => {
            Network._watchVpnDrop(Network.vpnFrom(line), next, 1000)
            Network._vpnLostTimer.stop()
            return Network._vpnLost
        }
        const drops = [lostAfter("wireguard::a:Work", none), lostAfter("vpn::a:Work", Network.vpnFrom("vpn::b:Travel")),
            lostAfter("tun::a:tun0", none), lostAfter("", none)]
        Network._vpnLost = was.lost
        Network._vpnSeenAt = was.seen
        Network._vpnLostDue = was.due
        root._check(drops.join() === "Work,,," && !Network.vpnExcused(1000, 2000, 60000)
                && Network.vpnExcused(3000, 2000, 60000) && Network.vpnExcused(55000, 58000, 60000),
            "a saved VPN that went down is named, not one another took over from, nor a drop that followed the network, a sleep or Silere")

        const disk = (serial, parts) => ({ name: "/dev/" + serial, type: "disk", tran: "usb", fstype: null, label: null,
            model: "Probe Stick", serial: serial, mountpoint: null, size: 32e9, children: parts })
        const part = (name, label, size, mount, fs) => ({ name: name, type: "part", tran: null, fstype: fs || "vfat", label: label,
            model: null, serial: null, mountpoint: mount || null, size: size })
        const root0 = { name: "/dev/root0", type: "disk", tran: "nvme", fstype: "ext4", serial: "r", mountpoint: "/", size: 1e12 }
        const listing = drives => JSON.stringify({ blockdevices: [root0].concat(drives) })
        const stick = disk("s1", [part("/dev/s1a", "EFI", 3e7), part("/dev/s1b", "HOLIDAY", 3e10)])
        UsbDrives._known = null
        const atStart = UsbDrives._accept(listing([stick])).length
        const again = UsbDrives._accept(listing([stick])).length
        const second = UsbDrives._accept(listing([stick, disk("s2", [part("/dev/s2a", null, 3e10, "/run/media/me/x")]), disk("s3", [])]))
        const broken = UsbDrives._accept("lsblk: no")
        UsbDrives._accept(listing([]))
        const back = UsbDrives._accept(listing([stick]))
        UsbDrives._known = was.known
        root._check(atStart === 0 && again === 0 && broken.length === 0 && second.map(d => d.name + d.mount).join() === "Probe Stick/run/media/me/x"
                && back.length === 1 && back[0].name === "HOLIDAY" && back[0].device === "/dev/s1b",
            "a USB drive is news once as it comes, by its largest part, and never one that was there at the start")
        const offers = (drive, opens, mounts) => UsbDrives.buttonsFor(drive, opens, mounts).map(b => b[0]).join()
        const locked = UsbDrives.drivesFrom(listing([disk("s4", [part("/dev/s4a", null, 3e10, "", "crypto_LUKS")])]))[0]
        root._check(offers(back[0], true, true) === "open" && offers(back[0], true, false) === ""
                && offers(second[0], true, true) === "open,eject" && offers(second[0], true, false) === "open"
                && offers(locked, true, true) === "",
            "a USB drive offers Eject once mounted, and Open where something can mount it")
        const offer = SystemAlerts.offerCommand(SystemAlerts.alertCommand("-x connected", "b", "normal", "i", 0, "", "t"),
            [["open", "Open"], ["eject", "Eject"]], 5000)
        root._check(offer.slice(0, 4).join(" ") === "notify-send --action=default=Open --action=open=Open --action=eject=Eject"
                && offer.indexOf("--") === offer.length - 3 && offer.indexOf("--expire-time=0") > 0
                && SystemAlerts.timeoutOf({ appName: "Silere Shell", expireTimeout: 0, hints: { "x-silere-timeout": 5000 } }) === 5000
                && SystemAlerts.timeoutOf({ appName: "Other", expireTimeout: 0, hints: { "x-silere-timeout": 5000 } }) === 0,
            "a card with buttons takes its first one for a click on the card, and listens for as long as the card is up")

        const sink = name => ({ name: name })
        const usb = sink("alsa_output.usb-Probe-00.analog-stereo")
        const sinks = [sink("alsa_output.pci-0000.hdmi-stereo"), sink("probe-combined"), usb, sink("bluez_output.AA_BB.1")]
        root._check(Audio.newOutputs(null, sinks, null).length === 0
                && Audio.newOutputs(["a"], sinks, usb).map(n => n.name).join() === "bluez_output.AA_BB.1"
                && Audio.newOutputs(["bluez_output.AA_BB.1"], sinks, null)[0] === usb,
            "headphones that come while another output is in use are named, not HDMI, a virtual output or one in use")
    }

    function _checksPowerModeAndPresentation(): void {
        root._checkPowerProfileReconnect()
        root._checkOwnNews()
        root._check(PowerProfiles.profileName(0) === "power-saver"
                && PowerProfiles.profileName(1) === "balanced"
                && PowerProfiles.profileName(2) === "performance"
                && PowerProfiles.profileName(99) === "",
            "power mode maps the native profile enum without parsing command output")
        root._check(JSON.stringify(PowerProfiles.cycleOrder(true, true))
                === JSON.stringify(["balanced", "performance", "power-saver"]),
            "power mode keeps the full native profile cycle when performance is available")
        root._check(JSON.stringify(PowerProfiles.cycleOrder(true, false))
                === JSON.stringify(["balanced", "power-saver"]),
            "power mode omits performance when the native service says it is unavailable")
        root._check(PowerProfiles.cycleOrder(false, true).length === 0,
            "power mode exposes no cycle before its service is available")
        root._check(PowerProfiles.labelFor("power-saver") === "Power Saver"
                && PowerProfiles.labelFor("nonsense") === ""
                && PowerProfiles.glyphFor("performance")
                    !== PowerProfiles.glyphFor("balanced"),
            "every power profile names and marks itself the same way in list and row")
        root._check(PowerProfiles.outsideChoice("balanced", "performance", false, false)
                && !PowerProfiles.outsideChoice("", "performance", false, false)
                && !PowerProfiles.outsideChoice("balanced", "", false, false)
                && !PowerProfiles.outsideChoice("balanced", "balanced", false, false),
            "only a change between two live modes counts as a choice made outside the menu")
        root._check(!PowerProfiles.outsideChoice("balanced", "performance", true, false)
                && !PowerProfiles.outsideChoice("balanced", "performance", false, true),
            "Silere's own write and a settling source are no outside choice")
        const fullOrder = PowerProfiles.cycleOrder(true, true)
        root._check(PowerProfiles.nextProfile("balanced", fullOrder) === "performance"
                && PowerProfiles.nextProfile("power-saver", fullOrder) === "balanced",
            "cycling a power mode names the profile it moves to, wrapping at the end")
        root._check(PowerProfiles.nextProfile("performance",
                    PowerProfiles.cycleOrder(true, false)) === ""
                && PowerProfiles.nextProfile("balanced", []) === "",
            "a power mode outside the offered cycle names no successor")
        root._check(JSON.stringify(PowerProfiles.commandFor("balanced", true, true))
                === JSON.stringify(["powerprofilesctl", "set", "balanced"]),
            "power mode prefers its dedicated CLI when both write tools are present")
        root._check(JSON.stringify(PowerProfiles.commandFor("power-saver", false, true))
                === JSON.stringify(["busctl", "--system", "--timeout=5", "set-property",
                    "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles",
                    "net.hadess.PowerProfiles", "ActiveProfile", "s", "power-saver"])
                && PowerProfiles.commandFor("balanced", false, false).length === 0,
            "the power-mode fallback bounds its system-bus write and preserves the profile argument")
        const profileToolsWas = SystemTools._tools
        const profileErrorWas = PowerProfiles.lastError
        SystemTools._tools = { busctl: true, "@powerprofiles": true }
        root._check(PowerProfiles.available, "a daemon and busctl support power changes without the dedicated CLI")
        const rememberProfileWas = ShellSettings.powerProfileRemember
        ShellSettings.powerProfileRemember = true
        PowerProfiles._sourceSettleTimer.stop()
        PowerProfiles._setter.exec(["sleep", "2"])
        root._check(PowerProfiles._setter.running,
            "the power-mode timing probe starts its private writer without changing a hardware profile")
        PowerProfiles._sourceSettleTimer.triggered()
        root._check(PowerProfiles._sourceSettleTimer.running,
            "a charger change during a busy power-mode write stays queued for restoration")
        PowerProfiles._sourceSettleTimer.stop()
        ShellSettings.powerProfileRemember = false
        PowerProfiles._sourceSettleTimer.triggered()
        root._check(!PowerProfiles._sourceSettleTimer.running,
            "disabling remembered power modes cancels a delayed charger restore")
        PowerProfiles._setter.running = false
        ShellSettings.powerProfileRemember = rememberProfileWas
        PowerProfiles._acceptSetResult(1, false, "details\nPermission denied\n")
        root._check(PowerProfiles.lastError === "Permission denied",
            "a failed power-mode fallback exposes the command's useful error")
        PowerProfiles._acceptSetResult(0, true, "")
        root._check(PowerProfiles.lastError === "Power mode change timed out",
            "a timed-out power change cannot be accepted as successful")
        PowerProfiles._acceptSetResult(1, false, "")
        root._check(PowerProfiles.lastError === "Could not change the power mode",
            "a power-mode failure without stderr still has an explanation")
        PowerProfiles._acceptSetResult(0, false, "old error")
        root._check(PowerProfiles.lastError === "", "a successful power change clears its previous error")
        PowerProfiles._acceptSetResult(0, true, "")
        PowerProfiles.profileChanged()
        root._check(PowerProfiles.lastError === "",
            "a power mode that moves after a timed-out change, or by the mode key, clears the failure")
        const preferenceKey = Battery.onBattery ? "powerProfileBattery" : "powerProfileAc"
        const preferenceWas = ShellSettings[preferenceKey]
        const outsideChoice = { name: "performance", onBattery: Battery.onBattery }
        const request = { key: preferenceKey, name: "power-saver", previousOutsideChoice: outsideChoice }

        ShellSettings.powerProfileRemember = true
        PowerProfiles._outsidePending = outsideChoice
        PowerProfiles._pendingPreference = request
        PowerProfiles._acceptSetResult(0, false, "")
        PowerProfiles._outsideHoldTimer.triggered()
        root._check(ShellSettings[preferenceKey] === "power-saver",
            "a successful power mode selection supersedes an earlier outside choice still settling")

        PowerProfiles._outsidePending = outsideChoice
        PowerProfiles._pendingPreference = request
        PowerProfiles._acceptSetResult(1, false, "Permission denied")
        PowerProfiles._outsideHoldTimer.triggered()
        root._check(ShellSettings[preferenceKey] === "performance",
            "a failed power mode selection leaves the earlier outside choice eligible to save")

        PowerProfiles._outsidePending = { name: "balanced", onBattery: Battery.onBattery }
        PowerProfiles._pendingPreference = request
        PowerProfiles._acceptSetResult(0, false, "")
        PowerProfiles._outsideHoldTimer.triggered()
        root._check(ShellSettings[preferenceKey] === "balanced",
            "an outside power mode choice made after a pending selection stays eligible to save")

        ShellSettings.powerProfileRemember = false
        PowerProfiles._outsidePending = outsideChoice
        PowerProfiles._outsideHoldTimer.triggered()
        root._check(ShellSettings[preferenceKey] === "balanced",
            "a queued outside power mode choice does not save after remembering is disabled")
        ShellSettings[preferenceKey] = preferenceWas
        ShellSettings.powerProfileRemember = rememberProfileWas
        SystemTools._tools = { "@powerprofiles": true }
        root._check(!PowerProfiles.available, "a detected daemon without a write tool does not advertise a usable control")
        SystemTools._tools = { busctl: true, powerprofilesctl: true }
        root._check(!PowerProfiles.available, "a power CLI beside a daemon that does not answer offers no control")
        PowerProfiles._acceptSetResult(1, false, "late failure")
        root._check(PowerProfiles.lastError === "", "a retired power service ignores a late command result")
        SystemTools._tools = profileToolsWas
        PowerProfiles.lastError = profileErrorWas

        // _onLine is replayed above; these reach the transforms behind it directly, where
        // the rebuild-don't-mutate contract and the empty cases are visible
        const windowedLayout = { tile_size: [616, 768], window_size: [616, 768] }
        const initialTiles = NiriEvents.windowTileSizes({}, [[41, windowedLayout]])
        const expandedTiles = NiriEvents.windowTileSizes(initialTiles, [
            [41, { tile_size: [1279.6, 800], window_size: [1024, 768] }]
        ])
        root._check(!NiriEvents.fullscreenTile(initialTiles[41], 1280, 800)
                && NiriEvents.fullscreenTile(expandedTiles[41], 1280, 800)
                && NiriEvents.fullscreenTile(undefined, 1280, 800)
                && NiriEvents.fullscreenTile(expandedTiles[41], 0, 0),
            "niri fullscreen uses logical tile coverage, allowing rounding and falling back when layout is unknown")
        root._check(NiriEvents.windowTileSizes(initialTiles, [[41, windowedLayout]]) === initialTiles
                && NiriEvents.windowTileSizes(expandedTiles, [[41, null]])[41] === undefined,
            "niri keeps unchanged tile snapshots stable and drops closed windows")

        // the standard-protocol backend: each output counts its own workspaces in the compositor's order, and one
        // no output claims (a compositor that groups none) shows on every bar
        const waylandWs = WaylandWorkspaces.numbered([
            { ref: 1, name: "web", order: 2, active: false, urgent: true, outputs: ["DP-1"] },
            { ref: 2, name: "code", order: 1, active: true, urgent: false, outputs: ["DP-1"] },
            { ref: 3, name: "chat", order: 1, active: true, urgent: false, outputs: ["HDMI-A-1"] },
            { ref: 4, name: "any", order: 3, active: false, urgent: false, outputs: [] }
        ], ["DP-1", "HDMI-A-1"])
        root._check(waylandWs.map(w => w.output + ":" + w.wsId + ":" + w.name).join(" ")
                === "DP-1:1:code HDMI-A-1:1:chat DP-1:2:web DP-1:3:any HDMI-A-1:2:any"
                && waylandWs.every(w => !w.occupied && w.label === "") && waylandWs[2].urgent && waylandWs[2].ref === 1,
            "the wayland backend numbers each output's workspaces in order and shows an unclaimed one on every output")
        // Sway's 1 and 3, with 2 gone: two slots, each showing the compositor's own number
        const swayWs = WaylandWorkspaces.numbered([
            { ref: 1, name: "1", order: 1, active: false, urgent: false, outputs: ["DP-1"] },
            { ref: 2, name: "3", order: 3, active: true, urgent: false, outputs: ["DP-1"] },
            { ref: 3, name: "10: web", order: 10, active: false, urgent: false, outputs: ["DP-1"] },
            { ref: 4, name: "2026", order: 2026, active: false, urgent: false, outputs: ["DP-1"] }
        ], ["DP-1"])
        root._check(swayWs.map(w => w.wsId + "=" + w.label).join(" ") === "1=1 2=3 3=10 4=",
            "a workspace whose name starts with a number keeps that number on its slot")
        root._check(["mail", "3", "10: web", "1", "chat"].map((name, i) => ({ name: name, at: WaylandWorkspaces.place(name, i) }))
                .sort((a, b) => a.at - b.at).map(w => w.name).join() === "1,3,10: web,mail,chat",
            "without coordinates workspaces go by their leading number as Sway sorts them, then as they were made")

        const wsRows = [
            { id: 1, output: "DP-1", is_active: true,  is_focused: true },
            { id: 2, output: "DP-1", is_active: false, is_focused: false },
            { id: 3, output: "HDMI-A-1", is_active: true, is_focused: false }
        ]
        const wsActivated = NiriEvents.workspacesWithActivated(wsRows, 2, true)
        const focusMoved = NiriEvents.workspacesWithActivated(wsRows, 3, true)
        root._check(wsActivated.shown && !focusMoved.shown && focusMoved.workspaces[2].is_focused
                && NiriEvents.focusedWorkspaceChangeOutput(wsRows, focusMoved.workspaces) === null,
            "focus reaching another monitor is no workspace switch there, so a popup open on it stays")
        const wsChurn = wsRows.map(w => Object.assign({}, w, { name: "renamed" }))
        root._check(NiriEvents.focusedWorkspaceChangeOutput(wsRows, wsChurn) === null
                && NiriEvents.focusedWorkspaceChangeOutput(wsRows,
                    wsActivated.workspaces) === "DP-1",
            "niri workspace-list churn emits activation only when focused workspace changes")
        root._check(wsActivated.output === "DP-1"
                && !wsActivated.workspaces[0].is_active
                && wsActivated.workspaces[1].is_active
                && wsActivated.workspaces[2].is_active,
            "activating a niri workspace deactivates only its own output")
        root._check(!wsActivated.workspaces[0].is_focused
                && wsActivated.workspaces[1].is_focused
                && !wsActivated.workspaces[2].is_focused,
            "a focused niri workspace activation moves focus across every output")
        root._check(wsRows[0].is_active === true && wsRows[1].is_active === false,
            "a niri workspace transform leaves the list it was given untouched")
        root._check(NiriEvents.workspacesWithActivated(wsRows, 99, false).output === "",
            "activating a niri workspace that is gone names no output")
        root._check(NiriEvents.workspacesWithActivated(wsRows, 99, true).workspaces === wsRows,
            "a stale focused activation preserves the current workspace focus and model")
        root._check(NiriEvents.workspacesWithActivated(wsRows, 1, true).workspaces === wsRows,
            "a duplicate workspace activation leaves the model unchanged")
        root._check(NiriEvents.workspacesWithActivated(wsRows, 2, false).workspaces[2] === wsRows[2],
            "activating one output preserves the other output's workspace objects")

        const wsUrgent = NiriEvents.workspacesWithUrgency(wsRows, 2, true)
        root._check(wsUrgent[1].is_urgent === true && wsUrgent[0].is_urgent === undefined
                && wsRows[1].is_urgent === undefined,
            "niri urgency marks one workspace without rewriting the others")
        root._check(NiriEvents.workspacesWithUrgency(wsUrgent, 2, true) === wsUrgent
                && NiriEvents.workspacesWithUrgency(wsRows, 99, true) === wsRows
                && NiriEvents.workspacesWithUrgency(wsRows, 2, false) === wsRows,
            "duplicate, absent and already-clear urgency events leave the model unchanged")

        const winRows = [
            { id: 10, title: "one", is_focused: true },
            { id: 11, title: "two", is_focused: false }
        ]
        const winOpened = NiriEvents.windowsWithUpsert(winRows, { id: 12, title: "new", is_focused: true })
        root._check(winOpened.length === 3 && winOpened[2].id === 12
                && !winOpened[0].is_focused && !winOpened[1].is_focused,
            "a focused niri window arriving unfocuses every window already open")
        root._check(winOpened[1] === winRows[1] && winRows[0].is_focused,
            "opening a focused window preserves unfocused objects and the previous snapshot")
        const winReplaced = NiriEvents.windowsWithUpsert(winRows, { id: 11, title: "again", is_focused: false })
        root._check(winReplaced.length === 2 && winReplaced[1].title === "again"
                && winReplaced[0].is_focused === true,
            "a niri window that is already open is replaced in place, focus untouched")

        root._check(NiriEvents.windowsWithout(winRows, 10).length === 1
                && NiriEvents.windowsWithout(winRows, 10)[0].id === 11
                && winRows.length === 2,
            "closing a niri window drops only that row")
        const winFocused = NiriEvents.windowsWithFocus(winRows, 11)
        root._check(!winFocused[0].is_focused && winFocused[1].is_focused,
            "a niri focus change leaves exactly one window focused")
        root._check(NiriEvents.windowsWithFocus(winFocused, 11) === winFocused
                && NiriEvents.windowsWithout(winRows, 99) === winRows,
            "duplicate focus and late close events leave the window model unchanged")
        const noFocusedWindows = NiriEvents.windowsWithFocus(winFocused, null)
        root._check(!noFocusedWindows[0].is_focused && !noFocusedWindows[1].is_focused
                && NiriEvents.windowsWithFocus(noFocusedWindows, null) === noFocusedWindows,
            "clearing window focus updates it once and then leaves the model unchanged")
        const winStamped = NiriEvents.windowsWithFocusStamp(winRows, 11, { secs: 7, nanos: 3 })
        root._check(winStamped[1].focus_timestamp.secs === 7
                && winStamped[0].focus_timestamp === undefined,
            "a niri focus timestamp lands on the window it names")
        root._check(NiriEvents.windowsWithFocusStamp(winStamped, 11, { secs: 7, nanos: 3 }) === winStamped
                && NiriEvents.windowsWithFocusStamp(winRows, 99, { secs: 7, nanos: 3 }) === winRows,
            "duplicate timestamps and timestamps for closed windows leave the model unchanged")
        const stampCleared = NiriEvents.windowsWithFocusStamp(winStamped, 11, null)
        root._check(stampCleared[1].focus_timestamp === null
                && winStamped[1].focus_timestamp.secs === 7,
            "clearing a timestamp leaves the previous snapshot untouched")
        root._check(NiriEvents.indexOfWindow(winRows, 11) === 1
                && NiriEvents.indexOfWindow(winRows, 99) === -1
                && NiriEvents.indexOfWindow([null, { id: 5 }], 5) === 1,
            "a niri window lookup skips holes and reports a miss")

        for (const count of [0, 1, 5, 50]) {
            const slots = []
            for (let i = 0; i < count; i++)
                slots.push(i % 7 === 3 ? null : { shouldLoad: i % 3 !== 1, height: 40 + i * 0.5 })
            for (const newestFirst of [false, true]) {
                let reads = 0
                const stack = { count: count, itemAt: index => { reads++; return slots[index] } }
                const measured = StackLayout.measure(stack, newestFirst)
                let positionsMatch = true
                for (let i = 0; i < count; i++) {
                    let expected = 0
                    for (let j = 0; j < count; j++)
                        if ((newestFirst ? j > i : j < i) && slots[j] && slots[j].shouldLoad)
                            expected += slots[j].height
                    if (measured.tops[i] !== expected) positionsMatch = false
                }
                const expectedHeight = slots.reduce((sum, slot) =>
                    sum + (slot && slot.shouldLoad ? slot.height : 0), 0)
                root._check(positionsMatch && measured.height === expectedHeight && reads === count,
                    "notification layout reads " + count + " slots once with newest-first=" + newestFirst)
            }
        }
        // the oldest of four with three shown: only a reply in progress, or the other holds, keeps it
        root._check(!StackLayout.slotLoads(0, 4, 3, false, false, false, false)
                && StackLayout.slotLoads(0, 4, 3, false, false, false, true)
                && StackLayout.slotLoads(3, 4, 3, false, false, false, false)
                && StackLayout.slotLoads(0, 4, 3, false, false, true, false),
            "a card with a reply in progress stays when newer notifications push it past the visible ones, and leaves with the rest once the reply ends")
        // a removed slot (index -1) keeps a card it has, lets a fold run out, and never builds a card for a closed notification
        root._check(!StackLayout.slotInLimit(-1, 3, 3, false, false, false, false, false)
                && StackLayout.slotInLimit(-1, 3, 3, false, false, false, false, true)
                && !StackLayout.slotInLimit(0, 4, 3, false, false, false, false, true)
                && StackLayout.slotInLimit(3, 4, 3, false, false, false, false, false),
            "a notification closed while hidden behind the more chip gets no card on its way out")
        root._check(!StackLayout.slotInLimit(3, 4, 3, false, false, false, false, false, true)
                && !StackLayout.slotInLimit(3, 4, 0, true, false, false, false, false, true)
                && StackLayout.slotInLimit(0, 4, 3, false, true, false, false, false, true)
                && StackLayout.slotInLimit(0, 4, 3, false, false, true, false, false, true)
                && StackLayout.slotInLimit(0, 4, 3, false, false, false, true, false, true),
            "with no room beside an open card only critical cards, one leaving and one being answered stay in the stack")
        root._checkRoomBesideCard()
        root._checkPanelLayouts()
        const firstSlot = notificationSlotFactory.createObject(root, { height: 80 })
        const secondSlot = notificationSlotFactory.createObject(root, { height: 120 })
        stackLayoutProbe.slots = [firstSlot, secondSlot]
        root._check(stackLayoutProbe.layout.tops[0] === 120 && stackLayoutProbe.layout.height === 200,
            "the shared popup layout places newest notifications first")
        secondSlot.height = 144.5
        root._check(stackLayoutProbe.layout.tops[0] === 144.5 && stackLayoutProbe.layout.height === 224.5,
            "animated card heights invalidate the shared popup layout")
        secondSlot.shouldLoad = false
        root._check(stackLayoutProbe.layout.tops[0] === 0 && stackLayoutProbe.layout.height === 80,
            "folding a card removes its height from the shared popup layout")
        secondSlot.shouldLoad = true
        stackLayoutProbe.newestFirst = false
        root._check(stackLayoutProbe.layout.tops[1] === 80 && stackLayoutProbe.layout.height === 224.5,
            "a bottom bar reverses popup order without changing the total height")
        stackLayoutProbe.slots = []
        firstSlot.destroy()
        secondSlot.destroy()
        // a lone card starts 8 px under the bar: the window's 2 and the column's 6
        const chipStep = Metrics.rowHeightFor(32) + StackLayout.columnSpacing
        root._check((Metrics.popupClearanceOn(null, 2) + 6 + chipStep) % 4 === 0 && chipStep % 4 === 0,
            "notification cards under the clear chip, and the more chip under them, keep the 4px grid a lone card has")

        // qt reads the 12-hour clock off the whole format string: an hour formatted on its
        // own still comes back 0-23 and lands beside a PM that contradicts it
        const clock12Was = ShellSettings.clock12h
        const oneAm    = new Date(2026, 0, 2, 1, 45)
        const onePm    = new Date(2026, 0, 2, 13, 45)
        const noon     = new Date(2026, 0, 2, 12, 5)
        const midnight = new Date(2026, 0, 2, 0, 5)
        ShellSettings.clock12h = false
        root._check(DateTime.clockText(onePm) === Qt.formatDateTime(onePm, "HH:mm")
                && DateTime.clockSuffix(onePm).length === 0,
            "the 24-hour clock reads straight through with no suffix")
        ShellSettings.clock12h = true
        root._check(DateTime.clockHour(onePm) === DateTime.clockHour(oneAm)
                && DateTime.clockHour(onePm) !== Qt.formatDateTime(onePm, "HH"),
            "the 12-hour clock counts the afternoon from one, not thirteen")
        root._check(DateTime.clockHour(midnight) === DateTime.clockHour(noon)
                && DateTime.clockSuffix(midnight) !== DateTime.clockSuffix(noon),
            "midnight and noon share an hour and split on the suffix")
        root._check(DateTime.clockText(onePm).indexOf(DateTime.clockSuffix(onePm)) > 0,
            "the composed clock text carries the suffix")
        root._check(DateTime.clockNeeded(true, false, false, false, false)
                && !DateTime.clockNeeded(true, true, false, false, false)
                && DateTime.clockNeeded(true, true, true, false, false)
                && DateTime.clockNeeded(false, true, false, false, true),
            "the clock sleeps behind overview unless a background consumer needs it")
        ShellSettings.clock12h = clock12Was

        const trayRowA = { flyoutOpen: true }
        const trayRowB = { flyoutOpen: false }
        root._check(TrayMenuState.siblingFlyoutOpen([trayRowA, trayRowB, null], trayRowB)
                && !TrayMenuState.siblingFlyoutOpen([trayRowA, trayRowB], trayRowA)
                && !TrayMenuState.siblingFlyoutOpen([], trayRowB),
            "a tray submenu waits for a pause only while a sibling's submenu is open")
        const stopA = { keyboardStop: true }
        const stopB = { keyboardStop: true }
        const skipped = { keyboardStop: false }
        const stops = [skipped, stopA, {}, skipped, stopB, null]
        root._check(TrayMenuState.stepStop(stops, null, 1) === stopA && TrayMenuState.stepStop(stops, null, -1) === stopB
                && TrayMenuState.stepStop(stops, stopA, 1) === stopB && TrayMenuState.stepStop(stops, stopB, 1) === stopA
                && TrayMenuState.stepStop(stops, stopA, -1) === stopB && TrayMenuState.stepStop(stops, skipped, 1) === stopA
                && TrayMenuState.stepStop([skipped], null, 1) === null && TrayMenuState.stepStop(null, null, 1) === null,
            "arrow keys in a tray menu wrap over its usable entries and skip the rest")
        const outerFlyout = { opened: true, parentFlyout: null }
        const innerFlyout = { opened: true, parentFlyout: outerFlyout }
        const otherFlyout = { opened: true, parentFlyout: null }
        const flyoutRow = { parent: { parent: innerFlyout } }
        root._check(TrayMenuState.flyoutOf(flyoutRow) === innerFlyout && TrayMenuState.flyoutOf({ parent: {} }) === null
                && TrayMenuState.flyoutOf(null) === null
                && TrayMenuState.branchHolds(outerFlyout, innerFlyout) && TrayMenuState.branchHolds(innerFlyout, innerFlyout)
                && !TrayMenuState.branchHolds(innerFlyout, outerFlyout) && !TrayMenuState.branchHolds(otherFlyout, innerFlyout)
                && !TrayMenuState.branchHolds(outerFlyout, null) && !TrayMenuState.branchHolds(null, innerFlyout),
            "a tray submenu holding the keyboard focus, or opening one that does, stays open")
        const rule = { isSeparator: true }
        const item = { isSeparator: false }
        const rows = [rule, item, rule, rule, item, rule, rule]
        root._check(rows.map((row, i) => row.isSeparator ? (TrayMenuState.strayRule(rows, i) ? "x" : "-") : "a")
                .join("") === "xa-xaxx"
                && TrayMenuState.strayRule([rule, rule], 1) && TrayMenuState.strayRule([item, rule], 1),
            "a tray menu draws one rule between entries and none leading, trailing or doubled")
        const plainEntry = { isSeparator: false, buttonType: 0, icon: "" }
        const iconEntry = { isSeparator: false, buttonType: 0, icon: "image://qsimage/3/0" }
        const checkEntry = { isSeparator: false, buttonType: 1, icon: "" }
        const iconRule = { isSeparator: true, buttonType: 0, icon: "image://qsimage/4/0" }
        root._check(TrayMenuState.menuHasLead([plainEntry, iconEntry]) && TrayMenuState.menuHasLead([checkEntry, plainEntry])
                && !TrayMenuState.menuHasLead([plainEntry, iconRule, plainEntry])
                && !TrayMenuState.menuHasLead([plainEntry, { isSeparator: false, buttonType: 0, icon: "image://evil/x" }])
                && !TrayMenuState.menuHasLead([]) && !TrayMenuState.menuHasLead(null),
            "one icon or check mark gives a whole tray menu one label column, and a refused icon gives none")
        root._check(TrayMenuState.fitWidth([{ naturalWidth: 100 }, {}], 220, 332) === 220
                && TrayMenuState.fitWidth([{ naturalWidth: 231 }, { naturalWidth: 90 }], 220, 332) === 232
                && TrayMenuState.fitWidth([{ naturalWidth: 900 }], 220, 332) === 332
                && TrayMenuState.fitWidth([], 220, 332) === 220,
            "a tray menu widens to its longest row on the 4px grid, between its base and its cap")
        const dndAt = new Date(2026, 9, 11, 14, 31, 20).getTime()
        root._check(Notifications.dndEndFor(dndAt, 60) === new Date(2026, 9, 11, 15, 32).getTime()
                && Notifications.dndEndAtHour(dndAt, 8) === new Date(2026, 9, 12, 8, 0).getTime()
                && Notifications.dndEndAtHour(new Date(2026, 9, 11, 2, 0).getTime(), 8)
                    === new Date(2026, 9, 11, 8, 0).getTime(),
            "timed Do Not Disturb ends on a whole minute, or at the next morning hour still ahead")
        // where clocks spring forward on 29 March 2026 (Europe/Riga skips 03:00), the afternoon's "until 03:00" is the next
        // night's; anywhere without that change it is the same date, so the check holds in every zone
        root._check(Notifications.dndEndAtHour(new Date(2026, 2, 29, 15, 0).getTime(), 3) === new Date(2026, 2, 30, 3, 0).getTime()
                && Notifications.dndEndAtHour(new Date(2026, 11, 31, 23, 30).getTime(), 3) === new Date(2027, 0, 1, 3, 0).getTime()
                && Notifications.dndEndAtHour(new Date(2026, 9, 11, 8, 0).getTime(), 8) === new Date(2026, 9, 12, 8, 0).getTime(),
            "Do Not Disturb until an hour ends at that hour the next night across a clock change, a year's end and the hour itself (got "
                + new Date(Notifications.dndEndAtHour(new Date(2026, 2, 29, 15, 0).getTime(), 3)) + ")")
        const dndWas = ShellSettings.dnd
        const dndUntilWas = ShellSettings.dndUntil
        Notifications.setDnd(true, Date.now() + 3600000)
        const timedShown = Notifications.dndUntil > 0 && Notifications.dndUntilText.indexOf("Until ") === 0
        ShellSettings.dnd = false
        const clearedByOff = ShellSettings.dndUntil === 0
        Notifications.setDnd(true, Date.now() - 1000)
        Notifications._expireDnd()
        const expired = !ShellSettings.dnd && ShellSettings.dndUntil === 0
        Notifications.toggleDnd()
        const manualOpenEnded = ShellSettings.dnd && Notifications.dndUntil === 0
        root._check(timedShown && clearedByOff && expired && manualOpenEnded,
            "Do Not Disturb for a while shows its end, expires, and leaves no stale end behind")
        ShellSettings.dnd = dndWas
        ShellSettings.dndUntil = dndUntilWas

        const awakeWas = Idle.keepAwake
        const awakeUntilWas = Idle.keepAwakeUntil
        Idle.keepAwakeFor(dndAt, 60)
        const awakeTimed = Idle.keepAwake && Idle.keepAwakeUntil === new Date(2026, 9, 11, 15, 32).getTime()
            && Idle.keepAwakeUntilText.indexOf("Until ") === 0
        Idle.keepAwake = false
        const awakeClearedByOff = Idle.keepAwakeUntil === 0
        Idle.setKeepAwake(true, Date.now() - 1000)
        Idle._expireAwake()
        const awakeExpired = !Idle.keepAwake && Idle.keepAwakeUntil === 0
        Idle.toggleKeepAwake()
        const awakeOpenEnded = Idle.keepAwake && Idle.keepAwakeUntil === 0
        root._check(awakeTimed && awakeClearedByOff && awakeExpired && awakeOpenEnded,
            "Keep Awake for a while ends on a whole minute, expires, and leaves no stale end behind")
        const awakeStart = Date.now()
        const halfHour = QuickActionsState.setState("keepAwake", "30m")
        const halfHourEnd = Idle.keepAwakeUntil
        root._check(halfHour === "on" && Idle.keepAwake
                && halfHourEnd >= awakeStart + 1800000 && halfHourEnd % 60000 === 0,
            "setting Keep Awake to 30m arms its normal timed inhibitor")
        const twoHours = QuickActionsState.setState("keepAwake", " 2H ")
        const twoHourEnd = Idle.keepAwakeUntil
        root._check(twoHours === "on" && twoHourEnd >= awakeStart + 7200000
                && twoHourEnd % 60000 === 0,
            "a new Keep Awake duration replaces an earlier deadline while it is active")
        const invalidDurations = ["0m", "-2h", "1.5h", "2147483648m", "99999999999999h", "30"]
        root._check(invalidDurations.every(value => QuickActionsState.setState("keepAwake", value).startsWith("error:"))
                && Idle.keepAwakeUntil === twoHourEnd,
            "invalid Keep Awake durations leave the active deadline in place")
        root._check(QuickActionsState.setState("keepAwake", "on") === "on"
                && Idle.keepAwake && Idle.keepAwakeUntil === 0,
            "setting Keep Awake on replaces a timed hold with an open-ended hold")
        QuickActionsState.setState("keepAwake", "30m")
        root._check(QuickActionsState.stateOf("keepAwake") === "on"
                && QuickActionsState.setState("keepAwake", "off") === "off"
                && Idle.keepAwakeUntil === 0,
            "a timed Keep Awake setting reads as on and can be cleared with off")
        Idle.setKeepAwake(awakeWas, awakeUntilWas)

        const previewWas = { strip: WorkspacePreview.stripAt, cell: WorkspacePreview.cellAt }
        WorkspacePreview.stripAt = 600
        WorkspacePreview.cellAt = 590
        const previewHeld = WorkspacePreview.startFor(400, 2000, 8)
        WorkspacePreview.cellAt = 620
        const previewSame = WorkspacePreview.startFor(400, 2000, 8)
        WorkspacePreview.cellAt = 900
        const previewPulled = WorkspacePreview.startFor(400, 2000, 8)
        WorkspacePreview.stripAt = 100
        WorkspacePreview.cellAt = 100
        const previewEdge = WorkspacePreview.startFor(400, 2000, 200)
        root._check(previewHeld === 400 && previewSame === 400 && previewPulled === 540 && previewEdge === 200,
            "the workspace preview holds still along the strip, follows a far cell, and stops at the bar's end")
        WorkspacePreview.stripAt = previewWas.strip
        WorkspacePreview.cellAt = previewWas.cell
        const previewName = id => id === "kitty" ? "kitty" : "Files"
        root._check(WorkspacePreview.captionOf([{ appId: "kitty", title: "notes" }, { appId: "kitty", title: "logs" }], previewName) === "logs · notes"
                && WorkspacePreview.captionOf([{ appId: "kitty", title: "notes" }, { appId: "files", title: "Home" }], previewName) === "Files · kitty"
                && WorkspacePreview.captionOf([{ appId: "kitty", title: "" }], previewName) === "kitty",
            "the workspace preview names its apps, or the windows when there is only one app")
        root._check(["3", "", "chat", "10: web"].map(name => WorkspacePreview.nameOf({ name: name })).join() === ",,chat,10: web"
                && WorkspacePreview.nameOf(undefined) === "",
            "the workspace preview says a workspace's name only where it is more than the number")

        // measured on hyprland 0.56: grim is one 250 ms burst, a recording a start per frame stopped 500 ms later
        const castIdle = { casts: 0, since: 0, last: 0, sharing: false }
        let shot = Compositor.castStep(castIdle, "start", 1000)
        shot = Compositor.castStep(shot, "stop", 1250)
        const shotHeld = Compositor.castStep(shot, "tick", 1750)
        shot = Compositor.castStep(shotHeld, "tick", 2500)
        shot = Compositor.castStep(shot, "tick", 4000)
        root._check(!shotHeld.sharing && shotHeld.since === 1000 && !shot.sharing && shot.since === 0,
            "a screenshot's single capture burst never reads as sharing the screen")
        // the ticks run every 500 ms, so a shot can land before the last one is forgotten
        let shots = castIdle
        for (let at = 1000; at <= 5000; at += 700) {
            shots = Compositor.castStep(shots, "start", at)
            shots = Compositor.castStep(shots, "stop", at + 30)
            if (shots.sharing) break
        }
        root._check(!shots.sharing,
            "screenshots taken a moment apart never add up to sharing the screen")
        let cast = castIdle
        let castAt = 16
        for (; castAt <= 1600; castAt += 16) {
            cast = Compositor.castStep(cast, "start", castAt)
            if (castAt > 500) cast = Compositor.castStep(cast, "stop", castAt)
        }
        const castArmed = cast.sharing
        while (cast.casts > 0) cast = Compositor.castStep(cast, "stop", castAt += 16)
        const castDrained = cast.casts === 0 && cast.sharing
        const castHeld = Compositor.castStep(cast, "tick", 3000).sharing
        cast = Compositor.castStep(cast, "tick", 4200)
        const castReleased = !cast.sharing && cast.since === 0
        const stray = Compositor.castStep(castIdle, "stop", 10)
        root._check(castArmed && castDrained && castHeld && castReleased
                && stray.casts === 0 && !stray.sharing,
            "a recording reads as sharing once it outlasts a screenshot and ends once its frames stop")
        const shareWas = Compositor.screenSharing
        const shareSilenceWas = ShellSettings.notifScreenShareSilence
        Compositor.screenSharing = true
        ShellSettings.notifScreenShareSilence = true
        const shareSilenced = Notifications.screenShareSilenced && Notifications.silencingActive
        ShellSettings.notifScreenShareSilence = false
        const shareOptedOut = !Notifications.screenShareSilenced
        root._check(shareSilenced && shareOptedOut,
            "sharing the screen silences popups unless that is switched off")
        ShellSettings.notifScreenShareSilence = true
        Compositor.screenSharing = false
        const fileWas = Capture._file
        Capture._file = "/tmp/clip.mp4"
        const recordSilenced = Notifications.screenShareSilenced
        Capture._file = fileWas
        root._check(recordSilenced && !Notifications.screenShareSilenced,
            "a recording Silere makes holds popups back where the compositor says nothing of it")
        ShellSettings.notifScreenShareSilence = shareSilenceWas
        Compositor.screenSharing = shareWas

        root._check(!Notifications.allowsPopup(true, false, false, true, true)
                && !Notifications.allowsPopup(false, false, false, true, true)
                && Notifications.allowsPopup(true, true, true, false, true)
                && !Notifications.allowsPopup(true, true, false, false, false),
            "presentation privacy suppresses every app urgency independently of quiet-hours bypass")
        Notifications.presentationMode = true
        root._check(Notifications.screenShareSilenced && Notifications.activeCount === 0,
            "manual presentation mode hides and retires existing popup state on either compositor")
        Notifications.presentationMode = false
        root._check(Notifications.activeCount === 0,
            "ending presentation mode does not replay retired notification cards")
    }

    function _checksNightLightAndSensors(): void {
        // the sun arc writes hours and minutes as the battery and uptime do
        root._check(NightLight._dur(65) === "1h 5m" && NightLight._dur(120) === "2h 0m"
                && NightLight._dur(45) === "45m" && NightLight._dur(-3) === "0m",
            "the sun arc writes minutes without a leading zero, as the battery and uptime do")

        // auto is a mode, not a value: it must never consume the hand-picked temperature
        const autoWas = ShellSettings.nightLightAuto
        const tempWas = ShellSettings.nightLightTemp
        ShellSettings.nightLightAuto = false
        ShellSettings.nightLightTemp = 3400
        root._check(NightLight.temperature === 3400,
            "night light follows the manual temperature with auto off")
        ShellSettings.nightLightAuto = true
        root._check(NightLight.temperature === NightLight.suggestedTemp,
            "night light follows the sun with auto on")
        root._check(NightLight.whiteUntilSunset === (NightLight.suggestedTemp >= 6500 && NightLight.isDaytime
                && NightLight._halfDay > 0 && NightLight._halfDay < 12),
            "night light following the sun says when it warms while the day keeps the screen white")
        root._check(ShellSettings.nightLightTemp === 3400,
            "night light auto does not overwrite the saved manual temperature")
        ShellSettings.nightLightAuto = false
        root._check(NightLight.temperature === 3400 && !NightLight.whiteUntilSunset,
            "night light restores the manual temperature when auto is turned off")
        ShellSettings.nightLightTemp = tempWas
        ShellSettings.nightLightAuto = autoWas
        const dusk = [6, 4, 0, -3, -6, -10].map(elev => NightLight.autoTemp(elev, 3900, 100))
        root._check(dusk[0] === 6500 && dusk[4] === 3900 && dusk[5] === 3900 && dusk[2] === 5200
                && dusk.every((t, i) => i === 0 || t <= dusk[i - 1]),
            "following the sun, dusk eases from white down to the picked temperature, not a fixed 3000 K")
        const coarse = [5, 2, -1, -5].map(elev => NightLight.autoTemp(elev, 3900, 500))
        root._check(coarse.every(t => (t - 3900) % 500 === 0) && NightLight.autoTemp(-7, 3900, 500) === 3900
                && NightLight.autoTemp(-7, 9000, 500) === 6500 && NightLight.autoTemp(-7, 200, 100) === 1000,
            "a tool that restarts per step takes 500 K steps that still land on the picked night, kept within 1000-6500 K")

        const nightOnWas = ShellSettings.nightLightOn
        const nightProviderWas = ShellSettings.nightLightProvider
        const nightToolsWas = SystemTools._tools
        const nightReadyWas = SystemTools.ready
        SystemTools._tools = { wlsunset: true, pgrep: true }
        SystemTools.ready = true
        ShellSettings.nightLightProvider = "wlsunset"
        NightLight.toggle()
        root._check(NightLight.toolAvailable && NightLight._sandboxed && !NightLight.enabled
                && ShellSettings.nightLightOn === nightOnWas
                && NightLight._runningTool === "" && !NightLight._probedOnce,
            "a test copy of the shell never adopts, starts or stops the live night light")
        const nightRestoreWas = NightLight._restoreDone
        NightLight._restoreDone = true
        ShellSettings.nightLightOn = !ShellSettings.nightLightOn
        root._check(!NightLight.enabled && NightLight._runningTool === "" && !NightLight._toggling,
            "a restore that flips night light in a test copy still leaves the live one alone")
        ShellSettings.nightLightOn = nightOnWas
        NightLight._restoreDone = nightRestoreWas
        const nightErrorWas = NightLight.lastError
        for (const result of [
            { code: 127, status: 0, timedOut: false },
            { code: 1, status: 1, timedOut: false },
            { code: 15, status: 1, timedOut: false },
            { code: 0, status: 0, timedOut: true },
            { code: 2, status: 0, timedOut: false }
        ]) {
            NightLight._runningTool = "wlsunset"
            NightLight._pendingEnable = true
            NightLight._acceptStopResult(result.code, result.status, result.timedOut)
            root._check(NightLight.lastError === "Could not stop the external night light"
                    && NightLight._runningTool === "wlsunset" && !NightLight._pendingEnable
                    && !NightLight.enabled,
                "a failed night-light stop preserves its source and cancels a queued replacement: "
                    + JSON.stringify(result))
        }
        for (const code of [0, 1]) {
            NightLight._acceptStopResult(code, 0, false)
            root._check(NightLight.lastError === "" && NightLight._runningTool === "",
                "a confirmed night-light stop or no-match clears its previous failure: " + code)
            NightLight._runningTool = "wlsunset"
        }
        NightLight._runningTool = ""
        NightLight.lastError = nightErrorWas
        ShellSettings.nightLightOn = nightOnWas
        ShellSettings.nightLightProvider = nightProviderWas
        SystemTools._tools = nightToolsWas
        SystemTools.ready = nightReadyWas

        const geoResolvedWas = NightLight._geoResolved
        const winterLon = -new Date(2026, 0, 1).getTimezoneOffset() / 4
        const summerLon = -new Date(2026, 6, 1).getTimezoneOffset() / 4
        root._check(NightLight.standardOffsetLon(2026) === Math.min(winterLon, summerLon),
            "the fallback longitude follows standard time, not summer time")
        const autoLatWas = NightLight._autoLat
        const autoLonWas = NightLight._autoLon
        root._check(NightLight._parseCoord("+3758+02343")
                && Math.abs(NightLight._autoLat - 37.9667) < 0.0001
                && Math.abs(NightLight._autoLon - 23.7167) < 0.0001,
            "night light parses a valid zone-table coordinate")
        root._check(NightLight._geoOffset === new Date().getTimezoneOffset()
                && NightLight.zoneMoved(true, 120, 60) && !NightLight.zoneMoved(true, 120, 120)
                && !NightLight.zoneMoved(false, 120, 60),
            "night light notes the time zone a place was found under, and looks again only once that changes")
        const validLat = NightLight._autoLat
        const validLon = NightLight._autoLon
        root._check(!NightLight._parseCoord("+9060+02343")
                && NightLight._autoLat === validLat && NightLight._autoLon === validLon,
            "night light rejects invalid coordinate minutes without replacing its location")
        root._check(!NightLight._parseCoord("+9001+18000")
                && !NightLight._parseCoord("+9000+18001"),
            "night light rejects coordinates beyond the latitude and longitude poles")
        root._check(NightLight.offStatusAt(NightLight.sunsetHour + 0.5, -5).startsWith("Sunrise ")
                && NightLight.offStatusAt(NightLight.sunriseHour - 0.5, -5).startsWith("Sunrise ")
                && NightLight.offStatusAt(NightLight.sunsetHour - 0.25, 3).startsWith("Sunset ")
                && NightLight.offStatusAt(NightLight._solarNoon, 40) === "",
            "night light off names the next sun event, sunrise once the sun has set")
        const history = Qt.createComponent("modules/menu/BatteryHistory.qml").createObject(root, { width: 314 })
        if (history) {
            const now = 200000
            const reply = JSON.stringify({ type: "a(udu)", data: [[[now - 600, 60, 2], [now - 4000, 80, 1], [now - 5000, 0, 0],
                [now - 9000, 70, 2], [now - 90000, 90, 4], [now - 100000, 95, 4]]] })
            const points = history.parseHistory(reply, now)
            const runs = history.runsFor(points, now, 58, false, 0, 100, 0, 100)
            root._check(points.length === 5 && points[0].t === now - 86400 && points[0].plugged && points[2] === null
                    && runs.length === 3 && runs[0].plugged && runs[1].plugged && !runs[2].plugged && runs[2].pts.length === 2
                    && Math.abs(runs[2].pts[1].x - 100) < 1e-9 && Math.abs(runs[2].pts[1].y - 42) < 1e-9
                    && history.parseHistory("not json", now).length === 0,
                "battery history starts at the window's edge, breaks at a boot, splits plugged from battery and ends at now")
            // booted 4000 s ago: the first reading shares its mark's second, and a mark stamped ahead of the clock is no boot
            const booted = marks => history.parseHistory(JSON.stringify({ data: [marks.concat([[now - 9000, 70, 2]])] })
                + "\n4000.5 9000.0\n", now).map(p => p ? p.v : "|").join()
            root._check(booted([[now - 3990, 79, 5], [now - 3990, 0, 0]]) === "70,|,79"
                    && booted([[now - 3990, 0, 0], [now - 3990, 79, 5]]) === "70,|,79"
                    && booted([[now - 100, 0, 0]]) === "70,|" && booted([]) === "70,|"
                    && booted([[now - 6000, 88, 5], [now - 6000, 0, 0]]) === "70,|,88,|",
                "the battery line breaks where this boot began, whatever second or hour UPower's own mark carries")
            history.destroy()
        }
        const vitals = Qt.createComponent("modules/menu/VitalsStrip.qml").createObject(root, { active: false })
        root._check(vitals !== null
                && SysInfo.sizeText(5 * 1048576) === "5.0G"
                && SysInfo.sizeText(5.6 * 1048576) === "5.6G"
                && SysInfo.sizeText(786 * 1048576) === "786G"
                && SysInfo.sizeText(1.2 * 1073741824) === "1.2T"
                && SysInfo.sizeText(0) === "" && SysInfo.sizeText(NaN) === "",
            "the vitals strip writes sizes in binary units with one decimal below ten")
        if (vitals) {
            const diskRow = root._findTrayNode(vitals, item => item.label === "Disk" && item.sub !== undefined)
            const diskWas = [SysInfo.diskTotalKb, SysInfo.diskAvailKb]
            SysInfo.diskTotalKb = 1000; SysInfo.diskAvailKb = 0
            const fullCaption = diskRow ? diskRow.sub : ""
            SysInfo.diskTotalKb = 0
            root._check(fullCaption === "Full" && diskRow.sub === "",
                "a full disk says so in its caption, and an unread disk leaves the caption empty")
            SysInfo.diskTotalKb = diskWas[0]; SysInfo.diskAvailKb = diskWas[1]
            const cpuRow = root._findTrayNode(vitals, item => item.label === "CPU" && item.sub !== undefined)
            const memoryRow = root._findTrayNode(vitals, item => item.label === "Memory" && item.sub !== undefined)
            vitals._applyRadii()
            root._check(cpuRow && memoryRow && diskRow && cpuRow.topRadius === vitals.radius
                    && diskRow.bottomRadius === vitals.radius && memoryRow.topRadius === 0
                    && memoryRow.bottomRadius === 0 && cpuRow.bottomRadius === 0,
                "the vitals card gives its first and last tile its corners, so a hover fill cannot square them")
            root._check(diskRow && cpuRow && memoryRow && cpuRow.expandable && memoryRow.expandable
                    && diskRow.expandable && diskRow.openable,
                "CPU, memory and disk all open details under a chevron")
            let toggled = ""
            vitals.foldToggled.connect(which => toggled = which)
            cpuRow.activated()
            vitals.openFold = "memory"
            root._check(toggled === "cpu" && memoryRow.expanded && !cpuRow.expanded,
                "a vitals tile asks its page to fold it open, and shows the fold the page opened")
            diskRow.activated()
            vitals.openFold = "disk"
            root._check(toggled === "disk" && diskRow.expanded && !memoryRow.expanded,
                "the disk tile asks its page to open the storage fold")
            vitals.openFold = ""
            const last = { cpus: 2, total: 1000, processes: {
                "10": { ticks: 100, started: "5", rss: 100, name: "web" },
                "11": { ticks: 50, started: "6", rss: 300, name: "web" },
                "12": { ticks: 0, started: "7", rss: 0, name: "kworker/0:1" } } }
            const next = { cpus: 2, total: 1200, processes: {
                "10": { ticks: 140, started: "5", rss: 100, name: "web" },
                "11": { ticks: 60, started: "6", rss: 300, name: "web" },
                "12": { ticks: 0, started: "7", rss: 0, name: "kworker/0:1" },
                "13": { ticks: 9, started: "8", rss: 50, name: "late" },
                [String(Quickshell.processId)]: { ticks: 1, started: "9", rss: 10, name: "web" } } }
            const groups = SysInfo.processGroups(last, next, 4)
            const web = groups.find(g => g.name === "web")
            const byMemory = SysInfo.topGroups(groups, "memKb", 5, null)
            root._check(groups.length === 3 && groups.some(g => g.self && g.name === "Silere" && g.count === 1)
                    && byMemory.every(g => g.owner === "") && web && web.count === 2 && Math.abs(web.cpu - 0.25) < 1e-9
                    && web.memKb === 1600 && groups.find(g => g.name === "late").cpu === 0
                    && byMemory[0].name === "web" && SysInfo.processGroups(null, next, 4)[0].cpu === -1,
                "processes sum by name into machine shares and resident memory; idle kernel threads and a first read's CPU stay out")
            const gecko = (id, ppid, name, rss) => ({ ticks: 0, started: id, rss: rss, name: name, ppid: ppid })
            const browser = SysInfo.processGroups(null, { cpus: 2, total: 1, processes: {
                "30": gecko("30", "35", "Isolated Web Co", 500), "31": gecko("31", "35", "RDD Process", 10),
                "20": gecko("20", "1", "zen-bin", 100), "35": gecko("35", "20", "forkserver", 1),
                "40": gecko("40", "20", "yt-dlp", 7), "1": gecko("1", "0", "systemd", 0),
                "50": gecko("50", "1", "Web Content", 3) } }, 1)
            const zen = browser.find(g => g.name === "zen-bin")
            root._check(browser.length === 3 && zen && zen.count === 4 && zen.memKb === 611 && zen.pid === 20
                    && zen.pids.join() === "20" && browser.some(g => g.name === "yt-dlp") && browser.some(g => g.name === "Web Content"),
                "a browser's tab processes count as the browser, whose own process alone End asks; what it started keeps its name")
            const shared = SysInfo.processGroups(null, { cpus: 2, total: 1, processes: {
                "60": gecko("60", "1", "electron", 100), "61": gecko("61", "60", "electron", 1), "62": gecko("62", "61", "electron", 40),
                "70": gecko("70", "1", "electron", 90), "71": gecko("71", "70", "electron", 5), "72": gecko("72", "71", "fish", 3),
                "80": gecko("80", "1", "java", 7), "81": gecko("81", "72", "java", 8) } }, 1)
            root._check(shared.length === 5 && shared.map(g => g.pids.join("+") + ":" + g.memKb).sort().join()
                        === "60+61+62:141,70+71:95,72:3,80:7,81:8"
                    && new Set(shared.map(g => g.key)).size === 5 && shared.every(g => g.pid === g.pids[0]),
                "two apps on one Electron or Java runtime are two rows, so ending one leaves the other")
            const stat = (pid, ppid, name) => `${pid} (${name}) S ${ppid} 1 1 0 -1 0 0 0 0 0 5 5 0 0 20 0 1 0 ${pid} 0 900 1`
            const scripts = SysInfo.processSample(["cpu  10 0 10 100 0 0 0 0", "cpu0 10 0 10 100 0 0 0 0", stat(90, 1, "node-MainThread"),
                stat(91, 90, "node-MainThread"), stat(92, 90, "node-MainThread"), stat(93, 92, "node-MainThread"), "/proc/90/cmdline:node", "/proc/90/cmdline:/app/.bin/vite",
                "/proc/92/cmdline:/usr/bin/node", "/proc/92/cmdline:--inspect", "/proc/92/cmdline:lint server.js", "/proc/93/cmdline:node", "/proc/93/cmdline:lint server.js"].join("\n"))
            const scriptRows = SysInfo.topGroups(SysInfo.processGroups(null, scripts, 1), "memKb", 5, scripts)
            root._check(scriptRows.map(row => row.name + ":" + row.pids.join("+")).sort().join() === "lint server.js:92+93,vite:90+91",
                "two programs on one interpreter are two rows, each with its own workers and named after what it runs")
            const session = SysInfo.topGroups([{ key: "niri", name: "niri", self: false, pid: 3, pids: [3], cpu: 0, memKb: 9,
                count: 1 }], "memKb", 5, null)
            const webRow = byMemory.find(g => g.name === "web")
            root._check(webRow.pids.join() === "10,11" && webRow.endable && !byMemory.find(g => g.name === "Silere").endable
                    && !session[0].endable && SysInfo.keepsSession("systemd") && !SysInfo.keepsSession("systemd-journal")
                    && SysInfo.topGroups(groups, "memKb", 5, null, ["late", "gone", "web"]).map(g => g.key).join() === "late,web,\u0000self"
                    && SysInfo.topGroups(SysInfo.processGroups(null, next, 4), "cpu", 2, null).map(g => g.key).join() === "web,late",
                "a process row can end every process under its name, the shell and the session's own aside; a held list keeps its order and its length, and one with no CPU figures yet is as long")
            const endTerm = SysInfo.endCommand([10, 11], false)
            root._check(endTerm[0] === "sh" && endTerm.slice(3).join(" ") === "sh TERM 10 11"
                    && SysInfo.endCommand([7], true).slice(4).join(" ") === "KILL 7",
                "ending a process asks first and forces only when told to")
            const busiestWas = [SysInfo.topShown, SysInfo.topName, SysInfo.topPid]
            SysInfo.topName = "ffmpeg"; SysInfo.topPid = 41; SysInfo.topShown = true
            const busiestCaption = cpuRow ? cpuRow.sub : ""
            SysInfo.topShown = false
            root._check(busiestCaption.endsWith("ffmpeg") && busiestCaption.indexOf("(41)") < 0
                    && cpuRow.sub.indexOf("ffmpeg") < 0,
                "Home's CPU caption names the busiest process while it matters, beside the temperature")
            SysInfo.topShown = busiestWas[0]; SysInfo.topName = busiestWas[1]; SysInfo.topPid = busiestWas[2]
            const reduceWas = ShellSettings.reduceMotion
            ShellSettings.reduceMotion = false
            vitals.active = true
            vitals._introRows()
            const row = root._findTrayNode(vitals, item => typeof item.settleIntro === "function")
            root._check(row !== null && row._grow === 0,
                "the readings' bars grow in while their card is active")
            vitals.active = false
            root._check(row !== null && row._grow === 1,
                "a card that closes settles them instead of animating unseen")
            vitals.active = true
            vitals._introRows()
            ShellSettings.reduceMotion = true
            root._check(row !== null && row._grow === 1,
                "enabling reduced motion settles an in-progress vitals intro")
            ShellSettings.reduceMotion = reduceWas
            vitals.destroy()
        }
        root._check(NightLight._probeState(0, 0, false, false) === 1
                && NightLight._probeState(1, 0, false, false) === 0
                && NightLight._probeState(1, 0, false, true) === 1
                && NightLight._probeState(0, 0, true, true) === -1
                && NightLight._probeState(2, 0, false, false) === -1
                && NightLight._probeState(-1, 0, false, false) === -1,
            "night light distinguishes an external daemon, no match, and a failed state probe")
        root._check(NightLight._probeState(1, 1, false, false) === -1
                && NightLight._probeState(1, 1, false, true) === -1,
            "a crashed night-light state probe cannot claim the daemon is absent or trigger its restoration")
        root._check(NightLight._temperatureUpdateSucceeded(0, false, "ok\n")
                && !NightLight._temperatureUpdateSucceeded(0, false, "unknown request\n")
                && !NightLight._temperatureUpdateSucceeded(1, false, "ok\n")
                && !NightLight._temperatureUpdateSucceeded(0, true, "ok\n"),
            "night light accepts only a confirmed live temperature update")
        NightLight._geoResolved = geoResolvedWas
        NightLight._autoLat = autoLatWas
        NightLight._autoLon = autoLonWas

        const cpuTempWas = CpuTemp.temp
        const cpuHotWas = CpuTemp.hot
        const cpuCriticalWas = CpuTemp.critical
        const cpuHotCountWas = CpuTemp._hotCount
        const cpuCriticalCountWas = CpuTemp._criticalCount
        CpuTemp.temp = 104
        CpuTemp.hot = true
        CpuTemp.critical = true
        CpuTemp._hotCount = 3
        CpuTemp._criticalCount = 3
        root._check(!CpuTemp._applySensorText("not-a-temperature")
                && CpuTemp.temp === 0 && !CpuTemp.hot && !CpuTemp.critical
                && CpuTemp._hotCount === 0 && CpuTemp._criticalCount === 0,
            "an invalid CPU sensor read retires its stale warning state")
        CpuTemp.temp = cpuTempWas
        CpuTemp.hot = cpuHotWas
        CpuTemp.critical = cpuCriticalWas
        CpuTemp._hotCount = cpuHotCountWas
        CpuTemp._criticalCount = cpuCriticalCountWas

        const cpuDetectGenerationWas = CpuTemp._detectGeneration
        CpuTemp._detectGeneration = 41
        root._check(CpuTemp._detectionIsCurrent(41)
                && !CpuTemp._detectionIsCurrent(40),
            "a canceled CPU sensor discovery cannot publish into a newer request")
        CpuTemp._detectGeneration = cpuDetectGenerationWas
    }

    function _checksBatteryAndHooks(): void {
        const mouse = { ready: true, isPresent: true, powerSupply: false, type: Up.UPowerDeviceType.Mouse,
            nativePath: "hidpp_battery_0", model: "Wireless Mouse", percentage: 0.18 }
        const peripherals = Battery.peripheralsFrom([mouse,
            Object.assign({}, mouse, { nativePath: "/org/bluez/hci0/dev_AA", model: "BT Mouse" }),
            Object.assign({}, mouse, { powerSupply: true, type: Up.UPowerDeviceType.Battery, nativePath: "BAT0" }),
            Object.assign({}, mouse, { type: Up.UPowerDeviceType.Keyboard, nativePath: "kbd", model: "", percentage: 0.9 }),
            Object.assign({}, mouse, { nativePath: "gone", isPresent: false }),
            Object.assign({}, mouse, { nativePath: "unread", percentage: 0 }), null])
        root._check(peripherals.length === 2 && peripherals[0].name === "Wireless Mouse" && peripherals[0].pct === 18
                && peripherals[0].id === "hidpp_battery_0" && peripherals[1].pct === 90 && peripherals[1].name.length > 0,
            "receiver mice and keyboards are listed with their charge, leaving system batteries, BlueZ's devices and unread 0% placeholders out")
        root._check(Battery.lowPeripheralOf([{ pct: 50 }, { pct: 18 }, { pct: 12 }, null]).pct === 12
                && Battery.lowPeripheralOf([{ pct: 50 }, { pct: 21 }]) === null && Battery.lowPeripheralOf([]) === null
                && Battery.lowPeripheralOf([{ pct: 80 }, { pct: 45 }], 100).pct === 45,
            "a desktop's bar shows the lowest receiver battery, and only while one is low")
        root._check(Battery.normalizedPercent(0.64) === 64
                && Battery.normalizedPercent(1) === 100
                && Battery.normalizedPercent(1.4) === 100
                && Battery.normalizedPercent(-1) === 0
                && Battery.normalizedPercent(NaN) === 0,
            "battery percentage reads quickshell's 0-1 charge and stays bounded")
        const detailBattery = { ready: true, isPresent: true, powerSupply: true,
            type: Up.UPowerDeviceType.Battery, state: Up.UPowerDeviceState.Discharging,
            percentage: 0.64, healthSupported: true, healthPercentage: 92,
            energy: 32, energyCapacity: 50, changeRate: 12.3, model: "Fixture battery", nativePath: "BAT1" }
        const batteryDetails = Battery.detailsFor([detailBattery])
        root._check(batteryDetails.length === 1 && batteryDetails[0].charge === "64%"
                && batteryDetails[0].health === "92%" && batteryDetails[0].energy === "32 / 50 Wh"
                && batteryDetails[0].power === "12.3 W" && batteryDetails[0].powerLabel === "Power use",
            "battery details preserve health's native percent and energy and power units")
        root._check(batteryDetails[0].nativePath === "BAT1"
                && Battery.detailsFor([Object.assign({}, detailBattery, { nativePath: undefined })])[0].nativePath === "",
            "each battery's details carry the kernel's name for it, which ties the row to its charge limit")
        const limitPath = "/org/freedesktop/UPower/devices/battery_"
        const limitRows = BatteryLimit.parseDevices([
            limitPath + "BAT1\tBAT1\ton\t0", limitPath + "BAT0\tBAT0\toff\t80",
            limitPath + "BAT1\tBAT1\toff\t0", "/org/freedesktop/UPower/KbdBacklight\tBAT2\ton\t0",
            limitPath + "BAT3\t../BAT1\ton\t0", limitPath + "BAT4\tBAT4\tmaybe\t0",
            limitPath + "BAT5\tBAT5\ton\t100", limitPath + "BAT6\tBAT6\ton", ""].join("\n"))
        root._check(limitRows.length === 2 && limitRows[0].nativePath === "BAT1" && limitRows[0].on
                && limitRows[0].stopsAt === 0 && limitRows[0].path === limitPath + "BAT1"
                && limitRows[1].nativePath === "BAT0" && !limitRows[1].on && limitRows[1].stopsAt === 80,
            "charge limit rows keep a battery object with a plain name, a state and a stop under 100, once each")
        root._check(BatteryLimit.describe({ on: true, stopsAt: 80 }) === "Stops at 80% to slow wear"
                && BatteryLimit.describe({ on: true, stopsAt: 0 }) === "Stops short of full to slow wear"
                && BatteryLimit.describe(null) === "",
            "the charge limit names its stop where the kernel gives one, and only its intent where it gives none")
        const liveBattery = Qt.createQmlObject(
            'import QtQuick; QtObject { property int type; property int state; property real changeRate: 12.3; property string nativePath: "BAT1" }',
            root)
        liveBattery.type = detailBattery.type
        liveBattery.state = detailBattery.state
        const limitsBefore = BatteryLimit.devices
        const listedBefore = BatteryLimit._listed
        BatteryLimit.devices = []
        BatteryLimit._listed = true
        const batteryHost = keyboardFixtureFactory.createObject(root)
        const detailsComponent = Qt.createComponent("modules/menu/BatteryDetails.qml")
        const detailsPage = detailsComponent.createObject(batteryHost.contentItem, { width: 232, devices: [liveBattery] })
        BatteryLimit.devices = [limitRows[0]]
        batteryHost.requestActivate()
        batteryHost.input.wait(15)
        const limitControl = () => root._findTrayNode(detailsPage, item => item.label === "Charge limit")
        const limit = limitControl()
        if (limit) limit.forceActiveFocus(Qt.TabFocusReason)
        const focusedBefore = limit && limit.activeFocus && limit.checked
        liveBattery.changeRate = 8.5
        batteryHost.input.wait(15)
        const powerFigure = root._findTrayNode(detailsPage, item => String(item.Accessible.name).startsWith("Power use"))
        root._check(focusedBefore && limitControl() === limit && limit.activeFocus
                && powerFigure && powerFigure.Accessible.name === "Power use 8.5 W",
            "live battery power updates preserve the same focused charge limit switch")
        BatteryLimit.devices = [Object.assign({}, limitRows[0], { on: false })]
        BatteryLimit._setFullOnce(["BAT1"])
        batteryHost.input.wait(15)
        const onceText = limitControl() ? limitControl().description : ""
        BatteryLimit.restoreOnce(false)
        const onceKeptPlugged = BatteryLimit.fullOnce.length === 1
        BatteryLimit._setFullOnce(["GONE", "BAT1"])
        BatteryLimit.restoreOnce(true)
        root._check(onceText === "Off until you unplug" && onceKeptPlugged && BatteryLimit.fullOnce.length === 0,
            "a charge to full once says the limit is off until the unplug, which brings it back and forgets a battery that is gone")
        detailsPage.destroy()
        detailsComponent.destroy()
        batteryHost.close()
        batteryHost.destroy()
        liveBattery.destroy()
        BatteryLimit._listed = listedBefore
        BatteryLimit.devices = limitsBefore
        const bareBattery = Battery.detailsFor([Object.assign({}, detailBattery, { state: Up.UPowerDeviceState.FullyCharged,
            healthSupported: false, energyCapacity: 0, changeRate: 0 })])
        root._check(bareBattery.length === 1 && !Battery.detailsShown(bareBattery) && Battery.detailsShown(batteryDetails)
                && Battery.detailsShown(bareBattery.concat(bareBattery)),
            "one battery with no health, energy or power reading offers no details panel, since nothing would be in it")
        const twoBatteries = Battery.detailsFor([detailBattery,
            Object.assign({}, detailBattery, { state: Up.UPowerDeviceState.Charging, percentage: 0,
                healthSupported: false, energyCapacity: 0, changeRate: 9 })])
        root._check(twoBatteries.length === 2 && twoBatteries[0].name !== twoBatteries[1].name
                && twoBatteries[1].charge === "0%" && twoBatteries[1].health === ""
                && twoBatteries[1].energy === "" && twoBatteries[1].powerLabel === "Charging power",
            "multiple batteries retain their own readings and omit unsupported measurements")
        root._check(Battery.detailsFor([null, Object.assign({}, detailBattery, { ready: false }),
                Object.assign({}, detailBattery, { isPresent: false }),
                Object.assign({}, detailBattery, { powerSupply: false })]).length === 0,
            "battery details exclude unready, absent and peripheral batteries")
        const upsDetails = Battery.detailsFor([Object.assign({}, detailBattery, { type: Up.UPowerDeviceType.Ups,
            healthPercentage: NaN, energy: Infinity, changeRate: -1, percentage: NaN })])[0]
        root._check(upsDetails.name === "UPS" && upsDetails.charge === "" && upsDetails.health === ""
                && upsDetails.energy === "" && upsDetails.power === "",
            "UPS details reject malformed measurements without displaying invented zeros")
        const batteryAndUps = Battery.detailsFor([detailBattery, Object.assign({}, detailBattery, {
            type: Up.UPowerDeviceType.Ups, state: Up.UPowerDeviceState.Charging, changeRate: -8.5 })])
        root._check(batteryAndUps[0].name === "Battery" && batteryAndUps[1].name === "UPS" && batteryAndUps[1].power === "8.5 W",
            "a battery beside a UPS keeps plain names, and a charging rate signed as UPower's spec allows still shows")
        root._check(Battery.validReading(true, 0.01) && Battery.validReading(true, 0.72),
            "a battery with any charge keeps its readout and warning eligibility")
        root._check(!Battery.validReading(true, 0)
                && !Battery.validReading(false, 0.5)
                && !Battery.validReading(true, NaN)
                && !Battery.validReading(true, -1),
            "the boot placeholder, an absent or an invalid battery is neither drawn nor warned about")
        root._check(Battery.statusFor(true, Up.UPowerDeviceState.PendingCharge, false, false) === "charge limit"
                && Battery.statusFor(true, Up.UPowerDeviceState.PendingCharge, true, false) === "not charging"
                && Battery.statusFor(true, Up.UPowerDeviceState.Discharging, false, false) === "discharging"
                && Battery.statusFor(true, Up.UPowerDeviceState.Unknown, false, false) === "on AC",
            "AC power alone does not claim the battery is charging")
        root._check(Battery.statusFor(true, Up.UPowerDeviceState.FullyCharged, false, false) === "charged"
                && Battery.statusFor(false, Up.UPowerDeviceState.Charging, false, false) === "",
            "battery status respects fully charged and absent devices")
        root._check(Battery.timeText(25) === "1m" && Battery.timeText(3601) === "1h 1m"
                && Battery.timeText(Infinity) === "" && Battery.timeText(-1) === "",
            "battery estimates round up to a useful minute and reject invalid times")
        root._check(Battery.estimateFor("2h 10m", false, 0) === "2h 10m left"
                && Battery.estimateFor("12m", true, 0) === "Full in 12m"
                && Battery.estimateFor("12m", true, 80) === "80% in 12m"
                && Battery.estimateFor("", true, 80) === "",
            "Home and the bar share a battery estimate that says what the time is measured to")
        let batteryNotice = Battery.notificationStateFor(null, false, 0,
            false, false, false, 20, 10)
        root._check(batteryNotice === null,
            "an unavailable startup battery cannot seed notification state")
        const loginLow = Battery.notificationStateFor(null, true, 15,
            true, false, false, 20, 10)
        root._check(loginLow.warning === "" && loginLow.lowSeen && !loginLow.criticalSeen,
            "a low battery at login is a quiet baseline")
        root._check(Battery.notificationStateFor(loginLow, true, 9,
                true, false, false, 20, 10).warning === "critical",
            "a low login baseline still warns when it turns critical")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 8,
            true, false, false, 20, 10)
        root._check(batteryNotice.warning === "critical" && batteryNotice.lowSeen && batteryNotice.criticalSeen,
            "a critical battery at login warns even when UPower reports late")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 7,
            true, false, false, 20, 10)
        root._check(batteryNotice.warning === "critical",
            "a critical warning holds steady while the level keeps falling")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 50,
            true, false, false, 20, 10)
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 19,
            true, false, false, 20, 10)
        root._check(batteryNotice.warning === "low",
            "a real low-battery crossing after login raises a warning")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 20,
            true, false, false, 20, 10)
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 19,
            true, false, false, 20, 10)
        root._check(batteryNotice.warning === "",
            "a reading that wobbles around the low threshold does not repeat its alert")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 9,
            true, false, false, 20, 10)
        root._check(batteryNotice.warning === "critical",
            "an existing low warning can still escalate to critical")
        const nearlyEmpty = Battery.notificationStateFor(batteryNotice, true, 5, true, false, false, 20, 10)
        const lastWobble = Battery.notificationStateFor(nearlyEmpty, true, 6, true, false, false, 20, 10)
        root._check(!batteryNotice.lastSeen && nearlyEmpty.lastSeen && lastWobble.lastSeen
                && !Battery.notificationStateFor(nearlyEmpty, true, 5, false, true, false, 20, 10).lastSeen
                && Battery.notificationStateFor(null, true, 4, true, false, false, 20, 10).lastSeen
                && !Battery.notificationStateFor(null, true, 5, true, false, false, 8, 5).lastSeen,
            "a critical battery warns once more at 5%, holds that through a wobble and rearms when plugged in")
        const ticked = [9, 10, 7, 5].reduce((state, pct) => Battery.notificationStateFor(state, true, pct, true, false, false, 20, 10), null)
        root._check(ticked.lastSeen && ticked.warning === "critical",
            "a battery whose reading rose a point after the critical warning still gives the last one")
        root._check(SystemAlerts.batteryAlertText(9.4, "8m left", false, "PowerOff") === "9% · 8m left. Plug in now."
                && SystemAlerts.batteryAlertText(9, "", false, "") === "9%. Plug in now."
                && SystemAlerts.batteryAlertText(5, "4m left", true, "PowerOff")
                    === "5% · 4m left. The computer turns off soon unless you plug it in."
                && SystemAlerts.batteryAlertText(5, "", true, "HybridSleep").indexOf("goes to sleep soon") > 0
                && SystemAlerts.batteryAlertText(5, "", true, "Ignore") === "5%. Plug in now.",
            "a critical battery's alert says how long is left, and the last one what the computer does then")
        root._check(!Battery.isShort(false, 3600) && Battery.isShort(false, 3599) && Battery.isShort(true, 4199)
                && !Battery.isShort(true, 4200) && !Battery.isShort(true, 0),
            "under an hour counts as short until it is ten minutes past the hour again, and no estimate never does")
        const batteryNoticeBeforeDropout = batteryNotice
        batteryNotice = Battery.notificationStateFor(batteryNotice, false, 0,
            false, false, false, 20, 10)
        root._check(batteryNotice === batteryNoticeBeforeDropout,
            "a backend dropout preserves battery notification state")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 9,
            false, true, false, 20, 10)
        root._check(batteryNotice.warning === "" && !batteryNotice.lowSeen && !batteryNotice.criticalSeen,
            "plugging in below both thresholds clears warnings and rearms them")
        batteryNotice = Battery.notificationStateFor(batteryNotice, true, 9,
            true, false, false, 20, 10)
        root._check(batteryNotice.warning === "critical" && batteryNotice.lowSeen,
            "a jump directly to critical raises only the critical warning")
        const startupFull = Battery.notificationStateFor(null, true, 100,
            false, false, true, 20, 10)
        root._check(startupFull.chargeRevision === 0 && !startupFull.chargeComplete,
            "an initially full battery never announces a completed charge")
        let chargeNotice = Battery.notificationStateFor(null, true, 80,
            false, true, false, 20, 10)
        chargeNotice = Battery.notificationStateFor(chargeNotice, true, 99,
            false, true, true, 20, 10)
        root._check(chargeNotice.chargeRevision === 1 && chargeNotice.chargeComplete,
            "a charge observed after login announces completion")
        chargeNotice = Battery.notificationStateFor(chargeNotice, true, 98,
            false, true, false, 20, 10)
        chargeNotice = Battery.notificationStateFor(chargeNotice, true, 99,
            false, true, true, 20, 10)
        root._check(chargeNotice.chargeRevision === 1 && !chargeNotice.chargeComplete,
            "full-charge jitter neither repeats an alert nor revives an expired completion")
        chargeNotice = Battery.notificationStateFor(chargeNotice, true, 96,
            true, false, false, 20, 10)
        chargeNotice = Battery.notificationStateFor(chargeNotice, true, 96,
            false, true, false, 20, 10)
        chargeNotice = Battery.notificationStateFor(chargeNotice, true, 100,
            false, false, true, 20, 10)
        root._check(chargeNotice.chargeRevision === 2 && chargeNotice.chargeComplete,
            "a later charge cycle can announce completion again")
        let plugFull = Battery.notificationStateFor(null, true, 100,
            true, false, true, 20, 10)
        plugFull = Battery.notificationStateFor(plugFull, true, 100,
            false, false, true, 20, 10)
        root._check(plugFull.chargeRevision === 0 && !plugFull.chargeComplete,
            "plugging in an already-full battery is not a completed charge")
        root._check(Network.formatRate(1023.4) === "1023 B/s " && Network.formatRate(1023.6) === " 1.0 KB/s"
                && Network.formatRate(1048575) === " 1.0 MB/s" && Network.formatRate(1073741823) === " 1.0 GB/s"
                && Network.formatRate(102350) === " 100 KB/s" && Network.formatRate(0) === "   0 B/s ",
            "a traffic rate that rounds up to 1024 moves to the next unit instead of printing 1024")
        const trafficState = ["downBps", "upBps", "_lastRxBytes", "_lastTxBytes", "_lastStatsMs", "_trafficLatch"]
        const trafficSaved = trafficState.map(key => Network[key])
        const traffic = (rx, tx, now) => {
            Network._applyTrafficSample("lo: 9000 0 0 0 0 0 0 0 9000 0 0 0 0 0 0 0\n"
                + "  eth0: " + rx + " 0 0 0 0 0 0 0 " + tx + " 0 0 0 0 0 0 0\n", "eth0", now)
        }
        Network._resetTraffic()
        traffic(10000, 20000, 1000)
        traffic(15000, 22000, 1100)
        traffic(18000, 26000, 3000)
        root._check(Network.downBps === 4000 && Network.upBps === 3000 && Network._trafficLatch,
            "an early network read preserves the bytes and time for the next accepted interval")
        traffic(100, 36000, 5000)
        root._check(Network.downBps === 0 && Network.upBps === 0 && !Network._trafficLatch,
            "a reset interface counter clears the rates in both directions")
        traffic(6100, 38000, 7000)
        root._check(Network.downBps === 3000 && Network.upBps === 1000,
            "network speeds recover from the new counter baseline on the next interval")
        traffic(7100, 39000, 6000)
        root._check(Network.downBps === 0 && Network.upBps === 0 && Network._lastStatsMs === 6000,
            "a clock moved backwards clears stale rates and seeds new traffic counters")
        traffic("0xff", 40000, 8000)
        root._check(Network._lastRxBytes === -1 && Network._lastTxBytes === -1,
            "malformed network counter fields cannot seed a traffic rate")
        for (let i = 0; i < trafficState.length; i++) Network[trafficState[i]] = trafficSaved[i]
        root._check(!Network.wifiPasswordless(Net.WifiSecurityType.Unknown) && Network.wifiPasswordless(Net.WifiSecurityType.Open)
                && Network.wifiPasswordless(Net.WifiSecurityType.Owe) && !Network.wifiPasswordless(Net.WifiSecurityType.Wpa2Psk),
            "only open and enhanced-open networks join without a password")
        root._check(OsdBarState.holdFor("volume", 2000) === 2000 && OsdBarState.holdFor("battery", 2000) === 5000
                && OsdBarState.holdFor("temp", 8000) === 8000 && OsdBarState.holdFor("brightness", 100) === 500,
            "an alert stays up long enough to read while level feedback keeps the chosen timeout")
        root._check(OsdBarState.powerChangeShown("balanced", "performance", false)
                && !OsdBarState.powerChangeShown("", "balanced", false)
                && !OsdBarState.powerChangeShown("balanced", "", false)
                && !OsdBarState.powerChangeShown("balanced", "balanced", false)
                && !OsdBarState.powerChangeShown("balanced", "power-saver", true)
                && !OsdBarState._hasBarKind("power"),
            "a power mode change shows a label-only osd, but not the first read, a daemon restart or under the open menu")
        const heatWas = [CpuTemp.hot, CpuTemp.critical, SystemAlerts._cpuCritSent, SystemAlerts._cpuHotSent]
        CpuTemp.hot = true; CpuTemp.critical = true
        SystemAlerts._cpuCritSent = true
        CpuTemp.critical = false
        const heldThroughDip = SystemAlerts._cpuCritSent
        CpuTemp.hot = false
        root._check(heldThroughDip && !SystemAlerts._cpuCritSent,
            "a processor swinging across the critical line is one alert until it has cooled")
        CpuTemp.hot = heatWas[0]; CpuTemp.critical = heatWas[1]
        SystemAlerts._cpuCritSent = heatWas[2]; SystemAlerts._cpuHotSent = heatWas[3]
        root._check(SystemAlerts.criticalPopupFor(true, true, false, false)
                && SystemAlerts.criticalPopupFor(true, true, true, true)
                && !SystemAlerts.criticalPopupFor(true, true, false, true)
                && !SystemAlerts.criticalPopupFor(true, false, true, false)
                && !SystemAlerts.criticalPopupFor(false, true, true, false),
            "a critical alert takes the desktop popup only where one appears, and the OSD otherwise")
        root._check(!SystemAlerts.criticalPopsUp,
            "a sandboxed run never sends a desktop alert, so its critical alerts stay in the OSD")
        const gpuMem = "MemTotal: 1000 kB\nPageTables: 400 kB\n"
        root._check(SysInfo.gpuReclaimKb("nr_page_table_pages 100\nnr_gpu_reclaim 25\n", gpuMem) === 100,
            "the GPU pool converts from pages at the size this machine uses")
        root._check(SysInfo.gpuReclaimKb("nr_page_table_pages 25\nnr_gpu_reclaim 25\n", gpuMem) === 400,
            "a 16K page kernel reads the same pool correctly")
        root._check(SysInfo.gpuReclaimKb("nr_gpu_reclaim 25\n", "") === 100,
            "without page tables to compare, the pool assumes ordinary pages")
        root._check(SysInfo.gpuReclaimKb("nr_anon_pages 25\n", gpuMem) === 0,
            "a kernel that does not count the pool leaves the reading alone")
        root._check(!ShellSettings.firstRun && ShellSettings.trayWidget,
            "a profile that already has a settings file is not greeted as a new one, and shows the tray by default")
        ShellSettings._firstRun = true
        ShellSettings.markFirstRunSeen()
        root._check(!ShellSettings.firstRun,
            "the welcome is spent once sent, so a later start in the same session cannot repeat it")
        const dropout = SystemAlerts.batteryRearmState(false, false, 0, 20, 10, true, true)
        const plugged = SystemAlerts.batteryRearmState(true, false, 0, 20, 10, true, true)
        root._check(dropout.low && dropout.critical
                && !plugged.low && !plugged.critical,
            "a battery backend dropout keeps warning latches until a real plug reading")

        // the pulse only drives a hidden pill, an off underline glow and a shut menu here
        const battShowWas = ShellSettings.barShowBattery
        const battGlowMasterWas = ShellSettings.underlineGlow
        const battGlowWas = ShellSettings.underlineBattGlow
        const battMenuWas = MenuState.open
        MenuState.open = false
        ShellSettings.barShowBattery = false
        ShellSettings.underlineGlow = false
        ShellSettings.underlineBattGlow = false
        root._check(!Battery._alertWatched,
            "the battery alert rests when no surface draws it")
        ShellSettings.underlineBattGlow = true
        root._check(!Battery._alertWatched,
            "the battery glow toggle alone, without its master, does not keep the alert watched")
        ShellSettings.underlineGlow = true
        root._check(Battery._alertWatched,
            "the underline glow master plus its own toggle keeps the battery alert watched")
        ShellSettings.barShowBattery = battShowWas
        ShellSettings.underlineGlow = battGlowMasterWas
        ShellSettings.underlineBattGlow = battGlowWas
        MenuState.open = battMenuWas


        // the inner shell keeps timeout alive after a hook entrypoint backgrounds work and exits
        const hookArgv = ["/hooks/notification", "arg"]
        const wrapped = Hooks._wrapArgv(hookArgv)
        root._check(wrapped[0] === "timeout" && wrapped[1] === "--kill-after=2"
                && wrapped[2] === "30" && wrapped[3] === "bash"
                && wrapped[4] === "-c" && wrapped[5] === Hooks._groupWaitScript
                && wrapped[6] === "silere-hook"
                && wrapped[7] === "/hooks/notification" && wrapped[8] === "arg",
            "a hook runs under the wrapper that signals its whole process group")
        // SystemTools answers false until its scan lands, so the flag decides per run
        root._check(JSON.stringify(Hooks._containedArgv(hookArgv))
                === JSON.stringify(Hooks._contained ? wrapped : hookArgv),
            "a hook is wrapped only where the wrapper is actually available")
        root._check(Hooks._contained
                ? Hooks._runner0.timeoutMs > Hooks.maxRuntimeMs + Hooks._containGraceMs
                : Hooks._runner0.timeoutMs === Hooks.maxRuntimeMs,
            "the in-shell hook timer backstops the wrapper instead of racing it")

        // a run is counted by its budget stamp; the hook file does not exist, so nothing it names can start
        const hookPresentWas = Hooks._present
        const hookRunTimesWas = Hooks._runTimes
        const hookCriticalTimesWas = Hooks._criticalTimes
        const battStateWas = Battery._notificationState
        Hooks._runTimes = []
        Hooks._criticalTimes = []
        Hooks._present = { "battery-critical": true }
        let wobbleState = null
        for (const pct of [11, 9.9, 10.1, 9.9, 10.2, 9.8]) {
            wobbleState = Battery.notificationStateFor(wobbleState, true, pct, true, false, false, 20, 10)
            Battery._notificationState = wobbleState
        }
        root._check(Hooks._runTimes.length === 1,
            "the battery-critical hook runs once per settled crossing, not again as the level wobbles across the line")
        Hooks._present = hookPresentWas
        Battery._notificationState = battStateWas

        const ratesWas = Battery._rates
        const meanRateWas = Battery._meanRate
        root._check(Battery.steadyTime(3600, 30, 20) === 5400 && Battery.steadyTime(3600, 0, 20) === 3600
                && Battery.steadyTime(0, 30, 20) === 0,
            "a burst of load no longer cuts the battery estimate: the time shown divides by the five-minute mean draw")
        Battery._rates = []
        Battery._noteRate(20, 1000)
        Battery._noteRate(60, 241000)
        Battery._noteRate(61, 242000)
        Battery._noteRate(62, 243000)
        root._check(Math.abs(Battery._meanRate - (240 * 20 + 60 + 61) / 242) < 1e-9,
            "brief power changes count for their duration in the battery estimate")
        Battery._noteRate(62, 361000)
        root._check(Math.abs(Battery._meanRate - (180 * 20 + 60 + 61 + 118 * 62) / 300) < 1e-9,
            "a battery interval that straddles the five-minute cutoff contributes only its in-window part")
        Battery._noteRate(62, 543000)
        root._check(Battery._meanRate === 62 && Battery._rates.length === 1,
            "the older power readings expire even when the newest value stays constant")
        Battery._noteRate(30, 100000)
        root._check(Battery._meanRate === 30 && Battery._rates.length === 1,
            "a backwards clock jump restarts the battery's rate window")
        Battery._noteRate(0, 101000)
        root._check(Battery._meanRate === 0 && Battery._rates.length === 0,
            "an unknown power rate clears the estimate's history")
        Battery._rates = ratesWas
        Battery._meanRate = meanRateWas
        // measured 11-19: 14% -> 80% took 56 min where UPower said 77 to full
        root._check(Math.round(Battery.timeToStop(77 * 60, 14, 80) / 60) === 59
                && Battery.timeToStop(600, 80, 80) === 0 && Battery.timeToStop(600, 85, 80) === 600
                && Battery.timeToStop(600, 50, 0) === 600,
            "a charge held short of full is timed to the level it stops at, and to full once past it")
        // the pure step: Battery's own _passedStop also clears a learned stop while this machine charges past it
        const probeLimit = (on, stopsAt) => ({ path: "/org/freedesktop/UPower/devices/battery_PROBE",
            nativePath: "PROBE", on: on, stopsAt: stopsAt })
        root._check(BatteryLimit.stopAfter([probeLimit(true, 0)], 80) === 80
                && BatteryLimit.stopAfter([probeLimit(false, 0)], 80) === 0,
            "a charge limit switched off forgets the stop it last held at, so the next charge is timed to full")
        root._check(BatteryLimit.stopAfter([probeLimit(true, 60)], 80) === 60
                && BatteryLimit.stopAfter([probeLimit(true, 60), probeLimit(true, 0)], 80) === 80
                && BatteryLimit.stopAfter([], 80) === 80,
            "a charge limit whose stop the kernel names times the charge to that stop, not to a higher one held before")
        const heldAtWas = Battery.heldAt
        const limitDevicesWas = BatteryLimit.devices
        BatteryLimit.devices = [probeLimit(true, 60)]
        Battery.heldAt = 80
        BatteryLimit._publish(probeLimit(false, 0))
        root._check(Battery.heldAt === 0 && BatteryLimit.devices.length === 1 && !BatteryLimit.devices[0].on,
            "publishing a limit row replaces it and applies its stop to the battery's timing")
        // 100 is never passed, whatever this machine's battery is doing
        Battery.heldAt = 100
        Battery._forgetPassedStop()
        root._check(Battery.heldAt === 100,
            "a deferred check keeps a learned stop the battery has not charged past")
        Battery.heldAt = heldAtWas
        BatteryLimit.devices = limitDevicesWas

        Battery._rates = [[1000, 20], [2000, 30]]
        const agingTwo = Battery._rateAge.running
        Battery._rates = [[1000, 20]]
        root._check(agingTwo && !Battery._rateAge.running,
            "steady power keeps ageing the battery's older readings, and stops once one reading is left")
        Battery._rates = ratesWas

        const updateCountWas = Updates.count
        Updates.count = 5
        Hooks._runTimes = []
        Hooks._present = { "update-available": true }
        Updates.count = 2
        const updateDropRuns = Hooks._runTimes.length
        Updates.count = 4
        root._check(updateDropRuns === 0 && Hooks._runTimes.length === 1,
            "an update-available hook found by a rescan fires on the next rise, never on a falling count")
        Hooks._present = hookPresentWas
        Updates.count = updateCountWas

        Hooks._runTimes = []
        Hooks._workspaceKey = "stale"
        Hooks._present = { "workspace-changed": true }
        root._check(Hooks._workspaceKey === Hooks._workspaceKeyOf(Compositor.focusedWorkspaceRef,
                    Compositor.activeWorkspace(Compositor.focusedMonitor)),
            "a workspace-changed hook found by a rescan starts from the workspace already shown")
        const threeWs = { wsId: 3, name: "3", output: "DP-1", active: true }
        const mailWs = { wsId: -1338, name: "mail", output: "DP-1", active: true }
        const chatWs = { wsId: -1338, name: "chat", output: "DP-1", active: true }
        for (const [ref, ws] of [[3, threeWs], [-1338, mailWs], [-1338, chatWs], [-1338, chatWs], [-1, null]])
            Hooks._workspaceSeen(ref, ws)
        root._check(Hooks._runTimes.length === 3
                && Hooks._workspaceArgument(threeWs) === "3" && Hooks._workspaceArgument(chatWs) === "chat",
            "the workspace-changed hook hears a switch between two named workspaces, gets the number or the name, and stays quiet for a lost workspace")

        Hooks._runTimes = []
        Hooks._present = { "dnd-changed": true, "power-source-changed": true }
        root._check(Hooks._stateSeen["dnd-changed"] === (Notifications.dnd ? "on" : "off")
                && !("media-changed" in Hooks._stateSeen) && !("network-changed" in Hooks._stateSeen),
            "a state hook found by a rescan starts from the state showing, and an event with no hook reads nothing")
        Hooks._stateChanged("dnd-changed")
        const dndUnchangedRuns = Hooks._runTimes.length
        Hooks._stateSeen = Object.assign({}, Hooks._stateSeen, { "dnd-changed": "stale" })
        Hooks._stateChanged("dnd-changed")
        Hooks._stateChanged("dnd-changed")
        Hooks._stateChanged("media-changed")
        root._check(dndUnchangedRuns === 0 && Hooks._runTimes.length === 1
                && Hooks._stateSeen["dnd-changed"] === (Notifications.dnd ? "on" : "off"),
            "a state hook runs once per change, not again for the same state, and never for an event with no hook")
        Hooks._present = { "dnd-changed": true, "media-changed": true }
        const mediaKey = Hooks._stateNow("media-changed")[0]
        Hooks._stateSeen = Object.assign({}, Hooks._stateSeen, { "media-changed": "stale" })
        Hooks._stateChanged("media-changed")
        const foundQuiet = Hooks._runTimes.length === 1 && Hooks._stateSeen["media-changed"] === mediaKey
        Hooks._stateFound.stop()
        Hooks._stateSeen = Object.assign({}, Hooks._stateSeen, { "media-changed": "stale" })
        Hooks._stateChanged("media-changed")
        const laterRuns = Hooks._runTimes.length === 2
        Hooks._stateSeen = Object.assign({}, Hooks._stateSeen, { "media-changed": "" })
        Hooks._stateChanged("media-changed")
        root._check(foundQuiet && laterRuns && Hooks._runTimes.length === 2 && Hooks._stateSeen["media-changed"] === mediaKey,
            "a late-reporting state settling just after a scan, or a first reading after none, is recorded without a run")
        const scheduleWas = ShellSettings.dndSchedule, fromWas = ShellSettings.dndFrom, toWas = ShellSettings.dndTo
        const dndDateWas = DateTime.currentDate
        ShellSettings.dndSchedule = true
        ShellSettings.dndFrom = 22
        ShellSettings.dndTo = 7
        DateTime.currentDate = new Date(2026, 9, 11, 21)
        const before = Hooks._stateNow("dnd-changed")[0]
        DateTime.currentDate = new Date(2026, 9, 11, 23)
        const during = Hooks._stateNow("dnd-changed")[0]
        DateTime.currentDate = dndDateWas
        ShellSettings.dndSchedule = scheduleWas; ShellSettings.dndFrom = fromWas; ShellSettings.dndTo = toWas
        root._check(Notifications.dnd || (before === "off" && during === "on"),
            "the dnd-changed hook hears quiet hours starting, as the bar's bell shows them")
        root._check((Hooks._stateNow("power-source-changed")[0].length > 0) === Battery.available
                && Hooks._stateNow("media-changed")[1].length === 3
                && Hooks._stateNow("network-changed")[1].length === 2,
            "power-source-changed stays quiet without a battery; media and network hooks get their documented arguments")
        root._check(OsdBarState.scriptOsd("", " ", -1).startsWith("error")
                && OsdBarState.scriptOsd("x", "Fan", 101).startsWith("error")
                && OsdBarState._hasBarKind("script") && !OsdBarState._hasBarKind("script-note"),
            "silere osd refuses an empty message and a level past 100; with a level it draws a bar, without one it holds a note")
        Hooks._present = hookPresentWas
        Hooks._runTimes = hookRunTimesWas
        Hooks._criticalTimes = hookCriticalTimesWas
    }

    function _checksDispatchAndNotificationOwner(): void {
        // the fallback a refused dispatch takes, run as written behind a hyprctl that refuses
        const toolsWas = SystemTools._tools, toolsReadyWas = SystemTools.ready
        SystemTools._tools = Object.assign({}, toolsWas, { hyprctl: true })
        SystemTools.ready = true
        const fallback = HyprDispatch.launchCommand(["sh", "-c", "printf %s \"${SILERE_GLOBAL_SHORTCUTS-un}${QS_CONFIG_PATH-set}\""])
        SystemTools._tools = toolsWas
        SystemTools.ready = toolsReadyWas
        const fallbackRun = processFactory.createObject(root, { command: ["bash", "-c",
            "d=$(mktemp -d) || exit 2; printf '#!/bin/sh\\nexit 1\\n' > \"$d/hyprctl\"; chmod +x \"$d/hyprctl\"; "
            + "out=$(PATH=\"$d:$PATH\" SILERE_GLOBAL_SHORTCUTS=1 QS_CONFIG_PATH=x \"$@\"); rm -rf \"$d\"; [ \"$out\" = unset ]",
            "bash"].concat(fallback) })
        fallbackRun.exited.connect(function(code) {
            root._check(code === 0, "an app a refused dispatch starts here does not inherit the shell's global shortcut claim or config path")
            root._launchEnvDone = true
            fallbackRun.destroy()
        })
        fallbackRun.running = true
        root._check(Hooks._runner0.environment && Hooks._runner0.environment.SILERE_GLOBAL_SHORTCUTS === null
                && Hooks._runner0.environment.QS_CONFIG_PATH === null,
            "hooks run without the shell's global shortcut claim and config path")

        // the lua config framework replaces the plain dispatchers, so the two
        // dispatch forms are the difference between switching and doing nothing
        const luaWas = HyprDispatch.useLua
        HyprDispatch.useLua = false
        root._check(HyprDispatch._text("workspace", 3) === "workspace 3",
            "dispatch builds the plain hyprland form")
        HyprDispatch.useLua = true
        root._check(HyprDispatch._text("workspace", 3)
                === "hl.dsp.focus({ workspace = 3 })",
            "dispatch builds the lua form for a workspace switch")
        root._check(HyprDispatch._text("focusmonitor", "DP-3")
                === "hl.dsp.focus({ monitor = \"DP-3\" })",
            "dispatch quotes a monitor name in the lua form")
        root._check(HyprDispatch._text("togglefloating", "") === "togglefloating",
            "dispatch passes an unmapped dispatcher through untouched")
        const target = "address:0x5a"
        root._check(["togglefloating", "pin", "fullscreen", "closewindow"].map(d => HyprDispatch._text(d, target)).join("|")
                === ["float", "pin", "fullscreen", "close"].map(v => "hl.dsp.window." + v + "({ window = \"address:0x5a\" })").join("|")
                && HyprDispatch._text("movetoworkspacesilent", "3," + target)
                    === "hl.dsp.window.move({ workspace = 3, follow = false, window = \"address:0x5a\" })"
                && HyprDispatch._text("movetoworkspacesilent", 3) === "hl.dsp.window.move({ workspace = 3, follow = false })",
            "the window menu's actions name their window in the lua form, and a workspace alone still moves the focused one")
        root._check(HyprDispatch.exitCommand()[4] === "hl.dsp.exit()",
            "a Lua config logs out with the Lua exit dispatcher")
        HyprDispatch.useLua = false
        root._check(HyprDispatch.exitCommand()[4] === "exit",
            "a classic config logs out with the exit dispatcher")
        root._check(HyprDispatch._text("exec", "'a b'") === "exec 'a b'",
            "a classic config launches through the exec dispatcher")
        HyprDispatch.useLua = true
        root._check(HyprDispatch._text("exec", "'q\"x' 'back\\slash'\n\r")
                === "hl.dsp.exec_cmd(\"'q\\\"x' 'back\\\\slash'\\n\\r\")",
            "a Lua launch escapes quotes, backslashes and line breaks for the Lua string")
        root._check(HyprDispatch._text("submap", "reset") === "hl.dsp.submap(\"reset\")",
            "a Lua config leaves a submap with the Lua submap dispatcher")
        root._check(HyprDispatch._text("togglespecialworkspace", "magic")
                === "hl.dsp.workspace.toggle_special(\"magic\")",
            "a Lua config closes the scratchpad with the Lua toggle dispatcher")
        HyprDispatch.useLua = false
        root._check(HyprDispatch._text("submap", "reset") === "submap reset",
            "a classic config leaves a submap with the submap dispatcher")
        HyprDispatch.useLua = luaWas

        const spacing = ShellSettings.schemaFor("barSpacing")
        root._check(spacing !== null && spacing.t === "int"
                && spacing.min === 4 && spacing.max === 12 && spacing.step === 4,
            "settings expose a row's schema by key")
        root._check(ShellSettings.schemaFor("noSuchSetting") === null,
            "settings reject an unknown schema key")
        root._check(ShellSettings.schemaFor("barRadius").sec === "surface",
            "roundness is attributed to the one page that carries its row")
        const spacingWas = ShellSettings.barSpacing
        ShellSettings.setValue("barSpacing", 999)
        root._check(ShellSettings.barSpacing === 12,
            "a key-bound row clamps to the schema maximum")
        ShellSettings.setValue("barSpacing", 7)
        root._check(ShellSettings.barSpacing === 8,
            "an old widget gap between presets snaps to the nearest one")
        ShellSettings.setValue("barSpacing", -5)
        root._check(ShellSettings.barSpacing === 4,
            "a key-bound row clamps to the schema minimum")
        ShellSettings.setValue("noSuchSetting", 1)

        // the tray gap once grew wider than the widget gap it sits inside, at both
        // ends of the range; each formula was fine alone, only the ordering broke
        let gapOrderHolds = true
        let gapSaturates = true
        let lastCompactGap = -1
        for (let s = spacing.min; s <= spacing.max; s += spacing.step) {
            ShellSettings.setValue("barSpacing", s)
            for (let ci = 0; ci < 2; ci++) {
                const compact = ci === 0
                const gap = Metrics.widgetGapFor(compact)
                if (!(gap <= Metrics.titleGapFor(compact)
                        && Metrics.titleGapFor(compact) <= Metrics.dividerSpanFor(compact)))
                    gapOrderHolds = false
            }
            const compactGap = Metrics.widgetGapFor(true)
            if (compactGap < lastCompactGap) gapSaturates = false
            lastCompactGap = compactGap
        }
        root._check(gapOrderHolds,
            "bar spacing keeps widget gap <= title gap <= divider span at every setting")
        const dateScaleWas = ShellSettings.uiScale
        ShellSettings.uiScale = 1
        const dateGap = Metrics.clockDateGapFor(true)
        ShellSettings.uiScale = 1.5
        root._check(dateGap >= 6 && Metrics.clockDateGapFor(true) === Math.round(dateGap * 1.5),
            "the clock's date keeps its distance from the time as the text grows")
        ShellSettings.uiScale = dateScaleWas
        root._check(gapSaturates && Metrics.widgetGapFor(true) > 0,
            "compact widget gap never decreases as spacing increases")
        ShellSettings.barSpacing = spacingWas

        let textFits = true, fitIsMonotonic = true
        for (const centeredInGap of [false, true]) {
            for (const hasCenter of [false, true]) {
                for (let titleZone = 0; titleZone < 3; titleZone++) {
                    const zones = [{ fixed: 80, flexible: 0 },
                        { fixed: hasCenter ? 24 : 0, flexible: 0 },
                        { fixed: 140, flexible: 0 }]
                    if (!hasCenter && titleZone === 1) continue
                    zones[titleZone].flexible = 180
                    zones[titleZone === 2 ? 0 : 2].flexible += 120
                    let previous = -1
                    for (const capacity of [0, 240, 320, 400, 600, 900]) {
                        const scale = Metrics.barTextFit(zones[0], zones[1], zones[2],
                            hasCenter, capacity, 12, centeredInGap)
                        const fixed = Metrics.barLayoutWidth(zones[0].fixed, zones[1].fixed,
                            zones[2].fixed, hasCenter, 12, centeredInGap)
                        const fitted = zones.map(zone => zone.fixed + zone.flexible * scale)
                        const span = Metrics.barLayoutWidth(fitted[0], fitted[1], fitted[2],
                            hasCenter, 12, centeredInGap)
                        const sides = [zones[0], zones[2]].map(zone => Metrics.barSideTextFit(zone, zones[1], scale,
                            hasCenter, capacity, 12, centeredInGap))
                        const sideSpan = Metrics.barLayoutWidth(zones[0].fixed + zones[0].flexible * sides[0], fitted[1],
                            zones[2].fixed + zones[2].flexible * sides[1], hasCenter, 12, centeredInGap)
                        if (!isFinite(scale) || scale < 0 || scale > 1
                                || (fixed <= capacity && span > capacity + 0.001)) textFits = false
                        if (sides.some(side => side < scale || side > 1)
                                || (fixed <= capacity && sideSpan > capacity + 0.001)) textFits = false
                        if (scale < previous) fitIsMonotonic = false
                        previous = scale
                    }
                }
            }
        }
        root._check(textFits,
            "flexible bar text fits around controls in every zone under both centring modes")
        root._check(fitIsMonotonic,
            "widening a bar never reduces the space allocated to flexible text")
        const wideRight = [{ fixed: 80, flexible: 120 }, { fixed: 0, flexible: 180 }, { fixed: 300, flexible: 0 }]
        const cutCentre = Metrics.barTextFit(wideRight[0], wideRight[1], wideRight[2], true, 700, 12, false)
        root._check(cutCentre < 0.5 && Metrics.barSideTextFit(wideRight[0], wideRight[1], cutCentre, true, 700, 12, false) === 1
                && Metrics.barSideTextFit(wideRight[2], wideRight[1], cutCentre, true, 700, 12, false) === cutCentre,
            "a wide right zone cuts the centred title, not the left zone's text")
        root._check(Metrics.barTextFit({ fixed: 100, flexible: 0 }, { fixed: 0, flexible: 0 },
                { fixed: 100, flexible: 0 }, false, 0, 12, false) === 1,
            "a bar without flexible text keeps finite budgets even with no available width")

        const originalLimit = ShellSettings.notifHistoryLimit
        ShellSettings._coerce({ k: "notifHistoryLimit", t: "int", min: 5, max: 100 }, 999)
        root._check(ShellSettings.notifHistoryLimit === 100,
            "settings clamp history limit high")
        ShellSettings._coerce({ k: "notifHistoryLimit", t: "int", min: 5, max: 100 }, -4)
        root._check(ShellSettings.notifHistoryLimit === 5,
            "settings clamp history limit low")
        ShellSettings.notifHistoryLimit = originalLimit
        const residue = ShellSettings._coerced({ k: "barLineStrength", t: "real", min: 0.5, max: 3 }, 1.9000000000000001)
        root._check(residue.ok && String(residue.value) === "1.9",
            "a saved real drops float residue on load")

        // the IPC surface reports failure from the same coercion the file load uses,
        // so a key added to the schema is scriptable without touching the handler
        const toneWas = ShellSettings.baseTone
        const timeoutWas = ShellSettings.osdTimeout
        root._check(ShellSettings.setValue("osdTimeout", 3000) === true,
            "a valid write reports that it applied")
        root._check(ShellSettings.setValue("osdTimeout", 999999) === true
                && ShellSettings.osdTimeout === 10000,
            "a clamped write still reports that it applied")
        root._check(ShellSettings.setValue("osdTimeout", "not a number") === false,
            "a non-numeric write to an int key reports that it did not apply")
        root._check(ShellSettings.setValue("baseTone", "banana") === false
                && ShellSettings.baseTone === toneWas,
            "an unknown enum value neither applies nor claims to")
        root._check(ShellSettings.setValue("noSuchSetting", 1) === false,
            "a write to an unknown key reports that it did not apply")
        ShellSettings.baseTone = toneWas
        ShellSettings.osdTimeout = timeoutWas

        root._check(ShellSettings._ipcKey("BARSPACING") === "barSpacing"
                && ShellSettings._ipcKey(" osdTimeout ") === "osdTimeout"
                && ShellSettings._ipcKey("noSuchSetting") === "noSuchSetting",
            "settings IPC trims hand-typed keys and folds known capitalization")
        root._check(ShellSettings._ipcKey("windowTitleCenterGap") === "barCenterInGap"
                && ShellSettings._ipcKey(" WindowTitleCenterGap") === "barCenterInGap",
            "settings IPC answers a renamed setting by its old name, as docs/scripting.md promises through 2.x")
        SettingsMigrations.legacy.push({ old: "barCenterInGap", key: "barCentered", v: 99 })
        const unfolded = SettingsMigrations.migrate({ settingsNavPinned: false, barHeight: 40 }, 9, 10).value
        root._check(Object.keys(unfolded).sort().join() === "__version,barHeight" && unfolded.barHeight === 40
                && SettingsMigrations.currentName("settingsNavPinned") === "",
            "a setting that went with its feature leaves a file without a trace or a new name")
        const renamedTwice = SettingsMigrations.currentName("windowtitlecentergap")
        SettingsMigrations.legacy.pop()
        root._check(renamedTwice === "barCentered" && SettingsMigrations.currentName("barHeight") === "",
            "a setting renamed twice answers by either old name; one never renamed has no legacy name")
        root._check(ShellSettings.schema.every(s => s.scope === undefined || s.scope === "state" || s.scope === "machine")
                && ShellSettings.schemaFor("dnd").scope === "state"
                && ShellSettings.schemaFor("barMonitorIdentities").scope === "machine",
            "a setting is a preference unless its scope names it remembered state or this machine's devices")
        const exportSpacingWas = ShellSettings.barSpacing, exportDndWas = ShellSettings.dnd, exportGapWas = ShellSettings.barCenterInGap
        ShellSettings.barSpacing = 4
        ShellSettings.dnd = true
        const exported = JSON.parse(ShellSettings._exportText())
        root._check(exported.__version === ShellSettings._settingsVersion && exported.barSpacing === 4
                && exported.dnd === undefined && Object.keys(exported).every(k => k === "__version"
                    || (!ShellSettings.schemaFor(k).scope && ShellSettings[k] !== ShellSettings._defaults[k])),
            "an export holds the preferences that differ from the defaults, not remembered state or this machine's devices")
        const exportedText = JSON.stringify(exported)
        root._check(ShellSettings._importPlan(exportedText).changes.length === 0,
            "importing your own export changes nothing")
        ShellSettings.barSpacing = 12
        const importPlan = ShellSettings._importPlan(JSON.stringify(Object.assign({}, exported, { dnd: false })))
        root._check(importPlan.changes.length === 1 && importPlan.changes[0].k === "barSpacing" && importPlan.changes[0].to === 4
                && importPlan.left.join() === "dnd",
            "an import plans each preference that differs and keeps this computer's state")
        const importPreview = ShellSettings._importPreview(JSON.stringify(Object.assign({}, exported, { dnd: false })))
        const importReply = ShellSettings._importApply(JSON.stringify(Object.assign({}, exported, { dnd: false })))
        root._check(importPreview === "barSpacing: 12 -> 4\nkept as they are on this computer: dnd"
                && (importReply === "1 setting changed" || importReply.indexOf("error: 1 setting changed") === 0)
                && ShellSettings.barSpacing === 4 && ShellSettings.dnd === true,
            "an applied import sets the file's preferences and leaves Do Not Disturb alone")
        const withoutSpacing = Object.assign({}, exported)
        delete withoutSpacing.barSpacing
        root._check(ShellSettings._importPlan(JSON.stringify(withoutSpacing)).changes
                .some(c => c.k === "barSpacing" && c.to === ShellSettings._defaults.barSpacing),
            "a preference the file leaves out is imported at its default, as an export leaves out every default")
        root._check(ShellSettings._importPlan('{ "__version": 7, "barSpacing": 8, "frob": 1 }').error.indexOf("frob") >= 0
                && ShellSettings._importPlan('{ "barPosition": "sideways" }').error.indexOf("barPosition") >= 0
                && ShellSettings._importPlan('{ "__version": 99 }').error.indexOf("newer Silere") >= 0
                && ShellSettings._importPlan("[]").error === "not a settings file",
            "an import with a key this release cannot take is refused whole, naming it")
        root._check(ShellSettings._importPlan('{ "windowTitleCenterGap": ' + !exportGapWas + ' }').changes
                .some(c => c.k === "barCenterInGap" && c.to === !exportGapWas),
            "an import from an older Silere migrates its renamed settings first")
        ShellSettings.barSpacing = exportSpacingWas
        ShellSettings.dnd = exportDndWas
        const ipcSpacingWas = ShellSettings.barSpacing
        root._check(ShellSettings._ipcSet("BARSPACING", "999") === "12"
                && ShellSettings.barSpacing === 12,
            "a mixed-case IPC write resolves and reports its clamped value")
        root._check(ShellSettings._persistence._reloading
                || JSON.parse(ShellSettings._persistence.lastSavedText || "{}").barSpacing === 12,
            "an IPC write of a slider setting is saved at once, not after the slider debounce a restart would cut short")
        ShellSettings._persistence.writeAllowed = false
        ShellSettings._readError = "Could not read settings.json. Existing data was left untouched."
        const unsavedReply = ShellSettings._ipcSet("barSpacing", "4")
        ShellSettings._readError = ""
        ShellSettings._persistence.writeAllowed = true
        root._check(unsavedReply.indexOf("error: 4 for this session only, not saved. Could not read settings.json") === 0
                && ShellSettings.barSpacing === 4,
            "an IPC write that cannot be saved still applies but says so, so the command exits non-zero (" + unsavedReply + ")")
        const ipcStore = ShellSettings._persistence
        const savedSpacing = ipcStore.lastSavedText
        const ipcTimeoutWas = ShellSettings.osdTimeout
        ipcStore.writePaused = true
        const pausedReply = ShellSettings._ipcSet("osdTimeout", "4321")
        root._check(pausedReply.startsWith("error: 4321") && ShellSettings.osdTimeout === 4321
                && ipcStore.lastSavedText === savedSpacing,
            "an IPC write reports a pending save while a migration backup blocks disk writes")
        ipcStore.writePaused = false
        root._check(ShellSettings._ipcSet("osdTimeout", "4321") === "4321"
                && JSON.parse(ipcStore.lastSavedText).osdTimeout === 4321,
            "retrying the same IPC setting acknowledges the write once the backup finishes")
        ShellSettings.osdTimeout = ipcTimeoutWas
        ShellSettings.barSpacing = ipcSpacingWas
        const ipcMotionWas = ShellSettings.reduceMotion
        root._check(ShellSettings._ipcSet("reduceMotion", "On") === "true" && ShellSettings.reduceMotion === true
                && ShellSettings._ipcSet("reduceMotion", "no") === "false" && ShellSettings.reduceMotion === false
                && ShellSettings._ipcSet("reduceMotion", "maybe").indexOf("error: 'maybe' is not valid") === 0
                && ShellSettings._ipcSet("barSpacing", "on").indexOf("error:") === 0,
            "an IPC write takes on/off and yes/no for a true|false setting, and only for one")
        ShellSettings.reduceMotion = ipcMotionWas

        const ipcLeftWas = ShellSettings.barWidgetOrderLeft
        const ipcCenterWas = ShellSettings.barWidgetOrderCenter
        const ipcRightWas = ShellSettings.barWidgetOrderRight
        const ipcOrderResult = ShellSettings._ipcSet(
            "BARWIDGETORDERCENTER", "clock,clock")
        const ipcOrder = ShellSettings.barWidgetOrderLeftKeys.concat(
            ShellSettings.barWidgetOrderCenterKeys,
            ShellSettings.barWidgetOrderRightKeys)
        root._check(ipcOrderResult === "windowTitle,clock"
                && ShellSettings.barWidgetLocate("clock").zone === "center",
            "a widget-order IPC write moves a key and restores center-default additions")
        root._check(ipcOrder.length === ShellSettings.barWidgetKeys.length
                && new Set(ipcOrder).size === ipcOrder.length,
            "a widget-order IPC write restores missing keys and removes duplicates")
        ShellSettings.setBarWidgetLayout(ipcLeftWas, ipcCenterWas, ipcRightWas)

        const trayHiddenWas = ShellSettings.trayHidden
        ShellSettings.trayHidden = ""
        ShellSettings.setTrayItemHidden("launcher", true)
        ShellSettings.setTrayItemHidden("chrome_status,1", true)
        root._check(ShellSettings.trayItemHidden("chrome_status,1")
                && ShellSettings.trayHiddenIds.length === 2
                && ShellSettings.setValue("trayHidden", ShellSettings.trayHidden),
            "a hidden tray id holding a comma round-trips and passes the schema")
        ShellSettings.setTrayItemHidden("launcher", false)
        root._check(!ShellSettings.trayItemHidden("launcher")
                && ShellSettings.trayHiddenIds.length === 1,
            "showing a tray item removes only that id")
        const discord = { id: "chrome_status_icon_1", title: "", tooltipTitle: "Discord" }
        const slack = { id: "chrome_status_icon_1", title: "", tooltipTitle: "Slack" }
        ShellSettings.setTrayItemHidden(ShellSettings.trayKey(discord), true)
        root._check(ShellSettings.trayItemHidden(ShellSettings.trayKey(discord))
                && !ShellSettings.trayItemHidden(ShellSettings.trayKey(slack))
                && ShellSettings.trayKey({ id: "nm-applet", tooltipTitle: "Network" }) === "nm-applet"
                && ShellSettings.trayKeyLabel(ShellSettings.trayKey(discord)) === "Discord"
                && ShellSettings.trayKeyLabel("nm-applet") === "nm-applet",
            "two Electron apps sharing Chromium's tray id hide one at a time, and read by name when not running")
        root._check(ShellSettings.trayAppName("[3] Element | Room") === "Element"
                && ShellSettings.trayAppName("(12) Signal") === "Signal"
                && ShellSettings.trayAppName("Slack - 2 new items") === "Slack"
                && ShellSettings.trayAppName("Element-Nightly") === "Element-Nightly"
                && ShellSettings.trayKey({ id: "chrome_status_icon_2", tooltipTitle: "[1] Element | General" })
                    === ShellSettings.trayKey({ id: "chrome_status_icon_2", tooltipTitle: "Element" }),
            "an Electron tray key keeps the app's name as its tooltip counts messages or follows the window title")
        ShellSettings.trayHidden = "chrome_status_icon_1"
        const hiddenBy19 = ShellSettings.trayItemHidden(ShellSettings.trayKey(discord))
            && ShellSettings.trayItemHidden(ShellSettings.trayKey(slack))
        ShellSettings.setTrayItemHidden(ShellSettings.trayKey(discord), false)
        root._check(hiddenBy19 && !ShellSettings.trayItemHidden(ShellSettings.trayKey(discord))
                && ShellSettings.trayHiddenIds.length === 0,
            "an Electron icon hidden under 1.9's bare key stays hidden after the update, and showing it ends that key")
        ShellSettings.trayHidden = trayHiddenWas

        root._check(ShellSettings.constraintOf("barShowClock") === "true|false",
            "a bool key states its constraint")
        root._check(ShellSettings.constraintOf("barSpacing") === "4..12 in steps of 4",
            "an int key states its range")
        root._check(ShellSettings.constraintOf("barGap") === "0..24 in steps of 4",
            "a stepped int key states its step")
        root._check(ShellSettings.constraintOf("baseTone") === "black|charcoal|graphite",
            "an enum key states its vocabulary")
        root._check(ShellSettings.constraintOf("noSuchSetting") === "",
            "an unknown key states no constraint")

        root._check(Hooks.events.indexOf("theme-changed") >= 0
                && Hooks.events.indexOf("../../evil") < 0,
            "hooks run only the event names they publish")
        root._check(!Hooks.has("theme-changed"),
            "a hook with no executable file is never reported active")
        Hooks.fire("theme-changed", ["#000000"])
        Hooks.fire("no-such-event", [])
        root._check(Hooks._runTimes.length === 0,
            "an unset hook spends no run budget rather than spawning")
        let hookRunsAllowed = 0
        for (let i = 0; i < Hooks.maxRunsPerSecond + 5; i++)
            if (Hooks._budgetAllows()) hookRunsAllowed++
        root._check(hookRunsAllowed === Hooks.maxRunsPerSecond,
            "an event storm stops at " + Hooks.maxRunsPerSecond + " hook runs a second")
        Hooks._runTimes = Array(Hooks.maxRunsPerSecond).fill(Date.now() + 3 * 3600 * 1000)
        root._check(Hooks._budgetAllows(),
            "hook runs stamped before the wall clock stepped back do not hold the budget")
        Hooks._runTimes = []

        const hooksPresentWas = Hooks._present
        const hooksFoundWas = Hooks._found
        const hooksDelayWas = Hooks._rescanDelayMs
        Hooks._present = { probe: true }
        const knownHooks = Hooks._present
        Hooks._found = { partial: true }
        Hooks._rescanDelayMs = 0
        Hooks._acceptScanResult(127, false)
        root._check(Hooks._present === knownHooks && Object.keys(Hooks._found).length === 0
                && Hooks._rescanDelayMs === Hooks._minRescanDelayMs,
            "a hook scanner that fails to start keeps known hooks, discards partial input, and retries")
        Hooks._acceptScanResult(1, false)
        root._check(Hooks._present === knownHooks
                && Hooks._rescanDelayMs === 2 * Hooks._minRescanDelayMs,
            "a nonzero hook scan exit backs off instead of disarming hooks")
        Hooks._rescanDelayMs = Hooks._maxRescanDelayMs
        Hooks._acceptScanResult(0, true)
        root._check(Hooks._present === knownHooks
                && Hooks._rescanDelayMs === Hooks._maxRescanDelayMs,
            "a truncated hook scan keeps its previous list and caps retry backoff")
        Hooks._found = { recovered: true }
        Hooks._acceptScanResult(0, false)
        root._check(Hooks.has("recovered") && !Hooks.has("probe")
                && Hooks._rescanDelayMs === 0 && Object.keys(Hooks._found).length === 0,
            "a successful hook scan replaces the known list and resets retry backoff")
        Hooks._acceptScanResult(0, false)
        root._check(Object.keys(Hooks._present).length === 0,
            "a successful empty hook scan still removes hooks that are gone")
        const startedWas = Hooks._startedFired
        Hooks._startedFired = false
        Hooks._acceptScanResult(1, false)
        const notOnFailure = !Hooks._startedFired
        Hooks._acceptScanResult(0, false)
        root._check(notOnFailure && Hooks._startedFired && Hooks.events.indexOf("started") >= 0,
            "the started hook is due after the first scan that succeeds, once a start")
        Hooks._startedFired = startedWas
        Hooks._present = hooksPresentWas
        Hooks._found = hooksFoundWas
        Hooks._rescanDelayMs = hooksDelayWas

        const supervised = supervisedProcessFactory.createObject(root, {
            superviseWhen: false,
            _gaveUp: true,
            _cooldown: true,
            _restartCount: 4
        })
        supervised.retry()
        root._check(!supervised.gaveUp && !supervised._cooldown
                && supervised._restartCount === 0 && !supervised.running,
            "a retired supervised process can retry from a clean backoff state")
        supervised.destroy()

        NotifWatch.conflict = "stale-daemon"
        NotifWatch.recheck()
        root._check(NotifWatch.conflict === "",
            "a notification-owner recheck that cannot ask the bus clears stale conflict state immediately")
        root._check(NotifWatch._sandboxed && !NotifWatch._checked,
            "a sandboxed shell does not report the desktop notification owner as a conflict")
        const ownerToolsWas = SystemTools._tools
        const ownerReadyWas = SystemTools.ready
        SystemTools._tools = Object.assign({}, ownerToolsWas, { busctl: true })
        SystemTools.ready = true
        NotifWatch._sandboxed = false
        NotifWatch.conflict = "mako"
        let ownerAlerts = 0
        const countOwnerAlert = () => ownerAlerts++
        NotifWatch.conflictChanged.connect(countOwnerAlert)
        NotifWatch.recheck()
        const ownerKept = NotifWatch._checked && NotifWatch.conflict === "mako" && ownerAlerts === 0
        NotifWatch.conflictChanged.disconnect(countOwnerAlert)
        NotifWatch._sandboxed = true
        SystemTools._tools = ownerToolsWas
        SystemTools.ready = ownerReadyWas
        NotifWatch.recheck()
        root._check(ownerKept && !NotifWatch._checked && NotifWatch.conflict === "",
            "a tool rescan keeps the known notification owner until the bus answers, so its alert does not fire again")
        NotifWatch.conflict = "mako"
        const ownedGeneration = NotifWatch._generation
        NotifWatch.owned()
        root._check(NotifWatch.conflict === "" && NotifWatch._checked && NotifWatch._generation > ownedGeneration,
            "a notification reaching Silere clears another daemon's conflict at once and ignores a check in flight")
        NotifWatch._checked = false
    }

    function _checksDisplayIdentityAndBluetoothDiscovery(): void {
        const scanAdapterWas = Bluetooth._scanAdapter
        const dockDisplay = { name: "DP-1", model: "Fixture display", serialNumber: "12345" }
        const reconnectedDisplay = Object.assign({}, dockDisplay, { name: "DP-3" })
        const otherDisplay = { name: "DP-1", model: "Other display", serialNumber: "67890" }
        const displayIdentityKey = Monitors.identity(dockDisplay)
        const quietPanel = { name: "eDP-1", model: "0x0a1b", serialNumber: "" }
        root._check(Monitors.identity(quietPanel, {}) === ""
                && Monitors.identity(quietPanel, { "eDP-1": "0x00001234" })
                    === Monitors.identity({ name: "eDP-9", model: "0x0a1b", serialNumber: "0x00001234" }, {})
                && Monitors.identity(dockDisplay, { "DP-1": "elsewhere" })
                    === Monitors.identity(Object.assign({}, dockDisplay, { serialNumber: "elsewhere" }), {})
                && Monitors.identity(dockDisplay, {}) === displayIdentityKey,
            "a screen takes the compositor's serial before Quickshell's, under the same key either would give")
        root._check(Monitors.screenForPreference("DP-1", displayIdentityKey, [otherDisplay, reconnectedDisplay]) === reconnectedDisplay,
            "a remembered display follows its physical identity when docking changes the connector name")
        root._check(Monitors.screenForPreference("DP-1", displayIdentityKey, [otherDisplay]) === null,
            "another known display on the old port does not inherit the missing display's preference")
        root._check(Monitors.uniqueIdentity(dockDisplay, [dockDisplay, reconnectedDisplay]) === ""
                && Monitors.screenForPreference("DP-1", displayIdentityKey, [dockDisplay, reconnectedDisplay]) === dockDisplay,
            "duplicate monitor identities use the explicit connector instead of guessing between identical displays")
        root._check(Monitors.identity({ model: "Fixture", serialNumber: "0" }) === ""
                && Monitors.identity({ model: "Fixture", serialNumber: "" }) === ""
                && Monitors.screenForPreference("DP-1", "", [otherDisplay]) === otherDisplay
                && Monitors.screenForPreference("", displayIdentityKey, [dockDisplay]) === null,
            "missing or placeholder monitor serials preserve existing connector-based preferences")
        const otherIdentityKey = Monitors.identity(otherDisplay)
        root._check(Monitors.overlayIdentityFor("DP-1", displayIdentityKey, true, [otherDisplay, reconnectedDisplay]) === otherIdentityKey
                && Monitors.overlayIdentityFor("DP-1", displayIdentityKey, false, [otherDisplay, reconnectedDisplay]) === displayIdentityKey
                && Monitors.overlayIdentityFor("DP-2", displayIdentityKey, true, [otherDisplay]) === ""
                && Monitors.overlayIdentityFor("DP-1", "", false, [otherDisplay]) === otherIdentityKey
                && Monitors.overlayIdentityFor("", displayIdentityKey, false, [otherDisplay]) === "",
            "a changed popup monitor name re-reads its identity from that screen, while a screen change keeps the identity")
        const monitorLoadedWas = ShellSettings._loaded
        Monitors._rebindOverlayIdentity = false
        ShellSettings._loaded = false
        Monitors.rememberOverlay()
        const firstLoadRebinds = Monitors._rebindOverlayIdentity
        ShellSettings._loaded = true
        Monitors.rememberOverlay()
        root._check(!firstLoadRebinds && Monitors._rebindOverlayIdentity,
            "the first settings load keeps a saved popup monitor identity, and a later name change re-reads it")
        Monitors._rebindOverlayIdentity = false
        Monitors.selectOverlay(ShellSettings.overlayMonitor)
        root._check(Monitors._rebindOverlayIdentity,
            "choosing the popup monitor's own connector again re-reads its identity")
        Monitors._rebindOverlayIdentity = false
        ShellSettings._loaded = monitorLoadedWas
        root._check(Object.keys(Monitors.identityMap("malformed")).length === 0
                && Object.keys(Monitors.identityMap('{"DP-1":42}')).length === 0
                && Monitors.identityMap(JSON.stringify({ "DP-1": displayIdentityKey }))["DP-1"] === displayIdentityKey,
            "display identity metadata rejects malformed input and preserves valid mappings")
        const scanRequestedWas = Bluetooth._scanRequested
        const firstRadio = { enabled: true, discovering: false }
        const secondRadio = { enabled: true, discovering: false }
        Bluetooth._scanAdapter = null
        Bluetooth._scanRequested = true
        Bluetooth._syncDiscovery(firstRadio)
        root._check(firstRadio.discovering && Bluetooth._scanAdapter === firstRadio,
            "opening Bluetooth discovery starts the requested adapter")
        Bluetooth._syncDiscovery(secondRadio)
        root._check(!firstRadio.discovering && secondRadio.discovering
                && Bluetooth._scanAdapter === secondRadio,
            "Bluetooth discovery follows an adapter change even when both adapters are enabled")
        Bluetooth._syncDiscovery(null)
        root._check(!secondRadio.discovering && Bluetooth._scanAdapter === null,
            "losing an adapter releases its discovery session")
        Bluetooth._syncDiscovery(secondRadio)
        root._check(secondRadio.discovering,
            "a requested Bluetooth scan recovers when its adapter returns")
        secondRadio.enabled = false
        Bluetooth._syncDiscovery(secondRadio)
        root._check(!secondRadio.discovering && Bluetooth._scanAdapter === null,
            "disabling a Bluetooth adapter stops its discovery session")
        Bluetooth._scanRequested = false
        const otherOwnerRadio = { enabled: true, discovering: true }
        Bluetooth._syncDiscovery(otherOwnerRadio)
        root._check(otherOwnerRadio.discovering,
            "an idle Bluetooth picker leaves another owner's discovery untouched")
        Bluetooth._scanRequested = true
        Bluetooth._syncDiscovery(otherOwnerRadio)
        root._check(otherOwnerRadio.discovering && Bluetooth._scanAdapter === null,
            "opening the Bluetooth picker does not claim another owner's discovery")
        Bluetooth._scanRequested = false
        Bluetooth._syncDiscovery(otherOwnerRadio)
        root._check(otherOwnerRadio.discovering,
            "closing the Bluetooth picker leaves another owner's discovery running")
        // BlueZ answers a start a round trip later: the write lands only when the fixture says so
        const slowRadio = { enabled: true, _on: false, _asked: null,
            get discovering() { return this._on }, set discovering(v) { this._asked = v },
            land() { if (this._asked !== null) this._on = this._asked; this._asked = null } }
        Bluetooth._scanAdapter = null
        Bluetooth._scanRequested = true
        Bluetooth._syncDiscovery(slowRadio)
        Bluetooth._scanRequested = false
        Bluetooth._syncDiscovery(slowRadio)
        slowRadio.land()
        Bluetooth._syncDiscovery(slowRadio)
        slowRadio.land()
        root._check(!slowRadio.discovering && Bluetooth._scanAdapter === null && Bluetooth._scanStarting === null,
            "a Bluetooth picker closed before its discovery start lands still stops that discovery")
        const deferredRadio = () => {
            const listeners = []
            return { enabled: true, _on: false, _asked: null,
                discoveringChanged: {
                    connect(callback) { listeners.push(callback) },
                    disconnect(callback) {
                        const at = listeners.indexOf(callback)
                        if (at >= 0) listeners.splice(at, 1)
                    }
                },
                get discovering() { return this._on },
                set discovering(value) { this._asked = value },
                land() {
                    if (this._asked === null) return
                    const changed = this._on !== this._asked
                    this._on = this._asked
                    this._asked = null
                    if (changed) for (const listener of listeners.slice()) listener()
                },
                get listeners() { return listeners.length }
            }
        }
        const delayed = deferredRadio()
        const replacement = { enabled: true, discovering: false }
        Bluetooth._scanRequested = true
        Bluetooth._syncDiscovery(delayed)
        Bluetooth._syncDiscovery(replacement)
        delayed.land()
        delayed.land()
        root._check(!delayed.discovering && replacement.discovering && delayed.listeners === 0,
            "switching controllers before a Bluetooth scan starts releases the old controller's late scan")
        const returning = deferredRadio()
        Bluetooth._syncDiscovery(returning)
        Bluetooth._syncDiscovery(replacement)
        Bluetooth._syncDiscovery(returning)
        returning.land()
        root._check(returning.discovering && !replacement.discovering && returning.listeners === 0,
            "reselecting a controller before its scan starts preserves the newly requested scan")
        Bluetooth._scanRequested = false
        Bluetooth._syncDiscovery(returning)
        returning.land()
        const lost = deferredRadio()
        Bluetooth._scanRequested = true
        Bluetooth._syncDiscovery(lost)
        Bluetooth._syncDiscovery(null)
        lost.land()
        lost.land()
        root._check(!lost.discovering && lost.listeners === 0 && Bluetooth._scanStarting === null
                && Bluetooth._deferredScanStops.length === 0,
            "losing the selected controller before discovery starts still releases its late scan")
        const silent = deferredRadio()
        Bluetooth._syncDiscovery(silent)
        Bluetooth._syncDiscovery(replacement)
        Bluetooth._syncDiscovery(silent)
        Bluetooth._syncDiscovery(replacement)
        root._check(silent.listeners === 1 && Bluetooth._deferredScanStops.length === 1,
            "repeated switches while a controller stays silent retain only one cleanup watcher")
        Bluetooth._releaseMissingAdapter()
        root._check(silent.listeners === 0 && Bluetooth._deferredScanStops.length === 0,
            "a vanished Bluetooth controller releases a cleanup watcher even without a final discovery signal")
        Bluetooth._scanRequested = false
        Bluetooth._syncDiscovery(replacement)
        Bluetooth._scanAdapter = scanAdapterWas
        Bluetooth._scanRequested = scanRequestedWas
    }

    function _checksBluetoothBrightnessAndHookQueue(): void {
        root._check(Bluetooth._toggleStep(true, false, false) === "unblock"
                && Bluetooth._toggleStep(true, true, false) === ""
                && Bluetooth._toggleStep(false, false, false) === "on"
                && Bluetooth._toggleStep(false, false, true) === "off",
            "the bluetooth toggle lifts a soft rfkill block and leaves a hardware switch alone")

        root._check(!Bluetooth.hardBlockedFor("hci0\t0\nhci1\t1\n", "hci0")
                && Bluetooth.hardBlockedFor("hci0\t0\nhci1\t1\n", "hci1"),
            "a blocked Bluetooth controller does not disable another controller's toggle")
        root._check(!Bluetooth.hardBlockedFor("ideapad_bluetooth\t1\nhci0\t0\n", "hci0")
                && !Bluetooth.hardBlockedFor("hci0\t0\nideapad_bluetooth\t1\n", "hci0"),
            "a controller's own rfkill state takes priority over a platform switch in any order")
        root._check(Bluetooth.hardBlockedFor("ideapad_bluetooth\t1\nhci1\t0\n", "hci0")
                && !Bluetooth.hardBlockedFor("hci1\t1\n", "hci0"),
            "drivers without a controller switch fall back to platform switches, not other radios")
        root._check(!Bluetooth.hardBlockedFor("hci0\tinvalid\n\t1\nmalformed\n", "hci0")
                && !Bluetooth.hardBlockedFor("", "hci0"),
            "missing or malformed rfkill readings cannot invent a hardware block")

        const maxPairWaitMs = Bluetooth._attemptGuardMs
            * (Bluetooth._maxPairGuardExtensions + 1)
        root._check(Bluetooth._pairableTimeoutSec * 1000 > maxPairWaitMs,
            "Bluetooth pairability outlasts every allowed passkey guard extension")
        root._check(Bluetooth._extendAttemptGuard("pair", true, 0,
                    Bluetooth._maxPairGuardExtensions - 1)
                && !Bluetooth._extendAttemptGuard("pair", true, 0,
                    Bluetooth._maxPairGuardExtensions)
                && !Bluetooth._extendAttemptGuard("pair", false, 0, 0),
            "passkey pairing extends only while progressing and within its bounded limit")
        const closedAdapter = { pairable: false, pairableTimeout: 0 }
        Bluetooth._armPairable(closedAdapter)
        root._check(closedAdapter.pairable
                && closedAdapter.pairableTimeout === Bluetooth._pairableTimeoutSec,
            "a pairing attempt opens a bounded adapter pairing window")
        Bluetooth._restorePairable()
        root._check(!closedAdapter.pairable && closedAdapter.pairableTimeout === 0,
            "a completed pairing attempt restores the pairing window it changed")
        const openAdapter = { pairable: true, pairableTimeout: 120 }
        Bluetooth._armPairable(openAdapter)
        Bluetooth._restorePairable()
        root._check(openAdapter.pairable && openAdapter.pairableTimeout === 120,
            "pairing preserves an adapter another owner already made pairable")

        root._check(Bluetooth.deviceGlyph("audio-headset") === Bluetooth.deviceGlyph("audio-headphones"),
            "bluetooth glyphs group headsets with headphones")
        root._check(Bluetooth.deviceGlyph("input-mouse") !== Bluetooth.deviceGlyph("input-keyboard"),
            "bluetooth glyphs separate a pointer from a keyboard")
        root._check(Bluetooth.deviceGlyph("") === Bluetooth.deviceGlyph("unknown-device")
                && Bluetooth.deviceGlyph("").length > 0,
            "an unrecognised bluetooth device falls back to one generic glyph")
        root._check(Bluetooth.deviceGlyph("audio-card") === Bluetooth.deviceGlyph("speaker")
                && Bluetooth.deviceGlyph("audio-card") !== Bluetooth.deviceGlyph("audio-headphones"),
            "bluetooth glyphs read BlueZ's audio-card as a speaker, not headphones")
        root._check(Bluetooth.deviceGlyph("input-gaming") !== Bluetooth.deviceGlyph("unknown-device"),
            "a bluetooth controller gets its own glyph")
        root._check(Bluetooth.deviceGlyph("audio-headphones") === Bluetooth.deviceGlyph("audio-tape"),
            "an unlisted bluetooth audio device still reads as audio")
        root._check(Bluetooth.deviceGlyph("input-tablet") !== Bluetooth.deviceGlyph("phone"),
            "a bluetooth tablet is not read as a phone")
        const node = (n, d, ff, ic) => ({ name: n, description: d,
            properties: { "device.form-factor": ff, "device.icon-name": ic } })
        root._check(Audio.deviceClass(node("alsa_output.pci", "Speakers", "", "")) === "speaker"
                && Audio.deviceClass(node("alsa_output.usb", "Headset", "headset", "")) === "headset"
                && Audio.deviceClass(node("alsa_output.usb", "Dock", "", "audio-speakers")) === "speaker"
                && Audio.deviceClass(null) === "",
            "an audio sink is classed on what it states about itself")
        root._check(Audio.deviceClass(node("bluez_output.AA_BB.1", "Anything", "speaker", "")) === "speaker",
            "a bluetooth sink that states a form factor is believed over its bluez name")
        root._check(Audio.deviceClass(node("bluez_output.AA_BB.1", "Headset", "", "")) === "headset",
            "a bluetooth sink BlueZ cannot place still reads as a headset")
        const comboSink = { name: "combined", description: "Combined Headphones",
            properties: { "node.virtual": true, "node.group": "combine-1" } }
        const comboFeed = { isStream: true, properties: { "node.virtual": true, "node.group": "combine-1" } }
        const comboBuds = { name: "bluez_output.AA_BB.1", description: "Buds", isStream: false, properties: {} }
        const comboSpeakers = { name: "alsa_output.pci", description: "Analog Stereo", isStream: false,
            properties: { "device.api": "alsa" } }
        root._check(Audio.deviceClass(comboSink, []) === "speaker"
                && Audio.deviceClass(comboSink, [{ source: comboFeed, target: comboSpeakers }]) === "speaker"
                && Audio.deviceClass(comboSink, [{ source: comboFeed, target: comboBuds }]) === "headset",
            "a virtual sink is classed by the device it feeds, not by the name its config gave it")
        const loneSink = { name: "eq", properties: { "node.virtual": true } }
        root._check(Audio.feedsNothing(comboSink, [])
                && !Audio.feedsNothing(comboSink, [{ source: comboFeed, target: comboSpeakers }])
                && !Audio.feedsNothing(comboSpeakers, [])
                && !Audio.feedsNothing(loneSink, []),
            "only a virtual sink with visible routing and no link is said to reach no device")
        root._check(Audio.isAppStream({ "application.name": "Spotify" })
                && Audio.isAppStream({ "application.process.binary": "zen-bin" })
                && !Audio.isAppStream({ "media.name": "Combined Headphones output",
                    "node.name": "output.combined_bluez_output.X.1" })
                && !Audio.isAppStream({})
                && !Audio.isAppStream(null),
            "a stream with no application behind it is routing, not an app")
        root._check(Bluetooth.deviceGlyph("video-display") !== Bluetooth.deviceGlyph("unknown-device")
                && Bluetooth.deviceGlyph("printer") !== Bluetooth.deviceGlyph("unknown-device")
                && Bluetooth.deviceGlyph("camera-photo") !== Bluetooth.deviceGlyph("unknown-device")
                && Bluetooth.deviceGlyph("multimedia-player") !== Bluetooth.deviceGlyph("unknown-device"),
            "less common bluetooth device types still resolve a glyph")

        root._check(Bluetooth._attemptOutcome("pair", true, true, true, true, 0) === ""
                && Bluetooth._attemptOutcome("pair", true, false, true, true, 0) === "",
            "a paired device waits for the BlueZ Pair reply before the connection handoff")
        root._check(Bluetooth._attemptOutcome("pair", true, false, true, false, 0) === "ok",
            "a paired device settles a pair attempt as success")
        root._check(Bluetooth._attemptOutcome("pair", true, false, false, true, 0) === "",
            "a pair attempt still pairing stays in progress")
        root._check(Bluetooth._attemptOutcome("pair", true, false, false, false, 0) === "failed",
            "a started pair attempt that dropped back to idle reports failure")
        root._check(Bluetooth._attemptOutcome("pair", false, false, false, false, 0) === "",
            "a pair attempt BlueZ has not moved yet is not called a failure")
        root._check(Bluetooth._attemptOutcome("connect", true, true, false, false, 0) === "ok",
            "a connected device settles a connect attempt as success")
        root._check(Bluetooth._extendAttemptGuard("connect", false,
                Bt.BluetoothDeviceState.Connecting, 0)
                && Bluetooth._extendAttemptGuard("connect", false,
                    Bt.BluetoothDeviceState.Connecting, 1)
                && !Bluetooth._extendAttemptGuard("connect", false,
                    Bt.BluetoothDeviceState.Connecting, 2)
                && !Bluetooth._extendAttemptGuard("connect", false, 0, 0),
            "a connecting Bluetooth device gets bounded extra time before failing")

        const retiredNotification = {
            transient: false, tracked: true,
            appName: "Probe", appIcon: "", desktopEntry: "",
            summary: "Retire me", body: "", urgency: 1,
            expire() { this.reason = "expired"; this.tracked = false }
        }
        Notifications._times = { "61": 3000 }
        Notifications.list = [{
            notification: retiredNotification, id: 61, time: 3000
        }]
        Notifications._retireActiveNotifications()
        root._check(Notifications.activeCount === 0 && !retiredNotification.tracked
                && retiredNotification.reason === "expired",
            "disabling popups retires cards as expired instead of leaving timerless notifications")
        root._check(Notifications.historyCount === 1,
            "a notification retired with the popup window remains in history")
        Notifications.clearHistory()

        const dndCards = [
            { urgency: 1, expireTimeout: -1, summary: "Timed" },
            { urgency: 2, expireTimeout: -1, summary: "Critical" },
            { urgency: 1, expireTimeout: 0, summary: "Resident" },
            { urgency: 1, expireTimeout: 5000, summary: "Being answered" },
            { urgency: 1, expireTimeout: -1, summary: "Shown" }
        ]
        for (const n of dndCards) Object.assign(n, { transient: false, tracked: true, appName: "Probe", appIcon: "",
            desktopEntry: "", body: "", expire() { this.reason = "expired"; this.tracked = false } })
        const dndWas = ShellSettings.dnd
        const replyingWas = Notifications.replyingId
        ShellSettings.dnd = false
        Notifications.list = dndCards.map((n, i) => ({ notification: n, id: 71 + i, time: Date.now() }))
        Notifications.replyingId = 74
        const dndSeenWas = Notifications._seen
        Notifications._seen = ({ "75": true })
        const dndMissedWas = Notifications.missedCount
        ShellSettings.dnd = true
        root._check(Notifications.activeCount === 3 && dndCards[0].reason === "expired"
                && dndCards.slice(1, 4).every(n => n.tracked) && dndCards[4].reason === "expired",
            "turning on do not disturb retires the cards that would time out anyway; critical, resident and answered ones stay")
        root._check(MenuState.recentActive || Notifications.missedCount === dndMissedWas + 1,
            "a card do not disturb retires before it was ever shown counts as missed; one already shown does not")
        Notifications.missedCount = dndMissedWas
        Notifications._seen = dndSeenWas
        {
            // what is still timed after the idle edge (cards behind the more chip load as the shown ones file) goes too
            const idleCards = [
                { urgency: 1, expireTimeout: -1, summary: "Behind the chip" },
                { urgency: 1, expireTimeout: 0, summary: "Resident" },
                { urgency: 2, expireTimeout: -1, summary: "Critical" },
                { urgency: 2, expireTimeout: 5000, summary: "Timed critical" },
                { urgency: 1, expireTimeout: -1, summary: "Read before leaving" }
            ]
            for (const n of idleCards) Object.assign(n, { transient: false, tracked: true, appName: "Probe",
                appIcon: "", desktopEntry: "", body: "", expire() { this.reason = "expired"; this.tracked = false } })
            const listBefore = Notifications.list
            const timesBefore = Notifications._times
            Notifications._times = ({})
            // the last came before the last input: you were there for it
            Notifications.list = idleCards.map((n, i) => ({ notification: n, id: 81 + i,
                time: i === 4 ? Date.now() - (Idle.idleSeconds + 100) * 1000 : Date.now() }))
            const idleMissedWas = Notifications.missedCount
            Notifications._retireAtIdle(false)
            const untouchedAwake = Notifications.activeCount === 5
            Notifications._retireAtIdle(true)
            root._check(untouchedAwake && Notifications.activeCount === 2 && idleCards[0].reason === "expired"
                    && idleCards[3].reason === "expired" && idleCards[4].reason === "expired"
                    && idleCards[1].tracked && idleCards[2].tracked
                    && (MenuState.recentActive || Notifications.missedCount === idleMissedWas + 2),
                "timed cards still up once the idle edge settles are filed, as missed if they came after the last input")
            Notifications.missedCount = idleMissedWas
            Notifications._times = timesBefore
            Notifications.list = listBefore
        }
        Notifications.replyingId = replyingWas
        ShellSettings.dnd = dndWas
        Notifications.list = []
        Notifications.clearHistory()

        const privateCards = [
            { transient: false, tracked: true, resident: true, urgency: 2,
                appName: "Probe", appIcon: "", desktopEntry: "",
                summary: "Persistent critical card", body: "Private content" },
            { transient: false, tracked: true, hasInlineReply: true, urgency: 1,
                appName: "Probe", appIcon: "", desktopEntry: "",
                summary: "Reply card", body: "Private conversation" }
        ]
        for (const n of privateCards) n.expire = function() { this.reason = "expired"; this.tracked = false }
        Notifications.list = privateCards.map((n, i) => ({ notification: n, id: 63 + i, time: Date.now() }))
        Notifications.presentationMode = true
        root._check(Notifications.activeCount === 0 && privateCards.every(n => !n.tracked && n.reason === "expired")
                && Notifications.historyCount === 2,
            "presentation mode untracks persistent critical and inline-reply cards while archiving their history")
        Notifications.presentationMode = false
        root._check(Notifications.activeCount === 0 && Notifications.historyCount === 2,
            "ending privacy keeps retired cards in history without replaying their content")
        Notifications.clearHistory()

        const displayIdentity = "a".repeat(64)
        const ddcRows = DisplayBrightness.parseDisplays("card1-DP-1\t7\t" + displayIdentity + "\t20\t80\n"
            + "card1-HDMI-A-1\t9\t" + displayIdentity + "\t101\t100\n"
            + "card1-DP-2\t7\tinvalid\t20\t100\n")
        root._check(ddcRows.length === 1 && ddcRows[0].percent === 25 && ddcRows[0].maximum === 80
                && ddcRows[0].key === "card1-DP-1:" + displayIdentity,
            "external display parsing normalizes non-100 ranges and rejects invalid identities and levels")
        const silentRow = DisplayBrightness.parseDisplays("card1-DP-3\t8\t" + displayIdentity + "\t-2\t100\n")
        root._check(silentRow.length === 1 && silentRow[0].unreadable && silentRow[0].percent === -1
                && !ddcRows[0].unreadable,
            "a display that answered on none of its buses parses as an unreadable row")
        const namedRow = DisplayBrightness.parseDisplays("card2-DP-1\t3\t" + displayIdentity + "\t20\t80\n",
            [{ name: "eDP-1", model: "0x9a2b" }, { name: "DP-1", model: "DELL U2723QE" }])
        root._check(namedRow.length === 1 && namedRow[0].label === "DELL U2723QE · DP-1" && ddcRows[0].label === "DP-1",
            "an external display is named by its screen's model and port, and by its port when no screen shows it")

        const previewToolsWas = SystemTools._tools
        const previewDdcWas = ShellSettings.ddcBrightnessEnabled
        SystemTools._tools = Object.assign({}, previewToolsWas, { busctl: true, ddcutil: true, timeout: true })
        ShellSettings.ddcBrightnessEnabled = true
        const liveOffer = KeyboardBrightness.toolAvailable && DisplayBrightness.supported && DisplayBrightness.available
        SystemTools.preview = true
        root._check(liveOffer && !KeyboardBrightness.toolAvailable && !KeyboardBrightness.ready
                && !DisplayBrightness.supported && !DisplayBrightness.available,
            "the preview offers no keyboard light or external brightness control it would refuse to write")
        SystemTools.preview = false
        ShellSettings.ddcBrightnessEnabled = previewDdcWas
        SystemTools._tools = previewToolsWas

        const scanWas = { displays: DisplayBrightness.displays, values: DisplayBrightness.values,
            queued: DisplayBrightness._queued, error: DisplayBrightness._scanError,
            lastScan: DisplayBrightness._lastScan, pending: DisplayBrightness._refreshPending }
        const partialKey = "card1-DP-1:" + displayIdentity
        const partialRead = "card1-DP-1\t7\t" + displayIdentity + "\t20\t80\ncard1-DP-2\t8"
        DisplayBrightness.displays = []
        DisplayBrightness.values = ({})
        DisplayBrightness._queued = ({ [partialKey]: 65 })
        const settleWas = DisplayBrightness._settleRetried
        DisplayBrightness._settleRetried = false
        DisplayBrightness._acceptScanResult(DisplayBrightness._generation, 0, true, partialRead)
        root._check(DisplayBrightness.displays.length === 1 && DisplayBrightness.levelFor(partialKey) === 65
                && DisplayBrightness._scanError.length === 0 && DisplayBrightness._settleRetried,
            "a first incomplete brightness scan shows the displays that answered and reads again before it warns")
        // the second read fails as well
        DisplayBrightness._acceptScanResult(DisplayBrightness._generation, 0, true, partialRead)
        DisplayBrightness._settleRetried = settleWas
        root._check(DisplayBrightness.displays.length === 1
                && DisplayBrightness.levelFor(partialKey) === 65
                && DisplayBrightness._scanError.length > 0 && DisplayBrightness._lastScan === 0,
            "an incomplete brightness scan preserves completed displays and queued levels without claiming success")
        const partialDisplays = DisplayBrightness.displays
        DisplayBrightness._acceptScanResult(DisplayBrightness._generation, 1, false, "")
        root._check(DisplayBrightness.displays === partialDisplays && DisplayBrightness.levelFor(partialKey) === 65,
            "a failed brightness scan with no completed readings preserves the last usable controls")
        DisplayBrightness._acceptScanResult(DisplayBrightness._generation - 1, 0, true, partialRead)
        root._check(DisplayBrightness.displays === partialDisplays && DisplayBrightness._refreshPending,
            "an invalidated partial brightness scan cannot restore obsolete displays")
        DisplayBrightness._queued = ({})
        DisplayBrightness._acceptScanResult(DisplayBrightness._generation, 0, false, partialRead)
        root._check(DisplayBrightness.levelFor(partialKey) === 25
                && DisplayBrightness._scanError === "" && DisplayBrightness._lastScan > 0,
            "a complete brightness scan restores measured values and clears the incomplete-scan warning")
        DisplayBrightness.displays = scanWas.displays
        DisplayBrightness.values = scanWas.values
        DisplayBrightness._queued = scanWas.queued
        DisplayBrightness._scanError = scanWas.error
        DisplayBrightness._lastScan = scanWas.lastScan
        DisplayBrightness._refreshPending = scanWas.pending

        Hooks._queued = ({})
        Hooks._queueOrder = []
        Hooks._queue("workspace-changed", ["/hooks/workspace-changed", "1"])
        Hooks._queue("notification", ["/hooks/notification", "Probe"])
        Hooks._queue("workspace-changed", ["/hooks/workspace-changed", "5"])
        root._check(Hooks._queueOrder.length === 2
                && Hooks._queueOrder[0] === "workspace-changed"
                && Hooks._queued["workspace-changed"][1] === "5",
            "a hook waiting on a busy runner keeps its place and takes the newest arguments")
        Hooks._queued = ({})
        Hooks._queueOrder = []
        const freeBy = Date.now() + 5000
        while (Hooks._runners.some(runner => runner.running) && Date.now() < freeBy) discoveryClock.wait(10)
        const budgetPresentWas = Hooks._present
        const budgetTimesWas = Hooks._runTimes
        Hooks._present = { "dnd-changed": true, "notification": true }
        Hooks._runTimes = Array(Hooks.maxRunsPerSecond).fill(Date.now())
        Hooks.fire("dnd-changed", ["on"])
        Hooks.fire("notification", ["Probe"])
        root._check(Hooks._queueOrder.length === 1 && Hooks._queued["dnd-changed"] !== undefined
                && Hooks._drainLater.running,
            "a state hook refused by a notification flood runs once the flood passes, a notification does not")
        Hooks._runTimes = []
        Hooks.fire("dnd-changed", ["off"])
        root._check(Hooks._queueOrder.length === 0 && Hooks._queued["dnd-changed"] === undefined,
            "a state hook allowed again takes its refused copy with it, so no run on stale arguments follows")
        Hooks._drainLater.stop()
        Hooks._queued = ({})
        Hooks._queueOrder = []
        Hooks._present = budgetPresentWas
        Hooks._runTimes = budgetTimesWas

    }

    function _runProcessChecks(): void {
        const resultProbe = boundedProcessFactory.createObject(root)
        root._check(resultProbe.completedSuccessfully(0)
                && !resultProbe.completedSuccessfully(1)
                && !resultProbe.completedSuccessfully(127),
            "bounded process success requires a clean zero exit")
        resultProbe.timedOut = true
        root._check(!resultProbe.completedSuccessfully(0)
                && !resultProbe.completedSuccessfully(1),
            "timed-out bounded processes reject every exit status")
        resultProbe.destroy()
        root._timeoutProbe = boundedProcessFactory.createObject(root, {
            command: ["bash", "-c", "trap 'exit 0' TERM; while :; do sleep 0.02; done"],
            timeoutMs: 80
        })
        let timeoutSeen = false
        root._timeoutProbe.timeoutReached.connect(function() {
            root._check(root._timeoutProbe.timedOut,
                "bounded process records its timeout")
            timeoutSeen = true
        })
        root._timeoutProbe.exited.connect(function(code) {
            if (!timeoutSeen) return
            root._check(code === 0 && !root._timeoutProbe.completedSuccessfully(code),
                "a helper exiting zero after its timeout never reports successful completion")
            root._check(!root._timeoutProbe.running,
                "bounded process stops a wedged helper")
            root._timeoutProbe.destroy()
            root._timeoutProbe = null
            Qt.callLater(root._runKillEscalationCheck)
        })
        root._timeoutProbe.running = true
    }

    // Process has no signal() and running = false is only a SIGTERM, so a child that traps it
    // outlives its own timeout and holds a runner slot for good unless the pid is killed
    function _runKillEscalationCheck(): void {
        root._killProbe = boundedProcessFactory.createObject(root, {
            command: ["bash", "-c",
                '(trap \'\' TERM; sleep 30) & echo $! > "$1"; '
                    + 'trap \'\' TERM; sleep 30',
                "silere-bounded-probe", root._orphanPidFile],
            timeoutMs: 80
        })
        const startedAt = Date.now()
        let refused = false
        root._killProbe.timeoutReached.connect(function() {
            refused = root._killProbe.running
        })
        root._killProbe.exited.connect(function() {
            root._check(refused,
                "a helper that traps SIGTERM survives the timeout's polite stop")
            root._check(Date.now() - startedAt < 10000,
                "a helper that traps SIGTERM is still killed outright")
            root._killProbe.destroy()
            root._killProbe = null
            _orphanSettle.restart()
        })
        root._killProbe.running = true
    }

    // the wrapper and its descendant fall in the same kill pass, so let that pass drain
    Timer {
        id: _orphanSettle
        interval: 400
        onTriggered: {
            root._orphanCheck = processFactory.createObject(root, {
                command: ["bash", "-c",
                    // a killed orphan re-parents to a PID 1 that may never reap it, and its
                    // /proc entry outlives it as a zombie
                    'read -r orphan < "$1" || exit 1; [ -n "$orphan" ] || exit 1; '
                        + 'IFS= read -r line 2>/dev/null < "/proc/$orphan/stat" || exit 0; '
                        + 'line=${line##*) }; [ "${line%% *}" = Z ]',
                    "silere-bounded-check", root._orphanPidFile]
            })
            root._orphanCheck.exited.connect(function(code) {
                root._check(code === 0,
                    "a bounded process terminates descendants with its wrapper")
                root._orphanCheck.destroy()
                root._orphanCheck = null
                Qt.callLater(root._runMissingBinaryCheck)
            })
            root._orphanCheck.running = true
        }
    }

    // Quickshell emits no exited for a binary that fails to start
    function _runMissingBinaryCheck(): void {
        root._missingProbe = boundedProcessFactory.createObject(root, {
            command: ["/nonexistent/silere-probe-binary"]
        })
        root._missingSupervised = supervisedProcessFactory.createObject(root, {
            command: ["/nonexistent/silere-probe-binary"]
        })
        root._missingProbe.exited.connect(function(code) { root._missingExit = code })
        root._missingProbe.running = true
        root._missingSupervised.superviseWhen = true
        _missingSettle.restart()
    }

    Timer {
        id: _missingSettle
        interval: 500
        onTriggered: {
            root._check(root._missingExit === 127 && !root._missingProbe.running,
                "a bounded process whose binary is missing still reports an exit")
            root._missingProbe.destroy()
            root._missingProbe = null
            root._check(root._missingSupervised.gaveUp && !root._missingSupervised.running,
                "a supervised process whose binary is missing gives up instead of wedging")
            root._missingSupervised.superviseWhen = false
            root._missingSupervised.destroy()
            root._missingSupervised = null
            Qt.callLater(root._runChainedSpawnCheck)
        }
    }

    // Process signals exited before the next run's runningChanged, so a command chained from exited
    // must not inherit the finished run's exit
    function _runChainedSpawnCheck(): void {
        const chained = boundedProcessFactory.createObject(root, { command: ["true"] })
        const codes = []
        let settled = false
        chained.exited.connect(function(code) {
            codes.push(code)
            if (codes.length === 1) chained.exec(["/nonexistent/silere-probe-binary"])
        })
        chained.runningChanged.connect(function() {
            if (codes.length === 0 || chained.running || settled) return
            settled = true
            Qt.callLater(function() {
                root._check(codes.length === 2 && codes[0] === 0 && codes[1] === 127,
                    "a bounded process chained from exited still reports its spawn failure")
                chained.destroy()
                root._runChainedDeadlineCheck()
            })
        })
        chained.running = true
    }

    // a run chained from exited never sees running fall, so a timeout bound to running alone
    // kept the finished run's deadline: the second 0.6 s run here was cut off 0.4 s in
    function _runChainedDeadlineCheck(): void {
        const chained = boundedProcessFactory.createObject(root, {
            command: ["sleep", "0.6"], timeoutMs: 1000
        })
        let runs = 0
        chained.exited.connect(function(code) {
            runs++
            if (runs === 1) { chained.running = true; return }
            const complete = chained.completedSuccessfully(code)
            Qt.callLater(function() {
                root._check(complete, "a bounded process chained from exited gets a deadline of its own")
                chained.destroy()
                root._runChainedSupervisedCheck()
            })
        })
        chained.running = true
    }

    function _runChainedSupervisedCheck(): void {
        const chained = supervisedProcessFactory.createObject(root, {
            command: ["true"], restartDelay: 60000, superviseWhen: true
        })
        let exits = 0
        let settled = false
        chained.exited.connect(function() {
            exits++
            if (exits === 1) chained.exec(["/nonexistent/silere-probe-binary"])
        })
        chained.runningChanged.connect(function() {
            if (exits === 0 || chained.running || settled) return
            settled = true
            Qt.callLater(function() {
                root._check(exits === 1 && chained.gaveUp,
                    "a supervised process chained from exited gives up when that command cannot start")
                chained.superviseWhen = false
                chained.destroy()
                root._next()
            })
        })
    }
}
