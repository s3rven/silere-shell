pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../controls"

// the machine side of the settings: which display, light and radio Silere drives, and the programs it runs
CardColumns {
    id: root

    readonly property bool _hasBrightnessChoice: Brightness.devices.length > 1
        || ShellSettings.brightnessDevice.length > 0
    readonly property bool _hasMultiScreen: Quickshell.screens.length > 1
    readonly property bool _hasOverlayChoice: _hasMultiScreen
        || ShellSettings.overlayMonitor.length > 0

    readonly property var _nightLightChoices: {
        const auto = Settings.autoNightLightProvider
        const out = [{ value: "auto",
            label: auto.length > 0 ? "Automatic (" + auto + ")" : "Automatic (none found)" }]
        const named = [
            { value: "hyprsunset", label: "hyprsunset",
              ok: Compositor.caps.hyprTools && SystemTools.hasHyprsunset },
            { value: "wlsunset",   label: "wlsunset",   ok: SystemTools.hasWlsunset   }
        ]
        for (let i = 0; i < named.length; i++) {
            if (named[i].value === "hyprsunset" && !Compositor.caps.hyprTools) continue
            out.push({ value: named[i].value,
                label: named[i].ok ? named[i].label : named[i].label + " (not installed)" })
        }
        return out
    }

    readonly property var _lockChoices: {
        const auto = Settings.autoLockProvider
        const out = [{ value: "auto",
            label: auto.length > 0 ? "Automatic (" + auto + ")" : "Automatic (none found)" }]
        const named = [
            { value: "hyprlock", label: "hyprlock",             ok: SystemTools.hasHyprlock },
            { value: "swaylock", label: "swaylock",             ok: SystemTools.hasSwaylock },
            { value: "gtklock",  label: "gtklock",              ok: SystemTools.hasGtklock  },
            { value: "loginctl", label: "loginctl lock-session", ok: SystemTools.hasLoginctl }
        ]
        for (let i = 0; i < named.length; i++)
            out.push({ value: named[i].value,
                label: named[i].ok ? named[i].label : named[i].label + " (not installed)" })
        out.push({ value: "custom", label: "Custom command" })
        return out
    }

    // opening the page is the refresh: newly attached displays show up here
    Component.onCompleted: {
        if (ShellSettings.ddcBrightnessEnabled) DisplayBrightness.refresh(false)
        Session.refresh()
        DefaultApps.refresh()
    }

    SettingsCard {
        title: "Displays"
        CollapsibleSection {
            expanded: root._hasOverlayChoice
            Repeater {
                model: root._hasMultiScreen ? Quickshell.screens : []
                delegate: ToggleRow {
                    required property var modelData
                    searchKey: "barDisabledMonitors"
                    label: "Bar on " + Monitors.label(modelData).replace(/^Built-in/, "built-in")
                    checked: Monitors.barEnabled(modelData)
                    // turning off the last one is refused, and a switch that springs back with no reason reads as a broken toggle
                    blocked: checked && Monitors.liveBarCount <= 1
                    dependsNote: "One display has to keep a bar"
                    onToggled: nextChecked => Monitors.setBarEnabled(
                        modelData.name, nextChecked)
                }
            }
            SelectRow {
                key: "overlayMonitor"
                label: "Show popups on"
                description: "Notifications, the volume display and menus you open with a key"
                onChosen: value => Monitors.selectOverlay(String(value))
                fallbackLabel: ShellSettings.overlayMonitor.length > 0
                    ? ShellSettings.overlayMonitor + " (unavailable)" : "The display in use"
                model: {
                    const choices = [{ value: "", label: "The display in use" }]
                    const screens = Quickshell.screens || []
                    for (let i = 0; i < screens.length; i++)
                        choices.push({ value: screens[i].name, label: Monitors.label(screens[i], screens) })
                    return choices
                }
            }
        }

        ToggleRow {
            label: "External brightness"
            description: "Also changes the brightness of external monitors that support DDC/CI"
            key: "ddcBrightnessEnabled"
            available: DisplayBrightness.supported
            dependsNote: SystemTools.preview ? "Not in the preview" : !SystemTools.ready ? "Checking" : "Install ddcutil first"
        }
        CollapsibleSection {
            expanded: ShellSettings.ddcBrightnessEnabled
            HintText {
                visible: text.length > 0
                text: DisplayBrightness.scanning ? "Checking external displays…"
                    : DisplayBrightness.lastError.length > 0 ? DisplayBrightness.lastError
                    : DisplayBrightness.displays.length === 0 ? "No DDC/CI display found. Check its DDC/CI option and I2C access."
                    : ""
            }
            Repeater {
                // without the scanned level, so the rescan a switch starts keeps its row (and its focus)
                model: ShellSettings.ddcBrightnessEnabled
                    ? DisplayBrightness.displays.map(d => ({ key: d.key, label: d.label })) : []
                ToggleRow {
                    required property var modelData
                    searchKey: "ddcDisabledDisplays"
                    label: "Control " + modelData.label
                    checked: !DisplayBrightness.disabled(modelData.key)
                    onToggled: nextChecked => DisplayBrightness.setEnabled(modelData.key, nextChecked)
                }
            }
        }

        CollapsibleSection {
            expanded: root._hasBrightnessChoice
            SelectRow {
                key: "brightnessDevice"
                label: "Brightness display"
                description: "The built-in screen light that the slider and the keys change"
                fallbackLabel: ShellSettings.brightnessDevice + " (unavailable)"
                model: Brightness.deviceChoices
            }
        }
    }

    SettingsCard {
        title: "Programs"
        SelectRow {
            key: "lockProvider"
            label: "Screen lock"
            description: "The program that locks your screen"
            model: root._lockChoices
        }
        CollapsibleSection {
            expanded: ShellSettings.lockProvider === "custom"
            LockCommandEditor {}
        }
        // one hint at a time, and none while the tools are still being looked for: with no locker the readiness line
        // only repeated the one below
        HintText {
            visible: text.length > 0
            text: Session.lastError.length > 0 ? Session.lastError
                : Session.canLockSleep || !SystemTools.ready || Settings.lockCommand.length === 0 ? "" : Session.readiness
        }
        HintText {
            visible: SystemTools.ready && ShellSettings.lockProvider !== "custom"
                && Settings.lockCommand.length === 0
            text: ShellSettings.lockProvider === "auto"
                ? "No lock program found. Install hyprlock or swaylock, or choose a custom command."
                : "The chosen lock program is not installed, so the lock action stays off."
        }
        SelectRow {
            key: "nightLightProvider"
            label: "Night Light"
            description: "The program that warms the screen's colors; turn it on in Quick actions"
            model: root._nightLightChoices
        }
        HintText {
            visible: SystemTools.ready && Settings.nightLightTool.length === 0
            text: ShellSettings.nightLightProvider !== "auto"
                ? "The chosen program is unavailable. Choose Automatic or install a compatible program."
                : Compositor.caps.hyprTools
                    ? "Install hyprsunset or wlsunset to enable Night Light."
                    : "Install wlsunset to enable Night Light on this compositor."
        }
        // who answers an app's password prompt: told, not chosen, since an agent the session starts keeps the job
        ControlRow {
            visible: PolkitPrompt.allowed
            passive: true
            title: "Password prompts"
            searchKey: "row:passwords"
            valueText: !PolkitPrompt.looked ? "Checking…"
                : PolkitPrompt.otherAgent.length > 0 ? PolkitPrompt.otherAgent
                : PolkitPrompt.registered ? "Silere"
                : PolkitPrompt.unavailable ? "Off" : "Another program"
            status: !PolkitPrompt.looked ? ""
                : PolkitPrompt.otherAgent.length > 0 ? "Your desktop starts this program, and it asks for passwords"
                : PolkitPrompt.registered ? "Silere asks, because no other program does"
                : PolkitPrompt.unavailable ? "This Quickshell was built without polkit"
                : "Another program was first"
        }
    }

    CollapsibleSection {
        expanded: _defaults.shown.length > 0
        SettingsCard {
            id: _defaults
            title: "Default apps"
            // the desktop's own list, not one of Silere's
            summary: "Used by every app, not only Silere"
            // a kind only one app opens leaves nothing to choose
            readonly property var shown: DefaultApps.kinds.filter(kind => DefaultApps.choicesFor(kind).length > 1).map(kind => kind.id)
            Repeater {
                model: DefaultApps.kinds
                SelectRow {
                    required property var modelData
                    visible: _defaults.shown.indexOf(modelData.id) >= 0
                    label: modelData.label
                    searchKey: "row:apps"
                    model: DefaultApps.choicesFor(modelData)
                    currentValue: DefaultApps.currentOf(modelData)
                    fallbackLabel: "Not set"
                    onChosen: value => DefaultApps.choose(modelData, String(value))
                }
            }
            HintText {
                visible: DefaultApps.failedKind.length > 0
                text: "That choice did not stick. Check that ~/.config/mimeapps.list can be written."
            }
        }
    }

    CollapsibleSection {
        expanded: KeyboardBrightness.devices.length > 1
        SettingsCard {
            title: "Keyboard lighting"
            SelectRow {
                label: "Keyboard light"
                description: "The light that Silere changes, until Silere restarts"
                model: KeyboardBrightness.choices
                currentValue: KeyboardBrightness.key
                onChosen: value => KeyboardBrightness.preferredKey = String(value)
            }
        }
    }

    CollapsibleSection {
        expanded: Bluetooth.adapterCount > 1
        SettingsCard {
            title: "Bluetooth"
            SelectRow {
                label: "Controller"
                description: "The Bluetooth adapter to use, until Silere restarts"
                model: Bluetooth.adapterChoices
                currentValue: Bluetooth.adapterChoice
                onChosen: value => Bluetooth.selectAdapter(String(value))
            }
        }
    }
}
