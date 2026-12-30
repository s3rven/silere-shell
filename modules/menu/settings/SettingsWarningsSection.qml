import QtQuick
import "../../../services"
import "../controls"

CardColumns {
    id: root

    // the low battery warning also covers Bluetooth devices and mice or keyboards on their own receivers, so without a
    // battery of its own the switch has to stay reachable while either can report one
    readonly property bool _devicesOnly: !Battery.available && (Bluetooth.available || Battery.peripherals.length > 0)
    readonly property bool _batteryAlert:
        (Battery.available || root._devicesOnly) && ShellSettings.osdBatteryWarn
    readonly property bool _tempAlert:
        !CpuTemp.sensorMissing && ShellSettings.osdTempWarn

    SettingsCard {
        title: "Battery"
        visible: Battery.available
        ToggleRow {
            label: "Low battery warning"
            description: "At the level below, at half of it and at 5%; for wireless devices at " + SystemAlerts.btLowPct + "%"
            key: "osdBatteryWarn"
        }
        // ungated: the power rail label, the vitals strip and the battery colour read this threshold whether or not the warning is switched on
        SliderRow {
            label: "Low battery level"
            description: "The battery icon also changes color here"
            key: "batteryLowThreshold"
            step: 5
            displayValue: ShellSettings.batteryLowThreshold + "%"
        }
        CollapsibleSection {
            expanded: ShellSettings.osdEnabled
            ToggleRow {
                label: "Fully charged alert"
                description: "A message on screen when the battery is full"
                key: "osdChargedNotify"
            }
        }
    }

    SettingsCard {
        title: "Battery"
        visible: root._devicesOnly
        ToggleRow {
            label: "Low battery warning"
            description: "Wireless devices at " + SystemAlerts.btLowPct + "% or less"
            key: "osdBatteryWarn"
        }
    }

    SettingsCard {
        title: "CPU temperature"
        visible: !CpuTemp.sensorMissing
        ToggleRow {
            label: "High temperature warning"
            description: "When the CPU stays over the limit below, and again 8 degrees higher"
            key: "osdTempWarn"
        }
        SliderRow {
            label: "High temperature limit"
            description: "The reading on the bar also changes color here"
            key: "tempHotThreshold"
            step: 5
            displayValue: ShellSettings.tempHotThreshold + " °C"
        }
    }

    SettingsCard {
        title: "Hardware"
        visible: !Battery.available && !root._devicesOnly && CpuTemp.sensorMissing
        ControlRow {
            title: "No alert hardware found"
            status: "Battery and temperature alerts stay hidden"
            passive: true
        }
    }

    CollapsibleSection {
        expanded: root._batteryAlert || root._tempAlert
        SettingsCard {
            title: "Silere's own notifications"
            SelectRow {
                key: "sysAlertTimeout"
                label: "Dismiss alerts after"
                description: "Low battery, high temperature, a full disk and other messages"
                enabled: SystemAlerts.canAlert
                fallbackLabel: ShellSettings.sysAlertTimeout === 0
                    ? "Until closed" : (ShellSettings.sysAlertTimeout / 1000) + " seconds"
                model: [
                    { value: 5000,  label: "5 seconds"    },
                    { value: 10000, label: "10 seconds"   },
                    { value: 20000, label: "20 seconds"   },
                    { value: 0,     label: "Until closed" }
                ]
            }
            HintText {
                visible: SystemTools.ready && !SystemAlerts.canAlert
                text: "Desktop notifications need libnotify."
            }
        }
    }
}
