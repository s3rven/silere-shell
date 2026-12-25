import QtQuick
import "../../config"

// the icon at the head of a row, in the slot every row shares. Centred by what it draws: the icon font's glyphs are
// wider than their advance, and AlignHCenter, going by the advance, set them two pixels right of the rows beside
Item {
    id: root

    property string text: ""
    property color color: Theme.withAlpha(Theme.subtext, 0.85)
    property alias font: _text.font

    implicitWidth: Metrics.glyphSlotWidth
    implicitHeight: _text.implicitHeight
    width: implicitWidth
    height: implicitHeight

    ShellText {
        id: _text
        anchors.centerIn: parent
        text: root.text
        color: root.color
        font.pixelSize: Settings.iconSize + 2
    }
}
