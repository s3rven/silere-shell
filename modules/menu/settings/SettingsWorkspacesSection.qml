import QtQuick
import "../../../services"
import "../controls"

CardColumns {

    SettingsCard {
        title: "Appearance"
        SliderRow {
            label: "Workspaces per page"
            key: "wsMinVisible"
            displayValue: ShellSettings.wsMinVisible
        }
        ChoiceChipRow {
            key: "wsActiveMarker"
            label: "Active marker"
            model: [
                { value: "gem", label: "Gem" },
                { value: "dot", label: "Dot" },
                { value: "bar", label: "Line" }
            ]
        }
        ToggleRow {
            label: "Numbers"
            key: "wsShowNumbers"
        }
    }

    SettingsCard {
        title: "App icons"
        ToggleRow {
            label: "Show app icons"
            key: "wsShowAppIcons"
            description: "Hidden by the active marker, except Line"
        }
    }

    SettingsCard {
        title: "Behavior"
        column: 1
        ToggleRow {
            label: "Scroll to switch"
            key: "wsScrollSwitch"
        }
        ToggleRow {
            label: "Preview on hover"
            key: "wsPreview"
            description: Compositor.capturePrompts ? "Outlines: Hyprland asks before captures"
                : "Rest on a workspace to see its windows"
            available: WorkspacePreview.supported
            dependsNote: "Hyprland, niri and Umbriel only"
        }
        ToggleRow {
            label: "Switch animation"
            key: "workspaceShift"
            available: !ShellSettings.reduceMotion
            dependsNote: "Off with Reduce motion"
        }
        ToggleRow {
            label: "Notification mark"
            key: "wsNotifPulse"
            description: "On a workspace until you visit it"
            available: Compositor.caps.windowMove
            dependsNote: "Hyprland, niri and Umbriel only"
        }
        ToggleRow {
            label: "Urgent window pulse"
            key: "wsUrgentPulse"
        }
    }
}
