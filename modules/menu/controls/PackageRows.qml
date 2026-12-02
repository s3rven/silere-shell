pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"

// the package manager's state with Check and Update, and the pending packages under a fold: Settings › System ›
// Overview has it, and the bar's update pill drops it down
CollapsibleSection {
    id: root

    property bool animationActive: true
    // the pending list; the pill's dropdown starts with it open
    property bool listOpen: false
    readonly property bool _packagesAvailable: Updates.count > 0 && Updates.packages.length > 0
    on_PackagesAvailableChanged: if (!root._packagesAvailable) root.listOpen = false
    // the update now runs in a terminal: a dropdown gets out of its way
    signal upgradeStarted()

    UpdateStatusCard {
        animationActive: root.animationActive
        glyph: Updates.isChecking ? "󰓦"
            : Updates.lastFailed || Updates.upgradeError.length > 0 ? "󰀦" : Updates.icon
        title: "Packages"
        status: Updates.statusText
        meta: Updates.managerLabel
        detail: Updates.lastFailed ? Updates.lastError
            + (Updates.lastCheckedText.length > 0 ? " · Last successful check " + Updates.lastCheckedText : "")
            : Updates.sourcesText.length > 0
                ? Updates.sourcesText + (Updates.lastCheckLabel.length > 0 ? " · " + Updates.lastCheckLabel : "")
                : Updates.lastCheckLabel
        detailError: Updates.lastFailed
        statusColor: Updates.lastFailed || Updates.upgradeError.length > 0 ? Theme.warning
            : Updates.isChecking || Updates.upgrading ? Theme.accent
            : Updates.enabled && Updates.ready && Updates.count === 0 ? Theme.success
            : Updates.count > 0 ? Theme.accent : Theme.subtext
        busy: Updates.isChecking

        primaryLabel: !SystemTools.ready ? "Detecting…"
            : !Updates.supported ? "Unavailable"
            : !ShellSettings.updatesWidget ? "Off"
            : Updates.isChecking ? "Checking…" : "Check"
        primaryGlyph: "󰓦"
        primaryEnabled: SystemTools.ready && Updates.supported
            && ShellSettings.updatesWidget && !Updates.isChecking && !Updates.upgrading
        onPrimaryTriggered: Updates.refresh()

        secondaryText: "Update"
        secondaryGlyph: "󰅢"
        secondaryShown: Updates.count > 0 && Settings.terminalPrefix.length > 0 && Updates.upgradeArgv.length > 0
        secondaryEnabled: !Updates.upgrading && !Updates.isChecking
        onSecondaryTriggered: {
            Updates.startUpgrade(Settings.inTerminal(Updates.upgradeArgv))
            root.upgradeStarted()
        }
    }
    InlineOptionRow {
        visible: Updates.available && Updates.repoCount + Updates.aurCount > 0 && SystemTools.hasXdgOpen
            && (Updates.manager === "pacman" || Updates.manager === "aur")
        glyph: "󰖟"
        label: "Arch Linux news"
        status: "Before updating"
        onTriggered: {
            Compositor.launch(["xdg-open", "https://archlinux.org/news/"])
            OverlayCoordinator.closeAll()
        }
    }
    ControlRow {
        glyph: "󰏗"
        title: Updates.lastFailed || !Updates.ready ? "Last known updates" : "Pending packages"
        valueText: Updates.packages.length < Updates.count
            ? Updates.packages.length + " of " + Updates.count : String(Updates.count)
        visible: root._packagesAvailable
        expandable: true
        expanded: root.listOpen && root._packagesAvailable
        onExpandToggled: root.listOpen = !root.listOpen
        onActivated: root.listOpen = !root.listOpen
    }
    CollapsibleSection {
        id: _packagesFold
        expanded: root.listOpen && root._packagesAvailable
        EntryList {
            model: _packagesFold.expanded || _packagesFold.layoutPresent ? Updates.packages : []
            textRole: "name"
            trailingRole: "to"
            emphasisRole: "aur"
            trailingSuffix: "AUR"
        }
    }
    HintText {
        visible: Updates.backgroundDeferred && Updates.supported
            && (Updates.ready || Updates.isChecking || Updates.lastFailed)
        text: "Automatic checks are paused on a metered connection."
    }
}
