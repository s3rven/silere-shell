import QtQuick
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Column {
    id: root
    property bool firstSection: true
    width: parent ? parent.width : 0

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

    SectionLabel { label: "SPACING"; first: root.firstSection }
    SettingsCard {
        // a divider spans twice the gap, so anything past 12 left whole widgets of empty bar
        ChoiceChipRow {
            key: "barSpacing"
            glyph: "󰤼"; label: "Widget gap"
            model: [
                { value: 4,  label: "Tight"  },
                { value: 8,  label: "Normal" },
                { value: 12, label: "Wide"   }
            ]
        }
        ToggleRow {
            glyph: "󰡍"; label: "Compact widgets"
            key: "barCompact"
        }
        CollapsibleSection {
            expanded: !ShellSettings.barCompact
            ToggleRow {
                glyph: "󰡌"; label: "Auto tighten"
                description: "Compact widgets only when the bar is full"
                key: "barAutoCompact"
                blocked: Metrics.barVertical
                dependsNote: "Top or bottom bar"
            }
        }
        ToggleRow {
            glyph: "󰉠"; label: "Center between widgets"
            key: "barCenterInGap"
            // with nothing in the centre it only places the OSD shown in the bar
            available: ShellSettings.barWidgetOrderCenterKeys.some(k => ShellSettings.barWidgetConfiguredVisible(k))
                || ShellSettings.osdEnabled && ShellSettings.osdBarIntegrated
            blocked: Metrics.barVertical
            dependsNote: Metrics.barVertical ? "Top or bottom bar" : "Nothing in the center"
        }
        SelectRow {
            key: "dotStyle"
            label: "Dividers"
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
                glyph: "󰕯"; label: "Divider placement"
                model: [
                    { value: "groups",  label: "Groups" },
                    { value: "widgets", label: "Every"  }
                ]
            }
        }
    }
}
