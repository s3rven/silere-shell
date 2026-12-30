pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool armed: true

    // one list, so a row reused in another panel does not leave its service keyed to the first
    readonly property bool anyOpen: {
        const list = OverlayCoordinator.popups
        for (let i = 0; i < list.length; i++) {
            if (list[i].controlSurface && list[i].open) return true
        }
        return false
    }

    // the rows for the backlight, the keyboard light, external displays and Night Light: on Home, and in the brightness
    // dropdown, which showed what Home had last read while their services asked about the menu alone
    readonly property bool lightsShown: (MenuState.open && MenuState.homeActive)
        || (ControlPopupState.open && ControlPopupState.kind === "brightness")

    // an open panel already showing this level's slider, Home's or that pill's dropdown, so the OSD need not repeat it;
    // the microphone is a click away in both
    function showsLevel(kind: string): bool {
        if (kind !== "volume" && kind !== "brightness") return false
        return (MenuState.homeActive && MenuState.homeLevelsShown) || (ControlPopupState.open && ControlPopupState.kind === kind)
    }

    // what a compositor shortcut opens, named once here instead of in each caller
    function keybindToggle(surface: string): string {
        if (surface === "menu") return MenuState.keybindToggle()
        if (surface === "tray") return TrayMenuState.keybindToggle()
        if (surface === "calendar") return CalendarState.keybindToggle()
        if (surface === "quick") return QuickActionsState.keybindToggle()
        if (surface === "dnd" || surface === "bar") return QuickActionsState.keybindSwitch(surface)
        return "error: no shortcut surface named " + surface
    }
}
