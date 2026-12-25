pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

Column {
    id: root

    width: parent ? parent.width : 0
    property var devices: Battery.detailDevices
    // the battery dropdown draws the chart under its own reading, above the power modes
    property bool history: true

    // built as the details open: a limit changed meanwhile, by the firmware too, shows as it is now
    Component.onCompleted: BatteryLimit.refresh()

    // the first battery's last day: a laptop's own, ahead of a UPS
    BatteryHistory {
        visible: root.history && runs.length > 0
        nativePath: root.history ? String(root.devices[0]?.nativePath || "") : ""
    }

    Repeater {
        // sensor updates rebind the labels in place, keeping interactive rows and their focus
        model: root.devices

        Column {
            id: device
            required property var modelData
            width: root.width
            visible: !!modelData
            readonly property var reading: Battery.detailFor(modelData, root.devices)
            readonly property string nativePath: String(modelData?.nativePath || "")
            readonly property var limit: BatteryLimit.forNative(device.nativePath)
            readonly property bool _writing: BatteryLimit.pendingNative.length > 0
                && BatteryLimit.pendingNative === device.nativePath

            ControlRow {
                // one battery is the Battery reading right above: same name, charge and state
                visible: root.devices.length > 1
                glyph: "󰁹"
                title: device.reading.name
                status: [device.reading.model, device.reading.state].filter(s => s.length > 0).join(" · ")
                valueText: device.reading.charge
                passive: true
            }
            // the readings as one line of figures, not a row each: three rows of passive text stood taller than the chart
            Flow {
                visible: device.reading.health.length > 0 || device.reading.energy.length > 0
                    || device.reading.power.length > 0
                x: 14 + Metrics.glyphSlotWidth + 10
                width: Math.max(0, device.width - x - 12)
                topPadding: 4
                bottomPadding: 10
                spacing: 22
                Repeater {
                    model: [{ label: "Health", value: device.reading.health },
                        { label: "Stored / full", value: device.reading.energy },
                        { label: device.reading.powerLabel, value: device.reading.power }]
                        .filter(f => f.value.length > 0)
                    Column {
                        id: _figure
                        required property var modelData
                        Accessible.role: Accessible.StaticText
                        Accessible.name: _figure.modelData.label + " " + _figure.modelData.value
                        ShellText {
                            text: _figure.modelData.label
                            color: Theme.menuTextQuiet
                            font.pixelSize: Settings.fontCaption
                        }
                        ShellText {
                            text: _figure.modelData.value
                            color: Theme.withAlpha(Theme.text, 0.88)
                            font.pixelSize: Settings.fontLabel
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
            ToggleRow {
                id: _limitRow
                visible: device.limit !== null
                glyph: "󱈑"
                label: "Charge limit"
                description: device.limit !== null && !device.limit.on && BatteryLimit.fullOnce.includes(device.nativePath)
                    ? "Off until you unplug" : BatteryLimit.describe(device.limit)
                checked: device._writing ? BatteryLimit.pendingOn : device.limit !== null && device.limit.on
                onToggled: nextChecked => BatteryLimit.setEnabled(device.nativePath, nextChecked)
            }
            ControlRow {
                // a trip day: full this once, with no limit to remember to turn back on. Only plugged in, as it
                // returns the moment the laptop runs on battery
                visible: _limitRow.visible && device.limit.on && !device._writing && Battery.onAc
                glyph: "󰂅"
                title: "Charge to full once"
                status: "The limit returns when you unplug"
                onActivated: BatteryLimit.chargeFullOnce(device.nativePath)
            }
            HintText {
                visible: _limitRow.visible && BatteryLimit.lastError.length > 0
                    && BatteryLimit.errorNative === device.nativePath
                text: BatteryLimit.lastError
                textColor: Theme.menuTextWarning
            }
        }
    }

    Repeater {
        model: Battery.peripherals
        ControlRow {
            required property var modelData
            glyph: modelData.glyph
            title: modelData.name
            valueText: modelData.pct + "%"
            passive: true
        }
    }

    // a read that failed belongs to no battery, and may have left no switch to sit under
    HintText {
        visible: BatteryLimit.lastError.length > 0 && BatteryLimit.errorNative.length === 0
        text: BatteryLimit.lastError
        textColor: Theme.menuTextWarning
    }
}
