import QtQuick
import "../../config"
import "../../services"
import "controls"

// the lights beside the backlight: the keyboard's, and each external display's
CollapsibleSection {
    id: root

    property var displays: []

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
        // without the scanned level, so a rescan that only read a new level does not rebuild a slider in use
        model: root.displays.map(d => ({ key: d.key, label: d.label }))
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
