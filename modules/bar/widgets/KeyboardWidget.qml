import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Pill {
    id: root
    property var screen: null
    readonly property bool show: ShellSettings.barShowKeyboard && InputState.available
    readonly property bool layoutVisible: show || opacity > 0.001
    collapsed: !show
    visible: layoutVisible
    opacity: show ? 1 : 0
    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
    glyph: InputState.capsLock ? "󰘲" : "󰌌"
    glyphColor: InputState.capsLock ? Theme.barWarning : Theme.barSubtext
    text: [root.expanded ? root._hoverLayout : InputState.shortLayout, InputState.capsLock ? "CAPS" : ""]
        .filter(part => part.length > 0).join(" ")
    // the hover cuts a long layout name, never the CAPS after it
    readonly property string _hoverLayout: InputState.capsLock ? _layoutFit.elidedText : InputState.layout
    TextMetrics {
        id: _layoutFit
        font.family: Settings.fontForText(InputState.layout)
        font.pixelSize: Settings.fontSize
        text: InputState.layout
        elide: Text.ElideRight
        // two px under the pill's own cut, which also counts the overhang an advance leaves out
        elideWidth: Math.max(0, root.maxTextWidth - _capsAdvance.advanceWidth - 2)
    }
    TextMetrics { id: _capsAdvance; font: _layoutFit.font; text: " CAPS" }
    // the hover shows the full layout name, as long as the other widgets' details get
    maxTextWidth: Math.round((compact ? 150 : 260) * Metrics.typeGain)
    accessibleName: ["Keyboard", InputState.layout,
        InputState.capsAvailable ? (InputState.capsLock ? "Caps Lock on" : "Caps Lock off") : ""]
        .filter(part => part.length > 0).join(", ")
    // a click cycles layouts: with one there is nothing to cycle, so no hover fill or press promising one
    interactive: root.show && InputState.layout.length > 0 && Compositor.keyboardLayoutCount !== 1
    onActivated: if (root.canActivate) Compositor.cycleKeyboardLayout()
    pressed: _tap.pressed
    TapHandler { id: _tap; enabled: root.canActivate; onTapped: root.activated() }
}
