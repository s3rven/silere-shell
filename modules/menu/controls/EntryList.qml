pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../common"

Item {
    id: root

    property var model: []
    property string textRole: ""
    property string trailingRole: ""
    // rows flagged by this role take the brighter trailing colour and the suffix
    property string emphasisRole: ""
    property string trailingSuffix: ""
    property int maxHeight: 256
    // a sentence (a release note) wraps to its end; a commit subject stays one line
    property bool wrap: false
    readonly property bool wells: parent?.wells === true

    readonly property int _entryH: Metrics.rowHeightFor(28)

    width: parent ? parent.width : 0
    // a capped list ends on a whole row; one of wrapped notes has rows of every height and ends where it does
    height: Math.min(Metrics.snap4Up(_list.contentHeight), root.wrap ? root.maxHeight
        : Math.max(1, Math.floor(root.maxHeight / root._entryH)) * root._entryH)

    ShellListView {
        id: _list
        anchors.fill: parent
        interactive: contentHeight > height
        reuseItems: true
        model: root.model

        delegate: Item {
            id: _entry
            required property var modelData
            readonly property bool emphasised: root.emphasisRole.length > 0
                && _entry.modelData[root.emphasisRole] === true

            width: _list.width
            height: root.wrap ? Math.max(root._entryH, Math.ceil(_text.implicitHeight) + 10) : root._entryH

            ShellText {
                id: _text
                anchors.left: parent.left
                anchors.leftMargin: root.wells ? Metrics.wellTextX : Metrics.amplePad + Metrics.glyphSlotWidth + 10
                anchors.right: _trailing.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: String(_entry.modelData[root.textRole] ?? "")
                wrapMode: root.wrap ? Text.Wrap : Text.NoWrap
                elide: root.wrap ? Text.ElideNone : Text.ElideRight
                color: Theme.withAlpha(Theme.text, 0.80)
                font.pixelSize: Settings.fontSize + 1
            }

            ShellText {
                id: _trailing
                anchors.right: parent.right
                anchors.rightMargin: root.wells ? Metrics.wellTrail : Metrics.amplePad
                // beside a wrapped note's first line, not the middle of the block
                anchors.verticalCenter: root.wrap ? undefined : parent.verticalCenter
                anchors.baseline: root.wrap ? _text.baseline : undefined
                width: Math.min(implicitWidth, Math.max(0, (_entry.width - 62) * 0.45))
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
                text: String(_entry.modelData[root.trailingRole] ?? "")
                    + (_entry.emphasised ? "  " + root.trailingSuffix : "")
                color: _entry.emphasised ? Theme.menuTextDetail : Theme.menuTextQuiet
                font.pixelSize: Settings.fontSize
            }
        }
    }

    ListEdgeLines {
        anchors.fill: parent
        list: _list
    }
}
