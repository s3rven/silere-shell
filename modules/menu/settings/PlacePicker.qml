pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

// the city the weather is for, in place of the time zone's own. What is typed leaves the computer only on Enter
Column {
    id: root

    readonly property string _saved: Weather.chosen?.label ?? ""

    width: parent ? parent.width : 0
    onVisibleChanged: if (!visible) _place.revert()
    Component.onDestruction: Weather.forgetSearch()

    FieldRow {
        id: _place
        label: "Place"
        description: "Type a city and press Enter; leave it empty for your time zone's city"
        searchKey: "weatherPlace"
        accessibleName: "Weather place"
        accessibleNote: _hint.visible ? _hint.text : ""
        value: root._saved
        placeholder: Weather.place.length > 0 ? Weather.place : "Time zone's city"
        onSubmitted: text => {
            if (text.trim().length > 0) Weather.search(text)
            else if (root._saved.length > 0) ShellSettings.weatherPlace = ""
            else _place.revert()
        }
        onReverted: Weather.forgetSearch()
    }
    Repeater {
        model: Weather.found.length
        InlineOptionRow {
            required property int index
            readonly property var place: Weather.found[index] ?? null
            flush: true
            label: place?.label ?? ""
            accessiblePrefix: "Place"
            onTriggered: {
                ShellSettings.weatherPlace = place.value
                _place.focusField()
            }
        }
    }
    HintText {
        id: _hint
        visible: text.length > 0
        text: Weather.searching ? "Searching…"
            : Weather.searchNote.length > 0 ? Weather.searchNote
            : Weather.found.length > 0 ? "Pick the one you mean." : ""
        textColor: Weather.searchNote.length > 0 ? Theme.menuTextWarning : Theme.menuTextDetail
    }
}
