pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "../menu/controls"

FittedPopupWindow {
    id: win

    targetScreen: QuickActionsState.surfaceScreen
    open: QuickActionsState.open
    layerNamespace: "silere-quickactions"
    popupCard: card
    onDismissed: QuickActionsState.close()
    onEscapePressed: {
        if (card.unfolded === "wifi" && _wifiFold.list?.cancelPassword()) return
        if (card.unfolded.length > 0) {
            card.foldBack(true)
        } else QuickActionsState.close()
    }

    Connections {
        target: QuickActionsState
        function onOpenChanged() {
            if (QuickActionsState.open) card.takeFocus()
            else card.unfolded = ""
        }
    }

    // the row Home has: a name with a list opens it below and leaves the switching to the switch
    component QuickActionRow: ControlRow {
        id: _row
        // the list's name in card.unfolded
        property string fold: ""
        // what the letter keys go by
        readonly property string label: _row.title
        readonly property bool _canActivate: _row._canTap
        live: card.open
        apart: _row.fold.length > 0
        expanded: _row.fold.length > 0 && card.unfolded === _row.fold
        onExpandToggled: card.unfolded = _row.expanded ? "" : _row.fold
    }

    // between the groups: what holds notifications back, what the machine is doing, the radios
    component GroupBreak: Item {
        readonly property bool groupBreak: true
        width: parent ? parent.width : 0
        height: 12
        Hairline {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Metrics.wellTrail
            anchors.rightMargin: Metrics.wellTrail
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.menuDivider
        }
    }

    PopupShadow { card: card }

    FloatingPopupCard {
        id: card
        win: win
        open: QuickActionsState.open
        anchorX: QuickActionsState.effectiveAnchorX
        anchorWidth: QuickActionsState.effectiveAnchorWidth
        // the row unfolded below itself: "dnd" and "awake" for their durations, "power", "wifi" and "bt" for their lists, or none
        property string unfolded: ""

        width: Math.max(1, Math.min(Metrics.popupW, Metrics.snap4Down(winW - 2 * _minX)))
        naturalHeight: _rows.implicitHeight

        // the list folds; the keyboard goes back to the row it belongs to where a key asked for that
        function foldBack(keyed: bool): void {
            const row = ({ dnd: _dnd, awake: _awake, power: _powerRow, wifi: _wifiRow, bt: _btRow })[card.unfolded]
            if (keyed) row.forceActiveFocus(Qt.BacktabFocusReason)
            card.unfolded = ""
        }

        Component.onCompleted: if (open) takeFocus()
        function takeFocus(): void {
            _viewport.scrollToTop()
            card.forceActiveFocus()
        }

        // the card holds the focus as it opens, so the arrows have to reach the rows from here or they do nothing until Tab
        function usableRows(): var {
            return [].concat(..._rows.children.map(r => r === _capture ? _capture.tiles : r)).filter(r => r._canActivate === true)
        }
        function focusRow(last: bool): void {
            if (!QuickActionsState.open) return
            const rows = card.usableRows()
            const row = last ? rows[rows.length - 1] : rows[0]
            if (row) row.forceActiveFocus(Qt.TabFocusReason)
        }
        Keys.onPressed: (e) => {
            if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
            const row = card.open ? InputState.rowForLetter(card.usableRows(), e) : null
            if (row) {
                e.accepted = true
                row.forceActiveFocus(Qt.TabFocusReason)
                return
            }
            card.stepFocus(e)
        }

        ShellFlickable {
            id: _viewport
            width: card.width
            height: card.height
            contentWidth: width
            contentHeight: _rows.implicitHeight
            followFocusOnLayout: true
            interactive: card.open && contentHeight > height
        }

        MenuScrollThumb {
            list: _viewport
            shown: card.open
            trackInset: Theme.surfaceRadius
        }

        WellRows {
            id: _rows
            parent: _viewport.contentItem
            EdgeRadius { column: _rows; radius: Theme.surfaceRadius }

            QuickActionRow {
                id: _dnd
                topRadius: Theme.surfaceRadius
                glyph: Notifications.silencingActive ? "󰂛" : "󰂚"
                title: "Do Not Disturb"
                active: Notifications.dnd
                status: Notifications.dndUntil > 0 ? Notifications.dndUntilText
                    : Notifications.dnd ? ""
                    : Notifications.effectiveDnd ? "Quiet until " + DateTime.hourText(ShellSettings.dndTo)
                    : Notifications.fullscreenSilenced ? "Fullscreen"
                    : Notifications.callSilenced ? "In a call"
                    : Notifications.presentationMode ? "Presentation Mode"
                    : Notifications.screenShareSilenced ? "Sharing screen" : ""
                showSwitch: true
                fold: "dnd"
                expandable: true
                expandGlyph: "󰔛"
                onActivated: Notifications.toggleDnd()
            }
            CollapsibleSection {
                id: _dndFold
                expanded: card.open && card.unfolded === "dnd"
                Repeater {
                    model: !_dndFold.used ? [] : [{ glyph: "󰔛", label: "For 1 hour", hour: false },
                        { glyph: "󰖔", label: "Until " + DateTime.hourText(ShellSettings.dndTo), hour: true }]
                    InlineOptionRow {
                        required property var modelData
                        glyph: modelData.glyph
                        label: modelData.label
                        accessiblePrefix: "Do Not Disturb"
                        onTriggered: {
                            Notifications.setDnd(true, modelData.hour ? Notifications.dndEndAtHour(Date.now(), ShellSettings.dndTo)
                                : Notifications.dndEndFor(Date.now(), 60))
                            card.foldBack(activeFocus)
                        }
                    }
                }
            }
            InlineOptionRow {
                visible: Notifications.inQuietHours && !Notifications.dnd
                enabled: card.open
                // the bell family of the row above: ringing while popups come through, asleep to bring the hold back
                glyph: Notifications.quietHoursPaused ? "󰂠" : "󰂞"
                label: Notifications.quietHoursPaused ? "Resume quiet hours" : "Pause quiet hours"
                status: Notifications.quietHoursPaused ? "Paused" : ""
                onTriggered: Notifications.toggleQuietHoursPause()
            }
            QuickActionRow {
                glyph: "󰐨"
                title: "Presentation Mode"
                active: Notifications.presentationMode
                showSwitch: true
                onActivated: Notifications.togglePresentation()
            }
            QuickActionRow {
                id: _awake
                glyph: Idle.keepAwake || Notifications.presentationMode ? "󰅶" : "󰛊"
                title: "Keep Awake"
                active: Idle.keepAwake
                status: Idle.keepAwake ? Idle.keepAwakeUntilText
                    : Notifications.presentationMode ? "Presentation Mode" : ""
                showSwitch: true
                fold: "awake"
                expandable: true
                expandGlyph: "󰔛"
                onActivated: Idle.toggleKeepAwake()
            }
            CollapsibleSection {
                id: _awakeFold
                expanded: card.open && card.unfolded === "awake"
                Repeater {
                    model: _awakeFold.used ? [1, 2] : []
                    InlineOptionRow {
                        required property int modelData
                        glyph: "󰔛"
                        label: "For " + modelData + (modelData === 1 ? " hour" : " hours")
                        Accessible.name: "Keep awake " + label.toLowerCase()
                        onTriggered: {
                            Idle.keepAwakeFor(Date.now(), modelData * 60)
                            card.foldBack(activeFocus)
                        }
                    }
                }
            }
            GroupBreak { visible: _nightRow.visible || _powerRow.visible }
            QuickActionRow {
                id: _nightRow
                visible: NightLight.toolAvailable
                glyph: NightLight.enabled ? "󰖔" : "󰖙"
                title: "Night Light"
                active: NightLight.enabled
                accentColor: Theme.warning
                status: NightLight.lastError || (NightLight.enabled && ShellSettings.nightLightAuto ? "Auto" : "")
                statusColor: NightLight.lastError.length > 0 ? Theme.error : "transparent"
                showSwitch: true
                onActivated: NightLight.toggle()
            }
            QuickActionRow {
                id: _powerRow
                visible: PowerProfiles.available
                available: PowerProfiles.profile.length > 0
                glyph: PowerProfiles.glyph.length > 0 ? PowerProfiles.glyph : "󰾅"
                title: "Power Mode"
                // off the default either way, as Home's row reads it: Power Saver is a choice too
                active: PowerProfiles.profile !== "" && PowerProfiles.profile !== "balanced"
                status: PowerProfiles.controlLabel + (PowerProfiles.lastError.length > 0 ? " · " + PowerProfiles.lastError
                    : !PowerProfiles.changing && PowerProfiles.degraded ? " · Throttled" : "")
                statusColor: PowerProfiles.lastError.length > 0 ? Theme.error : PowerProfiles.degraded ? Theme.warning : "transparent"
                fold: "power"
                expandable: true
                onActivated: _powerRow.expandToggled()
            }
            CollapsibleSection {
                id: _powerFold
                expanded: card.open && card.unfolded === "power"
                PowerModes { model: _powerFold.used ? PowerProfiles.choices : [] }
            }
            GroupBreak { visible: _wifiRow.visible || _btRow.visible || _airRow.visible }
            QuickActionRow {
                id: _wifiRow
                visible: Network.toolAvailable && Network.hasWifiDevice
                available: QuickActionsState.wifiControllable
                glyph: Network.wifiEnabled ? "󰤨" : "󰤭"
                title: "Wi-Fi"
                active: Network.wifiEnabled
                status: Network.wifiHardBlocked ? "Blocked by the hardware switch"
                    : !Network.wifiEnabled ? ""
                    : Network.wifiConnecting.length > 0 ? "Connecting…"
                    : Network.wifiConnected ? Network.wifiConnectionName || "Connected" : "Not connected"
                statusColor: Network.wifiHardBlocked ? Theme.warning : "transparent"
                showSwitch: true
                fold: "wifi"
                expandable: Network.wifiEnabled
                onActivated: Network.toggleWifi()
            }
            InlinePicker {
                id: _wifiFold
                property var list: null
                open: card.open && card.unfolded === "wifi" && Network.wifiEnabled
                content: Component {
                    WifiList { open: _wifiFold.open; Component.onCompleted: _wifiFold.list = this }
                }
            }
            QuickActionRow {
                id: _btRow
                visible: Bluetooth.available
                available: QuickActionsState.btControllable
                glyph: Bluetooth.enabled ? "󰂯" : "󰂲"
                title: "Bluetooth"
                active: Bluetooth.enabled
                status: Bluetooth.hardBlocked ? "Blocked by the hardware switch"
                    : !Bluetooth.enabled ? ""
                    : Bluetooth.connectedCount > 1 ? Bluetooth.connectedCount + " connected"
                    : Bluetooth.connectedName || "Not connected"
                statusColor: Bluetooth.hardBlocked ? Theme.warning : "transparent"
                showSwitch: true
                fold: "bt"
                expandable: Bluetooth.enabled
                onActivated: Bluetooth.toggle()
            }
            InlinePicker {
                id: _btFold
                open: card.open && card.unfolded === "bt" && Bluetooth.enabled
                content: Component { BluetoothList { open: _btFold.open } }
            }
            QuickActionRow {
                id: _airRow
                // with one radio it is that radio's row again, in the opposite state, reading as airplane mode on
                visible: QuickActionsState.wifiControllable && QuickActionsState.btControllable
                glyph: "󰀝"
                title: "Airplane Mode"
                active: !QuickActionsState.radiosOn
                showSwitch: true
                onActivated: QuickActionsState.toggleAirplane()
            }
            GroupBreak { visible: _capture.visible }
            CaptureStrip {
                id: _capture
                x: 4
                width: parent.width - 8
                live: card.open
                onLeaving: QuickActionsState.close()
            }
        }
    }
}
