pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../common"

Rectangle {
    id: root

    default property alias rows: col.data
    // where row dividers start; a card whose rows all lead with a glyph starts them at the text
    property real dividerIndent: 14
    // the one card of a popup: the rows lie on the popup's own surface and take its corners, without a box in a box
    property bool flat: false
    // the group's name, on a strip of the card's own; without one the rows take the whole card
    property string title: ""
    // what the group amounts to, at the strip's right end
    property string summary: ""
    property color summaryColor: Theme.menuTextDetail
    readonly property bool titled: root.title.length > 0
    readonly property int titleHeight: root.titled ? Metrics.rowHeightFor(32) : 0
    // a column of cards reads this to place them: 0 left, 1 right, -1 across both
    property int column: 0

    width:  parent ? parent.width : 0
    implicitHeight: root.titleHeight + col.implicitHeight
    height: implicitHeight
    radius: root.flat ? Theme.surfaceRadius : Theme.radiusCard
    antialiasing: true
    clip: true
    color: root.flat ? "transparent" : Theme.menuCard

    OutlineBorder {
        visible: !root.flat
        radius: root.radius
        outlineColor: Theme.menuCardBorder
    }

    Item {
        id: _titleStrip
        visible: root.titled
        width: parent.width
        height: root.titleHeight

        Rectangle {
            id: _tick
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 10
            color: Theme.withAlpha(Theme.accent, 0.80)
        }
        ShellText {
            anchors.left: _tick.right
            anchors.leftMargin: 8
            anchors.right: root.summary.length > 0 ? _summary.left : parent.right
            anchors.rightMargin: root.summary.length > 0 ? 10 : 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            elide: Text.ElideRight
            color: Theme.withAlpha(Theme.mix(Theme.menuTextMuted, Theme.text, 0.35), 0.92)
            font.pixelSize: Settings.fontCaption
            font.letterSpacing: 0.65
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
        }
        ShellText {
            id: _summary
            visible: root.summary.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width * 0.55)
            text: root.summary
            elide: Text.ElideRight
            color: root.summaryColor
            font.pixelSize: Settings.fontCaption
        }
        Rectangle {
            x: 1
            anchors.bottom: parent.bottom
            width: parent.width - 2
            height: 1
            color: Theme.menuCardBorder
        }
    }

    Column {
        id: col
        y: root.titleHeight
        width: parent.width
    }

    RowDividers { id: _dividers; column: col; indent: root.dividerIndent }

    function _edgeEl(container, first): var {
        const ch = container.children
        const end  = first ? ch.length : -1
        const step = first ? 1 : -1
        for (let i = first ? 0 : ch.length - 1; i !== end; i += step) {
            const c = ch[i]
            if (!_dividers.present(c)) continue
            if (c.isRadiusGroup === true && c.radiusColumn) {
                const inner = root._edgeEl(c.radiusColumn, first)
                if (inner) return inner
                continue
            }
            return c
        }
        return null
    }

    // bindings, not a height handler: these identities change only when a row appears or disappears
    readonly property var _firstEdge: root._edgeEl(col, true)
    readonly property var _lastEdge: root._edgeEl(col, false)
    function _applyRows(container, first, last) {
        const ch = container.children
        for (let i = 0; i < ch.length; i++) {
            const c = ch[i]
            if (!c) continue
            if (c.isRadiusGroup === true && c.radiusColumn) {
                root._applyRows(c.radiusColumn, first, last)
                continue
            }
            if (c.topRadius === undefined || c.bottomRadius === undefined) continue

            const top = c === first && !root.titled ? root.radius : 0
            const bottom = c === last ? root.radius : 0
            if (c.topRadius !== top) c.topRadius = top
            if (c.bottomRadius !== bottom) c.bottomRadius = bottom
        }
    }

    function _applyRadii() {
        root._applyRows(col, root._firstEdge, root._lastEdge)
    }

    // zero-interval timer, not Qt.callLater: it dies with the card, where a callLater deferred past a section swap fires in a dead context and warns
    Timer { id: _radiiDefer; interval: 0; onTriggered: root._applyRadii() }
    on_FirstEdgeChanged:     _radiiDefer.restart()
    on_LastEdgeChanged:      _radiiDefer.restart()
    // the Roundness slider reshapes the card under rows that stay put: their hover fills kept the old corners until the page was rebuilt
    onRadiusChanged:         _radiiDefer.restart()
    // a Column keeps counting hidden children, so a card in an unshown section flips visible without changing implicitHeight
    onVisibleChanged:        _radiiDefer.restart()
    Component.onCompleted:   root._applyRadii()
}
