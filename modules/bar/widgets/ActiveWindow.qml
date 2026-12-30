import QtQuick
import Quickshell
import "../../../services"

// the window with the focus, for the bar on its screen: none while the focus is on another
QtObject {
    id: root

    required property ShellScreen screen
    // its menu can take the focus off the window it is for, and Sway then names none
    property bool menuOpen: false

    readonly property string monitorName: Compositor.monitorName(root.screen)
    readonly property var    toplevel:     root.menuOpen ? ControlPopupState.window : Compositor.activeToplevel
    readonly property string _output:      toplevel ? String(toplevel.output || "") : ""
    readonly property bool   present:      toplevel !== null && toplevel !== undefined
                                           && (_output === monitorName
                                               || (_output.length === 0 && Compositor.focusedMonitor === monitorName))
    readonly property string ref:          present ? String(toplevel?.ref ?? "") : ""
    readonly property string title:        present ? (toplevel?.title ?? "") : ""
    readonly property string app:          present
        ? String(toplevel?.appId || toplevel?.cls || toplevel?.initialClass || "") : ""

    // a click on what stands for it opens its menu, for the window it was over
    function openMenu(source: Item): void {
        if (!root.menuOpen) ControlPopupState.window = Compositor.activeToplevel
        ControlPopupState.toggleAt("window", source, root.screen)
    }
}
