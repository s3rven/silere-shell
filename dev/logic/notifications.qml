pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire as Pw
import Quickshell.Services.Notifications
import "config"
import "services/KeybindList.js" as KeybindList
import "services"
import "modules/common"
import "modules/bar/widgets"
import "modules/menu/controls"
import "modules/menu/settings"
import "modules/notifications"
import "services/NotificationHistory.js" as NotificationHistory

// Notifications: cards, the stack, history and the OSD.
LogicProbe {
    id: root

    checks: [
        root._checkNotificationKeyboard,
        root._checkNotificationKeyVerbs,
        root._checkOsdLifetime,
        root._checkOsdProfileHold,
        root._checkBrightnessOsdUnattended,
        root._checkOsdOverHome,
        root._checkOsdAnswersKeys,
        root._checkOsdContextAndWarnings,
        root._checkStackTags,
        root._checkThreadFolding,
        root._checksNotificationHistory,
        root._checksKeyboardNavigationAndAlerts,
        root._checksNotificationStatePruning,
        root._checksNotificationTitlesIconsAndLimit
    ]
    waits: [
        root._startHistoryRetentionProbe,
        root._startHistoryPageProbe,
        root._startHistoryPersistenceProbe,
        root._startNotificationTimingProbe
    ]

    Component {
        id: listKeyboardWindowFactory
        Window {
            id: fixture
            visible: true
            width: 320; height: 220
            property alias list: list
            property alias input: input
            property alias outside: outside
            property bool onlyFirst: false
            property var entries: [
                {label: "First", enabled: true}, {label: "Disabled", enabled: false},
                {label: "Busy", enabled: true, busy: true}, {label: "Last", enabled: true}
            ]
            ShellListView {
                id: list
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 160
                model: fixture.entries
                reuseItems: true
                cacheBuffer: 0
                delegate: InlineOptionRow {
                    required property int index
                    required property var modelData
                    width: list.width
                    label: modelData.label
                    enabled: modelData.enabled && (!fixture.onlyFirst || index === 0)
                    busy: modelData.busy === true
                }
            }
            ActionButton { id: outside; y: 180; label: "Outside list" }
            TestCase { id: input; when: false }
        }
    }

    Component {
        id: focusScrollWindowFactory
        Window {
            visible: true
            width: 380; height: 180
            property alias scroller: scroller
            property alias button: above
            property alias editor: editor.item
            property alias editorOffset: editor.y
            property alias input: input
            ShellFlickable {
                id: scroller
                anchors.fill: parent
                followFocusOnLayout: true
                contentWidth: width
                contentHeight: editor.y + editor.height + 24
                ActionButton { id: above; label: "Before editor" }
                Loader {
                    id: editor
                    y: 300
                    width: scroller.width
                    Component.onCompleted: setSource("modules/menu/settings/CommandEditor.qml", {
                        settingKey: "lockCommandCustom", label: "Lock command"
                    })
                }
            }
            TestCase { id: input; when: false }
        }
    }

    Component { id: indicatorsWidgetFactory; IndicatorsWidget { height: 30 } }

    Component {
        id: keptNotificationFactory
        QtObject {
            property int id: 0
            property bool tracked: false
            property bool lastGeneration: true
            property string summary: ""
            property string body: ""
            property var hints: ({})
            signal closed()
        }
    }

    FileView {
        id: notificationDiskFixture
        path: ConfigStore.notificationsPath
        blockLoading: true
        blockAllReads: true
        blockWrites: true
        printErrors: false
    }

    Component {
        id: notificationKeyboardFactory
        Window {
            id: fixture
            visible: true
            width: 400; height: 500
            property int timeout: 300
            property int dismissed: 0
            property int actions: 0
            property alias card: card
            property alias outside: outside
            property alias input: input
            NotificationCard {
                id: card
                x: 20; y: 20; width: 360
                notification: ({
                    actions: [{ identifier: "open", text: "Open details", invoke: function() { fixture.actions++ } }],
                    hints: ({}), appIcon: "", image: "", appName: "Keyboard probe",
                    desktopEntry: "", summary: "Read this notification",
                    body: "First line\nSecond line\nThird line\nFourth line\nFifth line",
                    urgency: 1, expireTimeout: fixture.timeout, resident: false, transient: false,
                    hasInlineReply: true, inlineReplyPlaceholder: "Reply",
                    sendInlineReply: function(text) {}
                })
                notifId: 2147483643
                createdAt: Date.now()
                onDismissRequested: fixture.dismissed++
            }
            ActionButton { id: outside; y: 450; label: "Outside notification" }
            TestCase { id: input; when: false }
        }
    }

    Component {
        id: notificationIconWindowFactory
        FloatingWindow {
            visible: true
            implicitWidth: 400
            implicitHeight: 560
            property alias card: iconCard
            property alias input: iconInput
            TestCase { id: iconInput; when: false }
            NotificationCard {
                id: iconCard
                width: 320
                notification: ({
                    actions: [], hints: ({}), appIcon: "/usr/share/pixmaps/silere-probe-absent.png",
                    image: "", appName: "silere-probe-absent", desktopEntry: "", summary: "Icon probe",
                    body: "", urgency: 1, expireTimeout: 0, resident: false, transient: false,
                    hasInlineReply: false
                })
                notifId: 2147483642
                createdAt: Date.now()
            }
        }
    }

    // the app rail derives its Repeater model this way; Qt never diffs a JS-array model,
    // so the rail's cost is set by how often this list's contents change
    function _railNames(): var {
        const out = [""]
        const apps = Notifications.historyApps
        for (let i = 0; i < apps.length; i++) out.push(apps[i].appName)
        return out
    }

    function _sameStrings(a, b): bool {
        if (a.length !== b.length) return false
        for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false
        return true
    }

    // the keyboard verbs reach the popup window's own functions; with no window or no card each says so, never ok
    function _checkNotificationKeyVerbs(): void {
        const surfaceWas = NotificationKeys.surface
        const fake = Qt.createQmlObject('import QtQuick; QtObject { property var calls: []; property bool hasCard: true; '
            + 'function keyDismissNewest() { calls = calls.concat("newest"); return hasCard } '
            + 'function keyDismissAll() { calls = calls.concat("all"); return hasCard } '
            + 'function keyInvokeNewest() { calls = calls.concat("invoke"); return hasCard } '
            + 'function newestCard() { return hasCard ? { notification: { id: 7 } } : null } }', root)
        NotificationKeys.surface = null
        const noWindow = NotificationKeys.run("dismiss")
        NotificationKeys.surface = fake
        const replies = [NotificationKeys.run("dismiss"), NotificationKeys.run("dismissAll"), NotificationKeys.run("invoke")]
        fake.hasCard = false
        const noCard = NotificationKeys.run("invoke")
        const calls = fake.calls.join()
        let status = null
        try { status = JSON.parse(NotificationKeys.statusText()) } catch (e) { status = null }
        fake.hasCard = true
        let withCard = null
        try { withCard = JSON.parse(NotificationKeys.statusText()) } catch (e) { withCard = null }
        NotificationKeys.surface = surfaceWas
        fake.destroy()
        root._check(noWindow === "no notification on screen" && noCard === "no notification on screen"
                && replies.join() === "ok,ok,ok" && calls === "newest,all,invoke,invoke",
            "dismiss, dismissAll and invoke reach their own popup action, and say so when nothing is on screen")
        root._check(status !== null && typeof status.shown === "number" && typeof status.missed === "number"
                && typeof status.dnd === "boolean" && typeof status.silenced === "boolean",
            "notifications status answers JSON with the shown and missed counts and both quiet states")
        root._check(status !== null && status.newest === 0 && withCard !== null && withCard.newest === 7,
            "notifications status names the card dismiss and invoke would act on, 0 with none up")
        // only with no player on the bus: with one, the probe would pause the session's own music
        if (!Media.player)
            root._check(["playPause", "next", "previous"].every(verb => MediaKeys.run(verb) === "no player"),
                "media keys with no player answer so and change nothing")
        root._check(KeybindList.shortCall("media", "play-pause") === "media playPause"
                && KeybindList.silereCall("silere media prev") === "media previous"
                && KeybindList.shortCall("media", "louder") === "",
            "a keybind running silere media reads as the media call it makes")
        // sandboxed, so neither runs a locker or suspends: Lock & sleep refuses, as an unready session would
        root._check(KeybindList.shortCall("menu", "power") === "menu power"
                && KeybindList.silereLabel(KeybindList.silereCall("silere menu power")) === "Open or close the power menu"
                && KeybindList.silereLabel(KeybindList.silereCall("silere look glass")) === "Switch to the glass look"
                && KeybindList.silereCall("silere look save") === "" && KeybindList.silereCall("silere look") === "",
            "a bind on the power list or a look reads as what it does")
        const note = (name, answer) => QuickActionsState.toggleNote(name, answer)
        root._check(note("dnd", "on").text === "Do Not Disturb on" && note("wifi", "off").text === "Wi-Fi off"
                && note("dnd", "on").glyph !== note("dnd", "off").glyph
                && note("dnd", "off; quiet hours hold popups until 08:00").text === "Do Not Disturb off, quiet hours still on"
                && note("bluetooth", "error: no Bluetooth adapter").failed
                && note("bluetooth", "error: no Bluetooth adapter").text === "No Bluetooth adapter"
                && Object.keys(QuickActionsState._toggles).concat("bar").sort().join() === QuickActionsState.stateNames.slice().sort().join(),
            "a switch flipped from a key says what it did, or why it could not, for every quick action")
        const barScreen = Quickshell.screens[0]
        const barClear = Metrics.popupClearanceOn(barScreen, 8)
        const barOff = [QuickActionsState.stateOf("bar"), QuickActionsState.setState("bar", "off"), QuickActionsState.setState("bar", "off")].join()
        root._check(barOff === "on,off,off" && Monitors.barsHidden && Monitors.barEnabled(barScreen)
                && !Metrics.barPresent(barScreen) && Metrics.popupClearanceOn(barScreen, 8) === 8 && barClear > 8 && OsdBarState.barConcealed
                && QuickActionsState.setState("bar", "on") === "on" && !Monitors.barsHidden
                && Metrics.popupClearanceOn(barScreen, 8) === barClear,
            "a bar hidden from a key leaves its room to the popups, and its setting alone")
        root._check(OsdBarState.holdFor("toggle", 1200) === 1200 && OsdBarState.holdFor("power", 1200) === 5000
                && OsdBarState.holdFor("toggle-failed", 1200) === 5000
                && !OsdBarState._hasBarKind("toggle") && !OsdBarState._hasBarKind("toggle-failed"),
            "a flipped switch is glanced at, with no level bar, and why one could not flip is read")
        root._check(KeybindList.shortCall("lock") === "session lock"
                && KeybindList.shortCall("lock", "sleep") === "session lockAndSleep"
                && KeybindList.shortCall("lock", "now") === ""
                && KeybindList.silereCall("silere lock sleep") === "session lockAndSleep"
                && Session.ipcLockAndSleep().startsWith("error:") && !Session.busy,
            "silere lock and lock sleep read as their calls in Keybinds, and Lock & sleep refuses when it cannot confirm")
        {
            // ipcLock itself is never called here: this probe is not sandboxed, so it would lock the desktop
            const scanIdle = Date.now() + 15000
            while (SystemTools.checking && Date.now() < scanIdle) discoveryClock.wait(20)
            SystemTools._lastScanMs = Date.now() - 60000
            Session.ipcLockAndSleep()
            const rescanned = SystemTools.checking
            const scanDone = Date.now() + 15000
            while (SystemTools.checking && Date.now() < scanDone) discoveryClock.wait(20)
            Session.ipcLockAndSleep()
            root._check(rescanned && !SystemTools.checking,
                "a keybind lock rescans stale tools, so the next press finds a locker installed since, and not every press")
        }
        const keysWantedWas = DisplayBrightness.keysWanted
        root._check(BrightnessKeys.setAll(0).startsWith("error:") && BrightnessKeys.setAll(101).startsWith("error:")
                && DisplayBrightness.keysWanted
                && (DisplayBrightness.available || BrightnessKeys._any
                    || BrightnessKeys._none(false).indexOf(ShellSettings.ddcBrightnessEnabled ? "found no monitor" : "is off") >= 0)
                && KeybindList.shortCall("brightness", "up") === "brightness up"
                && KeybindList.silereCall("silere brightness down") === "brightness down",
            "silere brightness refuses a level outside 1 to 100 and a keybind running it reads as its call")
        DisplayBrightness.keysWanted = keysWantedWas

        // no built-in backlight, and a finished DDC scan found no monitors
        const brightnessWas = { ready: Brightness.ready, open: MenuState.open,
            widget: ShellSettings.barShowBrightness, enabled: ShellSettings.ddcBrightnessEnabled,
            tools: SystemTools._tools }
        MenuState.open = false
        Brightness.ready = false
        SystemTools._tools = Object.assign({}, brightnessWas.tools, { ddcutil: true, timeout: true })
        ShellSettings.ddcBrightnessEnabled = true
        ShellSettings.barShowBrightness = true
        DisplayBrightness._lastScan = Date.now()
        DisplayBrightness.keysWanted = false
        const afterScan = BrightnessKeys.level()
        DisplayBrightness.keysWanted = false
        ShellSettings.barShowBrightness = false
        const afterHide = BrightnessKeys.level()
        DisplayBrightness.keysWanted = false
        DisplayBrightness._lastScan = 0
        const coldSearch = BrightnessKeys.level()
        DisplayBrightness.keysWanted = false
        ShellSettings.barShowBrightness = true
        const wantedRescan = BrightnessKeys.level()
        DisplayBrightness.keysWanted = keysWantedWas
        ShellSettings.ddcBrightnessEnabled = brightnessWas.enabled
        ShellSettings.barShowBrightness = brightnessWas.widget
        SystemTools._tools = brightnessWas.tools
        Brightness.ready = brightnessWas.ready
        MenuState.open = brightnessWas.open
        root._check(afterScan.includes("found no monitor") && afterHide.includes("found no monitor")
                && coldSearch.includes("still looking") && wantedRescan.includes("still looking"),
            "brightness shortcuts report a recent empty scan, say when they start a cold one, and rescan a stale empty one")
    }

    function _checkNotificationKeyboard(): void {
        const motionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        const fixture = notificationKeyboardFactory.createObject(root)
        fixture.requestActivate()
        fixture.input.wait(60)
        fixture.input.mouseMove(fixture.outside, 5, 5)
        const menuOpenWas = MenuState.open
        MenuState.open = true
        root._check(OverlayCoordinator.anyOpen && !fixture.card._paused,
            "a notification in sight counts down beside an open panel")
        MenuState.open = menuOpenWas
        fixture.card.forceActiveFocus(Qt.TabFocusReason)
        fixture.input.wait(20)
        root._check(fixture.card.activeFocus && fixture.card._paused && fixture.card._expanded,
            "keyboard focus pauses and expands a notification without pointer hover")
        fixture.input.wait(460)
        root._check(fixture.card.enabled && fixture.dismissed === 0,
            "a keyboard-focused notification survives its original expiry deadline")
        const action = root._findTrayNode(fixture.card, item => item.Accessible.name === "Open details")
        if (action) action.forceActiveFocus(Qt.TabFocusReason)
        fixture.input.wait(20)
        root._check(action && action.activeFocus && fixture.card._paused && fixture.card._expanded,
            "focus on a notification action keeps its card readable and paused")
        const otherWindow = Qt.createQmlObject('import QtQuick; Window { visible: true; width: 100; height: 100 }', root)
        otherWindow.requestActivate()
        fixture.input.wait(40)
        root._check(!fixture.card._paused,
            "a notification stops holding its timeout when another window takes focus")
        otherWindow.close()
        otherWindow.destroy()
        fixture.requestActivate()
        fixture.input.wait(20)
        fixture.outside.forceActiveFocus(Qt.TabFocusReason)
        fixture.input.wait(300)
        root._check(!fixture.card._paused && !fixture.card._expanded && fixture.card.enabled,
            "leaving notification focus collapses it and resumes its remaining timeout")
        fixture.input.wait(160)
        root._check(!fixture.card.enabled && fixture.dismissed === 1
                && !root._notificationExpiryTimer(fixture.card).running,
            "a notification expires once focus leaves and its timeout finishes")
        fixture.close()
        fixture.destroy()

        const reply = notificationKeyboardFactory.createObject(root, { timeout: 0 })
        reply.requestActivate()
        reply.input.wait(60)
        reply.card.beginReply()
        reply.card.focusReplyInput()
        const field = root._findTrayNode(reply.card, item => item.maximumLength === 2048)
        if (field) { field.text = "reply"; field.cursorPosition = 0 }
        reply.input.keyClick(Qt.Key_Delete)
        root._check(field && field.text === "eply" && reply.card.enabled && reply.card._replyOpen,
            "Delete edits an inline reply without dismissing its notification")
        reply.card.activatePrimary()
        root._check(field && field.text === "eply" && reply.card.enabled && reply.card._replyOpen && reply.actions === 0,
            "a click on a notification with a reply half typed keeps the draft instead of opening the app")
        reply.card.cancelReply()
        reply.card.forceActiveFocus(Qt.TabFocusReason)
        reply.input.keyClick(Qt.Key_Delete)
        root._check(!reply.card.enabled && reply.dismissed === 1 && reply.actions === 0,
            "Delete dismisses a focused notification without running an action")
        reply.close()
        reply.destroy()

        const hidden = notificationKeyboardFactory.createObject(root, { timeout: 0 })
        let replyHeld = false
        let sentReplies = 0
        hidden.card.replyFocusRequested.connect((owner, active) => { replyHeld = active })
        const hiddenNote = Object.assign({}, hidden.card.notification, {
            resident: true, sendInlineReply: function(text) { sentReplies++ }
        })
        hidden.card.notification = hiddenNote
        hidden.card.beginReply()
        const hiddenField = root._findTrayNode(hidden.card, item => item.maximumLength === 2048)
        if (hiddenField) hiddenField.text = "Unsent draft"
        hidden.card.visible = false
        root._check(!hidden.card._replyOpen && !replyHeld && hiddenField && hiddenField.text.length === 0,
            "hiding a notification cancels its reply and releases keyboard ownership")
        hidden.card.cancelReply()
        hidden.card.beginReply()
        root._check(!hidden.card._replyOpen && !replyHeld,
            "a hidden notification cannot reopen its reply field")
        hidden.card.cancelReply()
        root._check(!hidden.card._sendInlineReply("Hidden reply") && sentReplies === 0,
            "a retained reply action cannot send from a hidden notification")
        hidden.card.invokeAction(hiddenNote.actions[0])
        root._check(hidden.actions === 0,
            "a retained notification action cannot run while its card is hidden")
        const actionsBeforeReveal = hidden.actions
        hidden.card.visible = true
        hidden.card.invokeAction(hiddenNote.actions[0])
        root._check(hidden.actions === actionsBeforeReveal + 1 && hidden.card.enabled,
            "a visible resident notification still runs its action and stays open")
        hidden.card.beginReply()
        hidden.visible = false
        hidden.input.wait(20)
        root._check(!hidden.card._replyOpen && !replyHeld,
            "unmapping a notification window releases reply ownership even when its card stays visible")
        hidden.card.cancelReply()
        const actionsBeforeUnmapped = hidden.actions
        hidden.card.beginReply()
        hidden.card.invokeAction(hiddenNote.actions[0])
        root._check(!hidden.card._replyOpen && hidden.actions === actionsBeforeUnmapped,
            "an unmapped notification window rejects retained reply and action callbacks")
        hidden.visible = true
        hidden.card.beginReply()
        hidden.card.enabled = false
        root._check(!hidden.card._replyOpen && !replyHeld,
            "disabling a notification also cancels its reply ownership")
        hidden.close()
        hidden.destroy()
        ShellSettings.reduceMotion = motionWas
    }

    function _checkOsdOverHome(): void {
        const was = { armed: OsdBarState._armed, open: MenuState.open, tab: MenuState.activeTab,
            x: MenuState.anchorX, screen: MenuState.triggerScreen, anchor: MenuState.anchorSource }
        const screen = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        OsdBarState._armed = true
        OsdBarState._clearEntries()
        MenuState.selectTab(MenuState.homeTab)
        MenuState.openAt(100, screen, null)
        const onHome = MenuState.homeActive
        OsdBarState.show("volume", "", 0.5, "50%", false)
        OsdBarState.show("microphone", "", 0.5, "Microphone muted", true)
        root._check(onHome && OsdBarState._entryIndex("volume") < 0 && OsdBarState._entryIndex("microphone") >= 0,
            "over Home the volume OSD stays quiet beside its own slider, while a microphone mute, whose row is folded away, still answers")
        OsdBarState._clearEntries()
        MenuState.close()
        MenuState.selectTab(was.tab)
        if (was.open) MenuState.openAt(was.x, was.screen, was.anchor)
        const kindWas = ControlPopupState.kind
        ControlPopupState.kind = "volume"
        ControlPopupState.open = true
        OsdBarState.show("volume", "", 0.5, "50%", false)
        OsdBarState.show("brightness", "", 0.5, "50%", false)
        const underVolume = OsdBarState._entryIndex("volume") < 0 && OsdBarState._entryIndex("brightness") >= 0
        ControlPopupState.open = false
        OsdBarState.show("volume", "", 0.5, "50%", false)
        root._check(underVolume && OsdBarState._entryIndex("volume") >= 0,
            "the volume OSD stays quiet while the volume dropdown shows its slider, and only then")
        const ticks = NightLight._solarTick
        ControlPopupState.open = true
        const besideVolume = KeyboardBrightness._sliderShown || DisplayBrightness._menuWanted
        ControlPopupState.kind = "brightness"
        root._check(!besideVolume && KeyboardBrightness._sliderShown && DisplayBrightness._menuWanted
                && NightLight._solarTick === ticks + 1,
            "the brightness dropdown reads the keyboard light, the displays and the sun as Home does, no other dropdown the lights")
        const powerErrorWas = PowerProfiles.lastError
        PowerProfiles.lastError = "Not allowed"
        const behindPanel = OsdBarState._entryIndex("power") < 0
        PowerProfiles.lastError = ""
        ControlPopupState.open = false
        PowerProfiles.lastError = "Not allowed"
        root._check(behindPanel && OsdBarState._entryIndex("power") >= 0,
            "a power mode that could not change says so on screen, unless an open panel already does")
        PowerProfiles.lastError = powerErrorWas
        ControlPopupState.kind = kindWas
        OsdBarState._clearEntries()
        OsdBarState._armed = was.armed
    }

    // a key is answered whatever came just before it
    function _checkOsdAnswersKeys(): void {
        const was = { armed: OsdBarState._armed, turned: Object.assign({}, Scroll._turned) }
        const up = kind => {
            const at = OsdBarState._entryIndex(kind)
            return at >= 0 && !OsdBarState.entries.get(at).closing
        }
        OsdBarState._armed = true
        OsdBarState._clearEntries()
        Scroll.noteTurned("audio")
        OsdBarState.show("volume", "", 0, "Muted", true)
        const held = !up("volume")
        Scroll._turned.at -= 350
        OsdBarState.show("volume", "", 0.5, "50%", false)
        root._check(held && up("volume"),
            "a mute click on the bar raises no OSD, a volume key a third of a second later does")
        OsdBarState._clearEntries()
        Scroll.noteTurned("microphone")
        Audio._answerMic(true)
        root._check(up("microphone"), "a microphone key right after a click on its pill still answers")
        OsdBarState._clearEntries()
        const said = [OsdBarState.scriptOsd("F", "Fan", 100)]
        OsdBarState._closeEntry(OsdBarState._entryIndex("script"))
        said.push(OsdBarState.scriptOsd("F", "Fan", 100))
        root._check(said.join() === "ok,ok" && up("script"), "a script's key pressed again as its display fades brings it back")
        OsdBarState._clearEntries()
        const light = SystemTools.keyboardLightFrom("2 lab::kbd_backlight")
        OsdBarState._showKeyLight("1\n", light.max)
        const label = up("keyboardlight") ? OsdBarState.label : ""
        OsdBarState._clearEntries()
        OsdBarState._showKeyLight("", light.max)
        root._check(label === "Keyboard light · 50%" && !up("keyboardlight") && SystemTools.keyboardLightFrom("0 lab::x") === null
                && OsdBarState.levelWords("keyboardlight", label).name === "Keyboard light",
            "the keyboard's own light key shows its level (" + label + ")")
        OsdBarState._clearEntries()
        Object.assign(Scroll._turned, was.turned)
        OsdBarState._armed = was.armed
    }

    function _checkBrightnessOsdUnattended(): void {
        const was = { device: Brightness._device, max: Brightness.maxBrightness,
            level: Brightness.currentBrightness, ready: Brightness.ready, armed: OsdBarState._armed }
        const shown = level => {
            OsdBarState._clearEntries()
            Brightness.currentBrightness = level
            return OsdBarState._entryIndex("brightness") >= 0
        }
        OsdBarState._armed = true
        Brightness._device = "__silere_osd_probe__"
        Brightness.maxBrightness = 100
        Brightness.currentBrightness = 50
        Brightness.ready = true
        Idle._returned.stop()
        const attended = shown(60)
        Idle._returned.restart()
        const firstKey = shown(65)
        OsdBarState._movedAway = true
        const restored = shown(30)
        Idle._returned.stop()
        root._check(attended && firstKey && !restored && shown(40),
            "a backlight restored as the user comes back shows no OSD, the first brightness key after a pause does")
        const read = (level, written) => {
            OsdBarState._clearEntries()
            Brightness._applyBrightnessRead(level, written)
            return OsdBarState._entryIndex("brightness") >= 0
        }
        Brightness._currentValid = Brightness._maxValid = true
        const full = read(100, true)
        root._check(full && read(100, true) && !read(100, false) && read(50, true) && !read(50, true),
            "a brightness key pressed on at the end of the range answers, a level read back or written again midway does not")
        OsdBarState._clearEntries()
        Brightness._device = was.device
        Brightness.maxBrightness = was.max
        Brightness.currentBrightness = was.level
        Brightness.ready = was.ready
        OsdBarState._armed = was.armed
    }

    function _checkOsdProfileHold(): void {
        const pendingWas = Audio._out.pendingApply
        OsdBarState._profileHoldTimer.restart()
        OsdBarState._heldVolumeWrite = false
        OsdBarState._volumeUpdateQueued = false
        OsdBarState._releaseProfileHold()
        const quiet = !OsdBarState._volumeUpdateQueued
        Audio._out.pendingApply = false
        Audio._out.pendingApply = true
        const held = OsdBarState._heldVolumeWrite
        OsdBarState._volumeUpdateQueued = false
        OsdBarState._releaseProfileHold()
        root._check(quiet && held && OsdBarState._volumeUpdateQueued && !OsdBarState._heldVolumeWrite,
            "a volume set during the hold after a headset mode change is shown when the hold ends, and a hold with none shows nothing")
        OsdBarState._profileHoldTimer.stop()
        OsdBarState._volumeUpdateQueued = false
        Audio._out.pendingApply = pendingWas
    }

    function _checkOsdLifetime(): void {
        const timeoutWas = ShellSettings.osdTimeout
        for (const timeout of [500, 2000, 10000]) {
            ShellSettings.osdTimeout = timeout
            OsdBarState._clearEntries()
            for (const kind of ["volume", "brightness", "battery", "temp", "notif"])
                OsdBarState._upsertEntry(kind, "", 0.5, kind, false, Theme.accent)
            const now = Date.now()
            OsdBarState._sweepEntries()
            let live = true
            for (let i = 0; i < OsdBarState.entries.count; i++) {
                const entry = OsdBarState.entries.get(i)
                live = live && !entry.closing && !OsdBarState._due(OsdBarState._expiresAt[entry.kind], now)
            }
            root._check(live && OsdBarState.activeCount === 5,
                "new level feedback and readable alerts survive their first expiry sweep at timeout " + timeout)
            OsdBarState._expiresAt.volume = Date.now() - 1
            OsdBarState._sweepEntries()
            root._check(OsdBarState.entries.get(OsdBarState._entryIndex("volume")).closing
                    && !OsdBarState.entries.get(OsdBarState._entryIndex("temp")).closing,
                "expired volume feedback closes without dismissing a readable warning at timeout " + timeout)
            OsdBarState._expiresAt.temp = Date.now() + 3600000
            OsdBarState._sweepEntries()
            root._check(OsdBarState.entries.get(OsdBarState._entryIndex("temp")).closing,
                "a clock rollback still retires an impossible OSD deadline at timeout " + timeout)
        }
        OsdBarState._clearEntries()
        ShellSettings.osdTimeout = timeoutWas

        OsdBarState._upsertEntry("volume", "", 0.48, "Headset · 48%", false, Theme.accent)
        OsdBarState._upsertEntry("brightness", "", 0.6, "60%", false, Theme.accent)
        OsdBarState._showDeviceName = true
        OsdBarState._hideDeviceName()
        root._check(!OsdBarState._showDeviceName && OsdBarState.kind === "brightness"
                && OsdBarState.label === "60%"
                && OsdBarState.entries.get(OsdBarState._entryIndex("volume")).label === Audio.label,
            "a volume device name expires even while brightness feedback is primary")
        OsdBarState._closeEntry(OsdBarState._entryIndex("brightness"))
        root._check(OsdBarState.kind === "volume" && OsdBarState.label === Audio.label,
            "returning to volume feedback cannot bring back an expired device name")
        OsdBarState._upsertEntry("volume", "", 0, "Speakers · Muted", true, Theme.accent)
        OsdBarState._hideDeviceName()
        root._check(OsdBarState.label === "Muted",
            "device-name expiry removes the output name while preserving muted volume feedback")
        OsdBarState._clearEntries()
        OsdBarState._hideDeviceName()
        root._check(!OsdBarState.showing && OsdBarState.activeCount === 0,
            "device-name expiry never resurrects dismissed volume feedback")
        // a level beside an alert: the narrowest and widest pill the OSD draws
        root._check(OsdBarState.pillX(520, 272) + 272 / 2 === 520 / 2
                && OsdBarState.pillX(520, 272) % 4 === 0
                && OsdBarState.pillX(520, 520) === 0,
            "two OSD pills of different widths share one centre, on the 4px grid")

        // a repeat inside the commit window after a close is an echo, unless it reads differently
        const repeatWas = { armed: OsdBarState._armed, motion: ShellSettings.reduceMotion }
        OsdBarState._armed = true
        ShellSettings.reduceMotion = true
        OsdBarState._upsertEntry("battery", "", 0.05, "Battery critical · 5%", false, Theme.error)
        OsdBarState._upsertEntry("power", "", 0, "Balanced", false, Theme.accent)
        OsdBarState._upsertEntry("volume", "", 0.45, "45%", false, Theme.accent)
        OsdBarState._closeEntry(OsdBarState._entryIndex("power"))
        OsdBarState._closeEntry(OsdBarState._entryIndex("volume"))
        OsdBarState.showAlert("power", "", 0, "Balanced", Theme.accent)
        const alertColourKept = String(OsdBarState.fillColor) === String(Theme.error)
        OsdBarState.show("volume", "", 0.45, "45%", false)
        root._check(alertColourKept && String(OsdBarState.fillColor) === String(Theme.error)
                && OsdBarState.kind === "battery"
                && OsdBarState.entries.get(OsdBarState._entryIndex("power")).closing
                && OsdBarState.entries.get(OsdBarState._entryIndex("volume")).closing,
            "a dropped repeat leaves the colour of the bar OSD's shown pill alone")
        OsdBarState._clearEntries()
        OsdBarState._upsertEntry("volume", "", 0.45, "45%", false, Theme.accent)
        OsdBarState._closeEntry(OsdBarState._entryIndex("volume"))
        OsdBarState.show("volume", "", 0.45, "45%", false)
        const echoDropped = OsdBarState.entries.get(OsdBarState._entryIndex("volume")).closing
        OsdBarState.show("volume", "", 0.45, "Speakers · 45%", false)
        root._check(echoDropped && OsdBarState.label === "Speakers · 45%"
                && !OsdBarState.entries.get(OsdBarState._entryIndex("volume")).closing,
            "an output switch at the level just shown still announces its name, while the level's echo stays dropped")
        OsdBarState._closeEntry(OsdBarState._entryIndex("volume"))
        OsdBarState.answerKey("volume")
        OsdBarState.show("volume", "", 0.45, "Speakers · 45%", false)
        root._check(!OsdBarState.entries.get(OsdBarState._entryIndex("volume")).closing,
            "a key pressed as the level fades out brings it back, though it reads the same")
        OsdBarState._clearEntries()
        OsdBarState._armed = repeatWas.armed
        ShellSettings.reduceMotion = repeatWas.motion
    }

    function _checkOsdContextAndWarnings(): void {
        const was = { armed: OsdBarState._armed, enabled: ShellSettings.osdEnabled,
            integrated: ShellSettings.osdBarIntegrated, motion: ShellSettings.reduceMotion,
            warning: ShellSettings.osdTempWarn, temp: CpuTemp.temp,
            hot: CpuTemp.hot, critical: CpuTemp.critical }
        OsdBarState._armed = true
        ShellSettings.osdEnabled = true
        ShellSettings.osdBarIntegrated = true
        ShellSettings.reduceMotion = true
        OsdBarState._clearEntries()
        const component = Qt.createComponent("modules/bar/widgets/OsdBarWidget.qml")
        const widget = component.createObject(root, { width: 640, height: 36 })
        root._check(widget !== null, "the integrated OSD builds for contextual feedback")
        if (widget) {
            for (const label of ["Headphones · 45%", "Paused · Speakers", "Microphone muted",
                    "A very long output name ".repeat(20) + " · 45%"]) {
                OsdBarState._upsertEntry(label === "Microphone muted" ? "microphone" : "volume",
                    "V", 0.45, label, label === "Microphone muted", Theme.accent)
                const text = root._findTrayNode(widget, item => item.elide === Text.ElideMiddle)
                const matches = label.length < 60 ? text?.text === label
                    : text?.text.startsWith("A very long") && text.text.endsWith(" · 45%")
                root._check(matches && widget._labelWidth > 60
                        && widget._labelWidth <= 240 * ShellSettings.uiScale
                        && widget.Accessible.name === label,
                    "the integrated OSD preserves device and microphone context within its width limit: " + label.slice(0, 32))
            }
            for (const prefix of ["Speakers · ", "Microphone · "]) {
                const kind = prefix === "Speakers · " ? "volume" : "microphone"
                OsdBarState._upsertEntry(kind, "V", 0.45, prefix + "45%", false, Theme.accent)
                const unmuted = widget._labelWidth
                OsdBarState._upsertEntry(kind, "V", 0.45, prefix + "Muted", true, Theme.accent)
                root._check(widget._labelWidth === unmuted && unmuted % 4 === 0
                        && OsdBarState.levelPrefix(prefix + "Muted") === prefix
                        && OsdBarState.levelPrefix("Paused · Speakers") === ""
                        && OsdBarState.levelPrefix(OsdBarState.deviceLine("Lab Buds", 80, "45%")) === "Lab Buds · battery 80% · "
                        && OsdBarState.deviceLine("Speakers", -1, "Muted") === "Speakers · Muted",
                    "muting a named output keeps the integrated OSD's track and level in place: " + prefix.trim())
            }
            const text = root._findTrayNode(widget, item => item.elide === Text.ElideMiddle)
            const measure = Qt.createQmlObject("import QtQuick; TextMetrics {}", widget)
            measure.renderType = text.renderType
            const name = "Studio wireless headphones ".repeat(5)
            const scaleWas = ShellSettings.uiScale
            for (const scale of [1, 1.5]) {
                ShellSettings.uiScale = scale
                measure.font = text.font
                for (const level of ["100%", "Muted"]) {
                    const label = name + " · " + level
                    OsdBarState._upsertEntry("volume", "V", 1, label, level === "Muted", Theme.accent)
                    measure.text = level
                    widget.width = widget._iconWidth + 8 + Math.ceil(measure.advanceWidth) + 2
                    measure.text = text.text
                    measure.elide = text.elide
                    measure.elideWidth = text.width
                    root._check(measure.elidedText === level && widget.Accessible.name === label,
                        "a crowded integrated OSD shows the complete " + level + " at " + scale
                            + "× (drew " + measure.elidedText + ")")
                }
            }
            ShellSettings.uiScale = scaleWas
            measure.destroy()
            OsdBarState._upsertEntry("volume", "V", 0.45, "45%", false, Theme.accent)
            widget.width = 200
            const track = root._findTrayNode(widget, item => item.radius === 3 && item.height === 6)
            root._check(OsdBarState.rapid && widget._labelWidth < 60 && track && track.width > 0,
                "an expired device name releases room for the level track even during a held volume key")
            OsdBarState._clearEntries()
            widget.destroy()
        }
        component.destroy()

        // Keep sampling demand stable: the warning toggle must read an existing
        // hot state, rather than relying on a fresh threshold crossing. The machine's own sensor is parked: turning the
        // warning on starts a read, and on a busy machine the real reading landed inside the wait and cleared the state.
        // Held unstarted too: a sensor search an earlier check began handed the real path back mid-check (12-02)
        const sensorWas = { path: CpuTemp._sensorPath, probed: CpuTemp._probeComplete, started: CpuTemp._started }
        CpuTemp._started = false
        CpuTemp._sensorPath = ""
        CpuTemp._probeComplete = true
        ShellSettings.osdTempWarn = false
        CpuTemp.temp = 90
        CpuTemp.hot = true
        CpuTemp.critical = false
        OsdBarState._clearEntries()
        ShellSettings.osdTempWarn = true
        discoveryClock.wait(1)
        root._check(OsdBarState.kind === "temp" && OsdBarState.showing
                && OsdBarState.label === "CPU hot · 90°",
            "enabling temperature warnings replays a CPU that is already hot")
        ShellSettings.osdTempWarn = false
        CpuTemp.critical = true
        OsdBarState._clearEntries()
        ShellSettings.osdTempWarn = true
        discoveryClock.wait(1)
        root._check(OsdBarState.kind === "temp" && OsdBarState.showing
                && OsdBarState.label === "CPU critical · 90°"
                && String(OsdBarState.fillColor) === String(Theme.error),
            "enabling temperature warnings replays the critical tier without downgrading it")
        ShellSettings.osdTempWarn = false
        CpuTemp.temp = was.temp
        CpuTemp.hot = was.hot
        CpuTemp.critical = was.critical
        CpuTemp._sensorPath = sensorWas.path
        CpuTemp._probeComplete = sensorWas.probed
        CpuTemp._started = sensorWas.started
        ShellSettings.osdTempWarn = was.warning
        ShellSettings.osdEnabled = was.enabled
        ShellSettings.osdBarIntegrated = was.integrated
        ShellSettings.reduceMotion = was.motion
        OsdBarState._armed = was.armed
        OsdBarState._clearEntries()
    }

    function _checkStackTags(): void {
        root._check(Notifications.stackTagOf({ hints: { "x-canonical-private-synchronous": "volume" } }) === "volume"
                && Notifications.stackTagOf({ hints: { "x-dunst-stack-tag": "bright" } }) === "bright"
                && Notifications.stackTagOf({ hints: {} }) === "" && Notifications.stackTagOf(null) === "",
            "the dunst and canonical stack tag hints name a notification's stack")
        const web = { hints: { "x-kde-origin-name": "example.org" } }
        root._check(Notifications.webOrigin(web) === "example.org" && Notifications.webOrigin({ hints: {} }) === ""
                && Notifications.isWebSettingsAction(web, { identifier: "settings" })
                && !Notifications.isWebSettingsAction({ hints: {} }, { identifier: "settings" })
                && !Notifications.isWebSettingsAction(web, { identifier: "reply" }),
            "a web notification's site comes from its origin hint, and only its own Settings button leaves the row")
        root._check(Notifications.senderName({ appName: "Probe App", desktopEntry: "org.silere.Other" }) === "Probe App"
                && Notifications.senderName({ appName: "", desktopEntry: "org.silere.NoSuchProbeApp" }) === "org.silere.NoSuchProbeApp"
                && Notifications.senderName({ appName: "", desktopEntry: "" }) === "" && Notifications.senderName(null) === "",
            "a notification with no app name, as the desktop portal sends a Flatpak app's, goes by its desktop entry")
        const make = (id, app, tag) => Qt.createQmlObject("import QtQuick; QtObject { property int id: " + id
            + "; property string appName: \"" + app + "\"; property var hints: ({}); property bool tracked: true"
            + "; property string reason: \"\"; function expire() { reason = \"expired\"; tracked = false } }", root)
        const same = make(9001, "volscript", ""), plain = make(9002, "volscript", ""), other = make(9003, "elsewhere", "")
        const next = make(9004, "volscript", "")
        same.hints = { "x-canonical-private-synchronous": "volume" }
        other.hints = { "x-canonical-private-synchronous": "volume" }
        next.hints = { "x-dunst-stack-tag": "volume" }
        const listWas = Notifications.list
        Notifications.list = [same, plain, other].map(n => ({ notification: n, id: n.id, time: 1000 }))
        const replaced = Notifications._retireStacked(next)
        const kept = Notifications.list.map(e => e.id)
        root._check(replaced && kept.join() === "9002,9003,9004" && !same.tracked && plain.tracked && other.tracked,
            "a tagged notification replaces the same app's card with that tag and leaves every other card alone")
        root._check(same.reason === "expired",
            "a card its own stack tag replaced closes as expired, not as dismissed by the user")
        {
            // the newest card replaced by its tag turns into the new one in place; an older one leaves its gap
            const top = make(9005, "volscript", ""), after = make(9006, "volscript", "")
            top.hints = { "x-dunst-stack-tag": "volume" }
            after.hints = { "x-dunst-stack-tag": "volume" }
            const inPlace = []
            const watchInPlace = ids => inPlace.push(ids.join(","))
            Notifications.threadFoldedInPlace.connect(watchInPlace)
            Notifications.list = [plain, top].map(n => ({ notification: n, id: n.id, time: 1000 }))
            Notifications._retireStacked(after)
            Notifications.threadFoldedInPlace.disconnect(watchInPlace)
            root._check(inPlace.length === 1 && inPlace[0] === "9005",
                "a stack tag replacing the newest card swaps it in place, so the cards below keep their place")
            top.destroy()
            after.destroy()
        }
        Notifications.list = listWas
        for (const n of [same, plain, other, next]) n.destroy()
        {
            // two bursts of a volume script, each shown and timed out: one history row, the latest
            const rows = Notifications.historyModel
            const count = rows.count
            const listWas2 = Notifications.list
            const burst = (id, summary) => Qt.createQmlObject("import QtQuick; QtObject { property int id: " + id
                + "; property string appName: \"volscript\"; property string summary: \"" + summary + "\""
                + "; property string body: \"\"; property string appIcon: \"\"; property string image: \"\""
                + "; property string desktopEntry: \"\"; property int urgency: 1"
                + "; property bool tracked: true; property var hints: ({ \"x-dunst-stack-tag\": \"volume\" })"
                + "; function expire() { tracked = false } function dismiss() { tracked = false } }", root)
            const bursts = [burst(99501, "Volume 40%"), burst(99502, "Volume 45%")]
            for (let i = 0; i < bursts.length; i++) {
                Notifications.list = [{ notification: bursts[i], id: bursts[i].id, time: Date.now() - 2000 + i * 1000 }]
                Notifications.dismissObject(bursts[i].id, bursts[i], true)
            }
            const kept = []
            for (let i = 0; i < rows.count; i++) if (rows.get(i).appName === "volscript") kept.push(rows.get(i).summary)
            root._check(rows.count === count + 1 && kept.length === 1 && kept[0] === "Volume 45%",
                "a script's stacked notifications keep one history row per app and tag, the latest")
            for (let i = rows.count - 1; i >= 0; i--) if (rows.get(i).appName === "volscript") rows.remove(i)
            Notifications.list = listWas2
            for (const b of bursts) b.destroy()
        }

        const a = { n: "a" }, b = { n: "b" }, c = { n: "c" }, d = { n: "d" }
        const merged = Notifications.popupsWithLeaving([a, b, c], [a, c, d], [b])
        const first = Notifications.popupsWithLeaving([a, b, c], [b, c], [a])
        const gone = Notifications.popupsWithLeaving([a, b, c], [a, c], [])
        const order = (got, want) => got.length === want.length && got.every((v, i) => v === want[i])
        root._check(order(merged, [a, b, c, d]) && order(first, [a, b, c]) && order(gone, [a, c]),
            "the popup stack keeps a leaving card where it was, keeps the live order and drops a card that is not leaving")
    }

    function _checkThreadFolding(): void {
        // transient: the folded fixtures stay out of the real history
        const make = (id, app, summary, body) => ({
            id: id, appName: app, summary: summary, body: body, urgency: 1, hints: {},
            tracked: true, transient: true, expire() { this.tracked = false }
        })
        const listWas = Notifications.list
        const groupWas = ShellSettings.notifGroupThreads
        const replyingWas = Notifications.replyingId
        ShellSettings.notifGroupThreads = true
        Notifications.replyingId = -1

        const a1 = make(9101, "Chat", "Alex", "one"), mail = make(9102, "Mail", "Alex", "other app")
        const a2 = make(9103, "Chat", "Alex", "two\n  lines"), a3 = make(9104, "Chat", "Alex", "three")
        const crit = make(9105, "Chat", "Alex", "urgent"), tagged = make(9106, "Chat", "Alex", "tagged")
        const progress = make(9107, "Chat", "Alex", "50%"), blank = make(9108, "Chat", "", "no sender")
        crit.urgency = 2
        tagged.hints = { "x-dunst-stack-tag": "alex" }
        progress.hints = { "value": 50 }
        root._check(Notifications.threadKeyOf(a1) === Notifications.threadKeyOf(a3)
                && Notifications.threadKeyOf(a1) !== Notifications.threadKeyOf(mail)
                && Notifications.threadKeyOf(crit) === "" && Notifications.threadKeyOf(tagged) === ""
                && Notifications.threadKeyOf(progress) === "" && Notifications.threadKeyOf(blank) === ""
                && Notifications.threadKeyOf(null) === "",
            "a thread is one app and sender, never a critical, stack-tagged, progress or unnamed card")

        const phone = (id, who) => {
            const n = make(id, "KDE Connect", who, "hi")
            n.hints = { "x-kde-origin-name": "Phone", "x-kde-display-appname": "Chat &amp; Co" }
            return n
        }
        root._check(Notifications.webOrigin(phone(9112, "Bob")) === "Chat & Co · Phone"
                && Notifications.threadKeyOf(phone(9112, "Bob")) !== Notifications.threadKeyOf(phone(9113, "Ann")),
            "a phone's chats keep their own cards, captioned with the phone's app")
        const letter = make(9110, "Post", "2 new messages", "a"), chat = make(9111, "Chat", "Alex", "a")
        letter.actions = [{ identifier: "default" }, { identifier: "delete" }]
        chat.actions = [{ identifier: "default" }, { identifier: "mark-read" }]
        chat.hasInlineReply = true
        root._check(Notifications.threadKeyOf(letter) === "" && Notifications.threadKeyOf(chat) === Notifications.threadKeyOf(a1),
            "a mail with its own Delete keeps its own card, a chat with a reply still shares one")

        Notifications.list = [a1, mail, a2].map((n, i) => ({ notification: n, id: n.id, time: 1000 + i }))
        let foldedIn = []
        const watch = ids => { foldedIn = ids }
        Notifications.threadFoldedInPlace.connect(watch)
        const waitingWas = NotificationSources._waiting
        NotificationSources._waiting = [9101, 9102]
        const folded = Notifications._foldThread(a3)
        root._check(NotificationSources._waiting.join() === "9102", "a message folded into a newer one's card leaves the mark to that one")
        NotificationSources._waiting = waitingWas
        const thread = Notifications.threadFor(a3.id)
        root._check(folded && Notifications.list.map(e => e.id).join() === "9102,9104"
                && !a1.tracked && !a2.tracked && mail.tracked
                && thread && thread.count === 3 && thread.lines.length === 2
                && thread.lines[0] === "one" && thread.lines[1] === "two lines",
            "a new message folds the same sender's cards into one thread, oldest line first, and leaves other apps alone")
        root._check(foldedIn.length === 2 && foldedIn.indexOf("9103") >= 0,
            "folding the newest card on screen is announced so the stack replaces it in place")

        const a4 = make(9109, "Chat", "Alex", "four")
        Notifications.list = [{ notification: a3, id: a3.id, time: 1003 }]
        Notifications.replyingId = a3.id
        root._check(!Notifications._foldThread(a4) && a3.tracked,
            "a card with an open reply is never folded away under the person typing")
        Notifications.replyingId = -1
        Notifications.stackHeld = true
        root._check(!Notifications._foldThread(a4) && a3.tracked,
            "a card under the pointer is never folded away before the click lands")
        {
            const shownCard = { id: 9131, urgency: 1 }, newCard = { id: 9132, urgency: 1 }, criticalCard = { id: 9133, urgency: 2 }
            const volume = { id: 9134, urgency: 1 }
            Notifications.markSeen(9134)
            const held = Notifications.heldPopups([newCard, criticalCard, volume, shownCard], [shownCard])
            Notifications._dropState(["9134"])
            root._check(held.length === 3 && held[0] === criticalCard && held[1] === volume && held[2] === shownCard
                    && Notifications._arrivalHoldTimer.interval > 0 && Notifications._arrivalHoldTimer.interval <= 3000,
                "a new card waits while the pointer is on the stack, a moment at most; a critical one or one that takes another's place never waits")
        }
        Notifications.stackHeld = false
        foldedIn = []
        root._check(Notifications._foldThread(a4) && !a3.tracked
                && Notifications.threadFor(a4.id).count === 4
                && Notifications.threadFor(a4.id).lines.join("|") === "one|two lines|three"
                && Notifications.threadFor(a3.id) === null,
            "a thread carries its count forward, keeps its last three lines, and drops the folded card's state")

        const waits = [9111, 9112, 9113].map(id => make(id, "Agent", "Session", "Waiting for your input"))
        Notifications.list = [{ notification: waits[0], id: 9111, time: 1005 }]
        const twiceFolded = Notifications._foldThread(waits[1])
        Notifications.list = [{ notification: waits[1], id: 9112, time: 1006 }]
        root._check(twiceFolded && Notifications._foldThread(waits[2])
                && Notifications.threadFor(9113).count === 3 && Notifications.threadFor(9113).lines.length === 0,
            "an alert repeated word for word shows once on its card, with how many times it came")
        const echo = [9114, 9115, 9116].map((id, i) => make(id, "Chat", "Sam", ["ok", "sure", "ok"][i]))
        const missedWas = { count: Notifications.missedCount, rows: Notifications.missedRows }
        for (const n of echo) n.transient = false
        Notifications.list = echo.slice(0, 2).map((n, i) => ({ notification: n, id: n.id, time: i === 0 ? 1007 : Date.now() }))
        root._check(Notifications._foldThread(echo[2]) && Notifications.threadFor(9116).lines.join("|") === "ok|sure",
            "a conversation keeps an earlier line that a later one only happens to repeat")
        Notifications.missedCount = 0
        Notifications.missedRows = []
        Notifications._noteMissedCard(9116)
        root._check(Notifications.missedCount === 2 && Notifications.missedRows.join() === "9115,9116"
                && Notifications.forgetMissed(9115) && !Notifications.forgetMissed(9115) && Notifications.missedCount === 1,
            "a conversation's card missed while away counts each message that came then: " + Notifications.missedRows.join())
        {
            // an agent that says the same thing three times has one row in History, so it is one missed message
            const same = [9121, 9122, 9123].map(id => make(id, "Agent", "Repeat", "Waiting for you"))
            for (const n of same) n.transient = false
            Notifications.missedCount = 0
            Notifications.missedRows = []
            for (const n of same) if (Notifications._archiveNotification(n, n.id, Date.now())) Notifications._noteMissed(n.id)
            const silenced = [Notifications.missedCount, Notifications.missedRows.join()].join(":")
            Notifications.missedCount = 0
            Notifications.missedRows = []
            Notifications.list = [{ notification: same[0], id: 9121, time: Date.now() }]
            Notifications._foldThread(same[1])
            Notifications._foldThread(same[2])
            Notifications._noteMissedCard(9123)
            Notifications.dismissObject(9123, same[2], true)
            root._check(silenced === "1:9123" && Notifications.missedCount === 1 && Notifications.missedRows.join() === "9123",
                "a message repeated word for word is missed once, as History shows it: " + [silenced, Notifications.missedCount].join(" "))
            const track = make(9124, "Player", "Next song", "")
            Notifications.missedCount = 0
            Notifications.list = [{ notification: track, id: 9124, time: Date.now(), track: true }]
            Notifications.noteMissedAway(9124)
            Notifications._retireActive(null, () => true)
            root._check(Notifications.missedCount === 0, "a track that played while you were away is nothing you missed")
            for (let i = Notifications.historyCount - 1; i >= 0; i--)
                if (["Sam", "Repeat"].indexOf(Notifications.historyModel.get(i).summary) >= 0) Notifications.removeFromHistory(i)
        }
        Notifications.missedCount = missedWas.count
        Notifications.missedRows = missedWas.rows
        Notifications._dropState(["9113", "9116"])

        const a5 = make(9110, "Chat", "Alex", "five")
        Notifications.list = [{ notification: a4, id: a4.id, time: 1004 }]
        ShellSettings.notifGroupThreads = false
        root._check(!Notifications._foldThread(a5) && a4.tracked,
            "with grouping off every message keeps its own card")
        const close = (n, reason) => {
            Notifications.list = [{ notification: n, id: n.id, time: Date.now() }]
            Notifications._onClosed(n.id, n, reason ?? NotificationCloseReason.CloseRequested)
        }
        close(a4)
        ShellSettings.notifGroupThreads = true
        root._check(Notifications.threadFor(a4.id) === null,
            "forgetting a notification forgets its thread")
        root._check(!Notifications._foldThread(a5),
            "a sender close with grouping off leaves no conversation to resume when grouping returns")

        const first = make(9117, "Chat", "Room", "first"), next = make(9118, "Chat", "Room", "next")
        close(first, NotificationCloseReason.Dismissed)
        root._check(!Notifications._foldThread(next), "a user dismissal ends the conversation")
        close(first, NotificationCloseReason.Expired)
        root._check(!Notifications._foldThread(next), "an expired card leaves no conversation to resume")
        Notifications.replyingId = first.id
        close(first)
        Notifications.replyingId = -1
        root._check(!Notifications._foldThread(next), "a sender close during a reply leaves no thread")
        Notifications.stackHeld = true
        close(first)
        Notifications.stackHeld = false
        root._check(!Notifications._foldThread(next), "a sender close under the pointer leaves no thread")
        close(first)
        root._check(!Notifications._foldThread(a5), "a different conversation does not inherit a sender's closed card")
        close(first)
        if (Notifications._closedThread) Notifications._closedThread.time -= 2000
        root._check(!Notifications._foldThread(next), "a stale sender close does not fold into a later message")

        close(first)
        root._check(Notifications._foldThread(next) && Notifications.threadFor(next.id).count === 2
                && Notifications.threadFor(next.id).lines.join("|") === "first",
            "a message just after the sender closed its card keeps that card's body as the first earlier line")
        const popupsWas = Notifications._popupValues, withdrawalsWas = Notifications._withdrawals
        close(next)
        Notifications._popupValues = [next]
        Notifications._withdrawals = [{ notification: next, holders: 1, lock: null }]
        foldedIn = []
        const last = make(9119, "Chat", "Room", "last")
        root._check(Notifications._foldThread(last) && Notifications.threadFor(last.id).count === 3
                && Notifications.threadFor(last.id).lines.join("|") === "first|next",
            "a second sender close carries the count and earlier lines through to the next message")
        root._check(foldedIn.join("|") === "9118" && Notifications.isSeen(last.id) && !Notifications._withdrawalOf(next),
            "a replacement takes the top card's place while it is still leaving and ends its withdrawal")
        Notifications._withdrawals = withdrawalsWas
        Notifications._popupValues = popupsWas
        Notifications._dropState([String(last.id)])

        const mutedWas = ShellSettings.notifMutedApps
        const bypassWas = ShellSettings.notifCriticalBypass
        ShellSettings.notifMutedApps = ""
        ShellSettings.setNotifAppRule("Team, Inc.", "muted")
        ShellSettings.setNotifAppRule("Chat", "muted")
        ShellSettings.setNotifAppRule("Chat", "muted")
        root._check(ShellSettings.notifMutedAppNames.length === 2
                && ShellSettings.notifAppRule("Team, Inc.") === "muted" && ShellSettings.notifAppRule("Team") === ""
                && ShellSettings._coerced(ShellSettings.schemaFor("notifMutedApps"), ShellSettings.notifMutedApps).ok,
            "muted app names round-trip through the stored list, commas included, without duplicates")
        ShellSettings.notifCriticalBypass = true
        root._check(Notifications.mutesPopup(a1)
                && !Notifications.mutesPopup(mail) && !Notifications.mutesPopup(null),
            "a muted app's popups are held back, other apps are not")
        root._check(!Notifications.mutesPopup(crit),
            "a critical alert from a muted app follows the same bypass as do not disturb")
        const reminder = Object.assign({}, crit, { expireTimeout: 0, hints: { "x-kde-origin-name": "example.org" } })
        root._check(Notifications.urgencyOf(reminder) === 1 && Notifications.mutesPopup(reminder)
                && Notifications.urgencyOf(Object.assign({}, crit, { expireTimeout: 0 })) === 2
                && Notifications.urgencyOf(Object.assign({}, reminder, { expireTimeout: 2500 })) === 2,
            "a persistent web reminder respects muting while critical alerts keep their urgency")
        ShellSettings.notifCriticalBypass = false
        root._check(Notifications.mutesPopup(crit),
            "without the critical bypass a muted app stays muted")
        ShellSettings.setNotifAppRule("Chat", "")
        root._check(!Notifications.mutesPopup(a1) && ShellSettings.notifAppRule("Team, Inc.") === "muted",
            "unmuting one app leaves the others muted")
        ShellSettings.setNotifAppRule("Unknown", "muted")
        root._check(Notifications.mutesPopup({ appName: " ", urgency: 1 })
                && !Notifications.mutesPopup({ appName: "Probe", urgency: 1 }),
            "muting history's Unknown page mutes the senders with no name it lists")
        const alwaysWas = ShellSettings.notifPriorityApps
        ShellSettings.setNotifAppRule("Chat", "always")
        root._check(Notifications.alwaysShows(a1) && !Notifications.alwaysShows(mail) && !Notifications.mutesPopup(a1)
                && Notifications._keptThroughDnd({ id: 1, notification: a1 })
                && !Notifications._keptThroughDnd({ id: 1, notification: mail }),
            "an app set to Always keeps its cards as Do Not Disturb starts, and others go")
        ShellSettings.setNotifAppRule("Chat", "muted")
        root._check(!Notifications.alwaysShows(a1) && Notifications.mutesPopup(a1)
                && ShellSettings.notifPriorityAppNames.indexOf("Chat") < 0,
            "an app holds one rule: muting it ends Always")
        const answer = Object.assign({}, a1, { hints: { "x-silere-answer": "1" } })
        const mutedAnswer = Notifications.mutesPopup(answer)
        ShellSettings.setNotifAppRule("Chat", "")
        root._check(mutedAnswer && Notifications.alwaysShows(answer) && !Notifications.alwaysShows(a1)
                && SystemAlerts.alertCommand("a", "b", "normal", "", 0, "", "", true).indexOf("--hint=string:x-silere-answer:1") > 0
                && SystemAlerts.alertCommand("a", "b", "normal", "", 0).join().indexOf("x-silere-answer") < 0
                && SystemAlerts.busAlertCommand("a", "b", "normal", "", 0, "", "", true).slice(15).join(" ") === "0 2 urgency y 1 x-silere-answer s 1 0",
            "the answer to a key just pressed comes through Do Not Disturb, unless its app is muted")
        root._check(ShellSettings.notifAppRule("Chat") === "" && !Notifications.mutesPopup(a1),
            "Normal ends an app's rule")
        root._check(Notifications.allowsPopup(true, true, true, false, true)
                && !Notifications.allowsPopup(true, false, false, true, true),
            "what comes through Do Not Disturb still never shows on a shared screen")
        ShellSettings.notifPriorityApps = alwaysWas
        ShellSettings.notifCriticalBypass = bypassWas
        ShellSettings.notifMutedApps = mutedWas

        Notifications.threadFoldedInPlace.disconnect(watch)
        Notifications._dropState(["9101", "9103", "9104", "9109", "9110"])
        Notifications.list = listWas
        Notifications.replyingId = replyingWas
        ShellSettings.notifGroupThreads = groupWas
    }

    function _checksNotificationHistory(): void {
        // history is restored from JSON an older release wrote, so entry shape is not given
        root._check(Notifications._normalizeEntry(null) === null,
            "a null history entry is dropped")
        root._check(Notifications._normalizeEntry("nope") === null,
            "a history entry that is not an object is dropped")
        // bodies are legitimately multi-line, so plainText keeps newlines on purpose and
        // only takes out markup and the controls that can misrepresent what a sender wrote
        root._check(Notifications._normalizeEntry({ summary: "<b>bold</b> &amp; on" }).summary
                === "bold & on",
            "history text drops markup and decodes entities")
        root._check(Notifications._normalizeEntry({ body: "a\u202Eb" }).body === "ab",
            "history text drops a bidi override a sender embedded")
        root._check(Notifications.plainText("<b<i>kept</i>", 64) === "<bkept",
            "a stray tag opening keeps the text after it instead of swallowing up to the next tag's end")
        let hostileMs = Infinity
        for (let i = 0; i < 3; i++) {
            const started = Date.now()
            Notifications.plainText("<b".repeat(16384), 16384)
            hostileMs = Math.min(hostileMs, Date.now() - started)
        }
        // about 1 ms when linear; the quadratic pattern took 385 ms here. The best of three: one pause of a busy machine is not it
        root._check(hostileMs < 100, "a body of unclosed tags is cleaned in linear time (" + hostileMs + " ms)")
        const bracketsStarted = Date.now()
        Notifications.plainText("[".repeat(32768), 16384)
        Notifications.plainText("[a](x".repeat(6553), 16384)
        const bracketsMs = Date.now() - bracketsStarted
        // 12 ms warm and 37 cold when linear, under nice; the quadratic pattern took 725 ms
        root._check(bracketsMs < 300, "a body of open brackets is cleaned in linear time (" + bracketsMs + " ms)")
        root._check(Notifications.plainText("a\u061C\u200E\u206Ab", 32) === "ab",
            "notification body drops direction marks and deprecated bidi controls")
        root._check(Notifications.plainText("**Done.** Two **files** changed", 64)
                === "Done. Two files changed",
            "markdown bold markers from a terminal agent are dropped")
        root._check(Notifications.plainText("2**3 and 4**5, f(**kw) **open", 64)
                === "2**3 and 4**5, f(**kw) **open",
            "unpaired or mid-word asterisks stay as the sender wrote them")
        root._check(Notifications.plainText("** spaced ** and ****", 64)
                === "** spaced ** and ****",
            "asterisks that do not hug a word are not treated as bold")
        root._check(Notifications.plainText("```text Add notes with a TCP checker ```", 128)
                === "Add notes with a TCP checker",
            "a code fence a terminal agent flattened onto one line drops with its language word")
        root._check(Notifications.plainText("Done:\n```bash\nmake check\n```\nok", 128)
                === "Done:\nmake check\nok",
            "a fenced block on its own lines keeps the lines it wrapped")
        root._check(Notifications.plainText("Run `make check` then [open the notes](/tmp/notes.md)", 128)
                === "Run make check then open the notes",
            "inline code and link markup show only the text a reader would see")
        root._check(Notifications.plainText("it`s 3`4 and [a] (b)", 128) === "it`s 3`4 and [a] (b)",
            "a stray backtick or bracket outside markdown syntax stays")
        for (const example of [
            ["Run `<b>literal</b>` now", "Run <b>literal</b> now"],
            ["Use `**literal** [x](url)`", "Use **literal** [x](url)"],
            ["```html\n<b>literal</b>\n```", "<b>literal</b>\n"],
            ["```python\nprint(\"**value** [x](url)\")\n```", "print(\"**value** [x](url)\")\n"],
            ["```\necho first\n```", "echo first\n"],
            ["``` echo first ```", "echo first"],
            ["Before\n```\n\n  indented\n\n```\nAfter", "Before\n\n  indented\n\nAfter"],
            ["````markdown\n```js\n`x`\n```\n````", "```js\n`x`\n```\n"],
            ["~~~html\n<b>x</b>\n~~~", "<b>x</b>\n"],
            ["```html\n<b>unfinished</b>", "<b>unfinished</b>"],
            ["Use ``a ` b`` now", "Use a ` b now"],
            ["Use ````keep words with ``` inside````.", "Use keep words with ``` inside."],
            ["```text\none\n~~~\ntwo\n```\nend", "one\n~~~\ntwo\nend"],
            ["```text\r\none\r\n```", "one\r\n"],
            ["**Bold** and `<b>code</b>` and [notes](url)", "Bold and <b>code</b> and notes"],
            ["**`<b>bold code</b>`**", "<b>bold code</b>"],
            ["[Run `**literal**`](url)", "Run **literal**"],
            ["`<b>a</b>` and `**b**`", "<b>a</b> and **b**"],
            ["x\u00000\u0000 `real`", "x0 real"],
            ["`&amp;` and &amp;", "&amp; and &"],
            ["```text\na\u202Eb\u0000c\n```", "abc\n"]
        ]) root._check(Notifications.plainText(example[0], 512) === example[1],
            "notification code keeps its literal contents: " + JSON.stringify(example[0]))
        root._check(Notifications._normalizeEntry({ body: "line1\nline2" }).body
                === "line1\nline2",
            "history text keeps the newlines a multi-line body needs")
        const escapedHistory = Notifications._normalizeEntry({
            summary: "&lt;b&gt;literal&lt;/b&gt;", body: "&amp;amp;\nsecond line"
        })
        const restoredEscapedHistory = Notifications._normalizeEntry(escapedHistory, true)
        root._check(escapedHistory.summary === "<b>literal</b>"
                && restoredEscapedHistory.summary === escapedHistory.summary
                && restoredEscapedHistory.body === "&amp;\nsecond line",
            "restoring stored plain text preserves literal markup and entities without decoding again")
        root._check(Notifications._normalizeEntry({ body: "a\u202Eb" }, true).body === "ab",
            "stored plain text is still stripped of misleading direction controls")
        const safeHistoryNumbers = Notifications._normalizeEntry({
            id: "not-a-number", urgency: Infinity, time: "Infinity"
        })
        root._check(safeHistoryNumbers.id === -1 && safeHistoryNumbers.urgency === 1
                && safeHistoryNumbers.time === 0,
            "history replaces non-finite numeric roles with safe defaults")
        const boundedHistoryNumbers = Notifications._normalizeEntry({
            id: 12.9, urgency: 99, time: -1
        })
        root._check(boundedHistoryNumbers.id === 12 && boundedHistoryNumbers.urgency === 2
                && boundedHistoryNumbers.time === 0,
            "history bounds numeric roles before inserting them into the model")
        const restoredSeen = NotificationHistory.seenMapFrom(JSON.parse(
            '{"1":true,"2":"true","-1":true,"2147483648":true,"__proto__":true}'))
        root._check(Object.getPrototypeOf(restoredSeen) === null
                && restoredSeen["1"] === true
                && Object.keys(restoredSeen).length === 1,
            "notification restore accepts only boolean read flags for valid ids")
        const restoredTimes = NotificationHistory.timesMapFrom({
            "1": 1234, "2": "5678", "03": 9, "4": Infinity, "5": -1
        })
        root._check(Object.getPrototypeOf(restoredTimes) === null
                && restoredTimes["1"] === 1234 && restoredTimes["2"] === 5678
                && Object.keys(restoredTimes).length === 2,
            "notification restore keeps only finite timestamps for valid ids")

        const historySchema = ShellSettings.schemaFor("notifHistoryLimit")
        root._check(historySchema !== null && historySchema.max === 100,
            "the notification history limit still declares a schema ceiling")
        root._check(NotificationHistory.capacityFor(20, 100, false) === 100
                && NotificationHistory.capacityFor(20, 100, true) === 20,
            "history restores against the schema ceiling until settings load, then the limit")
        root._check(NotificationHistory.capacityFor(100, 100, false) === 100
                && NotificationHistory.capacityFor(1, 100, true) === 5,
            "a configured limit is never widened past the ceiling nor trimmed below the floor")

        const savedLimit = ShellSettings.notifHistoryLimit
        const unreadWas = { missed: Notifications.missedRows, fresh: Notifications.newRows }
        Notifications.missedRows = []
        Notifications.newRows = []
        Notifications.clearHistory()
        ShellSettings.notifHistoryLimit = 5
        for (let i = 0; i < 12; i++)
            Notifications._prependHistory({ id: i, appName: "probe", summary: "s" + i, time: 1 })
        root._check(Notifications.historyCount === 5,
            "history stops growing at the configured limit")
        root._check(Notifications.historyModel.get(0).summary === "s11",
            "the newest history entry is first")
        // at capacity an insert and a trim cancel out in the count, so anything deriving
        // rows from history has to watch the revision or it freezes on a full list
        const revAtCap = Notifications.historyRevision
        const countAtCap = Notifications.historyCount
        Notifications._prependHistory({ id: 99, appName: "probe", summary: "s99", time: 1 })
        root._check(Notifications.historyCount === countAtCap
                && Notifications.historyRevision === revAtCap + 1,
            "a full history reports one revision per insert even when its count cannot move")
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 251, appName: "Chat", summary: "third", time: 30 })
        Notifications._prependHistory({ id: 250, appName: "Chat", summary: "second", time: 20 })
        Notifications._prependHistory({ id: 249, appName: "Chat", summary: "first", time: 10 })
        Notifications._prependHistory({ id: 252, appName: "Chat", summary: "fourth", time: 30 })
        root._check(["fourth", "third", "second", "first"].every((s, i) =>
                Notifications.historyModel.get(i).summary === s),
            "history lists a burst by arrival even when its popups close newest first")
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 271, appName: "Chat", summary: "from a clock ahead", time: Date.now() + 3600000 })
        Notifications._prependHistory({ id: 272, appName: "Chat", summary: "now", time: Date.now() })
        root._check(Notifications.historyModel.get(0).id === 272,
            "a new arrival stays above a row dated after now by a clock that went back")
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 261, appName: "Agent", summary: "Approval requested", time: 10 })
        Notifications._prependHistory({ id: 262, appName: "Agent", summary: "Approval requested", time: 20 })
        Notifications._prependHistory({ id: 260, appName: "Agent", summary: "Approval requested", time: 5 })
        root._check(Notifications.historyCount === 1 && Notifications.historyModel.get(0).id === 262,
            "a sender repeating itself word for word keeps one row at its latest time")
        Notifications._prependHistory({ id: 263, appName: "Agent", summary: "Approval requested", body: "make", time: 30 })
        Notifications._prependHistory({ id: 264, appName: "Shell", summary: "Approval requested", time: 40 })
        Notifications._prependHistory({ id: 265, appName: "Agent", summary: "Approval requested", time: 50 })
        root._check([265, 264, 263, 262].every((id, i) => Notifications.historyModel.get(i).id === id),
            "a repeat with another body, another sender or a row between them keeps its own row")
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 275, appName: "Agent", desktopEntry: "agent.one",
            summary: "Approval requested", urgency: 1, time: 20 })
        Notifications._prependHistory({ id: 276, appName: "Agent", desktopEntry: "agent.one",
            summary: "Approval requested", urgency: 2, time: 10 })
        Notifications._prependHistory({ id: 277, appName: "Agent", desktopEntry: "agent.two",
            summary: "Approval requested", urgency: 1, time: 30 })
        root._check(Notifications.historyCount === 3
                && [277, 275, 276].every((id, i) => Notifications.historyModel.get(i).id === id),
            "history keeps changes in urgency or desktop entry even when notification text and app name match")
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 201, appName: "Alpha", summary: "a1", time: 1 })
        Notifications._prependHistory({ id: 202, appName: "Beta",  summary: "b1", time: 1 })
        Notifications._prependHistory({ id: 203, appName: "Alpha", summary: "a2", time: 1 })
        const apps = Notifications.historyApps
        root._check(apps.length === 2 && apps[0].appName === "Alpha"
                && apps[0].count === 2 && apps[1].count === 1,
            "the history app list counts each sender and leads with the most recent")
        const alphaRows = []
        for (let i = 0; i < Notifications.historyCount; i++) {
            const row = Notifications.historyModel.get(i)
            if (row.appName === "Alpha") alphaRows.push({ id: row.id, time: row.time,
                appName: row.appName, appIcon: row.appIcon, desktopEntry: row.desktopEntry,
                summary: row.summary, body: row.body, urgency: row.urgency })
        }
        Notifications.clearHistoryEntries(alphaRows)
        root._check(Notifications.historyCount === 1
                && Notifications.historyModel.get(0).appName === "Beta",
            "clearing one sender leaves the rest of the history alone")

        // a count carried in the rail's array would rebuild every row on each arrival and
        // re-resolve its icon, so only the identities may live in the model
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 211, appName: "Alpha", summary: "a1", time: 1 })
        Notifications._prependHistory({ id: 212, appName: "Beta",  summary: "b1", time: 2 })
        const railBefore = root._railNames()
        // stays under the capacity this block configured, or a trim would drop the oldest
        // sender and change the row list for a reason that has nothing to do with counts
        for (let i = 0; i < 2; i++)
            Notifications._prependHistory({
                id: 220 + i, appName: "Beta", summary: "b" + i, time: 10 + i
            })
        root._check(root._sameStrings(railBefore, root._railNames())
                && Notifications.historyApps[0].count === 3,
            "repeat arrivals from the leading app move its count, not the rail's row list")
        Notifications._prependHistory({ id: 230, appName: "Gamma", summary: "g", time: 20 })
        root._check(!root._sameStrings(railBefore, root._railNames())
                && root._railNames().length === 4,
            "a sender the rail has never shown does change its row list")

        // the guard that matters: the rail's model must hold bare identities. A file-url
        // component reaches its own empty Notifications copy, so the contents are not the
        // point here — the element type is
        const navComponent = Qt.createComponent("file://"
            + Quickshell.shellDir + "/modules/menu/RecentNav.qml")
        const nav = navComponent.status === Component.Ready
            ? navComponent.createObject(root) : null
        root._check(nav !== null, "the app rail is available to the behavior probe")
        if (nav !== null) {
            const model = nav._names
            let allStrings = model.length > 0
            for (let i = 0; i < model.length; i++)
                if (typeof model[i] !== "string") allStrings = false
            root._check(allStrings,
                "the app rail's model carries identities, not rows that bake in a count")
            root._check(Object.getPrototypeOf(nav._appsByName) === null
                    && nav._appFor("constructor") === null,
                "the app rail index cannot mistake a JavaScript built-in for a sender")
            nav._appsByName["constructor"] = { appName: "constructor", count: 7 }
            nav._appsByName["__proto__"] = { appName: "__proto__", count: 3 }
            root._check(nav._countFor("constructor") === 7
                    && nav._countFor("__proto__") === 3
                    && nav._appFor("missing sender") === null,
                "indexed app counts preserve literal sender identities and missing results")
            const railRows = () => {
                const rows = {}
                const walk = item => {
                    if (typeof item.modelData === "string" && item.isAll !== undefined) rows[item.modelData] = item
                    for (const child of item.children) walk(child)
                }
                walk(nav)
                return rows
            }
            nav._names = ["", "Alpha", "Beta", "Gamma"]
            const railBefore = railRows()
            nav._names = ["", "Gamma", "Alpha", "Beta"]
            const railAfter = railRows()
            root._check(railBefore["Alpha"] && railAfter["Alpha"] === railBefore["Alpha"]
                    && railAfter["Gamma"] === railBefore["Gamma"],
                "a sender moving up the app rail keeps every row, so icons and focus survive")
            railAfter["Alpha"].parent.forceLayout()
            root._check(railAfter["Gamma"].y < railAfter["Alpha"].y && railAfter["Alpha"].y < railAfter["Beta"].y,
                "the app rail draws its rows in the new order")
            nav._names = ["", "Gamma", "Beta"]
            const railRemoved = railRows()
            root._check(railRemoved["Alpha"] === undefined && railRemoved["Beta"] === railBefore["Beta"],
                "a sender leaving the app rail takes only its own row")
            nav.destroy()
        }

        // the notifications page draws from a mirror of history, and a reassigned list
        // model resets the view: an arrival the filter excludes must not touch a row
        Notifications.clearHistory()
        const filteredComponent = Qt.createComponent("file://"
            + Quickshell.shellDir + "/modules/menu/FilteredHistory.qml")
        const filtered = filteredComponent.status === Component.Ready
            ? filteredComponent.createObject(root) : null
        root._check(filtered !== null,
            "the notifications page mirror is available to the behavior probe")
        if (filtered !== null) {
            // a file-url component resolves its own imports, so the singleton it would
            // reach is a second copy: hand it the model the probe is driving
            filtered.source = Notifications.historyModel
            Notifications._prependHistory({ id: 301, appName: "Alpha", summary: "a1", time: 10 })
            Notifications._prependHistory({ id: 302, appName: "Beta",  summary: "b1", time: 11 })
            filtered.revision = Notifications.historyRevision
            root._check(filtered.count === 2, "an empty filter mirrors the whole history")
            const ownRow = { id: 7, appName: "A", summary: "s", body: "", time: 1, sessionCurrent: true }
            root._check(filtered._copy(ownRow).sessionCurrent === true
                    && filtered._copy({ id: 7, time: 1 }).sessionCurrent === false
                    && filtered._key(ownRow) !== filtered._key(Object.assign({}, ownRow, { sessionCurrent: false })),
                "a mirrored row says whether its id is this session's, which its window and its new dot go by")

            filtered.filter = "Alpha"
            root._check(filtered.count === 1
                    && filtered.model.get(0).summary === "a1",
                "a filter mirrors only the rows its app sent")

            let edits = filtered.inserts + filtered.removes
            Notifications._prependHistory({ id: 303, appName: "Beta", summary: "b2", time: 12 })
            filtered.revision = Notifications.historyRevision
            root._check(filtered.count === 1
                    && filtered.inserts + filtered.removes === edits,
                "an arrival another app sent leaves every filtered row in place")

            edits = filtered.inserts + filtered.removes
            Notifications._prependHistory({ id: 304, appName: "Alpha", summary: "a2", time: 13 })
            filtered.revision = Notifications.historyRevision
            root._check(filtered.count === 2
                    && filtered.model.get(0).summary === "a2"
                    && filtered.inserts + filtered.removes === edits + 1,
                "an arrival the filter keeps costs one row, not a rebuilt list")

            edits = filtered.inserts + filtered.removes
            filtered.sync()
            root._check(filtered.inserts + filtered.removes === edits,
                "re-syncing an unchanged history edits nothing")

            filtered.filter = ""
            root._check(filtered.count === 4, "clearing the filter mirrors every row again")

            // at capacity an arrival inserts and trims in one revision, so the mirror has
            // to move both ends and still leave the rows between them alone
            const cap = Notifications._historyCapacity
            Notifications.clearHistory()
            for (let i = 0; i < cap; i++)
                Notifications._prependHistory({
                    id: 600 + i, appName: "Cap", summary: "c" + i, time: 100 + i
                })
            filtered.revision = Notifications.historyRevision
            const full = filtered.count
            edits = filtered.inserts + filtered.removes
            Notifications._prependHistory({ id: 700, appName: "Cap", summary: "newest", time: 999 })
            filtered.revision = Notifications.historyRevision
            root._check(filtered.count === full
                    && filtered.model.get(0).summary === "newest"
                    && filtered.inserts + filtered.removes === edits + 2,
                "a full history moves only the row that arrived and the row that fell off")
            Notifications.clearHistory()
            Notifications._prependHistory({ id: 801, appName: "Mail", summary: "Release ready",
                body: "Review the deployment notes", time: 1001 })
            Notifications._prependHistory({ id: 802, appName: "Chat", summary: "Release discussion",
                body: "Bring the notes", time: 1002 })
            Notifications._prependHistory({ id: 803, appName: "Māil", summary: "Lunch in Kraków",
                body: "Meet at 12:00 [cafe] Café re\u0301sume\u0301 Привет 👩‍💻", time: 1003 })
            filtered.revision = Notifications.historyRevision
            filtered.query = "  RELEASE   notes  "
            root._check(filtered.count === 2,
                "history search ignores case and whitespace and matches words across title and body")
            filtered.filter = "Mail"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 801,
                "history search intersects the selected app filter")
            filtered.filter = ""
            filtered.query = "mail deployment"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 801,
                "history search includes the sender alongside message text")
            filtered.query = "[cafe]"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803,
                "history search treats punctuation as literal text")
            edits = filtered.inserts + filtered.removes
            filtered.query = "mail krakow resume"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803
                    && filtered.model.get(0).appName === "Māil"
                    && filtered.model.get(0).summary === "Lunch in Kraków"
                    && filtered.inserts + filtered.removes === edits,
                "history search folds accents across sender, title and combining-mark body text without rebuilding a matching row")
            filtered.query = "KRAKÓW RÉSUMÉ"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803,
                "accented uppercase queries match composed and decomposed notification text")
            filtered.filter = "Mail"
            root._check(filtered.count === 0,
                "accent-insensitive history search keeps the app filter's exact sender identity")
            filtered.filter = "Māil"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803,
                "an exact accented sender filter intersects the normalized search")
            filtered.filter = ""
            filtered.query = "ПРИВЕТ 👩‍💻"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803,
                "history search preserves non-Latin text and joined emoji")
            filtered.query = "missing message"
            root._check(filtered.count === 0, "unmatched history search leaves an empty result")
            filtered.query = "  \t "
            root._check(filtered.count === 3, "whitespace-only search shows all history")
            const stableContentKey = filtered.model.get(0).contentKey
            filtered.sync()
            root._check(typeof stableContentKey === "string"
                    && filtered.model.get(0).contentKey === stableContentKey
                    && filtered.snapshot()[0].contentKey === undefined,
                "history caches row keys without exposing them in clear snapshots")
            const originalSearchBody = Notifications.historyModel.get(0).body
            filtered.query = "searchable marker"
            Notifications.historyModel.setProperty(0, "body", "Updated searchable marker")
            filtered.sync()
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803,
                "a manual history sync searches the edited message text")
            Notifications.historyModel.setProperty(0, "body", "Replaced with fresh text")
            filtered.revision++
            root._check(filtered.count === 0,
                "a history revision drops the old match without changing the query")
            filtered.query = "fresh text"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 803
                    && filtered.model.get(0).contentKey !== stableContentKey,
                "an in-place source update refreshes the cached key and search results")
            Notifications.historyModel.setProperty(0, "body", originalSearchBody)
            filtered.revision++
            filtered.query = ""
            filtered.active = false
            filtered.query = "release"
            root._check(filtered.count === 3, "hidden history defers search reconciliation")
            filtered.active = true
            root._check(filtered.count === 2, "reopening history applies the pending search")
            edits = filtered.inserts + filtered.removes
            Notifications._prependHistory({ id: 804, appName: "Music", summary: "Playing",
                body: "Another song", time: 1004 })
            filtered.revision = Notifications.historyRevision
            root._check(filtered.count === 2 && filtered.inserts + filtered.removes === edits,
                "an arrival excluded by search leaves matching delegates untouched")

            const snapshot = filtered.snapshot()
            Notifications._prependHistory({ id: 805, appName: "Mail", summary: "Release tomorrow",
                body: "New notes", time: 1005 })
            filtered.revision = Notifications.historyRevision
            root._check(filtered.count === 3 && snapshot.length === 2,
                "a clear snapshot stays fixed when matching notifications arrive")
            const beforeClear = Notifications.historyRevision
            Notifications.clearHistoryEntries(snapshot)
            filtered.revision = Notifications.historyRevision
            root._check(Notifications.historyCount === 3 && filtered.count === 1
                    && filtered.model.get(0).id === 805
                    && Notifications.historyRevision === beforeClear + 1,
                "clearing search results preserves unrelated rows and later arrivals in one revision")
            Notifications.clearHistoryEntries(snapshot)
            root._check(Notifications.historyRevision === beforeClear + 1,
                "clearing an already removed snapshot does not change history")
            const changedSnapshot = filtered.snapshot()
            Notifications.historyModel.setProperty(0, "body", "Updated after confirmation")
            Notifications.clearHistoryEntries(changedSnapshot)
            root._check(Notifications.historyCount === 3
                    && Notifications.historyModel.get(0).body === "Updated after confirmation",
                "a notification updated after confirmation survives clearing an older snapshot")

            Notifications.clearHistory()
            Notifications._prependHistory({ id: 806, appName: "Chromium", webOrigin: "calendar.example",
                summary: "Reminder", time: 1006 })
            Notifications._prependHistory({ id: 807, appName: "Chromium", webOrigin: "work.example",
                summary: "Reminder", time: 1007 })
            filtered.revision = Notifications.historyRevision
            filtered.query = "Reminder"
            root._check(filtered.count === 2 && filtered.model.get(1).groupStart,
                "the same message from two sites keeps two history rows with distinct headers")
            filtered.query = "calendar.example"
            root._check(filtered.count === 1 && filtered.model.get(0).webOrigin === "calendar.example",
                "history search finds a browser notification by site")

            // the rail chip, the clear-by-app filter and the row label all have to spell a
            // nameless sender the same way, or search misses what the row visibly says
            Notifications.clearHistory()
            Notifications._prependHistory({ id: 810, appName: "", summary: "Disk almost full",
                body: "Only 2GB left", time: 1010 })
            filtered.revision = Notifications.historyRevision
            filtered.query = ""
            const nameless = Notifications.historyApps
            root._check(nameless.length === 1
                    && nameless[0].appName === filtered.identityOf(
                        Notifications.historyModel.get(0).appName),
                "the app rail and the history row name a sender-less notification alike")
            filtered.query = filtered.identityOf("")
            root._check(filtered.count === 1,
                "history search finds a sender-less notification by the name its row shows")
            filtered.query = ""

            // rows lay out from flags on the model, so a flag has to follow its neighbours
            const flagsOf = () => {
                const out = []
                for (let i = 0; i < filtered.count; i++) {
                    const r = filtered.model.get(i)
                    out.push((r.first ? "F" : "-") + (r.showSection ? "S" : "-")
                        + (r.groupStart ? "<" : "-") + (r.groupEnd ? ">" : "-"))
                }
                return out.join(" ")
            }
            const dayMs = 86400000
            const today = new Date(2026, 8, 24, 12, 0).getTime()
            Notifications.clearHistory()
            Notifications._prependHistory({ id: 901, appName: "Chat", summary: "old", time: today - dayMs })
            Notifications._prependHistory({ id: 902, appName: "Mail", summary: "invoice", time: today - 3000 })
            Notifications._prependHistory({ id: 903, appName: "Chat", summary: "two", time: today - 2000 })
            Notifications._prependHistory({ id: 904, appName: "Chat", summary: "one", time: today - 1000 })
            filtered.revision = Notifications.historyRevision
            root._check(flagsOf() === "FS<- ---> --<> -S<>",
                "a run of one app shares a card, and a new day starts a section and a card")
            filtered.query = "two"
            root._check(flagsOf() === "FS<>",
                "a row left alone by a search becomes the first row, its own section and card")
            filtered.query = ""
            root._check(flagsOf() === "FS<- ---> --<> -S<>",
                "clearing a search puts every neighbour's flags back")
            Notifications._prependHistory({ id: 905, appName: "Chat", summary: "alert",
                urgency: 2, time: today })
            filtered.revision = Notifications.historyRevision
            root._check(flagsOf() === "FS<> --<- ---> --<> -S<>",
                "a critical row stands alone and demotes the old first row without a rebuild")
            filtered.sync()
            root._check(flagsOf() === "FS<> --<- ---> --<> -S<>",
                "an unchanged history keeps critical and day boundaries intact")
            Notifications._prependHistory({ id: 906, appName: "Chat", summary: "second alert",
                urgency: 2, time: today + 1000 })
            filtered.revision = Notifications.historyRevision
            root._check(flagsOf().startsWith("FS<> --<> --<- --->"),
                "consecutive critical notifications each keep a separate card")
            // Reconciliation should preserve rows when order changes, and batch
            // adjacent removals instead of notifying the view once per entry.
            filtered.query = ""
            filtered.filter = ""
            const beforeReorder = filtered.snapshot()
            edits = filtered.inserts + filtered.removes
            let countChanges = 0
            const countChanged = () => { countChanges++ }
            filtered.model.countChanged.connect(countChanged)
            Notifications.historyModel.move(2, 0, 1)
            filtered.revision++
            root._check(filtered.model.get(0).id === beforeReorder[2].id
                    && filtered.model.get(1).id === beforeReorder[0].id
                    && filtered.inserts + filtered.removes === edits && countChanges === 0,
                "reordering history moves existing rows without inserts, removals or count changes")
            root._check(flagsOf() === "FS<> --<> --<> --<> --<>",
                "moving a normal row between critical rows recomputes every group boundary")
            Notifications.historyModel.move(0, 2, 1)
            filtered.revision++
            root._check(filtered.inserts + filtered.removes === edits && countChanges === 0
                    && flagsOf().startsWith("FS<> --<> --<- --->"),
                "restoring history order reuses every row and restores grouping")
            const removedBefore = filtered.removes
            countChanges = 0
            filtered.query = "no matching history entries"
            root._check(filtered.count === 0 && countChanges === 1
                    && filtered.removes === removedBefore + beforeReorder.length,
                "an empty search result removes a contiguous history in one model operation")
            countChanges = 0
            filtered.query = ""
            root._check(filtered.count === beforeReorder.length && countChanges === 1,
                "clearing search restores a contiguous history in one model operation")
            countChanges = 0
            filtered.query = "alert"
            root._check(filtered.count === 2 && countChanges === 1
                    && filtered.model.get(0).id === 906 && filtered.model.get(1).id === 905,
                "search removes a trailing run together and keeps matching rows")
            filtered.query = ""
            countChanges = 0
            filtered.query = "two"
            root._check(filtered.count === 1 && countChanges === 2
                    && filtered.model.get(0).id === 903 && flagsOf() === "FS<>",
                "search batches removals on both sides of a retained row")
            filtered.model.countChanged.disconnect(countChanged)
            const replacementSearchEntry = { id: 999, time: 100, urgency: 1,
                appName: "Replacement", summary: "New source", body: "Fresh message",
                appIcon: "", desktopEntry: "" }
            filtered.source = { count: 1, get: function() { return replacementSearchEntry } }
            filtered.query = "fresh message"
            root._check(filtered.count === 1 && filtered.model.get(0).id === 999,
                "replacing a history source searches the new source")
            filtered.source = null
            root._check(filtered.count === 0, "removing the history source clears its results")
            filtered.destroy()
        }

        // Individual deletion and Clear must both keep a row updated after its snapshot.
        for (const changedRole of [{ key: "body", value: "Updated body" },
                { key: "urgency", value: 2 }, { key: "appIcon", value: "updated-icon" },
                { key: "desktopEntry", value: "org.example.Updated" }]) {
            Notifications.clearHistory()
            Notifications._prependHistory({ id: 70, time: 1,
                appName: "Probe", summary: "Same summary", body: "Original body" })
            const oldEntry = Notifications._normalizeEntry(Notifications.historyModel.get(0), true)
            Notifications.historyModel.setProperty(0, changedRole.key, changedRole.value)
            const revisionBeforeDelete = Notifications.historyRevision
            Notifications.removeFromHistory(oldEntry)
            Notifications.clearHistoryEntries([oldEntry])
            root._check(Notifications.historyCount === 1
                    && Notifications.historyRevision === revisionBeforeDelete,
                "stale history deletion preserves an updated " + changedRole.key)
            if (Notifications.historyCount > 0) {
                const currentEntry = Notifications._normalizeEntry(Notifications.historyModel.get(0), true)
                Notifications.removeFromHistory(currentEntry)
            }
            root._check(Notifications.historyCount === 0,
                "a current history snapshot can delete the updated " + changedRole.key)
        }

        Notifications.clearHistory()
        Notifications._prependHistory({
            id: 71, appName: "Probe", summary: "Earlier session", time: 1
        })
        const archivedNotification = {
            transient: false, appName: "Probe", appIcon: "", desktopEntry: "",
            summary: "Current session", body: "", urgency: 1
        }
        const escapedNotification = Object.assign({}, archivedNotification, {
            summary: "&lt;b&gt;literal&lt;/b&gt;", body: "&amp;amp;"
        })
        Notifications._archiveNotification(escapedNotification, 72, 2, false)
        root._check(Notifications.historyModel.get(0).summary === "<b>literal</b>"
                && Notifications.historyModel.get(0).body === "&amp;",
            "archiving sender text bounds and decodes it only once")
        Notifications.removeFromHistory(0)
        const firstArchive = Notifications._archiveNotification(
            archivedNotification, 71, 2, false)
        archivedNotification.summary = "Current session update"
        const replacementArchive = Notifications._archiveNotification(
            archivedNotification, 71, 3, false)
        Notifications._noteMissed(71)
        const missedBefore = Notifications.missedCount
        const missedReplaced = Notifications._archiveNotification(archivedNotification, 71, 3, false)
        root._check(missedReplaced && Notifications.missedCount === missedBefore - 1 && Notifications.missedRows.indexOf(71) < 0,
            "an update that takes a missed row's place counts as the missed one")
        root._check(firstArchive && !replacementArchive
                && Notifications.historyCount === 2
                && Notifications.historyModel.get(0).summary === "Current session update"
                && Notifications.historyModel.get(0).sessionCurrent
                && Notifications.historyModel.get(1).summary === "Earlier session"
                && !Notifications.historyModel.get(1).sessionCurrent,
            "a reused server id coalesces this session's updates without replacing restored history")
        ShellSettings.notifHistoryLimit = 20
        for (let i = 0; i < 15; i++)
            Notifications._prependHistory({ id: 100 + i, appName: "probe", summary: "t" + i, time: 1 })
        let trimCountChanges = 0
        const noteTrim = () => { trimCountChanges++ }
        Notifications.historyModel.countChanged.connect(noteTrim)
        ShellSettings.notifHistoryLimit = 7
        Notifications.historyModel.countChanged.disconnect(noteTrim)
        root._check(Notifications.historyCount === 7,
            "lowering the limit trims history that is already stored")
        root._check(trimCountChanges === 1,
            "lowering the history limit removes the excess rows in one model edit")
        Notifications.clearHistory()

        // rows are newest first; the app holding the most gives up its oldest, and among equals the
        // one whose oldest row is oldest overall. Names are keyed as the rail keys them
        root._check(JSON.stringify(NotificationHistory.evictions(
                    ["Chat", "Chat", "Mail", "Chat", "Shot", " Chat "], 4)) === "[5,3]"
                && JSON.stringify(NotificationHistory.evictions(["A", "B", "A", "B"], 3)) === "[3]"
                && JSON.stringify(NotificationHistory.evictions(["", "Unknown", "X"], 2)) === "[1]"
                && NotificationHistory.evictions(["A", "B"], 5).length === 0,
            "a full history evicts the oldest row of the app holding the most rows")
        root._check(Notifications.caseOnlyLabel("discord", "Discord") === "Discord"
                && Notifications.caseOnlyLabel("kitty", "kitty") === "kitty"
                && Notifications.caseOnlyLabel("spotify", "Spotify (Launcher)") === "spotify"
                && Notifications.caseOnlyLabel("Firefox", "FIREFOX") === "Firefox"
                && Notifications.caseOnlyLabel("discord", "") === "discord"
                && Notifications.appLabel("") === "" && Notifications.appLabel("Studio Notes") === "Studio Notes"
                && Notifications.appLabel("silere-no-such-app") === "silere-no-such-app",
            "a lowercase app name takes its desktop entry's spelling, never another name")
        root._check(Notifications.shownSummary(" kitty ", "Command make finished with status: 0.", "Kitty") === ""
                && Notifications.shownSummary("kitty", "", "kitty") === "kitty"
                && Notifications.shownSummary("kitty: build done", "status 0", "kitty") === "kitty: build done"
                && Notifications.shownSummary("Mail", "1 new", "") === "Mail",
            "a title that only repeats its sender's name gives the title line to the message, never leaving it blank")
        ShellSettings.notifHistoryLimit = 5
        Notifications._prependHistory({ id: 9801, appName: "Shot", summary: "saved", time: 1 })
        Notifications._prependHistory({ id: 9802, appName: "Mail", summary: "done", time: 2 })
        for (let i = 0; i < 10; i++)
            Notifications._prependHistory({ id: 9810 + i, appName: "Chat", summary: "m" + i, time: 10 + i })
        const keptRows = []
        for (let i = 0; i < Notifications.historyCount; i++) keptRows.push(Notifications.historyModel.get(i).summary)
        root._check(keptRows.join(",") === "m9,m8,m7,done,saved",
            "a busy chat keeps its newest rows without pushing other apps out of history (" + keptRows + ")")
        Notifications.clearHistory()
        ShellSettings.notifHistoryLimit = savedLimit
        Notifications.missedRows = unreadWas.missed
        Notifications.newRows = unreadWas.fresh

        const historyPersistentWas = ShellSettings.notifHistoryPersistent
        ShellSettings.notifHistoryPersistent = false
        Notifications._prependHistory({ id: 9901, appName: "Probe",
            summary: "Memory only", time: 9901, sessionCurrent: true })
        Notifications._saveHistory()
        root._check(Notifications.historyCount === 1
                && JSON.parse(Notifications._serializeDisk()).history.length === 0,
            "history remains in memory without putting notification text into the disk payload")
        ShellSettings.notifHistoryPersistent = true
        const historyPayload = Notifications._serializeDisk()
        root._check(JSON.parse(historyPayload).history[0].summary === "Memory only",
            "enabling history persistence captures rows accumulated while it was off")
        Notifications._saveHistory()
        root._check(Notifications._serializeDisk() === historyPayload,
            "saving an unchanged history keeps the same payload")
        Notifications._prependHistory({ id: 9902, appName: "Probe",
            summary: "New revision", time: 9902, sessionCurrent: true })
        Notifications._saveHistory()
        root._check(JSON.parse(Notifications._serializeDisk()).history[0].summary === "New revision",
            "a changed history refreshes the serialized payload")
        Notifications._prependHistory({ id: 9903, appName: "Probe", summary: "Restored", time: 9900 })
        ShellSettings.notifHistoryPersistent = false
        root._check(Notifications.historyCount === 2
                && Notifications.historyModel.get(0).summary === "New revision"
                && Notifications.historyModel.get(1).summary === "Memory only"
                && JSON.parse(Notifications._serializeDisk()).history.length === 0,
            "disabling history persistence clears restored history and the disk payload but keeps this session's rows")
        Notifications.clearHistory()
        ShellSettings.notifHistoryPersistent = historyPersistentWas

        const savedDnd = ShellSettings.dndSchedule
        const savedFrom = ShellSettings.dndFrom
        const savedTo = ShellSettings.dndTo
        ShellSettings.dndSchedule = true
        ShellSettings.dndFrom = 9
        ShellSettings.dndTo = 9
        root._check(!Notifications.inQuietHours,
            "a quiet-hours range starting and ending on one hour silences nothing")
        const dateWas = DateTime.currentDate
        const quietAt = hours => hours.map(h => {
            DateTime.currentDate = new Date(2026, 9, 11, h)
            return Notifications.inQuietHours ? 1 : 0
        }).join("")
        ShellSettings.dndFrom = 22
        ShellSettings.dndTo = 7
        const overnight = quietAt([21, 22, 23, 0, 6, 7, 12])
        ShellSettings.dndFrom = 9
        ShellSettings.dndTo = 17
        const daytime = quietAt([8, 9, 16, 17, 23])
        DateTime.currentDate = dateWas
        root._check(overnight === "0111100" && daytime === "01100",
            "quiet hours run from their first hour up to their last, also across midnight (" + overnight + " " + daytime + ")")
        ShellSettings.dndFrom = savedFrom
        ShellSettings.dndTo = savedTo
        ShellSettings.dndSchedule = savedDnd

        // an app picked in History goes with the menu, as its search does: the missed-notification badge opens every app
        const filterWas = { open: MenuState.open, tab: MenuState.activeTab }
        MenuState.showTab(MenuState.recentTab)
        MenuState.setRecentFilter("Chat")
        MenuState.selectTab(MenuState.homeTab)
        MenuState.selectTab(MenuState.recentTab)
        const filterKeptWhileOpen = MenuState.recentFilter === "Chat"
        MenuState.close()
        const filterKeptWhileClosing = MenuState.recentFilter === "Chat"
        MenuState.showTab(MenuState.recentTab)
        root._check(filterKeptWhileOpen && filterKeptWhileClosing && MenuState.open && MenuState.recentFilter === "",
            "a history app filter survives a tab switch, stays put while the menu closes and is gone when it reopens")
        const missedWas = { count: Notifications.missedCount, dnd: ShellSettings.dnd }
        ShellSettings.dnd = true
        MenuState.selectTab(MenuState.homeTab)
        Notifications.missedCount = 1
        Notifications.missedRows = []
        Notifications._noteMissed(9101)
        Notifications._noteMissed(9102)
        const missedKeptOnHome = Notifications.missedCount === 3
        MenuState.selectTab(MenuState.recentTab)
        root._check(Notifications.isNew({ id: 9102, sessionCurrent: true }) && !Notifications.isNew({ id: 9102, sessionCurrent: false })
                && !Notifications.isNew({ id: 9103, sessionCurrent: true }) && Notifications.missedRows.length === 0
                && Notifications.countedApps(["Mail", "Chat", "Mail", "Post", "Call"]) === "Mail 2 · Chat 1 · +2",
            "opening History marks the rows that were missed, and the clock counts them by app")
        root._check(missedKeptOnHome && Notifications.missedCount === 0 && Notifications.silencingActive,
            "opening History ends the missed count while Do Not Disturb stays on, so its badge never opens a page already read")
        const unread = Notifications.newRows.length
        const roomUnread = Notifications._historyCapacity
        Notifications.newRows = []
        root._check(unread === 2 && Notifications._historyCapacity === roomUnread - 2,
            "rows nobody has read come on top of History's limit until they are")
        const missedInFront = Notifications.missedOnArrival(true, false, "Chat")
        MenuState.setRecentFilter("Mail")
        const missedBehindFilter = Notifications.missedOnArrival(true, false, "Chat")
        const shownUnderOwnFilter = Notifications.missedOnArrival(true, false, " Mail ")
        MenuState.setRecentFilter("")
        MenuState.selectTab(MenuState.homeTab)
        root._check(!missedInFront && missedBehindFilter && !shownUnderOwnFilter
                && Notifications.missedOnArrival(true, false, "Chat")
                && Notifications.missedOnArrival(false, true, "Chat") && !Notifications.missedOnArrival(false, false, "Chat"),
            "a silenced notification whose row lands on the History page in front of you is not missed; behind another app's filter it is")
        ShellSettings.dnd = missedWas.dnd
        Notifications.newRows = []
        Notifications.missedCount = missedWas.count
        MenuState.setRecentFilter("")
        MenuState.selectTab(filterWas.tab)
        if (filterWas.open) MenuState.openUnanchored()
        else MenuState.close()
    }

    function _checksKeyboardNavigationAndAlerts(): void {
        const keyboard = keyboardFixtureFactory.createObject(root)
        keyboard.input.wait(1)
        const railComponent = Qt.createComponent("file://" + Quickshell.shellDir + "/modules/menu/RailNavItem.qml")
        const railItem = railComponent.status === Component.Ready
            ? railComponent.createObject(keyboard.toggle.parent, { glyph: "a", label: "Settings" }) : null
        root._check(railItem !== null, "a rail item is available to the behavior probe")
        if (railItem !== null) {
            const railPill = root._findTrayNode(railItem, item => item._keyboardFocus !== undefined)
            railItem.forceActiveFocus(Qt.TabFocusReason)
            const shownByTab = railItem.activeFocus && railPill._show
            railItem.labelPillEnabled = false
            const hiddenInDrawer = !railPill._show
            railItem.labelPillEnabled = true
            keyboard.toggle.forceActiveFocus(Qt.TabFocusReason)
            const hiddenAfterLeave = !railPill._show
            root._check(shownByTab && hiddenInDrawer && hiddenAfterLeave,
                "a rail icon reached by keyboard names itself, unless the drawer already does")
            railItem.labels = Qt.createComponent("file://" + Quickshell.shellDir + "/modules/menu/RailLabelGroup.qml").createObject(railItem)
            railItem.labels.quietItem = railItem
            railItem.forceActiveFocus(Qt.TabFocusReason)
            const railRing = root._findTrayNode(railItem, item => item.ringShown !== undefined)
            const quietOnEntry = railItem.activeFocus && !railPill._show && !railRing.ringShown
            keyboard.toggle.forceActiveFocus(Qt.TabFocusReason)
            railItem.forceActiveFocus(Qt.TabFocusReason)
            root._check(quietOnEntry && railItem.labels.quietItem === null && railPill._show && railRing.ringShown,
                "a keyboard open's first rail focus shows no ring or label over the selection, and both return once keys move")
            keyboard.toggle.forceActiveFocus(Qt.TabFocusReason)
            railItem.labels = null
            keyboard.input.mouseMove(railItem, 10, 10)
            keyboard.input.wait(120)
            const railHoverWorked = railItem.hovered
            railItem.forceActiveFocus(Qt.MouseFocusReason)
            keyboard.input.mouseMove(keyboard.slider, 10, 10)
            keyboard.input.wait(120)
            root._check(railHoverWorked && railItem.activeFocus && !railItem.hovered && !railPill._show,
                "a rail icon focused by the pointer does not pin its label open")
            railItem.destroy()
        }
        const chips = Qt.createComponent("file://" + Quickshell.shellDir + "/modules/menu/controls/ChoiceChipRow.qml").createObject(
            keyboard.toggle.parent, { y: 230, width: 400, label: "Sideways", currentValue: "a",
                model: [{ value: "a", label: "A" }, { value: "b", label: "B" }, { value: "c", label: "C" }] })
        keyboard.input.wait(1)
        const chip = letter => root._findTrayNode(chips, item => item.optionLabel === letter)
        chip("A").forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Right)
        const walked = chip("B").activeFocus
        keyboard.input.keyClick(Qt.Key_Left)
        const back = chip("A").activeFocus
        keyboard.input.keyClick(Qt.Key_Up)
        root._check(walked && back && !["A", "B", "C"].some(letter => chip(letter).activeFocus),
            "Left and Right walk a row of choices, and Up leaves it")
        chips.destroy()
        const powerComponent = Qt.createComponent("file://" + Quickshell.shellDir + "/modules/menu/PowerRailRow.qml")
        const powerFirst = powerComponent.createObject(keyboard.toggle.parent, { width: 200, label: "Lock" })
        const powerSecond = powerComponent.createObject(keyboard.toggle.parent, { width: 200, y: 40, label: "Sleep" })
        keyboard.input.wait(1)
        powerFirst.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Down)
        root._check(powerSecond.activeFocus, "arrow keys walk the power drawer like the rest of the rail")
        powerFirst.destroy()
        powerSecond.destroy()
        keyboard.requestActivate()
        keyboard.input.wait(80)
        keyboard.button.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Return)
        root._check(keyboard.actions === 1 && keyboard.button.activeFocusOnTab,
            "a real Enter key activates the shared button through its normal action")
        const keyOwner = root._findTrayNode(keyboard.button, item => item.canInteract !== undefined && item.handleKey !== undefined)
        const toggleOwner = root._findTrayNode(keyboard.toggle, item => item.canInteract !== undefined && item.handleKey !== undefined)
        const ringOf = owner => owner ? owner.children.find(child => child.sourceComponent !== undefined) : undefined
        root._check(!!ringOf(keyOwner) && !!ringOf(keyOwner).item && ringOf(keyOwner).item._stroke !== undefined
                && !!ringOf(toggleOwner) && ringOf(toggleOwner).item === null,
            "only the focused control builds its focus ring")
        keyOwner.interactive = false
        keyboard.input.wait(1)
        root._check(!keyboard.button.activeFocus && !keyboard.button.activeFocusOnTab,
            "a control that becomes inert releases keyboard focus and its tab stop")
        keyboard.input.keyClick(Qt.Key_Tab)
        root._check(keyboard.toggle.activeFocus,
            "Tab skips hidden and disabled controls and focuses the next usable row")
        root._check(ringOf(keyOwner).item === null && !!ringOf(toggleOwner).item,
            "the focus ring moves with the focus and is freed behind it")
        keyboard.input.keyClick(Qt.Key_Space)
        root._check(keyboard.toggle.checked, "Space toggles the focused setting")
        keyboard.slider.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Right)
        root._check(keyboard.slider.value === 0.5, "arrow keys adjust the focused slider by its own step")
        keyboard.input.keyClick(Qt.Key_End)
        root._check(keyboard.slider.value === 1, "End reaches the slider maximum")
        keyboard.select.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Return)
        keyboard.input.keyClick(Qt.Key_Down)
        keyboard.input.keyClick(Qt.Key_Return)
        root._check(keyboard.select.currentValue === 2 && !keyboard.select._open,
            "Enter and arrows choose an inline picker option without a pointer")
        keyboard.select.model = Array.from({ length: 40 }, (_, i) => ({ value: i, label: "Option " + i }))
        keyboard.select.currentValue = 17
        keyboard.input.mouseClick(keyboard.select, 20, keyboard.select._headerH / 2)
        keyboard.select.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Return)
        root._check(keyboard.select.currentValue === 17 && !keyboard.select._open,
            "Enter after opening a dropdown by pointer keeps its selected option")
        keyboard.select.currentValue = 0
        keyboard.select.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Return)
        keyboard.input.wait(Motion.normal + 60)
        const typedList = root._findTrayNode(keyboard.select, item => typeof item.positionViewAtIndex === "function")
        keyboard.input.keyClick(Qt.Key_End)
        const reachedEnd = typedList.currentIndex === 39
        keyboard.input.keyClick(Qt.Key_Home)
        const reachedHome = typedList.currentIndex === 0
        keyboard.input.keyClick(Qt.Key_PageDown)
        root._check(reachedEnd && reachedHome && typedList.currentIndex === 7,
            "Home, End and the page keys walk an open dropdown")
        for (const c of "option 17") keyboard.input.keyClick(c)
        root._check(typedList.currentIndex === 17 && keyboard.select._typed === "option 17"
                && keyboard.select._open,
            "typing finds a row, and a space in a name does not choose it")
        keyboard.input.keyClick(Qt.Key_Return)
        root._check(keyboard.select.currentValue === 17 && !keyboard.select._open
                && keyboard.select._typed === "",
            "Enter chooses the row typing found and clears the text")
        keyboard.input.keyClick(Qt.Key_Return)
        for (const c of "n 3") keyboard.input.keyClick(c)
        root._check(typedList.currentIndex === 3,
            "typing falls back to a match inside a name")
        keyboard.input.keyClick(Qt.Key_Backspace)
        root._check(keyboard.select._typed === "n ", "Backspace trims the typed text")
        keyboard.input.keyClick(Qt.Key_Return)
        keyboard.button.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.mouseMove(keyboard.select, 20, keyboard.select._headerH / 2)
        keyboard.input.mouseClick(keyboard.select, 20, keyboard.select._headerH / 2)
        keyboard.input.keyClick("o")
        root._check(keyboard.select.activeFocus && keyboard.select._pointerFocus && keyboard.select._typed === "o",
            "a dropdown opened by pointer hears typing without drawing a focus ring")
        keyboard.input.keyClick(Qt.Key_Return)
        keyboard.select.currentValue = 0
        keyboard.select.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Return)
        for (let i = 0; i < 12; i++) keyboard.input.keyClick(Qt.Key_Down)
        keyboard.input.wait(Motion.normal + 100)
        const keyboardList = root._findTrayNode(keyboard.select, item => typeof item.positionViewAtIndex === "function")
        const keyboardCursor = keyboardList.currentItem
        const cursorBounds = keyboardCursor ? keyboardCursor.mapToItem(keyboardList, 0, 0,
            keyboardCursor.width, keyboardCursor.height) : null
        root._check(keyboardList.currentIndex === 12 && cursorBounds && cursorBounds.y >= -0.5
                && cursorBounds.y + cursorBounds.height <= keyboardList.height + 0.5,
            "dropdown expansion keeps the keyboard cursor visible instead of jumping to the committed choice")
        keyboard.select._setOpen(false)
        keyboard.select.model = [
            { value: 0, label: "Apple" }, { value: 1, label: "Apricot" },
            { value: 2, label: "Banana" }, { value: 3, label: "Blueberry" },
            { value: 4, label: "Cafeteria" }, { value: 5, label: "Café Noir" }
        ]
        keyboard.select.currentValue = 0
        keyboard.select.forceActiveFocus(Qt.TabFocusReason)
        keyboard.input.keyClick(Qt.Key_Return)
        keyboard.input.keyClick("b")
        const firstInitial = keyboardList.currentIndex
        keyboard.input.keyClick("b")
        const secondInitial = keyboardList.currentIndex
        keyboard.input.keyClick("b")
        root._check(firstInitial === 2 && secondInitial === 3 && keyboardList.currentIndex === 2
                && keyboard.select._typed === "b",
            "repeating an initial cycles matching dropdown choices and wraps")
        keyboard.input.keyClick("l")
        root._check(keyboardList.currentIndex === 3 && keyboard.select._typed === "bl",
            "typing another letter resumes prefix search after cycling")
        keyboard.select._setOpen(false)
        keyboard.select._setOpen(true)
        keyboard.input.keyClick("b")
        keyboard.input.keyClick("l")
        keyboard.input.keyClick(Qt.Key_Backspace)
        root._check(keyboardList.currentIndex === 2 && keyboard.select._typed === "b",
            "Backspace updates the dropdown selection to match the corrected query")
        keyboard.select._typed = ""
        for (const character of "cafe noir") keyboard.input.keyClick(character)
        root._check(keyboardList.currentIndex === 5,
            "dropdown search finds accented labels from unaccented typing")
        keyboard.select._setOpen(false)
        keyboard.select._typeAhead("a")
        root._check(keyboard.select._typed === "",
            "a closed dropdown ignores retained typeahead requests")
        keyboard.select._setOpen(true)
        keyboard.select._typeAhead("x".repeat(1000))
        root._check(keyboard.select._typed.length <= 256,
            "dropdown typeahead keeps a bounded query while typing continues")
        keyboard.select._setOpen(false)
        keyboard.close()
        keyboard.destroy()

        const listKeyboard = listKeyboardWindowFactory.createObject(root)
        listKeyboard.requestActivate()
        listKeyboard.input.wait(60)
        listKeyboard.list.forceLayout()
        listKeyboard.list.currentItem.forceActiveFocus(Qt.TabFocusReason)
        listKeyboard.input.keyClick(Qt.Key_Down)
        listKeyboard.input.wait(30)
        root._check(listKeyboard.list.currentIndex === 3 && listKeyboard.list.currentItem.activeFocus,
            "list arrows skip disabled and busy rows")
        listKeyboard.input.keyClick(Qt.Key_Up)
        listKeyboard.input.wait(30)
        root._check(listKeyboard.list.currentIndex === 0 && listKeyboard.list.currentItem.activeFocus,
            "list arrows skip inert rows in the reverse direction too")
        listKeyboard.onlyFirst = true
        listKeyboard.input.keyClick(Qt.Key_Down)
        listKeyboard.input.wait(30)
        root._check(listKeyboard.list.currentIndex === 0 && listKeyboard.list.currentItem.activeFocus,
            "a list with no later usable row keeps its original focus and current index")
        listKeyboard.onlyFirst = false
        listKeyboard.entries = Array.from({ length: 100 }, (_, i) => ({ label: "Row " + i,
            enabled: i === 0 || i === 99 }))
        listKeyboard.list.currentIndex = 0
        listKeyboard.list.forceLayout()
        listKeyboard.input.wait(20)
        listKeyboard.list.currentItem.forceActiveFocus(Qt.TabFocusReason)
        listKeyboard.input.keyClick(Qt.Key_Down)
        // the search advances one delegate per event-loop turn, so a 98-row
        // disabled span settles in far more turns than a fixed pause can bound
        // once other probes share the machine; wait for the destination to
        // actually arrive rather than guess a duration
        for (let w = 0; w < 80 && listKeyboard.list.currentIndex !== 99; w++)
            listKeyboard.input.wait(25)
        listKeyboard.input.wait(30)
        root._check(listKeyboard.list.currentIndex === 99 && listKeyboard.list.currentItem
                && listKeyboard.list.currentItem.activeFocus,
            "list navigation skips a long disabled range even when its original delegate is pooled")
        listKeyboard.list.currentIndex = 0
        listKeyboard.list.positionViewAtIndex(0, ListView.Beginning)
        listKeyboard.list.forceLayout()
        listKeyboard.input.wait(20)
        listKeyboard.list.currentItem.forceActiveFocus(Qt.TabFocusReason)
        listKeyboard.input.keyClick(Qt.Key_Down)
        listKeyboard.outside.forceActiveFocus(Qt.TabFocusReason)
        listKeyboard.input.wait(60)
        root._check(listKeyboard.outside.activeFocus,
            "a pending list search cannot steal focus after the user moves to another control")
        listKeyboard.close()
        listKeyboard.destroy()

        const launcherWas = ShellSettings.lockCommandCustom
        ShellSettings.lockCommandCustom = "fuzzel"
        const focusScroll = focusScrollWindowFactory.createObject(root)
        focusScroll.requestActivate()
        focusScroll.input.wait(60)
        const commandField = root._findTrayNode(focusScroll.editor, item => item.maximumLength !== undefined)
        focusScroll.button.forceActiveFocus(Qt.TabFocusReason)
        focusScroll.input.keyClick(Qt.Key_Tab)
        focusScroll.input.wait(30)
        const fieldBounds = commandField.parent.mapToItem(focusScroll.scroller, 0, 0,
            commandField.parent.width, commandField.parent.height)
        root._check(commandField.activeFocus && fieldBounds.y >= -0.5
                && fieldBounds.y + fieldBounds.height <= focusScroll.scroller.height + 0.5,
            "Tab reveals the complete command field when it starts below the viewport")
        commandField.cursorPosition = commandField.text.length
        focusScroll.input.keyClick(Qt.Key_Space)
        focusScroll.input.keyClick(Qt.Key_X)
        root._check(focusScroll.editor.draft === "fuzzel x" && ShellSettings.lockCommandCustom === "fuzzel",
            "revealing a native field keeps ordinary typing and spaces in the unsaved draft")
        const fieldInView = () => {
            const bounds = commandField.parent.mapToItem(focusScroll.scroller, 0, 0,
                commandField.parent.width, commandField.parent.height)
            return commandField.activeFocus && bounds.y >= -0.5
                && bounds.y + bounds.height <= focusScroll.scroller.height + 0.5
        }
        focusScroll.height = 100
        focusScroll.input.wait(40)
        root._check(fieldInView(), "shrinking a popup keeps its focused control on screen")
        focusScroll.editorOffset += 80
        focusScroll.input.wait(40)
        root._check(fieldInView(), "content growing above the focused control keeps it on screen")
        focusScroll.scroller.flick(0, 1200)
        focusScroll.height = 110
        focusScroll.input.wait(30)
        root._check(focusScroll.scroller.flicking, "layout changes during a flick leave scrolling in the user's hands")
        focusScroll.scroller.cancelFlick()
        focusScroll.scroller.contentY = 0
        focusScroll.scroller.flick(0, -1000)
        focusScroll.input.keyClick(Qt.Key_Tab)
        focusScroll.input.wait(30)
        root._check(!focusScroll.scroller.flicking && focusScroll.scroller.contentY > 0,
            "keyboard focus stops an active flick so the revealed control stays visible")
        focusScroll.close()
        focusScroll.destroy()
        ShellSettings.lockCommandCustom = launcherWas

        const vpnProfiles = Vpn.parseProfiles("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa:vpn:Work\\:one:no\n"
            + "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb:wireguard:Work:yes\n"
            + "cccccccc-cccc-cccc-cccc-cccccccccccc:ethernet:Ethernet:yes\n"
            + "dddddddd-dddd-dddd-dddd-dddddddddddd:tun:tailscale0:yes\n"
            + "invalid:vpn:Invalid:yes")
        root._check(vpnProfiles.length === 2 && vpnProfiles[0].active
                && vpnProfiles[1].name === "Work:one" && vpnProfiles[0].uuid !== vpnProfiles[1].uuid,
            "saved VPN parsing preserves escaped names, identifies profiles by UUID and leaves out a tunnel its own app runs")
        const vpnWas = Vpn.profiles
        const vpnAnswer = () => Vpn.parseProfiles("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa:vpn:Work:no\n")
        Vpn._publishProfiles(vpnAnswer())
        const vpnPublished = Vpn.profiles
        Vpn._publishProfiles(vpnAnswer())
        root._check(vpnPublished.length === 1 && Vpn.profiles === vpnPublished,
            "an unchanged VPN poll keeps its list, so open rows and focus survive")
        Vpn._publishProfiles(Vpn.parseProfiles("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa:vpn:Work:yes\n"))
        root._check(Vpn.profiles !== vpnPublished && Vpn.profiles[0].active,
            "a VPN that connects does update the list")
        Vpn.profiles = vpnWas

        root._check(PowerProfiles.profileForSource(false, "balanced", "power-saver", "power-saver") === "balanced"
                && PowerProfiles.profileForSource(true, "balanced", "power-saver", "balanced") === "power-saver"
                && PowerProfiles.profileForSource(true, "balanced", "", "balanced") === ""
                && PowerProfiles.profileForSource(false, "balanced", "power-saver", "balanced") === "",
            "a power source restores the mode last picked on it, and leaves an unpicked source alone")

        root._check(DateTime.usDates("en_US") && DateTime.usDates("C") && !DateTime.usDates("en_GB")
                && !DateTime.usDates("en_IN") && DateTime.localDateFormat("dddd, d MMMM yyyy", false) === "d MMMM",
            "only US English keeps month-first dates; British and other day-first English take their locale's order")
        const longFormats = {
            "dddd, MMMM d, yyyy": ["MMMM d", "MMMM d, yyyy"], "dddd, d. MMMM yyyy": ["d. MMMM", "d. MMMM yyyy"],
            "dddd d MMMM yyyy": ["d MMMM", "d MMMM yyyy"], "dddd, d 'de' MMMM 'de' yyyy": ["d 'de' MMMM", "d 'de' MMMM 'de' yyyy"],
            "dddd, d MMMM yyyy 'г'.": ["d MMMM", "d MMMM yyyy"], "d MMMM yyyy dddd": ["d MMMM", "d MMMM yyyy"],
            "yyyy年M月d日dddd": ["M月d日", "yyyy年M月d日"], "yyyy년 MMMM d일 dddd": ["MMMM d일", "yyyy년 MMMM d일"],
            "yyyy. MMMM d., dddd": ["MMMM d.", "yyyy. MMMM d."], "dddd, yyyy. 'gada' d. MMMM": ["d. MMMM", "yyyy. 'gada' d. MMMM"],
            "": ["d MMMM", "d MMMM yyyy"]
        }
        const badFormats = Object.keys(longFormats).filter(f => DateTime.localDateFormat(f, false) !== longFormats[f][0]
            || DateTime.localDateFormat(f, true) !== longFormats[f][1])
        root._check(badFormats.length === 0,
            "dates outside English take the locale's own day and month order from its long format: " + badFormats.join(" | "))
        const pictureAccent = Theme.accentFrom(["#101010", "#f4f4f4", "#3a6ea5", "#7a8088"])
        const pictureLch = Theme.lchOf(pictureAccent)
        root._check(/^#[0-9a-f]{6}$/.test(pictureAccent) && pictureLch.L >= 54 && pictureLch.L <= 73
                && Math.abs(pictureLch.h - Theme.lchOf("#3a6ea5").h) < 4
                && Theme.accentFrom(["#101010", "#f4f4f4", "#808080"]) === "" && Theme.accentFrom([]) === "",
            "a picture gives its most colourful main colour as the accent, lifted to read on the dark base; a grey one gives none")
        Theme._themeImage = "/nonexistent/wall #2 50%.png"
        const pictureUrl = String(Theme._quantizer.source)
        Theme._themeImage = ""
        root._check(pictureUrl === "file:///nonexistent/wall %232 50%25.png",
            "a picture whose name holds # or % reaches the quantizer as that file: " + pictureUrl)
        {
            const accentWas = ShellSettings.neutralAccent
            Theme._themeImage = "/nonexistent/unreadable.webp"
            const deadline = Date.now() + 5000
            while (Theme._themeImage.length > 0 && Date.now() < deadline) discoveryClock.wait(20)
            const cleared = Theme._themeImage.length === 0
            Theme._themeImage = ""
            root._check(cleared && ShellSettings.neutralAccent === accentWas,
                "a picture the quantizer cannot read leaves the accent alone and clears, so the same path can be tried again")
        }
        const app = (binary, name) => ({ "application.process.binary": binary, "application.name": name })
        const playing = [app("firefox-bin", "Firefox"), app("spotify", "spotify"), app("vlc", "VLC media player (LibVLC 3.0.21)"),
            app("Discord", "WEBRTC VoiceEngine"), app("", "Chromium"), app("chrome", "Google Chrome"), {}].map(p => ({ properties: p }))
        const heardAs = (bus, entry, name) => Audio.playerStreams(
                { dbusName: "org.mpris.MediaPlayer2." + bus, desktopEntry: entry, identity: name ?? "" }, playing)
            .map(n => playing.indexOf(n)).join()
        root._check(heardAs("firefox.instance_1_42", "firefox") === "0" && heardAs("spotify", "") === "1"
                && heardAs("vlc", "org.videolan.VLC") === "2" && heardAs("chromium.instance77", "") === "4"
                && heardAs("plasma-browser-integration", "org.mozilla.firefox.desktop") === "0"
                && heardAs("chromium.instance78", "google-chrome", "Google Chrome") === "4,5"
                && heardAs("kdeconnect.mpris_000001", "") === "" && Audio.playerStreams(null, playing).length === 0,
            "a player finds its own app's sound, and a player on a phone finds none: " + [heardAs("firefox.instance_1_42", "firefox"),
                heardAs("spotify", ""), heardAs("vlc", "org.videolan.VLC"), heardAs("chromium.instance77", ""),
                heardAs("plasma-browser-integration", "org.mozilla.firefox.desktop")].join("|"))
        root._check(Audio.twoWay([app("firefox", "Firefox")], [app("firefox", "Firefox")])
                && Audio.twoWay([app("", "Discord")], [app("", "discord")])
                && !Audio.twoWay([app("gnome-sound-recorder", "Recorder")], [app("firefox", "Firefox")])
                && !Audio.twoWay([app("easyeffects", "EasyEffects")], [app("easyeffects", "EasyEffects")])
                && !Audio.twoWay([app("obs", "OBS")], [app("obs", "OBS")])
                && !Audio.twoWay([app("pw-loopback", "pw-loopback")], [app("pw-loopback", "pw-loopback")])
                && !Audio.twoWay([{}], [{}]) && !Audio.twoWay([], [app("firefox", "Firefox")]),
            "a call is one app recording and playing at once; a recorder alone, an effects processor or a loopback is not")
        const stream = (binary, name) => ({ properties: app(binary, name) })
        root._check(Audio.captureSummaryOf([stream("firefox", "Firefox"), stream("firefox", "Firefox")]) === "Firefox"
                && Audio.captureSummaryOf([stream("firefox", "Firefox"), stream("obs", "OBS")]) === "2 apps listening"
                && Audio.captureSummaryOf([]) === "",
            "the microphone names one app recording twice (two browser tabs) as that app, not as two apps")
        const card = (id, slot, name) => ({ name: name, isSink: true, properties: { "device.id": id, "card.profile.device": slot } })
        const laptop = [card(46, 3, "speaker"), card(46, 4, "hdmi1"), card(46, 5, "hdmi2"), card(47, 0, "usb"), { name: "virtual", isSink: true, properties: {} }]
        const ports = [{ id: 46, info: { params: {
            Route: [{ device: 5, available: "yes", info: [4, "port.type", "hdmi", "device.product.name", "Some Monitor 27"] }],
            EnumRoute: [{ devices: [3], available: "unknown" }, { devices: [3], available: "no" }, { devices: [4, 5], available: "no" }] } } }]
        const portsRead = AudioPorts.read(ports, laptop)
        root._check(AudioPorts.cardsOf(laptop).join() === "46"
                && AudioPorts.cardsOf([card(50, 0, "alsa_output.pci-1.hdmi-stereo"), card(51, 0, "speaker")]).join() === "50"
                && Object.keys(portsRead.dead).join() === "hdmi1"
                && Object.keys(AudioPorts.read([], laptop).dead).length === 0,
            "an output whose every port is empty is left out, the one in use, a card with no answer and a virtual one stay")
        root._check(JSON.stringify(portsRead.monitors) === '{"hdmi2":"Some Monitor 27"}',
            "an output knows the monitor on its port: " + JSON.stringify(portsRead.monitors))
        const capStream = { isStream: true }, mutedMic = { isStream: false, type: Pw.PwNodeType.AudioSource, audio: { muted: true } }
        const liveMic = { isStream: false, type: Pw.PwNodeType.AudioSource, audio: { muted: false } }
        const effects = { isStream: false, type: Pw.PwNodeType.Untracked, audio: null }, monitor = { isStream: false, type: Pw.PwNodeType.AudioSink, audio: { muted: false } }
        const micLinks = [{ source: liveMic, target: capStream }, { source: mutedMic, target: { isStream: true } }, { source: liveMic, target: capStream }, null]
        root._check(Audio.recordedMics([capStream], micLinks).length === 1 && Audio.recordedMics([capStream], micLinks)[0] === liveMic
                && Audio.recordedMics([], micLinks).length === 0
                && Audio.recordedMics([capStream], [{ source: effects, target: capStream }, { source: monitor, target: capStream }]).length === 0
                && !Audio.streamHeard(capStream, [{ source: effects, target: capStream }], true),
            "the mute key acts on the microphones being recorded, each once, never on an output or an effects program's node")
        root._check(Audio.streamHeard(capStream, [{ source: liveMic, target: capStream }], true)
                && !Audio.streamHeard(capStream, [{ source: mutedMic, target: capStream }], false)
                && Audio.streamHeard(capStream, [], false) && !Audio.streamHeard(capStream, [], true),
            "an app recording from an unmuted microphone is heard though the default one is muted, and the other way round")
        const deskSink = { isSink: true, isStream: false, properties: { "object.serial": 41 } }
        const namelessSink = { isSink: true, isStream: false, properties: {} }
        const appStream = { id: 39 }
        root._check(Audio.streamSink(appStream, [{ source: capStream, target: namelessSink }, { source: appStream, target: deskSink }]) === deskSink
                && Audio.streamSink(appStream, [{ source: appStream, target: { isSink: true, isStream: true } }]) === Audio.sink
                && Audio.streamSink(appStream, []) === Audio.sink,
            "an app plays on the output its stream is linked to, and on the default one until a link shows")
        root._check(Audio.routeCommand(39, deskSink, namelessSink).join(" ") === "pw-metadata 39 target.object 41"
                && Audio.routeCommand(39, deskSink, deskSink).join(" ") === "pw-metadata -d 39 target.object"
                && Audio.routeCommand(39, namelessSink, deskSink).join(" ") === "pw-metadata -d 39 target.object"
                && Audio.routeCommand(39, null, deskSink).length === 0,
            "an app sent to another output is pinned there by the output's serial, and unpinned when sent to the default one")
        const indicatorsWas = Indicators.items
        Indicators.items = []
        const indicatorSet = Indicators.set("vpn-work", "󰦝", "office") === "ok" && Indicators.set("build", "󰔟", "") === "ok"
            && Indicators.set("vpn-work", "󰦝", "home") === "ok"
        const indicatorOrder = Indicators.items.map(i => i.name + ":" + i.label).join(",") === "vpn-work:home,build:"
        const indicatorRefused = Indicators.set("Bad Name", "x", "") !== "ok" && Indicators.set("empty", "", "") !== "ok"
            && Indicators.set("word", "VPN", "") !== "ok" && Indicators.set("flag", "🇩🇪", "") === "ok"
            && Indicators.clear("flag") === "ok"
            && Indicators.clear("missing") !== "ok"
        for (let i = 0; i < 4; i++) Indicators.set("n" + i, "x", "")
        const indicatorCapped = Indicators.set("seventh", "x", "") !== "ok" && Indicators.items.length === Indicators.maxItems
        root._check(indicatorSet && indicatorOrder && indicatorRefused && indicatorCapped && Indicators.clear("build") === "ok"
                && Indicators.items.every(i => i.name !== "build"),
            "script indicators keep their place when updated, refuse bad names, empty glyphs and words, and stop at six")
        Indicators.items = []
        const strip = indicatorsWidgetFactory.createObject(barFixtureHost)
        // a cleared mark's pill stays, not shown, until it has folded
        const pills = () => strip.children.filter(c => c.modelData !== undefined && c.show)
        Indicators.set("timer", "󰔟", "24:59")
        const timerPill = pills()[0]
        Indicators.set("timer", "󰔟", "24:58")
        const kept = pills().length === 1 && pills()[0] === timerPill && timerPill.text === "24:58"
        Indicators.set("vpn", "󰦝", "")
        Indicators.clear("timer")
        root._check(kept && pills().length === 1 && pills()[0].modelData === "vpn" && pills()[0].glyph === "󰦝",
            "an indicator's new text keeps its pill, which a script updating every second rebuilt each time")
        const vpnPill = pills()[0]
        Indicators.set("late", "󰔟", "Late")
        const beside = pills().length === 2 && pills()[0] === vpnPill
        const latePill = pills()[1]
        Indicators.clear("late")
        const folding = pills().length === 1 && latePill.text === "Late" && latePill.collapsed
        for (let i = 0; i < 40 && strip.children.indexOf(latePill) >= 0; i++) discoveryClock.wait(50)
        root._check(beside && folding && strip.children.indexOf(latePill) < 0 && pills()[0] === vpnPill,
            "a mark coming or going leaves the others' pills alone, and a cleared one folds as it last stood, then goes")
        const calm = Qt.colorEqual(pills()[0].glyphColor, Theme.barSubtext)
        Indicators.set("vpn", "󰦝", "", true)
        const warned = pills().length === 1 && Qt.colorEqual(pills()[0].glyphColor, Theme.barWarning)
        Indicators.set("vpn", "󰦝", "")
        root._check(calm && warned && Qt.colorEqual(pills()[0].glyphColor, Theme.barSubtext),
            "an indicator set as a warning draws its glyph in the warning colour until it is set plainly again")
        Indicators.set("vpn", "󰦝", "", false, 0, [], 40)
        const ringed = pills()[0].glyphRing === 0.4 && pills()[0].accessibleName === "vpn, 40%"
        Indicators.setClickable("vpn", "󰦝", "", true, 0, '{"argv":["true"]}', 140)
        const full = pills()[0].glyphRing === 1 && pills()[0].interactive
            && Qt.colorEqual(pills()[0].glyphRingColor, Theme.barWarning)
        Indicators.set("vpn", "󰦝", "")
        root._check(ringed && full && pills()[0].glyphRing < 0,
            "an indicator with progress fills a ring round its glyph, never past full, until it is set without one")
        const plainPill = pills()[0]
        const command = ["/tmp/tool with space", "--name", "office\nVPN", ""]
        const clicked = Indicators.setClickable("vpn", "󰦝", "", true, 0, JSON.stringify({ argv: command })) === "ok"
            && pills()[0] === plainPill && plainPill.interactive && plainPill.Accessible.role === Accessible.Button
        const rejected = Indicators.setClickable("vpn", "󰦝", "", false, 0, '{"argv":[1]}') !== "ok"
            && Indicators.setClickable("vpn", "󰦝", "", false, 0, "not json") !== "ok"
            && JSON.stringify(plainPill.mark.click) === JSON.stringify(command)
        Indicators.set("vpn", "󰦝", "")
        root._check(clicked && rejected && !plainPill.interactive && plainPill.Accessible.role === Accessible.StaticText,
            "a mark accepts click arguments as strings and becomes passive again after a plain update")
        Indicators.set("brief", "󰔟", "", false, 1)
        const timed = pills().length === 2
        for (let i = 0; i < 40 && pills().length > 1; i++) discoveryClock.wait(50)
        root._check(timed && pills().length === 1 && pills()[0].modelData === "vpn",
            "an indicator set for a time leaves the bar by itself, and one set without a time stays")
        root._check(Indicators.expiryWait([{ until: 0 }, { until: 9000 }, { until: 5000 }], 2000) === 3000
                && Indicators.expiryWait([{ until: 5e12 }], 0) === 86400000 && Indicators.expiryWait([{ until: 0 }], 0) === 0,
            "an indicator's timer waits for the nearest mark and never longer than a day, which a month's wait overflowed")
        strip.destroy()
        Indicators.items = indicatorsWas
        const crashAt = new Date(2026, 10, 16, 14, 23)
        root._check(SystemAlerts.crashText(Math.floor(crashAt.getTime() / 1000) + "\t/c/report.txt\t0.3.2\tSegmentation fault (11)\n")
                    === "Quickshell 0.3.2 stopped at " + DateTime.clockText(crashAt)
                        + ": Segmentation fault (11). silere doctor names the report to attach to a bug report."
                && SystemAlerts.crashText("") === "" && SystemAlerts.crashText("x\ty\tz\tw") === "",
            "a crash the shell came back from is named with its version, signal and time")
        const dfHead = "Filesystem 1024-blocks Used Available Capacity Mounted on\n"
        const dfRow = (dev, sizeGb, freeGb, mount) => dev + " " + Math.round(sizeGb * 1048576) + " 0 "
            + Math.round(freeGb * 1048576) + " 99% " + mount + "\n"
        let disk = SystemAlerts.diskAlertStep({}, dfHead + dfRow("/dev/a", 1000, 1.5, "/") + dfRow("/dev/a", 1000, 1.5, "/home"))
        const diskOnce = disk.alerts.length === 1 && disk.alerts[0].mount === "/" && disk.warned["/dev/a"] === true
        const diskHeld = SystemAlerts.diskAlertStep(disk.warned, dfHead + dfRow("/dev/a", 1000, 2.2, "/")).alerts.length === 0
            && SystemAlerts.diskAlertStep(disk.warned, dfHead + dfRow("/dev/a", 1000, 2.2, "/")).warned["/dev/a"] === true
        const diskRearmed = SystemAlerts.diskAlertStep(
            SystemAlerts.diskAlertStep(disk.warned, dfHead + dfRow("/dev/a", 1000, 3, "/")).warned,
            dfHead + dfRow("/dev/a", 1000, 1.5, "/")).alerts.length === 1
        root._check(diskOnce && diskHeld && diskRearmed,
            "a nearly full disk warns once, for a home on the same device too, and again only after space came back")
        root._check(SystemAlerts.diskAlertStep({}, dfHead + dfRow("/dev/a", 1000, 40, "/")).alerts.length === 0
                && SystemAlerts.diskAlertStep({}, dfHead + dfRow("/dev/b", 30, 1.6, "/")).alerts.length === 0
                && SystemAlerts.diskAlertStep({}, dfHead + dfRow("/dev/b", 30, 1.4, "/")).alerts.length === 1
                && SystemAlerts.diskAlertStep({}, dfHead + dfRow("/dev/c", 500, 1, "/my disk")).alerts[0].mount === "/my disk"
                && SystemAlerts.diskAlertStep({}, dfHead + "garbage\n/dev/d 0 0 0 0% /\n").alerts.length === 0,
            "a disk warns under both 5% and 2 GB free, names a mount with spaces, and skips rows it cannot read")
        root._check(SystemAlerts.diskAlertStep({}, dfHead + "composefs 7500 7500 0 100% /\n").alerts.length === 0
                && SystemAlerts.diskAlertStep({}, dfHead + dfRow("/dev/e", 1, 0.01, "/")).alerts.length === 1,
            "a read-only image root of a few MB is no disk to warn about; a real 1 GB one still is")
        const bt = (pct) => [{ address: "AA", name: "Headset", pct: pct }]
        let btStep = SystemAlerts.btAlertStep({}, bt(18), 20, 25)
        const btFirst = btStep.alerts.length === 1 && btStep.alerts[0].name === "Headset"
        btStep = SystemAlerts.btAlertStep(btStep.warned, bt(15), 20, 25)
        const btOnce = btStep.alerts.length === 0
        btStep = SystemAlerts.btAlertStep(btStep.warned, bt(22), 20, 25)
        const btHeld = btStep.alerts.length === 0 && btStep.warned.AA === true
        const btRearmed = SystemAlerts.btAlertStep(
            SystemAlerts.btAlertStep(btStep.warned, bt(30), 20, 25).warned, bt(18), 20, 25).alerts.length === 1
        const btReconnect = SystemAlerts.btAlertStep(
            SystemAlerts.btAlertStep(btStep.warned, [], 20, 25).warned, bt(18), 20, 25).alerts.length === 0
        root._check(btFirst && btOnce && btHeld && btRearmed && btReconnect,
            "a bluetooth device warns once when low, however often it reconnects, and again only after charging")
        const mouse18 = { id: "hidpp_battery_3", name: "Mouse", pct: 18 }
        root._check(JSON.stringify(SystemAlerts.withWired([{ address: "AA", name: "Mouse", pct: 18 }, { address: "BB", name: "Pad", pct: -1 }],
                    [mouse18, { id: "x", name: "Pad", pct: 9 }]).map(r => r.address)) === '["AA","BB","Pad"]'
                && SystemAlerts.withWired([], [mouse18])[0].address === SystemAlerts.withWired([], [Object.assign({}, mouse18, { id: "hidpp_battery_4" })])[0].address,
            "a mouse in both battery lists is read once, and is the same mouse after the kernel renumbers it")
        // a headset reporting in 10% steps: 30, 20, then back to 30 and 20 as the reading flips near the mark
        const coarseStep = (warned, pct) => SystemAlerts.btAlertStep(warned, bt(pct), SystemAlerts.btLowPct, SystemAlerts.btRearmPct)
        let coarse = coarseStep(coarseStep({}, 30).warned, 20)
        const coarseWarned = coarse.alerts.length === 1
        coarse = coarseStep(coarseStep(coarse.warned, 30).warned, 20)
        root._check(coarseWarned && coarse.alerts.length === 0,
            "a headset that reports in 10% steps warns once at 20%, even when its reading flips back to 30")
        const missingBattery = SystemAlerts.btAlertStep({ AA: true }, bt(-1), 20, 25)
        root._check(missingBattery.warned.AA === true && missingBattery.alerts.length === 0
                && SystemAlerts.btAlertStep(missingBattery.warned, bt(18), 20, 25).alerts.length === 0,
            "a missing connected Bluetooth battery reading cannot rearm a sent warning")
        root._check([-1, NaN, Infinity, null, "18", 101].every(value =>
                SystemAlerts.btAlertStep({}, bt(value), 20, 25).alerts.length === 0),
            "missing or invalid Bluetooth battery readings never become low-battery alerts")
        root._check(SystemAlerts.btAlertStep({}, bt(0), 20, 25).alerts.length === 1,
            "a real zero-percent Bluetooth reading still warns")

        // a minute tick armed before suspend fires late after wake; catching up re-reads the wall clock
        DateTime._lastMinute = "190001010000"
        DateTime.catchUp()
        root._check(DateTime._lastMinute === Qt.formatDateTime(new Date(), "yyyyMMddHHmm"),
            "a stale clock catches up to the wall clock on a wake-time event")
        const fallBack = Date.UTC(2026, 9, 25, 1, 30, 15, 250)
        root._check(DateTime.nextTickMs(fallBack, 60000) === Date.UTC(2026, 9, 25, 1, 31)
                && DateTime.nextTickMs(fallBack, 1000) === Date.UTC(2026, 9, 25, 1, 30, 16),
            "the clock's next tick is the next whole minute or second during the repeated hour")
        const ratesWas = Battery._rates, meanWas = Battery._meanRate, woken = []
        const sawWake = ms => woken.push(ms)
        DateTime.woke.connect(sawWake)
        const wakeAt = Date.now()
        Battery._rates = [[wakeAt - 3 * 3600000, 15]]
        Battery._meanRate = 15
        DateTime._dueMs = wakeAt - 3 * 3600000
        DateTime.catchUp()
        DateTime.catchUp()
        root._check(woken.length === 1 && Math.abs(woken[0] - 3 * 3600000) < 2000
                && DateTime._dueMs > wakeAt && DateTime._dueMs - Date.now() <= 60000
                && Battery._rates.length === 0 && Battery._meanRate === 0,
            "a wake is told once with the time slept, the clock is due within a minute, the power window starts over")
        woken.length = 0
        DateTime._dueMs = Date.now() - 5000
        DateTime.catchUp()
        root._check(woken.length === 0, "a tick a few seconds late catches up without calling it a wake")
        woken.length = 0
        DateTime._dueMs = Date.now() + 3600000
        DateTime.catchUp()
        root._check(woken.length === 1 && woken[0] === 0, "a clock set back an hour is a wake that slept no time")
        DateTime.woke.disconnect(sawWake)
        Battery._rates = ratesWas
        Battery._meanRate = meanWas
    }

    function _checksNotificationStatePruning(): void {
        Notifications._seen  = { "41": true, "42": true }
        Notifications._times = { "41": 1000, "42": 2000 }
        Notifications._dropState(["41"])
        root._check(Notifications._seen["41"] === undefined
                && Notifications._times["41"] === undefined
                && Notifications._seen["42"] === true
                && Notifications._times["42"] === 2000,
            "a card that is gone drops its seen and time entries")

        const kept = keptNotificationFactory.createObject(root, { id: 61 })
        Notifications._times = { "61": 4200 }
        let shownDuringAdopt = 0
        const countShown = () => shownDuringAdopt++
        Notifications.notificationShown.connect(countShown)
        Notifications._adoptKept(kept)
        Notifications.notificationShown.disconnect(countShown)
        const adopted = Notifications.list.find(e => e.id === 61)
        root._check(adopted && adopted.time === 4200 && kept.tracked
                && Notifications._times["61"] === 4200 && shownDuringAdopt === 0,
            "a notification kept across a reload keeps its age and replays no arrival")
        Notifications._updateTimes["61"] = 1
        kept.body = "progress 50%"
        root._check(Notifications.updateTimeFor(61) > 1,
            "an in-place update to a live notification restarts its card timestamp")
        Notifications.list = Notifications.list.filter(e => e.id !== 61)
        Notifications._dropState(["61"])
        kept.destroy()

        const liveNotification = { id: 53, tracked: true }
        Notifications.list = [{
            notification: liveNotification, id: 53, time: 2300
        }]
        const liveList = Notifications.list
        const updateTimes = Notifications._updateTimes
        Notifications._recordUpdateTime(53, 2400)
        root._check(Notifications.list === liveList && Notifications._updateTimes === updateTimes
                && Notifications.updateTimeFor(53) === 2400,
            "a notification update records its card timestamp without cloning the map")

        const replacementNotification = { id: 53, tracked: true, transient: false,
            appName: "Probe", summary: "Replacement", body: "", urgency: 1,
            appIcon: "", desktopEntry: "" }
        Notifications.list = [{ notification: replacementNotification, id: 53, time: 2300 }]
        Notifications.clearHistory()
        Notifications._seen = { "53": true }
        Notifications._times = { "53": 2300 }
        Notifications._updateTimes = { "53": 2500 }
        const replacementList = Notifications.list
        Notifications._onClosed(53, liveNotification)
        Notifications._onClosed(53, liveNotification)
        Notifications._onClosed(53, { id: 53 })
        root._check(Notifications.list === replacementList
                && Notifications._seen["53"] === true
                && Notifications._times["53"] === 2300
                && Notifications._updateTimes["53"] === 2500
                && Notifications.historyCount === 0,
            "late, duplicate and unknown closes cannot retire a replacement notification or its state")
        Notifications._prependHistory({
            id: 53, appName: "Probe", appIcon: "", desktopEntry: "",
            summary: "Old instance", body: "", urgency: 1, time: 2200
        })
        Notifications.removeFromHistory(0)
        root._check(Notifications.historyCount === 0
                && Notifications._seen["53"] === true
                && Notifications._times["53"] === 2300
                && Notifications._updateTimes["53"] === 2500,
            "deleting old history preserves state for a live notification with a reused id")
        Notifications._onClosed(53, replacementNotification)
        root._check(Notifications.activeCount === 0 && Notifications.historyCount === 1
                && Notifications.historyModel.get(0).summary === "Replacement",
            "closing the current notification still archives and retires it")
        Notifications._onClosed(53, replacementNotification)
        root._check(Notifications.historyCount === 1,
            "repeating a current notification's close cannot duplicate its history")
        Notifications.clearHistory()
        Notifications.list = []
        Notifications._dropState(["53"])

        let batchDismissed = 0
        const batchOne = {
            transient: false, tracked: true,
            appName: "Probe", appIcon: "", desktopEntry: "",
            summary: "Batch one", body: "", urgency: 1,
            dismiss: function() { batchDismissed++ }, expire: function() {}
        }
        const batchTwo = {
            transient: false, tracked: true,
            appName: "Probe", appIcon: "", desktopEntry: "",
            summary: "Batch two", body: "", urgency: 1,
            dismiss: function() { batchDismissed++ }, expire: function() {}
        }
        Notifications._times = { "54": 2600, "55": 2700 }
        Notifications.list = [
            { notification: batchOne, id: 54, time: 2600 },
            { notification: batchTwo, id: 55, time: 2700 }
        ]
        Notifications.dismissObjects([
            { notification: batchOne, id: 54 },
            { notification: batchTwo, id: 55 }
        ], false)
        root._check(batchDismissed === 2 && Notifications.activeCount === 0,
            "a batched popup clear dismisses every live notification")
        root._check(Notifications.historyCount === 2,
            "a batched popup clear archives every notification")
        Notifications.clearHistory()
    }

    function _checksNotificationTitlesIconsAndLimit(): void {
        const titleTemplate = {
            actions: [], hints: ({}), appIcon: "", image: "", appName: "Probe", desktopEntry: "",
            summary: "Task finished", body: "", urgency: 1, expireTimeout: 0,
            resident: false, transient: false, hasInlineReply: false
        }
        const titled = notificationCardFactory.createObject(root, { width: 320, notification: titleTemplate })
        const bodyOnly = notificationCardFactory.createObject(root, { width: 320,
            notification: Object.assign({}, titleTemplate, { summary: "", body: "Task finished" }) })
        const blank = notificationCardFactory.createObject(root, { width: 320,
            notification: Object.assign({}, titleTemplate, { summary: " ", body: "" }) })
        root._check(bodyOnly._collapseBasis === titled._collapseBasis
                && bodyOnly.Accessible.name === "Probe: Task finished"
                && bodyOnly.Accessible.description === ""
                && blank.Accessible.name === "Probe: Notification",
            "a notification with no summary shows its body as the title, not under a blank bold line")
        bodyOnly._thread = ({ count: 3, lines: ["Started", "Halfway"] })
        root._check(bodyOnly.earlierCount === 2 && bodyOnly.Accessible.description === "2 earlier",
            "a threaded notification whose body is its title says only how many came earlier")
        for (const card of [titled, bodyOnly, blank]) card.destroy()

        const openWas = MenuState.open
        const filterWas = MenuState.recentFilter
        MenuState.open = true
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 9301, appName: "silere-probe-absent", summary: "",
            body: "Task finished", appIcon: "/usr/share/pixmaps/silere-probe-absent.png", time: Date.now() })
        const host = notificationIconWindowFactory.createObject(root)
        const pageComponent = Qt.createComponent("modules/menu/RecentPage.qml")
        const page = pageComponent.status === Component.Ready ? pageComponent.createObject(host.contentItem, {
            y: 160, width: 332, viewportHeight: 380, active: true, powerOpen: false
        }) : null
        const navComponent = Qt.createComponent("modules/menu/RecentNav.qml")
        const nav = navComponent.status === Component.Ready
            ? navComponent.createObject(host.contentItem, { x: 200, width: 180, height: 160 }) : null
        host.input.wait(50)
        const list = page ? root._findTrayNode(page, item => typeof item.itemAtIndex === "function") : null
        if (list) list.forceLayout()
        const row = list ? list.itemAtIndex(0) : null
        const rowCard = row ? root._findTrayNode(row, item => item.Accessible.role === Accessible.Notification) : null
        root._check(rowCard !== null && rowCard.Accessible.name === "silere-probe-absent: Task finished"
                && rowCard.Accessible.description === "",
            "a history row with no summary reads its body as the title, as its popup did")
        const iconIn = item => root._findTrayNode(item, node => node.backer !== undefined
            && String(node.source).indexOf("silere-probe-absent.png") >= 0)
        const dpr = host.devicePixelRatio
        const cardIcon = iconIn(host.card)
        const rowIcon = iconIn(row)
        const railIcon = iconIn(nav)
        root._check(cardIcon && rowIcon && railIcon
                && cardIcon.backer.sourceSize.width === Math.round(36 * dpr)
                && rowIcon.backer.sourceSize.width === Math.round(16 * dpr)
                && railIcon.backer.sourceSize.width === Math.round(16 * dpr),
            "notification, history and app rail icons decode at their device size, as the tray's do")
        // the page goes invisible as its fade ends (PageShell); its rows must not relay themselves out for that
        const shownHeight = row ? row.height : -1
        if (page) page.opacity = 0
        host.input.wait(50)
        const hiddenHeight = row ? row.height : -2
        const pageHidden = page !== null && !page.visible
        if (page) page.opacity = 1
        host.input.wait(50)
        root._check(pageHidden && shownHeight > 0 && hiddenHeight === shownHeight && row.height === shownHeight,
            "a history row keeps its size while its page fades out of sight, so coming back relays nothing out")
        if (nav) nav.destroy()
        navComponent.destroy()
        if (page) page.destroy()
        pageComponent.destroy()
        host.destroy()
        Notifications.clearHistory()
        MenuState.open = openWas
        MenuState.setRecentFilter(filterWas)

        const limitWas = ShellSettings.notifHistoryLimit
        ShellSettings.notifHistoryLimit = 50
        for (let i = 0; i < 12; i++)
            Notifications._prependHistory({ id: 9310 + i, appName: "Chat", summary: "m" + i, time: 1000 + i })
        const popupsComponent = Qt.createComponent("modules/menu/settings/SettingsHistorySection.qml")
        const popups = popupsComponent.status === Component.Ready
            ? popupsComponent.createObject(root, { width: 360 }) : null
        const limitRow = popups ? root._findTrayNode(popups, item => item.key === "notifHistoryLimit") : null
        const limitTrack = limitRow ? root._findTrayNode(limitRow, item => typeof item._press === "function") : null
        let limitShownLow = ""
        if (limitTrack) {
            limitTrack._press(0)
            limitShownLow = limitRow.displayValue
            limitTrack._drag(limitTrack.width)
            limitTrack._release()
        }
        root._check(limitTrack !== null && limitTrack.width > 0 && limitShownLow === "5"
                && Notifications.historyCount === 12 && ShellSettings.notifHistoryLimit === 100,
            "a history limit dragged down and back keeps every row; only the value let go of applies")
        ShellSettings.notifHistoryLimit = 50
        const stepHost = keyboardFixtureFactory.createObject(root)
        const stepped = popupsComponent.createObject(stepHost.contentItem, { y: 220, width: 360 })
        const stepTrack = root._findTrayNode(stepped, item => typeof item._press === "function")
        let passedLow = false
        if (stepTrack) {
            for (let i = 0; i < 9; i++) stepTrack.nudge(-1, 1)
            passedLow = stepTrack.shownValue === 5
            for (let i = 0; i < 9; i++) stepTrack.nudge(1, 1)
            stepHost.requestActivate()
            stepHost.input.wait(40)
            stepTrack.forceActiveFocus(Qt.TabFocusReason)
            stepHost.input.keyPress(Qt.Key_Home)
            stepHost.input.wait(Scroll.sliderRestMs + 60)
            passedLow = passedLow && stepTrack.shownValue === 5
            stepHost.input.keyPress(Qt.Key_PageUp)
            stepHost.input.wait(Scroll.sliderRestMs + 60)
            stepHost.input.keyRelease(Qt.Key_PageUp)
            stepHost.input.wait(Scroll.sliderRestMs + 60)
            stepHost.input.keyRelease(Qt.Key_Home)
            passedLow = passedLow && ShellSettings.notifHistoryLimit === 55
            stepHost.input.keyPress(Qt.Key_Left)
            stepHost.button.forceActiveFocus(Qt.TabFocusReason)
            stepHost.input.wait(Scroll.sliderRestMs + 60)
            stepHost.input.keyRelease(Qt.Key_Left)
        }
        root._check(passedLow && Notifications.historyCount === 12 && ShellSettings.notifHistoryLimit === 50,
            "a history limit wheeled or keyed down and back keeps every row; where the steps rest applies")
        stepped.destroy()
        stepHost.destroy()
        if (popups) popups.destroy()
        popupsComponent.destroy()
        Notifications.clearHistory()
        ShellSettings.notifHistoryLimit = limitWas
    }

    property var _retentionProbe: null

    function _startHistoryRetentionProbe(): void {
        const now = Date.now(), day = 86400000
        root._retentionProbe = { days: ShellSettings.notifHistoryDays, ready: ShellSettings.ready,
            seen: Notifications._seen, times: Notifications._times,
            updates: Notifications._updateTimes, list: Notifications.list, phase: 0 }
        root._check(ShellSettings._discreteKeys["notifHistoryDays"] === true,
            "retention choices save immediately rather than waiting for a slider debounce")
        root._check(!NotificationHistory.expiredAt(now - day, 0, now, true)
                && !NotificationHistory.expiredAt(now - day, 1, now, false),
            "history retention stays off by default and waits for settings to load")
        root._check(NotificationHistory.expiredAt(now - day, 1, now, true)
                && !NotificationHistory.expiredAt(now - day + 1, 1, now, true)
                && !NotificationHistory.expiredAt(now + day, 1, now, true)
                && !NotificationHistory.expiredAt(now, 1, NaN, true),
            "history expires at its exact age boundary and leaves recent and future rows intact")
        ShellSettings.notifHistoryDays = 0
        Notifications.clearHistory()
        Notifications.list = [{ id: 6201, time: now - day - 5, notification: { tracked: true } }]
        Notifications._seen = { "6201": true, "6202": true }
        Notifications._times = { "6201": now - day - 5, "6202": now - day - 10 }
        Notifications._updateTimes = { "6201": now, "6202": now }
        for (const entry of [{id: 6201, time: now - day - 5},
                {id: 6202, time: now - day - 10}, {id: 6203, time: now - 1000},
                {id: 6204, time: now - day + 5000}, {id: 6205, time: now + day}])
            Notifications._prependHistory(Object.assign({appName: "Retention", summary: "Probe " + entry.id}, entry))
        Notifications.historyModel.move(4, 1, 1)
        ShellSettings._loaded = false
        ShellSettings.notifHistoryDays = 1
        root._check(Notifications.historyCount === 5 && Notifications._expireHistory(now) === 0
                && Notifications._historyExpiryDelay(now) === 0 && !Notifications._historyExpiryTimer.running,
            "a partially loaded retention setting cannot prune restored history early")
        const revision = Notifications.historyRevision
        ShellSettings._loaded = true
        root._check(Notifications.historyCount === 3 && Notifications.historyRevision === revision + 1
                && Notifications.historyModel.get(0).id === 6205
                && Notifications.historyModel.get(1).id === 6203
                && Notifications.historyModel.get(2).id === 6204,
            "loaded retention removes expired rows from an unsorted history in one revision")
        root._check(Notifications.list.length === 1 && Notifications.list[0].notification.tracked
                && Notifications._seen["6201"] && Notifications._times["6201"] !== undefined
                && Notifications._updateTimes["6201"] !== undefined,
            "history expiry leaves an active popup with the same id alone")
        root._check(JSON.parse(Notifications._serializeDisk()).history.length === 3,
            "expired notification text is removed from the persisted history payload")
        {
            const upWas = Notifications.list
            const card = (id, timeout) => ({ id: id, time: now + id, notification: { id: id, transient: false, urgency: 1,
                expireTimeout: timeout, appName: "Reminder", summary: "Card " + id, body: "", appIcon: "", image: "", desktopEntry: "" } })
            Notifications.list = [card(6301, 0), card(6302, 5000), card(6303, 0)]
            const saved = JSON.parse(Notifications._serializeDisk()).history
            root._check(saved.map(row => row.id).join() === "6205,6303,6301,6203,6204" && saved[1].sessionCurrent === undefined && Notifications.historyCount === 3,
                "a reminder still up is saved with the history, so a restart does not lose it: "
                    + [saved.map(row => row.summary + ":" + row.sessionCurrent).join(), Notifications.historyCount].join(" "))
            const times = Notifications._times
            Notifications._times = { "6301": saved[2].time }
            const text = JSON.stringify({ __version: 1, history: saved.slice(1, 3) })
            Notifications._restoreFromDisk(text)
            const summaries = []
            for (let i = 0; i < Notifications.historyCount; i++) summaries.push(Notifications.historyModel.get(i).summary)
            root._check(summaries.indexOf("Card 6303") >= 0 && summaries.indexOf("Card 6301") < 0,
                "after a reload a reminder handed back stays a card and gets no second row: " + summaries.join())
            for (let i = Notifications.historyCount - 1; i >= 0; i--)
                if (Notifications.historyModel.get(i).summary === "Card 6303") Notifications.removeFromHistory(i)
            Notifications._times = times
            Notifications.list = upWas
        }
        root._check(Notifications._historyExpiryTimer.running
                && Notifications._historyExpiryDelay(now) === 5000,
            "retention waits once for the earliest expiry instead of polling in the background")
        const beforeOldInsert = Notifications.historyRevision
        Notifications._prependHistory({ id: 6206, time: now - day - 1000, summary: "Old popup" })
        root._check(Notifications.historyRevision === beforeOldInsert && Notifications.historyCount === 3,
            "closing an old popup cannot reinsert history beyond the retention window")
        root._check(Notifications._expireHistory(now + 5000) === 1
                && Notifications.historyCount === 2 && Notifications._expireHistory(now + 5000) === 0,
            "history expiry is idempotent and removes an entry exactly at its deadline")
        ShellSettings.notifHistoryDays = 365
        root._check(Notifications._historyExpiryDelay(now) === 2147483647
                && Notifications._historyExpiryTimer.interval === 2147483647,
            "long retention periods stay inside Qt's signed timer interval range")
        ShellSettings.notifHistoryDays = 0
        root._check(!Notifications._historyExpiryTimer.running && Notifications._historyExpiryDelay(now) === 0,
            "disabling history expiry cancels its timer")
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 6207, time: now - 10 * day, summary: "Keep indefinitely" })
        root._check(Notifications._expireHistory(now) === 0 && Notifications.historyCount === 1,
            "the default retention policy continues to keep older history")
        Notifications.clearHistory()
        for (let i = 0; i < 4; i++)
            Notifications._prependHistory({ id: 6210 + i, time: now - 2 * day - i, summary: "Expire together" })
        Notifications._prependHistory({ id: 6214, time: now, summary: "Keep" })
        ShellSettings._loaded = false
        ShellSettings.notifHistoryDays = 1
        let removals = 0
        const noteRemoval = () => { removals++ }
        Notifications.historyModel.countChanged.connect(noteRemoval)
        ShellSettings._loaded = true
        Notifications.historyModel.countChanged.disconnect(noteRemoval)
        root._check(removals === 1 && Notifications.historyCount === 1,
            "a normally ordered history expires its old rows in one model edit")
        Notifications.clearHistory()
        ShellSettings.notifHistoryDays = 7
        Notifications._prependHistory({ id: 6215, time: now - 2 * day, summary: "Two days old" })
        root._check(Notifications.historyCount === 1, "a week of retention keeps a two-day-old notification")
        ShellSettings.notifHistoryDays = 1
        root._check(Notifications.historyCount === 0,
            "shortening history retention immediately removes entries outside the new period")
        Notifications._restoreFromDisk(JSON.stringify({__version: 1, history: [
            {id: 6216, time: now - 2 * day, summary: "Expired on disk"},
            {id: 6217, time: now, summary: "Current on disk"}]}))
        Notifications._syncHistoryRetention()
        root._check(Notifications.historyCount === 1 && Notifications.historyModel.get(0).id === 6217
                && JSON.parse(Notifications._serializeDisk()).history.length === 1,
            "history restored after a restart is pruned and persisted against the active retention policy")
        const limitWas = ShellSettings.notifHistoryLimit
        ShellSettings.notifHistoryLimit = 5
        Notifications.missedRows = []
        Notifications.newRows = []
        Notifications.clearHistory()
        const expired = Array.from({ length: 5 }, (_, i) => ({ id: 6240 + i,
            appName: "Expired", time: now - day * 2 - i, summary: "Expired " + i }))
        const retained = Array.from({ length: 5 }, (_, i) => ({ id: 6250 + i,
            appName: "Current", time: now - i, summary: "Current " + i }))
        Notifications._restoreFromDisk(JSON.stringify({ __version: 1, history: expired.concat(retained) }))
        root._check(Notifications.historyCount === 5
                && retained.every((entry, i) => Notifications.historyModel.get(i).id === entry.id),
            "expired disk entries never take places away from retained history")
        Notifications.clearHistory()
        expired.slice(0, 2).forEach(entry => Notifications.historyModel.append(Notifications._normalizeEntry(entry)))
        retained.slice(0, 3).forEach(entry => Notifications._prependHistory(entry))
        Notifications._prependHistory({ id: 6260, appName: "Arrival", time: now, summary: "Newest" })
        root._check(Notifications.historyCount === 4
                && JSON.parse(Notifications._serializeDisk()).history.every(entry => entry.id >= 6250),
            "capacity trimming expires old rows before it evicts recent rows from a busy app")
        ShellSettings.notifHistoryLimit = limitWas
        // The earlier settings-file tests still have external-read callbacks queued.
        // Let those settle before testing a deadline across event-loop turns.
        _historyRetentionSettle.restart()
    }

    Timer {
        id: _historyRetentionSettle
        interval: 250
        onTriggered: {
            if (root._retentionProbe.phase === 0) {
                root._retentionProbe.phase = 1
                ShellSettings.notifHistoryDays = 1
                Notifications.clearHistory()
                const nearDeadline = Date.now() - 86400000 + 150
                Notifications._prependHistory({ id: 6218, time: nearDeadline, summary: "Expire without interaction" })
                Notifications._syncHistoryRetention()
                root._check(Notifications._historyExpiryTimer.running
                        && Notifications._historyExpiryTimer.interval > 0
                        && Notifications._historyExpiryTimer.interval <= 150,
                    "a newly archived row arms its own expiry deadline")
                restart()
                return
            }
            root._check(Notifications.historyCount === 0 && !Notifications._historyExpiryTimer.running,
                "history expires automatically while the shell has no new user input")
            const saved = root._retentionProbe
            ShellSettings.notifHistoryDays = saved.days
            ShellSettings._loaded = saved.ready
            Notifications.list = saved.list
            Notifications._seen = saved.seen
            Notifications._times = saved.times
            Notifications._updateTimes = saved.updates
            root._retentionProbe = null
            root._next()
        }
    }

    property var _historyPage: null
    property bool _historyReduceWas: false

    function _checkHistoryKeyboard(): void {
        const motionWas = ShellSettings.reduceMotion
        MenuState.setRecentFilter("")
        MenuState.selectTab(MenuState.recentTab)
        MenuState.openAt(17, null, probeAnchor)
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 9201, appName: "Mail", summary: "First message", time: Date.now() - 1000 })
        Notifications._prependHistory({ id: 9202, appName: "Chat", summary: "Second message", time: Date.now() })
        const host = keyboardFixtureFactory.createObject(root, { width: 380, height: 560 })
        const component = Qt.createComponent("modules/menu/RecentPage.qml")
        const page = component.status === Component.Ready ? component.createObject(host.contentItem, {
            width: 332, viewportHeight: 520, active: true, powerOpen: false
        }) : null
        root._check(page !== null, "history builds for keyboard navigation")
        if (page) {
            page.settleVisual(true)
            const silence = root._findTrayNode(page, item => item.endable !== undefined && typeof item.end === "function")
            const silenceWas = { dnd: ShellSettings.dnd, until: ShellSettings.dndUntil, schedule: ShellSettings.dndSchedule,
                from: ShellSettings.dndFrom, to: ShellSettings.dndTo, presenting: Notifications.presentationMode }
            ShellSettings.dndSchedule = false
            Notifications.presentationMode = false
            const quietAtFirst = silence && !silence.expanded
            Notifications.setDnd(true, 0)
            const dndBand = silence && silence.expanded && silence._shown === "Do Not Disturb" && silence.endable
            if (silence) silence.end()
            const dndEnded = !ShellSettings.dnd && silence && !silence.expanded
            Notifications.presentationMode = true
            const presenting = silence && silence.expanded && silence._shown === "Presentation Mode" && silence.endable
            if (silence) silence.end()
            const presentingEnded = !Notifications.presentationMode && silence && !silence.expanded
                && silence._shown === "Presentation Mode"
            ShellSettings.dndFrom = DateTime.hour24
            ShellSettings.dndTo = (DateTime.hour24 + 1) % 24
            ShellSettings.dndSchedule = true
            const scheduled = silence && silence.expanded && silence._shown === "Quiet hours" && silence.endable
                && root._findTrayNode(page, item => item.text === "Until " + DateTime.hourText(ShellSettings.dndTo)) !== null
            ShellSettings.dndSchedule = silenceWas.schedule
            ShellSettings.dndFrom = silenceWas.from
            ShellSettings.dndTo = silenceWas.to
            Notifications.setDnd(silenceWas.dnd, silenceWas.until)
            Notifications.presentationMode = silenceWas.presenting
            root._check(quietAtFirst && dndBand && dndEnded && presenting && presentingEnded && scheduled,
                "history says while popups are held, ends Do Not Disturb or Presentation Mode from there, and names quiet hours with their end and a pause")
            host.requestActivate()
            host.input.wait(40)
            MenuState.setRecentFilter("Mail")
            page.searchText = "Second"
            const searchOutsideApp = root._findTrayNode(page, item => item.label === "Search all apps")
            root._check(page.rowCount === 0 && searchOutsideApp && searchOutsideApp.visible,
                "no results in one app offers to search all notification history")
            if (searchOutsideApp) searchOutsideApp.Accessible.pressAction()
            host.input.wait(10)
            const broadenedField = root._findTrayNode(page, item => item.Accessible.name === "Search notifications")
            root._check(page.filter === "" && page.searchText === "Second" && page.rowCount === 1
                    && broadenedField && broadenedField.activeFocus,
                "searching all apps keeps the query and field focus and finds the other app")
            MenuState.setRecentFilter("")
            page.searchText = "message"
            const clearMatches = root._findTrayNode(page, item => item.label === "Clear matches")
            clearMatches.request()
            const armedForTwo = clearMatches.armed && clearMatches.armedLabel === "Clear 2?"
            const nextTime = Date.now()
            Notifications._prependHistory({ id: 905, appName: "Chat", summary: "Unrelated arrival", time: nextTime })
            const keptForUnrelated = clearMatches.armed
            Notifications._prependHistory({ id: 906, appName: "Mail", summary: "New matching message", time: nextTime + 1 })
            root._check(armedForTwo && keptForUnrelated && !clearMatches.armed
                    && clearMatches.armedLabel === "Clear 2?" && page.rowCount === 3,
                "a matching arrival disarms Clear matches while a filtered-out arrival leaves it armed")
            clearMatches.request()
            const armedForThree = clearMatches.armed && clearMatches.armedLabel === "Clear 3?"
            Notifications.historyModel.setProperty(0, "summary", "Revised matching message")
            Notifications.historyRevision++
            root._check(armedForThree && !clearMatches.armed && page.rowCount === 3,
                "changing a match's contents disarms the pending clear even when the count stays the same")
            Notifications.removeFromHistory(0)
            Notifications.removeFromHistory(0)
            page.searchText = ""
            const field = root._findTrayNode(page, item => item.Accessible.name === "Search notifications")
            const list = root._findTrayNode(page, item => typeof item.itemAtIndex === "function")
            list.forceLayout()
            const cardAt = index => root._findTrayNode(list.itemAtIndex(index), item => item.Accessible.role === Accessible.Notification)
            field.forceActiveFocus(Qt.TabFocusReason)
            host.input.keyClick(Qt.Key_Down)
            host.input.wait(10)
            root._check(cardAt(0).activeFocus, "Down from history search focuses the first message")
            host.input.keyClick(Qt.Key_Down)
            host.input.wait(10)
            const second = cardAt(1).activeFocus
            host.input.keyClick(Qt.Key_Up)
            host.input.wait(10)
            const first = cardAt(0).activeFocus
            host.input.keyClick(Qt.Key_Up)
            root._check(second && first && field.activeFocus,
                "history arrows move between messages and Up from the first returns to search")
            host.input.keyClick(Qt.Key_Down)
            host.input.wait(10)
            host.input.keyClick(Qt.Key_End)
            host.input.wait(10)
            const atEnd = cardAt(page.rowCount - 1).activeFocus
            host.input.keyClick(Qt.Key_Home)
            host.input.wait(10)
            root._check(page.rowCount > 1 && atEnd && cardAt(0).activeFocus,
                "End and Home in history jump to the oldest and the newest message")
            field.forceActiveFocus(Qt.TabFocusReason)
            host.input.keyClick(Qt.Key_Down)
            host.input.wait(10)
            host.input.keyClick(Qt.Key_Down)
            host.input.wait(10)
            host.input.keyClick(Qt.Key_Delete)
            host.input.wait(20)
            root._check(Notifications.historyCount === 1 && cardAt(0).activeFocus,
                "removing the last focused history row hands focus to the preceding message")
            Notifications._prependHistory({ id: 9201, appName: "Mail", summary: "First message", time: Date.now() })
            page.searchText = "Second"
            field.forceActiveFocus(Qt.TabFocusReason)
            field.cursorPosition = 0
            host.input.keyClick(Qt.Key_Delete)
            root._check(page.searchText === "econd" && Notifications.historyCount === 2,
                "Delete edits history search without removing a notification")
            page.searchText = "Second"
            host.input.keyClick(Qt.Key_Return)
            host.input.wait(10)
            host.input.keyClick(Qt.Key_Delete)
            host.input.wait(20)
            root._check(Notifications.historyCount === 1 && page.rowCount === 0 && field.activeFocus,
                "Delete removes the focused match and returns to search when other history remains")
            const clear = root._findTrayNode(page, item => item.label === "Clear search")
            clear.Accessible.pressAction()
            host.input.wait(10)
            root._check(page.rowCount === 1 && field.activeFocus && page.searchText === "",
                "the empty-results action clears search and keeps the field ready for typing")
            host.input.keyClick(Qt.Key_Down)
            host.input.wait(10)
            const remaining = list.itemAtIndex(0)
            // the text Ctrl+C copies, read without writing the session's clipboard
            root._check(remaining.copyText() === "First message",
                "Ctrl+C on a history entry copies its title and text, no blank line for a missing body")
            page.active = false
            remaining.removeSelf()
            root._check(Notifications.historyCount === 1,
                "an inactive history row refuses a retained remove action")
            page.active = true
            page.settleVisual(true)
            remaining.focusCard()
            host.input.keyClick(Qt.Key_Tab)
            host.input.wait(10)
            const remove = root._findTrayNode(remaining, item => item.Accessible.name === "Remove notification")
            root._check(remove.activeFocus && remove.visible && remove.opacity === 1,
                "Tab reveals the focused history row's remove button without pointer hover")
            remove.Accessible.pressAction()
            host.input.wait(20)
            root._check(Notifications.historyCount === 0,
                "the focused history remove button deletes the final entry")
            Notifications._prependHistory({ id: 9203, appName: "Mail", summary: "Still here", time: Date.now() })
            MenuState.setRecentFilter("Missing app")
            const showAll = root._findTrayNode(page, item => item.label === "Show all notifications")
            showAll.Accessible.pressAction()
            root._check(MenuState.recentFilter === "" && page.rowCount === 1 && Notifications.historyCount === 1,
                "an empty app filter offers a route back to all notifications without deleting history")
            Notifications._prependHistory({ id: 9204, appName: "Chat", summary: "Animated removal", time: Date.now() })
            ShellSettings.reduceMotion = false
            host.input.wait(220)
            page._focusRow(0)
            host.input.keyClick(Qt.Key_Delete)
            host.input.wait(20)
            root._check(Notifications.historyCount === 1 && cardAt(0).activeFocus,
                "focus moves to the next message while the removed card is still animating out")
            Notifications._prependHistory({ id: 9205, appName: "Chat", summary: "Selected sender", time: Date.now() })
            const navComponent = Qt.createComponent("modules/menu/RecentNav.qml")
            const nav = navComponent.status === Component.Ready ? navComponent.createObject(host.contentItem) : null
            root._check(nav !== null, "the recent app drawer builds beside history")
            if (nav) {
                MenuState.setRecentFilter("Chat")
                host.input.wait(Motion.fast * 2 + 90)
                page._focusRow(0)
                host.input.keyClick(Qt.Key_Delete)
                host.input.wait(20)
                root._check(MenuState.recentFilter === "" && field.activeFocus,
                    "removing the selected app's last notification clears its filter and restores keyboard focus")
                host.input.wait(Motion.fast * 2 + 90)
                root._check(page.rowCount === 1 && page._appliedFilter === "",
                    "the last sender shows its notifications as the app drawer closes")
                nav.destroy()
            }
            navComponent.destroy()
            page.destroy()
        }
        host.close()
        host.destroy()
        component.destroy()
        Notifications.clearHistory()
        MenuState.close()
        MenuState.setRecentFilter("")
        ShellSettings.reduceMotion = motionWas
    }

    // newer cards push one past the visible limit: it folds and fades where it stands, and its slot lets go when the fold ends
    function _checkNotificationFold(): void {
        const motionWas = ShellSettings.reduceMotion
        const fixture = notificationKeyboardFactory.createObject(root, { timeout: 60000 })
        const card = fixture.card
        fixture.input.wait(80)
        const rect = card.children.find(c => c._behaviorEnabled !== undefined)
        let finished = 0
        card.foldFinished.connect(() => finished++)
        ShellSettings.reduceMotion = true
        const stillUnderReduced = !card.foldAway() && !card._folding
        ShellSettings.reduceMotion = false
        const started = Date.now()
        const folding = card.foldAway() && card._folding && card.clip
        fixture.input.wait(60)
        const inTime = Date.now() - started < 170
        const midway = !inTime || (card.collapseRatio > 0 && card.collapseRatio < 1 && rect.opacity < 1)
        card.unfold()
        const back = !card._folding
        fixture.input.wait(Motion.ms(200) + 120)
        const unfolded = card.collapseRatio === 1 && rect.opacity === 1 && finished === 0 && !card._leaving
        card.foldAway()
        fixture.input.wait(Motion.ms(200) + 120)
        const done = finished === 1 && card.collapseRatio === 0
        root._check(stillUnderReduced && folding && midway && back && unfolded && done,
            "a card pushed past the visible limit folds away and reports it, and unfolds if it comes back first")
        card.unfold()
        fixture.input.wait(Motion.ms(200) + 120)
        card.foldAway()
        card.dismiss(false)
        root._check(card._leaving && !card._folding && fixture.input !== null,
            "dismissing a folding card plays its exit instead of the fold")
        fixture.input.wait(Motion.ms(210) + 120)
        root._check(fixture.dismissed === 1 && finished === 1,
            "and it leaves once, without a second fold report")
        fixture.close()
        fixture.destroy()
        ShellSettings.reduceMotion = motionWas
    }

    // a row arriving at the top of its run takes the run's header from the row below, and removing a row can take a header
    // from the one under it; both flip at once. The row growing in or folding away carries it, so text below never steps back
    function _checkHistoryRowCarry(): void {
        const motionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        MenuState.setRecentFilter("")
        MenuState.selectTab(MenuState.recentTab)
        MenuState.openAt(17, null, probeAnchor)
        Notifications.clearHistory()
        const now = Date.now()
        Notifications._prependHistory({ id: 9301, appName: "Mail", summary: "Older mail", time: now - 4000 })
        Notifications._prependHistory({ id: 9302, appName: "Chat", summary: "Chat between", time: now - 3000 })
        Notifications._prependHistory({ id: 9303, appName: "Mail", summary: "Newer mail", time: now - 2000 })
        const host = keyboardFixtureFactory.createObject(root, { width: 380, height: 640 })
        const component = Qt.createComponent("modules/menu/RecentPage.qml")
        const page = component.status === Component.Ready ? component.createObject(host.contentItem, {
            width: 332, viewportHeight: 600, active: true, powerOpen: false
        }) : null
        root._check(page !== null, "history builds for the row carry checks")
        if (page) {
            page.settleVisual(true)
            host.input.wait(80)
            const list = root._findTrayNode(page, item => typeof item.itemAtIndex === "function")
            const textY = summary => {
                const t = root._findTrayNode(list.contentItem, item => item.text === summary && item.visible)
                return t ? t.mapToItem(list, 0, 0).y : NaN
            }
            list.forceLayout()
            const newerBefore = textY("Newer mail"), olderBefore = textY("Older mail")
            Notifications._prependHistory({ id: 9304, appName: "Mail", summary: "Arrival", time: now - 1000 })
            list.forceLayout()
            const newerAfter = textY("Newer mail"), olderAfter = textY("Older mail")
            root._check(isFinite(newerBefore) && newerAfter >= newerBefore - 1.5 && olderAfter >= olderBefore - 1.5,
                "an arrival that takes its run's header does not step the rows below up before they slide down")
            host.input.wait(Motion.normal + 120)
            list.forceLayout()
            const chatRow = root._findTrayNode(list.contentItem, item => typeof item.removeSelf === "function"
                && item.modelData && item.modelData.summary === "Chat between")
            const olderSettled = textY("Older mail")
            if (chatRow) chatRow.removeSelf()
            list.forceLayout()
            const olderOnRemove = textY("Older mail")
            root._check(chatRow !== null && isFinite(olderSettled) && Math.abs(olderOnRemove - olderSettled) <= 1.5,
                "removing a row whose neighbour joins the run above leaves that neighbour's text in place as the row folds")
            host.input.wait(Motion.normal + 120)
            list.forceLayout()
            root._check(textY("Older mail") < olderSettled - 20,
                "the neighbour then rises into the removed row's place")
            page.destroy()
        }
        host.close()
        host.destroy()
        component.destroy()
        Notifications.clearHistory()
        MenuState.close()
        MenuState.setRecentFilter("")
        ShellSettings.reduceMotion = motionWas
    }

    // a click on an entry goes where Enter and a popup card's click go. The click on a whole entry is not made here: it would
    // ask the session's own compositor for the probe's window
    function _checkHistoryLeads(): void {
        MenuState.setRecentFilter("")
        MenuState.selectTab(MenuState.recentTab)
        MenuState.openAt(17, null, probeAnchor)
        Notifications.clearHistory()
        const now = Date.now()
        Notifications._prependHistory({ id: 9401, appName: "Mail", summary: "No window", time: now - 3000 })
        Notifications._prependHistory({ id: 9402, appName: "Notes", summary: "Long one", time: now - 2000,
            body: "A body that runs on and on past the second line of its row. ".repeat(6) })
        Notifications._prependHistory({ id: 9403, appName: "Chat", summary: "Has a window", time: now - 1000 })
        Notifications._prependHistory({ id: 9404, appName: "Screenshot", summary: "Screenshot saved", time: now - 500,
            body: "Screenshot_2027-01-01_12-00-00.png · copied to the clipboard" })
        const host = keyboardFixtureFactory.createObject(root, { width: 380, height: 640 })
        const component = Qt.createComponent("modules/menu/RecentPage.qml")
        const page = component.status === Component.Ready ? component.createObject(host.contentItem, {
            width: 332, viewportHeight: 600, active: true, powerOpen: false,
            windows: [{ ref: "probe", wsId: 1, wsRef: 1, cls: "chat", focusRank: 0 }]
        }) : null
        root._check(page !== null, "history builds for the click checks")
        if (page) {
            page.settleVisual(true)
            host.input.wait(80)
            const list = root._findTrayNode(page, item => typeof item.itemAtIndex === "function")
            list.forceLayout()
            const rowOf = summary => root._findTrayNode(list.contentItem, item => typeof item.removeSelf === "function"
                && item.modelData && item.modelData.summary === summary)
            const cardOf = row => root._findTrayNode(row, item => item.Accessible.role === Accessible.Notification)
            const chat = rowOf("Has a window"), mail = rowOf("No window"), notes = rowOf("Long one")
            root._check(page.sourceOf(chat.modelData)?.window?.ref === "probe" && page.sourceOf(mail.modelData) === null,
                "a history entry leads to its app's window, and nowhere without a window or a launcher")
            const savedWas = Capture._saved
            Capture._saved = ["/home/u/Pictures/Screenshots/Screenshot_2027-01-01_12-00-00.png", "/home/u/Videos/Screencasts/Recording_2027-01-01_12-00-00.mp4"]
            const opens = page.sourceOf(rowOf("Screenshot saved").modelData)?.command?.join(" ")
            root._check(opens === "xdg-open " + Capture._saved[0]
                    && page.sourceOf({ appName: "Screen recording", summary: "Recording saved", body: "Recording_2027-01-01_12-00-00.mp4" })?.command?.[1] === Capture._saved[1]
                    && page.sourceOf({ appName: "Mail", summary: "Look", body: "Screenshot_2027-01-01_12-00-00.png" }) === null
                    && page.sourceOf({ appName: "Screenshot", summary: "Screenshot saved", body: "Screenshot_2026-06-01_12-00-00.png" }) === null,
                "a saved screenshot or recording opens from its history entry, and only a file this run saved: " + opens)
            Capture.forget({ appName: "Screenshot", body: "Screenshot_2027-01-01_12-00-00.png · copied to the clipboard" })
            Capture.forget({ appName: "Firefox", body: "Recording_2027-01-01_12-00-00.mp4" })
            root._check(Capture._saved.join() === "/home/u/Videos/Screencasts/Recording_2027-01-01_12-00-00.mp4",
                "a shot moved to the trash from its card is no longer what its entry opens, and no other app's card does that")
            Capture._saved = savedWas
            host.input.mouseMove(cardOf(chat), 40, 16)
            host.input.wait(20)
            const led = chat._leads
            host.input.mouseMove(cardOf(mail), 40, 16)
            host.input.wait(20)
            root._check(led && !chat._leads && !mail._leads,
                "an entry with nothing more to read shows the hand only where a click has somewhere to go")
            const more = notes._expandable
            // on its first words, where the button of an opened entry stands before it is ever laid out
            const unseen = root._findTrayNode(notes, item => item.label === "Go to window" && item.triggered !== undefined)
            const words = unseen ? unseen.mapToItem(cardOf(notes), unseen.width / 2, unseen.height / 2) : Qt.point(40, 16)
            host.input.mouseClick(cardOf(notes), words.x, words.y, Qt.LeftButton)
            host.input.wait(20)
            root._check(more && unseen !== null && !unseen.visible && notes._expanded,
                "a click on an entry's first words opens it, as one anywhere else on it does: " + Math.round(words.x) + "," + Math.round(words.y))
            page.destroy()
        }
        host.close()
        host.destroy()
        component.destroy()
        Notifications.clearHistory()
        MenuState.close()
    }

    function _startHistoryPageProbe(): void {
        root._historyReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        root._checkHistoryKeyboard()
        root._checkHistoryRowCarry()
        root._checkHistoryLeads()
        root._checkNotificationFold()
        MenuState.setRecentFilter("")
        MenuState.openAt(17, null, probeAnchor)
        Notifications.clearHistory()
        Notifications._prependHistory({ id: 901, appName: "Mail", summary: "Match this", time: 2001 })
        Notifications._prependHistory({ id: 902, appName: "Chat", summary: "Keep this", time: 2002 })
        const pageComponent = Qt.createComponent("modules/menu/RecentPage.qml")
        root._historyPage = pageComponent.status === Component.Ready
            ? pageComponent.createObject(root, {
                width: 332, viewportHeight: 520, active: true, powerOpen: false
            }) : null
        root._check(root._historyPage !== null, "the history page builds with its search field")
        if (!root._historyPage) {
            ShellSettings.reduceMotion = root._historyReduceWas
            MenuState.close()
            Notifications.clearHistory()
            root._next()
            return
        }
        root._check(root._historyPage.hasHistory,
            "history search is available when notifications exist")
        root._historyPage.searchText = "match"
        root._check(root._historyPage.rowCount === 1 && root._historyPage.searching,
            "typing in the history page filters its displayed rows")
        root._check(root._historyPage.dismissInline() && root._historyPage.rowCount === 2
                && !root._historyPage.searching && !root._historyPage.dismissInline(),
            "Escape clears search once before allowing the menu to close")
        root._historyPage.searchText = "match"
        root._historyPage.clearAll()
        root._check(Notifications.historyCount === 1
                && Notifications.historyModel.get(0).id === 902 && root._historyPage.rowCount === 0
                && root._historyPage.hasHistory && root._historyPage.searching,
            "search stays available when a query has no matches but history remains")
        Notifications.clearHistory()
        root._check(!root._historyPage.hasHistory && !root._historyPage.searching
                && root._historyPage.rowCount === 0,
            "empty history hides search and clears the stale query")
        Notifications._prependHistory({ id: 902, appName: "Chat", summary: "Keep this", time: 2002 })
        Notifications._prependHistory({ id: 903, appName: "Mail", summary: "Match again", time: 2003 })
        root._historyPage.searchText = "match"
        ShellSettings.reduceMotion = false
        root._historyPage.clearAll()
        root._check(root._historyPage._clearing, "animated history clear captures results before fading")
        Notifications._prependHistory({ id: 904, appName: "Mail", summary: "Match arrival", time: 2004 })
        MenuState.setRecentFilter("Chat")
        _historyClearSettle.restart()
    }

    Timer {
        id: _historyClearSettle
        interval: 300
        onTriggered: {
            root._check(!root._historyPage._clearing && Notifications.historyCount === 2
                    && Notifications.historyModel.get(0).id === 904
                    && Notifications.historyModel.get(1).id === 902,
                "animated clear preserves later arrivals and does not follow a changed app filter")
            root._historyPage.active = false
            root._check(root._historyPage.searchText.length === 0,
                "leaving history resets the search for its next visit")
            root._historyPage.destroy()
            root._historyPage = null
            MenuState.close()
            MenuState.setRecentFilter("")
            ShellSettings.reduceMotion = root._historyReduceWas
            Notifications.clearHistory()
            root._next()
        }
    }

    property int _historyDiskCase: 0

    readonly property var _historyDiskCases: [
        { raw: '{"__version":2,"history":[],"futureField":"keep"}', name: "a newer-version history file" },
        { raw: '[{"summary":"keep malformed root"}]', name: "an array history root" },
        { raw: 'null', name: "a null history root" },
        { raw: '{"__version":1,"history":{"summary":"keep malformed history"}}', name: "a non-array history payload" }
    ]

    function _startHistoryPersistenceProbe(): void {
        root._historyDiskCase = 0
        root._prepareHistoryDiskCase()
    }

    function _prepareHistoryDiskCase(): void {
        // begin with saving enabled: a protected read must revoke earlier write permission
        Notifications._restoreFromDisk('{"__version":1,"history":[]}')
        const test = root._historyDiskCases[root._historyDiskCase]
        notificationDiskFixture.setText(test.raw)
        Notifications._restoreFromDisk(test.raw)
        root._check(Notifications.storeError.length > 0,
            test.name + " reports why persistence is paused")
        Notifications._prependHistory({ id: 9910 + root._historyDiskCase, appName: "Probe",
            summary: "Arrival after protected read " + root._historyDiskCase, time: 9910 + root._historyDiskCase })
        Notifications._saveHistory()
        _historyDiskSettle.restart()
    }

    Timer {
        id: _historyDiskSettle
        interval: 600
        onTriggered: _historyDiskReader.running = true
    }

    BoundedProcess {
        id: _historyDiskReader
        command: ["cat", ConfigStore.notificationsPath]
        timeoutMs: 2000
        stdout: StdioCollector { id: _historyDiskText }
        onExited: code => {
            root._check(code === 0, "the history persistence probe reads its file from disk")
            if (root._historyDiskCase < root._historyDiskCases.length) {
                const test = root._historyDiskCases[root._historyDiskCase]
                root._check(_historyDiskText.text === test.raw,
                    test.name + " remains untouched by a queued history save")
                root._historyDiskCase++
                if (root._historyDiskCase < root._historyDiskCases.length) {
                    root._prepareHistoryDiskCase()
                    return
                }
                const valid = '{"__version":1,"history":[]}'
                notificationDiskFixture.setText(valid)
                Notifications._restoreFromDisk(valid)
                Notifications._prependHistory({ id: 9901, appName: "Probe", summary: "History saving recovered", time: 9901 })
                Notifications._saveHistory()
                _historyDiskSettle.restart()
                return
            }
            const saved = JSON.parse(_historyDiskText.text)
            root._check(Notifications.storeError.length === 0
                    && saved.history.some(entry => entry.summary === "History saving recovered"),
                "a valid history file restores saving after a protected or malformed read")
            Qt.callLater(root._next)
        }
    }

    property var _notificationTimingCards: []
    property bool _notificationTimingReduceWas: false

    function _startNotificationTimingProbe(): void {
        root._notificationTimingReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        const template = {
            actions: [], hints: ({}), appIcon: "", image: "", appName: "Probe",
            desktopEntry: "", summary: "Timing probe", body: "", urgency: 1,
            expireTimeout: 350, resident: false, transient: false, hasInlineReply: false
        }
        root._notificationTimingCards = [
            notificationCardFactory.createObject(root, { notification: template }),
            notificationCardFactory.createObject(root, {
                notification: template, stackHovered: true
            }),
            notificationCardFactory.createObject(root, {
                notification: Object.assign({}, template, { expireTimeout: 0 })
            }),
            notificationCardFactory.createObject(root, {
                notification: Object.assign({}, template, { urgency: 2, expireTimeout: -1 })
            })
        ]
        _notificationTimingReplace.start()
        _notificationTimingBefore.start()
        _notificationTimingAfter.start()
    }

    Timer {
        id: _notificationTimingReplace
        interval: 350
        onTriggered: {
            const cards = root._notificationTimingCards
            for (let i = 0; i < cards.length; i++) {
                const timer = root._notificationExpiryTimer(cards[i])
                root._check(timer !== null, "a notification exposes its expiry timer to the timing probe")
                if (!timer) continue
                const before = timer.interval
                // the 400 ms minimum display interval holds for this short sender timeout
                cards[i].timeoutStartedAt = Date.now()
                if (i < 2)
                    root._check(timer.interval === before,
                        "a replacement can leave its notification timeout interval unchanged")
            }
            root._check(!root._notificationExpiryTimer(cards[2]).running
                    && !root._notificationExpiryTimer(cards[3]).running,
                "updating persistent and default-critical notifications keeps their timers stopped")
        }
    }

    Timer {
        id: _notificationTimingBefore
        interval: 600
        onTriggered: {
            const cards = root._notificationTimingCards
            root._check(cards[0].enabled,
                "updated notification content survives the original expiry deadline")
            root._check(cards[1].enabled,
                "updating a hovered notification keeps its timeout paused")
            cards[1].stackHovered = false
        }
    }

    Timer {
        id: _notificationTimingAfter
        interval: 1200
        onTriggered: {
            const cards = root._notificationTimingCards
            root._check(!cards[0].enabled,
                "an updated notification expires at its replacement deadline")
            root._check(!cards[1].enabled,
                "a notification updated while hovered expires after the pointer leaves")
            root._check(cards[2].enabled && cards[3].enabled,
                "persistent and default-critical notifications survive a content update")
            for (let i = 0; i < cards.length; i++) cards[i].destroy()
            root._notificationTimingCards = []
            ShellSettings.reduceMotion = root._notificationTimingReduceWas
            Qt.callLater(root._next)
        }
    }
}
