import QtQuick
import Quickshell
import "../../../config"
import "../../common"

// what a click on the row does, as the button it is: a word or a lone symbol in the accent's colour read as a value. The
// row takes the click, so this only looks the part
Rectangle {
    id: root

    property string label: ""
    property bool hovered: false
    property bool pressed: false
    property color accentColor: Theme.accent

    // the width its words ask for; the row caps it
    readonly property int natural: Metrics.snap4Up(_label.implicitWidth + 24)

    width: root.natural
    height: Math.min(Metrics.rowHeightFor(32), parent.height - 12)
    radius: Theme.radiusField
    antialiasing: true
    color: Theme.buttonFill(root.accentColor, root.hovered, root.pressed)
    transform: PixelSnap { item: root; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
    ColorFade on color {}

    OutlineBorder {
        radius: root.radius
        outlineColor: Theme.buttonLine(root.accentColor, root.hovered, root.pressed)
        ColorFade on outlineColor {}
    }
    ShellText {
        id: _label
        anchors.centerIn: parent
        width: Math.max(0, Math.min(implicitWidth, parent.width - 12))
        text: root.label
        elide: Text.ElideRight
        color: root.hovered ? Theme.text : Theme.withAlpha(Theme.text, 0.85)
        font.pixelSize: Settings.fontAmpleControl
        ColorFade on color {}
    }
}
