pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

// the city the weather is for, in place of the time zone's own. What is typed leaves the computer only on Enter
Column {
    id: root

    readonly property string _saved: Weather.chosen?.label ?? ""
    property string _draft: root._saved
    // clearing an edited field breaks a binding, so the saved name is written back by hand
    on_SavedChanged: root._revert()

    width: parent ? parent.width : 0

    function _revert(): void {
        root._draft = root._saved
        Weather.forgetSearch()
    }
    function _submit(): void {
        if (root._draft.trim().length > 0) Weather.search(root._draft)
        else if (root._saved.length > 0) ShellSettings.weatherPlace = ""
        else root._revert()
    }
    on_DraftChanged: if (root._draft === root._saved) Qt.callLater(_input._showStart)
    onVisibleChanged: if (!visible) root._revert()
    Component.onDestruction: Weather.forgetSearch()

    Item {
        id: _row
        // what a settings search lands on and lights
        property string searchKey: "weatherPlace"
        property real topRadius: 0
        property real bottomRadius: 0
        property real cardInset: 1
        width: parent.width
        height: Metrics.snap4Up(Metrics.rowHeightFor(44))

        RowGlyph {
            id: _glyph
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍎"
            color: Theme.withAlpha(Theme.subtext, 0.82)
        }
        ShellText {
            id: _label
            anchors { left: _glyph.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
            text: "Place"
            color: Theme.withAlpha(Theme.text, 0.88)
            font.pixelSize: Settings.fontSize
        }
        Rectangle {
            id: _field
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            width: Math.max(0, Math.min(Metrics.snap4(190 * Settings.fontSize / 12), parent.width - _label.x - _label.width - 24))
            height: Metrics.rowHeightFor(30)
            radius: Theme.radiusField
            antialiasing: true
            color: Theme.menuControl
            transform: PixelSnap { item: _field; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
            OutlineBorder {
                radius: _field.radius
                outlineColor: _input.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha) : Theme.menuControlLine
                ColorFade on outlineColor {}
            }
            ShellTextInput {
                id: _input
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                text: root._draft
                onTextEdited: root._draft = text
                onAccepted: root._submit()
                // selected from its end, so a name longer than the field shows how it starts
                function _showStart(): void { if (activeFocus) select(text.length, 0); else cursorPosition = 0 }
                onActiveFocusChanged: _showStart()
                Component.onCompleted: _showStart()
                Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
                Keys.onEscapePressed: event => { root._revert(); _input.focus = false; event.accepted = true }
                maximumLength: 80
                Accessible.name: "Weather place"
                Accessible.description: _hint.text
                revealTarget: _row
                placeholder: Weather.place.length > 0 ? Weather.place : "Time zone's city"
            }
        }
    }
    Repeater {
        model: Weather.found.length
        InlineOptionRow {
            required property int index
            readonly property var place: Weather.found[index] ?? null
            glyph: "󰍎"
            label: place?.label ?? ""
            accessiblePrefix: "Place"
            onTriggered: {
                ShellSettings.weatherPlace = place.value
                _input.forceActiveFocus(Qt.TabFocusReason)
            }
        }
    }
    HintText {
        id: _hint
        text: Weather.searching ? "Searching…"
            : Weather.searchNote.length > 0 ? Weather.searchNote
            : Weather.found.length > 0 ? "Pick the one you mean."
            : "Type a city and press Enter; Open-Meteo looks it up. Empty follows your time zone."
        textColor: Weather.searchNote.length > 0 ? Theme.menuTextWarning : Theme.menuTextDetail
    }
}
