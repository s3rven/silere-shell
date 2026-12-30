import QtQuick
import "../../../config"

// a settings page: its cards in two columns, or one under another where there is no room for two. Each card says where
// it goes (column: 0 left, 1 right, -1 across both); a section inside another hands its cards to the outer one
Item {
    id: root

    default property alias cards: _left.data
    readonly property bool wide: root.width >= 560
    readonly property int gap: 12
    readonly property real columnWidth: root.wide ? Metrics.snap4Down((root.width - root.gap) / 2) : root.width
    readonly property Item _cardHost: _left

    width: parent ? parent.width : 0
    implicitHeight: root.wide
        ? _left.y + Math.max(_left.implicitHeight, _right.implicitHeight)
        : _right.y + _right.implicitHeight
    height: implicitHeight

    // inside another one, that one deals
    Component.onCompleted: {
        if (root.parent?.dealsCards === true) return
        root._deal(root)
        // a column places what it was handed at the next frame, and the page is measured before that
        for (const column of [_lead, _left, _right]) column.forceLayout()
    }
    function _deal(section): void {
        for (const card of Array.from(section._cardHost.children)) {
            if (card._cardHost !== undefined) {
                root._deal(card)
                continue
            }
            const column = card.column ?? 0
            card.parent = column < 0 ? _lead : column > 0 ? _right : _left
        }
    }

    function _below(column: Item): real {
        return column.implicitHeight > 0 ? column.y + column.implicitHeight + root.gap : column.y
    }
    Column {
        id: _lead
        width: root.width
        spacing: root.gap
    }
    Column {
        id: _left
        readonly property bool dealsCards: true
        y: root._below(_lead)
        width: root.columnWidth
        spacing: root.gap
    }
    Column {
        id: _right
        x: root.wide ? root.width - width : 0
        y: root.wide ? _left.y : root._below(_left)
        width: root.columnWidth
        spacing: root.gap
    }
}
