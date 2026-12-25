pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

Column {
    id: root

    property bool firstSection: true
    width: parent ? parent.width : 0

    readonly property bool _enabled: ShellSettings.barBorderVisible || ShellSettings.underlineGlow
    readonly property string _style: ShellSettings.underlineGlow ? "glow" : "static"
    readonly property bool _hasReactiveSource:
        ShellSettings.underlineIdleGlow
        || ShellSettings.underlineNotifGlow
        || ShellSettings.underlineNetGlow
        || (Battery.available && ShellSettings.underlineBattGlow)
        || (!CpuTemp.sensorMissing && ShellSettings.underlineTempGlow)
        || (((SystemTools.hasInotifywait && !Screenshot.watcherRetired) || Compositor.caps.screenshotEvents)
            && ShellSettings.underlineScreenshotGlow)

    function _setEnabled(enabled) {
        if (!enabled) {
            ShellSettings.batch(() => {
                ShellSettings.underlineLastStyle = root._style
                ShellSettings.barBorderVisible = false
                ShellSettings.underlineGlow = false
            })
            return
        }
        root._setStyle(ShellSettings.underlineLastStyle)
    }

    function _setStyle(style) {
        const next = style === "glow" ? "glow" : "static"
        ShellSettings.batch(() => {
            ShellSettings.underlineLastStyle = next
            ShellSettings.barBorderVisible = next === "static"
            ShellSettings.underlineGlow = next === "glow"
            if (next === "glow" && !root._hasReactiveSource) {
                ShellSettings.underlineNotifGlow = true
                ShellSettings.underlineNetGlow = true
            }
        })
    }

    SectionLabel { label: "LINE"; first: root.firstSection }

    SettingsCard {
        ToggleRow {
            // on a floating bar the line runs all the way round it
            glyph: "󰍴"
            label: ShellSettings.barFloating ? "Outline" : Metrics.barVertical ? "Edge line" : "Underline"
            searchKey: "barBorderVisible"
            checked: root._enabled
            onToggled: nextChecked => root._setEnabled(nextChecked)
        }
        CollapsibleSection {
            expanded: root._enabled
            ChoiceChipRow {
                glyph: "󰗈"; label: "Line mode"
                searchKey: "underlineGlow"
                currentValue: root._style
                model: [
                    { value: "static", label: "Line" },
                    { value: "glow",   label: "Reactive" }
                ]
                onChosen: (v) => root._setStyle(v)
            }
            SliderRow {
                glyph: "󰃠"
                label: ShellSettings.underlineGlow ? "Glow strength" : "Line strength"
                // the row swaps its key with the mode, so search lands here rather than on the Mode chip
                searchKey: ShellSettings.underlineGlow ? "glowStrength" : "barLineStrength"
                value: ShellSettings.underlineGlow ? ShellSettings.glowStrength : ShellSettings.barLineStrength
                // every glow layer is pinned by 1.75 (0.42/0.24 is the last to clamp), so the
                // travel stops there; the static line's alpha has room to 4.09 and is capped by taste
                min: 0.5; max: ShellSettings.underlineGlow ? 1.75 : 3.0; step: 0.05
                displayValue: Math.round((ShellSettings.underlineGlow
                    ? ShellSettings.glowStrength : ShellSettings.barLineStrength) * 100) + "%"
                onChanged: (v) => {
                    if (ShellSettings.underlineGlow) {
                        ShellSettings.glowStrength = v
                    } else {
                        ShellSettings.barLineStrength = v
                    }
                }
            }
            CollapsibleSection {
                expanded: ShellSettings.underlineGlow
                ToggleRow {
                    glyph: "󱝊"; label: "Full length"
                    key: "underlineFullWidth"
                }
                ToggleRow {
                    glyph: "󰊠"; label: "Ambient glow"
                    key: "underlineIdleGlow"
                }
            }
        }
    }

    CollapsibleSection {
        id: _glowSection
        expanded: ShellSettings.underlineGlow
        Loader {
            width: parent.width
            active: ShellSettings.underlineGlow || _glowSection.height > 0.5
            height: item ? item.implicitHeight : 0
            sourceComponent: Component {
                Column {
                    width: parent.width
                    SectionLabel { label: "LINE LIGHTS UP FOR" }
                    SettingsCard {
                        ToggleRow {
                            glyph: "󰂚"; label: "Notifications"
                            key: "underlineNotifGlow"
                        }
                        ToggleRow {
                            glyph: "󰤭"; label: "Network disconnect"
                            key: "underlineNetGlow"
                        }
                        ToggleRow {
                            glyph: "󱃍"; label: "Battery low"
                            key: "underlineBattGlow"
                            visible: Battery.available
                        }
                        ToggleRow {
                            glyph: "󰔏"; label: "Temperature"
                            key: "underlineTempGlow"
                            visible: !CpuTemp.sensorMissing
                        }
                        ToggleRow {
                            glyph: "󰄀"; label: "Screenshots"
                            key: "underlineScreenshotGlow"
                            // niri reports its own screenshots; elsewhere a folder watcher sees them land
                            available: !SystemTools.ready || SystemTools.hasInotifywait || Compositor.caps.screenshotEvents
                            dependsNote: "No inotify-tools"
                        }
                        HintText {
                            visible: SystemTools.hasInotifywait && Screenshot.watcherRetired && !Compositor.caps.screenshotEvents
                            text: "Create ~/Pictures/Screenshots, then press Refresh in Settings › Overview."
                        }
                        HintText {
                            // the base glow line is drawn either way; what is missing here is anything to react to
                            visible: !root._hasReactiveSource
                            text: "No event will light the underline."
                        }
                    }
                }
            }
        }
    }
}
