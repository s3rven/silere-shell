import QtQuick
import "../../../services"
import "../controls"

Column {
    width: parent ? parent.width : 0

    SectionLabel { label: "APPEARANCE"; first: true }
    SettingsCard {
        SliderRow {
            glyph: "󰕰"; label: "Workspaces per page"
            key: "wsMinVisible"
            displayValue: ShellSettings.wsMinVisible
        }
        ChoiceChipRow {
            key: "wsActiveMarker"
            glyph: ShellSettings.wsActiveMarker === "bar" ? "━"
                : ShellSettings.wsActiveMarker === "dot" ? "●" : "◆"
            label: "Active marker"
            model: [
                { value: "gem", label: "Gem" },
                { value: "dot", label: "Dot" },
                { value: "bar", label: "Line" }
            ]
        }
        ToggleRow {
            glyph: "󰎠"; label: "Numbers"
            key: "wsShowNumbers"
        }
    }

    SectionLabel { label: "APP ICONS" }
    SettingsCard {
        ToggleRow {
            glyph: "󰀻"; label: "Show app icons"
            key: "wsShowAppIcons"
            description: "The active marker covers them, except Line"
        }
    }

    SectionLabel { label: "BEHAVIOR" }
    SettingsCard {
        ToggleRow {
            glyph: "󱕒"; label: "Scroll to switch"
            key: "wsScrollSwitch"
        }
        ToggleRow {
            glyph: "󰈈"; label: "Preview on hover"
            key: "wsPreview"
            description: Compositor.capturePrompts ? "Outlines only: Hyprland asks before captures"
                : "Rest on a workspace to see its windows"
            available: WorkspacePreview.supported
            dependsNote: "Hyprland, niri and Umbriel only"
        }
        ToggleRow {
            glyph: "󰗘"; label: "Switch animation"
            key: "workspaceShift"
            available: !ShellSettings.reduceMotion
            dependsNote: "Off with Reduce motion"
        }
        ToggleRow {
            glyph: "󰂟"; label: "Notification mark"
            key: "wsNotifPulse"
            description: "On a workspace until you visit it"
            available: Compositor.caps.windowMove
            dependsNote: "Hyprland, niri and Umbriel only"
        }
        ToggleRow {
            glyph: "󰕦"; label: "Urgent window pulse"
            key: "wsUrgentPulse"
        }
    }
}
