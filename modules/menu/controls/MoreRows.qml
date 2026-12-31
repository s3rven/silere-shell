pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"

// a list to look things up in, behind one row that says what it is: a setting never goes in here, however rarely it is
// changed. It ends its section
Item {
    id: root

    property string title: "More options"
    property string description: ""
    property alias searchKey: _head.searchKey
    property alias glyph: _head.glyph
    default property alias rows: _fold.rows
    property bool open: false
    property bool ample: parent?.ample === true

    // one row to the card's dividers; its corners go to the first and last row in here
    readonly property bool isRadiusGroup: true
    readonly property Item radiusColumn: _column
    readonly property bool layoutPresent: root.visible

    // for rows that are costly to build: wanted while open, and until the fold has closed over them
    readonly property bool rowsWanted: root.open || _fold.layoutPresent

    function _toggle(): void {
        root.open = !root.open
        // often the last row of its page, which then opened out of sight
        if (root.open) MenuState.settingsRevealRequested(_head)
    }

    width: parent ? parent.width : 0
    implicitHeight: _column.implicitHeight
    height: implicitHeight

    Column {
        id: _column
        readonly property bool ample: root.ample
        width: parent.width

        ControlRow {
            id: _head
            title: root.title
            status: root.description
            expandable: true
            expanded: root.open
            onActivated: root._toggle()
            onExpandToggled: root._toggle()
        }
        CollapsibleSection {
            id: _fold
            expanded: root.open
        }
    }

    RowDividers {
        column: _column
        indent: Metrics.amplePad
        trailing: indent
    }
}
