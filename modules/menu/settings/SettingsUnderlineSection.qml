pragma ComponentBehavior: Bound

import QtQuick
import "../../../services"
import "../controls"

CardColumns {
    id: root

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

    SettingsCard {
        title: "Bar line"
        ToggleRow {
            label: "Bar line"
            // on a floating bar the line runs all the way round it
            description: ShellSettings.barFloating ? "A thin line around the bar" : "A thin line on the side that faces your windows"
            searchKey: "barBorderVisible"
            checked: root._enabled
            onToggled: nextChecked => root._setEnabled(nextChecked)
        }
        CollapsibleSection {
            expanded: root._enabled
            ChoiceChipRow {
                label: "Line style"
                description: "Reactive lights up when something happens; you choose what below"
                searchKey: "underlineGlow"
                currentValue: root._style
                model: [
                    { value: "static", label: "Plain" },
                    { value: "glow",   label: "Reactive" }
                ]
                onChosen: (v) => root._setStyle(v)
            }
            SliderRow {
                label: ShellSettings.underlineGlow ? "Glow strength" : "Line strength"
                // the row swaps its key with the mode, so search lands here rather than on the style above
                searchKey: ShellSettings.underlineGlow ? "glowStrength" : "barLineStrength"
                value: ShellSettings.underlineGlow ? ShellSettings.glowStrength : ShellSettings.barLineStrength
                // every glow layer is pinned by 1.75 (0.42/0.24 is the last to clamp), so the
                // travel stops there; the static line's alpha has room to 4.09 and is capped by taste
                min: 0.5; max: ShellSettings.underlineGlow ? 1.75 : 3.0; step: 0.05
                // the plain line's default is the end of its travel, which reads as full, not as three times over
                displayValue: Math.round((ShellSettings.underlineGlow
                    ? ShellSettings.glowStrength : ShellSettings.barLineStrength / 3) * 100) + "%"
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
                MoreRows {
                    title: "More line options"
                    description: "How far the glow reaches, and a glow at rest"
                    ToggleRow {
                        label: "Light the whole line"
                        description: "The glow fills the line from end to end instead of one part"
                        key: "underlineFullWidth"
                    }
                    ToggleRow {
                        label: "Always glow a little"
                        description: "Keeps a faint glow while nothing happens"
                        key: "underlineIdleGlow"
                    }
                }
            }
        }
    }

    // the last section of the page, so its arrival moves nothing above it
    CollapsibleSection {
        expanded: ShellSettings.underlineGlow
        SettingsCard {
            title: "Line lights up for"
            ToggleRow {
                label: "Notifications"
                description: "When a notification pops up"
                key: "underlineNotifGlow"
            }
            ToggleRow {
                label: "Network disconnect"
                description: "When the connection drops, not when you turn Wi-Fi off"
                key: "underlineNetGlow"
            }
            ToggleRow {
                label: "Battery low"
                description: "Below the level set in OSD & alerts"
                key: "underlineBattGlow"
                visible: Battery.available
            }
            ToggleRow {
                label: "Temperature"
                description: "While the CPU is over the limit set in OSD & alerts"
                key: "underlineTempGlow"
                visible: !CpuTemp.sensorMissing
            }
            ToggleRow {
                label: "Screenshots"
                description: "When a screenshot is saved"
                key: "underlineScreenshotGlow"
                // niri reports its own screenshots; elsewhere a folder watcher sees them land
                available: !SystemTools.ready || SystemTools.hasInotifywait || Compositor.caps.screenshotEvents
                dependsNote: "Install inotify-tools first"
            }
            HintText {
                flush: true
                visible: SystemTools.hasInotifywait && Screenshot.watcherRetired && !Compositor.caps.screenshotEvents
                text: "Create ~/Pictures/Screenshots, then press Refresh in Settings › Overview."
            }
            HintText {
                flush: true
                // the base glow line is drawn either way; what is missing here is anything to react to
                visible: !root._hasReactiveSource
                text: "Nothing is on here, so the line will not light up."
            }
        }
    }
}
