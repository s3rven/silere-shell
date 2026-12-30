import QtQuick
import "../../../config"
import "../../common"

Item {
    id: root

    property string text: ""
    // where CardColumns places it
    property int column: 0
    property color textColor: Theme.menuTextDetail
    readonly property bool suppressDividerAbove: true
    // under a row with no icon; the default follows the text of a row that has one
    property bool flush: false
    // the first thing in a large card, over the rows it is about: no row above gives it its room
    property bool leads: false
    property bool ample: parent?.ample === true
    property bool wells: parent?.wells === true
    readonly property int _side: root.wells ? Metrics.wellTrail : root.ample ? Metrics.amplePad : 14
    readonly property int _leftPad: root.wells ? Metrics.wellTextX : root.flush || root.ample ? root._side : 14 + Metrics.glyphSlotWidth + 10
    readonly property int _rightPad: root._side
    readonly property int _topPad: root.ample ? (root.leads ? 16 : 0) : 4
    readonly property int _bottomPad: root.ample ? (root.leads ? 4 : 14) : 8
    readonly property int _fontPx: root.ample ? Settings.fontAmpleDetail : Settings.fontCaption

    width: parent ? parent.width : 0
    // snapped to 4 so rows below stay on the divider grid
    implicitHeight: 4 * Math.ceil((_text.implicitHeight + _topPad + _bottomPad) / 4)
    clip: true

    ShellText {
        id: _text
        x: root._leftPad
        y: root._topPad
        width: Math.max(0, parent.width - root._leftPad - root._rightPad)
        text:        root.text
        color:       root.textColor
        ColorFade on color {}
        font.pixelSize: root._fontPx
        wrapMode:    Text.WrapAtWordBoundaryOrAnywhere
    }
}
