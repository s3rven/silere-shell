import QtQuick
import Quickshell
import "../../common"

// the networks or devices a scan finds. A refresh changes rows in place, so the list keeps its scroll, and while the
// pointer or the keyboard is on it nothing moves: rows stay where they are and new ones go below. They sort
// again once it leaves
ShellListView {
    id: root

    // as the service sorts them, and the property that names a row from one scan to the next
    property var source: []
    property string key: ""
    property bool hovered: false
    // keeps the rows as they are, for a password being typed or a list folding away
    property bool frozen: false
    property var rows: []
    // a list under a row stays short; one with a place of its own scrolls there instead
    property real tallest: 240

    height: Math.min(contentHeight, root.tallest)
    visible: root.rows.length > 0
    interactive: contentHeight > height
    reuseItems: true
    model: ScriptModel { values: root.rows; objectProp: root.key }

    function _sync(): void {
        if (root.frozen) return
        const next = root.source
        const same = (a, b) => a && b && a[root.key] === b[root.key]
        let focused = root.Window.window ? root.Window.window.activeFocusItem : null
        while (focused && !(focused.modelData && focused.ListView.view === root)) focused = focused.parent
        const at = focused && !next.some(row => same(row, focused.modelData)) ? focused.index : -1
        const stay = root.hovered || focused
            ? root.rows.map(row => next.find(other => same(row, other))).filter(row => row) : []
        root.rows = stay.concat(next.filter(row => stay.indexOf(row) < 0))
        if (at < 0 || root.rows.length === 0) return
        // the row under the keyboard has gone: the nearest one takes over
        root.currentIndex = Math.min(at, root.rows.length - 1)
        root.positionViewAtIndex(root.currentIndex, ListView.Contain)
        root.forceLayout()
        if (root.currentItem) root.currentItem.focusRow()
    }
    onSourceChanged: root._sync()
    onHoveredChanged: root._sync()
    onActiveFocusChanged: root._sync()
    onFrozenChanged: root._sync()
    Component.onCompleted: root._sync()
}
