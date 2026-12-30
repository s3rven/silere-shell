pragma Singleton

import QtQuick

// where the arrow keys go, by where the controls stand on screen: Up and Down to the next row of the column the keys are
// in, Left and Right along a row. Tab still goes through every control in the order it was built
QtObject {
    id: root

    // one run of Up and Down: the controls it left, so turning round goes back the way it came, and the x it keeps to
    property Item _at: null
    property var _trail: []
    property bool _down: false
    property real _x: 0

    function step(from: Item, key: int): bool {
        const upright = key === Qt.Key_Up || key === Qt.Key_Down, down = key === Qt.Key_Down
        let next = null
        if (!from.activeFocusOnTab) {
            // the keys on a card, or on a group whose control went away, are on no row yet: the first one, or the last
            if (upright) next = from.nextItemInFocusChain(down)
        } else {
            if (!upright || root._at !== from) root._trail = []
            const back = root._trail.length > 0 && down !== root._down ? root._trail.pop() : null
            if (back?.activeFocusOnTab) next = back
            else {
                if (back || root._trail.length === 0) {
                    root._trail = []
                    root._down = down
                    root._x = from.mapToItem(null, Math.min(24, from.width / 2), 0).x
                }
                next = root.next(from, key, root._x)
                if (next && upright) root._trail.push(from)
            }
        }
        if (!next || next === from) return false
        root._at = next
        next.forceActiveFocus(Qt.TabFocusReason)
        return true
    }

    // a list keeps the rows it has no use for just now where they last stood, unseen
    function _spare(row: Item): bool {
        const list = row.parent?.parent
        return typeof list?.itemAtIndex === "function" && row.index !== undefined && list.itemAtIndex(row.index) !== row
    }

    // the control an arrow leads to from this one; null at the end of its row or column
    function next(from: Item, key: int, x: real): Item {
        const upright = key === Qt.Key_Up || key === Qt.Key_Down, forward = key === Qt.Key_Down || key === Qt.Key_Right
        const box = item => item.mapToItem(null, 0, 0, item.width, item.height)
        const abreast = (a, b) => Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 4
        const least = (list, cost) => list.reduce((best, c) => best && cost(best) <= cost(c) ? best : c, null)
        const here = box(from), above = [], ahead = []
        for (let p = from.parent; p; p = p.parent) above.push(p)
        const scrolls = above.filter(p => p.flicking !== undefined).map(p => above.indexOf(p))
        for (let it = from.nextItemInFocusChain(true), n = 0; it && it !== from && n < 500; it = it.nextItemInFocusChain(true), n++) {
            const at = box(it), by = upright ? at.top - here.top : at.left - here.left
            if (abreast(here, at) === upright || (forward ? by <= 1 : by >= -1)) continue
            // the box of this one beside mine, where the two part: what it scrolls in, or else all that holds it there
            let side = it, frame = null, held = false, spare = root._spare(it)
            while (above.indexOf(side.parent) < 0) {
                side = side.parent
                // what stands on a tall bar is the way to its column: the bar itself keeps Up and Down
                held = held || side.activeFocusOnTab && side.ownArrows !== true
                spare = spare || root._spare(side)
                if (side.flicking !== undefined) frame = side
            }
            const out = above.indexOf(side.parent), mine = scrolls.filter(i => i < out)
            if (!spare) ahead.push({ item: it, left: at.left, right: at.right, top: at.top, bottom: at.bottom, held: held, out: out,
                leaves: mine.length, sibling: side === it && (out === 0 || above[out - 1].activeFocusOnTab),
                side: frame ?? side, mine: above[mine.pop() ?? out - 1] ?? from })
        }
        if (!upright) {
            // never onto a slider, which the same key pressed again would move, unless it stands upright; nor out of what
            // scrolls: the menu's rail and Settings' page list have a Left and Right of their own
            const row = ahead.filter(c => (c.item.Accessible.role !== Accessible.Slider || c.item.ownArrows === true)
                && !(c.out > scrolls[scrolls.length - 1]))
            const near = least(row, c => forward ? c.left : -c.left)
            return least(row.filter(c => Math.abs(c.left - near.left) < 4),
                c => Math.abs(c.top + c.bottom - here.top - here.bottom))?.item ?? null
        }
        // one column: those boxes stand over each other, or are tiles of one grid. A control inside another is Left and
        // Right's, and one with an Up and Down of its own is Tab's
        const column = ahead.filter(c => {
            const a = box(c.mine), b = box(c.side)
            return !c.held && c.item.ownArrows !== true
                && (c.sibling || Math.min(a.right, b.right) - Math.max(a.left, b.left) > 1)
        })
        // what scrolls together first: the row above the first one in view, not the header over it
        const inner = least(column, c => c.leaves), rows = column.filter(c => c.leaves === inner.leaves)
        const near = least(rows, c => forward ? c.top : -c.bottom)
        return least(rows.filter(c => abreast(c, near)), c => Math.max(c.left - x, x - c.right, 0))?.item ?? null
    }
}
