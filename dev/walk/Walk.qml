pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../config"
import "../services"

// Runs inside a copy of the whole shell under a virtual KWin (dev/test-walk.sh) and opens its surfaces the way a click
// does. The popup probe looks at unmapped cards and the layout probe at one page at a time; here the windows, their
// sizes and the frames between them are real. Three walks, picked by SILERE_WALK:
//   places  where every card lands on every edge: on the screen, inside its window, clear of the bar, over its widget,
//           with none of its text cut off
//   motion  how a card gets there: no jump from one frame to the next, and no edge that turns back
//   rest    what still runs with everything closed, with the bar hidden, and with nobody there
Scope {
    id: root

    readonly property string part: Quickshell.env("SILERE_WALK") || "places"
    readonly property var screen: Quickshell.screens[0] ?? null
    readonly property var bar: OverlayCoordinator.bars.length === 1 ? OverlayCoordinator.bars[0] : null
    readonly property var owner: OverlayCoordinator.cardOwner
    readonly property var card: root.owner?.popupCard ?? null

    property int _checks: 0
    property int _failures: 0
    function _check(ok: bool, label: string): void {
        root._checks++
        if (ok) return
        root._failures++
        console.warn("PROBE-FAIL " + label)
    }

    // a walk is a list of steps: each yields a wait in ms, or a condition and what to call it if it never comes
    property var _steps: null
    property var _until: null
    property real _deadline: 0
    function _next(): void {
        let next = { done: true }
        try { next = root._steps.next() } catch (e) { root._check(false, "the walk broke off: " + e + "\n" + e.stack) }
        if (next.done) {
            console.warn("PROBE-WALK " + (root._failures === 0 ? "passed " : "failed ") + root._checks + " checks")
        } else if (typeof next.value === "number") {
            _pause.interval = next.value
            _pause.restart()
        } else {
            root._until = next.value
            root._deadline = Date.now() + 5000
            _poll.restart()
        }
    }
    Timer { id: _pause; onTriggered: root._next() }
    Timer {
        id: _poll
        interval: 10
        repeat: true
        onTriggered: {
            const met = root._until.met()
            if (!met && Date.now() < root._deadline) return
            _poll.stop()
            root._check(met, "waited 5 s for " + root._until.what)
            root._next()
        }
    }
    Timer {
        interval: 200
        running: ShellSettings.ready
        onTriggered: {
            root._steps = root["_" + root.part]()
            root._next()
        }
    }

    // a widget's place on the bar without a widget: which ones there are depends on the machine
    Item {
        id: spot
        property real at: 0.5
        readonly property rect box: root.bar?.inputRect ?? Qt.rect(0, 0, 0, 0)
        parent: root.bar?.contentItem ?? null
        width: Metrics.barVertical ? Metrics.barHeight : 40
        height: Metrics.barVertical ? 40 : Metrics.barHeight
        x: Metrics.barVertical ? 0 : Math.round(spot.box.x + (spot.box.width - width) * spot.at)
        y: Metrics.barVertical ? Math.round(spot.box.y + (spot.box.height - height) * spot.at) : 0
    }

    // the network, sound and keyboard dropdowns are empty here: no network, no sound server, one layout
    readonly property var kinds: ["bt", "brightness", "battery", "system", "updates", "window"]
    readonly property var openers: {
        const all = {}
        for (const kind of root.kinds) all[kind + " dropdown"] = () => ControlPopupState.toggleAt(kind, spot, root.screen)
        for (const [name, state] of [["calendar", CalendarState], ["quick actions", QuickActionsState], ["menu", MenuState]])
            all[name] = () => state.toggleAt(Metrics.barAnchorOf(spot), root.screen, spot)
        return all
    }

    function _box(item): rect { return item.mapToItem(root.owner.stage, 0, 0, item.width, item.height) }
    function _text(r: rect): string { return Math.round(r.width) + "x" + Math.round(r.height) + " at " + Math.round(r.x) + "," + Math.round(r.y) }

    // everything in the card that can be read, and whether a page of it is still loading
    function _words(item, out: var): var {
        for (const child of item.children || []) {
            if (!child.visible || child.opacity < 0.01) continue
            if (child.truncated !== undefined && String(child.text).length > 0) out.list.push(child)
            if (child.sourceComponent !== undefined && child.status === Loader.Loading) out.loading = true
            root._words(child, out)
        }
        return out
    }
    property string _seen: ""
    property int _still: 0
    // the same card, window and words for three looks in a row
    function _isSettled(): bool {
        if (!root.card || !root.owner.open || !root.card.fullyShown || root.owner.cardWindow.width < 8) return false
        // a card's height moves with drawn frames; with motion off, as where places are looked at, it only waits for its page
        if (root.part === "places" && root.card.surface.height < 1) return false
        const words = root._words(root.card.contentItem, { list: [], loading: false })
        const seen = root._text(root._box(root.card.surface)) + " " + root.owner.cardWindow.width + " " + words.list.length
        root._still = seen === root._seen && !words.loading ? root._still + 1 : 0
        root._seen = seen
        return root._still >= 3
    }
    readonly property var settled: ({ met: root._isSettled, what: "a card to settle" })
    readonly property var closed: ({ met: () => root.owner === null, what: "the card to close" })
    property var _moveBar: function* (edge) {
        ShellSettings.barPosition = edge
        yield 60
        yield { met: () => (root.bar?.inputRect.width ?? 0) > 0 && root.bar.inputRect.height > 0, what: "the bar at the " + edge }
        yield 30
    }

    // ---- places

    function _checkPlace(name: string, fromSpot: bool): void {
        const c = root._box(root.card.surface)
        const say = what => name + ", bar at the " + ShellSettings.barPosition + ": " + what + ", card " + root._text(c)
        root._check(c.width >= 100 && c.height >= 40 && c.x >= 0 && c.y >= 0
                && c.x + c.width <= root.screen.width && c.y + c.height <= root.screen.height, say("off the screen"))
        const left = -root.owner.stage.x, right = left + root.owner.cardWindow.width
        root._check(c.x >= left && c.x + c.width <= right && c.height <= root.owner.cardWindow.height,
            say("cut off by its window from " + left + " to " + right))
        const b = root.bar.inputRect
        root._check(c.x >= b.x + b.width || c.x + c.width <= b.x || c.y >= b.y + b.height || c.y + c.height <= b.y,
            say("over the bar " + root._text(b)))
        const n = NotificationKeys.surface?.inputRect ?? Qt.rect(0, 0, 0, 0)
        root._check(n.height === 0 || c.x >= n.x + n.width || c.x + c.width <= n.x || c.y >= n.y + n.height || c.y + c.height <= n.y,
            say("over the notifications " + root._text(n)))
        root._check(n.height === 0 || n.x >= 0 && n.y >= 0 && n.x + n.width <= root.screen.width && n.y + n.height <= root.screen.height,
            "notifications off the screen at " + root._text(n) + ", beside " + say("open"))
        const at = Metrics.barAnchorOf(spot)
        root._check(!fromSpot || (Metrics.barVertical ? at >= c.y && at <= c.y + c.height : at >= c.x && at <= c.x + c.width),
            say("away from its widget at " + Math.round(at)))
        // nothing here is a name from outside, so all of it has to fit
        for (const word of root._words(root.card.contentItem, { list: [], loading: false }).list) {
            const r = root._box(word)
            root._check(!word.truncated && r.x >= c.x - 0.5 && r.x + Math.min(word.width, word.contentWidth) <= c.x + c.width + 0.5,
                say("cut-off text \"" + String(word.text).slice(0, 60) + "\", " + Math.round(word.implicitWidth) + " px in " + Math.round(word.width)))
        }
    }

    property var _places: function* () {
        // one that stays, for the cards to share the screen with
        Quickshell.execDetached(["notify-send", "-t", "0", "Walk", "A notification that stays until it is dismissed"])
        yield { met: () => (NotificationKeys.surface?.inputRect.height ?? 0) > 0, what: "a notification to show" }
        for (const edge of ["top", "bottom", "left", "right"]) {
            yield* root._moveBar(edge)
            for (const at of [0, 1]) {
                spot.at = at
                yield 30
                const from = " from the bar's " + ["start", "end"][at]
                for (const name in root.openers) {
                    // the dropdowns differ in height alone, so the tallest stands for the rest at the far end
                    if (at > 0 && name.endsWith("dropdown") && name !== "battery dropdown") continue
                    root.openers[name]()
                    yield 40
                    yield root.settled
                    root._checkPlace(name + from, true)
                }
                for (const tab of [MenuState.recentTab, MenuState.homeTab, MenuState.mediaTab]) {
                    MenuState.selectTab(tab)
                    yield 40
                    yield root.settled
                    root._checkPlace("menu page " + tab + from, false)
                }
                MenuState.selectTab(MenuState.settingsTab)
                for (const section of edge === "top" && at === 0 ? MenuState.flatSections : ["theme"]) {
                    MenuState.setSettingsSection(section)
                    yield 60
                    yield root.settled
                    root._checkPlace("settings " + section + from, false)
                }
                OverlayCoordinator.closeAll()
                yield root.closed
            }
        }
    }

    // ---- motion

    property bool _watching: false
    property var _watched: null
    property var _frames: []
    FrameAnimation {
        running: root._watching
        onTriggered: {
            // a closing card is nobody's any more, and still on its way
            if (root.owner) root._watched = root.owner
            const s = root._watched?.popupCard?.surface ?? null
            if (!s || !s.visible) return
            const r = s.mapToItem(root._watched.stage, 0, 0, s.width, s.height)
            root._frames.push({ ms: frameTime * 1000, at: [r.x, r.y, r.x + r.width, r.y + r.height] })
        }
    }
    function _watch(): void {
        root._frames = []
        root._watched = root.owner
        root._watching = true
    }
    // a glide's speed changes little from one frame to the next, at its start too; a step stands alone among its
    // neighbours. A dropped frame proves nothing either way, nor do a card's first ones, while its window still settles
    function _checkMotion(name: string): void {
        root._watching = false
        const say = name + ", bar at the " + ShellSettings.barPosition + ": "
        root._check(root._frames.length >= 3, say + "only " + root._frames.length + " frames drawn")
        // two windows tick apart within one frame of the screen
        const frames = []
        let ms = 0
        for (const f of root._frames) {
            ms += f.ms
            if (ms < 10) continue
            frames.push({ ms: ms, at: f.at })
            ms = 0
        }
        const moved = frames.map((f, i) => i === 0 ? 0 : Math.max(...f.at.map((v, edge) => Math.abs(v - frames[i - 1].at[edge]))))
        const steady = i => i < 1 || i >= frames.length || frames[i].ms <= 25
        for (let i = 5; i < frames.length; i++)
            if (moved[i] >= 48 && steady(i - 1) && steady(i) && steady(i + 1))
                root._check(moved[i] <= 3 * Math.max(moved[i - 1], moved[i + 1] ?? 0), say + "jumped " + Math.round(moved[i])
                    + " px in one frame, after " + Math.round(moved[i - 1]) + " and before " + Math.round(moved[i + 1] ?? 0))
        for (let edge = 0; edge < 4; edge++) {
            const at = frames.map(f => f.at[edge])
            const way = Math.max(...at) - Math.min(...at)
            const path = at.reduce((sum, v, i) => i === 0 ? 0 : sum + Math.abs(v - at[i - 1]), 0)
            root._check(path <= way + 12, say + "its " + ["left", "top", "right", "bottom"][edge] + " edge went " + Math.round(path)
                + " px and turned back, for a way of " + Math.round(way))
        }
    }
    Component { id: _filler; Item { width: 40; height: 320 } }
    // the column a dropdown stacks its rows in, where a list that arrives late lands
    function _column(item): var {
        for (const child of item.children || []) {
            if (!child.visible) continue
            const found = child.populate !== undefined && child.width >= 200 ? child : root._column(child)
            if (found) return found
        }
        return null
    }

    property var _motion: function* () {
        for (const edge of ["top", "right"]) {
            yield* root._moveBar(edge)
            spot.at = 0.3
            yield 30
            for (const name of ["system dropdown", "calendar", "quick actions", "menu"]) {
                root._watch()
                root.openers[name]()
                yield 40
                yield root.settled
                root._checkMotion(name + " opening")
                root._checkPlace(name, true)
                // narrow to wide and back: a window that kept the narrow page's width cut the wide one off
                for (const tab of name !== "menu" ? [] : [MenuState.recentTab, MenuState.homeTab, MenuState.settingsTab, MenuState.mediaTab]) {
                    root._watch()
                    MenuState.selectTab(tab)
                    yield 120
                    yield root.settled
                    root._checkMotion("menu going to page " + tab)
                    root._checkPlace("menu gone to page " + tab, false)
                }
                root._watch()
                OverlayCoordinator.closeAll()
                yield 350
                root._checkMotion(name + " closing")
            }
            root._watch()
            root.openers["system dropdown"]()
            // nearly there but not settled, as a Wi-Fi list is when it arrives
            yield { met: () => root._frames.length > 0, what: "a dropdown to show" }
            yield 110
            const late = _filler.createObject(root._column(root.card.contentItem))
            yield 60
            yield root.settled
            root._checkMotion("a list landing in an opening dropdown")
            root._watch()
            late.destroy()
            yield 60
            yield root.settled
            root._checkMotion("a list leaving an open dropdown")
            OverlayCoordinator.closeAll()
            yield 350
        }
    }

    // ---- rest

    property int _drawn: 0
    function _onFrame(): void { root._drawn++ }
    property var _rest: function* () {
        root.bar.contentItem.Window.window.afterAnimating.connect(root._onFrame)
        const quiet = function* (ms) {
            yield ms
            Walked.clear()
            root._drawn = 0
            const minute = new Date().getMinutes()
            yield 2000
            // the clock's new minute is worth a picture
            return { polls: Walked.polls(), ran: Walked.ran, drawn: new Date().getMinutes() === minute ? root._drawn : Math.max(0, root._drawn - 1) }
        }
        const checkStill = (now, when) => {
            root._check(now.polls.length === 0, when + ", these still poll: " + now.polls.join("; "))
            root._check(now.ran.length === 0, when + ", these still ran: " + now.ran.join("; "))
            root._check(now.drawn === 0, when + ", the bar drew " + now.drawn + " frames in 2 s")
        }
        const openAll = function* () {
            for (const name in root.openers) {
                root.openers[name]()
                yield 40
                yield root.settled
            }
            for (const tab of [MenuState.recentTab, MenuState.mediaTab, MenuState.settingsTab]) {
                MenuState.selectTab(tab)
                yield 40
                yield root.settled
            }
            OverlayCoordinator.closeAll()
            yield root.closed
        }
        // every widget and reading on, which is when the most is being looked at
        for (const entry of ShellSettings.schema)
            if (entry.t === "bool" && /^barShow|^systemShow|Widget$/.test(entry.k)) ShellSettings[entry.k] = true
        const before = yield* quiet(2500)
        root._check(before.ran.length === 0, "with only the bar up, these ran: " + before.ran.join("; "))
        yield* openAll()
        const after = yield* quiet(1500)
        const more = after.polls.filter(p => before.polls.indexOf(p) < 0)
        root._check(more.length === 0, "with everything closed again, these poll that did not before: " + more.join("; "))
        root._check(after.ran.length === 0, "with everything closed again, these ran: " + after.ran.join("; "))
        const kept = Walked.timers.size
        ShellSettings.reduceMotion = true
        yield* openAll()
        ShellSettings.reduceMotion = false
        yield 1500
        root._check(Walked.timers.size <= kept, "a second round of opening everything left " + (Walked.timers.size - kept) + " timers behind")

        ShellSettings.barAutoHide = true
        checkStill(yield* quiet(2500), "with the bar hidden")
        ShellSettings.barAutoHide = false
        yield 500
        Idle.walkIdle = true
        checkStill(yield* quiet(1500), "with nobody there")
    }
}
