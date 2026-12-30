import QtQuick
import Quickshell
import "../../../config"
import "../../common"

// a name, its sentence and a text field where the other rows' controls sit. What is typed counts only on Enter
Item {
    id: root

    property string label: ""
    property string description: ""
    // what the field holds while nobody types, and what Escape puts back
    property string value: ""
    property string placeholder: ""
    property int maximumLength: 80
    property string accessibleName: root.label
    property string accessibleNote: ""
    // what a settings search lands on and lights
    property string searchKey: ""
    property real topRadius: 0
    property real bottomRadius: 0
    property real cardInset: 1
    readonly property bool editing: _input.activeFocus

    signal submitted(string text)
    signal reverted()

    function revert(): void {
        _input.text = root.value
        root.reverted()
    }
    function focusField(): void { _input.forceActiveFocus(Qt.TabFocusReason) }
    // an edit breaks a binding, so a new value is written in by hand
    onValueChanged: _input.text = root.value

    width: parent ? parent.width : 0
    height: Math.max(Metrics.ampleRowH, Metrics.snap4Up(_words.implicitHeight + 24))

    Column {
        id: _words
        anchors { left: parent.left; leftMargin: Metrics.amplePad; right: _field.left; rightMargin: Metrics.ampleGap
            verticalCenter: parent.verticalCenter }
        spacing: 3
        ShellText {
            width: parent.width
            text: root.label
            elide: Text.ElideRight
            color: Theme.text
            font.pixelSize: Settings.fontAmple
        }
        ShellText {
            visible: text.length > 0
            width: parent.width
            text: root.description
            wrapMode: Text.WordWrap
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
            lineHeight: 1.15
        }
    }
    Rectangle {
        id: _field
        anchors { right: parent.right; rightMargin: Metrics.amplePad; verticalCenter: parent.verticalCenter }
        // as wide as the page's sliders, and never more than half the row
        width: Math.min(Metrics.ampleSliderW, Metrics.snap4Down(parent.width / 2))
        height: Metrics.ampleControlH
        radius: Theme.radiusField
        antialiasing: true
        color: Theme.menuControl
        transform: PixelSnap { item: _field; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
        OutlineBorder {
            radius: _field.radius
            outlineColor: _input.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha) : Theme.menuControlLine
            ColorFade on outlineColor {}
        }
        ShellTextInput {
            id: _input
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            font.pixelSize: Settings.fontAmpleControl
            onAccepted: root.submitted(text)
            // selected from its end, so a name longer than the field shows how it starts
            function _showStart(): void { if (activeFocus) select(text.length, 0); else cursorPosition = 0 }
            onActiveFocusChanged: _showStart()
            onTextChanged: if (text === root.value) Qt.callLater(_input._showStart)
            Component.onCompleted: { text = root.value; _showStart() }
            Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
            Keys.onEscapePressed: event => { root.revert(); _input.focus = false; event.accepted = true }
            maximumLength: root.maximumLength
            Accessible.name: root.accessibleName
            Accessible.description: root.accessibleNote.length > 0 ? root.accessibleNote : root.description
            revealTarget: root
            placeholder: root.placeholder
        }
    }
}
