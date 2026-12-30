pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    // gates the scan, not the rows: the picker unloads this list once its fold ends, and until then it is on screen
    property bool open: false
    property real tallest: 7 * Metrics.choiceRowH
    property real lastRowRadius: 0
    // a list with a place of its own is as tall as that place: what is not a network stands at its foot
    property real floorHeight: 0
    default property alias footRows: _footRows.data

    width: parent ? parent.width : 0
    implicitHeight: Math.max(root.floorHeight, _col.implicitHeight + _foot.implicitHeight)
    HoverHandler { id: _over }

    property string _selected: ""
    // held here, not in the delegate: a recycled row would lose it
    property string _passwordDraft: ""
    property bool _passwordVisible: false
    property string _askedFor: ""
    // an enterprise or WEP network is set up there: the shell has no way to collect those credentials
    readonly property bool _canSetUp: Settings.networkSettingsCommand.length > 0
    property alias _networks: _list.rows
    readonly property ArmConfirm _confirm: ArmConfirm {}

    // Escape from the password row's buttons, where the field's own Escape does not reach
    function cancelPassword(): bool {
        if (root._selected === "" && !_hidden.naming) return false
        root._selected = ""
        _hidden.naming = false
        return true
    }

    // the typed name becomes a row, which asks for the password and reports as any other does
    function _joinByName(name: string): void {
        _hidden.naming = false
        Network.hiddenName = name
        _list.forceLayout()
        const at = root._networks.findIndex(n => n.ssid === name && !n.active)
        if (at < 0) return
        _list.positionViewAtIndex(at, ListView.Contain)
        _list.itemAtIndex(at)?.choose()
    }

    function _openNetworkSettings(): void {
        if (!root._canSetUp) return
        OverlayCoordinator.closeAll()
        SystemAlerts.runOrNotify(Settings.networkSettingsCommand, "Network settings failed")
    }

    function _canScan(): bool {
        return root.open && Network.toolAvailable && Network.wifiEnabled && !Idle.isIdle
    }

    function _syncScanState(): void {
        Network.requestWifiScan(root, _canScan())
        if (!_canScan() && root.open) {
            _selected = ""
            root._confirm.clear()
        }
    }

    on_SelectedChanged: {
        if (root._selected !== "") _hidden.naming = false
        root._passwordDraft = ""
        root._passwordVisible = false
        // a name typed by hand and given up at its password is no network
        if (Network.hiddenName !== root._selected && Network.wifiConnecting !== Network.hiddenName) Network.hiddenName = ""
    }
    onOpenChanged: {
        root._scanStart.restart()
        if (root.open) {
            Network.showLinkedWifi()
        } else {
            _selected = ""
            _hidden.naming = false
            root._confirm.clear()
        }
    }
    // asked for as the list opens, the scan held its window's first frame back 30-50 ms (the network dropdown,
    // measured): the rows the last scan left show at once and the scan follows once they are on screen. A close
    // releases it as late, since that empties the networks and the rows are still folding away
    readonly property Timer _scanStart: Timer { interval: 200; onTriggered: root._syncScanState() }
    Component.onCompleted: {
        if (!root.open) return
        Network.showLinkedWifi()
        root._scanStart.start()
    }
    Component.onDestruction: {
        Network.requestWifiScan(root, false)
    }

    property bool _searchLapsed: false
    Timer {
        interval: 10000
        running: root._canScan() && Network.wifiNetworks.length < 2
        onRunningChanged: if (running) root._searchLapsed = false
        onTriggered: root._searchLapsed = true
    }

    Connections {
        target: Network
        function onWifiErrorChanged() {
            if (Network.wifiError === root._selected) {
                root._passwordDraft = ""
                root._passwordVisible = false
            }
        }
        function onWifiConnectingChanged() {
            if (Network.wifiConnecting === "" && Network.wifiError === "") root._selected = ""
        }
        // a saved network whose key no longer fits: its field opens with the failure, not on another click
        function onWifiKeyAsked(ssid) {
            if (!root.open || root._selected !== "" || !root._networks.some(n => n.ssid === ssid && n.psk)) return
            root._askedFor = ssid
            root._selected = ssid
        }
        function onWifiEnabledChanged() { root._syncScanState() }
        function onToolAvailableChanged() { root._syncScanState() }
        // a rescan that lands while the device is re-enumerating disarms the scanner for good
        function onHasWifiDeviceChanged() { root._syncScanState() }
    }
    Connections {
        target: Idle
        function onIsIdleChanged() { root._syncScanState() }
    }

    WellRows {
        id: _col

        HintText {
            visible: Network.wifiNeedsRestart && Network.wifiErrorText.length > 0
            text: "An update replaced the running kernel, so Wi-Fi cannot join until you restart. The password is not the problem."
            textColor: Theme.menuTextWarning
        }

        ShellText {
            visible: root._networks.length === 0
            width: parent.width
            height: Metrics.snap4Up(Math.max(Metrics.rowHeightFor(56), contentHeight + 16, root.floorHeight - _foot.implicitHeight))
            leftPadding: Metrics.wellTrail
            rightPadding: Metrics.wellTrail
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: !Network.toolAvailable ? "Wi-Fi unavailable"
                : Network.wifiHardBlocked ? "Blocked by the hardware switch"
                : !Network.wifiEnabled   ? "Wi-Fi is off"
                : root._searchLapsed     ? "No networks found"
                :                          "Searching for networks…"
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
        }

        PickerList {
            id: _list
            tallest: root.tallest
            width: parent.width
            source: Network.wifiNetworks
            key: "ssid"
            hovered: _over.hovered
            // closing releases the scan and Network publishes no networks at once: the rows stay through the fold after it
            frozen: root._selected !== "" || !root.open

            delegate: WellRows {
                id: _entry
                required property var modelData
                required property int index
                width: _list.width

                // a pooled row rebinds holding the previous row's values
                property bool motionReady: true
                ListView.onPooled: { _settle.stop(); _entry.motionReady = false; _pw.focus = false }
                ListView.onReused: { _entry.motionReady = false; _settle.restart() }
                Timer { id: _settle; interval: 0; onTriggered: _entry.motionReady = true }
                Component.onDestruction: _settle.stop()

                readonly property bool _armed:      root._confirm.key === "disconnect:" + modelData.ssid && modelData.active
                readonly property bool _forgetArmed: root._confirm.key === "forget:" + modelData.ssid
                readonly property bool _sel:        root._selected === modelData.ssid
                readonly property bool _connecting: Network.wifiConnecting === modelData.ssid
                readonly property bool _failed:     Network.wifiError === modelData.ssid

                function focusRow(): void {
                    if (_row._canActivate) _row.forceActiveFocus(Qt.BacktabFocusReason)
                }

                function choose(): void { _row.trigger() }

                function _submitPassword(): void {
                    if (!_entry._sel || _entry._connecting) return
                    // a key pasted with its line break: no WPA key holds one, and it reads as a wrong password
                    const secret = root._passwordDraft.replace(/[\r\n]+/g, "")
                    root._passwordDraft = ""
                    root._passwordVisible = false
                    if (secret.length > 0 || modelData.hidden) Network.connectWifi(modelData.ssid, secret)
                }

                on_SelChanged: {
                    if (!_sel) { _pw.focus = false; return }
                    if (root._askedFor !== modelData.ssid) return
                    root._askedFor = ""
                    Qt.callLater(() => { if (_entry._sel && _pw) _pw.forceActiveFocus() })
                }

                function _revealField(): void {
                    if (_entry._sel) _list.positionViewAtIndex(_entry.index, ListView.Contain)
                }

                InlineOptionRow {
                    id: _row
                    width: parent.width
                    glyph: _entry.modelData.glyph
                    label: _entry.modelData.label
                    status: _entry._forgetArmed ? "Forget?"
                        : _entry._armed ? "Disconnect?"
                        : _entry.modelData.active ? "Connected"
                        : _entry._connecting ? "Connecting…"
                        : _entry._failed ? Network.wifiErrorText
                        : _entry._sel ? "Password"
                        : _entry.modelData.known ? "Saved"
                        : _entry.modelData.profileOnly ? (root._canSetUp ? "Set up" : "Not supported")
                        // a word only where it differs from the usual: most networks ask for a password
                        : _entry.modelData.secured ? ""
                        : "Open"
                    selected: _entry.modelData.active
                    highlighted: _entry._sel
                    motionReady: _entry.motionReady
                    warning: _entry._armed || _entry._forgetArmed
                    failed:  _entry._failed
                    busy: _entry._connecting
                    interactive: !_entry._connecting
                        && (!_entry.modelData.profileOnly || _entry.modelData.known
                            || _entry.modelData.active || root._canSetUp)

                    function _activate(): void {
                        if (_entry._forgetArmed) root._confirm.clear()
                        if (_entry.modelData.active) {
                            if (root._confirm.press("disconnect:" + _entry.modelData.ssid))
                                Network.disconnectWifi(_entry.modelData.ssid)
                            return
                        }
                        // an enterprise or WEP network can only join from a stored profile
                        if (_entry.modelData.profileOnly) {
                            // a refused password only comes right in the editor
                            if (_entry.modelData.known && !(_entry._failed && Network.wifiErrorNeedsSecret))
                                Network.connectWifi(_entry.modelData.ssid, "")
                            else root._openNetworkSettings()
                            return
                        }
                        // a known network reconnects from its stored key; once that key is refused, repeating it can only fail again, so take a new one
                        const needsSecret = !_entry.modelData.known
                            || (_entry._failed && Network.wifiErrorNeedsSecret)
                        if (_entry.modelData.psk && needsSecret) {
                            const wasSel = _entry._sel
                            root._selected = wasSel ? "" : _entry.modelData.ssid
                            Network.clearWifiError()
                            if (!wasSel) Qt.callLater(function() { if (_pw) _pw.forceActiveFocus() })
                        } else {
                            Network.connectWifi(_entry.modelData.ssid, "")
                        }
                    }
                    onTriggered: _activate()

                    // right- or middle-click forgets a saved profile; the first press only arms it
                    function _forgetTap(): void {
                        if (!_entry.modelData.known || _entry.modelData.active) return
                        if (root._confirm.press("forget:" + _entry.modelData.ssid))
                            Network.forgetWifi(_entry.modelData.ssid)
                    }
                    TapHandler {
                        enabled: _row.interactive
                        acceptedButtons: Qt.RightButton | Qt.MiddleButton
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onTapped: _row._forgetTap()
                    }
                    // the keyboard's right-click, as Delete removes a message in history
                    Keys.onPressed: event => {
                        if (event.key !== Qt.Key_Delete || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return
                        event.accepted = true
                        if (_row.interactive && !event.isAutoRepeat) _row._forgetTap()
                    }
                }

                Item {
                    width: parent.width
                    height: _entry._sel ? _pwField.height + 4 : 0
                    clip: true
                    visible: height > 0.5
                    Disclosure on height { gate: _entry.motionReady && _geometryReady }
                    // the field opens below its row, which can be past the list's bottom edge
                    onHeightChanged: Qt.callLater(_entry._revealField)

                    Rectangle {
                        id: _pwField
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(0, parent.width - 2 * Metrics.wellPad)
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        height: Metrics.rowHeightFor(40)
                        radius: Theme.radiusField
                        antialiasing: true
                        color: Theme.menuControl

                        OutlineBorder {
                            radius: _pwField.radius
                            outlineColor: _entry._failed ? Theme.withAlpha(Theme.error, 0.5)
                                                         : _pw.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha)
                                                                            : Theme.menuControlLine
                            ColorFade on outlineColor { gate: _entry.motionReady }
                        }

                        ShellTextInput {
                            id: _pw
                            anchors.left: parent.left; anchors.leftMargin: 12
                            anchors.right: _revealPassword.left; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: Settings.fontAmpleControl
                            echoMode: root._passwordVisible ? TextInput.Normal : TextInput.Password
                            readOnly: _entry._connecting
                            passwordCharacter: "•"
                            text: _entry._sel ? root._passwordDraft : ""
                            onTextEdited: if (_entry._sel) root._passwordDraft = text
                            // echoMode alone leaves inputMethodHints at 0: an IME still capitalises the first letter of a case-sensitive WPA key
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                | Qt.ImhNoAutoUppercase | (root._passwordVisible ? 0 : Qt.ImhHiddenText)
                            Accessible.name: "Wi-Fi password"
                            revealTarget: _pwField
                            onAccepted: _entry._submitPassword()
                            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
                            Keys.onEscapePressed: event => {
                                _entry.focusRow()
                                root._selected = ""
                                event.accepted = true
                            }

                            placeholder: _entry._connecting ? "Connecting…"
                                : _entry._failed ? Network.wifiErrorText
                                : _entry.modelData.hidden ? "Password, if it has one" : "Password"
                            placeholderColor: _entry._failed ? Theme.withAlpha(Theme.error, 0.7) : Theme.menuTextQuiet
                        }

                        IconButton {
                            id: _revealPassword
                            anchors.right: _join.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: 28
                            glyph: root._passwordVisible ? "󰈉" : "󰈈"
                            accessibleName: root._passwordVisible ? "Hide Wi-Fi password" : "Show Wi-Fi password"
                            enabled: _entry._sel && !_entry._connecting && root._passwordDraft.length > 0
                            Accessible.checkable: true
                            Accessible.checked: root._passwordVisible
                            onTriggered: {
                                root._passwordVisible = !root._passwordVisible
                                _pw.forceActiveFocus()
                            }
                        }

                        Rectangle {
                            id: _join
                            anchors.right: parent.right; anchors.rightMargin: 5
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30; height: 28; radius: Theme.radiusField
                            antialiasing: true
                            enabled: (_pw.text.length > 0 || _entry.modelData.hidden === true) && !_entry._connecting
                            opacity: enabled ? 1.0 : Theme.disabledOpacity
                            MotionBehavior on opacity { gate: _entry.motionReady; NumberAnimation { duration: Motion.fast } }
                            color: Theme.emphasisButtonFill(
                                Theme.accent, _joinHover.hovered, _joinTap.pressed)
                            ColorFade on color { gate: _entry.motionReady }

                            Accessible.role: Accessible.Button
                            Accessible.name: "Join " + _entry.modelData.label
                            Accessible.focusable: _join.enabled
                            Accessible.onPressAction: _join._activate()
                            KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

                            function _activate(): void {
                                if (_join.enabled) _entry._submitPassword()
                            }

                            HoverHandler { id: _joinHover; enabled: _join.enabled; cursorShape: Qt.PointingHandCursor }
                            TapHandler   { id: _joinTap; enabled: _join.enabled; onTapped: _join._activate() }
                            ShellText {
                                anchors.centerIn: parent
                                text: "󰌑"
                                color: Theme.accentInk
                                font.pixelSize: Settings.fontSize + 1
                            }
                        }
                    }
                }
            }
        }

        HiddenNetworkRow {
            id: _hidden
            onNamed: name => root._joinByName(name)
            onNamingChanged: if (naming) root._selected = ""
        }
    }

    // the network in use is the only one there is: said once, or the empty room under it reads as a list still loading
    ShellText {
        y: _col.height
        width: root.width
        height: Math.max(0, _foot.y - y)
        visible: root._networks.length === 1 && root._networks[0].active && height >= Metrics.rowHeightFor(56)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: root._searchLapsed ? "No other networks nearby" : "Looking for other networks…"
        color: Theme.menuTextQuiet
        font.pixelSize: Settings.fontAmpleDetail
    }

    WellRows {
        id: _foot
        y: root.implicitHeight - implicitHeight
        Rectangle {
            visible: root.floorHeight > 0
            width: parent.width
            height: 1
            color: Theme.menuDivider
        }
        WellRows { id: _footRows }
        InlineOptionRow {
            glyph: "󰖟"
            label: "Network settings"
            bottomRadius: root.lastRowRadius
            status: Settings.networkSettingsCommand.length > 0 ? "Open editor" : "Needs network editor"
            interactive: Settings.networkSettingsCommand.length > 0
            onTriggered: root._openNetworkSettings()
        }
    }

    // the card's own divider sits in this gutter one px past the list: land the cue on it
    ListEdgeLines {
        x: Metrics.wellTextX; y: _col.y + _list.y
        width: Math.max(0, parent.width - x - Metrics.wellTrail); height: _list.height + 1
        visible: _list.visible
        list: _list
    }
}
