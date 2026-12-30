import QtQuick
import "../../../services"
import "../controls"

CardColumns {
    id: root

    readonly property int _chipW: Math.max(_position.naturalChipWidth, _maxShown.naturalChipWidth)

    SettingsCard {
        title: "Popups"
        ToggleRow {
            label: "Popup notifications"
            description: "When off, new ones go straight to history"
            key: "notifPopupEnabled"
        }
        CollapsibleSection {
            expanded: ShellSettings.notifPopupEnabled
            ChoiceChipRow {
                id: _position
                key: "notifPosition"
                chipWidthFloor: root._chipW
                label: "Popup position"
                description: "On the bar's edge; at the top with a side bar"
                model: [
                    { value: "top-left",   label: "Left"   },
                    { value: "top-center", label: "Center" },
                    { value: "top-right",  label: "Right"  }
                ]
            }
            SliderRow {
                label: "Dismiss after"
                description: "If the app sets no time of its own; critical ones stay until you close them"
                displayValue: (ShellSettings.notifDefaultTimeout / 1000) + "s"
                key: "notifDefaultTimeout"
                step: 1000
            }
            ChoiceChipRow {
                id: _maxShown
                key: "notifMaxVisible"
                chipWidthFloor: root._chipW
                label: "Popups at once"
                description: "Older ones wait behind a Show more button"
                model: [
                    { value: 3, label: "3"   },
                    { value: 5, label: "5"   },
                    { value: 0, label: "All" }
                ]
            }
            ToggleRow {
                label: "Group conversations"
                description: "Messages with the same app and title share one card"
                key: "notifGroupThreads"
            }
        }
    }

    // what holds popups back, and what still gets through. With popups off the three rows about them stay, dimmed
    SettingsCard {
        title: "Do Not Disturb"
        ToggleRow {
            label: "Hide in fullscreen and calls"
            description: "Popups wait in history during fullscreen windows and calls"
            key: "notifFullscreenSilence"
            available: ShellSettings.notifPopupEnabled
            dependsNote: "Popups are off"
        }
        ToggleRow {
            label: "Hide while sharing screen"
            description: Notifications.automaticShareDetection ? "Popups wait in history while others can see your screen"
                : "Your compositor does not report sharing; turn on Presentation Mode yourself"
            key: "notifScreenShareSilence"
            available: ShellSettings.notifPopupEnabled
            dependsNote: "Popups are off"
        }
        ToggleRow {
            label: "Quiet hours"
            description: "No popups between two times, every day"
            key: "dndSchedule"
        }
        CollapsibleSection {
            expanded: ShellSettings.dndSchedule
            SliderRow {
                label: "Quiet hours start"
                displayValue: DateTime.hourText(ShellSettings.dndFrom)
                key: "dndFrom"
            }
            SliderRow {
                label: "Quiet hours end"
                description: "The next day, when it is earlier than the start"
                displayValue: DateTime.hourText(ShellSettings.dndTo)
                key: "dndTo"
            }
            HintText {
                visible: ShellSettings.dndFrom === ShellSettings.dndTo
                text: "Start and end match, so nothing is silenced."
            }
        }
        ToggleRow {
            label: "Let critical through"
            description: "Critical ones still pop up, even from muted apps, but not on a shared screen"
            key: "notifCriticalBypass"
            available: ShellSettings.notifPopupEnabled
            dependsNote: "Popups are off"
        }
    }
}
