.pragma library

// a multiple of 4 like the chips, or every card under the clear chip lands half an output pixel off at 1.25
var columnSpacing = 8

// one pass serves every card's position and the viewport height. Reading the live
// slots here lets the QML binding follow height changes throughout an animation
function measure(stack, newestFirst) {
    const tops = new Array(stack.count)
    let height = 0
    for (let step = 0; step < stack.count; step++) {
        const index = newestFirst ? stack.count - 1 - step : step
        tops[index] = height
        const slot = stack.itemAt(index)
        if (slot && slot.shouldLoad) height += slot.height
    }
    return { tops: tops, height: height }
}

// where the stack goes beside an open card (its box on the screen), judged by the column as it stands with nothing
// open: x, width, start (from the edge the stack reads from) and room. It keeps its place and ends before a card that
// leaves it room there, and starts past one that does not. With no room on either side it is tight: only critical
// cards show, on the side with more room
var cardReach = 12
var cardGap = 8
var leastRoom = 120
function besideCard(card, column, screenHeight, atBottom) {
    if (!card || card.width <= 0 || card.x >= column.x + column.width + cardReach
            || card.x + card.width <= column.x - cardReach)
        return { shift: 0, room: column.room, tight: false }
    const near = (atBottom ? screenHeight - card.y - card.height : card.y) - column.start
    const before = Math.min(column.room, near - cardGap)
    if (before >= leastRoom) return { shift: 0, room: before, tight: false }
    // on the 4 px grid, as every offset down to a card
    const shift = 4 * Math.ceil(Math.max(0, near + card.height + cardGap) / 4)
    const after = column.room - shift
    if (after >= leastRoom) return { shift: shift, room: after, tight: false }
    return { shift: before > after ? 0 : Math.max(0, column.room - leastRoom), room: leastRoom, tight: true }
}

// the most of the stack that fits in the room without cutting a card; one taller than all of it is cut
var slotGap = 12
function wholeCards(layout, room, fromEnd) {
    if (layout.height <= room) return layout.height
    let best = 0
    for (const top of layout.tops) {
        const height = fromEnd ? layout.height - top : top < layout.height ? top - slotGap : 0
        if (height <= room) best = Math.max(best, height)
    }
    return best > 0 ? best : room
}

// a leaving card keeps its slot until its exit ends: unloading it then destroys the card before it can ask
// to be dismissed, so the notification stayed in the stack and came back once the stack shrank.
// A card with a reply open keeps it too: a newer notification would otherwise destroy the draft
function slotLoads(index, count, maxVisible, showAll, critical, leaving, replying) {
    return leaving || replying || showAll || maxVisible <= 0 || index < 0 || index >= count - maxVisible || critical
}

// a removed slot keeps the state captured before its index became -1. The caller must not read
// the loader this decision controls, or folding and destroying its card re-enters the binding.
// With no room beside an open card (besideCard's tight) the rest wait, unloaded, and count down once they show
function slotInLimit(index, count, maxVisible, showAll, critical, leaving, replying, keepRemoved, tight) {
    if (index < 0) return keepRemoved
    if (tight) return critical || leaving || replying
    return slotLoads(index, count, maxVisible, showAll, critical, leaving, replying)
}
