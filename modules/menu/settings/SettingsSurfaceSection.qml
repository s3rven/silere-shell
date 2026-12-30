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
            // at a large interface size the widget row needs the Normal height anyway, and Compact drew the same bar
            readonly property bool _compactFits: Metrics.barRowHeight + 4 < 36
            currentValue: _compactFits ? ShellSettings.barHeight : Math.max(36, ShellSettings.barHeight)
            readonly property var _sizes: [
                { value: 28, label: "Compact" },
                { value: 36, label: "Normal"  },
                { value: 44, label: Metrics.barVertical ? "Wide" : "Tall" }
            ].filter(o => o.value !== 28 || _compactFits)
            // a look, such as Docked, or `silere set` can sit between them: without a chip of its own none was lit
            model: _sizes.some(o => o.value === currentValue) ? _sizes
                : _sizes.concat([{ value: currentValue, label: currentValue + "px" }]).sort((a, b) => a.value - b.value)
        }
        // docked pins the bar's own corners to zero; the hover capsule and OSD pill still take
        // this radius, and they round at half a row rather than half the bar
        SliderRow {
            label: ShellSettings.barFloating ? "Roundness"
                : ShellSettings.osdMatchBar && !ShellSettings.osdBarIntegrated ? "OSD & highlight corners" : "Highlight corners"
            key: "barRadius"
            displayValue: ShellSettings.barRadius === 0 ? "Flat"
                : ShellSettings.barRadius >= (ShellSettings.barFloating
                    ? Metrics.barHeight / 2 : Metrics.barRowHeight / 2) ? "Round"
                : ShellSettings.barRadius + "px"
        }
        ToggleRow {
            label: "Auto-hide"
            description: "Shows when the pointer touches its edge"
            key: "barAutoHide"
        }
        ToggleRow {
            label: "Floating bar"
            key: "barFloating"
        }
        // one disclosure for one toggle: two gated on the same flag played two reveals
        CollapsibleSection {
            expanded: ShellSettings.barFloating
            SliderRow {
                label: "Length"
                key: "barWidth"
                step: 0.02
                displayValue: Math.round(ShellSettings.barWidth * 100) + "%"
            }
            // stepped in 4s: the bar edge has to stay on the 4px grid or hairlines straddle a physical pixel
            SliderRow {
                label: "Edge gap"
                key: "barGap"
                step: 4
                displayValue: ShellSettings.barGap === 0 ? "None" : ShellSettings.barGap + "px"
            }
        }
    }

    SettingsCard {
        title: "Readings"
        ToggleRow {
            label: "Level rings"
            description: "Volume, brightness, battery, microphone"
            key: "levelRings"
        }
        ToggleRow {
            label: "Reveal values on hover"
            key: "valuesOnHover"
        }
        CollapsibleSection {
            expanded: ShellSettings.valuesOnHover && !ShellSettings.levelRings
            ToggleRow {
                key: "hoverLevelBar"
                label: "Level bars"
                description: "A thin line shows each level until hover"
            }
        }
        ToggleRow {
            label: "Hover highlight"
            key: "barHoverHighlight"
        }
    }
}
