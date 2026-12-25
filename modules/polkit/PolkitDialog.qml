pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../common"

// polkit asking for a password: what wants it, the field, and the action's id so a prompt can be checked. It holds the
// keyboard until answered or cancelled; a click beside it does nothing, since a stray one should not cancel
PanelWindow {
    id: win

    screen: PolkitPrompt.surfaceScreen
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "silere-polkit"
    // fading out, the keys and clicks go back to the app at once
    WlrLayershell.keyboardFocus: win.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; left: true; right: true; bottom: true }
    mask: win.open ? null : _noInput
    Region { id: _noInput }
    ContextMenuGuard {}
    BackgroundEffect.blurRegion: Region {
        item: Theme.frosted && Theme.popup.a < 1 && win.open ? _fill : null
        radius: Math.round(_fill.radius)
    }

    readonly property QtObject flow: PolkitPrompt.flow
    readonly property bool open: PolkitPrompt.open

    // what the card says stays while it fades, after the request itself is gone
    property string _message: ""
    property string _actionId: ""
    property var _identities: []
    property bool _waiting: false
    property bool _revealed: false
    function _take(): void {
        if (!win.flow) return
        win._message = String(win.flow.message || "").trim()
        win._actionId = String(win.flow.actionId || "")
        win._identities = win.flow.identities ?? []
        win._waiting = false
        win._tried = false
        win._refused = false
        win._revealed = false
        _pw.text = ""
        _pw.forceActiveFocus()
    }
    onFlowChanged: win._take()
    // answered, cancelled here or by polkit: nothing typed outlives the prompt, not even through the fade
    onOpenChanged: if (!win.open) _pw.text = ""
    Component.onCompleted: win._take()

    // a password was sent for the account shown, and it was refused
    property bool _tried: false
    property bool _refused: false
    readonly property var _identity: win.flow ? win.flow.selectedIdentity : null
    function identityName(identity): string {
        if (!identity) return ""
        return String(identity.displayName || identity.string || "")
    }
    function _nextIdentity(): void {
        if (!win.flow || win._identities.length < 2) return
        const at = win._identities.indexOf(win._identity)
        // Quickshell ends the first account's session here and reports that as a refused password
        win._tried = false
        win._refused = false
        win.flow.selectedIdentity = win._identities[(at + 1) % win._identities.length]
        win._waiting = false
        _pw.text = ""
        _pw.forceActiveFocus()
    }

    readonly property bool _canType: win.open && !!win.flow && win.flow.isResponseRequired && !win._waiting
    function _submit(): void {
        if (!win._canType || _pw.text.length === 0) return
        win._waiting = true
        win._tried = true
        win._refused = false
        // pasted with its line break, a right password would be refused
        win.flow.submit(_pw.text.replace(/[\r\n]+/g, ""))
        _pw.text = ""
    }
    function cancel(): void {
        if (win.flow && !win.flow.isCompleted) win.flow.cancelAuthenticationRequest()
    }

    Connections {
        target: win.flow
        function onAuthenticationFailed() {
            win._waiting = false
            win._refused = win._tried
            if (win._refused && !ShellSettings.reduceMotion) _shake.restart()
            _pw.forceActiveFocus()
        }
        function onIsResponseRequiredChanged() {
            if (win.flow.isResponseRequired) win._waiting = false
        }
    }

    // a prompt's echo request wins over the eye: a one-time code may be shown, a password never is unless asked
    readonly property bool _shownInClear: !!win.flow && (win.flow.responseVisible || win._revealed)
    readonly property string _prompt: {
        const raw = win.flow ? String(win.flow.inputPrompt || "").trim().replace(/:$/, "") : ""
        const who = win.identityName(win._identity)
        if (raw.length > 0 && raw.toLowerCase() !== "password") return raw
        return who.length > 0 ? "Password for " + who : "Password"
    }
    readonly property string _note: {
        if (!win.flow) return ""
        const extra = String(win.flow.supplementaryMessage || "").trim()
        if (extra.length > 0) return extra
        if (win._waiting) return "Checking…"
        return win._refused ? "That password didn't work. Try again." : ""
    }
    readonly property bool _noteIsError: !!win.flow && !win._waiting
        && (win.flow.supplementaryIsError || (win._refused && String(win.flow.supplementaryMessage || "").length === 0))

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: win.open ? 0.32 : 0
        MotionBehavior on opacity { NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
    }

    Item {
        id: _card
        readonly property int pad: 20
        width: Metrics.snap4Up(Math.min(win.width - 48, 388 * ShellSettings.uiScale))
        height: Metrics.snap4Up(_content.implicitHeight + 2 * pad)
        x: Metrics.snap4((win.width - width) / 2)
        y: Metrics.snap4((win.height - height) / 2.4) + Math.round(_card.rise)
        // it rises a little as it fades in: moved, not scaled, so its type is never resampled
        opacity: win.open ? 1 : 0
        MotionBehavior on opacity {
            id: _cardFade
            NumberAnimation { duration: _cardFade.targetValue > 0 ? Motion.popInFade : Motion.popOut; easing.type: Easing.OutCubic }
        }
        property real rise: win.open ? 0 : 8
        MotionBehavior on rise {
            id: _cardRise
            NumberAnimation { duration: _cardRise.targetValue < 1 ? Motion.popIn : Motion.popOut; easing.type: Easing.OutCubic }
        }
        // from the buttons too: keys climb to here from whatever holds the focus
        Keys.onEscapePressed: event => { win.cancel(); event.accepted = true }
        transform: Translate { id: _shakeAt }
        SequentialAnimation {
            id: _shake
            NumberAnimation { target: _shakeAt; property: "x"; to: -8; duration: Motion.ms(45); easing.type: Easing.OutQuad }
            NumberAnimation { target: _shakeAt; property: "x"; to: 7; duration: Motion.ms(70); easing.type: Easing.InOutQuad }
            NumberAnimation { target: _shakeAt; property: "x"; to: -4; duration: Motion.ms(60); easing.type: Easing.InOutQuad }
            NumberAnimation { target: _shakeAt; property: "x"; to: 0; duration: Motion.ms(55); easing.type: Easing.OutQuad }
        }

        Loader {
            active: ShellSettings.barShadow
            anchors.fill: parent
            sourceComponent: FloatingShadow {
                hollow: _fill.color.a < 0.999
                radius: _fill.radius
                atBottom: false
            }
        }
        Rectangle {
            id: _fill
            anchors.fill: parent
            radius: Math.min(Theme.surfaceRadius, Theme.radiusPanel)
            antialiasing: true
            color: Theme.popup
            OutlineBorder { radius: _fill.radius; outlineColor: Theme.outline }
        }

        Column {
            id: _content
            x: _card.pad
            y: _card.pad
            width: _card.width - 2 * _card.pad
            spacing: 14

            Row {
                width: parent.width
                spacing: 12

                Rectangle {
                    id: _mark
                    width: Metrics.rowHeightFor(32)
                    height: width
                    radius: Theme.radiusInline
                    antialiasing: true
                    color: Theme.blend(Theme.menuControl, Theme.accent, ShellSettings.highContrast ? 0.24 : 0.14)
                    ShellText {
                        anchors.centerIn: parent
                        text: "󰌾"
                        color: Theme.mix(Theme.accentInk, Theme.text, 0.10)
                        font.pixelSize: Settings.fontSize + 3
                    }
                }

                ShellText {
                    width: parent.width - _mark.width - parent.spacing
                    anchors.verticalCenter: _mark.verticalCenter
                    text: "Authentication required"
                    color: Theme.text
                    font.pixelSize: Settings.fontSize + 3
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            ShellText {
                width: parent.width
                visible: text.length > 0
                text: win._message
                color: Theme.mix(Theme.text, Theme.menuTextDetail, 0.35)
                font.pixelSize: Settings.fontSize
                wrapMode: Text.Wrap
                maximumLineCount: 6
                elide: Text.ElideRight
                lineHeight: 1.1
            }

            // two or more people may answer (an admin group): the one asked is a click away
            Row {
                visible: win._identities.length > 1
                spacing: 10
                ShellText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Answer as"
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                }
                ActionButton {
                    glyph: "󰀄"
                    label: win.identityName(win._identity)
                    accessibleName: "Answer as " + win.identityName(win._identity) + ", click for another"
                    onTriggered: win._nextIdentity()
                }
            }

            Column {
                width: parent.width
                spacing: 6

                Rectangle {
                    id: _field
                    width: parent.width
                    height: Metrics.rowHeightFor(38)
                    radius: Theme.radiusField
                    antialiasing: true
                    color: Theme.menuControl
                    // a fingerprint reader or the check holds it: it waits, quieter, with nothing asking to be typed
                    opacity: win._canType || _pw.text.length > 0 ? 1 : 0.6
                    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
                    OutlineBorder {
                        radius: _field.radius
                        outlineColor: win._noteIsError ? Theme.withAlpha(Theme.error, 0.5)
                            : _pw.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha)
                            : Theme.menuControlLine
                        ColorFade on outlineColor {}
                    }

                    TextInput {
                        id: _pw
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: _reveal.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        activeFocusOnTab: true
                        readOnly: !win._canType
                        echoMode: win._shownInClear ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            | (win._shownInClear ? 0 : Qt.ImhHiddenText)
                        Accessible.name: win._prompt
                        color: Theme.text
                        selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                        font.family: Settings.font
                        font.pixelSize: Settings.fontSize
                        clip: true
                        onAccepted: win._submit()
                        Keys.onEscapePressed: event => { win.cancel(); event.accepted = true }

                        ShellText {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: _pw.text.length === 0 && win._canType
                            text: win._prompt
                            color: Theme.menuTextQuiet
                            font.pixelSize: Settings.fontSize
                            elide: Text.ElideRight
                        }
                    }

                    IconButton {
                        id: _reveal
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        anchors.verticalCenter: parent.verticalCenter
                        buttonSize: 28
                        visible: !!win.flow && !win.flow.responseVisible
                        glyph: win._revealed ? "󰈉" : "󰈈"
                        accessibleName: win._revealed ? "Hide password" : "Show password"
                        enabled: _pw.text.length > 0
                        Accessible.checkable: true
                        Accessible.checked: win._revealed
                        onTriggered: {
                            win._revealed = !win._revealed
                            _pw.forceActiveFocus()
                        }
                    }
                }

                ShellText {
                    width: parent.width
                    visible: text.length > 0
                    text: win._note
                    color: win._noteIsError ? Theme.error : Theme.menuTextDetail
                    font.pixelSize: Settings.fontCaption
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }

            Item {
                width: parent.width
                height: _cancel.height

                ShellText {
                    anchors.left: parent.left
                    anchors.right: _cancel.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: win._actionId
                    color: Theme.menuTextQuiet
                    font.pixelSize: Settings.fontMicro
                    elide: Text.ElideMiddle
                }
                ActionButton {
                    id: _cancel
                    anchors.right: _ok.left
                    anchors.rightMargin: 8
                    label: "Cancel"
                    onTriggered: win.cancel()
                }
                ActionButton {
                    id: _ok
                    anchors.right: parent.right
                    label: "Authenticate"
                    emphasis: true
                    enabled: win._canType && _pw.text.length > 0
                    onTriggered: win._submit()
                }
            }
        }
    }
}
