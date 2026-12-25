import QtQuick
import "../../config"

// the one-line field every box in the shell types into. The box around it stays with its owner, which names it as
// revealTarget so a list scrolls the whole box into view
TextInput {
    id: root

    property string placeholder: ""
    property color placeholderColor: Theme.menuTextDetail
    property alias revealTarget: _scroll.revealTarget

    activeFocusOnTab: true
    clip: true
    verticalAlignment: TextInput.AlignVCenter
    color: Theme.text
    selectionColor: Theme.withAlpha(Theme.accent, 0.4)
    font.family: Settings.font
    font.pixelSize: Settings.fontSize

    FocusScroll { id: _scroll }

    ShellText {
        anchors.fill: parent
        verticalAlignment: Text.AlignVCenter
        visible: root.text.length === 0
        text: root.placeholder
        color: root.placeholderColor
        font.pixelSize: root.font.pixelSize
        elide: Text.ElideRight
    }
}
