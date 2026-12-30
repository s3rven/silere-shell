import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {
    // a change here is seen at once: the volume as it stands, in the shape just chosen
    Connections {
        target: ShellSettings
        function onOsdEnabledChanged() { OsdBarState.showVolume() }
        function onOsdBarIntegratedChanged() { OsdBarState.showVolume() }
        function onOsdMatchBarChanged() { OsdBarState.showVolume() }
        function onOsdTimeoutChanged() { OsdBarState.showVolume() }
    }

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
                ToggleRow {
                    label: "Match bar shape"
                    description: "The panel is as thick and as round as the bar"
                    key: "osdMatchBar"
                }
            }
        }
    }
}
