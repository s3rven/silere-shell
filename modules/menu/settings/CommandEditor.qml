pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Column {
    id: root

    property string settingKey: ""
    property string label: "Command"
    property string example: ""
    property bool editingEnabled: true
    property string savedHint: "Saved. Used by the matching shortcut."
    property string emptyHint: "Enter a program and its arguments; empty disables the shortcut."
    property string inputDescription: "Program and arguments"
    readonly property string savedValue: String(ShellSettings[root.settingKey] ?? "")
    property string draft: root.savedValue
    readonly property bool dirty: root.draft !== root.savedValue
    readonly property bool _canEdit: root.enabled && root.visible
        && root.editingEnabled
    readonly property string validationMessage: root.validationFor(root.draft)
    // a settings page's own editor: the hint in here takes the page's larger type with it
    readonly property bool ample: true

    width: parent ? parent.width : 0

    function validationFor(text: string): string {
        const schema = ShellSettings.schemaFor(root.settingKey)
        if (!schema || !schema.re.test(text)) return "Use one line, up to 256 characters."
        if (text.trim().length === 0) return ""
        if (Settings.splitCommand(text).length === 0)
            return "Enter a program and close any quotes or escapes."
        return ""
    }

    function revert(): void {
        root.draft = root.savedValue
        _input.focus = false
    }

    // Enter saves and leaves the keyboard in the field; Escape, Revert and leaving the page take it out
    function save(): void {
        if (!root._canEdit || !root.dirty || root.validationMessage.length > 0) return
        ShellSettings.setValue(root.settingKey, root.draft.trim())
        root.draft = root.savedValue
    }

    onSavedValueChanged: root.draft = root.savedValue
    onEditingEnabledChanged: root.revert()
    Connections {
        target: MenuState
        function onSettingsActiveChanged() { if (!MenuState.settingsActive) root.revert() }
        function onSettingsSectionChanged() { root.revert() }
    }
    onEnabledChanged: if (!enabled) root.revert()
    onVisibleChanged: if (!visible) root.revert()

    Item {
        width: parent.width
        height: Math.max(Metrics.rowHeightFor(40), Metrics.snap4Up(_label.implicitHeight + 12))
        ShellText {
            id: _label
            x: Metrics.amplePad
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - x * 2)
            text: root.label
            color: Theme.text
            font.pixelSize: Settings.fontAmple
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }
    }

    Rectangle {
        id: _field
        x: Metrics.amplePad
        width: Math.max(0, parent.width - x * 2)
        height: 4 * Math.ceil(Math.max(Metrics.rowHeightFor(36), _input.implicitHeight + 20) / 4)
        radius: Theme.radiusField
        color: Theme.menuControl
        transform: PixelSnap { item: _field; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
        OutlineBorder {
            radius: parent.radius
            outlineWidth: 1
            outlineColor: root.validationMessage.length > 0 ? Theme.warning
                : _input.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha)
                : Theme.menuControlLine
            ColorFade on outlineColor {}
        }
        ShellTextInput {
            id: _input
            anchors.fill: parent
            anchors.margins: 10
            enabled: root._canEdit
            font.pixelSize: Settings.fontAmpleControl
            text: root.draft
            onTextEdited: root.draft = text
            onAccepted: root.save()
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
            Keys.onEscapePressed: event => { root.revert(); event.accepted = true }
            // keep a too-long paste visible for validation instead of silently saving a truncated command
            maximumLength: 4096
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            Accessible.name: root.label
            Accessible.description: root.validationMessage.length > 0
                ? root.validationMessage : root.inputDescription
            revealTarget: _field
            placeholder: root.example
        }
    }

    Item { width: 1; height: 8 }
    HintText {
        text: root.validationMessage.length > 0 ? root.validationMessage
            : root.dirty ? "Unsaved changes"
            : root.draft.trim().length === 0 ? root.emptyHint
            : root.savedHint
        textColor: root.validationMessage.length > 0 ? Theme.menuTextWarning : Theme.menuTextDetail
    }

    Item {
        width: parent.width
        height: Metrics.rowHeightFor(44)
        Row {
            anchors.right: parent.right
            anchors.rightMargin: Metrics.amplePad
            spacing: 8
            // each goes disabled once nothing is unsaved, which drops a keyboard focus: it goes back to the field
            ActionButton {
                label: "Revert"
                enabled: root._canEdit && root.dirty
                onTriggered: {
                    const keyboard = activeFocus
                    root.revert()
                    if (keyboard) _input.forceActiveFocus(Qt.TabFocusReason)
                }
            }
            ActionButton {
                label: "Save"
                emphasis: true
                enabled: root._canEdit && root.dirty && root.validationMessage.length === 0
                onTriggered: {
                    const keyboard = activeFocus
                    root.save()
                    if (keyboard) _input.forceActiveFocus(Qt.TabFocusReason)
                }
            }
        }
    }
}
