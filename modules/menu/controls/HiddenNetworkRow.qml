pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

// joins a Wi-Fi network that sends no name, by the name typed here. The list takes it from there
WellRows {
    id: root

    property bool naming: false
    signal named(string name)
    onNamingChanged: if (naming) Qt.callLater(() => _name.forceActiveFocus())

    visible: Network.hiddenNearby || root.naming

    InlineOptionRow {
        id: _row
        glyph: "󰈉"
        label: "Hidden network"
        status: root.naming ? "" : "Join by name"
        highlighted: root.naming
        onTriggered: root.naming = !root.naming
    }
    Item {
        width: parent.width
        height: root.naming ? _field.height + 4 : 0
        clip: true
        Disclosure on height {}

        Rectangle {
            id: _field
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
            width: Math.max(0, parent.width - 2 * Metrics.wellPad)
            height: Metrics.rowHeightFor(40)
            radius: Theme.radiusField
            antialiasing: true
            color: Theme.menuControl
            OutlineBorder {
                radius: _field.radius
                outlineColor: _name.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha) : Theme.menuControlLine
                ColorFade on outlineColor {}
            }
            ShellTextInput {
                id: _name
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                enabled: root.naming
                font.pixelSize: Settings.fontAmpleControl
                onEnabledChanged: clear()
                maximumLength: 32
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                placeholder: "Network name"
                Accessible.name: "Hidden network's name"
                revealTarget: _field
                onAccepted: if (text.trim().length > 0) root.named(text.trim())
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
                Keys.onEscapePressed: event => {
                    _row.forceActiveFocus(Qt.BacktabFocusReason)
                    root.naming = false
                    event.accepted = true
                }
            }
        }
    }
}
