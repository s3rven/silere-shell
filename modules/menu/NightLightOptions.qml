import QtQuick
import "../../services"
import "controls"

// Night Light's choices under its row; Home adds the sun's arc below them
WellRows {
    ToggleRow {
        glyph: "󰖙"
        label: "Follow sun position"
        description: ShellSettings.nightLightAuto ? NightLight.locationLabel : ""
        checked: ShellSettings.nightLightAuto
        onToggled: nextChecked => ShellSettings.nightLightAuto = nextChecked
    }
    QuickSlider {
        id: _temp
        readonly property int _coolest: 6500
        readonly property int _warmest: 1000
        function _kelvin(level: real): int { return 100 * Math.round((_warmest + (_coolest - _warmest) * level) / 100) }
        glyph: "󰔄"
        // following the sun, this is where dusk ends
        accessibleName: ShellSettings.nightLightAuto ? "Night temperature" : "Temperature"
        wheelKey: "nightlight"
        value: (ShellSettings.nightLightTemp - _warmest) / (_coolest - _warmest)
        valueText: _kelvin(shownValue) + "K"
        step: 100 / (_coolest - _warmest)
        // each value relaunches the gamma tool, which drops to white in between
        commitOnRelease: true
        onMoved: level => ShellSettings.nightLightTemp = _kelvin(level)
    }
}
