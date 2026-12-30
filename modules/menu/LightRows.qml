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

    SliderRow {
        fullWidth: true
        visible: KeyboardBrightness.ready
        glyph: "󰌌"
        label: "Keyboard light"
        min: 0; max: KeyboardBrightness.maximum; step: 1
        value: KeyboardBrightness.currentLevel
        displayValue: value === 0 ? "Off" : Math.round(100 * value / Math.max(1, max)) + "%"
        interactionKey: KeyboardBrightness.key
        onChanged: value => KeyboardBrightness.setLevel(value)
    }
    HintText {
        visible: KeyboardBrightness.lastError.length > 0
        text: KeyboardBrightness.lastError
        textColor: Theme.menuTextWarning
    }
    Repeater {
        model: root._displays
        SliderRow {
            required property var modelData
            fullWidth: true
            glyph: "󰍹"
            label: modelData.label + " brightness"
            min: 1; max: 100; step: 1
            value: DisplayBrightness.levelFor(modelData.key)
            displayValue: Math.round(shownValue) + "%"
            interactionKey: modelData.key
            commitOnRelease: true
            onChanged: value => DisplayBrightness.setPercent(modelData.key, value)
        }
    }
    HintText {
        visible: ShellSettings.ddcBrightnessEnabled && DisplayBrightness.lastError.length > 0
        text: DisplayBrightness.lastError
    }
}
