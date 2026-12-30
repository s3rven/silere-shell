import QtQuick

Item {
    id: root

    property string glyph:         ""
    property string searchKey:     ""
    // SettingsCard writes these four; a row must never set them itself
    property real   topRadius:     0
    property real   bottomRadius:  0
    property real   cardInset:     1

    // the large row: a 14 px name over a 12 px sentence, more room, the control on one line at the right. A card
    // hands it down to its rows
    property bool ample: parent?.ample === true
    // its icon stands in a square that fills while the row is on; handed down the same way
    property bool wells: parent?.wells === true

    property bool rowHovered:     false
    property bool rowPressed:     false
    property bool rowInteractive: true

    width:          parent ? parent.width : 0
    implicitHeight: height

    RowHoverBg {
        anchors.fill: parent
        topRadius:    root.topRadius
        bottomRadius: root.bottomRadius
        cardInset:    root.cardInset
        active:       root.rowHovered && root.rowInteractive
        pressed:      root.rowPressed && root.rowInteractive
    }
}
