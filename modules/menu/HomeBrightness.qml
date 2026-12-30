import QtQuick
import "../../config"
import "../../services"
import "controls"

// the backlight's level on Home. What its chevron holds opens where the page shows every other list; without a
// backlight the external displays and the keyboard light stand here instead
SettingsCard {
    id: root

    property bool expanded: false
    // under a volume that has a chevron, a chevron's room here too: two stacked bars are one length
    property alias reserveExpandSlot: _level.reserveExpandSlot
    // room to spare: a level is what people reach for most
    property real levelHeight: Metrics.rowHeightFor(56)
    // an error counts too: behind the chevron is the one place that says it
    readonly property bool brightnessOpenable: Brightness.devices.length > 1 || DisplayBrightness.besideBacklight(Brightness.deviceName).length > 0
        || KeyboardBrightness.ready || KeyboardBrightness.lastError.length > 0
        || ShellSettings.ddcBrightnessEnabled && DisplayBrightness.lastError.length > 0
    signal expandToggled()

    function restorePickerFocus(picker: Item): void { _level.restorePickerFocus(picker) }

    QuickSlider {
        id: _level
        visible: Brightness.controllable
        height: root.levelHeight
        glyph: Brightness.icon
        accessibleName: "Brightness"
        wheelKey: "brightness"
        interactionKey: Brightness.deviceName
        value: Brightness.pendingPercent / 100
        valueText: Brightness.pendingPercent + "%"
        opensBeside: true
        expandable: root.brightnessOpenable
        expanded: root.expanded
        onExpandToggled: root.expandToggled()
        onMoved: value => Brightness.setPercent(Math.round(value * 100))
        RowMark { row: _level; active: _level.expanded }
    }
    HintText {
        wells: true
        visible: Brightness.controllable && Brightness.lastError.length > 0
        text: Brightness.lastError
        textColor: Theme.withAlpha(Theme.error, 0.90)
    }
    LightRows { expanded: !Brightness.controllable }
}
