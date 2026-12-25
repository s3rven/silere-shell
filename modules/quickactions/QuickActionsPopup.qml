pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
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
        if (card.timerOpen.length > 0) {
            (card.timerOpen === "dnd" ? _dndTimer : _awakeTimer).forceActiveFocus(Qt.BacktabFocusReason)
            card.timerOpen = ""
        } else QuickActionsState.close()
    }

    Connections {
        target: QuickActionsState
        function onOpenChanged() {
            if (QuickActionsState.open) card.takeFocus()
            else card.timerOpen = ""
        }
    }

    component QuickActionRow: Item {
        id: _row

        property string glyph: ""
        property string label: ""
        property string stateText: ""
        property string detailText: ""
        property bool   active: false
        property bool   highlighted: active
        property bool   error: false
        property bool   warning: false
        property bool   checkable: true
        property int    trailingWidth: 0
        readonly property bool _canActivate: card.open && _row.visible && _row.enabled
        readonly property bool _pressed: _rowTap.pressed
        readonly property int _mainHeight: Math.max(Metrics.rowHeightFor(38),
            Metrics.snap4Up(_label.implicitHeight + 12))
        readonly property color _statusColor: error ? Theme.error
            : warning ? Theme.warning : Theme.accent
        readonly property color _statusInk: Theme.inkFor(_statusColor)

        signal triggered()

        function _activate(): void {
            if (_row._canActivate) _row.triggered()
        }

        width: parent ? parent.width : 0
        height: _mainHeight + (_row.detailText.length > 0 ? _detail.implicitHeight + 8 : 0)
        // a blocked row stays readable so its explanation shows
        opacity: enabled || error || warning ? 1.0 : Theme.disabledOpacity
        MotionBehavior on opacity { NumberAnimation { duration: Motion.medium } }

        Accessible.role: _row.checkable ? Accessible.CheckBox : Accessible.Button
        Accessible.name: _row.label
        Accessible.description: _row.stateText + (_row.detailText.length > 0 ? ". " + _row.detailText : "")
        Accessible.focusable: _row._canActivate
        Accessible.checkable: _row.checkable
        Accessible.checked: _row.checkable && _row.active
        Accessible.onPressAction: _row._activate()
        Accessible.onToggleAction: if (_row.checkable) _row._activate()
        KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

        HoverHandler {
            id: _rowHover
            enabled: _row._canActivate
            cursorShape: Qt.PointingHandCursor
        }
        Item {
            width: Math.max(0, _row.width - _row.trailingWidth)
            height: _row.height
            TapHandler {
                id: _rowTap
                enabled: _row._canActivate
                onTapped: _row._activate()
            }
        }

        HoverFill {
            anchors.fill: parent
            hovered: _rowHover.hovered
            pressed: _row._pressed
        }

        ShellText {
            id: _glyph
            anchors.left: parent.left
            anchors.leftMargin: 10
            y: Math.round((_row._mainHeight - height) / 2)
            // the glyph grows with the type, so a fixed 18 px slot let it run into the label above 115%
            width: Metrics.glyphSlotWidth
            horizontalAlignment: Text.AlignHCenter
            text: _row.glyph
            color: _row.error || _row.warning || _row.highlighted
                ? Theme.withAlpha(_row._statusInk, 0.95) : Theme.withAlpha(Theme.subtext, 0.85)
            font.pixelSize: Settings.fontSize + 1
            ColorFade on color {}
        }

        ShellText {
            id: _label
            anchors.left: _glyph.right
            anchors.leftMargin: 8
            anchors.right: _state.left
            anchors.rightMargin: 8
            anchors.verticalCenter: _glyph.verticalCenter
            text: _row.label
            color: Theme.text
            font.pixelSize: Settings.fontSize
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }

        Rectangle {
            id: _state
            anchors.right: parent.right
            anchors.rightMargin: 10 + _row.trailingWidth
            anchors.verticalCenter: _glyph.verticalCenter
            // rows step 41px, so without the snap every other pill's outline straddles two device pixels at 1.25
            readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
            width: Metrics.devicePx(Math.min(_row.width * 0.48, Math.max(30, _stateLabel.implicitWidth + 12)), _dpr)
            height: Metrics.devicePx(Math.max(20, _stateLabel.implicitHeight + 4), _dpr)
            transform: PixelSnap { item: _state; dpr: _state._dpr }
            // the settings choice chips' corner, so Roundness reaches this chip too
            radius: Theme.radiusField
            antialiasing: true
            color: _row.error || _row.warning || _row.highlighted
                ? Theme.withAlpha(_row._statusColor, 0.13) : "transparent"
            ColorFade on color {}
            MotionBehavior on width {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

            OutlineBorder {
                radius: _state.radius
                outlineColor: _row.error || _row.warning || _row.highlighted
                    ? Theme.withAlpha(_row._statusColor, Theme.lineAlpha(0.30)) : "transparent"
                ColorFade on outlineColor {}
            }

            ShellText {
                id: _stateLabel
                anchors.centerIn: parent
                width: Math.min(implicitWidth, Math.max(0, _state.width - 12))
                text: _row.stateText
                color: _row.error || _row.warning ? _row._statusColor
                    : _row.highlighted ? Theme.mix(Theme.accentInk, Theme.text, 0.18)
                    : Theme.menuTextDetail
                font.pixelSize: Settings.fontCaption
                font.weight: Font.Medium
                elide: Text.ElideRight
                ColorFade on color {}
            }
        }

        ShellText {
            id: _detail
            visible: _row.detailText.length > 0
            x: _glyph.x + _glyph.width + 8
            y: _row._mainHeight - 2
            width: Math.max(0, _row.width - x - 10)
            text: _row.detailText
            color: _row.error || _row.warning ? _row._statusColor : Theme.menuTextDetail
            font.pixelSize: Settings.fontCaption
            wrapMode: Text.Wrap
            ColorFade on color {}
        }
    }

    // a capture tool: five of them as rows made the card half as long again for things each used once in a while
    component CaptureTile: Item {
        id: _tile

        property bool offered: false
        property bool recording: false
        property string glyph: ""
        property string label: ""
        property string caption: ""
        readonly property bool _canActivate: card.open && _tile.visible && _tile.enabled
        signal triggered()
        // the card closes first, so it is in neither the shot nor the picker's frozen frame
        function _activate(): void {
            if (!_tile._canActivate) return
            QuickActionsState.close()
            _tile.triggered()
        }

        visible: _tile.offered
        width: _capture.tileW
        height: Metrics.rowHeightFor(48)

        Accessible.role: Accessible.Button
        Accessible.name: _tile.label
        Accessible.description: _tile.recording ? _tile.caption : ""
        Accessible.focusable: _tile._canActivate
        Accessible.onPressAction: _tile._activate()
        KeyboardFocus { interactive: _tile._canActivate; listNavigation: true; onActivated: _tile._activate() }
        Keys.onLeftPressed: _tile._step(-1)
        Keys.onRightPressed: _tile._step(1)
        function _step(by: int): void {
            const tiles = _capture.tiles
            const next = tiles[tiles.indexOf(_tile) + by]
            if (next) next.forceActiveFocus(Qt.TabFocusReason)
        }

        HoverHandler {
            id: _tileHover
            enabled: _tile._canActivate
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            id: _tileTap
            enabled: _tile._canActivate
            onTapped: _tile._activate()
        }
        HoverFill {
            anchors.fill: parent
            hovered: _tileHover.hovered
            pressed: _tileTap.pressed
        }

        ShellText {
            id: _tileGlyph
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((parent.height - height - 2 - _tileCaption.height) / 2)
            text: _tile.glyph
            color: _tile.recording ? Theme.error : _tileHover.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.80)
            font.pixelSize: Settings.fontSize + 4
            ColorFade on color {}
        }
        ShellText {
            id: _tileCaption
            anchors.top: _tileGlyph.bottom
            anchors.topMargin: 2
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: _tile.caption
            color: _tile.recording ? Theme.error : _tileHover.hovered ? Theme.text : Theme.menuTextDetail
            font.pixelSize: Settings.fontCaption
            elide: Text.ElideRight
            ColorFade on color {}
        }
    }

    // between the groups: what holds notifications back, what the machine is doing, the radios
    component GroupBreak: Item {
        readonly property bool groupBreak: true
        width: parent ? parent.width : 0
        height: 11
        Hairline {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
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
        // the row whose durations are unfolded: "dnd", "awake" or none
        property string timerOpen: ""

        readonly property int pad: 6
        // label and state pill both grow with the font, so a fixed width elides three of the
        // four rows at raised uiScale. never below 260: the pill's padding and floor do not
        // shrink with the font, so scaling down costs the label more than it saves. 260 seats
        // Do Not Disturb beside its longest states, Sharing screen and a 12-hour Until time
        readonly property int contentW: Math.max(260,
            Metrics.snap4(260 * Settings.fontSize / 12))
        readonly property int _heightLimit: Math.max(1,
            Metrics.snap4Down(winH - Metrics.snap4Up(_edgeY) - 8))
        width: Math.max(1, Math.min(contentW + pad * 2, Metrics.snap4Down(winW - 2 * _minX)))
        height: Math.min(_heightGlide.value, _heightLimit)
        SmoothGlide {
            id: _heightGlide
            target: Math.min(card._heightLimit, Metrics.snap4Up(_rows.implicitHeight + card.pad * 2))
            gate: card.geometryMotionReady
            duration: Motion.normal
        }

        Component.onCompleted: if (open) takeFocus()
        function takeFocus(): void {
            _viewport.scrollToTop()
            card.forceActiveFocus()
        }

        // the card holds the focus as it opens, so the arrows have to reach the rows from here or they do nothing until Tab
        function focusRow(last: bool): void {
            if (!QuickActionsState.open) return
            const rows = [].concat(..._rows.children.map(r => r === _capture ? _capture.tiles : r)).filter(r => r._canActivate === true)
            const row = last ? rows[rows.length - 1] : rows[0]
            if (row) row.forceActiveFocus(Qt.TabFocusReason)
        }
        Keys.onPressed: (e) => {
            if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
            if (e.key !== Qt.Key_Down && e.key !== Qt.Key_Up) return
            e.accepted = true
            card.focusRow(e.key === Qt.Key_Up)
        }
        // a control that turns itself off under the focus leaves it on the window root, where no keys are handled
        Connections {
            target: card.Window.window
            enabled: card.open
            function onActiveFocusItemChanged() { if (card.Window.activeFocusItem === card.Window.contentItem) card.forceActiveFocus() }
        }

        ShellFlickable {
            id: _viewport
            x: card.pad; y: card.pad
            width: Math.max(0, card.width - card.pad * 2)
            height: Math.max(0, card.height - card.pad * 2)
            contentWidth: width
            contentHeight: _rows.implicitHeight
            followFocusOnLayout: true
            interactive: card.open && contentHeight > height
        }

        MenuScrollThumb {
            list: _viewport
            shown: card.open
            rightInset: -2
            trackInset: 4
        }

        Column {
            id: _rows
            parent: _viewport.contentItem
            width: _viewport.width
            spacing: 1

            QuickActionRow {
                glyph: Notifications.silencingActive ? "󰂛" : "󰂚"
                label: "Do Not Disturb"
                active: Notifications.dnd
                highlighted: Notifications.silencingActive
                stateText: Notifications.dndUntil > 0 ? Notifications.dndUntilText
                    : Notifications.dnd ? "On"
                    : Notifications.effectiveDnd ? "Quiet hours"
                    : Notifications.fullscreenSilenced ? "Fullscreen"
                    : Notifications.callSilenced ? "In a call"
                    : Notifications.presentationMode ? "Presenting"
                    : Notifications.screenShareSilenced ? "Sharing screen" : "Off"
                detailText: Notifications.effectiveDnd && !Notifications.dnd
                    ? "Until " + DateTime.hourText(ShellSettings.dndTo) : ""
                trailingWidth: _dndTimer.width + 10
                onTriggered: Notifications.toggleDnd()

                IconButton {
                    id: _dndTimer
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰔛"
                    accessibleName: "Do Not Disturb duration"
                    Accessible.description: card.timerOpen === "dnd" ? "Hide duration choices" : "Show duration choices"
                    enabled: card.open
                    listNavigation: true
                    onTriggered: card.timerOpen = card.timerOpen === "dnd" ? "" : "dnd"
                }
            }
            CollapsibleSection {
                expanded: card.open && card.timerOpen === "dnd"
                Repeater {
                    model: [{ glyph: "󰔛", label: "For 1 hour", hour: false },
                        { glyph: "󰖔", label: "Until " + DateTime.hourText(ShellSettings.dndTo), hour: true }]
                    InlineOptionRow {
                        required property var modelData
                        glyph: modelData.glyph
                        label: modelData.label
                        accessiblePrefix: "Do Not Disturb"
                        onTriggered: {
                            Notifications.setDnd(true, modelData.hour ? Notifications.dndEndAtHour(Date.now(), ShellSettings.dndTo)
                                : Notifications.dndEndFor(Date.now(), 60))
                            if (activeFocus) _dndTimer.forceActiveFocus(Qt.BacktabFocusReason)
                            card.timerOpen = ""
                        }
                    }
                }
            }
            QuickActionRow {
                visible: Notifications.inQuietHours && !Notifications.dnd
                // the bell family of the row above: ringing while popups come through, asleep to bring the hold back
                glyph: Notifications.quietHoursPaused ? "󰂠" : "󰂞"
                label: Notifications.quietHoursPaused ? "Resume quiet hours" : "Pause quiet hours"
                stateText: Notifications.quietHoursPaused ? "Paused" : ""
                checkable: false
                onTriggered: Notifications.toggleQuietHoursPause()
            }
            QuickActionRow {
                glyph: "󰐨"
                label: "Presentation Mode"
                active: Notifications.presentationMode
                stateText: Notifications.presentationMode ? "On" : "Off"
                onTriggered: Notifications.togglePresentation()
            }
            QuickActionRow {
                glyph: Idle.keepAwake || Notifications.presentationMode ? "󰅶" : "󰛊"
                label: "Keep Awake"
                trailingWidth: _awakeTimer.width + 10
                active: Idle.keepAwake
                stateText: Idle.keepAwakeUntil > 0 ? Idle.keepAwakeUntilText
                    : Idle.keepAwake ? "On"
                    : Notifications.presentationMode ? "Presenting" : "Off"
                onTriggered: Idle.toggleKeepAwake()

                IconButton {
                    id: _awakeTimer
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰔛"
                    accessibleName: "Keep Awake duration"
                    Accessible.description: card.timerOpen === "awake" ? "Hide duration choices" : "Show duration choices"
                    enabled: card.open
                    listNavigation: true
                    onTriggered: card.timerOpen = card.timerOpen === "awake" ? "" : "awake"
                }
            }
            CollapsibleSection {
                expanded: card.open && card.timerOpen === "awake"
                Repeater {
                    model: [1, 2]
                    InlineOptionRow {
                        required property int modelData
                        glyph: "󰔛"
                        label: "For " + modelData + (modelData === 1 ? " hour" : " hours")
                        Accessible.name: "Keep awake " + label.toLowerCase()
                        onTriggered: {
                            Idle.keepAwakeFor(Date.now(), modelData * 60)
                            if (activeFocus) _awakeTimer.forceActiveFocus(Qt.BacktabFocusReason)
                            card.timerOpen = ""
                        }
                    }
                }
            }
            GroupBreak { visible: _nightRow.visible || _powerRow.visible }
            QuickActionRow {
                id: _nightRow
                visible: NightLight.toolAvailable
                glyph: NightLight.enabled ? "󰖔" : "󰖙"
                label: "Night Light"
                active: NightLight.enabled
                error: NightLight.lastError.length > 0
                detailText: NightLight.lastError
                stateText: NightLight.lastError.length > 0 ? "Failed"
                    : NightLight.enabled ? (ShellSettings.nightLightAuto ? "Auto" : "On") : "Off"
                onTriggered: NightLight.toggle()
            }
            QuickActionRow {
                id: _powerRow
                visible: PowerProfiles.available
                glyph: PowerProfiles.glyph.length > 0 ? PowerProfiles.glyph : "󰾅"
                label: "Power Mode"
                checkable: false
                enabled: PowerProfiles.profile.length > 0 && !PowerProfiles.changing
                // off the default either way, as Home's row reads it: Power Saver is a choice too
                active: PowerProfiles.profile !== "" && PowerProfiles.profile !== "balanced"
                error: PowerProfiles.lastError.length > 0
                warning: PowerProfiles.degraded
                detailText: PowerProfiles.lastError.length > 0 ? PowerProfiles.lastError
                    : PowerProfiles.degraded ? "Performance is limited by the system" : ""
                stateText: PowerProfiles.controlLabel
                onTriggered: PowerProfiles.cycle()
            }
            GroupBreak { visible: _wifiRow.visible || _btRow.visible || _airRow.visible }
            QuickActionRow {
                id: _wifiRow
                visible: Network.toolAvailable && Network.hasWifiDevice
                enabled: QuickActionsState.wifiControllable
                glyph: Network.wifiEnabled ? "󰤨" : "󰤭"
                label: "Wi-Fi"
                active: Network.wifiEnabled
                warning: Network.wifiHardBlocked
                stateText: Network.wifiHardBlocked ? "Blocked" : Network.wifiEnabled ? "On" : "Off"
                detailText: Network.wifiHardBlocked ? "Blocked by the hardware switch" : ""
                onTriggered: Network.toggleWifi()
            }
            QuickActionRow {
                id: _btRow
                visible: Bluetooth.available
                enabled: QuickActionsState.btControllable
                glyph: Bluetooth.enabled ? "󰂯" : "󰂲"
                label: "Bluetooth"
                active: Bluetooth.enabled
                warning: Bluetooth.hardBlocked
                stateText: Bluetooth.hardBlocked ? "Blocked" : Bluetooth.enabled ? "On" : "Off"
                detailText: Bluetooth.hardBlocked ? "Blocked by the hardware switch" : ""
                onTriggered: Bluetooth.toggle()
            }
            QuickActionRow {
                id: _airRow
                // with one radio it is that radio's row again, in the opposite state, reading as airplane mode on
                visible: QuickActionsState.wifiControllable && QuickActionsState.btControllable
                glyph: "󰀝"
                label: "Airplane Mode"
                active: !QuickActionsState.radiosOn
                stateText: QuickActionsState.radiosOn ? "Off" : "On"
                onTriggered: QuickActionsState.toggleAirplane()
            }
            // the card closes first, so it is in neither the shot nor the picker's frozen frame
            GroupBreak { visible: _capture.visible }
            Row {
                id: _capture
                readonly property var tiles: [_shotTile, _recordTile, _soundTile, _pickTile, _textTile].filter(t => t.offered)
                // two or three tools keep a tile's size and sit in the middle, not stretched across the card
                readonly property real tileW: Math.floor(parent.width / Math.max(3, _capture.tiles.length))
                visible: _capture.tiles.length > 0
                x: Math.floor((parent.width - _capture.tiles.length * _capture.tileW) / 2)

                CaptureTile {
                    id: _shotTile
                    offered: Capture.canScreenshot
                    glyph: "󰹑"
                    label: "Screenshot"
                    caption: "Shot"
                    onTriggered: Capture.screenshot()
                }
                CaptureTile {
                    id: _recordTile
                    offered: Capture.canRecord
                    recording: Capture.recording
                    glyph: Capture.recording ? "󰙦" : "󰑋"
                    // until a recording runs: then it stops that one, its length in the caption's place
                    label: Capture.recording ? "Stop Recording" : "Record Screen"
                    caption: Capture.recording ? Capture.elapsedText : "Record"
                    onTriggered: Capture.toggleRecording()
                }
                CaptureTile {
                    id: _soundTile
                    // while a recording runs, the tile before it stops it
                    offered: Capture.canRecord && !Capture.recording
                    glyph: "󰕾"
                    label: "Record with Sound"
                    caption: "+ Sound"
                    onTriggered: Capture.toggleRecordingWithSound()
                }
                CaptureTile {
                    id: _pickTile
                    offered: Capture.canPick
                    glyph: "󰈊"
                    label: "Pick Color"
                    caption: "Color"
                    onTriggered: Capture.pickColor()
                }
                CaptureTile {
                    id: _textTile
                    offered: Capture.canCopyText
                    glyph: "󱄽"
                    label: "Copy Text"
                    caption: "Text"
                    onTriggered: Capture.copyText()
                }
            }
        }
    }
}
