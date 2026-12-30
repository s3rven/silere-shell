import QtQuick
import "../../../services"
import "../controls"

CardColumns {
    id: root

    // switching a rule off removes its row, and a list model rebuilds every row: the keys go on from the row now in its place
    function _refocus(index: int): void {
        const row = _ruleRows.count > 0 ? _ruleRows.itemAt(Math.min(index, _ruleRows.count - 1)) : _keepFor
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
    }

    SettingsCard {
        title: "History"
        ToggleRow {
            label: "Keep after restart"
            description: "When off, a restart clears it, and entries from before are deleted now"
            key: "notifHistoryPersistent"
        }
        SliderRow {
            id: _historyLimit
            label: "History limit"
            description: "How many to keep; a lower number deletes the oldest at once"
            displayValue: Math.round(_historyLimit.shownValue)
            key: "notifHistoryLimit"
            step: 5
            // each lower step deletes rows for good, so only the value let go of applies
            commitOnRelease: true
        }
        SelectRow {
            id: _keepFor
            key: "notifHistoryDays"
            label: "Keep history for"
            description: "A shorter time deletes older ones at once"
            fallbackLabel: ShellSettings.notifHistoryDays === 0 ? "Until cleared"
                : ShellSettings.notifHistoryDays + " days"
            model: [
                { value: 0, label: "Until cleared" },
                { value: 1, label: "1 day" },
                { value: 7, label: "1 week" },
                { value: 30, label: "1 month" }
            ]
        }
    }

    SettingsCard {
        title: "App rules"
        ControlRow {
            visible: _ruleRows.count === 0
            searchKey: "notifMutedApps"
            // with no rule at all, a search for either kind lands here
            readonly property string key: "notifPriorityApps"
            title: "No app rules"
            status: "Open the menu, choose Notifications, then an app, to mute it or always show it"
            passive: true
        }
        // switching one off gives the app back the settings above, and the row leaves with it
        Repeater {
            id: _ruleRows
            model: ShellSettings.notifMutedAppNames.map(n => ({ name: n, rule: "muted" }))
                .concat(ShellSettings.notifPriorityAppNames.map(n => ({ name: n, rule: "always" })))
            delegate: ToggleRow {
                required property var modelData
                required property int index
                readonly property bool _muted: modelData.rule === "muted"
                searchKey: _muted ? "notifMutedApps" : "notifPriorityApps"
                label: Notifications.appLabel(modelData.name)
                description: _muted ? "Muted: only in history. Switch off to remove the rule"
                    : "Always shown, even in Do Not Disturb. Switch off to remove the rule"
                checked: true
                Accessible.name: (_muted ? "Mute popups from " : "Always show popups from ") + label
                onToggled: {
                    const refocus = activeFocus ? index : -1
                    ShellSettings.setNotifAppRule(modelData.name, "")
                    if (refocus >= 0) Qt.callLater(root._refocus, refocus)
                }
            }
        }
    }
}
