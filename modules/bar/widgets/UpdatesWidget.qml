import QtQuick
import "../../../config"
import "../../../services"

StatusActionPill {
    id: root
    property var screen: null

    readonly property bool _warning: !Updates.upgrading && (Updates.checkBroken || Updates.upgradeError.length > 0)

    show: Updates.available || Updates.manualCheck || Updates.upgrading || root._warning
    busy: Updates.isChecking && !Updates.upgrading
    // a running check blocks another refresh, not the package details
    interactive: show

    glyph: root._warning ? "󰀦" : Updates.icon
    accessibleName: Updates.statusText.length > 0
        ? "System updates, " + Updates.statusText : "System updates"
    glyphColor: root._warning ? Theme.barWarning : Theme.barAccentMark
    text: Updates.upgrading ? (expanded || Updates.upgradeFraction.length === 0
            ? Updates.upgradeText : Updates.upgradeFraction)
        : expanded ? Updates.statusText
            + (Updates.lastFailed && Updates.upgradeError.length === 0 ? " · " + Updates.lastError : "")
        : Updates.count > 0 ? String(Updates.count) : ""
    sideValue: Updates.upgrading ? Updates.upgradeFraction : Updates.count > 0 ? String(Updates.count) : ""

    // how far an update has got, on the track the volume and battery pills draw their level on
    levelValue: Updates.upgrading && Updates.upgradeFraction.length > 0 ? Updates.upgradeProgress : -1
    levelVisible: true
    ringsLevel: false

    onActivated: if (root.canActivate) ControlPopupState.toggleAt("updates", root, root.screen)
    hasSecondary: !root.busy && !Updates.upgrading
    onSecondaryActivated: if (root.hasSecondary) Updates.refresh()
}
