import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

// what can be done with the look in use: one that is not kept yet is saved under a name typed here, a saved one removed
Column {
    id: root

    // the saved look in use, or "" while what shows is not one
    property string savedName: ""
    readonly property bool isRadiusGroup: true
    readonly property Item radiusColumn: root
    readonly property bool ample: parent?.ample === true
    readonly property int _pad: root.ample ? Metrics.amplePad : 14
    property bool _naming: false
    property string _draft: ""

    width: parent ? parent.width : 0

    function _close(): void {
        const held = _name.activeFocus
        root._naming = false
        root._draft = ""
        _name.focus = false
        // the keys go on from the row that opened the field, or from the one that took its place once it was saved
        if (held) Qt.callLater(() => { if (root.visible) (_saveRow.visible ? _saveRow : _removeRow).forceActiveFocus() })
    }
    // an empty field takes the name it shows; a name in use takes the new look
    function _save(): void {
        if (root._naming && Looks.save(root._draft).length > 0) root._close()
    }
    onSavedNameChanged: { _arm.clear(); root._close() }
    onVisibleChanged: if (!visible) root._close()
    ArmConfirm { id: _arm }

    InlineOptionRow {
        id: _saveRow
        visible: root.savedName.length === 0
        flush: true
        glyph: "󰐕"
        label: "Save this look"
        description: "Keeps the colors and shape you have now under a name"
        status: Looks.full ? "Full, remove one first" : root._naming ? "Name it" : ""
        interactive: !Looks.full
        highlighted: root._naming
        onTriggered: {
            if (root._naming) { root._close(); return }
            root._naming = true
            Qt.callLater(() => { if (root._naming) _name.forceActiveFocus() })
        }
    }
    InlineOptionRow {
        id: _removeRow
        readonly property bool _armed: _arm.key === root.savedName && root.savedName.length > 0
        visible: root.savedName.length > 0
        flush: true
        glyph: "󰆴"
        label: "Remove " + root.savedName
        status: _armed ? "Press again" : ""
        warning: _armed
        onTriggered: if (_arm.press(root.savedName)) Looks.remove(root.savedName)
    }

    Item {
        width: parent.width
        height: root._naming ? _field.height + (root.ample ? 16 : 10) : 0
        visible: height > 0.5
        clip: true
        enabled: root._naming
        Disclosure on height {}

        Rectangle {
            id: _field
            x: root._pad
            y: 2
            width: Math.max(0, parent.width - root._pad * 2)
            height: Metrics.rowHeightFor(36)
            radius: Theme.radiusField
            antialiasing: true
            color: Theme.menuControl
            transform: PixelSnap { item: _field; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
            OutlineBorder {
                radius: _field.radius
                outlineColor: _name.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha) : Theme.menuControlLine
                ColorFade on outlineColor {}
            }
            ShellTextInput {
                id: _name
                anchors { left: parent.left; leftMargin: 12; right: _ok.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: root._draft
                onTextEdited: root._draft = text
                onAccepted: root._save()
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
                Keys.onEscapePressed: event => { root._close(); event.accepted = true }
                maximumLength: 24
                Accessible.name: "Name for this look"
                revealTarget: _field
                placeholder: root._naming ? Looks.freeName() : ""
            }
            IconButton {
                id: _ok
                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                buttonSize: 28
                glyph: "󰌑"
                accessibleName: "Save this look"
                onTriggered: root._save()
            }
        }
    }
}
