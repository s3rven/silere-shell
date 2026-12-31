pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {
    id: root

    // the updates, which the page puts between what needs attention and the checks
    default property alias between: _between.data
    property bool animationActive: true
    property bool _optionalExpanded: false
    property bool _devicesExpanded: false
    property bool _devicesTouched: false
    property bool _armed: false
    property real _armedAtMs: 0

    // tools are re-detected as every section opens (SettingsPage); Refresh on the page forces one
    Component.onCompleted: {
        FontScan.requestScan()
        root._devicesExpanded = root._deviceWarnings > 0
    }

    function _toggleDevices(): void {
        root._devicesTouched = true
        root._devicesExpanded = !root._devicesExpanded
        if (root._devicesExpanded) MenuState.settingsRevealRequested(_devices)
    }

    function _disarm(): void {
        root._armed = false
        _armTimer.stop()
    }

    Timer {
        id: _armTimer
        interval: 3000
        onTriggered: root._armed = false
    }

    Connections {
        target: MenuState
        function onSettingsSectionChanged() { root._disarm() }
        function onSettingsActiveChanged() { if (!MenuState.settingsActive) root._disarm() }
    }

    // check on construction or refresh; cached pages never poll in the background.
    // Missing optional tools are useful information, but they are not a broken
    // shell. Keep them out of the attention count so Diagnostics does not read
    // like an error page on a deliberately minimal installation
    readonly property var _health: {
        const attention = []
        const optional = []
        if (!SystemTools.ready || SystemTools.probeFailed)
            return { attention: attention, optional: optional }

        const add = (target, g, n, s, v, p, a, c) => target.push({
            g: g, n: n, s: s, v: v, p: p === true,
            a: a || "", c: c || "transparent"
        })

        // a dead font tofus the bar AND the menu that would fix it, so it leads
        if (!SystemTools.hasFcList)
            add(optional, "󰈵", "Font verification",
                "Cannot check installed fonts", "fontconfig", true)
        else if (FontScan.lastError.length > 0)
            add(attention, "󰈵", "Font check", FontScan.lastError,
                "Fonts", false, "interface", Theme.warning)
        else if (FontScan.scanned && FontScan.iconFamilies.length === 0)
            add(attention, "󰈵", "Icon font missing",
                "Bar and menu icons may not render", "Choose font", false,
                "interface", Theme.warning)
        else if (FontScan.scanned && ShellSettings.fontFamily.length > 0
                 && FontScan.families.indexOf(ShellSettings.fontFamily) < 0)
            add(attention, "󰈵", "Chosen font unavailable",
                "Using " + Settings.font + " instead", "Choose font", false,
                "interface", Theme.warning)

        // wallpaper theming degrades instead of hiding, so it reads as working while the palette silently stays bundled — both causes need naming
        if (!SystemTools.hasMatugen)
            add(optional, "󰸌", "Wallpaper theming",
                MatugenTheme.usingFallback ? "Wallpaper colors are unavailable"
                    : "Last palette stays; sync stops",
                "matugen", true)
        else if (MatugenTheme.loadState === "unreadable")
            add(attention, "󰸌", "Wallpaper palette unreadable",
                MatugenTheme.paletteStale ? "Showing the last colors that loaded" : "Showing built-in colors",
                "", false,
                "", Theme.warning)
        else if (MatugenTheme.loadState === "missing" || MatugenTheme.loadState === "invalid") {
            const repaired = SystemTools.matugenRepairState === "done"
            // the Neutral colours read the palette only for an accent taken from the wallpaper; a fresh install has none,
            // so until Wallpaper colours are chosen it is an add-on, not a fault
            const used = !ShellSettings.neutralTheme || ShellSettings.neutralAccentAuto
            if (!used && SystemTools.matugenRepairState.length === 0)
                add(optional, "󰸌", "Wallpaper palette", MatugenTheme.loadState === "invalid"
                    ? "Has missing colors; Wallpaper colors need it" : "Not written yet; Wallpaper colors need it", "", true)
            else add(repaired ? optional : attention, "󰸌", "Wallpaper palette",
                SystemTools.matugenRepairState === "working" ? "Rewiring Matugen…"
                    : SystemTools.matugenRepairState === "done" ? "Rewired. Run your wallpaper or Matugen command."
                    : SystemTools.matugenRepairState === "failed" ? "Could not rewire"
                        + (SystemTools.matugenRepairError.length > 0 ? ": " + SystemTools.matugenRepairError : "")
                    : MatugenTheme.loadState === "invalid" ? "Palette has missing or invalid colors"
                    : MatugenTheme.paletteStale ? "Palette removed; showing the last colors"
                    : "Matugen has not written one yet",
                SystemTools.matugenRepairState === "working" ? "" : "Repair",
                false, SystemTools.matugenRepairState === "working" ? "" : "matugen",
                SystemTools.matugenRepairState === "done" ? Theme.success : Theme.warning)
        }

        if (Notifications.storeError.length > 0)
            add(attention, "󰂚", "Notification history",
                Notifications.storeError, "notifications.json", false, "", Theme.warning)

        if (NotifWatch.conflict.length > 0)
            add(attention, "󰂛", "Notifications blocked",
                "Another daemon owns notifications; silere doctor shows how to stop it", NotifWatch.conflict, false,
                "", Theme.warning)

        const tool = (g, n, v) => add(optional, g, n,
            "Not installed", v, true)
        if (!SystemTools.hasBrightnessctl && SystemTools.hasBacklight) tool("󰃟", "Brightness control", "brightnessctl")
        if (Settings.nightLightTool.length === 0) {
            if (ShellSettings.nightLightProvider === "auto")
                tool("󰖙", "Night Light", Compositor.caps.hyprTools ? "hyprsunset" : "wlsunset")
            else
                add(attention, "󰖙", "Night Light unavailable",
                    "Selected program cannot run", "Choose", false, "devices", Theme.warning)
        }
        if (Settings.soundSettingsCommand.length === 0)
            tool("󰕾", "Sound settings", "pwvucontrol")
        if (!SystemTools.hasCava)              tool("󰝚", "Audio visualizer", "cava")
        if (!PowerProfiles.available)          tool("󰾅", "Power profiles", "power-profiles-daemon")
        // under systemd-networkd or wpa_supplicant alone the widget and Wi-Fi vanish
        if (!Network.toolAvailable)
            add(optional, "󰤭", "Network controls", "Without it or iwd, the network widget is hidden", "NetworkManager", true)
        if (Bluetooth.serviceOff)
            add(optional, "󰂲", "Bluetooth", "Off: sudo systemctl enable --now bluetooth", "BlueZ", true)
        // loginctl lock-session locks nothing itself: only an idle daemon can answer it with a locker
        if (Settings.lockCommand.length === 0
                || ShellSettings.lockProvider === "auto" && Settings.autoLockProvider === "loginctl") {
            if (ShellSettings.lockProvider === "auto")
                tool("󰌾", "Screen lock", Compositor.caps.hyprTools ? "hyprlock" : "swaylock")
            else
                add(attention, "󰌾", "Screen lock unavailable",
                    ShellSettings.lockProvider === "custom" ? "Custom command is empty or invalid"
                        : "Selected program is not installed",
                    "Choose", false, "devices", Theme.warning)
        }
        if (!SystemTools.hasCheckupdates && !SystemTools.hasParu && !SystemTools.hasYay
                && SystemTools.packageFamily === "pacman")
            tool("󰚰", "Update checks", "pacman-contrib")
        // the warnings page stays settable even when the delivery service has no transport
        if (!SystemAlerts.canAlert) {
            const target = ShellSettings.osdBatteryWarn || ShellSettings.osdTempWarn
                ? attention : optional
            add(target, "󰂚", "System alerts",
                target === attention
                    ? "Warnings cannot be delivered"
                    : "Not installed",
                "notify-send / busctl", true, "",
                target === attention ? Theme.warning : "transparent")
        }
        return { attention: attention, optional: optional }
    }
    readonly property var _attentionIssues: root._health.attention
    readonly property var _optionalIssues: root._health.optional
    readonly property var _deviceChecks: DeviceDiagnostics.checks()
    readonly property int _deviceWarnings: root._deviceChecks.filter(c => c.warning).length
    // checks settle after the page builds; one that needs attention opens the list until it is folded by hand
    on_DeviceWarningsChanged: if (!root._devicesTouched && root._deviceWarnings > 0) root._devicesExpanded = true
    // the headline sums both lists: a green "No issues found" read wrong above a device that needs attention
    readonly property int _attentionCount: root._attentionIssues.length + root._deviceWarnings
    readonly property bool _healthBusy: !SystemTools.ready || SystemTools.checking
        || FontScan.scanning
    readonly property string _healthStatus: {
        if (!SystemTools.ready) return "Checking installed features…"
        if (SystemTools.checking || FontScan.scanning) return "Refreshing availability…"
        if (SystemTools.probeFailed) return "The feature check could not finish"
        if (root._attentionCount > 0)
            return root._attentionCount + (root._attentionCount === 1 ? " item needs attention" : " items need attention")
        return "No issues found"
    }
    readonly property string _healthDetail: {
        if (SystemTools.probeFailed) return SystemTools.lastError
        if (root._healthBusy) return "The last confirmed results stay visible while Silere checks again."
        if (root._attentionIssues.length > 0)
            return root._deviceWarnings > 0 ? "See Needs attention at the top of this page, and Device checks below."
                : "See Needs attention at the top of this page."
        if (root._deviceWarnings > 0) return "See Device checks below."
        if (root._optionalIssues.length > 0)
            return "Optional features lists packages you can add when you want them."
        return "All checked tools and integrations are available."
    }

    SettingsCard {
        title: "Needs attention"
        visible: SystemTools.ready && !SystemTools.probeFailed
            && root._attentionIssues.length > 0
        Repeater {
            model: root._attentionIssues
            ControlRow {
                required property var modelData
                glyph: modelData.g
                title: modelData.n
                status: modelData.s
                valueText: modelData.v
                statusColor: modelData.c
                passive: !modelData.a
                valueIsAction: modelData.a.length > 0
                onActivated: {
                    if (modelData.a === "matugen") SystemTools.repairMatugen()
                    else if (modelData.a === "interface" || modelData.a === "devices")
                        MenuState.setSettingsSection(modelData.a)
                }
            }
        }
    }

    Column {
        id: _between
        readonly property bool ample: true
        width: parent.width
    }

    SettingsCard {
        title: "Health"
        UpdateStatusCard {
            glyph: root._healthBusy ? "󰑐"
                : SystemTools.probeFailed ? "󰀪"
                : root._attentionCount > 0 ? "󰀪" : "󰄬"
            title: "Health check"
            status: root._healthStatus
            detail: root._healthDetail
            detailError: SystemTools.probeFailed
            statusColor: SystemTools.probeFailed ? Theme.error
                : root._attentionCount > 0 ? Theme.warning
                : root._healthBusy ? Theme.accent : Theme.success
            busy: root._healthBusy
            animationActive: root.animationActive && MenuState.settingsActive && !Idle.isIdle
            primaryLabel: root._healthBusy ? "Refreshing" : "Refresh"
            primaryGlyph: "󰑐"
            primaryEnabled: !root._healthBusy
            onPrimaryTriggered: {
                SystemTools.refresh()
                FontScan.scan(true)
            }
        }
        ControlRow {
            id: _devices
            glyph: "󰦉"
            title: "Device checks"
            searchKey: "row:devices"
            status: root._deviceWarnings > 0
                ? root._deviceWarnings + (root._deviceWarnings === 1 ? " needs attention" : " need attention")
                : root._deviceChecks.length + " checked, no problems"
            statusColor: root._deviceWarnings > 0 ? Theme.warning : "transparent"
            expandable: true
            expanded: root._devicesExpanded
            onActivated: root._toggleDevices()
            onExpandToggled: root._toggleDevices()
        }
        CollapsibleSection {
            expanded: root._devicesExpanded
            Repeater {
                model: root._deviceChecks
                ControlRow {
                    required property var modelData
                    glyph: modelData.glyph
                    title: modelData.title
                    status: modelData.detail
                    valueText: modelData.state
                    passive: modelData.action.length === 0
                    // the value is a state, not what a tap does: accent here made one "On" look unlike another
                    statusColor: modelData.warning ? Theme.warning : "transparent"
                    onActivated: DeviceDiagnostics.activate(modelData.action)
                }
            }
        }
        ControlRow {
            glyph: "󰆏"
            title: "Copy diagnostic report"
            searchKey: "row:report"
            status: DeviceDiagnostics.copyError.length > 0 ? DeviceDiagnostics.copyError
                : "Versions and states for a bug report, without names or addresses"
            valueText: DeviceDiagnostics.copyState === "working" ? "Collecting…"
                : DeviceDiagnostics.copyState === "done" ? "Copied" : "Copy"
            available: DeviceDiagnostics.copyState !== "working"
            valueIsAction: true
            onActivated: DeviceDiagnostics.copyReport()
        }
        ControlRow {
            visible: SystemTools.ready && !SystemTools.probeFailed
                && root._optionalIssues.length > 0
            glyph: "󰀻"
            title: "Optional features"
            searchKey: "row:optional"
            status: root._optionalIssues.length + (root._optionalIssues.length === 1
                ? " add-on or check available" : " add-ons or checks available")
            expandable: true
            expanded: root._optionalExpanded
            onActivated: root._optionalExpanded = !root._optionalExpanded
            onExpandToggled: root._optionalExpanded = !root._optionalExpanded
        }
        CollapsibleSection {
            expanded: root._optionalExpanded && root._optionalIssues.length > 0
            Repeater {
                model: root._optionalIssues
                ControlRow {
                    required property var modelData
                    glyph: modelData.g
                    title: modelData.n
                    status: modelData.s
                    valueText: modelData.v
                    passive: true
                }
            }
        }
    }

    SettingsCard {
        title: "Reset"
        ControlRow {
            glyph: "󰦛"
            // a file that will not load blocks every save, and its values never arrived to count as changed
            readonly property bool _unreadable: ShellSettings.readError.length > 0
            title: root._armed ? "Confirm restore" : "Restore default settings"
            searchKey: "row:reset"
            status: _unreadable ? "Replaces the settings file that cannot be read"
                : ShellSettings.modifiedTotal > 0
                ? ShellSettings.modifiedTotal + (ShellSettings.modifiedTotal === 1
                    ? " setting will be reset" : " settings will be reset")
                : "No changed settings to restore"
            valueText: root._armed ? "Press again" : "Restore"
            valueIsAction: true
            accentColor: root._armed ? Theme.error : Theme.accent
            statusColor: root._armed ? Theme.error : "transparent"
            active: root._armed
            available: _unreadable || ShellSettings.modifiedTotal > 0
            onActivated: {
                const now = Date.now()
                const age = now - root._armedAtMs
                if (root._armed && (age < 0 || age >= _armTimer.interval)) root._disarm()
                if (root._armed) {
                    // TapHandler fires once per tap, so a double-click would arm and confirm in one gesture
                    if (age < Metrics.confirmGuardMs) return
                    root._disarm()
                    Looks.remember()
                    ShellSettings.resetToDefaults()
                } else {
                    root._armed = true
                    root._armedAtMs = now
                    _armTimer.restart()
                }
            }
        }
        CollapsibleSection {
            expanded: ShellSettings.canUndoReset
            ControlRow {
                glyph: "󰕌"
                title: "Undo restore"
                status: "Puts back the settings you had"
                valueText: "Undo"
                valueIsAction: true
                onActivated: ShellSettings.undoReset()
            }
        }
        HintText {
            underIcon: true
            text: "Your saved looks, the wallpaper colors and the newest 20 notifications stay, and the look you have now becomes Previous. In a terminal, silere reset also repairs Silere's files."
        }
        MoreRows {
            id: _changed
            // as it was when the list opened: a setting put back stays in its place, and can be taken back
            property var list: []
            visible: open || ShellSettings.modifiedTotal > 0
            glyph: "󰏫"
            title: "Changed settings"
            searchKey: "row:changed"
            description: "What differs from the defaults, and a way to put single ones back"
            onOpenChanged: if (open) list = SettingValues.changed()
            HintText {
                visible: _changed.list.length === 0
                underIcon: true
                text: "Nothing on these pages differs from the defaults."
            }
            Repeater {
                model: _changed.rowsWanted ? _changed.list : []
                ControlRow {
                    id: _change
                    required property var modelData
                    readonly property bool _usual: modelData.keys.every(key =>
                        ShellSettings.sameValue(ShellSettings[key], ShellSettings.defaultOf(key)))
                    property var _was: null
                    glyph: modelData.glyph
                    title: modelData.label
                    status: modelData.page + (modelData.place.length > 0 ? " › " + modelData.place : "") + (_usual ? " · back to the default"
                        : modelData.now.length > 0 ? " · " + modelData.now + " instead of " + modelData.usual : "")
                    valueText: !_usual ? "Reset" : _was ? "Undo" : ""
                    valueIsAction: true
                    passive: _usual && !_was
                    onActivated: {
                        if (_usual) { ShellSettings.applyValues(_was); return }
                        const was = {}
                        for (const key of modelData.keys) was[key] = ShellSettings[key]
                        _was = was
                        ShellSettings.applyValues(SettingValues.defaults(modelData.keys))
                    }
                }
            }
        }
    }
}
