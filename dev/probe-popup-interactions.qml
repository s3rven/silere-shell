pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import "../config"
import "../services"
import "../modules/bar"
import "../modules/calendar"
import "../modules/menu"
import "../modules/notifications"
import "../modules/quickactions"
import "../modules/traymenu"
import "../modules/osd"

// run through test-panels.sh: real layer-shell backends, private settings, no mapped windows
Item {
    id: root
    required property ShellScreen targetScreen
    property int _checks: 0

    CalendarPopup { id: calendar; targetScreen: root.targetScreen; visible: false }
    MenuWindow { id: menu; targetScreen: root.targetScreen; visible: false }
    QuickActionsPopup { id: actions; targetScreen: root.targetScreen; visible: false }
    // internal to the menu module, so built from its file as the shell's loader does
    readonly property var control: Qt.createComponent("../modules/menu/ControlPopup.qml")
        .createObject(root, { targetScreen: root.targetScreen, visible: false })
    TrayMenuPopup { id: tray; targetScreen: root.targetScreen; visible: false }
    NotificationPopups { id: notificationPopups; targetScreen: root.targetScreen; visible: false }
    OsdWindow { id: osd; targetScreen: root.targetScreen; visible: false }
    Bar { id: bar; targetScreen: root.targetScreen; visible: false }
    TestCase { id: input; when: false }
    // the shell builds the calendar on its first open, after the open edge its focus handler waits for
    Component { id: lateCalendar; CalendarPopup { targetScreen: root.targetScreen; visible: false } }
    Component { id: mappedActions; QuickActionsPopup { targetScreen: root.targetScreen } }
    Component { id: sideBarFactory; SideBar { targetScreen: root.targetScreen; visible: false } }
    QtObject { id: shortScreenCard; property var targetScreen: root.targetScreen; property rect cardBox }
    QtObject { id: traySource; property string id: "popup-probe-tray" }
    QtObject { id: anonymousTraySource; property string id: "" }

    function _find(item, predicate): var {
        if (predicate(item)) return item
        const children = item.children || []
        for (let i = 0; i < children.length; i++) {
            const found = root._find(children[i], predicate)
            if (found) return found
        }
        return null
    }

    function _findAll(item, predicate): var {
        const found = predicate(item) ? [item] : []
        for (const child of item.children || []) found.push(...root._findAll(child, predicate))
        return found
    }

    function _layOut(item): void {
        for (const child of item.children || []) root._layOut(child)
        if (typeof item.forceLayout === "function") item.forceLayout()
    }

    function _check(ok: bool, message: string): void {
        root._checks++
        if (!ok) console.warn("PROBE-FAIL popup interactions :: " + message)
    }

    function _isDate(date, year: int, month: int, day: int): bool {
        return date.getFullYear() === year && date.getMonth() === month && date.getDate() === day
    }

    function _checkPowerKey(): void {
        const panel = menu.popupCard
        const wasOpen = MenuState.open
        MenuState.close()
        MenuState.togglePower()
        root._check(MenuState.open && panel.powerOpen && MenuState.powerShown,
            "the power key opens the menu on its power list")
        const rows = root._findAll(panel, item => item._explainsUnavailable !== undefined && item.available && item.visible)
        root._check(rows.length > 0 && rows.every(r => r.opacity === rows[0].opacity),
            "the page behind the power list dims as one piece, not row by row")
        menu.escapePressed()
        root._check(!MenuState.open, "Escape closes a menu opened for its power list in one step")
        MenuState.showTab(MenuState.homeTab)
        root._check(MenuState.open && !panel.powerOpen, "the next open is the menu's own")
        MenuState.togglePower()
        root._check(MenuState.open && panel.powerOpen, "the power key opens the list in a menu that is already up")
        menu.escapePressed()
        root._check(MenuState.open && !panel.powerOpen, "there Escape steps back to the page under it")
        MenuState.togglePower()
        MenuState.togglePower()
        root._check(!MenuState.open, "the power key pressed again closes the menu")
        if (wasOpen) MenuState.showTab(MenuState.homeTab)
    }

    function _checkShortPowerRail(): void {
        const panel = menu.popupCard
        const savedWin = panel.win
        const savedTab = MenuState.activeTab
        const savedMotion = ShellSettings.reduceMotion
        const savedScale = ShellSettings.uiScale
        const savedTools = SystemTools._tools
        const savedHibernate = Session.canHibernate
        ShellSettings.reduceMotion = true
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        panel.win = { screen: null, width: 640, height: 360 }
        MenuState.selectTab(MenuState.homeTab)
        MenuState.open = true
        panel.powerOpen = true
        input.wait(100)
        SystemTools._tools = Object.assign({}, SystemTools._tools, { busctl: true, "@powerprofiles": true })
        Session.canHibernate = true
        const lock = root._find(panel, item => item.label === "Lock" && item.confirm !== undefined)
        const off = root._find(panel, item => item.label === "Power off" && !!item.confirm)
        let viewport = lock?.parent
        while (viewport && viewport.followFocusOnLayout !== true) viewport = viewport.parent
        // it has to scroll only when it does not fit
        const overflows = viewport ? viewport.contentHeight > viewport.height + 0.5 : false
        const top = lock && viewport ? lock.mapToItem(viewport, 0, 0).y : -1
        root._check(lock && off && viewport && viewport.interactive === overflows
                && viewport.y >= 10 && top >= 0 && top + lock.height <= viewport.height + 0.5,
            "the power rail starts with Lock in reach on a 360px-tall display (button y = "
                + (lock?.mapToItem(panel, 0, 0).y ?? "missing") + ", list y " + viewport?.y + " height "
                + viewport?.height + " of " + viewport?.contentHeight + ", scrolls " + viewport?.interactive
                + ", Power off " + (off ? "found" : "missing") + ")")
        if (viewport && off) {
            viewport.contentY = viewport.originY + viewport.contentHeight - viewport.height
            root._check(off.mapToItem(viewport, 0, off.height).y <= viewport.height + 0.5,
                "the power rail scrolls to the last action on a short display")
        }
        panel.powerOpen = false
        MenuState.close()
        MenuState.selectTab(savedTab)
        panel.win = savedWin
        SystemTools._tools = savedTools
        Session.canHibernate = savedHibernate
        ShellSettings.uiScale = savedScale
        ShellSettings.reduceMotion = savedMotion
    }

    // the card stays on screen until its close fade ends: a reopen onto another tab, or a close mid-resize, glides from the size it shows
    function _checkReopenDuringFade(): void {
        const panel = menu.popupCard
        const previousTab = MenuState.activeTab
        const previousMotion = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        // built inside this probe's one long Qt.callLater, the menu gets its own deferred flag only after the run
        panel._geometryReady = true
        MenuState.showTab(MenuState.recentTab)
        for (let i = 0; !panel.fullyShown && i < 300; i++) input.wait(10)
        input.wait(400)
        const w = panel.width
        const h = panel.height
        MenuState.close()
        MenuState.showTab(MenuState.homeTab)
        root._check(panel.fullyShown === false && panel.width === w && panel.height === h,
            "a tab picked while the menu fades out starts from the size the card shows")
        const settled = () => !panel._tabHeightHeld && Math.abs(panel.height - panel._resolvedPanelH) <= 0.5
        for (let i = 0; !settled() && i < 300; i++) input.wait(10)
        root._check(settled() && panel._resolvedPanelH !== h,
            "the reopened menu settles at the new tab's height")
        // Home glides only from a held height, so the reopen must keep the hold the fade began
        MenuState.showTab(MenuState.recentTab)
        for (let i = 0; !settled() && i < 300; i++) input.wait(10)
        const historyH = panel.height
        MenuState.close()
        MenuState.keybindToggle()
        // a short output can cap both pages at the same height, so check the hold even when no glide is needed
        root._check(MenuState.activeTab === MenuState.homeTab && panel._tabHeightHeld
                && Math.abs(panel.height - historyH) < 1,
            "the menu key pressed again during the fade keeps the card's size for Home to glide from")
        for (let i = 0; !settled() && i < 300; i++) input.wait(10)
        MenuState.showTab(MenuState.recentTab)
        input.wait(60)
        const midH = panel.height
        MenuState.close()
        root._check(panel.height === midH && Math.abs(panel._resolvedPanelH - midH) > 1,
            "closing the menu mid-resize leaves the card at the height it shows")
        for (let i = 0; panel.opacity > 0.001 && i < 300; i++) input.wait(10)
        MenuState.selectTab(previousTab)
        ShellSettings.reduceMotion = previousMotion
    }

    function _checkResponsiveHistory(): void {
        const panel = menu.popupCard
        if (!panel) return
        const savedWin = panel.win
        const previousTab = MenuState.activeTab
        const previousScale = ShellSettings.uiScale
        const previousMotion = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        panel.win = { screen: null, width: 480, height: 640 }
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 901, appName: "Build Manager", summary: "First build", time: Date.now() })
        MenuState.selectTab(MenuState.recentTab)
        MenuState.open = true
        const oneAppWidth = panel.pageLayoutW

        const waitForControl = (name, role) => {
            // up to 5 s: a page built under load (a browser, a dev server) took longer than 1.2 s
            for (let i = 0; i < 500; i++) {
                const item = root._find(panel, node => node.Accessible.name.startsWith(name)
                    && node.Accessible.role === role && node.visible && node.enabled)
                if (item) return item
                input.wait(10)
            }
            return null
        }
        Notifications._prependHistory({ id: 902, appName: "Mail", summary: "Second sender", time: Date.now() })
        const apps = waitForControl("Filter history by app", Accessible.Button)
        root._check(apps !== null && panel._compactRecentNav && !panel._recentNavVisible
                && panel.pageLayoutW === oneAppWidth && oneAppWidth >= 332,
            "a new sender exposes the Apps control without reflowing narrow history")

        if (apps) {
            apps.Accessible.pressAction()
            const close = waitForControl("Close app filters", Accessible.Button)
            root._check(close !== null && panel._recentNavOverlay && panel.pageLayoutW === oneAppWidth
                    && !apps.enabled,
                "opening Apps keeps the message width and disables the controls underneath")
            const closingMail = waitForControl("Mail,", Accessible.PageTab)
            menu.escapePressed()
            root._check(MenuState.open && !panel._recentNavOverlay && apps.enabled,
                "Escape closes the app picker and keeps History open")
            if (closingMail) closingMail.Accessible.pressAction()
            root._check(closingMail !== null && !closingMail.Accessible.focusable && MenuState.recentFilter === "",
                "a closed app picker rejects retained accessibility actions")

            apps.Accessible.pressAction()
            const mail = waitForControl("Mail,", Accessible.PageTab)
            if (mail) mail.Accessible.pressAction()
            root._check(mail !== null && MenuState.recentFilter === "Mail" && !panel._recentNavOverlay
                    && panel.pageLayoutW === oneAppWidth,
                "choosing an app applies its filter and closes the picker")

            apps.Accessible.pressAction()
            panel.win = { screen: null, width: 1280, height: 800 }
            root._check(panel._recentNavDocked && !panel._recentNavOverlay && !apps.visible
                    && MenuState.recentFilter === "Mail",
                "wider History docks the filter list and keeps its selection")

            panel.win = { screen: null, width: 480, height: 640 }
            apps.Accessible.pressAction()
            Notifications.removeFromHistory(Notifications.historyModel.get(0))
            root._check(!panel._recentNavOverlay && !apps.visible && MenuState.recentFilter === ""
                    && panel.pageLayoutW === oneAppWidth,
                "losing the second sender clears its filter and closes Apps without moving the pane")

            panel.win = { screen: null, width: 360, height: 640 }
            const search = root._find(panel, item => item.Accessible.name === "Search notifications")
            const searchY = search?.mapToItem(panel, 0, 0).y
            if (search) search.text = "First"
            const clear = waitForControl("Clear matches", Accessible.Button)
            const heading = clear?.parent.children.find(item => item.text === "Build Manager")
            root._check(heading && heading.width > 48 && clear.x >= heading.x + heading.width
                    && Math.abs(search.mapToItem(panel, 0, 0).y - searchY) < 0.5,
                "on a narrow screen Clear matches leaves room for the heading without moving the search field")
            if (search) search.text = ""
        }

        MenuState.close()
        MenuState.selectTab(previousTab)
        Notifications.clearHistory()
        panel.win = savedWin
        ShellSettings.uiScale = previousScale
        ShellSettings.reduceMotion = previousMotion
    }

    // what a click, Enter and the button all run; the window is made up, and this compositor is the probe's own
    function _checkHistoryLeads(): void {
        const panel = menu.popupCard
        if (!panel) return
        const was = [MenuState.activeTab, ShellSettings.reduceMotion]
        ShellSettings.reduceMotion = true
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 921, appName: "Chat", summary: "Short", time: Date.now() - 1000 })
        Notifications._prependHistory({ id: 922, appName: "Chat", summary: "Long", time: Date.now(),
            body: "A body that runs on and on past the second line of its row. ".repeat(6) })
        MenuState.selectTab(MenuState.recentTab)
        const open = summary => {
            MenuState.open = true
            for (let i = 0; i < 500; i++) {
                const page = root._find(panel, item => item.sourceOf !== undefined)
                if (page) root._layOut(page)
                if (page) page.windows = [{ ref: "probe", wsId: 1, wsRef: 1, cls: "chat", focusRank: 0, title: "Kitchen plans" }]
                const row = page && root._find(page, item => item.jumpToSource !== undefined && item.modelData.summary === summary)
                if (row && row._canInteract && row._expandable === (summary === "Long")) return row
                input.wait(10)
            }
            return null
        }
        const brief = open("Short")
        // hyprland's titles are a copy, read again when asked
        const copied = Compositor._be?._liveTitles !== undefined
        if (copied) Compositor._be._liveTitles = { probe: "from before" }
        if (brief) brief.activate()
        root._check(!copied || Compositor._be._liveTitles.probe === undefined, "going to an entry's window reads the titles again before it picks one")
        root._check(brief !== null && !MenuState.open, "a click on an entry with nothing more to read closes the menu and goes to its window"
            + (brief ? "" : ": no row"))
        const wordy = open("Long")
        const button = wordy ? root._find(wordy, item => item.label === "Go to window" && item.triggered !== undefined) : null
        const hidden = button !== null && !button.visible
        if (wordy) wordy.activate()
        input.wait(20)
        const shown = MenuState.open && button !== null && button.visible && button.height > 0
            && root._find(wordy, item => item.text === "Kitchen plans")?.visible === true
        if (button) button.activate()
        root._check(hidden && shown && !MenuState.open, "an entry opened to read has a button that goes to its window, and names it: " + [hidden, shown])
        Notifications.clearHistory()
        MenuState.close()
        MenuState.selectTab(was[0])
        ShellSettings.reduceMotion = was[1]
    }

    function _checkCalendar(): void {
        const card = calendar.popupCard
        root._check(card !== null, "calendar card exists")
        if (!card) return

        ShellSettings.reduceMotion = true
        ShellSettings.calendarWeekStart = "monday"
        CalendarState.open = true
        card._go(2026, 0, -1)
        root._check(root._isDate(card._dateForCell(0), 2025, 11, 29),
            "January's leading cells belong to the previous year")
        const leading = root._find(card, item => item.index === 0 && item.date !== undefined)
        root._check(leading !== null && leading.Accessible.name.indexOf("2025") >= 0,
            "adjacent cells announce their actual year")
        card._activateDay(0)
        root._check(card.shownYear === 2025 && card.shownMonth === 11,
            "clicking a leading date navigates to the previous month")
        card._go(2026, 11, 1)
        card._activateDay(card._lead + card._daysThis)
        root._check(card.shownYear === 2027 && card.shownMonth === 0,
            "clicking a trailing date navigates into the next year")

        card._go(2024, 1, -1)
        const leapIndex = card._lead + 28
        root._check(root._isDate(card._dateForCell(leapIndex), 2024, 1, 29),
            "the grid includes leap day")
        card._activateDay(leapIndex)
        const current = root._find(card, item => item.index === leapIndex && item.date !== undefined)
        root._check(card.shownYear === 2024 && card.shownMonth === 1 && card._pickedDay === 29
                && current !== null && current.Accessible.role === Accessible.Button && current.Accessible.description === "Selected",
            "any day of the month can be picked, with or without events")

        const localeWas = card._locale
        card._locale = Qt.locale("fr_FR")
        card._readToday(new Date(2026, 0, 5, 12))
        card._go(2026, 0, 1)
        const frenchToday = root._find(card, item => item.Accessible.name === "Today")
        const frenchDate = root._find(card, item => item.index === card._todayCell && item.date !== undefined)
        const frenchAdjacent = root._find(card, item => item.index === 0 && item.date !== undefined)
        root._check(card.monthName === "janvier" && card.monthLabel === "janvier 2026"
                && card.todayWeekday === "lundi" && frenchToday !== null
                && frenchToday.Accessible.description.startsWith("lundi, 5 janvier 2026")
                && frenchDate !== null && frenchDate.Accessible.name === "lundi, 5 janvier 2026"
                && frenchDate.Accessible.description === "Today" && frenchAdjacent !== null
                && frenchAdjacent.Accessible.description === "Show décembre 2025",
            "calendar headings and accessible dates agree in a non-English locale and include the full date")
        card._locale = localeWas

        // events are handed over: the request itself would start khal
        const toolsWas = SystemTools._tools, minuteWas = DateTime.minuteSample
        SystemTools._tools = Object.assign({}, toolsWas, { khal: true })
        CalendarEvents._retryOnOpen = true
        const meeting = (title, end) => ({ time: "09:00-10:00", title: title, allDay: false, end: end })
        CalendarEvents.byDay = { "2026-12-31": [meeting("Standup", 600)], "2027-01-01": [meeting("Brunch", 700)],
            "2027-01-09": [meeting("Match", 900)] }
        DateTime.minuteSample = new Date(2026, 11, 31, 9, 30)
        card._readToday(DateTime.minuteSample)
        card._go(2026, 11, -1)
        const list = root._find(card, item => item.tomorrow !== undefined && item.entries !== undefined)
        const heading = () => list && list.visible ? list.children[0].text + ": " + list.entries.map(e => e.title).join() : ""
        const morning = heading()
        DateTime.minuteSample = new Date(2026, 11, 31, 20, 0)
        const evening = heading()
        card._activateDay(card._todayCell)
        const askedToday = heading()
        card._activateDay(card._todayCell)
        root._check(morning === "Today: Standup" && evening === "Tomorrow: Brunch" && askedToday === "Today: Standup"
                && heading() === evening,
            "once today's events are over the calendar lists what comes next, and a click on today still shows today's: "
                + [morning, evening, askedToday].join(" / "))
        card._activateDay(card._lead + 31)
        const turned = card.shownYear === 2027 && card.shownMonth === 0 && card._pickedDay === 1 && heading() === "Tomorrow: Brunch"
        card._go(2026, 11, -1)
        card._activateDay(card._lead + 31 + 8)
        const farDay = heading()
        card._go(2026, 11, -1)
        card._activateDay(card._lead + 31 + 1)
        root._check(turned && farDay === "Saturday, " + DateTime.formatDate(new Date(2027, 0, 9), DateTime.monthDayFormat) + ": Match"
                && card.shownMonth === 0 && card._pickedDay === 2 && heading() === "",
            "a grey day turns the month and is picked there, and lists its events where it has some: " + farDay)
        CalendarEvents.byDay = ({})
        CalendarEvents._retryOnOpen = false
        SystemTools._tools = toolsWas
        DateTime.minuteSample = minuteWas
        card._snapToday()

        // February 2027 fills exactly four Monday-first weeks, November 2026 needs six
        card._go(2027, 1, 1)
        const fourWeekRows = card._rowCount
        const fourWeekLast = card._dateForCell(card._rowCount * 7 - 1)
        card._go(2026, 10, -1)
        root._check(fourWeekRows === 6 && card._rowCount === 6 && root._isDate(fourWeekLast, 2027, 2, 14),
            "every month shows six weeks, so turning the month never resizes the card under the pointer")

        ShellSettings.reduceMotion = false
        card._go(2024, 2, 1)
        card._activateDay(0)
        root._check(card.dispMonth === 2,
            "a date cannot retarget navigation while the grid is changing months")
        ShellSettings.reduceMotion = true

        const grid = root._find(card, item => item.xOff !== undefined)
        root._check(card.shownYear === 2024 && card.shownMonth === 2
                && grid !== null && grid.opacity === 1 && grid.xOff === 0,
            "enabling reduce motion settles a pending month change immediately")

        ShellSettings.reduceMotion = false
        card._go(2024, 3, 1)
        card._step(1)
        card._step(1)
        root._check(card.monthLabel === card.monthName + " 2024"
                && card.dispMonth === 5,
            "fast month scrolling names the month it is heading to before the grid catches up")
        card._snapToday()
        const todayCell = root._find(card, item => item.dayNum !== undefined && item.today === true)
        const todayMark = todayCell ? Array.prototype.find.call(todayCell.children, item => item.border !== undefined) : null
        const marked = todayMark?.color.a === 1
        card._step(1)
        card._drawMonth()
        root._check(marked && !todayCell.today && todayMark.color.a === 0,
            "a month change leaves no mark under the day that takes today's place")
        ShellSettings.reduceMotion = true

        card._go(2026, 0, 1)
        const pagedDown = card._navigateKey(Qt.Key_PageDown, Qt.NoModifier) && card.dispMonth === 1
        const pagedUp = card._navigateKey(Qt.Key_PageUp, Qt.NoModifier)
            && card._navigateKey(Qt.Key_PageUp, Qt.NoModifier)
            && card.dispYear === 2025 && card.dispMonth === 11
        root._check(pagedDown && pagedUp && !card._navigateKey(Qt.Key_Left, Qt.NoModifier),
            "Page Up and Page Down turn the calendar month across a year and leave other keys alone")
        const nextYear = card._navigateKey(Qt.Key_PageDown, Qt.ShiftModifier)
            && card.dispYear === 2026 && card.dispMonth === 11
        const previousYear = card._navigateKey(Qt.Key_PageUp, Qt.ShiftModifier)
            && card.dispYear === 2025 && card.dispMonth === 11
        root._check(nextYear && previousYear && !card._navigateKey(Qt.Key_PageDown, Qt.ControlModifier),
            "Shift with a page key changes the year and Ctrl with a page key leaves the date alone")
        card._go(2020, 0, -1)
        root._check(card._navigateKey(Qt.Key_Home, Qt.NoModifier) && card.onTodayMonth,
            "Home returns to the current month")

        const clockWas = DateTime.minuteSample
        DateTime.minuteSample = new Date(2026, 11, 31, 23, 59)
        card._go(2026, 11, 1)
        DateTime.minuteSample = new Date(2027, 0, 1, 0, 0)
        root._check(card.shownYear === 2027 && card.shownMonth === 0 && card.onTodayMonth
                && root._isDate(card._dateForCell(card._todayCell), 2027, 0, 1),
            "a calendar on the current month follows today across a year boundary")
        card._go(2026, 9, -1)
        DateTime.minuteSample = new Date(2027, 1, 1, 0, 0)
        root._check(card.shownYear === 2026 && card.shownMonth === 9 && !card.onTodayMonth,
            "a calendar browsing another month keeps that month when today changes")
        DateTime.minuteSample = clockWas
        card._snapToday()

        ShellSettings.calendarWeekStart = "sunday"
        card._go(2026, 0, 1)
        root._check(root._isDate(card._dateForCell(0), 2025, 11, 28),
            "adjacent dates follow the configured week start")
        card._activateDay(-1)
        card._activateDay(card._rowCount * 7)
        Scroll._processDelta(60, "calendar", 120, 2, 0)
        CalendarState.open = false
        root._check(Scroll._processDelta(60, "calendar", 120, 2, 0) === 0,
            "closing the calendar drops the previous wheel remainder")
        Scroll.resetControl("calendar")
        card._activateDay(card._lead)
        card._step(1)
        card._goToday()
        card._go(2030, 5, 1)
        root._check(card.dispYear === 2026 && card.dispMonth === 0,
            "invalid indices and closed calendars reject day, month and today navigation")

        const monthButton = root._find(card, item => item.Accessible.name === "Return to current month")
        const monthLabel = root._find(card, item => item.text === card.monthName && item.contentWidth !== undefined)
        root._check(monthButton !== null && monthLabel !== null
                && monthButton.Accessible.description === "Showing " + card.monthLabel,
            "calendar month navigation exposes its current month to accessibility tools")
        if (monthLabel) {
            monthLabel.text = "A very long localized month name that cannot fit"
            root._check(monthLabel.width < monthLabel.implicitWidth && monthLabel.elide === Text.ElideRight,
                "a long month title gives way to navigation buttons")
            monthLabel.text = Qt.binding(() => card.monthName)
        }

        const baseCell = card.cell
        const baseMonthHeight = monthButton ? monthButton.height : 0
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        root._check(card.cell > baseCell && card.gridW === card.weekCol + card.cell * 7,
            "date targets and grid width grow with interface scaling")
        root._check(monthButton !== null && monthButton.height > baseMonthHeight,
            "month navigation targets also grow with interface scaling")
        const weekHead = root._find(card, item => item.text === "Wk")
        root._check(card.weekCol > 24 && card.weekCol % 4 === 0
                && weekHead !== null && card.weekCol - weekHead.implicitWidth >= 12,
            "the week column widens with the type and keeps its numbers clear of the rule")
        const calendarWindow = card.win
        const savedPosition = ShellSettings.barPosition
        const wideCell = card.cell
        card.win = { screen: null, width: 320, height: 640 }
        root._check(card.cell < wideCell && card.cell >= 4 && card.cell % 4 === 0
                && card.panelW + 2 * card._minX <= card.winW,
            "the scaled calendar keeps all seven columns inside a narrow output")
        const weekdayWas = card.todayWeekday
        card.win = { screen: null, width: 224, height: 640 }
        card.todayWeekday = "An unusually long localized weekday name"
        const today = root._find(card, item => item.Accessible.name === "Today")
        const weekday = today ? root._find(today, item => item.text === card.todayWeekday) : null
        if (weekday) input.wait(20)
        root._check(weekday !== null && weekday.width < weekday.implicitWidth
                && weekday.elide === Text.ElideRight
                && today.mapToItem(card, today.width, 0).x <= card.width - card.pad,
            "the calendar's Today header fits a narrow output with a long locale label")
        const previous = root._find(card, item => item.Accessible.name === "Previous month")
        const next = root._find(card, item => item.Accessible.name === "Next month")
        root._check(previous !== null && next !== null && monthButton !== null
                && monthButton.x >= previous.x + previous.width + 3.5
                && monthButton.x + monthButton.width <= next.x - 3.5,
            "the month header gives both arrow buttons their own space on a narrow output")
        card.todayWeekday = weekdayWas
        card.win = calendarWindow
        const barHeightWas = ShellSettings.barHeight
        ShellSettings.barHeight = 24
        root._check(bar.surfaceHeight >= Metrics.barRowHeight + 4
                && bar.exclusiveZone >= bar.surfaceHeight + bar.surfaceInset,
            "large text expands a short bar and its reserved screen space together")
        root._check(card._edgeY >= bar.surfaceHeight + 8,
            "calendar placement clears the expanded bar")
        ShellSettings.barHeight = barHeightWas
        ShellSettings.uiScale = 1

        // Keep requests parked while exercising the real weather row offline.
        Weather.loading = true
        ShellSettings.weatherEnabled = true
        CalendarState.open = true
        Weather._fetchedAt = DateTime.minuteSample.getTime() - 3 * 3600000
        Weather.place = "Athens"
        Weather.temperature = 8
        Weather.high = 11
        Weather.low = 4
        Weather.code = 3
        Weather.failed = true
        Weather.failure = "Can't reach Open-Meteo"
        Weather.loading = false
        const weather = root._find(card, item => item.retry !== undefined && item.shown !== undefined)
        root._check(weather !== null && weather.retry && weather.Accessible.focusable
                && weather.Accessible.role === Accessible.Button
                && weather.Accessible.name.indexOf("Previous reading") >= 0
                && weather.Accessible.name.indexOf("Retry") >= 0,
            "a failed refresh labels the retained forecast as old and offers keyboard retry")
        const retryText = weather ? root._find(weather, item => item.text === "3 h ago · Retry") : null
        root._check(retryText !== null,
            "a failed weather refresh says how old its reading is and offers a retry")
        Weather.loading = true
        root._check(weather !== null && !weather.retry && !weather.Accessible.focusable
                && weather.Accessible.name.indexOf("Updating") >= 0
                && root._find(weather, item => item.text === "Updating…") !== null,
            "retrying weather reports progress and disables another request")
        Weather.failed = false
        Weather.failure = ""
        Weather.loading = false
        root._check(weather !== null && !weather.retry && weather.Accessible.role === Accessible.StaticText
                && weather.Accessible.name.indexOf("Previous reading") < 0,
            "a successful forecast removes its retry state")
        const midnight = new Date()
        midnight.setHours(0, 0, 0, 0)
        Weather.days = [1, 2, 3, 4].map(n => ({ at: new Date(midnight.getFullYear(), midnight.getMonth(),
            midnight.getDate() + n).getTime(), high: 104, low: 83 + n, code: n === 4 ? 0 : 71 }))
        Weather.hours = [1, 2, 3, 4].map(n => ({ at: DateTime.minuteSample.getTime() + n * 3 * 3600000,
            hour: 3 * n, temp: 60 + n, code: 3, isDay: true }))
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        input.wait(20)
        // rows and columns lay out at a frame, which a probe card may never draw: inner ones first, as a frame would
        if (weather) root._layOut(weather)
        const lastLow = weather ? root._find(weather, item => item.text === "87°" && item.visible) : null
        const lastLowEnd = lastLow ? lastLow.mapToItem(weather, lastLow.width, lastLow.height) : null
        root._check(lastLowEnd !== null && lastLowEnd.y <= weather.height && lastLowEnd.x <= weather.width
                && weather.Accessible.name.indexOf("Next days, ") > 0
                && weather.Accessible.name.indexOf("Clear, high 104, low 87") > 0,
            "the next four days fit under today's weather at the largest interface size, read in order")
        const slot = (key, text) => weather ? root._find(weather, item => item.low !== undefined && item[key] === text) : null
        const hour = slot("temp", "61°"), day = slot("low", "84°")
        const apart = hour && day ? day.mapToItem(weather, 0, 0).y - hour.mapToItem(weather, 0, hour.height).y : NaN
        root._check(apart >= 12, "the days stand apart from the hours above them at the largest interface size: " + apart)
        Weather.hours = []
        Weather.days = []
        ShellSettings.uiScale = 1
        input.wait(20)
        const conditionLine = weather ? root._find(weather, item => item.text === "Overcast · Athens") : null
        Weather.place = "Llanfairpwllgwyngyll-on-the-Sea"
        const longPlace = conditionLine ? conditionLine.text : ""
        Weather.place = "Athens"
        root._check(conditionLine !== null && longPlace === "Overcast",
            "the weather line names its place only when the whole name fits beside the condition")
        root._check(weather !== null && weather.Accessible.name.indexOf("Next days") < 0
                && root._find(weather, item => item.text === "87°") === null,
            "a forecast without its days shows no days strip")
        Weather._fetchedAt = 0
        Weather.failed = true
        Weather.failure = "Can't reach Open-Meteo"
        root._check(weather !== null && weather.retry && weather.Accessible.name.indexOf("Weather unavailable") === 0,
            "a first weather failure still offers retry without inventing a temperature")
        // parked again: a calendar opened over a failed reading asks at once, and here that is the real service
        Weather.loading = true
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        card.win = { screen: null, width: 320, height: 270 }
        const viewport = root._find(card, item => item.contentItem !== undefined && item.contentY !== undefined)
        for (const position of ["top", "bottom"]) {
            ShellSettings.barPosition = position
            input.wait(20)
            root._check(card.y >= 8 && card.y + card.height <= card.winH - 8,
                "the calendar card fits a short output with the bar at the " + position)
            if (!viewport || !weather) continue
            viewport.contentY = viewport.originY + viewport.contentHeight - viewport.height
            const weatherBottom = weather.mapToItem(viewport, 0, weather.height).y
            root._check(viewport.interactive && viewport.contentY > viewport.originY
                    && weatherBottom <= viewport.height + 0.5,
                "scrolling a short calendar reaches the weather row")
        }
        root._check(viewport !== null && viewport.clip, "a short calendar has a clipped scroll area")
        CalendarState.close()
        CalendarState.open = true
        root._check(viewport !== null && viewport.contentY === viewport.originY,
            "reopening the short calendar returns to the start of the month view")
        if (viewport) viewport.contentY = viewport.originY + viewport.contentHeight - viewport.height
        card.win = calendarWindow
        ShellSettings.barPosition = savedPosition
        input.wait(20)
        root._check(viewport !== null && !viewport.interactive && viewport.contentY === viewport.originY,
            "enlarging the output removes calendar scrolling and restores the full view")
        ShellSettings.uiScale = 1
        ShellSettings.weatherEnabled = false
        CalendarState.close()
    }

    function _checkCalendarFirstOpen(): void {
        const wasOpen = CalendarState.open
        CalendarState.open = true
        const late = lateCalendar.createObject(root)
        root._check(late !== null && late.popupCard !== null && late.popupCard.focus,
            "a calendar built by its first open takes the keys, as every later open does")
        // its grab closes every calendar when the first one's takes over, so it has to be gone before anything else opens one
        let gone = !late
        if (late) {
            late.Component.destruction.connect(() => gone = true)
            late.destroy()
        }
        for (let i = 0; i < 50 && !gone; i++) input.wait(20)
        CalendarState.open = wasOpen
    }

    // on the screen, as the fade needs
    function _checkQuickActionsFade(): void {
        const stillWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        const popup = mappedActions.createObject(root)
        // neither takes a grab: the other's would close both
        for (const one of [popup, actions]) if (one._grab) one._grab._retaking = true
        QuickActionsState.open = true
        for (let i = 0; !popup.popupCard.fullyShown && i < 200; i++) input.wait(10)
        popup.popupCard.unfolded = "awake"
        QuickActionsState.open = false
        const fading = popup.shown && popup.popupCard.unfolded === "awake"
        for (let i = 0; popup.shown && i < 200; i++) input.wait(10)
        root._check(fading && !popup.shown && popup.popupCard.unfolded === "",
            "a list left open stays while quick actions fades, and is folded once it is gone")
        let gone = false
        popup.Component.destruction.connect(() => gone = true)
        popup.destroy()
        for (let i = 0; i < 50 && !gone; i++) input.wait(20)
        if (actions._grab) actions._grab._retaking = false
        ShellSettings.reduceMotion = stillWas
    }

    // a picked day names itself in the header, and the keys walk the days as one stop
    function _checkCalendarDays(): void {
        const card = calendar.popupCard
        const localeWas = card._locale, minuteWas = DateTime.minuteSample
        ShellSettings.reduceMotion = true
        ShellSettings.calendarWeekStart = "monday"
        card._locale = Qt.locale("en_US")
        // the second calendar of the check before took this one's grab, and a busy compositor says so only later: without
        // a grab nothing can close the card under the reading
        if (calendar._grab) calendar._grab._retaking = true
        CalendarState.open = true
        DateTime.minuteSample = new Date(2026, 11, 30, 12, 0)
        card._readToday(DateTime.minuteSample)
        card._go(2026, 11, 1)
        const header = root._find(card, item => item.canReturn !== undefined)
        const said = () => root._findAll(header, item => item.elide === Text.ElideRight).map(item => item.text).join(", ")
        const number = root._find(header, item => item.font?.pixelSize === Settings.fontSize + 20)
        const words = root._find(header, item => item.text === "Wednesday")
        const plain = said(), wordsX = words ? words.x + words.parent.x : -1
        const idle = !header.canReturn
        card._activateDay(card._lead + 32)
        const picked = said()
        root._check(plain === "Wednesday, Week 53" && idle && picked === "Saturday, January · Week 53 · in 3 days"
                && number !== null && number.text === "2" && header.canReturn && header.Accessible.name === "Return to today",
            "the header says day and week for today, and the month and the distance for a picked day: " + [plain, picked].join(" / "))
        input.wait(20)
        root._check(words !== null && words.x + words.parent.x === wordsX, "a one-digit day leaves the words beside it where they were")
        card._goToday()
        root._check(card.onTodayMonth && card._pickedDay === 0 && said() === plain, "the header takes the calendar back to today")
        card._step(2)
        root._check(said() === "Wednesday, December · Week 53", "with another month below, today names its own")
        card._goToday()

        // an unmapped window hands out no focus, so where the keys are is said here
        const cells = root._findAll(card, item => item.dayNum !== undefined)
        const stops = () => { input.wait(20); return cells.filter(item => item.activeFocusOnTab).map(item => item.index).join() }
        const atToday = stops()
        card._keyCell = card._todayCell - 7
        const weekUp = stops()
        card._activateDay(card._lead + 32)
        const walked = [atToday, weekUp, stops()].join(" / ")
        root._check(walked === "30 / 23 / 5",
            "the days are one stop for Tab: today, then where the keys went, then the day picked in a new month: " + walked)
        root._check(card._focusDay(0) && card._focusDay(41) && !card._focusDay(-1) && !card._focusDay(42),
            "the arrows end at the first and the last day of the six weeks")
        const dayLeft = card._pickedDay
        CalendarState.close()
        const fading = card._pickedDay
        CalendarState.open = true
        root._check(dayLeft > 0 && fading === dayLeft && card._pickedDay === 0,
            "the day picked stays while the calendar fades, and the next open starts on today (" + [dayLeft, fading, card._pickedDay] + ")")
        CalendarState.close()
        if (calendar._grab) calendar._grab._retaking = false
        card._locale = localeWas
        DateTime.minuteSample = minuteWas
        card._snapToday()
    }

    // the bell beside the clock opens the calendar, so its first row says what was missed and leads to History
    function _checkCalendarMissed(): void {
        const card = calendar.popupCard, window = card.win
        const was = [Notifications.missedCount, Notifications.missedRows, ShellSettings.dnd, Compositor.screenSharing, MenuState.activeTab]
        const shareWas = ShellSettings.notifScreenShareSilence
        ShellSettings.reduceMotion = true
        ShellSettings.dnd = false
        ShellSettings.notifScreenShareSilence = false
        for (const id of [911, 912]) Notifications._prependHistory({ id: id, appName: "Mail", summary: "Row " + id, time: Date.now(), sessionCurrent: true })
        Notifications.missedCount = 2
        Notifications.missedRows = [911, 912]
        CalendarState.open = true
        input.wait(30)
        const row = root._find(card, item => item.openHistory !== undefined)
        const named = row !== null && row.visible && row.Accessible.name === "2 missed notifications: Mail 2"
        const stops = root._findAll(card, item => item.activeFocusOnTab === true)
        root._check(named && row.Accessible.focusable && stops[0] === row,
            "the calendar's first row, and its first stop for the keys, is what was missed (" + (row ? row.Accessible.name : "none") + ")")
        Compositor.screenSharing = true
        input.wait(30)
        root._check(row !== null && row.visible && row.Accessible.name === "2 missed notifications",
            "a shared screen shows how many were missed and not from whom")
        Compositor.screenSharing = false
        // an unmapped window never polishes, so its column has to be asked
        const settle = () => { input.wait(30); if (row) row.parent.forceLayout() }
        settle()
        const tall = card.naturalHeight
        ShellSettings.dnd = true
        settle()
        root._check(row !== null && row.visible && row.Accessible.name === "2 notifications in history" && card.naturalHeight === tall,
            "while notifications are held back the row counts nothing as missed, and still leads to them")
        ShellSettings.dnd = false
        card.win = { screen: null, width: 1366, height: 768 }
        settle()
        root._check(!card._needsScroll && card.y + card.height <= 760, "the calendar with that row fits a 768 px screen without scrolling")
        card.win = window
        settle()
        const held = card.naturalHeight
        // with its fade: without one the card is off the screen at once on Hyprland, and everything on it reads as hidden
        ShellSettings.reduceMotion = false
        if (row) row.openHistory(true)
        settle()
        root._check(!CalendarState.open && MenuState.recentActive && MenuState.keyboardEntry && Notifications.missedShown === 0
                && row !== null && row.visible && card.naturalHeight === held,
            "the row opens History in the calendar's place, and stays on the card that is fading")
        ShellSettings.reduceMotion = true
        // over with, or the grab checks after this one still find one popup giving way to another
        OverlayCoordinator.handingOver = false
        MenuState.close()
        CalendarState.open = true
        input.wait(30)
        root._check(row !== null && row.visible && row.Accessible.name === "2 notifications in history",
            "with nothing missed the row is the way back to what History keeps")
        Notifications.clearHistory()
        settle()
        root._check(row !== null && !row.visible && card.naturalHeight < tall, "with nothing in History the calendar starts at today")
        CalendarState.close()
        MenuState.selectTab(was[4])
        Notifications.missedCount = was[0]
        Notifications.missedRows = was[1]
        ShellSettings.dnd = was[2]
        Compositor.screenSharing = was[3]
        ShellSettings.notifScreenShareSilence = shareWas
    }

    function _checkActions(): void {
        const row = root._find(actions.popupCard, item => item.label === "Do Not Disturb")
        root._check(row !== null, "quick-action row exists")
        if (!row) return
        const night = root._find(actions.popupCard, item => item.title === "Night Light")
        const nightWas = [NightLight.enabled, ShellSettings.nightLightAuto]
        NightLight.enabled = true
        ShellSettings.nightLightAuto = false
        root._check(night !== null && night.status === ShellSettings.nightLightTemp + "K",
            "quick actions says how warm Night Light is: " + night?.status)
        NightLight.enabled = nightWas[0]
        ShellSettings.nightLightAuto = nightWas[1]
        ShellSettings.dnd = false
        ShellSettings.dndSchedule = true
        ShellSettings.dndFrom = DateTime.hour24
        ShellSettings.dndTo = (DateTime.hour24 + 1) % 24
        root._check(Notifications.silencingActive && row.status.startsWith("Quiet until")
            && !row.active && !row.Accessible.checked,
            "quiet hours are named without announcing manual DND as checked")
        ShellSettings.dndSchedule = false
        const wasDnd = Notifications.dnd
        const rest = row.height
        let triggered = false
        row.activated.connect(() => { triggered = true })
        const label = root._find(row, item => item.text === row.title)
        const said = () => root._find(row, item => item.text === row.status)
        row.available = false
        row.statusColor = Theme.warning
        row.status = "Blocked by the hardware switch"
        root._check(row.opacity === 1 && said()?.visible,
            "a blocked row stays readable beside its explanation")
        row._activate()
        row._press()
        root._check(!triggered && Notifications.dnd === wasDnd && actions.popupCard.unfolded === "",
            "a blocked row cannot invoke its action or open its list")
        root._check(row.Accessible.description.indexOf(row.status) >= 0,
            "assistive readers receive the explanation")
        row.available = true

        row.status = "Could not change the power mode: " + "x".repeat(160)
        const detail = said()
        // the words lay themselves out with the next frame, and the row stands by them
        detail?.parent.forceLayout()
        root._check(detail !== null && detail.lineCount > 2 && detail.width < row.width
            && row.height >= detail.mapToItem(row, 0, 0).y + detail.implicitHeight,
            "long error messages wrap inside the row's bounds")
        row.status = ""
        label?.parent.forceLayout()
        root._check(row.height === rest, "clearing a message restores the row's height")
        row.statusColor = "transparent"

        for (const state of ["Sharing screen", "Presentation Mode", "Quiet hours until 12 AM"]) {
            row.status = state
            label?.parent.forceLayout()
            root._check(label !== null && label.lineCount === 1 && said()?.lineCount === 1 && row.height === rest,
                "Do Not Disturb and its state keep a line each, in a row of the same height: " + state)
        }

        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        const glyph = root._find(row, item => item.text === row.glyph && item !== row)
        root._check(glyph !== null && label !== null && glyph.implicitWidth <= Metrics.wellSide
                && Math.abs(glyph.mapToItem(row, glyph.width / 2, 0).x - Metrics.wellPad - Metrics.wellSide / 2) <= 1
                && Math.abs(label.mapToItem(row, 0, 0).x - Metrics.wellTextX) < 0.5,
            "a quick action's glyph keeps to its square and its name to the words' line at the largest scale")
        ShellSettings.uiScale = 1

        // a group with nothing showing takes its break with it, so no rule leads, trails or doubles up
        const column = row.parent
        const named = name => root._find(column, item => item.label === name && item._canActivate !== undefined)
        // the capture tiles share one row, which shows while any of them is offered
        const show = (r, on) => { if (r.offered === undefined) r.visible = on; else r.offered = on }
        const optional = ["Night Light", "Power Mode", "Wi-Fi", "Bluetooth", "Airplane Mode",
            "Screenshot", "Record Screen", "Record with Sound", "Pick Color", "Copy Text"].map(named)
        root._check(optional.every(r => r !== null) && column.children.some(c => c.groupBreak === true),
            "quick actions has its optional rows and group breaks")
        if (optional.some(r => r === null)) return
        const was = optional.map(r => r.offered ?? r.visible)
        let sound = true
        for (let mask = 0; mask < 1024; mask++) {
            optional.forEach((r, i) => show(r, (mask & (1 << i)) !== 0))
            // with no capture tool installed their row has no height until the next frame
            const shown = column.children.filter(c => c.visible && (c.height > 0 || c.tiles !== undefined))
            const breaks = shown.map(c => c.groupBreak === true)
            const expected = (mask & 3 ? 1 : 0) + (mask & 28 ? 1 : 0) + (mask & 992 ? 1 : 0)
            if (breaks[0] || breaks[breaks.length - 1] || breaks.some((b, i) => b && breaks[i + 1])
                    || breaks.filter(b => b).length !== expected) sound = false
        }
        optional.forEach((r, i) => show(r, was[i]))
        root._check(sound, "every mix of optional quick actions draws one break between each pair of groups that show")

        // the card holds the focus as it opens; the arrows and a keybind open have to land on a row
        QuickActionsState.open = true
        const stops = [].concat(...column.children.map(r => r.tiles ?? r)).filter(r => r.label !== undefined && r.visible && r.enabled)
        actions.popupCard.focusRow(false)
        const firstHeld = stops.length > 0 && stops[0].focus
        actions.popupCard.focusRow(true)
        const lastHeld = stops.length > 1 && stops[stops.length - 1].focus && !stops[0].focus
        const power = optional[1]
        const mode = PowerProfiles.profile
        power.visible = power.available = true
        power._press()
        const listed = actions.popupCard.unfolded
        power._press()
        root._check(listed === "power" && actions.popupCard.unfolded === "" && PowerProfiles.profile === mode && !PowerProfiles.changing,
            "a click on Power Mode lists the modes, the next folds them, and neither changes the mode")
        QuickActionsState.open = false
        root._check(firstHeld && lastHeld,
            "quick actions' arrow keys reach the first and last rows from the card")
        row.Accessible.pressAction()
        row.Accessible.toggleAction()
        root._check(!row.Accessible.focusable && !triggered && Notifications.dnd === wasDnd,
            "a closing quick-actions card rejects retained accessibility actions")

        const popup = actions.popupCard
        const savedWindow = popup.win
        const savedPosition = ShellSettings.barPosition
        const viewport = root._find(popup, item => item.contentItem !== undefined && item.contentY !== undefined)
        popup.win = { width: 320, height: 300, screen: null }
        optional.forEach(r => show(r, true))
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        column.forceLayout()
        let fits = viewport !== null
        for (const position of ["top", "bottom"]) {
            ShellSettings.barPosition = position
            QuickActionsState.open = true
            fits = fits && popup.x >= 0 && popup.x + popup.width <= popup.winW
                && popup.y >= 0 && popup.y + popup.height <= popup.winH
                && viewport.interactive && viewport.contentHeight > viewport.height
            if (viewport) viewport.contentY = viewport.contentHeight - viewport.height
            QuickActionsState.open = false
        }
        root._check(fits, "large quick actions fit a short, narrow output on either bar edge and scroll when needed")
        QuickActionsState.open = true
        root._check(viewport !== null && viewport.contentY === viewport.originY,
            "reopening quick actions starts at the first row after a previous scroll")
        QuickActionsState.open = false
        popup.win = savedWindow
        ShellSettings.barPosition = savedPosition
        optional.forEach((r, i) => show(r, was[i]))
        ShellSettings.uiScale = 1

        // what Do Not Disturb held back is counted where it is switched off, and the count leads to history
        QuickActionsState.open = true
        const held = root._find(actions.popupCard, item => item.title === "Do Not Disturb" && item.badgeCount !== undefined)
        const heldWas = [Notifications.missedCount, Notifications.missedRows, MenuState.activeTab]
        Notifications._prependHistory({ id: 941, appName: "Mail", summary: "Held back", time: Date.now() })
        Notifications.missedCount = 1
        const counted = held?.badgeCount
        if (held) held.badgeActivated()
        root._check(counted === 1 && MenuState.recentActive && !QuickActionsState.open,
            "Quick Actions counts what was held back, and the count leads to notification history: " + counted)
        MenuState.close()
        MenuState.selectTab(heldWas[2])
        Notifications.clearHistory()
        Notifications.missedCount = heldWas[0]
        Notifications.missedRows = heldWas[1]

        ShellSettings.dndSchedule = true
        QuickActionsState.open = true
        const pause = root._find(actions.popupCard, item => item.label === "Pause quiet hours")
        if (pause) pause.Accessible.pressAction()
        root._check(pause?.visible && pause.label === "Resume quiet hours" && !Notifications.effectiveDnd,
            "pausing the schedule from Quick Actions lets popups through")
        row.Accessible.toggleAction()
        root._check(Notifications.dnd && Notifications.effectiveDnd && Notifications.quietHoursPaused,
            "the manual toggle still holds popups while the schedule is paused")
        row.Accessible.toggleAction()
        if (pause) pause.Accessible.pressAction()
        root._check(pause?.label === "Pause quiet hours" && Notifications.effectiveDnd,
            "resuming quiet hours restores the current schedule immediately")
        if (pause) pause.Accessible.pressAction()
        const dateWas = DateTime.currentDate
        let dndChanges = 0
        const countDnd = () => { dndChanges++ }
        Notifications.effectiveDndChanged.connect(countDnd)
        DateTime.currentDate = new Date(Notifications.dndEndAtHour(Date.now(), ShellSettings.dndTo))
        Notifications.effectiveDndChanged.disconnect(countDnd)
        root._check(!Notifications.inQuietHours && !Notifications.effectiveDnd && dndChanges === 0,
            "reaching the end of a paused period keeps popups active without a new DND transition")
        DateTime.currentDate = dateWas
        if (pause) pause.Accessible.pressAction()
        DateTime.currentDate = new Date(dateWas.getFullYear(), dateWas.getMonth(), dateWas.getDate() + 1, dateWas.getHours())
        root._check(!Notifications.quietHoursPaused && Notifications.effectiveDnd,
            "a later quiet interval still holds popups after sleeping through the end of the pause")
        DateTime.currentDate = dateWas
        QuickActionsState.open = false
        // the Notifications page's band pauses them too, as Do Not Disturb's turns it off
        if (Notifications.quietHoursPaused) Notifications.toggleQuietHoursPause()
        const menuPanel = menu.popupCard
        const tabWas = MenuState.activeTab
        MenuState.selectTab(MenuState.recentTab)
        MenuState.open = true
        let bandPause = null
        for (let i = 0; i < 300 && menuPanel && !bandPause; i++) {
            bandPause = root._find(menuPanel, node => node.Accessible.name === "Pause Quiet hours" && node.Accessible.focusable)
            if (!bandPause) input.wait(10)
        }
        if (bandPause) bandPause.Accessible.pressAction()
        root._check(bandPause !== null && Notifications.quietHoursPaused && !Notifications.effectiveDnd,
            "the Notifications page's quiet hours band pauses them")
        if (Notifications.quietHoursPaused) Notifications.toggleQuietHoursPause()
        MenuState.open = false
        MenuState.selectTab(tabWas)
        ShellSettings.dndSchedule = false

        const awake = named("Keep Awake")
        const awakeSwitch = awake && root._find(awake, item => item !== awake && item.Accessible.name === "Keep Awake")
        root._check(awakeSwitch !== null, "Keep Awake has a switch of its own")
        if (!awakeSwitch) return
        const awakeWas = Idle.keepAwake, untilWas = Idle.keepAwakeUntil
        Idle.setKeepAwake(false, 0)
        QuickActionsState.open = true
        root._check(awake.Accessible.role === Accessible.Button && awakeSwitch.Accessible.role === Accessible.CheckBox
                && awakeSwitch.Accessible.focusable, "a row with a list is a button, and its switch the check box")
        awake.Accessible.pressAction()
        const oneHour = root._find(column, item => item.label === "For 1 hour" && item.accessiblePrefix === "Keep Awake")
        const twoHours = root._find(column, item => item.label === "For 2 hours" && item.accessiblePrefix === "Keep Awake")
        root._check(oneHour?.Accessible.focusable && twoHours?.Accessible.focusable && !Idle.keepAwake,
            "opening the duration choices leaves the hold off")
        if (oneHour) oneHour.Accessible.pressAction()
        root._check(Idle.keepAwake && Idle.keepAwakeUntil >= Date.now() + 3599000 && !oneHour?.Accessible.focusable,
            "choosing one hour starts a timed hold and closes the choices")
        awake.Accessible.pressAction()
        if (twoHours) twoHours.Accessible.pressAction()
        root._check(Idle.keepAwakeUntil >= Date.now() + 7199000 && !twoHours?.Accessible.focusable,
            "choosing two hours replaces the deadline")
        awake.Accessible.pressAction()
        actions.escapePressed()
        root._check(QuickActionsState.open && !oneHour?.Accessible.focusable && Idle.keepAwake && awake.focus,
            "Escape closes just the duration choices, keeps the hold and leaves the keyboard on the row")
        awakeSwitch.Accessible.pressAction()
        root._check(!Idle.keepAwake && Idle.keepAwakeUntil === 0, "the switch ends a timed hold")

        const dndWas = Notifications.dnd, dndUntilWas = Notifications.dndUntil
        awake.Accessible.pressAction()
        row.Accessible.pressAction()
        const dndHour = root._find(column, item => item.label === "For 1 hour" && item.accessiblePrefix === "Do Not Disturb")
        root._check(dndHour?.Accessible.focusable && !oneHour?.Accessible.focusable && !Notifications.dnd,
            "Do Not Disturb unfolds its own durations and folds Keep Awake's")
        if (dndHour) dndHour.Accessible.pressAction()
        root._check(Notifications.dnd && Notifications.dndUntil >= Date.now() + 3590000 && !dndHour?.Accessible.focusable,
            "an hour of Do Not Disturb starts from quick actions and closes the choices")
        Notifications.setDnd(dndWas, dndUntilWas)
        QuickActionsState.open = false
        Idle.setKeepAwake(awakeWas, untilWas)
    }

    function _checkTray(): void {
        ShellSettings.trayWidget = true
        ShellSettings.trayHidden = ""
        ShellSettings.reduceMotion = true
        TrayMenuState.toggleAt(100, root.targetScreen, null, null, traySource)
        const hideRow = root._find(tray.popupCard,
            item => item.trayId === traySource.id && typeof item.hide === "function")
        root._check(hideRow !== null && hideRow.enabled,
            "a menu-less app has its own enabled hide action")
        const baseWidth = tray.menuWidth
        const baseHeight = hideRow ? hideRow.height : 0
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        root._check(tray.menuWidth > baseWidth && hideRow && hideRow.height > baseHeight,
            "tray menus and their click targets grow with interface scaling")
        const trayWindow = tray.popupCard.win
        tray.popupCard.win = { screen: null, width: 320, height: 640 }
        root._check(tray.fitWidth([{ naturalWidth: 900 }]) + 2 * tray.popupCard.pad + 2 * tray.popupCard._minX <= 320,
            "a long tray entry at the largest scale keeps the menu inside a narrow output")
        tray.popupCard.win = trayWindow
        ShellSettings.uiScale = 1

        let triggered = 0
        const action = { triggered: function() { triggered++ } }
        tray._activateEntry({ on: false, sub: false, modelData: action })
        root._check(triggered === 0 && TrayMenuState.open,
            "disabled tray menu entries cannot trigger or close the menu")
        let opened = true
        tray._activateEntry({ on: true, sub: true,
            _openFlyout: function() { opened = true } })
        root._check(opened && TrayMenuState.open && triggered === 0,
            "clicking a submenu already opened by hover keeps that branch open")
        tray._activateEntry({ on: true, sub: false, modelData: action })
        root._check(triggered === 1 && !TrayMenuState.open,
            "a leaf tray action triggers exactly once and closes the menu")
        if (hideRow) hideRow.hide()
        tray._activateEntry({ on: true, sub: false, modelData: action })
        root._check(triggered === 1 && !ShellSettings.trayItemHidden(traySource.id),
            "a closed tray popup cannot trigger its fading actions")
        TrayMenuState.toggleAt(100, root.targetScreen, null, null, traySource)
        if (hideRow) hideRow.hide()
        root._check(!TrayMenuState.open && ShellSettings.trayItemHidden(traySource.id),
            "the hide action hides only its tray app and closes the popup")
        ShellSettings.trayHidden = ""

        TrayMenuState.toggleAt(100, root.targetScreen, null, null, traySource)
        TrayMenuState.toggleAt(100, root.targetScreen, null, null, anonymousTraySource)
        root._check(hideRow && !hideRow.visible && hideRow.trayId.length === 0,
            "switching to an app without an ID clears the previous app's hide action")
        if (hideRow) hideRow.hide()
        root._check(TrayMenuState.open && !ShellSettings.trayItemHidden(traySource.id),
            "an anonymous app cannot hide the previous tray app")

        TrayMenuState.toggleAt(100, root.targetScreen, null, null, traySource)
        TrayMenuState.toggleAt(100, root.targetScreen, null, null, null)
        root._check(hideRow && !hideRow.visible && hideRow.trayId.length === 0,
            "opening without a source clears any latched hide action")
        if (hideRow) hideRow.hide()
        root._check(TrayMenuState.open && !ShellSettings.trayItemHidden(traySource.id),
            "a source-less popup cannot hide the previous tray app")
        TrayMenuState.close()
    }

    // the oversized MouseArea a popup keeps for clicks hyprland routes to its exclusive-focus window
    function _offMonitorCatcher(scope): var {
        return root._find(scope, item => item.pressAndHoldInterval !== undefined
            && item.acceptedButtons !== undefined && item.width > 20000)
    }

    function _catchesEveryButton(area): bool {
        return (area.acceptedButtons & Qt.LeftButton) !== 0
            && (area.acceptedButtons & Qt.RightButton) !== 0
            && (area.acceptedButtons & Qt.MiddleButton) !== 0
    }

    // an unclaimed right press at a window's origin segfaults inside Qt, so reaching the
    // check at all is the result: without the guard this probe never prints its sentinel
    function _checkOriginRightClick(): void {
        // a login session's display is the desktop in use, where mapping the bar squeezes its windows; nested runs cover this
        if (String(Quickshell.env("XDG_SESSION_ID") || "").length > 0) return
        let clicked = 0
        for (const surface of [bar, notificationPopups, calendar.cardWindow]) {
            if (!surface) continue
            surface.visible = true
            // the compositor sizes a window in its own time, and a real press needs a real window
            for (let i = 0; i < 100 && surface.contentItem.width < 1; i++) input.wait(20)
            input.wait(120)
            if (surface.contentItem.width < 1 || surface.contentItem.height < 1) {
                surface.visible = false
                continue
            }
            clicked++
            input.mousePress(surface.contentItem, 0, 0, Qt.RightButton)
            input.mouseRelease(surface.contentItem, 0, 0, Qt.RightButton)
            input.wait(20)
            root._check(surface.backingWindowVisible, "a right click at a window's origin leaves the shell running")
            surface.visible = false
        }
        // a nested niri never sizes a layer surface in this harness, which only leaves it unclicked
        root._check(clicked > 0 || Compositor.backend === "niri", "the origin right click reached at least one sized window")
        // the facade forwards what each backend declares, and the generic one claims none of Hyprland's or niri's
        const caps = Compositor.caps
        root._check(Compositor.backend === "hyprland"
                ? caps.readsBinds && caps.hyprTools && Compositor.hasSpecialWorkspaces && Compositor.sharingSupported
                : Compositor.backend !== "wayland" || caps.unconfirmedLock && Compositor.perOutputWorkspaceIds
                    && !caps.hyprTools && !caps.readsBinds && !caps.screenshotEvents && !Compositor.overviewIsLive
                    && !Compositor.sharingSupported && Compositor.exitCommand.length === 0 && !Session.canLockSleep,
            "each backend's capabilities reach the facade, " + Compositor.backend + ": " + JSON.stringify(caps))
    }

    // a pill's dropdown builds its own kind's rows and no other's, so a brightness dropdown never scans for Wi-Fi
    function _checkControlDropdown(): void {
        const card = root.control ? root.control.popupCard : null
        const rows = kind => {
            ControlPopupState.kind = kind
            ControlPopupState.open = true
            const titles = []
            root._find(card, item => { if (item.showSwitch !== undefined && item.title) titles.push(item.title); return false })
            const wifiList = root._find(card, item => item._networks !== undefined)
            ControlPopupState.open = false
            return { titles: titles, wifiList: wifiList !== null }
        }
        const network = card ? rows("network") : null
        const bt = card ? rows("bt") : null
        const light = card ? rows("brightness") : null
        root._check(card !== null && ["Ethernet", "Wi-Fi", "Sign in to this network", "VPN"].every(t => network.titles.includes(t))
                && !network.titles.includes("Bluetooth") && bt.titles.join() === "Bluetooth"
                && light.titles.join() === "Night Light",
            "the network, Bluetooth and brightness dropdowns each build their own rows and none of another's")
        root._check(card !== null && network.wifiList && !bt.wifiList && !light.wifiList,
            "only the network dropdown builds a Wi-Fi list")
        ControlPopupState.kind = "brightness"
        ControlPopupState.open = true
        const lightCard = card ? root._find(card, item => item.nightOpen !== undefined) : null
        if (lightCard) lightCard.nightOpen = true
        root.control.escapePressed()
        const steppedBack = ControlPopupState.open && lightCard !== null && !lightCard.nightOpen
        root.control.escapePressed()
        root._check(steppedBack && !ControlPopupState.open,
            "Escape in a dropdown folds what the user unfolded first, then closes the dropdown")
        ControlPopupState.kind = "network"
    }

    function _checkDismissal(): void {
        const fitted = [
            { name: "calendar", popup: calendar, state: CalendarState },
            { name: "quick actions", popup: actions, state: QuickActionsState },
            { name: "control dropdown", popup: root.control, state: ControlPopupState },
            { name: "tray menu", popup: tray, state: TrayMenuState }
        ]
        for (const f of fitted) {
            const card = f.popup.popupCard
            const stage = card.parent
            const catcher = root._offMonitorCatcher(stage)
            const origin = catcher ? catcher.mapToItem(stage, 0, 0) : Qt.point(0, 0)
            root._check(catcher !== null && origin.x < -10000 && origin.y < -10000
                    && catcher.width > stage.width + 20000 && catcher.height > stage.height + 20000
                    && root._catchesEveryButton(catcher),
                f.name + " catches clicks of every button, also those offset onto another monitor")
            f.state.open = true
            const centre = Qt.point(card.x + card.width / 2, card.y + card.height / 2)
            f.popup._closeIfOutside(centre)
            root._check(f.state.open && !f.popup._outsideCard(centre),
                "a click on the " + f.name + " card keeps it open")
            const hit = f.popup.cardWindow.mask ? f.popup.cardWindow.mask.item : null
            root._check(hit !== null && hit !== card && hit.transform.length === 0
                    && hit.x === card.x && hit.y === card.y
                    && hit.width === card.width && hit.height === card.height,
                "the " + f.name + " window takes clicks across the card's resting box, not a mask frozen mid-open")
            f.popup._closeIfOutside(Qt.point(-5000, 40))
            root._check(!f.state.open, "a click on another monitor closes " + f.name)

            const position = ShellSettings.barPosition
            ShellSettings.barPosition = "top"
            f.state.open = true
            const topGap = card.y
            ShellSettings.barPosition = "bottom"
            const bottomGap = card.winH - card.height - card.y
            root._check(f.state.open && topGap > 0 && Math.abs(topGap - bottomGap) < 4,
                "the open " + f.name + " card follows the bar to the bottom")
            f.state.close()
            ShellSettings.barPosition = position

            const sub = f.popup.mask ? f.popup.mask.regions[0] : null
            const r = bar.inputRect
            root._check(f.popup._bar === bar && !!sub && sub.intersection === Intersection.Subtract && r.width > 0 && r.height > 0
                    && sub.x === r.x && sub.y === r.y && sub.width === r.width && sub.height === r.height,
                "the " + f.name + " outside catcher leaves the bar its clicks")

            const grab = f.popup._grab
            const grabbed = Compositor.popupGrab !== null
            root._check(grabbed === (Compositor.backend === "hyprland")
                    && f.popup.anchors.right === !grabbed && f.popup.anchors.bottom === !grabbed
                    && (grab !== null) === grabbed,
                f.name + " covers the screen to catch outside clicks only off hyprland, which has a focus grab instead")
            if (grab) {
                // each step below is a first open: the probe runs them back to back, which would read as a reopen
                // over the card the step before closed
                grab._closedAt = 0
                grab._reopenedAt = 0
                f.state.open = true
                root._check(grab.windows.length === 1 + OverlayCoordinator.bars.length && grab.windows[0] === f.popup.cardWindow
                        && OverlayCoordinator.bars.includes(bar) && grab.windows.includes(bar),
                    "the " + f.name + " focus grab keeps the pointer for the card window and every bar")
                grab.cleared()
                root._check(!f.state.open, "a cleared focus grab closes " + f.name)
                // a toggle pressed fast reopens over the fading card, and Hyprland clears that grab with no input at all
                f.state.open = true
                grab.cleared()
                const reopenKept = f.state.open
                grab._reopenedAt = Date.now() - 1000
                grab.cleared()
                root._check(reopenKept && !f.state.open,
                    "a grab Hyprland clears as " + f.name + " reopens over its fading card is taken again, and a later click outside still closes it")
                // another popup giving way to this one leaves the pointer, which Hyprland reports as a cleared grab
                grab._closedAt = 0
                grab._reopenedAt = 0
                f.state.open = true
                OverlayCoordinator._handOver()
                grab.cleared()
                const kept = f.state.open
                grab.cleared()
                grab.cleared()
                grab.cleared()
                const capped = !f.state.open
                OverlayCoordinator.handingOver = false
                root._check(kept && capped,
                    "a grab cleared while another popup hands over to " + f.name + " is taken again, three times at most")
                // a bar flip moves the card from under the pointer: the click landing there is the tap guard's to swallow
                grab._closedAt = 0
                grab._reopenedAt = 0
                f.state.open = true
                const guard = f.popup.data.find(o => o && o.ignoring !== undefined && o.open !== undefined)
                if (guard) guard.ignoring = true
                grab.cleared()
                const guarded = f.state.open && f.popup.ignoringTaps
                if (guard) guard.ignoring = false
                grab.cleared()
                root._check(!!guard && guarded && !f.state.open,
                    "a click a bar flip lands outside " + f.name + " is swallowed with a grab too, and the next one closes it")
            }
        }
    }

    // with a popup open a click on the bar reaches the pill under it: one that opens another popup leaves that one open,
    // one that opens nothing closes what was open, and a double click's second press closes nothing
    function _checkBarClicks(): void {
        const click = (between) => {
            OverlayCoordinator.barPressed()
            if (between) between()
            OverlayCoordinator.barReleased()
            input.wait(30)
        }
        CalendarState.open = true
        click()
        const repeatKept = CalendarState.open
        OverlayCoordinator._openedAt = 0
        click()
        root._check(repeatKept && !CalendarState.open, "a bar click that opens nothing closes the open popup, not a double click's second")
        CalendarState.open = true
        OverlayCoordinator._openedAt = 0
        click(() => ControlPopupState.toggleAt("volume", null, root.targetScreen))
        root._check(ControlPopupState.open && ControlPopupState.kind === "volume" && !CalendarState.open,
            "a bar click on another pill opens its popup in place of the open one")
        OverlayCoordinator._openedAt = 0
        click(() => ControlPopupState.toggleAt("network", null, root.targetScreen))
        root._check(ControlPopupState.open && ControlPopupState.kind === "network",
            "a bar click on another pill of the same dropdown switches it")
        OverlayCoordinator.closeAll()
        click()
        root._check(!OverlayCoordinator.anyOpen, "a bar click with nothing open opens nothing")
        // the probe's own bar is never mapped, so its zones have no width: one zone of a known size stands in
        const tap = Qt.createComponent("../modules/bar/EmptyBarTap.qml").createObject(menu.contentItem,
            { width: 400, height: 30, screen: root.targetScreen, zones: [] })
        const zone = Qt.createQmlObject("import QtQuick; Item { x: 20; width: 100; height: 30 }", tap)
        tap.zones = [zone]
        tap.openAt(Qt.point(60, 15))
        const onWidget = MenuState.open
        const gap = Qt.point(300, 15)
        tap.openAt(gap)
        root._check(!onWidget && MenuState.open && MenuState.activeTab === MenuState.settingsTab
                && MenuState.settingsSection === "surface",
            "a right-click beside the bar's widgets opens the bar's settings, one on a widget does not")
        MenuState.close()
        CalendarState.open = true
        tap.openAt(gap)
        root._check(!MenuState.open, "with a popup open that right-click only closes it")
        OverlayCoordinator.closeAll()
        tap.destroy()
    }

    Component {
        id: fakeSubmenu
        Item {
            id: fake
            property bool opened: true
            readonly property bool popupSurface: opened
            readonly property Region blurShape: Region { item: fake }
        }
    }

    // submenus sit beside the card in the fitted strip, so the strip must reach them and a click on one is not outside
    function _checkTraySubmenus(): void {
        ShellSettings.reduceMotion = true
        const card = tray.popupCard
        const winW = card.winW
        const step = tray.menuWidth + 12
        let covered = 0
        for (const anchorX of [0, winW * 0.25, winW * 0.5, winW * 0.75, winW - 200, winW]) {
            TrayMenuState.toggleAt(anchorX, root.targetScreen, null, null, traySource)
            const l1 = Metrics.flyoutX(card.x + card.pad, tray.menuWidth, step, winW, false)
            const l2 = Metrics.flyoutX(l1 + 6, tray.menuWidth, step, winW, l1 < card.x)
            const lo = Math.min(l1, l2), hi = Math.max(l1, l2) + step
            if (card.placementSpan.x - tray.reachLeft <= lo
                    && card.placementSpan.y + card.targetWidth + tray.reachRight >= hi) covered++
            TrayMenuState.close()
        }
        root._check(covered === 6, "the tray strip keeps room for two submenu levels wherever the card sits")

        TrayMenuState.toggleAt(winW - 200, root.targetScreen, null, null, traySource)
        const sub = fakeSubmenu.createObject(tray.stage, { x: 40, y: card.y, width: step, height: 120 })
        const inside = Qt.point(sub.x + 10, sub.y + 10)
        tray._closeIfOutside(inside)
        root._check(TrayMenuState.open && !tray._outsideCard(inside) && tray._surfaceOpen,
            "a click on an open submenu keeps the tray menu open")
        root._check(card.placementSpan.x - tray.reachLeft <= sub.x,
            "the tray strip grows to reach a submenu past its two reserved levels")
        root._check(tray._surfaceBlurShapes.indexOf(sub.blurShape) >= 0,
            "a submenu's own blur shape joins the tray card's blur region")
        sub.opened = false
        sub.visible = false
        root._check(card.placementSpan.x - tray.reachLeft <= 40,
            "the tray strip keeps its width while the menu stays open after a deeper submenu fades")
        tray._closeIfOutside(inside)
        root._check(!TrayMenuState.open && !tray._surfaceOpen,
            "a click where a submenu has closed closes the tray menu")
        sub.destroy()

        TrayMenuState.toggleAt(winW / 2, root.targetScreen, null, null, traySource)
        root._check(tray.shown, "an open tray menu reports itself shown")
        tray._heldLeft = 37
        TrayMenuState.close()
        root._check(!tray.shown && tray._heldLeft === 0,
            "a closed tray menu stops being shown and forgets its held submenu room")
    }

    // editing the bar from inside a popup must not drag the popup away from the control being edited
    function _checkHoldsPlace(): void {
        ShellSettings.reduceMotion = true
        const card = tray.popupCard
        const saved = [ShellSettings.barFloating, ShellSettings.barWidth]
        ShellSettings.barFloating = true
        ShellSettings.barWidth = 0.6
        TrayMenuState.toggleAt(card.winW * 0.25, root.targetScreen, null, null, traySource)
        // until settled the card follows its anchor by design; a fixed wait read it unsettled under a loaded check.sh
        for (let i = 0; i < 40 && !card._placementSettled; i++) input.wait(50)
        const placed = card.x
        ShellSettings.barWidth = 0.9
        TrayMenuState.anchorX = card.winW * 0.35
        input.wait(50)
        root._check(TrayMenuState.open && card.x === placed,
            "an open card holds still while the bar's width and its anchor move (" + placed + " -> " + card.x
                + (TrayMenuState.open ? "" : ", the menu was closed from outside") + (card._placementSettled ? "" : ", unsettled") + ")")
        TrayMenuState.close()
        TrayMenuState.toggleAt(card.winW * 0.35, root.targetScreen, null, null, traySource)
        input.wait(50)
        root._check(card.x === Metrics.snap4(card._targetX()) && card.x !== placed,
            "reopening places the card for the bar and anchor as they are now")
        TrayMenuState.close()
        ShellSettings.barFloating = saved[0]
        ShellSettings.barWidth = saved[1]
    }

    function _checkReplyFocus(): void {
        const popups = notificationPopups
        const focus = () => popups.WlrLayershell.keyboardFocus
        const owner = name => ({
            name: name, cancelled: 0,
            cancelReply: function() { this.cancelled++; popups._setReplyFocus(this, false) },
            focusReplyInput: function() {}
        })
        const first = owner("first")
        const second = owner("second")
        root._check(focus() === WlrKeyboardFocus.None, "notifications take no keys without a reply")
        popups._setReplyFocus(first, true)
        root._check(focus() === WlrKeyboardFocus.Exclusive,
            "starting a reply takes the keys at once, without waiting for the pointer to move")
        popups._setReplyFocus(second, true)
        const grab = (popups.contentItem.data || []).find(o => o && o.interval === 200 && o.running === true)
        root._check(first.cancelled === 1 && focus() === WlrKeyboardFocus.Exclusive && grab !== undefined,
            "a second reply cancels the first and takes the keys again")
        if (grab) grab.stop()
        root._check(focus() === WlrKeyboardFocus.OnDemand,
            "after the grab a reply is on demand, so clicking another window still works")
        popups._setReplyFocus(first, false)
        root._check(focus() === WlrKeyboardFocus.OnDemand,
            "a cancelled reply cannot release the keys of the reply that replaced it")
        popups._setReplyFocus(second, false)
        root._check(focus() === WlrKeyboardFocus.None, "closing the reply hands the keys back")
    }

    function _checkPopupOpacity(): void {
        const saved = [ShellSettings.popupMatchBarOpacity, ShellSettings.barOpacity,
            ShellSettings.surfaceBlur, ShellSettings.reduceMotion, ShellSettings.osdEnabled,
            ShellSettings.osdBarIntegrated]
        ShellSettings.reduceMotion = true
        ShellSettings.osdEnabled = true
        ShellSettings.osdBarIntegrated = false
        ShellSettings.barOpacity = 0.74
        ShellSettings.surfaceBlur = true
        ShellSettings.popupMatchBarOpacity = false
        // Populate the model before the service's startup guard has elapsed.
        OsdBarState._upsertEntry("volume", "󰕾", 0.48, "48%", false, Theme.accent)
        OsdBarState._upsertEntry("temp", "󰔏", 0, "72°", false, Theme.warning)
        root._checkPopupOpacityEntries()
        root._checkOsdScale()
        ShellSettings.popupMatchBarOpacity = true
        root._checkPopupOpacityEntries()
        ShellSettings.barOpacity = 0.25
        root._checkPopupOpacityEntries()
        ShellSettings.surfaceBlur = false
        root._checkPopupOpacityEntries()
        OsdBarState._clearEntries()
        ShellSettings.popupMatchBarOpacity = saved[0]
        ShellSettings.barOpacity = saved[1]
        ShellSettings.surfaceBlur = saved[2]
        ShellSettings.reduceMotion = saved[3]
        ShellSettings.osdEnabled = saved[4]
        ShellSettings.osdBarIntegrated = saved[5]
    }

    function _checkOsdScale(): void {
        const entry = root._find(osd.contentItem, item => item.kind === "volume" && item.pillW !== undefined)
        root._check(entry !== null, "the volume OSD is available to the scale probe")
        if (!entry) return
        const base = entry.pillW
        root._check(base % 8 === 0 && entry.wantedW <= base, "the OSD keeps its 1.0 frame at UI scale 1")
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        root._check(entry.pillW > base && entry.pillW % 8 === 0 && entry.wantedW <= entry.pillW,
            "the OSD pill grows with the type")
        ShellSettings.uiScale = 1
        root._check(entry.pillW === base, "the OSD returns to its 1.0 frame")
        // a tall panel on a short screen, starting a little under the pill, then under it
        const cardWas = OverlayCoordinator.cardOwner
        const placeUnder = air => {
            const y = osd._edgeY + 8 + entry.pillH + air
            shortScreenCard.cardBox = Qt.rect(0, y, osd.targetScreen.width, osd.targetScreen.height - y)
            OverlayCoordinator.cardOwner = shortScreenCard
            return osd._freePlace
        }
        root._check(placeUnder(6) === "top" && placeUnder(-6) === "bottom",
            "the OSD keeps its place over a panel that leaves the pill itself room")
        OverlayCoordinator.cardOwner = cardWas
        const unmutedLabel = entry.label
        const bar = root._find(entry, item => item.valueText !== undefined && item.tint !== undefined)
        for (const [name, shown] of [["", "Volume"], ["Speakers · ", "Speakers"]]) {
            OsdBarState._setEntryProperty("volume", "label", name + "48%")
            const unmuted = entry.pillW
            const said = bar !== null && bar.label === shown && bar.valueText === "48%"
            OsdBarState._setEntryProperty("volume", "muted", true)
            OsdBarState._setEntryProperty("volume", "label", name + "Muted")
            root._check(said && entry.pillW === unmuted && bar.muted && bar.label === shown && bar.valueText === "Muted",
                "the OSD names " + shown + " beside its level, and muting it moves nothing")
            OsdBarState._setEntryProperty("volume", "muted", false)
        }
        OsdBarState._setEntryProperty("volume", "label", unmutedLabel)

        // a longer device label widens the pill on the card's glide, not in one frame
        const glideMotionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        const pill = root._find(entry, item => item.parent === entry && item.transform && item.transform.length > 0)
        OsdBarState._setEntryProperty("volume", "label", "48%")
        input.wait(Motion.medium)
        const narrowPill = entry.pillW
        OsdBarState._setEntryProperty("volume", "label", "A much longer output name · 48%")
        const gliding = pill !== null && entry.pillW > narrowPill && pill.width === entry.width && pill.width < entry.pillW
        input.wait(Motion.medium + 60)
        root._check(gliding && pill.width === entry.pillW,
            "a longer OSD label widens the drawn pill on the card's glide and settles at its full width")
        OsdBarState._setEntryProperty("volume", "label", unmutedLabel)
        ShellSettings.reduceMotion = glideMotionWas

        const savedWidth = osd.implicitWidth
        const savedLabel = entry.label
        osd.implicitWidth = 288
        ShellSettings.uiScale = ShellSettings.schemaFor("uiScale").max
        for (const muted of [false, true]) {
            const levelText = muted ? "Muted" : "48%"
            OsdBarState._setEntryProperty("volume", "muted", muted)
            OsdBarState._setEntryProperty("volume", "label", "USB headset with a long device name · " + levelText)
            const name = root._find(bar, item => item.text === "USB headset with a long device name")
            const number = root._find(bar, item => item.text === levelText)
            root._check(entry.pillW <= osd.implicitWidth - 32 && name !== null && number !== null && name.truncated
                    && !number.truncated && name.x + name.width <= number.x && number.x + number.width <= bar.width
                    && entry.Accessible.name === entry.label,
                "a floating volume OSD fits a narrow output and keeps " + levelText + " and the full accessible label")
        }
        OsdBarState._setEntryProperty("volume", "muted", false)
        OsdBarState._setEntryProperty("volume", "label", savedLabel)
        ShellSettings.uiScale = 1
        osd.implicitWidth = savedWidth
    }

    function _checkPopupOpacityEntries(): void {
        for (const kind of ["volume", "temp"]) {
            const entry = root._find(osd.contentItem,
                item => item.kind === kind && item.blurShape !== undefined)
            root._check(entry !== null, kind + " OSD is available to the opacity probe")
            if (!entry) continue
            entry._op = 1
            const fill = root._find(entry, item => item.color !== undefined
                && item._outlineColor !== undefined)
            root._check(fill !== null && Qt.colorEqual(fill.color, Theme.popup),
                kind + " OSD uses the popup fill and effective opacity")
            root._check((entry.blurItem !== null) === (Theme.frosted && Theme.popup.a < 1),
                kind + " OSD blurs exactly when its popup fill is translucent")
        }
    }

    function _checkSideBarCenter(): void {
        const positionWas = ShellSettings.barPosition
        ShellSettings.barPosition = "left"
        const sideBar = sideBarFactory.createObject(root)
        const zones = root._find(sideBar.contentItem, item => item.minimumLength !== undefined)
        const [top, middle, bottom] = zones.children.filter(item => item.orderKeys !== undefined)
        zones.parent.height = 328
        middle.height = 60
        for (const [topHeight, bottomHeight] of [[176, 68], [68, 176]]) {
            top.height = topHeight
            bottom.height = bottomHeight
            root._check(middle.y >= top.y + top.height + zones.pad
                    && middle.y + middle.height <= bottom.y - zones.pad,
                "a short side bar keeps the center clear of its loaded end zones")
        }
        zones.parent.height = 640
        root._check(middle.y === (zones.height - middle.height) / 2,
            "a side bar with room centers its middle zone on the screen")
        const gapWas = ShellSettings.barCenterInGap
        ShellSettings.barCenterInGap = true
        const above = middle.y - (top.y + top.height), below = bottom.y - (middle.y + middle.height)
        root._check(Math.abs(above - below) <= 1, "Center in the free space leaves the same room over and under the middle zone")
        ShellSettings.barCenterInGap = gapWas
        const cardsWas = ShellSettings.notifPosition, screenW = root.targetScreen.width
        const off = [["left", "top-left"], ["right", "top-right"]].map(([edge, place]) => {
            ShellSettings.barPosition = edge
            ShellSettings.notifPosition = place
            const cards = notificationPopups.inputRect
            return (edge === "left" ? cards.x : screenW - cards.x - cards.width) - Metrics.snap4Up(calendar.popupCard._edgeY)
        })
        root._check(off[0] === 0 && off[1] === 0, "notifications stand as far from a side bar as its popups do: " + off)
        ShellSettings.notifPosition = cardsWas
        sideBar.destroy()
        ShellSettings.barPosition = positionWas
    }

    function _checkBarFeedbackEdges(): void {
        const keys = ["barPosition", "reduceMotion", "underlineGlow", "mediaVisualizerPosition"]
        const saved = keys.map(key => ShellSettings[key])
        ShellSettings.reduceMotion = true
        ShellSettings.mediaVisualizerPosition = "underline"
        const sideBar = sideBarFactory.createObject(root)
        for (const [edge, edgeX, edgeY] of [["top", 280, 36], ["bottom", 280, 0],
                ["left", 36, 280], ["right", 0, 280]]) {
            ShellSettings.barPosition = edge
            ShellSettings.underlineGlow = false
            const window = Metrics.barVertical ? sideBar : bar
            const effects = root._find(window.contentItem, item => item.innerRadius !== undefined
                && item.wrapRadius !== undefined)
            if (!effects) {
                root._check(false, "the " + edge + " bar provides edge feedback")
                continue
            }
            effects.anchors.fill = null
            effects.width = Metrics.barVertical ? 36 : 560
            effects.height = Metrics.barVertical ? 560 : 36
            const onInnerEdge = item => {
                if (!item) return false
                const tip = item.mapToItem(effects, item.width / 2, item.height)
                const start = item.mapToItem(effects, 0, item.height)
                return Math.abs(tip.x - edgeX) < 0.1 && Math.abs(tip.y - edgeY) < 0.1
                    && (Metrics.barVertical ? start.y < tip.y : start.x < tip.x)
            }
            input.wait(10)
            const spectrum = root._find(effects, item => item.rimRadius !== undefined && item.duck !== undefined)
            root._check(onInnerEdge(spectrum),
                "the " + edge + " bar can draw its spectrum on the desktop-facing edge with reactive glow off")

            ShellSettings.underlineGlow = true
            input.wait(10)
            const glow = root._find(effects, item => item.eventGlow !== undefined)
            root._check(onInnerEdge(glow),
                "the " + edge + " bar draws reactive glow and the spectrum in the same orientation")
        }
        sideBar.destroy()
        keys.forEach((key, index) => ShellSettings[key] = saved[index])
    }

    function _run(): void {
        root._checkCalendar()
        root._checkCalendarFirstOpen()
        root._checkCalendarDays()
        root._checkCalendarMissed()
        root._checkActions()
        root._checkTray()
        root._checkControlDropdown()
        // Check the bar mask before mapping it. A nested niri without a render node can leave the bar at zero height.
        root._checkDismissal()
        root._checkOriginRightClick()
        root._checkBarClicks()
        root._checkTraySubmenus()
        root._checkHoldsPlace()
        root._checkReplyFocus()
        root._checkPopupOpacity()
        root._checkResponsiveHistory()
        root._checkHistoryLeads()
        root._checkShortPowerRail()
        root._checkPowerKey()
        root._checkReopenDuringFade()
        root._checkSideBarCenter()
        root._checkBarFeedbackEdges()
        // last: it leaves the quick actions above mid-motion
        root._checkQuickActionsFade()
        console.warn("PROBE-POPUP-INTERACTIONS checked " + root._checks + " behaviors")
    }

    // the checks set the time by hand: a real minute that turned in the middle of one put today's own date back
    Component.onCompleted: { DateTime.wanted = false; Qt.callLater(root._run) }
}
