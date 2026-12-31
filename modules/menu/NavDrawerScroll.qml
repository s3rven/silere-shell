import QtQuick
import "../../config"
import "../common"
import "controls"

// the body both rail drawers share: a titled list that glides to a row unless the pointer is holding it
Item {
    id: root

    required property string title
    property string closeLabel: ""
    readonly property bool _closable: root.closeLabel.length > 0
    property real contentHeight: 0
    // the title shares the page header's line: MenuWindow's 12px page inset, then a 32px header row; Settings' own
    // surface sets a taller head for its search field
    property int headTop: 12
    property int headHeight: Metrics.rowHeightFor(32)
    readonly property int listTop: _title.y + _title.height + (root.headTop > 12 ? 12 : 8)
    default property alias content: _content.data
    signal viewportResized()
    signal closeRequested()

    // a range taller than the viewport keeps its top in view
    function reveal(top: real, bottom: real): void {
        const viewH = _scroll.height
        if (root.contentHeight <= viewH + 1) {
            _scroll.contentY = 0
            return
        }
        const margin = 7
        let target = _scroll.contentY
        if (bottom - top > viewH - margin * 2) target = top - margin
        else if (top - margin < target) target = top - margin
        else if (bottom + margin > target + viewH) target = bottom + margin - viewH
        _scroll.contentY = Math.max(0, Math.min(root.contentHeight - viewH, target))
    }

    ShellFlickable {
        id: _scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: _content.height
        interactive: contentHeight > height + 1

        onHeightChanged: root.viewportResized()

        MotionBehavior on contentY {
            gate: !_scroll.moving && !_thumb.dragging
            NumberAnimation {
                duration: Motion.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.standard
            }
        }

        Item {
            id: _content
            width: root.width
            height: root.contentHeight

            Item {
                id: _title
                visible: root.title.length > 0
                // over the rows' icons: the rows stand 6 in, their icons 9 further
                x: 15
                y: root.headTop
                width: Math.max(1, parent.width - x - 8)
                height: root.headHeight

                ShellText {
                    anchors.left: parent.left
                    anchors.right: root._closable ? _closeButton.left : parent.right
                    anchors.rightMargin: root._closable ? 8 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.title
                    color: Theme.withAlpha(Theme.text, 0.88)
                    font.pixelSize: Settings.fontSize
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                IconButton {
                    id: _closeButton
                    visible: root._closable
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰅖"
                    accessibleName: root.closeLabel
                    onTriggered: root.closeRequested()
                }
            }
        }
    }

    ListEdgeLines {
        anchors.fill: _scroll
        z: 2
        list: _scroll
        maxOpacity: 0.72
    }

    // the bottom line above lands on the panel's own edge, so a rail one row too tall looked complete
    MenuScrollThumb {
        id: _thumb
        z: 3
        list: _scroll
        rightInset: 2
    }
}
