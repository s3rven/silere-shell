import QtQuick
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

CardColumns {
    id: root

    Component {
        id: _dividerPreview
        BarDivider {
            compact: false
            hasNext: true
            marked: true
            styleOverride: parent && parent.optionValue !== undefined
                ? String(parent.optionValue) : ""
        }
    }

    SettingsCard {
        title: "Spacing & dividers"
        // a divider spans twice the gap, so anything past 12 left whole widgets of empty bar
        ChoiceChipRow {
            key: "barSpacing"
            label: "Widget gap"
            description: "Space between the widgets"
            model: [
                { value: 4,  label: "Tight"  },
                { value: 8,  label: "Normal" },
                { value: 12, label: "Wide"   }
            ]
        }
        ToggleRow {
            label: "Compact widgets"
            description: "Packs the widgets closer and shortens long names"
            key: "barCompact"
        }
        CollapsibleSection {
            expanded: !ShellSettings.barCompact
            ToggleRow {
                label: "Compact when full"
                description: "Does the same, but only while the widgets do not fit"
                key: "barAutoCompact"
                blocked: Metrics.barVertical
                dependsNote: "Only on a top or bottom bar"
            }
        }
        SelectRow {
            key: "dotStyle"
            label: "Dividers"
            description: "The mark between widgets"
            optionPreview: _dividerPreview
            model: [
                { value: "line",  label: "Line"       },
                { value: "|",     label: "Short line" },
                { value: "·",     label: "Dot"       },
                { value: "•",     label: "Bullet"    },
                { value: "◦",     label: "Ring"      },
                { value: "slash", label: "Slash"     },
                { value: "none",  label: "None"      }
            ]
        }
        CollapsibleSection {
            expanded: ShellSettings.dotStyle !== "none"
            ChoiceChipRow {
                key: "barSeparatorMode"
                label: "Dividers between"
                description: "A group is widgets of one kind, such as network, sound and battery"
                model: [
                    { value: "groups",  label: "Groups"      },
                    { value: "widgets", label: "All widgets" }
                ]
            }
        }
        MoreRows {
            title: "More spacing options"
            description: "Where the middle widgets sit"
            ToggleRow {
                label: "Center in the free space"
                description: "Middle widgets sit halfway between left and right ones, not mid-screen"
                key: "barCenterInGap"
                // with nothing in the centre it only places the OSD shown in the bar
                available: ShellSettings.barWidgetOrderCenterKeys.some(k => ShellSettings.barWidgetConfiguredVisible(k))
                    || ShellSettings.osdEnabled && ShellSettings.osdBarIntegrated
                blocked: Metrics.barVertical
                dependsNote: Metrics.barVertical ? "Only on a top or bottom bar" : "No widget in the middle now"
            }
        }
    }
}
