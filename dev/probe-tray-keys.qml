pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "config"
import "services"
import "modules/bar"
import "modules/common"
import "modules/menu"
import "modules/quickactions"
import "modules/traymenu"

// run through test-tray-keys.sh: a virtual KWin, a private bus and dev/fake-tray-menu.py's two apps.
// Real key events go to the menu's own window, so the timers a pointer drives also run here.
ShellRoot {
    id: root
    readonly property var screen0: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    property int checks: 0
    property int fails: 0
    property var keys: null
    property var trayWidget: null

    Bar { id: bar; targetScreen: root.screen0 }
    TrayMenuPopup { id: tray; targetScreen: root.screen0 }
    MenuWindow { id: menu; targetScreen: root.screen0 }
    SettingsWindow { id: settings }
    QuickActionsPopup { id: quick; targetScreen: root.screen0 }
    // internal to the menu module, so built from its file as the shell's loader does
    readonly property var control: Qt.createComponent("modules/menu/ControlPopup.qml").createObject(root)

    Process {
        id: ipc
        property string answer: ""
        stdout: StdioCollector { onStreamFinished: ipc.answer = text.trim() }
    }

    function find(item, predicate): var {
        if (!item) return null
        if (predicate(item)) return item
        const children = item.children || []
        for (let i = 0; i < children.length; i++) {
            const found = root.find(children[i], predicate)
            if (found) return found
        }
        return null
    }
    function check(ok: bool, message: string): void {
        root.checks++
        if (ok) return
        root.fails++
        console.warn("PROBE-FAIL tray keys :: " + message + " (focus on " + root.focused()
            + ", submenus open: " + (root.openFlyouts() || "none") + ")")
    }
    function focused(): string {
        const card = tray.popupCard
        const item = card ? card.Window.activeFocusItem : null
        if (!item) return "nothing"
        if (item === card) return "the card"
        if (item.trayId !== undefined) return "Hide from bar"
        return item.label !== undefined ? String(item.label) : String(item)
    }
    function openFlyouts(): string {
        const names = []
        const kids = tray.stage.children
        for (let i = 0; i < kids.length; i++)
            if (kids[i] && kids[i].opened === true && kids[i].ownerRow) names.push(kids[i].ownerRow.label)
        return names.sort().join(",")
    }
    function source(): string { return String(TrayMenuState.sourceItem?.id ?? "") }
    function wait(ms: int): void { root.keys.wait(ms) }
    // the card's window maps a turn after the catcher's; under check.sh's parallel load that has outrun a fixed wait
    function waitFocus(done): void { for (let i = 0; i < 40 && !done(root.focused()); i++) root.wait(50) }
    // past the 180 ms a pointer-opened submenu waits before it closes
    // with no window holding the keys a press throws QtQuickTest::fail, which names nothing
    function key(k: int, settle: int): void {
        try { root.keys.keyClick(k) } catch (error) { throw new Error("no window held the keys (focus on " + root.focused() + ")") }
        root.wait(settle ?? 60)
    }
    // keys for another popup, once the compositor has handed them to its window: an item can hold the focus in it sooner
    function keysFor(item): var {
        for (let i = 0; i < 60 && !item.Window.active; i++) root.wait(50)
        if (!item.Window.active) throw new Error("the window of " + item + " never got the keys")
        return Qt.createQmlObject('import QtTest; TestCase { when: false }', item)
    }
    function call(): string {
        ipc.answer = ""
        ipc.command = ["qs", "ipc", "-p", Quickshell.env("SILERE_PROBE_SELF"), "call", "tray", "toggle"]
        ipc.running = true
        for (let i = 0; i < 200 && (ipc.running || ipc.answer === ""); i++) root.wait(50)
        root.wait(300)
        return ipc.answer
    }

    // Up and Down on a real page, from each of its controls: to the side they name, past no row of the column, and not past
    // the row they came from on the way back: under a header two columns may start at two heights. A list's own rows, a
    // widget's grip and a tall bar have keys of their own, and the way up from a bar's foot is over the bar, past
    // whatever stands beside it
    function checkWalk(card, where: string): void {
        const stops = [], faults = []
        for (let it = card.nextItemInFocusChain(true); it && !stops.some(s => s.it === it) && stops.length < 200; it = it.nextItemInFocusChain(true)) {
            const box = it.mapToItem(null, 0, 0, it.width, it.height)
            let held = false, tall = false
            for (let p = it.parent; p; p = p.parent) {
                held = held || p.activeFocusOnTab
                tall = tall || p.ownArrows === true
            }
            stops.push({ it: it, box: box, held: held, tall: tall, name: String(it.Accessible.name) })
        }
        const abreast = (a, b) => Math.min(a.box.bottom, b.box.bottom) - Math.max(a.box.top, b.box.top) > 4
        const leads = (s, key) => stops.find(o => o.it === FocusWalk.next(s.it, key, s.box.left + Math.min(24, s.box.width / 2)))
        for (const from of stops) for (const [key, back, side] of [[Qt.Key_Down, Qt.Key_Up, 1], [Qt.Key_Up, Qt.Key_Down, -1]]) {
            const to = from.it.ownArrows ? undefined : leads(from, key)
            if (!to) continue
            const past = from.tall && side < 0 ? undefined : stops.find(o => !o.held && !o.it.ownArrows && !abreast(o, from) && !abreast(o, to)
                && (o.box.top - from.box.top) * side > 0 && (to.box.top - o.box.top) * side > 0
                && Math.min(o.box.right, Math.max(from.box.right, to.box.right)) - Math.max(o.box.left, Math.min(from.box.left, to.box.left)) > 1)
            const home = leads(to, back)
            if (abreast(from, to) || (to.box.top - from.box.top) * side <= 0) faults.push(from.name + " to " + to.name + " is not that way")
            else if (past) faults.push(from.name + " to " + to.name + " skips " + past.name)
            else if (!home || !abreast(home, from) && (from.box.top - home.box.top) * side > 0) faults.push(from.name + " to " + to.name + " does not come back")
        }
        root.check(stops.length > 3 && faults.length === 0, "Up and Down go row by row on " + where + " ("
            + stops.length + " controls" + faults.slice(0, 4).map(f => "; " + f).join("") + ")")
    }

    function run(): void {
        root.keys = Qt.createQmlObject('import QtTest; TestCase { when: false }', tray.stage)
        ShellSettings.trayWidget = true
        let tiles = []
        for (let i = 0; i < 300; i++) {
            root.wait(50)
            root.trayWidget = root.find(bar.contentItem ?? null,
                item => item.accessibleName === "System tray" && typeof item._tiles === "function")
            tiles = root.trayWidget ? root.trayWidget._tiles().filter(t => t && t.keyboardStop) : []
            if (tiles.length === 2 && tiles.every(t => t.modelData.hasMenu)) break
        }
        root.check(tiles.length === 2, "both fake tray apps show on the bar (" + tiles.length + ")")
        if (tiles.length !== 2) return
        const ids = tiles.map(t => String(t.modelData.id))
        root.check(ids.join(",") === "labapp,plainapp", "tray order follows registration (" + ids + ")")
        const lab = tiles[ids.indexOf("labapp")]
        const plain = tiles[ids.indexOf("plainapp")]
        const ownIcon = () => root.find(plain, item => item.status === Image.Ready
            && String(item.source ?? "").startsWith("image://icon/plain-own?path="))
        for (let i = 0; i < 60 && !ownIcon(); i++) root.wait(50)
        root.check(!!ownIcon() && !plain.fallbackVisible,
            "an icon in the app's own folder loads from there, as Electron apps ship theirs ("
                + (plain ? plain.iconSource : "no tile") + ")")

        root.check(root.call() === "ok" && TrayMenuState.open && root.source() === "labapp"
                && TrayMenuState.effectiveAnchorWidth === 0,
            "tray toggle opens the first app's menu with the keyboard animation")
        root.waitFocus(f => f === "Open")
        root.check(root.focused() === "Open", "a menu opened from the keyboard lands on its first entry")
        root.key(Qt.Key_Down)
        root.check(root.focused() === "Settings", "Down moves to the next entry")
        root.key(Qt.Key_Right, 500)
        root.check(root.focused() === "Theme" && root.openFlyouts() === "Settings",
            "Right opens a submenu on its first entry, and it stays open")
        root.key(Qt.Key_Down)
        root.check(root.focused() === "Sync now", "Down walks the submenu")
        root.key(Qt.Key_Down)
        root.check(root.focused() === "Theme", "Down wraps inside the submenu, never into the menu behind it")
        root.key(Qt.Key_Up)
        root.check(root.focused() === "Sync now", "Up wraps back")
        root.key(Qt.Key_Up)
        root.key(Qt.Key_Right, 500)
        root.check(root.focused() === "Dark" && root.openFlyouts() === "Settings,Theme",
            "a nested submenu opens on its first entry, and both stay open")
        const radio = root.find(tray.stage, item => item.label === "Dark" && item.btnType !== undefined)
        const checkmark = root.find(tray.stage, item => item.label === "Follow system" && item.btnType !== undefined)
        root.check(radio && checkmark && radio.Accessible.role === Accessible.RadioButton
                && checkmark.Accessible.role === Accessible.CheckBox
                && radio.Accessible.checkable && checkmark.Accessible.checkable
                && radio.Accessible.checked && checkmark.Accessible.checked,
            "a radio entry is announced as a checked radio button and a checkmark entry as a checked check box")
        root.key(Qt.Key_Escape, 400)
        root.check(TrayMenuState.open && root.focused() === "Theme" && root.openFlyouts() === "Settings",
            "Escape closes only the innermost submenu and returns to its entry")
        root.key(Qt.Key_Left, 400)
        root.check(TrayMenuState.open && root.focused() === "Settings" && root.openFlyouts() === "",
            "Left closes the submenu and returns to its entry")
        root.key(Qt.Key_Return, 500)
        root.check(root.focused() === "Theme" && root.openFlyouts() === "Settings",
            "Enter on a submenu entry opens it with focus inside, and it stays open")
        root.key(Qt.Key_Escape, 300)
        root.key(Qt.Key_Escape, 400)
        root.check(!TrayMenuState.open, "Escape from the menu's own level closes it")

        root.trayWidget._openMenu(lab.modelData, lab)
        // mapped first, then long enough for a first-entry focus that should not come
        root.waitFocus(f => f !== "nothing")
        root.wait(400)
        root.check(TrayMenuState.open && root.focused() === "the card"
                && TrayMenuState.effectiveAnchorWidth === lab.menuAnchorWidth,
            "a menu opened by pointer grows from its icon and focuses no entry")
        root.key(Qt.Key_Down)
        root.check(root.focused() === "Open", "Down from a pointer-opened menu reaches its first entry")
        root.key(Qt.Key_Up)
        root.check(root.focused() === "Hide from bar", "Up wraps to Hide from bar")
        root.key(Qt.Key_Right, 500)
        root.check(root.source() === "plainapp" && root.focused() === "Hide from bar",
            "Right on a plain entry opens the next app's menu, and an app with no entries lands on Hide from bar")
        root.key(Qt.Key_Right, 400)
        root.check(root.source() === "labapp" && root.focused() === "Open", "Right wraps back to the first app")
        root.key(Qt.Key_Left, 500)
        root.check(root.source() === "plainapp", "Left opens the previous app's menu")
        root.key(Qt.Key_Left, 400)
        root.check(root.source() === "labapp" && root.focused() === "Open", "Left wraps too")
        root.key(Qt.Key_Up)
        root.key(Qt.Key_Up)
        root.key(Qt.Key_Right, 500)
        root.check(root.focused() === "Recent" && root.openFlyouts() === "Recent",
            "a submenu the app never fills opens and keeps the focus on its entry")
        root.key(Qt.Key_Left, 400)
        root.check(root.source() === "labapp" && root.focused() === "Recent" && root.openFlyouts() === "",
            "Left closes that submenu rather than leaving for the previous app")
        root.key(Qt.Key_Right, 500)
        root.key(Qt.Key_Escape, 400)
        root.check(TrayMenuState.open && root.focused() === "Recent" && root.openFlyouts() === "",
            "Escape closes that submenu rather than the menu")
        root.key(Qt.Key_Down)
        root.key(Qt.Key_Down)
        root.key(Qt.Key_Down)
        root.key(Qt.Key_Down)
        root.check(root.focused() === "Quit", "Down skips a separator")
        const hideRow = root.find(tray.popupCard, item => item.trayId !== undefined)
        const hideOffered = hideRow !== null && hideRow.Accessible.focusable
        root.key(Qt.Key_Return, 400)
        root.check(!TrayMenuState.open, "Enter on an entry without a submenu closes the menu")
        root.check(hideOffered && !hideRow.Accessible.focusable,
            "Hide from bar stops offering itself to assistive tech once its menu closes")

        // a name peek folds as its menu opens; reduced motion folds it in one step, which left the
        // menu the name's width off its icon until it closed
        ShellSettings.valuesOnHover = true
        ShellSettings.reduceMotion = true
        lab._dwelled = true
        root.wait(400)
        const peeked = lab.width
        // the zone lays the fold out only in a frame, and CI's virtual KWin drew the bar none for 400 ms:
        // the icon read before one is half moved (the tile shrunk, the tray not yet shifted), so wait for it
        const barFrames = { drawn: 0 }
        const countFrame = () => barFrames.drawn++
        const barWindow = root.trayWidget.Window.window
        barWindow.afterAnimating.connect(countFrame)
        root.trayWidget._openMenu(lab.modelData, lab)
        root.wait(400)
        for (let i = 0; i < 40 && barFrames.drawn === 0; i++) root.wait(50)
        root.wait(100)
        barWindow.afterAnimating.disconnect(countFrame)
        const icon = lab.mapToItem(null, lab._iconX + root.trayWidget.iconSize / 2, 0).x
        if (barFrames.drawn > 0)
            root.check(TrayMenuState.open && lab.width < peeked && Math.abs(TrayMenuState.effectiveAnchorX - icon) < 1,
                "a menu opened on a peeked name stays on its icon as the name folds ("
                    + TrayMenuState.effectiveAnchorX + " for an icon at " + icon + ")")
        TrayMenuState.close()
        lab._dwelled = false
        ShellSettings.reduceMotion = false
        root.wait(300)
        // a compositor that stalls this long (CI's virtual KWin, about one run in two) gives the windows no keys after
        // it either, so nothing below can be checked
        if (barFrames.drawn === 0) {
            console.warn("PROBE-NOTE tray keys :: not checked: the bar drew no frame in 2.5 s after the fold, nor anything after it")
            return
        }

        root.call()
        root.check(TrayMenuState.open, "tray toggle opens the menu again")
        root.check(root.call() === "ok" && !TrayMenuState.open, "a second tray toggle closes it")

        // a collapsed tray's menu offers Pin after Hide, and a pinned app stays out on the bar while the tray folds
        ShellSettings.trayCollapsed = true
        root.wait(200)
        root.call()
        root.waitFocus(f => f !== "nothing" && f !== "the card")
        root.key(Qt.Key_Up)
        root.check(TrayMenuState.open && root.focused() === "Pin to bar",
            "Up from a collapsed tray's first entry wraps to Pin to bar, after Hide (" + root.focused() + ")")
        const pinnedId = root.source()
        root.key(Qt.Key_Return, 300)
        const pinnedTile = root.trayWidget._tiles().find(t => String(t.modelData.id) === pinnedId)
        root.check(!TrayMenuState.open && !!pinnedTile && pinnedTile.pinned && pinnedTile.visible
                && !root.trayWidget.unfolded,
            "Pin to bar keeps that app on the bar while the rest of the tray folds")
        ShellSettings.trayPinned = ""
        ShellSettings.trayCollapsed = false
        root.wait(200)

        // a click libayatana refuses opens the app's menu; one an app answers is the app's own
        if (SystemTools.hasBusctl) {
            root.trayWidget._activateItem(plain.modelData, plain)
            root.wait(400)
            root.check(!TrayMenuState.open, "a click an app answers opens no menu")
            plain.modelData.secondaryActivate()
            const third = () => root.trayWidget._tiles().find(t => String(t.modelData.id) === "lab-ayatana") ?? null
            for (let i = 0; i < 100 && !third()?.modelData.hasMenu; i++) root.wait(50)
            const refused = third()
            if (refused) root.trayWidget._activateItem(refused.modelData, refused)
            for (let i = 0; i < 60 && !TrayMenuState.open; i++) root.wait(50)
            root.check(!!refused && TrayMenuState.open && root.source() === "lab-ayatana",
                "a click libayatana refuses, as Steam's does, opens the app's menu (" + root.source() + ")")
            TrayMenuState.close()
            root.wait(300)
        }
        ShellSettings.trayWidget = false
        root.wait(200)
        const hidden = root.call()
        root.check(hidden.indexOf("error:") === 0 && !TrayMenuState.open,
            "tray toggle with the tray hidden answers with an error (" + hidden + ")")

        // Right on a rail tab, then Up before its page takes the keys: a page landing late leaves them on the rail
        const railFocus = () => {
            const item = menu.popupCard ? menu.popupCard.Window.activeFocusItem : null
            return item && item.glyph !== undefined && item.label !== undefined ? String(item.label) : ""
        }
        MenuState.keybindToggle()
        for (let i = 0; i < 60 && railFocus() === ""; i++) root.wait(50)
        if (railFocus() === "") {
            root.check(false, "the menu key gives the rail the keys")
            MenuState.close()
            return
        }
        root.wait(600)
        root.checkWalk(menu.popupCard, "Home")
        const railKeys = root.keysFor(menu.popupCard)
        const start = railFocus()
        railKeys.keyClick(Qt.Key_Down)
        root.wait(150)
        const next = railFocus()
        railKeys.keyClick(Qt.Key_Right)
        railKeys.keyClick(Qt.Key_Up)
        root.wait(900)
        root.check(start === "Home" && next === "Notifications" && railFocus() === start,
            "Right on a tab then Up before its page shows leaves the keys on the rail ("
                + [start, next, railFocus() || "the page"].join(" > ") + ")")
        // Settings is a window of its own: Right on its tab takes the keys there, onto the page list
        railKeys.keyClick(Qt.Key_Down)
        root.wait(150)
        railKeys.keyClick(Qt.Key_Down)
        root.wait(150)
        const gear = railFocus()
        railKeys.keyClick(Qt.Key_Right)
        const listed = () => String(settings.popupCard?.Window.activeFocusItem?.Accessible.name ?? "")
        for (let i = 0; i < 60 && listed() === ""; i++) root.wait(50)
        const page = listed()
        if (page.length > 0) {
            const pageKeys = root.keysFor(settings.popupCard)
            pageKeys.keyClick(Qt.Key_Down)
            root.wait(150)
        }
        root.check(gear === "Settings" && MenuState.settingsActive && !MenuState.menuOpen && page.length > 0
                && listed().length > 0 && listed() !== page,
            "Right on Settings hands the keys to its window, where Down walks the pages (" + [gear, page, listed()].join(" > ") + ")")
        for (const section of ["surface", "theme", "widgets"]) {
            MenuState.setSettingsSection(section)
            root.wait(1200)
            root.checkWalk(settings.popupCard, "Settings' " + section + " page")
        }
        MenuState.close()
        root.wait(300)

        // a dropdown row that takes no arrows hands them to its card, which steps on from that row; stepping from the
        // card itself sent every Down after the first back to the first row
        ControlPopupState.toggleAt("system", null, root.screen0)
        const dropFocus = () => root.control.popupCard ? root.control.popupCard.Window.activeFocusItem : null
        for (let i = 0; i < 60 && dropFocus() !== root.control.popupCard; i++) root.wait(50)
        root.check(dropFocus() === root.control.popupCard, "the system dropdown takes the keys as it opens")
        if (dropFocus() === root.control.popupCard) {
            // its own sender, so the keys go to the dropdown's window and not the tray menu's
            const dropKeys = root.keysFor(root.control.popupCard)
            dropKeys.keyClick(Qt.Key_Down)
            root.wait(150)
            const first = dropFocus()
            dropKeys.keyClick(Qt.Key_Down)
            root.wait(150)
            const second = dropFocus()
            root.check(!!first && first !== root.control.popupCard && !!second && second !== first && second !== root.control.popupCard,
                "Down walks a dropdown's rows past the first (" + [first, second].map(String).join(" > ") + ")")
        }
        ControlPopupState.close()
        root.wait(300)

        // a menu opened by the pointer parks the keys on its card, so the first arrow reaches the open tab: with nothing
        // focused, the arrows did nothing at all
        MenuState.selectTab(MenuState.homeTab)
        MenuState.toggleAt(100, root.screen0, null)
        for (let i = 0; i < 60 && menu.popupCard.Window.activeFocusItem !== menu.popupCard; i++) root.wait(50)
        const parked = menu.popupCard.Window.activeFocusItem === menu.popupCard
        if (parked) {
            const menuKeys = root.keysFor(menu.popupCard)
            menuKeys.keyClick(Qt.Key_Down)
            root.wait(150)
        }
        root.check(parked && railFocus() === "Home", "the first arrow in a menu the pointer opened reaches its tab ("
            + (railFocus() || String(menu.popupCard.Window.activeFocusItem)) + ")")
        MenuState.close()
        root.wait(300)

        // letters typed on Home look for what they name in Settings' search, the ones before its window is up too, and
        // a result that is one of Home's lists leads back to it. In History they search there
        MenuState.selectTab(MenuState.homeTab)
        MenuState.toggleAt(100, root.screen0, null)
        for (let i = 0; i < 60 && menu.popupCard.Window.activeFocusItem !== menu.popupCard; i++) root.wait(50)
        const homeKeys = root.keysFor(menu.popupCard)
        homeKeys.keyClick(Qt.Key_V)
        homeKeys.keyClick(Qt.Key_O)
        const field = () => settings.popupCard?.Window.activeFocusItem ?? null
        for (let i = 0; i < 80 && !(field()?.text === "vo" && MenuState.settingsSearching); i++) root.wait(50)
        const early = String(field()?.text) + (MenuState.settingsSearching ? "" : ", no results")
        const fieldKeys = root.keysFor(settings.popupCard)
        for (const k of [Qt.Key_L, Qt.Key_U]) fieldKeys.keyClick(k)
        root.wait(100)
        const query = MenuState.settingsQuery
        fieldKeys.keyClick(Qt.Key_Return)
        root.wait(300)
        root.check(early === "vo" && query === "volu" && MenuState.homeActive,
            "letters typed on Home reach the search, and Enter on the volumes leads back to Home (" + [early, query, MenuState.activeTab].join(" > ") + ")")
        // one letter and no other after it to bring it along
        homeKeys.keyClick(Qt.Key_W)
        for (let i = 0; i < 40 && !(field()?.text === "w" && MenuState.settingsSearching); i++) root.wait(50)
        root.check(field()?.text === "w" && MenuState.settingsSearching, "a single letter typed on Home reaches the search (" + field()?.text + ")")
        fieldKeys.keyClick(Qt.Key_Escape)
        root.wait(400)
        root.check(MenuState.homeActive && MenuState.settingsQuery === "", "Escape in a search begun on Home goes back to Home (" + MenuState.activeTab + ", open " + MenuState.open + ")")
        MenuState.openSearch()
        for (let i = 0; i < 40 && !(MenuState.settingsSearching && field()?.text === ""); i++) root.wait(50)
        const offersUp = MenuState.settingsSearching && field()?.text === ""
        MenuState.setSettingsSection("interface")
        fieldKeys.keyClick(Qt.Key_Escape)
        root.wait(400)
        root.check(offersUp && !MenuState.open, "Escape on a page picked after the search was asked for closes Settings (" + [offersUp, MenuState.open] + ")")
        Notifications._prependHistory({ id: 931, appName: "Mail", summary: "Rent", time: Date.now() })
        MenuState.showTab(MenuState.recentTab)
        root.wait(900)
        menu.popupCard.forceActiveFocus()
        const pageKeys = root.keysFor(menu.popupCard)
        pageKeys.keyClick(Qt.Key_R)
        root.wait(80)
        const inHistory = menu.popupCard.Window.activeFocusItem
        root.check(MenuState.recentActive && inHistory?.Accessible.name === "Search notifications" && inHistory.text === "r",
            "a letter typed in History searches there (" + inHistory?.text + ")")
        Notifications.clearHistory()
        MenuState.close()
        root.wait(300)

        // a letter goes to the next row that starts with it, around the end, and never sets one off
        const typed = (card, letters) => {
            const sender = root.keysFor(card)
            return letters.map(k => {
                sender.keyClick(k)
                root.wait(80)
                return String(card.Window.activeFocusItem?.label ?? "none")
            }).join(" > ")
        }
        QuickActionsState.openUnanchored()
        for (let i = 0; i < 60 && quick.popupCard.Window.activeFocusItem !== quick.popupCard; i++) root.wait(50)
        root.checkWalk(quick.popupCard, "Quick Actions")
        const dndWas = ShellSettings.dnd
        const quickWalk = typed(quick.popupCard, [Qt.Key_K, Qt.Key_D, Qt.Key_P, Qt.Key_X, Qt.Key_K])
        root.check(quickWalk === "Keep Awake > Do Not Disturb > Presentation Mode > Presentation Mode > Keep Awake"
                && ShellSettings.dnd === dndWas && !Notifications.presentationMode,
            "letters walk Quick Actions and switch nothing (" + quickWalk + ")")
        QuickActionsState.close()
        root.wait(300)
        MenuState.togglePower()
        // the row has the keys before the list's first frame, and takes none until then
        for (let i = 0; i < 60 && !menu.popupCard.Window.activeFocusItem?._canActivate; i++) root.wait(50)
        const powerRow = String(menu.popupCard.Window.activeFocusItem?.label ?? "")
        if (["Lock", "Sleep", "Reboot", "Power off"].indexOf(powerRow) >= 0 && SystemTools.commandAvailable(Settings.poweroffCommand)) {
            const powerWalk = typed(menu.popupCard, [Qt.Key_P, Qt.Key_R, Qt.Key_P])
            root.check(powerWalk === "Power off > Reboot > Power off" && MenuState.open,
                "letters walk the power list and end nothing (" + powerWalk + ")")
        } else console.warn("PROBE-NOTE tray keys :: not checked: the power list's letters, with no power commands here (" + powerRow + ")")
        MenuState.close()
        root.wait(300)
    }

    Timer {
        interval: 500
        running: true
        onTriggered: {
            try { root.run() } catch (error) { root.fails++; console.warn("PROBE-FAIL tray keys :: aborted: " + String(error)) }
            console.log("PROBE-TRAY-KEYS done " + root.checks + " checks, " + root.fails + " failed")
            Qt.quit()
        }
    }
}
