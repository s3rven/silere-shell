pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"

// the rows of a section that few people change, behind one row that says what they are. It ends its section, and a
// search that lands on one of its rows opens it
Item {
    id: root

    property string title: "More options"
    property string description: ""
    default property alias rows: _fold.rows
    property bool open: false
    property bool ample: parent?.ample === true

    // one row to the card's dividers; its corners go to the first and last row in here
    readonly property bool isRadiusGroup: true
    readonly property Item radiusColumn: _column
    readonly property bool layoutPresent: root.visible

    // for rows that are costly to build: wanted while open, and until the fold has closed over them
    readonly property bool rowsWanted: root.open || _fold.layoutPresent

    function unfoldForSearch(): bool {
        if (root.open) return false
        root.open = true
        return true
    }

    width: parent ? parent.width : 0
    implicitHeight: _column.implicitHeight
    height: implicitHeight

    Column {
        id: _column
        readonly property bool ample: root.ample
        width: parent.width

        ControlRow {
            title: root.title
            status: root.description
            expandable: true
            expanded: root.open
            onActivated: root.open = !root.open
            onExpandToggled: root.open = !root.open
        }
        CollapsibleSection {
            id: _fold
            expanded: root.open
        }
    }

    RowDividers {
        column: _column
        indent: root.ample ? Metrics.amplePad : 14
        trailing: indent
    }
}
