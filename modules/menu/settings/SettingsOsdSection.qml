import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

Column {
    width: parent ? parent.width : 0

    SectionLabel { label: "ON-SCREEN DISPLAY"; first: true }

    SettingsCard {
        ToggleRow {
            label: "On-screen display"
            key: "osdEnabled"
        }
        CollapsibleSection {
            expanded: ShellSettings.osdEnabled
            ToggleRow {
                label: "Show in bar"
                key: "osdBarIntegrated"
                blocked: Metrics.barVertical
                dependsNote: "Top or bottom bar"
            }
            CollapsibleSection {
                expanded: Metrics.barVertical || !ShellSettings.osdBarIntegrated
                ToggleRow {
                    label: "Match bar shape"
                    key: "osdMatchBar"
                }
            }
            SliderRow {
                label: "Dismiss after"
                displayValue: (ShellSettings.osdTimeout / 1000) + "s"
                key: "osdTimeout"
                step: 500
            }
        }
    }
}
