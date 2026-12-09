pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Column {
    id: root

    property bool animationActive: true
    property bool _changesOpen: false
    property bool _notesOpen: true
    // the installed release's notes start folded: Overview is visited for other things far more often
    property bool _installedNotesOpen: false
    property bool _recentOpen: false
    property bool _installArmed: false
    property real _installArmedAtMs: 0

    function _disarmInstall(): void {
        root._installArmed = false
        _installConfirm.stop()
    }

    function _triggerShellAction(): void {
        if (!ShellUpdate.pending) {
            root._disarmInstall()
            ShellUpdate.check()
            return
        }
        const now = Date.now()
        const age = now - root._installArmedAtMs
        // after a stall or resume the click can beat the overdue disarm timer
        if (root._installArmed && (age < 0 || age >= _installConfirm.interval))
            root._disarmInstall()
        if (!root._installArmed) {
            root._installArmed = true
            root._installArmedAtMs = now
            root._changesOpen = true
            _installConfirm.restart()
            return
        }
        if (age < Metrics.confirmGuardMs) return
        root._disarmInstall()
        if (!ShellSettings.flushForUpdate()) {
            ShellUpdate.lastApplyError = "Settings could not be saved before the update"
            return
        }
        ShellUpdate.apply()
    }

    Timer {
        id: _installConfirm
        interval: 10000
        onTriggered: root._installArmed = false
    }

    // git only runs when the row is opened, never on the page building
    function _toggleRecent(): void {
        root._recentOpen = !root._recentOpen
        if (root._recentOpen && !ShellUpdate.recentReady) ShellUpdate.refreshRecent()
    }
    readonly property bool _changesAvailable: ShellUpdate.pending
        && ShellUpdate.pendingCommits.length > 0
    // a pending release's notes while one waits, otherwise those of the release installed
    readonly property var _notes: ShellUpdate.pending ? ShellUpdate.releaseNotes : ShellUpdate.installedNotes
    readonly property bool _releaseNotesAvailable: root._notes.length > 0
    readonly property bool _notesExpanded: (ShellUpdate.pending ? root._notesOpen : root._installedNotesOpen)
        && root._releaseNotesAvailable
    function _toggleNotes(): void {
        if (ShellUpdate.pending) root._notesOpen = !root._notesOpen
        else root._installedNotesOpen = !root._installedNotesOpen
    }
    // an update notice's click lands here with the notes it names unfolded
    function _takeNotesWanted(): void {
        if (!ShellUpdate.notesWanted) return
        ShellUpdate.notesWanted = false
        if (ShellUpdate.pending) root._notesOpen = true
        else root._installedNotesOpen = true
    }
    Component.onCompleted: root._takeNotesWanted()

    on_ChangesAvailableChanged: if (!_changesAvailable) {
        _changesOpen = false
        _disarmInstall()
    }

    Connections {
        target: MenuState
        function onSettingsActiveChanged() { if (!MenuState.settingsActive) root._disarmInstall() }
        function onSettingsSectionChanged() { root._disarmInstall() }
    }
    Connections {
        target: ShellUpdate
        function onCountChanged() { root._disarmInstall() }
        function onNotesWantedChanged() { root._takeNotesWanted() }
        function onTargetTagChanged() {
            root._disarmInstall()
            root._notesOpen = true
        }
        function onTargetVerifiedChanged() { root._disarmInstall() }
        function onTargetRevisionChanged() { root._disarmInstall() }
        function onCheckingChanged() { if (ShellUpdate.checking) root._disarmInstall() }
        function onApplyingChanged() { if (ShellUpdate.applying) root._disarmInstall() }
    }

    width: parent ? parent.width : 0

    CollapsibleSection {
        expanded: !ShellUpdate.packaged

        SectionLabel { label: "SILERE SHELL"; first: true }
        SettingsCard {
            UpdateStatusCard {
                animationActive: root.animationActive
                glyph: ShellUpdate.checking || ShellUpdate.applying ? "󰓦"
                    : ShellUpdate.checkError.length > 0 || ShellUpdate.lastApplyError.length > 0
                        || ShellUpdate.statusReadError.length > 0 ? "󰀦"
                    : ShellUpdate.development ? "󰊢"
                    : ShellUpdate.pending ? "󰚰"
                    : !ShellUpdate.statusReady || ShellUpdate.neverChecked || ShellUpdate.checkStale
                        || !ShellUpdate.versionReady || ShellUpdate.versionBusy ? "󰓦" : "󰄬"
                title: "Silere Shell"
                status: ShellUpdate.statusDetail
                meta: ShellUpdate.updateVersionLabel
                detail: ShellUpdate.lastApplyError.length > 0 ? ShellUpdate.lastApplyError
                    : ShellUpdate.checkError.length > 0
                        ? ShellUpdate.checkError + (ShellUpdate.checkErrorAge.length > 0
                            ? " · " + ShellUpdate.checkErrorAge : "")
                    : ShellUpdate.statusReadError.length > 0 ? ShellUpdate.statusReadError
                    : ShellUpdate.pending && ShellUpdate.blockedReason.length > 0
                        ? ShellUpdate.blockedReason + " — installing will not run until that is resolved"
                    : root._installArmed
                        ? ShellUpdate.verificationDetail + " · Silere restarts to install; confirm within 10 seconds"
                    : ShellUpdate.pending ? ShellUpdate.verificationDetail
                    : ShellUpdate.versionDetail
                detailError: ShellUpdate.lastApplyError.length > 0 || ShellUpdate.checkError.length > 0
                    || ShellUpdate.statusReadError.length > 0
                    || (ShellUpdate.pending && ShellUpdate.blockedReason.length > 0)
                statusColor: ShellUpdate.checkError.length > 0 || ShellUpdate.lastApplyError.length > 0
                    || ShellUpdate.statusReadError.length > 0
                    ? Theme.warning : ShellUpdate.checking || ShellUpdate.applying || ShellUpdate.pending
                        ? Theme.accent : ShellUpdate.development
                            ? Theme.accent : !ShellUpdate.statusReady || ShellUpdate.neverChecked
                                || !ShellUpdate.versionReady || ShellUpdate.versionBusy
                                ? Theme.subtext : Theme.success
                busy: ShellUpdate.checking || ShellUpdate.applying

                primaryLabel: ShellUpdate.applying ? "Installing…"
                    : ShellUpdate.development ? "Git managed"
                    : root._installArmed ? "Confirm" : ShellUpdate.pending ? "Install" : "Check"
                primaryGlyph: root._installArmed ? "󰌾" : ShellUpdate.pending ? "󰅢" : "󰓦"
                primaryEnabled: !ShellUpdate.development
                    && !ShellUpdate.checking && !ShellUpdate.applying
                    && (!ShellUpdate.pending || (ShellUpdate.targetVerified
                        && ShellUpdate.blockedReason.length === 0))
                primaryEmphasis: ShellUpdate.pending
                primaryColor: root._installArmed ? Theme.warning : Theme.accent
                onPrimaryTriggered: root._triggerShellAction()

                secondaryShown: ShellUpdate.pending && !ShellUpdate.development
                    && !ShellUpdate.applying
                secondaryGlyph: "󰑐"
                secondaryEnabled: !ShellUpdate.checking && !ShellUpdate.applying
                onSecondaryTriggered: ShellUpdate.check()
            }

            ControlRow {
                glyph: "󰋼"
                title: "Release notes"
                status: ShellUpdate.pending ? ShellUpdate.targetLabel : ShellUpdate.versionTag + ", installed"
                valueText: String(root._notes.length)
                visible: root._releaseNotesAvailable
                expandable: true
                expanded: root._notesExpanded
                onExpandToggled: root._toggleNotes()
                onActivated: root._toggleNotes()
            }
            CollapsibleSection {
                id: _notesFold
                expanded: root._notesExpanded
                // the summary the notes open with, under the update notice's "what's new"; an update's cached notes
                // carry none, so a pending release shows its list alone
                Item {
                    readonly property bool shown: !ShellUpdate.pending && ShellUpdate.installedLead.length > 0
                    visible: shown
                    width: parent.width
                    height: shown ? Metrics.snap4Up(_lead.implicitHeight + 12) : 0
                    ShellText {
                        id: _lead
                        x: 14 + Metrics.glyphSlotWidth + 10
                        y: 4
                        width: parent.width - x - 12
                        text: ShellUpdate.installedLead
                        wrapMode: Text.Wrap
                        color: Theme.withAlpha(Theme.text, 0.80)
                        font.pixelSize: Settings.fontLabel
                    }
                }
                EntryList {
                    // kept through the fold, or closing emptied it first and the fold animated a blank card
                    model: _notesFold.expanded || _notesFold.layoutPresent ? root._notes : []
                    wrap: true
                    textRole: "subject"
                    trailingRole: "category"
                }
            }

            ControlRow {
                glyph: "󰜘"
                title: "Technical details"
                status: "Commits in this release"
                valueText: ShellUpdate.pendingCommits.length < ShellUpdate.count
                    ? ShellUpdate.pendingCommits.length + " of " + ShellUpdate.count
                    : String(ShellUpdate.count)
                visible: root._changesAvailable
                expandable: true
                expanded: root._changesOpen && root._changesAvailable
                onExpandToggled: root._changesOpen = !root._changesOpen
                onActivated: root._changesOpen = !root._changesOpen
            }
            CollapsibleSection {
                id: _changesFold
                expanded: root._changesOpen && root._changesAvailable
                EntryList {
                    model: _changesFold.expanded || _changesFold.layoutPresent ? ShellUpdate.pendingCommits : []
                    textRole: "subject"
                    trailingRole: "hash"
                }
            }

            ControlRow {
                glyph: "󰄉"
                title: "Recent changes"
                status: ShellUpdate.recentBusy ? "Reading history" : ShellUpdate.recentError
                statusColor: ShellUpdate.recentError.length > 0 ? Theme.warning : "transparent"
                valueText: ShellUpdate.recentReady
                    ? String(ShellUpdate.recentCommits.length) : ""
                expandable: true
                expanded: root._recentOpen
                onExpandToggled: root._toggleRecent()
                onActivated: root._toggleRecent()
            }
            CollapsibleSection {
                id: _recentFold
                expanded: root._recentOpen
                EntryList {
                    model: _recentFold.expanded || _recentFold.layoutPresent ? ShellUpdate.recentCommits : []
                    textRole: "subject"
                    trailingRole: "hash"
                }
            }

            ToggleRow {
                glyph: "󰥔"; label: "Daily shell update check"
                description: ShellUpdate.timerError.length > 0
                    ? ShellUpdate.timerError : ShellUpdate.nextCheckText
                checked: ShellUpdate.timerEnabled
                blocked: ShellUpdate.development || ShellUpdate.timerBusy
                available: ShellUpdate.timerSupported && !ShellUpdate.development
                dependsNote: ShellUpdate.development ? "Git managed"
                    : ShellUpdate.timerBusy ? "Working"
                    : (!SystemTools.ready ? "Checking" : "No systemd")
                onToggled: nextChecked => ShellUpdate.setTimerEnabled(nextChecked)
            }
        }
    }

    CollapsibleSection {
        expanded: ShellUpdate.packaged

        SectionLabel { label: "SILERE SHELL"; first: true }
        SettingsCard {
            ControlRow {
                glyph: ShellUpdate.plainCopy ? "󰀦" : "󰄬"
                title: "Silere Shell"
                status: ShellUpdate.plainCopy ? "Not a Git checkout" : "Package-managed install"
                valueText: ShellUpdate.versionLabel
                statusColor: ShellUpdate.plainCopy ? Theme.warning : Theme.success
                passive: true
            }
            ControlRow {
                glyph: "󰏗"
                title: "Managed by"
                status: "Built-in self-update is disabled"
                valueText: ShellUpdate.plainCopy ? "nothing"
                    : SystemTools.packageFamily.length > 0 ? SystemTools.packageFamily : "packages"
                passive: true
            }
            HintText {
                text: ShellUpdate.plainCopy
                    ? "Nothing updates this copy. scripts/install.sh sets up one that can update itself."
                    : "Silere updates with the rest of the system. No second updater touches package-owned files."
            }
        }
    }

    SectionLabel { label: "SYSTEM PACKAGES" }
    SettingsCard {
        PackageRows {
            expanded: ShellSettings.updatesWidget
            animationActive: root.animationActive
        }
        ControlRow {
            visible: Updates.restartNeeded
            glyph: "󰑐"
            title: "Reboot to finish updating"
            status: Updates.restartReason === "kernel" ? "The running kernel was replaced" : "An update asked for one"
            passive: true
        }
        ToggleRow {
            glyph: "󰚰"; label: "Track package updates"
            key: "updatesWidget"
            available: !SystemTools.ready || Updates.supported
            dependsNote: Updates.canConfigureAur ? "Include AUR packages below" : "No supported checker"
        }
        // under tracking like any dependent row, except where it is the switch that makes tracking possible
        CollapsibleSection {
            expanded: Updates.canConfigureAur && (ShellSettings.updatesWidget || Updates.aurOnly)
            ToggleRow {
                glyph: "󰮯"; label: "Include AUR packages"
                key: "updatesIncludeAur"
            }
        }
    }
}
