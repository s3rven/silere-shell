import QtQuick
import "../../../services"
import "../controls"

Column {
    id: root
    width: parent ? parent.width : 0

    readonly property int _chipW: Math.max(_position.naturalChipWidth, _maxShown.naturalChipWidth)

    SectionLabel { label: "POPUPS"; first: true }
    SettingsCard {
        ToggleRow {
            label: "Popup notifications"
            key: "notifPopupEnabled"
        }
        CollapsibleSection {
            expanded: ShellSettings.notifPopupEnabled
            ToggleRow {
                label: "Hide in fullscreen and calls"
                key: "notifFullscreenSilence"
            }
            ToggleRow {
                label: "Hide while sharing screen"
                key: "notifScreenShareSilence"
                description: Notifications.automaticShareDetection ? "" : "Use Presentation Mode before sharing"
            }
            ToggleRow {
                label: "Group conversations"
                description: "Same app and title share one card"
                key: "notifGroupThreads"
            }
            SliderRow {
                label: "Dismiss after"
                displayValue: (ShellSettings.notifDefaultTimeout / 1000) + "s"
                key: "notifDefaultTimeout"
                step: 1000
            }
            ChoiceChipRow {
                id: _position
                key: "notifPosition"
                chipWidthFloor: root._chipW
                label: "Position"
                model: [
                    { value: "top-left",   label: "Left"   },
                    { value: "top-center", label: "Center" },
                    { value: "top-right",  label: "Right"  }
                ]
            }
            ChoiceChipRow {
                id: _maxShown
                key: "notifMaxVisible"
                chipWidthFloor: root._chipW
                label: "Max shown"
                model: [
                    { value: 3, label: "3"   },
                    { value: 5, label: "5"   },
                    { value: 0, label: "All" }
                ]
            }
        }
    }

    SectionLabel { label: "QUIET HOURS" }
    SettingsCard {
        ToggleRow {
            label: "Scheduled Do Not Disturb"
            key: "dndSchedule"
        }
        CollapsibleSection {
            expanded: ShellSettings.dndSchedule
            SliderRow {
                label: "From"
                displayValue: DateTime.hourText(ShellSettings.dndFrom)
                key: "dndFrom"
            }
            SliderRow {
                label: "To"
                displayValue: DateTime.hourText(ShellSettings.dndTo)
                key: "dndTo"
            }
            HintText {
                flush: true
                visible: ShellSettings.dndFrom === ShellSettings.dndTo
                text: "Start and end match, so nothing is silenced."
            }
        }
        ToggleRow {
            label: "Let critical through"
            description: "Past Do Not Disturb, fullscreen and muted apps"
            key: "notifCriticalBypass"
            available: ShellSettings.notifPopupEnabled
            dependsNote: "Popups are off"
        }
    }
}
