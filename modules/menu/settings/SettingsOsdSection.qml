import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {

    SettingsCard {
        title: "Volume & brightness"
        ToggleRow {
            label: "On-screen display"
            description: "A small panel that shows the level when you change volume or brightness"
            key: "osdEnabled"
        }
        CollapsibleSection {
            expanded: ShellSettings.osdEnabled
            ToggleRow {
                label: "Show in bar"
                description: "In the middle of the bar instead of in its own panel"
                key: "osdBarIntegrated"
                blocked: Metrics.barVertical
                dependsNote: "Only on a top or bottom bar"
            }
            SliderRow {
                label: "Dismiss after"
                description: "Warnings stay for at least 5 seconds"
                displayValue: (ShellSettings.osdTimeout / 1000) + "s"
                key: "osdTimeout"
                step: 500
            }
            CollapsibleSection {
                expanded: Metrics.barVertical || !ShellSettings.osdBarIntegrated
                MoreRows {
                    title: "More panel options"
                    description: "How the panel looks"
                    ToggleRow {
                        label: "Match bar shape"
                        description: "The panel is as thick and as round as the bar"
                        key: "osdMatchBar"
                    }
                }
            }
        }
    }
}
