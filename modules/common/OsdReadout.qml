import QtQuick
import "../../services"

// an OSD's text in the room it has: a named output gives up letters of its name before the level or "Muted" after it
Item {
    id: root

    property string label: ""
    property bool level: false
    property font font
    property int renderType: Text.QtRendering
    property real room: 0

    // the wider of the two in both states: a slot that followed mute recentred the glyph and track on every press
    readonly property real levelWidth: Math.max(_value.advanceWidth, _muted.advanceWidth)
    readonly property real labelWidth: Math.ceil(_label.advanceWidth) + 2
    readonly property real wanted: _prefix.length > 0 ? Math.ceil(_name.advanceWidth + levelWidth) + 2
        : Math.max(Math.ceil(levelWidth) + 2, labelWidth)
    readonly property string fitted: {
        if (_prefix.length === 0 || room >= _label.advanceWidth + 2) return label
        const name = _shortName.elidedText
        return name.length > 0 && name !== "…" ? name + _suffix.text : label.slice(_prefix.length)
    }
    readonly property string _prefix: level ? OsdBarState.levelPrefix(label) : ""

    visible: false

    component Measure: TextMetrics { font: root.font; renderType: root.renderType }
    Measure { id: _label; text: root.label }
    Measure { id: _value; text: "100%" }
    Measure { id: _muted; text: "Muted" }
    Measure { id: _name; text: root._prefix }
    Measure { id: _suffix; text: root._prefix.length > 0 ? " · " + root.label.slice(root._prefix.length) : "" }
    Measure {
        id: _shortName
        text: root._prefix.slice(0, -3)
        elide: Text.ElideRight
        elideWidth: Math.max(0, root.room - _suffix.advanceWidth - 2)
    }
}
