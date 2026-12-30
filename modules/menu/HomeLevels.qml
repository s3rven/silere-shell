import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// volume and brightness at the head of Home: side by side over its two columns, or stacked in one. What each one's
// chevron holds opens where the page shows every other list
SettingsCard {
    id: root

    property bool wide: false
    // where the page's columns end and begin, so each slider keeps to the one under it
    property real leftWidth: width
    property real rightX: 0
    property string openFold: ""
    property bool brightnessShown: false
    // the displays a kernel DDC backlight does not already drive
    readonly property var displaysBeside: DisplayBrightness.besideBacklight(Brightness.deviceName)
    readonly property bool brightnessOpenable: Brightness.devices.length > 1 || root.displaysBeside.length > 0
        || KeyboardBrightness.ready || KeyboardBrightness.lastError.length > 0
    signal foldToggled(string which)

    readonly property bool _both: Audio.ready && root.brightnessShown
    readonly property bool _beside: root.wide && root._both
    readonly property string _error: root.brightnessShown ? Brightness.lastError : ""
    readonly property bool _alone: root._error.length === 0 && !_lights.layoutPresent

    function restorePickerFocus(picker: Item): void {
        (root.openFold === "brightness" ? _brightness : _volume).restorePickerFocus(picker)
    }

    Item {
        width: root.width
        height: _volume.height * (root._both && !root.wide ? 2 : 1)
        visible: Audio.ready || root.brightnessShown

        QuickSlider {
            id: _volume
            visible: Audio.ready
            width: root._beside ? root.leftWidth : root.width
            topRadius: root.radius
            bottomRadius: root._alone && (root._beside || !root.brightnessShown) ? root.radius : 0
            glyph: Audio.icon
            accessibleName: "Volume"
            wheelKey: "volume"
            interactionKey: Audio.sink ? String(Audio.sink.id) : ""
            value: Audio.uiVolume
            valueText: Audio.label
            adjustable: Audio.ready && !Audio.profileSwitching
            glyphClickable: adjustable
            muted: Audio.muted
            opensBeside: true
            expandable: true
            expanded: root.openFold === "volume"
            onGlyphClicked: Audio.toggleMute()
            onExpandToggled: root.foldToggled("volume")
            onMoved: value => Audio.setVolume(value)
            RowMark { row: _volume; active: _volume.expanded }
        }
        QuickSlider {
            id: _brightness
            visible: root.brightnessShown
            x: root._beside ? root.rightX : 0
            y: root._both && !root.wide ? _volume.height : 0
            width: root.width - x
            topRadius: y > 0 ? 0 : root.radius
            bottomRadius: root._alone ? root.radius : 0
            glyph: Brightness.icon
            accessibleName: "Brightness"
            wheelKey: "brightness"
            interactionKey: Brightness.deviceName
            value: Brightness.pendingPercent / 100
            valueText: Brightness.pendingPercent + "%"
            adjustable: Brightness.controllable
            opensBeside: true
            expandable: root.brightnessOpenable
            expanded: root.openFold === "brightness"
            reserveExpandSlot: Audio.ready
            onExpandToggled: root.foldToggled("brightness")
            onMoved: value => Brightness.setPercent(Math.round(value * 100))
            RowMark { row: _brightness; active: _brightness.expanded }
        }
        Hairline {
            visible: root._both
            vertical: root._beside
            x: root._beside ? Math.round((root.leftWidth + root.rightX) / 2) : root.dividerIndent
            y: root._beside ? 12 : _volume.height
            width: root._beside ? thickness : root.width - x - 14
            height: root._beside ? parent.height - 24 : thickness
            color: Theme.menuDivider
        }
    }
    HintText {
        visible: root._error.length > 0
        text: root._error
        textColor: Theme.withAlpha(Theme.error, 0.90)
    }
    // with a backlight they are behind its chevron
    LightRows {
        id: _lights
        expanded: !root.brightnessShown
        displays: root.brightnessShown ? [] : DisplayBrightness.controllableDisplays
    }
}
