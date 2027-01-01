pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Bluetooth as Bt
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    // gates the scan, not the rows: the picker unloads this list once its fold ends, and until then it is on screen
    property bool open: false
    property real tallest: 7 * Metrics.choiceRowH
    // the card only reaches its direct children, so whoever places this list says whether its last row sits on the card's bottom corner
    property real lastRowRadius: 0
    // as WifiList's: a list with a place of its own fills it, and what is not a device stands at its foot
    property real floorHeight: 0

    width: parent ? parent.width : 0
    implicitHeight: Math.max(root.floorHeight, _col.implicitHeight + _foot.implicitHeight)
    HoverHandler { id: _over }

    readonly property ArmConfirm _confirm: ArmConfirm {}

    property bool _searchLapsed: false
    Timer {
        interval: 10000
        running: root.open && Bluetooth.available && Bluetooth.enabled
            && Bluetooth.devices.length === 0 && !Idle.isIdle
        onRunningChanged: if (running) root._searchLapsed = false
        onTriggered: root._searchLapsed = true
    }

    function _syncScanState(): void {
        Bluetooth.requestScan(root, root.open && Bluetooth.available && Bluetooth.enabled && !Idle.isIdle)
        if (!Bluetooth.available || !Bluetooth.enabled) root._confirm.clear()
    }

    onOpenChanged: {
        _syncScanState()
        if (!open) root._confirm.clear()
    }
    Component.onCompleted: _syncScanState()
    Component.onDestruction: {
        Bluetooth.requestScan(root, false)
    }

    Connections {
        target: Bluetooth
        function onAvailableChanged() { root._syncScanState() }
        function onEnabledChanged() { root._syncScanState() }
        function onAdapterChanged() { root._confirm.clear() }
    }
    Connections {
        target: Idle
        function onIsIdleChanged() { root._syncScanState() }
    }

    WellRows {
        id: _col

        SelectRow {
            visible: Bluetooth.adapterCount > 1
            glyph: "󰂯"
            label: "Controller"
            description: "Applies to this session"
            model: Bluetooth.adapterChoices
            currentValue: Bluetooth.adapterChoice
            onChosen: value => Bluetooth.selectAdapter(String(value))
        }

        ShellText {
            visible: !Bluetooth.available || !Bluetooth.enabled || Bluetooth.devices.length === 0
            width: parent.width
            height: Metrics.snap4Up(Math.max(Metrics.rowHeightFor(56), contentHeight + 16, root.floorHeight - _foot.implicitHeight))
            leftPadding: Metrics.wellTrail
            rightPadding: Metrics.wellTrail
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: !Bluetooth.available ? "Bluetooth unavailable"
                : Bluetooth.hardBlocked ? "Blocked by the hardware switch"
                : !Bluetooth.enabled   ? "Bluetooth is off"
                : root._searchLapsed   ? "No devices found"
                :                        "Searching for devices…"
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
        }

        PickerList {
            id: _list
            tallest: root.tallest
            objectName: "bluetooth-devices"
            width: parent.width
            visible: Bluetooth.available && Bluetooth.enabled && _list.rows.length > 0
            source: Bluetooth.devices
            key: "address"
            hovered: _over.hovered

            delegate: InlineOptionRow {
                id: _row
                ample: true
                wells: true
                required property var modelData
                required property int index
                width: _list.width
                function focusRow(): void { _row.forceActiveFocus(Qt.TabFocusReason) }

                readonly property bool   _armed: root._confirm.key === "disconnect:" + modelData.address && modelData.connected
                readonly property bool   _forgetArmed: root._confirm.key === "forget:" + modelData.address
                readonly property bool   _cancelArmed: root._confirm.key === "cancel:" + modelData.address && modelData.pairing
                readonly property bool   _asking: Bluetooth.askingAddr === modelData.address && !modelData.connected
                readonly property bool   _failed: Bluetooth.errorAddr === modelData.address && !_row._asking
                readonly property int _batt: Bluetooth.batteryPercent(modelData)
                readonly property bool _busy: _row._asking || Bluetooth.deviceBusy(modelData.state, modelData.pairing, _row._failed)
                readonly property string _state:
                    _forgetArmed ? "Forget?"
                    : _armed ? "Disconnect?"
                    : _cancelArmed ? "Cancel?"
                    : modelData.pairing ? "Pairing…"
                    : _row._asking || _row._busy && modelData.state === Bt.BluetoothDeviceState.Connecting ? "Connecting…"
                    : _row._busy ? "Disconnecting…"
                    : modelData.connected ? (_batt >= 0 ? _batt + "%" : "Connected")
                    : _row._failed ? ({ pair: "Pairing failed", key: "Pair again", again: "Pairing…" }[Bluetooth.errorKind] ?? "Failed")
                    : modelData.paired    ? ""
                    : "Pair"

                glyph: Bluetooth.deviceGlyph(modelData.icon)
                label: Bluetooth.deviceLabel(modelData)
                status: _state
                selected: modelData.connected
                // a device about to run out, at the mark the bar's glyph and its alert use
                accentColor: modelData.connected && _batt >= 0 && _batt <= SystemAlerts.btLowPct ? Theme.warning : Theme.accent
                warning: _armed || _forgetArmed || _cancelArmed
                failed:  _failed
                busy: _row._busy
                interactive: !_row._busy

                function _activate(): void {
                    const addr = modelData.address
                    if (_row._forgetArmed) root._confirm.clear()
                    if (modelData.pairing) {
                        // asked first: the second half of a double click on Pair called it off
                        if (root._confirm.press("cancel:" + addr)) Bluetooth.cancelPair(addr)
                    } else if (modelData.connected) {
                        if (root._confirm.press("disconnect:" + addr)) Bluetooth.disconnectDevice(addr)
                    } else if (_row._failed && Bluetooth.errorKind === "key") {
                        Bluetooth.pairAgain(addr)
                    } else if (_row._failed && Bluetooth.errorKind === "again") {
                        // the second half of a double click: the search for it runs already
                        return
                    } else if (modelData.paired) {
                        Bluetooth.connectDevice(addr)
                    } else {
                        Bluetooth.pairDevice(addr)
                    }
                }
                onTriggered: _activate()

                // right- or middle-click forgets a paired device; the first press only arms it
                function _forgetTap(): void {
                    if (!modelData.paired || modelData.connected) return
                    if (root._confirm.press("forget:" + modelData.address)) Bluetooth.forgetDevice(modelData.address)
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
        }

        HintText {
            visible: Bluetooth.errorAddr.length > 0 && Bluetooth.askingAddr !== Bluetooth.errorAddr
            // an older BlueZ, or none to ask, does not say which it was: off, out of range or a lost key
            text: ({
                pair: "Needs a passkey? Start a pairing agent such as blueman-applet, then retry.",
                key: "It forgot this computer, as headphones do after pairing with another system on it. "
                    + "Put it in pairing mode, then click it.",
                again: "Looking for it. Keep it in pairing mode, and it pairs once it is found."
            })[Bluetooth.errorKind]
                ?? "Check it is on and nearby, or right-click it or press Delete twice to forget and pair again."
        }
    }

    WellRows {
        id: _foot
        y: root.implicitHeight - implicitHeight
        Divider {
            visible: root.floorHeight > 0
            width: parent.width
        }
        InlineOptionRow {
            glyph: "󰌌"
            label: "Pair with a passkey"
            bottomRadius: root.lastRowRadius
            status: Settings.bluetoothSettingsCommand.length > 0 ? "Open manager" : "Needs blueman"
            interactive: Settings.bluetoothSettingsCommand.length > 0
            onTriggered: {
                OverlayCoordinator.closeAll()
                SystemAlerts.runOrNotify(Settings.bluetoothSettingsCommand, "Bluetooth manager failed")
            }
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
