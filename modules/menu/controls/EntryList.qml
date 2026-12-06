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
    property int maxHeight: 240
    // a sentence (a release note) wraps to its end; a commit subject stays one line
    property bool wrap: false

    // entries scroll inside a capped list with no dividers, so they track the text rather than the row grid every other settings row snaps to
    readonly property int _entryH: Math.max(22, Settings.capHeight + 8)

    width: parent ? parent.width : 0
    height: Math.min(Metrics.snap4Up(_list.contentHeight), root.maxHeight)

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
            height: root.wrap ? Math.max(root._entryH, Math.ceil(_text.implicitHeight) + 8) : root._entryH

            ShellText {
                id: _text
                anchors.left: parent.left
                anchors.leftMargin: 14 + Metrics.glyphSlotWidth + 10
                anchors.right: _trailing.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: String(_entry.modelData[root.textRole] ?? "")
                wrapMode: root.wrap ? Text.Wrap : Text.NoWrap
                elide: root.wrap ? Text.ElideNone : Text.ElideRight
                color: Theme.withAlpha(Theme.text, 0.80)
                font.pixelSize: Settings.fontLabel
            }

            ShellText {
                id: _trailing
                anchors.right: parent.right
                anchors.rightMargin: 12
                // beside a wrapped note's first line, not the middle of the block
                anchors.verticalCenter: root.wrap ? undefined : parent.verticalCenter
                anchors.baseline: root.wrap ? _text.baseline : undefined
                width: Math.min(implicitWidth, Math.max(0, (_entry.width - 62) * 0.45))
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
                text: String(_entry.modelData[root.trailingRole] ?? "")
                    + (_entry.emphasised ? "  " + root.trailingSuffix : "")
                color: _entry.emphasised ? Theme.menuTextDetail : Theme.menuTextQuiet
                font.pixelSize: Settings.fontCaption
            }
        }
    }

    ListEdgeLines {
        anchors.fill: parent
        list: _list
    }
}
