import QtQuick
import "../../config"
import "../../services"
import "controls"

// the lights beside the backlight: which panel its slider moves, where there are several, the keyboard's, and each
// external display's
CollapsibleSection {
    id: root

    // without the scanned level, so a rescan that only read a new level does not rebuild a slider in use
    readonly property var _displays: (Brightness.controllable ? DisplayBrightness.besideBacklight(Brightness.deviceName)
        : DisplayBrightness.controllableDisplays).map(d => ({ key: d.key, label: d.label }))

    Repeater {
        model: Brightness.devices.length > 1 ? Brightness.deviceChoices : []
        InlineOptionRow {
            required property var modelData
            glyph: modelData.value === "" ? "󰘸" : "󰃟"
            label: modelData.label
            selected: modelData.value === Brightness.deviceChoice
            accessiblePrefix: "Brightness display"
            onTriggered: ShellSettings.brightnessDevice = modelData.value
        }
    }

    QuickSlider {
        readonly property int _levels: Math.max(1, KeyboardBrightness.maximum)
        width: root.width
        visible: KeyboardBrightness.ready
        glyph: "󰌌"
        accessibleName: "Keyboard light"
        wheelKey: "keyboardlight"
        interactionKey: KeyboardBrightness.key
        step: 1 / _levels
        value: KeyboardBrightness.currentLevel / _levels
        valueText: value <= 0 ? "Off" : Math.round(100 * value) + "%"
        onMoved: value => KeyboardBrightness.setLevel(Math.round(value * _levels))
    }
    HintText {
        visible: KeyboardBrightness.lastError.length > 0
        text: KeyboardBrightness.lastError
        textColor: Theme.menuTextWarning
    }
    Repeater {
        model: root._displays
        QuickSlider {
            required property var modelData
            width: root.width
            glyph: "󰍹"
            label: modelData.label
            accessibleName: modelData.label + " brightness"
            wheelKey: "displaylight"
            interactionKey: modelData.key
            value: DisplayBrightness.levelFor(modelData.key) / 100
            valueText: Math.round(shownValue * 100) + "%"
            commitOnRelease: true
            onMoved: value => DisplayBrightness.setPercent(modelData.key, Math.max(1, Math.round(value * 100)))
        }
    }
    HintText {
        visible: ShellSettings.ddcBrightnessEnabled && DisplayBrightness.lastError.length > 0
        text: DisplayBrightness.lastError
    }
}
