pragma ComponentBehavior: Bound

import QtQuick
import "../../../services"

// a row for each power mode, least to most power, as Home, Quick Actions and the battery's dropdown list them
Repeater {
    model: PowerProfiles.choices

    InlineOptionRow {
        required property var modelData
        glyph: modelData.glyph
        label: modelData.label
        accessiblePrefix: "Power Mode"
        selected: PowerProfiles.profile === modelData.name
        status: selected && !PowerProfiles.changing && PowerProfiles.degraded ? "Throttled" : ""
        warning: status.length > 0
        interactive: !PowerProfiles.changing
        onTriggered: PowerProfiles.setProfile(modelData.name)
    }
}
