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
    property bool _naming: false
    property string _draft: ""

    width: parent ? parent.width : 0

    function _close(): void {
        root._naming = false
        root._draft = ""
        _name.focus = false
    }
    // an empty field takes the name it shows; a name in use takes the new look
    function _save(): void {
        if (root._naming && Looks.save(root._draft).length > 0) root._close()
    }
    onSavedNameChanged: { _arm.clear(); root._close() }
    onVisibleChanged: if (!visible) root._close()
    ArmConfirm { id: _arm }

    InlineOptionRow {
        visible: root.savedName.length === 0
        glyph: "󰐕"
        label: "Save this look"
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
        readonly property bool _armed: _arm.key === root.savedName && root.savedName.length > 0
        visible: root.savedName.length > 0
        glyph: "󰆴"
        label: "Remove " + root.savedName
        status: _armed ? "Press again" : ""
        warning: _armed
        onTriggered: if (_arm.press(root.savedName)) Looks.remove(root.savedName)
    }

    Item {
        width: parent.width
        height: root._naming ? _field.height + 10 : 0
        visible: height > 0.5
        clip: true
        enabled: root._naming
        Disclosure on height {}

        Rectangle {
            id: _field
            x: 14
            y: 2
            width: Math.max(0, parent.width - 28)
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
            TextInput {
                id: _name
                activeFocusOnTab: true
                anchors { left: parent.left; leftMargin: 12; right: _ok.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: root._draft
                onTextEdited: root._draft = text
                onAccepted: root._save()
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
                Keys.onEscapePressed: event => { root._close(); event.accepted = true }
                maximumLength: 24
                selectByMouse: true
                color: Theme.text
                selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                font.family: Settings.font
                font.pixelSize: Settings.fontSize
                clip: true
                Accessible.name: "Name for this look"
                FocusScroll { revealTarget: _field }
                ShellText {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: _name.text.length === 0
                    text: root._naming ? Looks.freeName() : ""
                    color: Theme.menuTextDetail
                    font.pixelSize: Settings.fontSize
                }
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
