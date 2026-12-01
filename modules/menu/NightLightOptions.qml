import QtQuick
import "../../config"
import "../../services"
import "controls"

// Night Light's choices under its row; Home adds the sun's arc below them
Column {
    width: parent ? parent.width : 0

    ToggleRow {
        glyph: "󰖙"
        label: "Follow sun position"
        description: ShellSettings.nightLightAuto ? NightLight.locationLabel : ""
        checked: ShellSettings.nightLightAuto
        onToggled: nextChecked => ShellSettings.nightLightAuto = nextChecked
    }
    SliderRow {
        id: _temp
        glyph: "󰔄"
        // following the sun, this is where dusk ends
        label: ShellSettings.nightLightAuto ? "Night temperature" : "Temperature"
        displayValue: Math.round(_temp.shownValue) + "K"
        value: ShellSettings.nightLightTemp
        min: 1000; max: 6500; step: 100
        // each value relaunches the gamma tool, which drops to white in between
        commitOnRelease: true
        glyphColor: Theme.withAlpha(Theme.warning, 0.85)
        onChanged: (v) => ShellSettings.nightLightTemp = v
    }
}
