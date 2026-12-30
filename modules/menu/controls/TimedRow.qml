import QtQuick
import "../../../services"

// a choice of how long: the length of time, and the hour it ends at
InlineOptionRow {
    required property int modelData
    readonly property int minutes: modelData
    glyph: "󰔛"
    label: "For " + (minutes < 60 ? minutes + " minutes" : minutes === 60 ? "1 hour" : minutes / 60 + " hours")
    // the minute it is set to end on, counted as Idle and Notifications count it
    status: "Until " + DateTime.clockText(new Date((Math.floor(DateTime.currentDate.getTime() / 60000) + minutes + 1) * 60000))
}
