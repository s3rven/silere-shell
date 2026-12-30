import QtQuick
import "../../../config"
import "../../common"

Item {
    id: root

    property string text: ""
    property color textColor: Theme.menuTextDetail
    readonly property bool suppressDividerAbove: true
    // the first thing in a large card, over the rows it is about: no row above gives it its room
    property bool leads: false
    property bool wells: parent?.wells === true
    // under a row that starts with an icon: on the line of that row's words
    property bool underIcon: root.wells
    readonly property int _side: root.wells ? Metrics.wellTrail : Metrics.amplePad
    readonly property int _leftPad: !root.underIcon ? root._side : root.wells ? Metrics.wellTextX : root._side + Metrics.glyphSlotWidth + 10
    readonly property int _rightPad: root._side
    readonly property int _topPad: root.leads ? 16 : 0
    readonly property int _bottomPad: root.leads ? 4 : 14
    readonly property int _fontPx: Settings.fontAmpleDetail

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
