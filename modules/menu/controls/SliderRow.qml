import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

MenuRow {
    id: root

    property string label:        ""
    property string displayValue: {
        const range = max - min
        if (range <= 0) return "0%"
        const ratio = Math.max(0, Math.min(1, (value - min) / range))
        return Math.round(ratio * 100) + "%"
    }
    property string key:          ""
    readonly property var _schema: root.key.length > 0 ? ShellSettings.schemaFor(root.key) : null
    property real   value:        root.key.length > 0 ? Number(ShellSettings[root.key]) : 0.5
    property real   min:          root._schema ? Number(root._schema.min) : 0.0
    property real   max:          root._schema ? Number(root._schema.max) : 1.0
    property real   step:         root._schema && root._schema.t === "int" ? 1 : 0.05
    property bool   commitOnRelease: false
    property string interactionKey: ""
    // a level people reach for, such as a display's brightness, keeps the whole width for its track
    property bool   fullWidth: false
    readonly property real shownValue: _track.shownValue
    property color  glyphColor:   Theme.withAlpha(Theme.subtext, 0.85)

    rowHovered:     _rowHover.hovered
    rowPressed:     _track.dragging
    rowInteractive: root.enabled

    signal changed(real value)

    Connections {
        target: root
        function onChanged(value) {
            if (root.key.length > 0) ShellSettings.setValue(root.key, value)
        }
    }

    // on the label's own line, so a slider keeps the rhythm of the rows around it; a label that needs the room
    // sends the track below, as a row of choices does
    readonly property real _labelNeed: _label.x + Math.ceil(_labelWidth.advanceWidth) + 2
    readonly property real _inlineRoom: root.width - 14 - root._labelNeed - 16 - 10 - _valueText.width - 12
    readonly property bool _stacked: root.fullWidth || (root.width > 0 && root._inlineRoom < 120)
    readonly property int _inlineTrackW: Metrics.snap4Down(Math.min(168, Math.max(120, root._inlineRoom)))

    // 4px multiple so row.y inside SettingsCard lands on whole physical px and every divider renders one thickness
    height: root._stacked
        ? Metrics.snap4Up(Math.max(Metrics.rowHeightFor(56), 8 + _head.height + 4 + _track.height + 4))
        : Math.max(Metrics.rowHeightFor(44), Metrics.snap4Up(_head.height + 12))
    opacity: root.enabled || MenuState.powerShown ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity {
        NumberAnimation { duration: Motion.medium }
    }

    HoverHandler { id: _rowHover; enabled: root.enabled }

    Item {
        id: _head
        x: 14
        y: root._stacked ? 8 : Math.round((root.height - height) / 2)
        width: Math.max(1, (root._stacked ? _valueText.x - 10 : _track.x - 16) - x)
        height: Math.max(20, _glyph.implicitHeight, _label.implicitHeight, _valueText.implicitHeight)
        clip: true

        RowGlyph {
            id: _glyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.glyph.length > 0
            width: root.glyph.length > 0 ? Metrics.glyphSlotWidth : 0
            text:           root.glyph
            color:          root.glyphColor
        }
        ShellText {
            id: _label
            anchors.left:           _glyph.right
            anchors.leftMargin:     root.glyph.length > 0 ? 10 : 0
            anchors.right:          parent.right
            anchors.verticalCenter: parent.verticalCenter
            text:           root.label
            wrapMode:       Text.WrapAtWordBoundaryOrAnywhere
            color:          Theme.withAlpha(Theme.text, 0.85)
            font.pixelSize: Settings.fontSize
        }
    }

    TextMetrics {
        id: _labelWidth
        font.family: Settings.font
        font.pixelSize: Settings.fontSize
        text: root.label
    }
    TextMetrics {
        id: _vm
        font.family: Settings.font
        font.pixelSize: Settings.fontLabel
        font.weight: Font.DemiBold
        text: "100%"
    }
    ShellText {
        id: _valueText
        anchors.right:          parent.right
        anchors.rightMargin:    12
        anchors.verticalCenter: _head.verticalCenter
        width: Math.max(Math.ceil(_vm.advanceWidth), Math.ceil(implicitWidth))
        horizontalAlignment: Text.AlignRight
        text:           root.displayValue
        color:          _track.dragging ? Theme.accentInk : Theme.withAlpha(Theme.text, 0.58)
        ColorFade on color {}
        font.pixelSize: Settings.fontLabel
        font.weight:    Font.DemiBold
    }

    SliderTrack {
        id: _track
        // below its label the track spans the glyph column too, so both ends sit the same distance from the card edge
        x: root._stacked ? _head.x : _valueText.x - 10 - width
        y: root._stacked ? root.height - 4 - height : Math.round((root.height - height) / 2)
        width: root._stacked ? Math.max(1, root.width - 26) : root._inlineTrackW
        height: 20
        hitPad: 8

        interactive: root.enabled
        accessibleName: root.label
        accessibleValueText: root.displayValue
        value: root.value
        min:   root.min
        max:   root.max
        step:  root.step
        commitOnRelease: root.commitOnRelease
        interactionKey: root.interactionKey
        wheelKey: "slider:" + root.label
        wheelNeedsRest: true
        onChanged: value => root.changed(value)
    }
}
