import QtQuick
import "../../../config"
import "../../common"

Item {
    id: root

    property string glyph:     ""
    property string accessibleName: ""
    property bool   available: false
    property bool   lit: false
    property int    glyphSize: Settings.fontSize + 9
    readonly property bool interactive: root.enabled && root.visible && root.available

    signal triggered()

    function activate(): void {
        if (root.interactive) root.triggered()
    }

    implicitWidth: 40
    implicitHeight: 44
    width: implicitWidth
    height: implicitHeight
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    opacity: root.interactive ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity {
        NumberAnimation { duration: Motion.fast }
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.focusable: root.interactive
    Accessible.onPressAction: root.activate()
    KeyboardFocus { interactive: control ? control.Accessible.focusable : false; listNavigation: true; onActivated: { if (control) control.Accessible.pressAction() } }

    HoverHandler { id: _hover; enabled: root.interactive; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        id: _tap
        enabled: root.interactive
        onTapped: {
            root.activate()
        }
    }

    readonly property PressSpring _give: PressSpring { pressed: _tap.pressed; length: 40 }

    ShellText {
        anchors.centerIn: parent
        scale: root._give.scale
        text: root.glyph
        color: root.lit ? (_hover.hovered || _tap.pressed ? Theme.mix(Theme.accentInk, Theme.text, 0.35) : Theme.accentInk)
            : _hover.hovered || _tap.pressed ? Theme.withAlpha(Theme.text, 0.92) : Theme.withAlpha(Theme.text, 0.55)
        font.pixelSize: root.glyphSize
        ColorFade on color {}
    }
}
