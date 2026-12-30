import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {
    id: root

    readonly property int _chipW: Math.max(_position.naturalChipWidth, _height.naturalChipWidth)

    SettingsCard {
        title: "Position & shape"
        ChoiceChipRow {
            id: _position
            key: "barPosition"
            chipWidthFloor: root._chipW
            label: "Position"
            description: "The screen edge the bar sits on"
            model: [
                { value: "top",    label: "Top"    },
                { value: "bottom", label: "Bottom" },
                { value: "left",   label: "Left"   },
                { value: "right",  label: "Right"  }
            ]
        }
        ChoiceChipRow {
            id: _height
            key: "barHeight"
            chipWidthFloor: root._chipW
            label: "Thickness"
            // at a large interface size the widget row needs the Normal height anyway, and Slim drew the same bar
            readonly property bool _slimFits: Metrics.barRowHeight + 4 < 36
            currentValue: _slimFits ? ShellSettings.barHeight : Math.max(36, ShellSettings.barHeight)
            readonly property var _sizes: [
                { value: 28, label: "Slim"   },
                { value: 36, label: "Normal" },
                { value: 44, label: "Thick"  }
            ].filter(o => o.value !== 28 || _slimFits)
            // a look, such as Docked, or `silere set` can sit between them: without a chip of its own none was lit
            model: _sizes.some(o => o.value === currentValue) ? _sizes
                : _sizes.concat([{ value: currentValue, label: currentValue + "px" }]).sort((a, b) => a.value - b.value)
        }
        ToggleRow {
            label: "Auto-hide"
            description: "Hides the bar until the pointer rests on its screen edge"
            key: "barAutoHide"
        }
        ToggleRow {
            label: "Floating bar"
            description: "Shorter than the screen edge, with a length and a gap you choose"
            key: "barFloating"
        }
        // one disclosure for one toggle: two gated on the same flag played two reveals
        CollapsibleSection {
            expanded: ShellSettings.barFloating
            SliderRow {
                label: "Length"
                description: "How much of the screen edge the bar covers"
                key: "barWidth"
                step: 0.02
                displayValue: Math.round(ShellSettings.barWidth * 100) + "%"
            }
            // stepped in 4s: the bar edge has to stay on the 4px grid or hairlines straddle a physical pixel
            SliderRow {
                label: "Edge gap"
                description: "Space between the bar and the screen edge"
                key: "barGap"
                step: 4
                displayValue: ShellSettings.barGap === 0 ? "None" : ShellSettings.barGap + "px"
            }
        }
        // docked pins the bar's own corners to zero; the hover capsule and OSD pill still take
        // this radius, and they round at half a row rather than half the bar
        SliderRow {
            label: "Roundness"
            description: ShellSettings.barFloating ? "How round the corners of the bar, menus and popups are"
                : ShellSettings.osdMatchBar && !ShellSettings.osdBarIntegrated
                    ? "How round the volume display and the hover highlight are"
                : "How round the hover highlight is"
            key: "barRadius"
            displayValue: ShellSettings.barRadius === 0 ? "Flat"
                : ShellSettings.barRadius >= (ShellSettings.barFloating
                    ? Metrics.barHeight / 2 : Metrics.barRowHeight / 2) ? "Round"
                : ShellSettings.barRadius + "px"
        }
    }

    SettingsCard {
        title: "Values and levels"
        ToggleRow {
            label: "Show values only on hover"
            description: "Volume, battery and other numbers wait until you point at them"
            key: "valuesOnHover"
        }
        ToggleRow {
            label: "Level rings"
            description: "A ring round the icon shows volume, brightness, battery and microphone level"
            key: "levelRings"
        }
        CollapsibleSection {
            expanded: ShellSettings.valuesOnHover && !ShellSettings.levelRings
            ToggleRow {
                key: "hoverLevelBar"
                label: "Level lines"
                description: "A thin line under the icon shows the level while its number is hidden"
            }
        }
        ToggleRow {
            label: "Hover highlight"
            description: "Lights up a widget while you point at it"
            key: "barHoverHighlight"
        }
    }
}
