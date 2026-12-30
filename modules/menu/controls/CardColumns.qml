import QtQuick

// a settings page: its sections one under another in a single column, each a titled card, with real space between
// them. A card reads `ample` off its parent, which puts its title outside it, and so does a row that is a
// choice by itself, which then stands as tall as the others; a plain item put round either has to hand it on
// (`readonly property bool ample: parent?.ample === true`)
Item {
    id: root

    default property alias cards: _column.data
    readonly property int gap: 28
    // pages still ask; there is one column at every width now
    readonly property bool wide: false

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
