import QtQuick

// a settings page: its groups one under another, each a name and its rows with nothing drawn round them. A group reads
// `ample` off its parent, and so does a row that is a choice by itself, which then stands as tall as the others; a
// plain item put round either has to hand it on (`readonly property bool ample: parent?.ample === true`)
Item {
    id: root

    default property alias cards: _column.data
    readonly property int gap: 20

    width: parent ? parent.width : 0
    implicitHeight: _column.implicitHeight
    height: implicitHeight

    // a column places its children at the next frame, and the page is measured before that
    Component.onCompleted: _column.forceLayout()

    Column {
        id: _column
        readonly property bool ample: true
        width: root.width
        spacing: root.gap
    }
}
