import QtQuick
import "../../../services"
import "../controls"

Column {
    id: root
    width: parent ? parent.width : 0

    // switching a rule off removes its row, and a list model rebuilds every row: the keys go on from the row now in its place
    function _refocus(index: int): void {
        const row = _ruleRows.count > 0 ? _ruleRows.itemAt(Math.min(index, _ruleRows.count - 1)) : _keepFor
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
    }

    SectionLabel { label: "HISTORY"; first: true }
    SettingsCard {
        ToggleRow {
            glyph: "󰋚"; label: "Keep after restart"
            description: "Off also clears text saved earlier"
            key: "notifHistoryPersistent"
        }
        SliderRow {
            id: _historyLimit
            glyph: "󰆙"; label: "History limit"
            displayValue: Math.round(_historyLimit.shownValue)
            key: "notifHistoryLimit"
            step: 5
            // each lower step deletes rows for good, so only the value let go of applies
            commitOnRelease: true
        }
        SelectRow {
            id: _keepFor
            key: "notifHistoryDays"
            glyph: "󰥔"; label: "Keep history for"
            fallbackLabel: ShellSettings.notifHistoryDays === 0 ? "Until cleared"
                : ShellSettings.notifHistoryDays + " days"
            model: [
                { value: 0, label: "Until cleared" },
                { value: 1, label: "1 day" },
                { value: 7, label: "1 week" },
                { value: 30, label: "1 month" }
            ]
        }
        HintText {
            visible: ShellSettings.notifHistoryDays > 0
            text: "Shortening this deletes older history now."
        }
    }

    SectionLabel { label: "APPS" }
    SettingsCard {
        ControlRow {
            visible: _ruleRows.count === 0
            searchKey: "notifMutedApps"
            // with no rule at all, a search for either kind lands here
            readonly property string key: "notifPriorityApps"
            glyph: "󰂜"
            title: "No app rules"
            status: "Pick an app in the Notifications tab"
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
                glyph: _muted ? "󰪑" : "󰂞"
                label: Notifications.appLabel(modelData.name)
                description: _muted ? "Muted" : "Always shown"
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
