import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property string glyph: ""
    property string label: ""
    // one sentence under the name of a large row
    property string description: ""
    property string searchKey: ""
    property bool ample: parent?.ample === true
    readonly property int _pad: root.ample ? Metrics.amplePad : 14
    readonly property int _padRight: root.ample ? Metrics.amplePad : 12
    readonly property bool _described: root.ample && root.description.length > 0
    readonly property real _descExtra: root._described ? 3 + _desc.implicitHeight : 0
    property real topRadius: 0
    property real bottomRadius: 0
    property real cardInset: 1
    property alias options: _sr.options
    property alias colors: _sr.colors
    property alias activeIndex: _sr.activeIndex
    property alias outlined: _sr.outlined
    property alias ringColor: _sr.ringColor
    property bool tintedReadout: false

    signal picked(int index)

    readonly property real _inlineNeededW: root._pad
        + (root.glyph.length > 0 ? 28 : 0)
        + Math.max(Math.ceil(_label.implicitWidth), root._described ? Math.min(200, Math.ceil(_desc.implicitWidth)) : 0)
        + 8 + Math.min(84, Math.ceil(_readout.implicitWidth))
        + 10 + _sr.implicitWidth + root._padRight
    readonly property bool _stacked: root.width > 0
        && root._inlineNeededW > root.width
    readonly property int _headerH: root.ample
        ? Math.max(Metrics.ampleRowH, Metrics.snap4Up(_label.implicitHeight + root._descExtra + 24))
        : 4 * Math.ceil(Math.max(40,
        _glyph.implicitHeight + 12, _label.implicitHeight + 12,
        _readout.visible ? _readout.implicitHeight + 12 : 0) / 4)
    readonly property int _stackedH: 4 * Math.ceil((root._headerH
        + _sr.implicitHeight) / 4)

    width: parent ? parent.width : 0
    height: _stacked ? root._stackedH : root._headerH
    // same reflow as ChoiceChipRow: glide across the stacking threshold, don't pop
    MotionBehavior on height {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
    }
    opacity: enabled || MenuState.powerShown ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity {NumberAnimation { duration: Motion.medium } }

    readonly property int _shownIdx: _sr.hoveredIndex >= 0 ? _sr.hoveredIndex : _sr.activeIndex
    readonly property string _shownName: _shownIdx >= 0 && _shownIdx < _sr.options.length
        ? (_sr.options[_shownIdx].name ?? "") : ""

    RowGlyph {
        id: _glyph
        anchors.left: parent.left
        anchors.leftMargin: root._pad
        y: Math.round((root._headerH - height - root._descExtra) / 2)
        visible: root.glyph.length > 0
        width: root.glyph.length > 0 ? Metrics.glyphSlotWidth : 0
        text:           root.glyph
    }
    ShellText {
        id: _label
        anchors.left: _glyph.right
        anchors.leftMargin: root.glyph.length > 0 ? 10 : 0
        anchors.verticalCenter: _glyph.verticalCenter
        anchors.right: root._shownName.length > 0 ? _readout.left
            : (root._stacked ? parent.right : _sr.left)
        anchors.rightMargin: 10
        text:           root.label
        elide:          Text.ElideRight
        color:          root.ample ? Theme.text : Theme.withAlpha(Theme.text, 0.85)
        font.pixelSize: root.ample ? Settings.fontAmple : Settings.fontSize
    }
    ShellText {
        id: _desc
        visible: root._described
        anchors.left: _label.left
        anchors.top: _label.bottom
        anchors.topMargin: 3
        anchors.right: root._stacked ? parent.right : _sr.left
        anchors.rightMargin: root._stacked ? root._padRight : Metrics.ampleGap
        text: root.description
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: 3
        elide: Text.ElideRight
        color: Theme.menuTextDetail
        font.pixelSize: Settings.fontAmpleDetail
        lineHeight: 1.15
    }
    ShellText {
        id: _readout
        visible: root._shownName.length > 0
        anchors.right: root._stacked ? parent.right : _sr.left
        anchors.rightMargin: root._stacked ? root._padRight : 10
        anchors.verticalCenter: root.ample && !root._stacked ? _sr.verticalCenter : _glyph.verticalCenter
        width: Math.min(84, implicitWidth)
        horizontalAlignment: Text.AlignRight
        text:           root._shownName
        elide:          Text.ElideRight
        color:          root.tintedReadout && !ShellSettings.highContrast && root._shownIdx >= 0
            ? Theme.inkFor(Theme.mix(Theme.subtext, _sr.colorAt(root._shownIdx), 0.62))
            : Theme.menuTextDetail
        font.pixelSize: root.ample ? Settings.fontAmpleDetail : Settings.fontCaption
        ColorFade on color {}
    }

    SwatchRow {
        id: _sr
        accessiblePrefix: root.label
        anchors.right: parent.right
        anchors.rightMargin: root._padRight
        y: root._stacked
            ? root.height - height - 4
            : Math.round((root.height - height) / 2)
        width: implicitWidth
        height: implicitHeight
        onPicked: (i) => root.picked(i)
    }
}
