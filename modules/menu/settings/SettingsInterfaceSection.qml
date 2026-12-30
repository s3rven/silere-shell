pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {
    // opening the page is the refresh: fonts installed since the last visit show up here
    Component.onCompleted: FontScan.refreshIfStale(60000)

    SettingsCard {
        title: "Text & icons"
        SelectRow {
            key: "fontFamily"
            label: "Font"
            description: "For all of Silere; the list has the installed Nerd Fonts, which hold the icons"
            model: {
                const m = [{
                    value: "",
                    label: "JetBrainsMono (default)",
                    fontFamily: "JetBrainsMono Nerd Font"
                }]
                const fams = FontScan.families
                for (let i = 0; i < fams.length; i++) {
                    const f = fams[i]
                    if (f === "JetBrainsMono Nerd Font") continue
                    m.push({
                        value: f,
                        label: f.replace(/ Nerd Font( Mono)?$/, ""),
                        fontFamily: f
                    })
                }
                const cur = ShellSettings.fontFamily
                if (cur.length > 0 && m.findIndex(e => e.value === cur) < 0) {
                    m.push({
                        value: cur,
                        label: cur.replace(/ Nerd Font( Mono)?$/, "") + " (not installed)"
                    })
                }
                return m
            }
        }
        CollapsibleSection {
            expanded: FontScan.lastError.length > 0
                || (FontScan.scanned && FontScan.iconFamilies.length === 0)
            HintText {
                text: FontScan.lastError.length > 0 ? FontScan.lastError
                    : "No Nerd Font found; shell icons render as boxes until one is installed."
                textColor: FontScan.lastError.length > 0 ? Theme.menuTextWarning : Theme.menuTextDetail
            }
        }
        SelectRow {
            key: "uiScale"
            label: "Interface size"
            description: "Text and icons in all of Silere; your apps keep their size"
            fallbackLabel: Math.round(ShellSettings.uiScale * 100) + "%"
            model: [
                { value: 0.8,  label: "80%"  },
                { value: 0.9,  label: "90%"  },
                { value: 1.0,  label: "100%" },
                { value: 1.1,  label: "110%" },
                { value: 1.15, label: "115%" },
                { value: 1.25, label: "125%" },
                { value: 1.5,  label: "150%" }
            ]
        }
        ChoiceChipRow {
            key: "barIconSize"
            label: "App icon size"
            description: "App icons on the bar: the tray and the workspaces"
            readonly property var _sizes: [
                { value: 12, label: "Normal"      },
                { value: 15, label: "Large"       },
                { value: 18, label: "Extra large" }
            ]
            // `silere set` takes a size between them, which gets a choice of its own, as Thickness does
            model: _sizes.some(o => o.value === currentValue) ? _sizes
                : _sizes.concat([{ value: currentValue, label: currentValue + "px" }]).sort((a, b) => a.value - b.value)
        }
    }

    SettingsCard {
        title: "Accessibility"
        ToggleRow {
            label: "High contrast"
            description: "Stronger text and lines, and a bar that is almost solid"
            key: "highContrast"
        }
        ToggleRow {
            label: "Reduce motion"
            description: "No sliding, fading or pulsing; also stops the visualizer"
            key: "reduceMotion"
        }
    }
}
