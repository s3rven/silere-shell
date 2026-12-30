import QtQuick
import "../../../services"
import "../controls"

CardColumns {
    SettingsCard {
        title: "Appearance"
        SliderRow {
            label: "Workspaces per page"
            description: "How many the bar shows at once; going past the last turns the page"
            key: "wsMinVisible"
            displayValue: ShellSettings.wsMinVisible
        }
        ChoiceChipRow {
            key: "wsActiveMarker"
            label: "Active marker"
            description: "The shape that marks the workspace you are on"
            model: [
                { value: "gem", label: "Gem" },
                { value: "dot", label: "Dot" },
                { value: "bar", label: "Line" }
            ]
        }
        ToggleRow {
            label: "Numbers"
            description: "Shows the workspace's number instead of a dot"
            key: "wsShowNumbers"
        }
        ToggleRow {
            label: "Show app icons"
            description: "Icons of the open apps; on the current one only if its marker is Line"
            key: "wsShowAppIcons"
        }
    }

    SettingsCard {
        title: "Behavior"
        ToggleRow {
            label: "Scroll to switch"
            description: "Turn the mouse wheel over the workspaces to change workspace"
            key: "wsScrollSwitch"
        }
        ToggleRow {
            label: "Preview on hover"
            description: Compositor.capturePrompts ? "Shows window outlines, as Hyprland asks before it lets anything take pictures"
                : "Point at another workspace to see what is open there"
            key: "wsPreview"
            available: WorkspacePreview.supported
            dependsNote: "Hyprland, niri and Umbriel only"
        }
        ToggleRow {
            label: "Switch animation"
            description: "The marker slides to the new workspace instead of jumping"
            key: "workspaceShift"
            available: !ShellSettings.reduceMotion
            dependsNote: "Off with Reduce motion"
        }
    }

    // what a workspace does when something on it wants you
    SettingsCard {
        title: "Attention"
        ToggleRow {
            label: "Notification mark"
            description: "Colors the workspace a notification came from until you go there"
            key: "wsNotifPulse"
            available: Compositor.caps.windowMove
            dependsNote: "Hyprland, niri and Umbriel only"
        }
        ToggleRow {
            label: "Urgent window pulse"
            description: "A workspace shakes and blinks for a while when a window there asks for you"
            key: "wsUrgentPulse"
        }
    }
}
