pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris as Mp
import "config"
import "services/CalendarEvents.js" as Khal
import "services/TimeZonePlace.js" as TimeZonePlace
import "services"
import "modules/bar"
import "modules/common"
import "modules/bar/widgets"
import "modules/menu/controls"
import "modules/menu/settings"

// The menu and what opens from the bar: Home, Now Playing, dropdowns, cards, page motion, focus and the calendar.
LogicProbe {
    id: root

    checks: [
        root._checkSmoothGlide,
        root._checkPageLayout,
        root._checkAccessibleControls,
        root._checkShortcutSurfaces,
        root._checkScrollHolds,
        root._checkPanelFocus,
        root._checkPowerRail,
        root._checkCalendarEvents,
        root._checkWeather,
        root._checkPageBuildHidden,
        root._checkCardWidenKeepsMargin,
        root._checkCardCentresOnWidget,
        root._checkSideCardWindow,
        root._checkPagedCardKeepsLeft,
        root._checkCardGrowsWhileOpening,
        root._checkCardHoldsWhileClosing,
        root._checkCardGrowsFromWidget,
        root._checkCardMovesBetweenWidgets,
        root._checkCardFollowsFold,
        root._checkPopupRows,
        root._checkProcessUnfolds,
        root._checksSurfaceGatingAndDropdowns,
        root._checksNowPlayingAndHomeDisplays,
        root._checksRailWavesAndAudioRoutes,
        root._checksMenuControls
    ]
    waits: [
        root._startSelectFadeProbe,
        root._startResourceProbe,
        root._startDirectAnchorProbe,
        root._startPageMotionChecks
    ]
    settled: root._zoneLinkDone
    function _closing(): void {
        root._check(root._zoneLinkDone, "the time zone link check completes")
    }

    property bool _zoneLinkDone: false

    QtObject {
        id: invalidProbeAnchor
        property string menuAnchorX: "not-a-number"
    }

    Component { id: pageShellFactory; PageShell {} }
    Component { id: popupCardFactory; FloatingPopupCard { height: 44 } }
    Component { id: naturalCardFactory; FloatingPopupCard {} }

    Component {
        id: pageLoaderFactory
        PageLoader {
            layoutWidth: 332
            shown: true
            sourceComponent: PageShell { active: true; powerOpen: false }
        }
    }

    // a page built while the menu is open: its loader's flags reach it before its build completes
    Component {
        id: openMenuPageLoaderFactory
        PageLoader {
            layoutWidth: 332
            shown: true
            pageActive: true
            animateOnCreate: true
            sourceComponent: PageShell {
                property bool built: false
                property real opaqueBeforeBuilt: 0
                property bool enabledAtCompletion: true
                onOpacityChanged: if (!built) opaqueBeforeBuilt = Math.max(opaqueBeforeBuilt, opacity)
                Component.onCompleted: {
                    enabledAtCompletion = enabled
                    built = true
                }
            }
        }
    }

    Component { id: armConfirmFactory; ArmConfirm {} }

    Component {
        id: menuControlsWindowFactory
        // a Quickshell window, so a hairline reads the real device-pixel ratio, which a plain Window leaves at 1
        FloatingWindow {
            implicitWidth: 420; implicitHeight: 360; visible: true
            property alias select: controlsSelect
            property alias entries: controlsEntries
            property alias input: controlsInput
            SelectRow { id: controlsSelect; width: 400; label: "Grid picker"; model: [{ value: 1, label: "One" }, { value: 2, label: "Two" }, { value: 3, label: "Three" }]; currentValue: 1 }
            EntryList { id: controlsEntries; y: 200; width: 400; textRole: "name"; model: [{ name: "One" }, { name: "Two" }, { name: "Three" }] }
            TestCase { id: controlsInput; when: false }
        }
    }

    Component {
        id: panelKeyboardWindowFactory
        Window {
            id: fixture
            visible: true
            width: 460; height: 1000
            property alias input: input
            property alias outside: outside
            property int escapes: 0
            Shortcut { sequence: "Escape"; context: Qt.ApplicationShortcut; onActivated: fixture.escapes++ }
            ActionButton { id: outside; y: 960; label: "Outside panel" }
            TestCase { id: input; when: false }
        }
    }

    Component {
        id: popupRowsFactory
        WellRows {
            width: 360
            ControlRow { glyph: "󰤨"; title: "State"; showSwitch: true; apart: true; expandable: true }
            InlineOptionRow { glyph: "󰤨"; label: "Choice" }
            ToggleRow { glyph: "󰤨"; label: "Toggle" }
            ChoiceChipRow { glyph: "󰤨"; label: "Chips"; model: [{ value: 1, label: "One" }, { value: 2, label: "Two" }] }
            SelectRow { glyph: "󰤨"; label: "Select"; model: [{ value: 1, label: "One" }] }
            HintText { text: "Hint" }
            ControlRow { glyph: "󰤨"; title: "Plain"; compact: true }
        }
    }

    Component {
        id: edgeColumnFactory
        Column {
            id: _edgeColumn
            width: 320
            property alias tool: _edgeTool
            property alias label: _edgeLabel
            property alias first: _edgeFirst
            property alias last: _edgeLast
            Text { id: _edgeLabel; text: "Probe label" }
            InlineOptionRow { id: _edgeFirst; width: 320; label: "First" }
            InlineOptionRow { id: _edgeLast; width: 320; label: "Last" }
            EdgeRadius { id: _edgeTool; column: _edgeColumn; radius: 12 }
        }
    }

    Component { id: swatchRowFactory; SwatchRow { options: [{ name: "Probe accent" }] } }

    Component {
        id: choiceChipFactory
        ChoiceChipRow {
            width: 320
            label: "Probe choice"
            currentValue: "a"
            model: [{ value: "a", label: "A" }, { value: "b", label: "B" }]
        }
    }

    Component { id: mediaButtonFactory; MediaButton { available: true; accessibleName: "Media action" } }
    Component { id: glideHostFactory; Item { property SmoothGlide glide: SmoothGlide { target: 0; duration: 240; holdsSnaps: true } } }

    Component {
        id: pixelSnapFactory
        Item {
            id: _snapFixture
            readonly property PixelSnap snap: _snapFixtureOffset
            x: 10.3
            width: 10; height: 10
            transform: PixelSnap { id: _snapFixtureOffset; item: _snapFixture; dpr: 1.25 }
        }
    }

    Component { id: waveLineFactory; WaveLine { width: 200; height: 16; value: 0.75; flowing: true } }

    Component {
        id: selectRowFactory
        SelectRow {
            width: 320
            label: "Probe select"
            currentValue: "a"
            model: [{ value: "a", label: "A" },
                    { value: "b", label: "B" }]
        }
    }

    Component { id: stableObjectListFactory; StableObjectList {} }
    Component { id: stableListMemberFactory; QtObject { property bool playing: false } }

    Component {
        id: stableListObserverFactory
        QtObject {
            required property var model
            readonly property int playingCount: model.values.filter(item => item.playing).length
        }
    }

    Component { id: actionButtonFactory; ActionButton { label: "Probe action" } }
    Component { id: iconButtonFactory; IconButton { accessibleName: "Probe icon" } }

    function _checkAccessibleControls(): void {
        for (const factory of [actionButtonFactory, iconButtonFactory, mediaButtonFactory]) {
            const visibilityHost = Qt.createQmlObject("import QtQuick; Item {}", barFixtureHost)
            const button = factory.createObject(visibilityHost)
            let buttonActions = 0
            button.triggered.connect(() => buttonActions++)
            button.Accessible.pressAction()
            root._check(buttonActions === 1 && button.Accessible.focusable,
                "a visible " + button.accessibleName + " accepts its accessible action")
            button.visible = false
            button.activate()
            button.Accessible.pressAction()
            root._check(buttonActions === 1 && !button.Accessible.focusable,
                "a hidden " + button.accessibleName + " rejects direct and accessible activation")
            button.visible = true
            visibilityHost.visible = false
            button.Accessible.pressAction()
            root._check(buttonActions === 1 && !button.Accessible.focusable,
                "hiding a parent also disables its " + button.accessibleName)
            visibilityHost.visible = true
            button.enabled = false
            button.Accessible.pressAction()
            root._check(buttonActions === 1, "a disabled " + button.accessibleName + " rejects activation")
            button.enabled = true
            button.Accessible.pressAction()
            root._check(buttonActions === 2 && button.Accessible.focusable,
                "a restored " + button.accessibleName + " becomes available again")
            visibilityHost.destroy()
        }
        const secondsWas = ShellSettings.showSeconds
        ShellSettings.setValue("showSeconds", false)
        const toggle = toggleRowFactory.createObject(root, { key: "showSeconds" })
        toggle.Accessible.toggleAction()
        root._check(ShellSettings.showSeconds && toggle.checked && toggle.Accessible.checked,
            "accessible checkbox toggles persist through the settings setter")
        toggle.enabled = false
        toggle.Accessible.toggleAction()
        root._check(ShellSettings.showSeconds,
            "a disabled checkbox rejects accessible toggle actions")
        toggle.enabled = true
        toggle.available = false
        toggle.Accessible.toggleAction()
        root._check(!ShellSettings.showSeconds && !toggle.checked,
            "an unavailable checked setting can still be switched off accessibly")
        toggle.Accessible.toggleAction()
        root._check(!ShellSettings.showSeconds,
            "an unavailable unchecked setting cannot be switched on accessibly")
        toggle.dependsNote = "Install the missing helper to enable this setting"
        const dependencyMotionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        const dependency = root._findTrayNode(toggle, item => item.text === toggle._detailText)
        root._check(toggle.opacity === 1 && dependency !== null
                && dependency.opacity === 1 && !toggle._canToggle,
            "an unavailable setting keeps its dependency explanation readable without enabling the control")
        root._check(dependency.maximumLineCount > 2,
            "dependency explanations can wrap beyond two lines instead of losing their reason")
        ShellSettings.reduceMotion = dependencyMotionWas
        toggle.available = true
        const togglePage = Qt.createQmlObject("import QtQuick\nItem {}", root)
        const noteRow = toggleRowFactory.createObject(togglePage, { dependsNote: "Needs a helper" })
        togglePage.enabled = false
        root._check(!noteRow.enabled && !noteRow._showDependsNote,
            "a page disabled for its transition does not flash a row's dependency note")
        togglePage.enabled = true
        noteRow.blocked = true
        root._check(!noteRow.enabled && noteRow._showDependsNote,
            "a row that refuses on its own explains why")
        togglePage.destroy()
        toggle.Accessible.pressAction()
        root._check(ShellSettings.showSeconds && toggle.checked,
            "accessible checkbox press and toggle actions share the settings path")
        toggle.destroy()
        ShellSettings.setValue("showSeconds", secondsWas)

        const control = controlRowFactory.createObject(root, { showSwitch: true })
        let activations = 0
        control.activated.connect(() => { activations++; control.active = !control.active })
        control.Accessible.toggleAction()
        root._check(activations === 1 && control.active && control.Accessible.checked,
            "accessible switch toggles call the control's activation handler")
        control.enabled = false
        control.Accessible.toggleAction()
        control.enabled = true
        control.available = false
        control.Accessible.toggleAction()
        control.available = true
        control.passive = true
        control.Accessible.toggleAction()
        root._check(activations === 1,
            "disabled, unavailable and passive switches reject accessible toggles")
        control.passive = false
        control.showSwitch = false
        control.Accessible.toggleAction()
        root._check(activations === 1,
            "a button control does not respond to checkbox toggle actions")
        control.Accessible.pressAction()
        root._check(activations === 2,
            "a button control remains accessible through its press action")
        control.badgeCount = 2
        let badgeActions = 0
        control.badgeActivated.connect(() => badgeActions++)
        const badge = root._findTrayNode(control, item =>
            item.Accessible.name === "2 missed notifications")
        root._check(badge !== null, "a notification badge exposes its accessible action")
        if (badge !== null) {
            badge.Accessible.pressAction()
            root._check(badgeActions === 1, "an enabled notification badge opens its destination")
            control.enabled = false
            badge.Accessible.pressAction()
            control.enabled = true
            control.available = false
            badge.Accessible.pressAction()
            control.available = true
            control.passive = true
            badge.Accessible.pressAction()
            root._check(badgeActions === 1,
                "disabled, unavailable and passive rows reject accessible badge actions")
            control.passive = false
            control.badgeCount = 0
            badge.Accessible.pressAction()
            root._check(badgeActions === 1,
                "a removed notification badge rejects its retained accessible action")
        }
        control.destroy()

        const option = inlineOptionFactory.createObject(root, { accessiblePrefix: "Probe choice" })
        let selections = 0
        option.triggered.connect(() => { selections++; option.selected = true })
        option.Accessible.toggleAction()
        root._check(selections === 1 && option.selected && option.Accessible.checked,
            "accessible radio toggles select an inline option")
        option.Accessible.toggleAction()
        root._check(selections === 1 && option.selected,
            "toggling a selected inline radio does not deselect or retrigger it")
        option.selected = false
        option.enabled = false
        option.Accessible.toggleAction()
        option.enabled = true
        option.interactive = false
        option.Accessible.toggleAction()
        option.interactive = true
        option.accessiblePrefix = ""
        option.Accessible.toggleAction()
        root._check(selections === 1 && !option.selected,
            "disabled, non-interactive and button options reject radio toggles")
        const optionMotionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        option.interactive = true
        option.busy = true
        option.trigger()
        root._check(option.opacity === 1 && selections === 1,
            "a busy inline row keeps progress readable without accepting another action")
        option.enabled = false
        root._check(option.opacity === Theme.disabledOpacity,
            "a busy row still respects a disabled parent control")
        ShellSettings.reduceMotion = optionMotionWas
        option.destroy()

        const swatches = swatchRowFactory.createObject(barFixtureHost)
        let picks = 0
        swatches.picked.connect(index => { picks++; swatches.activeIndex = index })
        const swatch = root._findTrayNode(swatches, item => item.name === "Probe accent")
        root._check(swatch !== null, "the accent fixture creates an accessible swatch")
        if (swatch !== null) {
            swatch.Accessible.toggleAction()
            root._check(picks === 1 && swatches.activeIndex === 0 && swatch.Accessible.checked,
                "accessible radio toggles select an accent swatch")
            swatch.Accessible.toggleAction()
            swatches.activeIndex = -1
            swatches.enabled = false
            swatch.Accessible.toggleAction()
            root._check(picks === 1 && swatches.activeIndex === -1,
                "selected and disabled swatches reject additional toggle actions")
            swatches.enabled = true
            swatches.visible = false
            swatch.Accessible.pressAction()
            root._check(picks === 1 && !swatch.Accessible.focusable,
                "hidden accent swatches reject accessibility actions")
            swatches.visible = true
            swatch.Accessible.pressAction()
            root._check(picks === 2 && swatches.activeIndex === 0,
                "a revealed accent swatch becomes interactive again")
            const reduceWas = ShellSettings.reduceMotion
            ShellSettings.reduceMotion = false
            swatches.options = [{name: "A"}, {name: "B"}, {name: "C"}]
            const spring = swatches.resources.find(item => item._velocity !== undefined)
            swatches.activeIndex = 2
            root._check(spring && spring._tick.running,
                "an active swatch selection starts its frame driver")
            swatches.hoveredIndex = 2
            swatches.visible = false
            root._check(spring && !spring._tick.running && spring.value === spring.target
                    && swatches.hoveredIndex === -1,
                "hiding colour settings stops its selection frames and clears hover state")
            swatches.visible = true
            swatches.activeIndex = 0
            swatches.enabled = false
            root._check(spring && !spring._tick.running,
                "disabling a swatch group retires an in-flight selection spring")
            swatches.options = [{name: "A"}]
            swatches.activeIndex = 5
            root._check(swatches._slot === 0 && spring && spring.target === 0,
                "a removed swatch cannot leave its selection beyond the remaining options")
            ShellSettings.reduceMotion = reduceWas
        }
        swatches.destroy()

        const choices = choiceChipFactory.createObject(root)
        let choicesMade = 0
        choices.chosen.connect(value => { choicesMade++; choices.currentValue = value })
        const chip = root._findTrayNode(choices, item => item.optionLabel === "B")
        root._check(chip !== null, "the accessible choice chip fixture creates its options")
        if (chip !== null) {
            chip.Accessible.toggleAction()
            root._check(choicesMade === 1 && choices.currentValue === "b" && chip.Accessible.checked,
                "accessible radio toggles select a choice chip")
            chip.Accessible.toggleAction()
            choices.currentValue = "a"
            choices.enabled = false
            chip.Accessible.toggleAction()
            root._check(choicesMade === 1 && choices.currentValue === "a",
                "selected and disabled choice chips reject additional toggle actions")
        }
        choices.destroy()

        // the options a volume or brightness row opens: only the row at the card's edge takes its corner
        const edged = edgeColumnFactory.createObject(barFixtureHost)
        const bottomEdge = edged.last.bottomRadius === 12 && edged.first.bottomRadius === 0 && edged.first.topRadius === 0
        edged.last.visible = false
        const movedUp = edged.first.bottomRadius === 12 && edged.last.bottomRadius === 0
        edged.tool.top = true
        const labelLeads = edged.tool.edge === null && edged.first.topRadius === 0 && edged.first.bottomRadius === 0
        edged.label.visible = false
        root._check(bottomEdge && movedUp && labelLeads && edged.first.topRadius === 12 && edged.first.bottomRadius === 0,
            "an opened row's choices round only the fill at the card's edge, and none behind a label there")
        edged.destroy()

        const quick = quickSliderFactory.createObject(root, { expandable: true })
        let expansions = 0
        quick.expandToggled.connect(() => { expansions++; quick.expanded = !quick.expanded })
        const chevron = root._findTrayNode(quick, item => item.Accessible.name === "Show audio options")
        root._check(chevron !== null, "quick slider expansion has a named accessible button")
        if (chevron !== null) {
            chevron.Accessible.pressAction()
            root._check(expansions === 1 && quick.expanded
                    && chevron.Accessible.name === "Hide audio options",
                "accessible quick slider expansion updates the action name")
            quick.enabled = false
            chevron.Accessible.pressAction()
            quick.enabled = true
            quick.expandable = false
            chevron.Accessible.pressAction()
            root._check(expansions === 1,
                "disabled and non-expandable quick sliders reject accessible expansion")
        }
        let levelChanges = 0
        let muteActions = 0
        quick.glyphClickable = true
        quick.glyphClicked.connect(() => { muteActions++; quick.muted = !quick.muted })
        const muteButton = root._findTrayNode(quick, item => item.Accessible.name === "Mute audio")
        root._check(muteButton !== null, "a quick slider exposes its named mute action")
        if (muteButton) {
            muteButton.Accessible.pressAction()
            root._check(muteActions === 1 && quick.muted
                    && muteButton.Accessible.name === "Unmute audio",
                "muting a device changes its accessible action to unmute")
            muteButton.Accessible.pressAction()
            root._check(muteActions === 2 && !quick.muted
                    && muteButton.Accessible.name === "Mute audio",
                "unmuting restores the mute action name")
            quick.enabled = false
            muteButton.Accessible.pressAction()
            quick.enabled = true
            quick.glyphClickable = false
            muteButton.Accessible.pressAction()
            root._check(muteActions === 2,
                "disabled or unavailable audio still rejects accessible mute actions")
        }
        quick.moved.connect(() => { levelChanges++ })
        quick.adjustable = false
        quick.expandable = true
        const level = root._findTrayNode(quick, item => typeof item.nudge === "function")
        root._check(level !== null, "a quick slider exposes its level control")
        if (level) {
            level.nudge(1, 1)
            root._check(!level.interactive && levelChanges === 0,
                "an unavailable device rejects level changes")
            quick._requestExpand()
            root._check(expansions === 2,
                "an unavailable level still permits opening its device picker")
            quick.adjustable = true
            level.nudge(1, 1)
            root._check(level.interactive && levelChanges === 1,
                "a recovered device immediately accepts level changes again")
        }
        quick.destroy()
    }

    // what the silere:menu and silere:tray global shortcuts call: Home unanchored, a second press closes it
    function _checkShortcutSurfaces(): void {
        const was = { open: MenuState.open, tab: MenuState.activeTab, tray: ShellSettings.trayWidget }
        MenuState.close()
        MenuState.selectTab(MenuState.settingsTab)
        const opened = ControlSurfaces.keybindToggle("menu")
        const onHome = MenuState.open && MenuState.activeTab === MenuState.homeTab
            && MenuState.anchorSource === null && MenuState.triggerScreen === null
        const closed = ControlSurfaces.keybindToggle("menu")
        const shut = !MenuState.open
        TrayMenuState.close()
        ShellSettings.trayWidget = false
        const trayHidden = ControlSurfaces.keybindToggle("tray")
        const trayShut = !TrayMenuState.open
        ShellSettings.trayWidget = was.tray
        const pairs = [["calendar", CalendarState], ["quick", QuickActionsState]].map(([name, state]) => {
            state.close()
            const up = ControlSurfaces.keybindToggle(name) === "ok" && state.open
            return up && ControlSurfaces.keybindToggle(name) === "ok" && !state.open
        })
        const wasSwitched = { bar: Monitors.barsHidden, dnd: ShellSettings.dnd, until: ShellSettings.dndUntil }
        ControlSurfaces.keybindToggle("bar")
        ControlSurfaces.keybindToggle("dnd")
        const switched = Monitors.barsHidden !== wasSwitched.bar && ShellSettings.dnd !== wasSwitched.dnd
        Monitors.barsHidden = wasSwitched.bar
        ShellSettings.dnd = wasSwitched.dnd
        ShellSettings.dndUntil = wasSwitched.until
        root._check(pairs.every(Boolean) && switched,
            "the calendar, quick actions, bar and Do Not Disturb shortcuts each open, close or switch what they name")
        const unknown = ControlSurfaces.keybindToggle("launcher")
        MenuState.selectTab(was.tab)
        if (was.open) MenuState.openUnanchored()
        root._check(opened === "ok" && onHome && closed === "ok" && shut,
            "the menu shortcut opens Home with no anchor and a second press closes it")
        root._check(trayHidden.startsWith("error: the system tray is hidden") && trayShut
                && unknown === "error: no shortcut surface named launcher" && MenuState.open === was.open,
            "the tray shortcut says when the tray is hidden, and an unknown shortcut name opens nothing")
    }

    // over a bottom bar a picker opens above its row, and switching pickers arms two holds on one page
    function _checkScrollHolds(): void {
        const host = keyboardFixtureFactory.createObject(root)
        const flick = flickableFactory.createObject(host.contentItem)
        host.requestActivate()
        host.input.wait(20)
        const holdFor = y => {
            const row = Qt.createQmlObject("import QtQuick; Item { width: 100; height: 40 }", flick.contentItem)
            row.y = y
            const hold = Qt.createQmlObject("import \"modules/menu/controls\"; ScrollHold {}", root)
            hold.item = row
            return hold
        }
        const closing = holdFor(100), opening = holdFor(300)
        closing.arm(false)
        root._check(flick.scrollHold === closing, "a closing picker's hold takes the page when no other is at work")
        opening.arm(true)
        root._check(flick.scrollHold === opening && opening.leads,
            "the picker that opens takes the page from the one closing: its row is under the pointer")
        closing.arm(false)
        root._check(flick.scrollHold === opening, "a hold armed for a close yields to the one opening, whichever order they arm in")
        closing.item.y = 160
        flick.contentY = 0
        closing._hold()
        root._check(flick.contentY === 0, "a hold that yielded leaves the page where the leading hold keeps it")
        opening.item.y = 340
        opening._hold()
        root._check(flick.contentY === 40, "the leading hold scrolls its row back under the pointer")
        opening._y = NaN
        closing.arm(false)
        root._check(flick.scrollHold === closing, "a released hold no longer leads, so a later close holds its own row")
        host.input.mouseWheel(flick, 50, 50, 0, -120)
        for (let i = 0; i < 40 && flick.contentY <= 40; i++) host.input.wait(35)
        const scrolled = flick.contentY
        flick.cancelFlick()
        closing.item.y += 90
        closing._hold()
        root._check(scrolled > 40 && flick.scrollHold === null && flick.contentY === scrolled,
            "wheel scrolling releases a picker hold before its next animation frame can pull the page back")
        closing.item.destroy(); opening.item.destroy(); closing.destroy(); opening.destroy(); flick.destroy()
        host.close()
        host.destroy()
    }

    // the switches stand as tiles beside two tall bars; a list takes the tiles' side, and the bars and readings stay in use
    function _checkWideHome(host, homeComponent): void {
        const soundWas = Audio._profilePresentation
        Audio._profilePresentation = { ready: true, micReady: true, volume: 0.5, effectiveVolume: 0.5, muted: false,
            name: "Probe output", micVolume: 0.5, micEffectiveVolume: 0.5, micMuted: false, sourceName: "Probe input" }
        const home = homeComponent.createObject(host.contentItem, { width: 692, active: true })
        home._wiredShown = home._wifiAvailable = home._btAvailable = true
        host.input.wait(20)
        const pane = root._findTrayNode(home, item => item.which !== undefined && item.heading !== undefined)
        const tiles = home._tiles, grid = tiles[0].parent
        const volume = home._openerOf("volume"), light = home._openerOf("brightness"), readings = home._openerOf("cpu")
        const at = item => item.mapToItem(home, 0, 0, item.width, item.height)
        const spots = () => tiles.map(tile => tile.x + ":" + tile.y + ":" + tile.width).join() + "|" + home.implicitHeight
        const placed = spots()
        const shown = Array.from(grid.children).filter(item => item.visible && item.tile)
        const lines = [...new Set(tiles.map(tile => tile.y))].map(y => tiles.filter(tile => tile.y === y))
        root._check(tiles.length >= 5 && shown.length === tiles.length && shown.every((tile, i) => tile === tiles[i])
                && lines.length === Math.ceil(tiles.length / 2) && lines.every(line => line[0].x === 0
                    && line[line.length - 1].x + line[line.length - 1].width === home._mainW)
                && tiles.every(tile => tile.height === home._tileH) && home._tileH >= 64,
            "Home's tiles fill their side to one edge, two to a line, and an odd one has a line to itself")
        const last = light.wanted ? light : volume
        root._check(at(readings).top === at(tiles[tiles.length - 1]).bottom + home.gap && at(readings).left === 0
                && at(readings).right === home._mainW && at(volume).left === home._mainW + home.gap && at(last).right === 692
                && [volume, last].every(bar => at(bar).top === home._mainY && Math.round(at(bar).bottom) === home._foot)
                && at(readings).bottom === home._foot,
            "the readings stand under the tiles, and the bars beside both, from the same line to the same line")
        const cabled = [home._wifiAvailable, home._btAvailable]
        home._wifiAvailable = home._btAvailable = false
        home.leastHeight = 420
        host.input.wait(20)
        root._check(home._foot >= 420 && home._foot < 420 + 4 * home._lines && at(readings).bottom === home._foot,
            "with few switches the tiles grow until nothing in the menu stands empty under them (" + [home._foot, home._tileH] + ")")
        home.leastHeight = 0
        home._wifiAvailable = cabled[0]; home._btAvailable = cabled[1]
        readings.batteryShown = true
        host.input.wait(20)
        const gauges = Array.from(root._findTrayNode(readings, item => item.which === "cpu").parent.children).filter(item => item.which)
        const edges = gauges.map(cell => at(cell).left + "-" + at(cell).right).join()
        const half = (home._tileW - home.gap) / 2, second = home._tileW + home.gap
        root._check(edges === [[0, half], [half + home.gap, home._tileW], [second, second + half], [second + half + home.gap, home._mainW]]
                .map(e => e.join("-")).join(),
            "two readings stand under each column of tiles, edge to edge with it: " + edges)
        readings.batteryShown = Qt.binding(() => readings.readings.batteryShown)
        // a click outside the window goes nowhere
        const hostWidth = host.width
        host.width = 720
        host.input.wait(20)
        root._checkTileClicks(host, home)
        root._checkUprightBar(host, home, volume)
        host.width = hostWidth
        home._togglePicker("dnd")
        host.input.wait(Motion.slow + 60)
        const dnd = home._openerOf("dnd"), awake = home._openerOf("awake")
        const beside = () => volume.visible && volume.enabled && home.levelsBottom > 0
        root._check(pane.visible && pane.opacity === 1 && pane.heading === "Do Not Disturb" && dnd.expanded
                && pane.x === 0 && pane.width === home._mainW && pane.y === home._mainY && pane.height === home._mainH
                && tiles.concat(readings).every(item => !item.visible && !item.enabled) && beside()
                && root._findTrayNode(pane, item => item.label === "For 1 hour") !== null && spots() === placed,
            "a tile's list takes the place of the tiles and the readings, and leaves the bars where they are, in use")
        const head = root._homeParts(pane, item => item.Accessible.role === Accessible.CheckBox && item.Accessible.name === "Do Not Disturb")[0]
        const dndWas = ShellSettings.dnd, untilWas = ShellSettings.dndUntil
        Notifications.setDnd(false, 0)
        host.width = 720
        host.input.wait(20)
        host.input.mouseClick(head, head.width / 2, head.height / 2)
        const forever = root._findTrayNode(pane, item => item.label === "Until turned off")
        const switchedOn = Notifications.dnd && head.checked && forever.selected && home._picker === "dnd"
        host.input.mouseClick(head, head.width / 2, head.height / 2)
        root._check(switchedOn && !Notifications.dnd && !head.checked && !forever.selected,
            "a list's head switches what its tile does, with the list still out")
        host.width = hostWidth
        ShellSettings.dndUntil = untilWas
        ShellSettings.dnd = dndWas
        home._togglePicker("awake")
        let cardStayed = true
        for (let i = 0; pane.shown !== "awake" && i < 50; i++) {
            host.input.wait(10)
            cardStayed = cardStayed && pane.opacity === 1
        }
        root._check(cardStayed && pane.shown === "awake" && awake.expanded && !dnd.expanded
                && root._findTrayNode(pane, item => item.label === "For 2 hours") !== null && spots() === placed,
            "another list takes the place of the one that is out, with the card never leaving")
        const timed = [30, 60, 120, 240].map(minutes => root._findTrayNode(pane, item => item.minutes === minutes))
        root._check(timed.every(row => row && row.status.startsWith("Until ")), "every length of time says the hour it ends at")
        home._togglePicker("wifi")
        for (let i = 0; pane.shown !== "wifi" && i < 50; i++) host.input.wait(10)
        host.input.wait(Motion.slow + 60)
        const editor = root._findTrayNode(pane, item => item.label === "Network settings")
        root._check(editor && Math.abs(editor.mapToItem(pane, 0, editor.height).y - pane.height) <= 4,
            "what is not a network stands at the foot of the Wi-Fi list's card")
        const backed = home.dismissInline()
        host.input.wait(Motion.slow + 60)
        root._check(backed && home._picker === "" && pane.shown === "" && !pane.visible
                && tiles.concat(readings).every(item => item.visible && item.enabled)
                && beside() && spots() === placed && !home.dismissInline(),
            "Escape brings the tiles back and unloads the list, and the next one is the menu's")
        root._check(!Media.available && root._homeParts(home, item => item.glowStrength !== undefined).length === 0
                && home.implicitHeight === home._foot,
            "Home builds no player while nothing plays, and keeps no room for one")
        // a list hides its opener, which takes the keyboard back all the same
        const cpu = root._findTrayNode(home, item => item.label === "CPU" && item.openable)
        cpu.forceActiveFocus(Qt.TabFocusReason)
        home._togglePicker("cpu")
        host.input.wait(30)
        const wentIn = host.activeFocusItem && host.activeFocusItem.Accessible.name === "Back"
        home.dismissInline()
        root._check(wentIn && cpu.activeFocus, "a list opened from the keyboard takes the keys along and gives them back")
        const cells = root._homeParts(home, item => item.reading !== undefined && item.openable !== undefined && item.visible)
        const wide = cell => root._homeParts(cell, item => item.text !== undefined && item.implicitWidth > 0).every(text => text.implicitWidth <= cell.width)
        root._check(cells.length >= 3 && cells.every(wide) && new Set(cells.map(cell => cell.width + ":" + cell.height)).size === 1,
            "the readings' names stand whole in cells of one size")
        // the fault of a monitor beside the only backlight is behind the arrow, so there is one
        const was = { on: ShellSettings.ddcBrightnessEnabled, error: DisplayBrightness._writeError }
        ShellSettings.ddcBrightnessEnabled = true
        DisplayBrightness._writeError = "Could not set the display"
        const offered = light.wanted && light.opens
        ShellSettings.ddcBrightnessEnabled = false
        DisplayBrightness._writeError = ""
        root._check(offered, "brightness opens for a display whose control failed, which is where the reason stands")
        ShellSettings.ddcBrightnessEnabled = was.on
        DisplayBrightness._writeError = was.error
        home.destroy()
        Audio._profilePresentation = soundWas
    }

    // a click anywhere on a tile switches it and its arrow opens its list, for a pointer and for the keyboard
    function _checkTileClicks(host, home): void {
        const tile = home._openerOf("awake")
        const arrow = root._homeParts(tile, item => item.Accessible.name === "Show Keep Awake options")[0]
        const button = arrow.mapToItem(tile, 0, 0, arrow.width, arrow.height), margin = Metrics.wellPad
        root._check(button.right === tile.width && button.width === Metrics.snap4(20 * Metrics.typeGain) + 2 * margin,
            "a tile's arrow keeps the icon's distance from the edge, and takes clicks up to it")
        const fill = arrow.parent.children.find(item => item.radius !== undefined)
        const lit = x => { host.input.mouseMove(tile, x, tile.height / 2); host.input.wait(Motion.fast + 80); return fill.color.a > 0.05 }
        const edges = [lit(button.x + 3), lit(tile.width - 3), lit(button.x - 6)]
        root._check(edges.join() === "true,true,false", "a tile's arrow lights up over all of the end that opens the list, and only there: " + edges)
        const was = Idle.keepAwake
        let opened = 0, switched = 0
        const onOpened = () => opened++, onSwitched = () => switched++
        tile.expandToggled.connect(onOpened)
        tile.activated.connect(onSwitched)
        const place = arrow.mapToItem(tile, arrow.width / 2, arrow.height / 2)
        host.input.mouseClick(tile, 60, 12)
        const byTile = switched === 1 && opened === 0 && Idle.keepAwake !== was && home._picker === ""
        host.input.mouseClick(tile, place.x, place.y)
        host.input.wait(Motion.slow + 60)
        const byArrow = switched === 1 && opened === 1 && home._picker === "awake" && home._sprout === tile
        home._closePicker()
        host.input.wait(Motion.slow + 60)
        host.input.mouseClick(tile, 60, 12, Qt.RightButton)
        host.input.wait(Motion.slow + 60)
        root._check(switched === 1 && opened === 2 && home._picker === "awake", "a right click anywhere on a Home tile opens its list and switches nothing")
        home._closePicker()
        host.input.wait(Motion.slow + 60)
        tile.forceActiveFocus(Qt.TabFocusReason)
        host.input.keyClick(Qt.Key_Space)
        const byKey = switched === 2 && opened === 2 && Idle.keepAwake === was
        root._check(byTile && byArrow && byKey && tile.Accessible.role === Accessible.CheckBox && arrow.Accessible.focusable,
            "a click on a Home tile switches it and leaves its list alone, which has an arrow and a stop of its own")
        root._check(Math.abs(place.y - tile.height / 2) < 1 && Math.abs(arrow.mapToItem(tile, arrow.width, 0).x - tile.width) < 1,
            "a tile's arrow stands on its middle line and reaches its edge")
        tile.expandToggled.disconnect(onOpened)
        tile.activated.disconnect(onSwitched)
        host.input.wait(20)
    }

    // a bar on its end: up is more, its foot is a button or two, and the number is never cut by the level
    function _checkUprightBar(host, home, bar): void {
        let set = NaN, muted = 0, opened = 0
        const onChanged = value => set = value, onMuted = () => muted++, onOpened = () => opened++
        bar.changed.connect(onChanged)
        bar.glyphClicked.connect(onMuted)
        bar.opened.connect(onOpened)
        const side = bar.parent
        host.input.mouseClick(side, side.width / 2, side.height * 0.25)
        const clicked = Math.abs(set - 0.75) <= 0.03
        host.input.mouseClick(side, side.width / 2, side.height - 24)
        const byGlyph = muted === 1 && opened === 0
        host.input.mouseClick(side, side.width * 3 / 4, side.height - 24)
        const byArrow = muted === 1 && opened === 1 && home._picker === "volume" && home._sprout === null
        home._closePicker()
        host.input.wait(Motion.slow + 60)
        root._check(clicked && byGlyph && byArrow, "a tall bar takes a level where it is clicked; at the middle of its foot the glyph mutes, and the arrow beside it opens its list")
        set = NaN
        host.input.mouseClick(side, side.width / 2, side.height * 0.25, Qt.RightButton)
        const byRight = opened === 2 && muted === 1 && isNaN(set) && home._picker === "volume"
        home._closePicker()
        host.input.wait(Motion.slow + 60)
        root._check(byRight, "a right click on a tall bar opens its list and sets no level")
        bar.forceActiveFocus(Qt.TabFocusReason)
        const from = bar.shownValue
        set = NaN
        host.input.keyClick(Qt.Key_Up)
        const up = set > from
        set = NaN
        host.input.keyClick(Qt.Key_Left)
        root._check(up && isNaN(set) && !bar.activeFocus, "Up raises a tall bar and Left goes on to what stands beside it")
        const cell = root._findTrayNode(home, item => item.label === "CPU" && item.openable)
        root._check(home._tiles.includes(FocusWalk.next(cell, Qt.Key_Up, cell.mapToItem(null, 24, 0).x)), "Up from a reading goes to the tile over it")
        const width = home.width
        home.width = 376
        host.input.wait(20)
        const under = home._tiles.find(tile => tile.activeFocusOnTab)
        under.forceActiveFocus(Qt.TabFocusReason)
        FocusWalk.step(under, Qt.Key_Up)
        const over = host.activeFocusItem.Accessible.name
        FocusWalk.step(host.activeFocusItem, Qt.Key_Down)
        root._check(!home.wide && over === "Mute volume" && under.activeFocus && isNaN(set),
            "on a narrow page Up from the first tile goes to the foot of the bar over it, where the next press moves no level, and Down comes back")
        home.width = width
        host.input.wait(20)
        root._check(home._tiles.every(tile => {
            const arrow = root._homeParts(tile, item => item.Accessible.name === "Show " + tile.title + " options")[0]
            const x = tile.mapToItem(null, 24, 0).x
            return !arrow || [Qt.Key_Up, Qt.Key_Down].every(key => FocusWalk.next(arrow, key, x) === FocusWalk.next(tile, key, x))
        }), "Up and Down lead the same way from a tile and from its arrow")
        bar.changed.disconnect(onChanged)
        bar.glyphClicked.disconnect(onMuted)
        bar.opened.disconnect(onOpened)
        const probe = Qt.createComponent("modules/menu/controls/LevelBar.qml").createObject(side, { upright: true, animate: false, valueText: "40%" })
        const cut = [0, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.5, 1].filter(level => {
            probe.value = level
            const number = root._homeParts(probe, item => item.text === "40%")[0]
            const start = number.x + (number.width - number.height) / 2
            return probe.at > start && probe.at < start + number.height
        })
        root._check(cut.length === 0, "the level's edge never runs through a tall bar's number: " + cut)
        probe.destroy()
    }

    function _homeParts(item, wanted): var {
        return (wanted(item) ? [item] : []).concat(...Array.from(item.children || []).map(child => root._homeParts(child, wanted)))
    }

    function _checkHomeHead(host): void {
        const daysWas = CalendarEvents.byDay
        const dayTools = SystemTools._tools
        const daySample = DateTime.minuteSample
        SystemTools._tools = Object.assign({}, dayTools, { khal: true })
        DateTime.minuteSample = new Date(2026, 4, 12, 10, 30)
        const fair = { time: "All day", title: "Fair", allDay: true, end: -1 }
        CalendarEvents.byDay = { "2026-05-12": [fair, { time: "09:00-10:00", title: "Over", end: 600 },
            { time: "10:00-11:00", title: "Running", end: 660 }, { time: "12:00", title: "Lunch", end: 720 }] }
        const head = Qt.createComponent("modules/menu/HomeHeader.qml").createObject(host.contentItem, { width: 692 })
        const running = head.detailText
        CalendarEvents.byDay = { "2026-05-12": [fair] }
        const allDay = head.detailText
        CalendarEvents.byDay = {}
        root._check(running === "10:00-11:00 · Running" && allDay === "All day · Fair" && head.detailText.indexOf("Fair") < 0,
            "Home's head names the day's next event with its hour first, an all-day one only when no other is left")
        // the sky gives way before the day does
        head.skyText = "12°"
        head.skyDetail = "Partly cloudy"
        const words = root._findTrayNode(head, item => item.text === head.dateText).parent
        const sky = root._findTrayNode(head, item => item.text === "12°").parent
        const calendarWas = CalendarState.open
        CalendarState.open = false
        // inside the window, which is narrower than the page
        head.width = 440
        host.input.wait(30)
        host.input.mouseClick(sky)
        const asleep = CalendarState.open
        head.live = true
        host.input.mouseClick(sky)
        root._check(!asleep && CalendarState.open, "a click on the weather in Home's head opens the calendar, which has the forecast")
        head.live = false
        CalendarState.open = calendarWas
        head.width = 692
        let clear = sky.visible && words.mapToItem(head, words.width, 0).x < sky.x
        head.width = 240
        clear = clear && !sky.visible && words.mapToItem(head, words.width, 0).x <= head.width
        root._check(clear, "Home's head keeps its words apart, and drops the weather where the day needs the room")
        head.destroy()
        CalendarEvents.byDay = daysWas
        DateTime.minuteSample = daySample
        SystemTools._tools = dayTools
    }

    // the player's card is lit by the cover: whatever the cover, its words read, and at either width it holds them all
    function _checkHomePlayer(host): void {
        const player = Qt.createComponent("modules/menu/HomePlayer.qml").createObject(host.contentItem, { width: 692, live: true })
        root._check(["white", "black", "red", "yellow"].every(cover => {
            const card = Theme.mix(Theme.menuCardSolid, Qt.color(cover), player.glowStrength)
            return Theme.contrastRatio(player.captionInk, card) >= 4.5 && Theme.contrastRatio(Theme.text, card) >= 4.5
        }), "a caption reads over the light of a white, a black, a red and a yellow cover")
        const play = root._findTrayNode(player, item => item.Accessible.name === "Play")
        const bars = root._findTrayNode(player, item => item.playing !== undefined && item.side !== undefined)
        const wideHeight = player.implicitHeight
        const inside = () => { const at = play.mapToItem(player, 0, 0); return at.x >= 0 && at.y >= 0
            && at.x + play.width <= player.width && at.y + play.height <= player.implicitHeight }
        const fitsLong = inside()
        player.width = 376
        host.input.wait(30)
        root._check(play && fitsLong && inside() && player.implicitHeight >= wideHeight,
            "the player's buttons stand at the end of a wide card and under the title in a narrow one")
        const words = root._findTrayNode(player, item => (item.Accessible.name || "").startsWith("Now Playing"))
        const roomAt = width => { player.width = width; return words.width }
        const wideRoom = roomAt(692)
        root._check(roomAt(376) < wideRoom && roomAt(692) === wideRoom && wideRoom > 400,
            "a player squeezed for a moment gets its title and seek line back at their full length")
        const motionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        bars.playing = true
        const parted = bars._bars === 1
        bars.playing = false
        root._check(parted && bars._bars === 0, "play turns into pause at once with reduced motion")
        ShellSettings.reduceMotion = motionWas
        player.destroy()
    }

    function _checkPanelFocus(): void {
        const was = { motion: ShellSettings.reduceMotion, position: ShellSettings.barPosition }
        ShellSettings.reduceMotion = true
        const host = panelKeyboardWindowFactory.createObject(root)
        host.requestActivate()
        host.input.wait(30)
        const homeComponent = Qt.createComponent("modules/menu/HomePage.qml")
        for (const mode of [
            { position: "top", motion: true }, { position: "bottom", motion: true },
            { position: "top", motion: false }, { position: "bottom", motion: false }
        ]) {
            const position = mode.position
            ShellSettings.reduceMotion = mode.motion
            ShellSettings.barPosition = position
            const home = homeComponent.createObject(host.contentItem, { width: 440, active: true })
            home._togglePicker("dnd")
            host.input.wait(20)
            const option = root._findTrayNode(home, item => item.label === "For 1 hour")
            if (option) option.forceActiveFocus(Qt.TabFocusReason)
            home.dismissInline()
            host.input.wait(mode.motion ? 10 : Motion.medium + 60)
            root._check(option !== null && host.activeFocusItem
                    && host.activeFocusItem.Accessible.name === "Show Do Not Disturb options"
                    && host.activeFocusItem.Accessible.role === Accessible.Button,
                "closing Home's " + position + " inline picker returns focus to its opener with reduced motion " + mode.motion)
            home._togglePicker("dnd")
            host.outside.forceActiveFocus(Qt.TabFocusReason)
            home.dismissInline()
            root._check(host.outside.activeFocus,
                "closing Home's " + position + " picker preserves focus outside the picker")
            home.destroy()
            host.input.wait(10)
        }
        ShellSettings.barPosition = "top"
        root._checkWideHome(host, homeComponent)
        root._checkHomeHead(host)
        root._checkHomePlayer(host)
        homeComponent.destroy()
        ShellSettings.reduceMotion = true
        const networks = Array.from({ length: 14 }, (_, i) => ({ ssid: "__panel_network_" + i,
            label: "Panel network " + i, glyph: "", secured: true, psk: true,
            passwordless: false, profileOnly: false, active: false, known: false }))
        const component = Qt.createComponent("modules/menu/controls/WifiList.qml")
        const wifi = component.createObject(host.contentItem, { width: 440, open: true })
        // an open list starts the machine's real scanner (the system bus is not the probe's), and nearby networks replaced
        // these mid-check; stopping that deferred start leaves the published list to the probe, and the fixture hold
        // keeps any other access point change (a signal update) from publishing over it
        root._check(wifi._scanStart.running && Network._scanRequests._owners.indexOf(wifi) < 0,
            "an open Wi-Fi list shows the last scan's rows at once and asks for a new scan only once it is on screen")
        wifi._scanStart.stop()
        Network._wifiFixture = true
        Network._publishedWifiNetworks = networks
        const list = root._findTrayNode(wifi, item => item.currentIndex !== undefined && typeof item.forceLayout === "function")
        list.currentIndex = 7
        list.positionViewAtIndex(7, ListView.Contain)
        list.forceLayout()
        host.input.wait(10)
        const initial = root._findTrayNode(list.currentItem, item => item.Accessible.name === networks[7].label)
        if (initial) initial.forceActiveFocus(Qt.TabFocusReason)
        Network._publishedWifiNetworks = networks.slice().reverse()
        host.input.wait(30)
        root._check(initial !== null && host.activeFocusItem
                && host.activeFocusItem.Accessible.name === networks[7].label,
            "a Wi-Fi rescan preserves the focused network when signal ordering changes")
        list.contentY = 60
        Network._publishedWifiNetworks = networks.slice(3).concat(networks.slice(0, 3)).map(item => Object.assign({}, item))
        host.input.wait(30)
        root._check(list.contentY === 60 && wifi._networks.map(item => item.ssid).join() === networks.map(item => item.ssid).join(),
            "a rescan leaves the Wi-Fi list scrolled where it was, with no row moving under the keyboard or the pointer")
        // the list holds its order under the keyboard, so the row below moves up into the gap
        const nearest = networks[8]
        const remaining = Network._publishedWifiNetworks.filter(item => item.ssid !== networks[7].ssid)
        Network._publishedWifiNetworks = remaining
        host.input.wait(30)
        root._check(host.activeFocusItem && host.activeFocusItem.Accessible.name === nearest.label,
            "a disappearing Wi-Fi network leaves keyboard focus on the nearest remaining row")
        const passwordRow = root._findTrayNode(wifi, item => item.Accessible.name === nearest.label)
        if (passwordRow) passwordRow.Accessible.pressAction()
        host.input.wait(20)
        const password = root._findTrayNode(wifi, item => item.Accessible.name === "Wi-Fi password" && item.activeFocus)
        if (password) password.insert(0, "draft password")
        Network._publishedWifiNetworks = [nearest].concat(remaining.filter(item => item.ssid !== nearest.ssid))
        host.input.wait(20)
        root._check(password && password.activeFocus && password.text === "draft password",
            "a Wi-Fi rescan while entering a password preserves the field, draft and focus")
        host.input.keyClick(Qt.Key_Escape)
        host.input.wait(30)
        root._check(password !== null && wifi._selected === "" && wifi._passwordDraft === ""
                && host.activeFocusItem && host.activeFocusItem.Accessible.name === nearest.label,
            "Escape cancels a Wi-Fi password draft and returns focus to its network")
        root._check(host.escapes === 0, "Wi-Fi password cancellation takes Escape before the panel's application shortcut")
        host.input.keyClick(Qt.Key_Escape)
        root._check(host.escapes === 1, "the next Escape is available to close the Wi-Fi picker")
        Network._publishedWifiNetworks = networks.slice().reverse()
        Network._publishedWifiNetworks = networks.slice()
        host.input.wait(30)
        root._check(host.activeFocusItem && host.activeFocusItem.Accessible.name === nearest.label,
            "back-to-back Wi-Fi scans retain the same pending focus target")
        // a network that sends no name: offered only while one is near, typed, and then a row like the others
        const nearbyWas = Network.hiddenNearby
        const hiddenRow = root._findTrayNode(wifi, item => item.Accessible.name === "Hidden network")
        Network.hiddenNearby = false
        const unoffered = hiddenRow !== null && !hiddenRow.visible
        Network.hiddenNearby = true
        hiddenRow.Accessible.pressAction()
        host.input.wait(20)
        const nameBox = host.activeFocusItem
        const asked = nameBox && nameBox.Accessible.name === "Hidden network's name"
        host.input.keyClick(Qt.Key_Escape)
        host.input.wait(20)
        root._check(unoffered && hiddenRow.visible && asked && host.escapes === 1 && hiddenRow.activeFocus,
            "a hidden Wi-Fi network is offered while one is in range, asks for its name, and Escape puts the box away")
        hiddenRow.Accessible.pressAction()
        host.input.wait(20)
        nameBox.insert(0, " Probe Hides ")
        host.input.keyClick(Qt.Key_Return)
        const typed = Network._wifiList(false).find(item => item.ssid === "Probe Hides")
        root._check(Network.hiddenName === "Probe Hides" && typed && typed.hidden && typed.psk && !typed.known && nameBox.text === ""
                && Network.wifiConnecting === "" && !Network._wifiList(true).some(item => item.hidden),
            "the name typed for a hidden network stands in the list as a row that asks for its password")
        root._check(Network.hiddenProfileCommand("-a b", true).slice(3).join("|")
                === "type|wifi|con-name|-a b|ssid|-a b|802-11-wireless.hidden|yes|connection.autoconnect|no|802-11-wireless-security.key-mgmt|wpa-psk"
                && Network.hiddenProfileCommand("x", false).indexOf("802-11-wireless-security.key-mgmt") < 0
                && Network.namesHidden("Lab\n\nCafe\n") && !Network.namesHidden("Lab\nCafe\n") && !Network.namesHidden(""),
            "a hidden network's profile says it hides and never carries the key")
        Network.hiddenName = ""
        Network.hiddenNearby = nearbyWas
        Network._publishedWifiNetworks = networks.map(item => Object.assign({}, item))
        host.outside.forceActiveFocus(Qt.TabFocusReason)
        host.input.wait(30)
        root._check(host.outside.activeFocus, "a delayed Wi-Fi refresh cannot steal focus after Tab leaves the list")
        wifi.open = false
        // what releasing the scan publishes as the picker closes
        Network._publishedWifiNetworks = []
        root._check(list.count === networks.length && wifi._networks.length === networks.length,
            "a closing Wi-Fi picker keeps its rows through the fold when releasing the scan empties the networks")
        wifi.open = true
        root._check(list.count === Network.wifiNetworks.length,
            "a Wi-Fi picker reopened during its fold shows the networks as they are now, not the rows it kept")
        Network.requestWifiScan(wifi, false)
        wifi.open = false
        wifi.destroy()
        component.destroy()

        const vpnWas = { profiles: Vpn.profiles, peek: Vpn._peek }
        const viewportComponent = Qt.createComponent("modules/common/ShellFlickable.qml")
        const viewport = viewportComponent.createObject(host.contentItem, {
            width: 440, height: Metrics.rowHeightFor(32)
        })
        const vpnComponent = Qt.createComponent("modules/menu/VpnList.qml")
        const vpn = vpnComponent.createObject(viewport.contentItem, { width: 440, open: true })
        viewport.contentHeight = Qt.binding(() => vpn.height)
        // the focus test owns the profile replies instead of reading the host's saved profiles
        Vpn.requestList(vpn, false)
        Vpn._peek = false
        Vpn._actionError = "VPN request failed."
        Vpn._failedRequest = { uuid: "probe", active: true }
        Vpn.requestList(vpn, false)
        root._check(Vpn._actionError === "" && Vpn._failedRequest === null,
            "a failed VPN request's error goes with the list that showed it")
        const work = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa:wireguard:Work:"
        const travel = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb:vpn:Travel:"
        Vpn._publishProfiles(Vpn.parseProfiles(travel + "no\n" + work + "no"))
        host.input.wait(20)
        const workRow = root._findTrayNode(vpn, item => item.label === "Work")
        const travelRow = root._findTrayNode(vpn, item => item.label === "Travel")
        workRow?.forceActiveFocus(Qt.TabFocusReason)
        // bounded waits, not one frame: under check.sh's parallel load a layout pass can take longer than 20 ms
        for (let tries = 0; tries < 50 && !(viewport.contentY > 0); tries++) host.input.wait(20)
        const beforeActivation = workRow !== null && travelRow !== null && workRow.activeFocus
            && workRow.y > travelRow.y
        const scrolledBeforeActivation = viewport.contentY > 0
        Vpn._publishProfiles(Vpn.parseProfiles(travel + "no\n" + work + "yes"))
        for (let tries = 0; tries < 50 && !(workRow && travelRow && workRow.y < travelRow.y && viewport.contentY === 0); tries++)
            host.input.wait(20)
        root._check(beforeActivation && host.activeFocusItem === workRow && workRow.selected
                && workRow.y < travelRow.y, "a VPN that connects moves up and keeps keyboard focus on its row")
        root._check(scrolledBeforeActivation && viewport.contentY === 0,
            "a VPN that moves above the viewport scrolls back into view while focused")
        host.outside.forceActiveFocus(Qt.TabFocusReason)
        Vpn._publishProfiles(Vpn.parseProfiles(work + "no"))
        host.input.wait(20)
        root._check(host.outside.activeFocus && root._findTrayNode(vpn, item => item.label === "Work") === workRow
                && !workRow.selected && !root._findTrayNode(vpn, item => item.label === "Travel"),
            "a VPN refresh removes deleted profiles and updates the remaining row without taking outside focus")
        viewport.destroy()
        viewportComponent.destroy()
        vpnComponent.destroy()
        Vpn.profiles = vpnWas.profiles
        Vpn._peek = vpnWas.peek

        const editorComponent = Qt.createComponent("modules/menu/settings/CommandEditor.qml")
        const editor = editorComponent.createObject(host.contentItem, { width: 440, settingKey: "lockCommandCustom" })
        const command = root._findTrayNode(editor, item => item.maximumLength === 4096)
        editor.draft = editor.savedValue + " --unsaved"
        if (command) command.forceActiveFocus(Qt.TabFocusReason)
        const escapes = host.escapes
        host.input.keyClick(Qt.Key_Escape)
        root._check(command !== null && !editor.dirty && !command.activeFocus && host.escapes === escapes,
            "Escape reverts a command draft before the panel's application shortcut can close Settings")
        host.input.keyClick(Qt.Key_Escape)
        root._check(host.escapes === escapes + 1, "the next Escape can close Settings after discarding a command draft")
        const lockWas = ShellSettings.lockCommandCustom
        editor.draft = "swaylock -f -c 000000"
        if (command) command.forceActiveFocus(Qt.TabFocusReason)
        host.input.keyClick(Qt.Key_Return)
        root._check(command !== null && ShellSettings.lockCommandCustom === "swaylock -f -c 000000" && !editor.dirty
                && command.activeFocus, "Enter saves a command and leaves the keyboard in its field")
        ShellSettings.lockCommandCustom = lockWas
        editor.destroy()
        editorComponent.destroy()
        Network._wifiFixture = false
        ShellSettings.barPosition = was.position
        ShellSettings.reduceMotion = was.motion
        host.close()
        host.destroy()
    }

    function _checkHomeWidgetPickers(home): void {
        const toolsWas = SystemTools._tools
        const brightnessWas = { device: Brightness._device, max: Brightness.maxBrightness,
            level: Brightness.currentBrightness, pending: Brightness.pendingPercent,
            ready: Brightness.ready, devices: Brightness.devices }
        let requested = null
        home.controlRequested.connect(control => requested = control)
        SystemTools._tools = Object.assign({}, toolsWas, {
            busctl: false, powerprofilesctl: true, brightnessctl: true
        })
        Brightness._device = "__silere_widget_probe__"
        Brightness.maxBrightness = 100
        Brightness.currentBrightness = 50
        Brightness.ready = true
        Brightness.devices = [{ name: "__silere_widget_probe__" }]
        const presentationWas = Audio._profilePresentation
        Audio._profilePresentation = { ready: true, micReady: true, volume: 0.5, effectiveVolume: 0.5, muted: false,
            name: "Probe output", micVolume: 0.5, micEffectiveVolume: 0.5, micMuted: false, sourceName: "Probe input" }
        const bars = ["volume", "brightness"].map(home._openerOf)
        const [left, right] = bars.map(bar => bar.mapToItem(home, 0, 0, bar.width, bar.height))
        root._check(bars.every(bar => bar.upright && bar.visible && bar.Accessible.role === Accessible.Slider) && bars[0].opens
                && left.top === right.top && left.bottom === right.bottom && left.left === 0 && right.right === home.width && left.right < right.left,
            "the volume and brightness bars stand side by side, as tall as each other and as wide as the page")
        Audio._profilePresentation = presentationWas

        home._closePicker()
        requested = null
        home._togglePicker("power")
        root._check(home._picker === "power" && requested && requested.heading === "Power Mode",
            "a list opened by hand asks to be brought into view")
        requested = null
        home._togglePicker("power")
        root._check(home._picker === "" && requested === null, "closing a list scrolls nothing")
        const asks = which => { MenuState.homeList = which; home._openAsked(); return home._picker }
        const askedFor = asks("dnd"), pending = MenuState.homeList
        const again = asks("dnd")
        home._closePicker()
        const menuWas = [MenuState.open, MenuState.activeTab]
        MenuState.showTab(MenuState.homeTab)
        MenuState.homeList = "dnd"
        root._check(again === "dnd" && home._picker === "dnd", "a card's list opens on a Home that is already up, and stays when it is out")
        home._closePicker()
        MenuState.selectTab(menuWas[1])
        MenuState.open = menuWas[0]
        root._check(askedFor === "dnd" && pending === "" && asks("") === "" && asks("nothing") === "",
            "a list asked for from Settings opens on Home once, and one that is not there leaves Home as it is")
        home._togglePicker("battery")
        root._check(home._picker === "battery" && requested && requested.heading === "Battery",
            "battery details take the page's place under their own name")
        const vitals = root._findTrayNode(home, item => item.batteryOpenable !== undefined && item.batteryShown !== undefined)
        const limitsWas = BatteryLimit.devices
        BatteryLimit.devices = [{ path: "/org/freedesktop/UPower/devices/battery_PROBE", nativePath: "PROBE",
            on: false, stopsAt: 80 }]
        if (vitals) vitals.batteryShown = true
        const detailsOpen = vitals !== null && vitals.batteryOpenable && home._picker === "battery"
        const batteryTile = root._findTrayNode(vitals, item => item.label === "Battery" && item.openable)
        if (vitals) vitals.active = false
        if (batteryTile) batteryTile.Accessible.pressAction()
        root._check(batteryTile && !batteryTile.Accessible.focusable && home._picker === "battery",
            "an inactive Home battery control rejects its retained accessibility action")
        if (vitals) vitals.active = Qt.binding(() => home.active)
        if (vitals) vitals.batteryShown = false
        root._check(detailsOpen && !vitals.batteryOpenable && home._picker === "",
            "battery details close with a battery UPower lost, so the next Escape is not spent on them")
        if (vitals) vitals.batteryShown = Qt.binding(() => Battery.available)
        BatteryLimit.devices = limitsWas
        home._closePicker()

        Brightness._device = brightnessWas.device
        Brightness.maxBrightness = brightnessWas.max
        Brightness.currentBrightness = brightnessWas.level
        Brightness.pendingPercent = brightnessWas.pending
        Brightness.ready = brightnessWas.ready
        Brightness.devices = brightnessWas.devices
        SystemTools._tools = toolsWas
    }

    function _checkPowerRail(): void {
        const component = Qt.createComponent("modules/menu/PowerRailRow.qml")
        const host = barLeftFactory.createObject(null)
        const arm = armConfirmFactory.createObject(root)
        const row = component.status === Component.Ready
            ? component.createObject(host, { width: 196, confirm: arm, label: "Reboot" }) : null
        root._check(row !== null, "the power rail builds for confirmation lifecycle checks")
        const motionWas = ShellSettings.reduceMotion
        if (row) {
            let actions = 0
            row.triggered.connect(() => actions++)
            const other = component.createObject(host, { width: 196, confirm: arm, label: "Power off" })
            ShellSettings.reduceMotion = false
            row.activate()
            root._check(row.armed && !other.armed && actions === 0,
                "a power action arms without running its command")
            root._check(row.Accessible.name === "Press again to reboot",
                "an armed power action still names its action to a screen reader")
            row.activate()
            root._check(row.armed && actions === 0,
                "a double-click cannot confirm a power action")
            other.activate()
            root._check(!row.armed && other.armed, "arming one power action disarms the one before it")
            row.activate()
            arm.armedAtMs = Date.now() - Metrics.confirmGuardMs - 1
            row.activate()
            root._check(!row.armed && actions === 1, "a power row runs on a deliberate second press")
            actions = 0
            row.activate()
            row.visible = false
            row.Accessible.pressAction()
            root._check(!row.armed && actions === 0,
                "hiding a power row disarms it and blocks accessible activation")
            row.visible = true
            row.activate()
            host.visible = false
            row.activate()
            root._check(!row.armed && actions === 0,
                "a hidden parent disarms its power confirmations too")
            row.destroy()
            other.destroy()
        }
        arm.destroy()
        ShellSettings.reduceMotion = motionWas
        host.destroy()
        component.destroy()
    }

    // an asynchronous Loader parents the page before its build finishes: a page drawn opaque then showed its half-built rows
    // a card widened while open was placed against the old width: its bounds were a binding on targetWidth that had
    // not caught up when onTargetWidthChanged placed it, so a tray menu near the screen's end sat on the edge
    function _checkCardWidenKeepsMargin(): void {
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        const card = popupCardFactory.createObject(root, { win: host, open: true, anchorX: 1500, width: 232 })
        const inside = () => card.x + card.width <= host.width - card._minX && card.x >= card._minX
        const narrow = inside()
        card.width = 292
        const wide = inside()
        card.width = 200
        const narrowed = inside() && card.x === Metrics.snap4(card._targetX())
        root._check(narrow && wide && narrowed,
            "a popup card widened while open keeps its margin to the screen's edge (x " + card.x + ", width " + card.width + ")")
        const motionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        card._transitionReady = true
        card._placementSettled = true
        host.width = 800
        root._check(inside() && card.placementSpan.y + card.width <= host.width - card._minX,
            "a shrinking output keeps the open popup and its input region on screen immediately")
        ShellSettings.reduceMotion = motionWas
        card.destroy(); host.destroy()
    }

    // a card stands centred on its widget. At either end of the bar it lies flush instead: by the screen's margin when the
    // bar is docked, by the bar's own end when it floats
    function _checkCardCentresOnWidget(): void {
        const was = [ShellSettings.barPosition, ShellSettings.barFloating, ShellSettings.barWidth]
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        ShellSettings.barWidth = 0.7
        for (const position of ["top", "bottom"]) for (const floating of [false, true]) {
            ShellSettings.barPosition = position
            ShellSettings.barFloating = floating
            const at = x => {
                const card = popupCardFactory.createObject(root, { win: host, open: true, anchorX: x, anchorWidth: 40, width: 320 })
                const span = [card.x, card.x + card.width, card._minX, card._barSide]
                card.destroy()
                return span
            }
            const middle = at(700), left = at(floating ? 250 : 30), right = at(floating ? 1286 : 1506)
            const edge = floating ? middle[3] : middle[2]
            root._check((!floating || edge > 100) && Math.abs((middle[0] + middle[1]) / 2 - 700) <= 2
                    && left[0] === edge && right[1] === host.width - edge,
                "a card centres on its widget and lies flush at the ends of a " + (floating ? "floating" : "docked") + " " + position
                    + " bar (" + middle + " | " + left + " | " + right + ")")
        }
        ShellSettings.barPosition = was[0]
        ShellSettings.barFloating = was[1]
        ShellSettings.barWidth = was[2]
        host.destroy()
    }

    // beside a right side bar the card's right edge is the fixed one, and its window is sized from placementSpan: taken for
    // the page it opened on, a wider one lost its left end, with the rail in it
    function _checkSideCardWindow(): void {
        const was = [ShellSettings.barPosition, ShellSettings.barFloating]
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        ShellSettings.barPosition = "right"
        ShellSettings.barFloating = false
        const card = popupCardFactory.createObject(root, { win: host, open: true, anchorX: 700, width: 500, targetWidth: 800,
            placeWidth: 500, keepsLeft: true, animatePlacement: false })
        card._placementSettled = true
        const right = card.x + card.width
        card.placeWidth = 800
        card.width = 800
        root._check(card.x + 800 === right && card.placementSpan.x <= card.x,
            "a wider page beside a right side bar stays inside the window the card opened with (" + card.x + ", " + card.placementSpan + ")")
        card.destroy(); host.destroy()
        ShellSettings.barPosition = was[0]
        ShellSettings.barFloating = was[1]
    }

    // the menu's pages differ in width: it opens at the open page's own, then keeps its left edge, where the rail is, and
    // moves left only where the screen ends, inside a window that never resizes
    function _checkPagedCardKeepsLeft(): void {
        const was = [ShellSettings.barPosition, ShellSettings.barFloating, ShellSettings.barWidth, ShellSettings.reduceMotion]
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        ShellSettings.reduceMotion = false
        ShellSettings.barWidth = 0.9
        const openAt = x => {
            const card = popupCardFactory.createObject(root, { win: host, open: true, anchorX: x, anchorWidth: 40, width: 500,
                targetWidth: 800, placeWidth: 500, keepsLeft: true, animatePlacement: false })
            card._transitionReady = true
            card._placementSettled = true
            return card
        }
        // the width arrives a frame at a time after the page has changed
        const turn = (card, page) => {
            const from = card.width, seen = [card.x]
            card.placeWidth = page
            seen.push(card.x)
            for (const t of [0.4, 0.9, 1]) {
                card.width = from + (page - from) * t
                seen.push(card.x)
            }
            return seen
        }
        for (const position of ["top", "bottom"]) for (const floating of [false, true]) {
            ShellSettings.barPosition = position
            ShellSettings.barFloating = floating
            const name = (floating ? "floating " : "docked ") + position + " bar"
            const card = openAt(host.width), end = host.width - Math.max(card._minX, card._barSide)
            const span = JSON.stringify(card.placementSpan), flush = card.x + card.width === end
            const wide = turn(card, 800)
            root._check(flush && wide[1] === wide[0] && Math.abs(wide[2] + 620 - end) < 1 && card.x + 800 === end,
                "a wider page keeps the card's right edge at the end of a " + name + " while it grows (" + wide + ")")
            const back = turn(card, 500)
            root._check(back.every(x => x === end - 800) && JSON.stringify(card.placementSpan) === span
                    && card.placementSpan.x <= end - 800 && card.placementSpan.y === end - 500,
                "going back leaves the rail where it is, and the card's window never resized on a " + name + " (" + back + ", " + span + ")")
            card.open = false
            card.open = true
            root._check(card.x + card.width === end, "the next open is placed for its own page again on a " + name)
            card.destroy()
            const middle = openAt(700), x = middle.x
            root._check(turn(middle, 800).every(v => v === x) && turn(middle, 500).every(v => v === x),
                "with room to the right a page change moves nothing under a " + name)
            middle.destroy()
        }
        ShellSettings.barPosition = was[0]
        ShellSettings.barFloating = was[1]
        ShellSettings.barWidth = was[2]
        ShellSettings.reduceMotion = was[3]
        host.destroy()
    }

    // the Wi-Fi list lands some 150 ms into its dropdown's opening, and the card took its new height in one frame
    function _checkCardGrowsWhileOpening(): void {
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        const motionWas = ShellSettings.reduceMotion, unseenWas = Motion.unseen
        ShellSettings.reduceMotion = false
        Motion.unseen = false
        const card = naturalCardFactory.createObject(root, { win: host, open: false, anchorX: 900, width: 232, naturalHeight: 160 })
        card._transitionReady = true
        card.open = true
        card.naturalHeight = 120
        const before = card.height
        card.opacity = 0.5
        card.naturalHeight = 240
        const during = card.height
        card.open = false
        card.open = true
        card.naturalHeight = 80
        root._check(before === 120 && during === 120 && card.height === 80,
            "a card takes its height at once before it is drawn or as it is reopened, and glides once it shows (" + [before, during, card.height] + ")")
        ShellSettings.reduceMotion = motionWas
        Motion.unseen = unseenWas
        card.destroy(); host.destroy()
    }

    // closing drops the widget's live x for the click's, and a card that had followed the widget jumped mid-fade
    function _checkCardHoldsWhileClosing(): void {
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        const motionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        const card = popupCardFactory.createObject(root, { win: host, open: true, anchorX: 900, width: 232 })
        card._transitionReady = true
        card.opacity = 1
        card.open = false
        const fading = card._closing, x = card.x
        card.anchorX = 300
        const held = card.x === x
        card._snapClosed(false)
        card.anchorX = 600
        root._check(fading && held && card.x === Metrics.snap4(card._targetX()),
            "a closing popup card holds its place when its anchor falls back, and follows the anchor once closed")
        const positionWas = ShellSettings.barPosition
        ShellSettings.barPosition = "left"
        ShellSettings.reduceMotion = true
        card.open = true
        card.anchorX = 400
        card.anchorWidth = 48
        const y = card.y
        card._placementSettled = true
        card.anchorX = 200
        card.anchorWidth = 64
        const stayed = card.y === y && y === 376
        card.height = 720
        const fits = card.y < y && card.y + card.height <= host.height
        card.open = false
        card.height = 44
        card.open = true
        root._check(stayed && fits && card.y === 168,
            "a settled side popup holds through bar edits, still fits the screen and reopens at the moved widget")
        ShellSettings.barPosition = positionWas
        ShellSettings.reduceMotion = motionWas
        card.destroy(); host.destroy()
    }

    // a second widget clicked while the first one's card is up: the card was drawn at the new place in one frame
    function _checkCardMovesBetweenWidgets(): void {
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        const motionWas = ShellSettings.reduceMotion, unseenWas = Motion.unseen
        ShellSettings.reduceMotion = false
        Motion.unseen = false
        const card = popupCardFactory.createObject(root, { win: host, open: false, anchorX: 700, anchorWidth: 60, width: 232, height: 300, swapRoom: 400 })
        card._transitionReady = true
        card.open = true
        card._snapOpen()
        card._morphing = true
        const s = card.surface
        const box = () => [s.x, s.y, s.width, s.height]
        const step = (x, width, height) => {
            card.open = false
            card.contentSwapped()
            card.anchorX = x
            card.width = width
            card.height = height
            card.open = true
        }
        const was = box(), room = card.sourceSpanX
        step(1000, 280, 120)
        const stays = box().every((v, i) => Math.abs(v - was[i]) < 0.01) && s.opacity === 1 && card.opacity === 0
        const span = card.sourceSpanX
        const covers = span.x === room.x && span.y === room.y && span.x <= was[0] - 48 && span.y >= card.x + card.width + 48
        const to = [card.x, card.y, card.width, card.height]
        let last = was, share = 0
        for (let i = 1; i <= 10; i++) {
            card.morph = i / 10
            const now = box()
            now.forEach((v, k) => { if (Math.abs(to[k] - was[k]) > 1) share = Math.max(share, Math.abs(v - last[k]) / Math.abs(to[k] - was[k])) })
            last = now
        }
        root._check(stays && covers && share < 0.11 && last.every((v, i) => Math.abs(v - to[i]) < 0.01),
            "a card another widget takes over moves there from the box it had, a tenth of the way per tenth of the time, in a window that keeps its size ("
                + [stays, covers, share.toFixed(2)] + ")")
        // a third click half-way there starts from where the card is, and a close half-way lets go of it
        card.morph = 0.5
        const half = box()
        step(760, 232, 200)
        const chained = box().every((v, i) => Math.abs(v - half[i]) < 0.01)
        card.morph = 0.5
        card.open = false
        const lets = card._closing && !card._fromCard
        // past the window's room it opens anew, with something drawn throughout: the blur did not come back otherwise
        step(80, 232, 200)
        root._check(!card._fromCard && s.width < 70 && s.opacity > 0 && s.opacity < 0.01 && card.sourceSpanX.x === 0,
            "a widget out of the window's reach gets an opening of its own (" + [s.width, s.opacity, card.sourceSpanX.x] + ")")
        card.open = false
        card._snapClosed(false)
        card.contentSwapped()
        card.open = true
        root._check(chained && lets && s.width === card.anchorWidth && s.opacity === 0,
            "a swap clicked half-way goes on from there, and a card opened after its close grows from its widget again")
        ShellSettings.reduceMotion = motionWas
        Motion.unseen = unseenWas
        card.destroy(); host.destroy()
    }

    // a card followed a fold in it with a glide of its own, cutting the last row, and in steps of four pixels
    function _checkCardFollowsFold(): void {
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        const motionWas = ShellSettings.reduceMotion, unseenWas = Motion.unseen, foldsWas = Motion.folds
        ShellSettings.reduceMotion = false
        Motion.unseen = false
        const fold = foldDisclosureFactory.createObject(root)
        fold.disclosure._geometryReady = true
        fold.h = 100
        const counted = Motion.folds === foldsWas + 1 && Motion.folding
        const card = naturalCardFactory.createObject(root, { win: host, open: true, anchorX: 900, width: 232, naturalHeight: 160 })
        card._transitionReady = true
        card._placementSettled = true
        card.naturalHeight = 173.4
        const follows = card.height === 173.4
        fold.destroy()
        discoveryClock.wait(1)
        // the cards' chips fold in another window as a dropdown opens, which took the dropdown's own glide from it
        const apart = foldDisclosureFactory.createObject(root)
        apart.disclosure.counts = false
        apart.disclosure._geometryReady = true
        apart.h = 100
        root._check(apart.disclosure.running && !Motion.folding, "a fold in a window of its own leaves an open card its glide")
        apart.destroy()
        discoveryClock.wait(1)
        root._check(counted && follows && Motion.folds === foldsWas,
            "a card keeps to the height of a fold moving in it on every frame, and a fold torn down on its way is not counted on ("
                + [counted, card.height, Motion.folds - foldsWas] + ")")
        ShellSettings.reduceMotion = motionWas
        Motion.unseen = unseenWas
        card.destroy(); host.destroy()
    }

    // one line for every word in a dropdown and in Home's lists, a square only where a row can be on, and a name that opens
    // its list without switching
    function _checkPopupRows(): void {
        const rows = popupRowsFactory.createObject(root)
        const [state, choice, toggle, chips, select, hint, plain] = rows.children
        const wordsX = (row, text) => root._findTrayNode(row, item => item.text === text && item.contentWidth !== undefined && item.visible)?.mapToItem(row, 0, 0).x ?? -1
        const starts = [wordsX(state, "State"), wordsX(choice, "Choice"), wordsX(toggle, "Toggle"), wordsX(chips, "Chips"),
            wordsX(select, "Select"), wordsX(hint, "Hint"), wordsX(plain, "Plain")]
        root._check(starts.every(x => Math.abs(x - Metrics.wellTextX) < 0.5),
            "every word of a popup's rows starts on one line (" + starts + ")")
        const squares = [state, choice, toggle, chips, select, plain].map(row =>
            root._findTrayNode(row, item => item.lit !== undefined && item.visible) !== null)
        root._check(state.height === Metrics.ampleRowH && choice.height === Metrics.choiceRowH && plain.height === Metrics.choiceRowH
                && toggle.height === Metrics.ampleRowH && squares.join() === "true,false,true,false,false,false",
            "a popup's row with a state has a square and 56 px, a choice or a name neither (" + squares + ")")
        const heard = []
        state.activated.connect(() => heard.push("switch"))
        state.expandToggled.connect(() => heard.push("list"))
        state.Accessible.pressAction()
        state.Accessible.toggleAction()
        state.expandable = false
        state.Accessible.pressAction()
        state.live = false
        state.Accessible.pressAction()
        state.Accessible.toggleAction()
        root._check(heard.join() === "list,switch,switch",
            "a row's name opens its list and leaves the switch alone, switches with no list to open, and does nothing while its popup closes")
        rows.destroy()
    }

    // a process keeps to one line; its other figure, and the choice to end it where there is one, unfold
    function _checkProcessUnfolds(): void {
        const was = SysInfo.processesByCpu
        const row = (name, endable) => ({ key: name, name: name, owner: "", cpu: 0.1, memKb: 2048, count: 2, pids: [1], endable: endable, appId: "" })
        SysInfo.processesByCpu = [row("mine", true), row("system", false)]
        const list = Qt.createComponent("modules/menu/ProcessList.qml").createObject(root, { width: 360, active: false })
        const slots = Array.prototype.filter.call(list.children, item => item.row !== undefined)
        const shown = (slot, text) => root._findTrayNode(slot, item => item.text === text && item.visible) !== null
        const figures = SysInfo.sizeText(2048) + " memory · 2 processes"
        const folded = slots.map(slot => slot.children[0].height === Metrics.choiceRowH && !shown(slot, figures))
        slots[0].toggle()
        const mine = shown(slots[0], figures) && shown(slots[0], "End mine")
        slots[1].toggle()
        root._check(folded.join() === "true,true" && mine && !slots[0].open && shown(slots[1], figures) && !shown(slots[1], "End system"),
            "a process is one line of 40 px, and unfolds its other figure and, where it may be ended, that choice")
        list.destroy()
        SysInfo.processesByCpu = was
    }

    // W1.3: a card opened from a widget grows out of a strip under it with the content hidden, a keybind open keeps
    // the scale and slide, and a close reverses into the widget, still drawn while the content has gone
    function _checkCardGrowsFromWidget(): void {
        const host = Qt.createQmlObject("import QtQuick; Item { width: 1536; height: 960 }", root)
        const motionWas = ShellSettings.reduceMotion, unseenWas = Motion.unseen
        ShellSettings.reduceMotion = false
        Motion.unseen = false
        const card = popupCardFactory.createObject(root, { win: host, open: false, anchorX: 900, anchorWidth: 60, width: 232 })
        card._transitionReady = true
        card.open = true
        const s = card.surface
        const barEnd = card._barInset + Metrics.barHeight
        root._check(card._morphing && s.x === 870 && s.width === 60 && s.y >= barEnd && s.y + s.height <= card.y
                && card.opacity === 0,
            "a popup card opened from a widget starts under it, clear of the bar, with its content hidden ("
                + s.x + "," + s.y + " " + s.width + "x" + s.height + ", content " + card.opacity + ")")
        card.morph = 0.5
        const clipBox = card.contentItem.parent
        const at = card.contentItem.mapToItem(card, 0, 0)
        root._check(clipBox.clip && clipBox.width < card.width && clipBox.mapToItem(card, 0, 0).y < 0
                && Math.abs(at.x) < 0.001 && Math.abs(at.y) < 0.001,
            "a growing card clips its content to the surface, the content held where it rests")
        // every PixelSnap in the content reads them, so moved they had all of it measured again on each frame
        root._check(clipBox.x === 0 && clipBox.y === 0 && card.contentItem.x === 0 && card.contentItem.y === 0,
            "a growing card moves no x or y its content is measured by")
        card.open = false
        root._check(card._closing && card._morphing && card.drawn,
            "a card closing mid-growth shrinks back into its widget, still drawn")
        card._snapClosed(false)
        card.anchorWidth = 0
        card.open = true
        root._check(!card._morphing && s.x === card.x && s.width === card.width && s.opacity === card.opacity,
            "a keybind open keeps today's scale and slide: the surface is the card's own box")
        ShellSettings.reduceMotion = motionWas
        Motion.unseen = unseenWas
        card.destroy(); host.destroy()
    }

    function _checkPageBuildHidden(): void {
        const openWas = MenuState.open
        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        MenuState.open = true
        const loader = openMenuPageLoaderFactory.createObject(root)
        const page = loader ? loader.item : null
        root._check(page !== null && page.active && page.built && page.opaqueBeforeBuilt < 0.001 && page.opacity < 0.001,
            "a page built while the menu is open stays hidden until it has finished building, then fades in")
        root._check(page !== null && !page.enabledAtCompletion && page.enabled,
            "a menu page cannot accept input until its loader has connected it")
        if (loader) loader.destroy()
        MenuState.open = openWas
        ShellSettings.reduceMotion = reduceWas
    }

    function _checkCalendarEvents(): void {
        const dotted = Khal.datePattern("longdatetimeformat: 21.12.2013 21:45\ndatetimeformat: 21.12. 21:45\n"
            + "longdateformat: 21.12.2013\ndateformat: 21.12.\ntimeformat: 21:45\n")
        const us = Khal.datePattern("longdateformat: 12/21/2013")
        const c = Khal.datePattern("longdateformat: 12/21/13")
        root._check(dotted && Khal.formatDate(dotted, 2027, 1, 3) === "03.01.2027",
            "khal's long date alone sets the order, separators and padding of grid dates")
        root._check(us && c && Khal.formatDate(us, 2026, 11, 9) === "11/09/2026"
                && Khal.formatDate(c, 2026, 11, 9) === "11/09/26",
            "khal's default date formats keep four or two year digits")
        root._check(!Khal.datePattern("longdateformat: 21 December 2013")
                && !Khal.datePattern("critical: no config file"),
            "khal needs a numeric long date to read a month")

        const clock12Was = ShellSettings.clock12h
        ShellSettings.clock12h = true
        const twelve = [DateTime.retimed("17:00-18:30"), DateTime.retimed("5:00 PM"), DateTime.retimed("All day"), DateTime.retimed("11:00-13:00"),
            DateTime.retimed("23:00→")].join("|")
        const hours = [DateTime.hourText(22), DateTime.hourText(8), DateTime.hourText(0), DateTime.hourText(9.5)].join("|")
        ShellSettings.clock12h = false
        root._check(hours === "10 PM|8 AM|12 AM|9:30 AM" && DateTime.hourText(22) === "22:00",
            "a whole hour is short on a 12-hour clock, so it fits beside its slider: " + hours)
        const twentyFour = [DateTime.retimed("5:00 PM-6:30 PM"), DateTime.retimed("12:15 AM"), DateTime.retimed("17:00"), DateTime.retimed("05:00PM")].join("|")
        ShellSettings.clock12h = clock12Was
        root._check(twelve === "5:00-6:30 PM|5:00 PM|All day|11:00 AM-1:00 PM|11:00 PM→" && twentyFour === "17:00-18:30|00:15|17:00|17:00",
            "an event's time follows the 12 or 24-hour clock, however khal wrote it, and a morning's span says AM once: " + twelve + " " + twentyFour)
        const days = Khal.parseList("\x1e14.12.2026\n18:00-19:00\x1fDinner with Sam\x1fFalse\n"
            + "\x1e16.12.2026\n\x1fBirthday of Alex\x1fTrue\n"
            + "\x1e17.12.2026\n07:00-07:45\x1fGym\x1fFalse\n"
            + "\x1e18.12.2026\n↦\x1fConference trip\x1fTrue\n"
            + "\x1e19.12.2026\n↔\x1fConference trip\x1fTrue\n"
            + "\x1e21.12.2026\n⇥\x1fConference trip\x1fTrue\n"
            + "\x1e31.12.2026\n07:00-07:45\x1fGym\x1fFalse\n23:00→\x1fNew Year party\x1fFalse\n"
            + "\x1e01.01.2027\n→02:00\x1fNew Year party\x1fFalse\n", dotted)
        const last = days["2026-12-31"] ?? []
        const first = days["2027-01-01"] ?? []
        root._check(Object.keys(days).length === 8 && last.length === 2 && last[0].title === "Gym"
                && last[1].time === "23:00→" && !last[1].allDay && first.length === 1
                && first[0].time === "→02:00" && first[0].title === last[1].title,
            "khal keeps time order and both halves of a party across the year turn")
        const endOf = time => Khal.endMinute(time)
        root._check([endOf("07:00-07:45"), endOf("11:30 AM-12:15 PM"), endOf("9:00 PM-12:10 AM"), endOf("17:00"), endOf("23:00→"),
                endOf("→02:00")].join() === "465,735,-1,1020,-1,120",
            "an event's end is read from either clock, and one that runs past midnight is not over")
        const busy = [480, 540, 600, 660, -1].map((end, i) => ({ title: String(i), end: end }))
        const names = minute => Khal.nextThree(busy, minute).map(event => event.title).join("")
        root._check(names(0) === "012" && names(560) === "234" && names(700) === "234" && names(-1) === "012"
                && Khal.nextThree(busy.slice(0, 4), 900).map(event => event.title).join("") === "123",
            "a busy day leads with what is still to come")
        const holiday = [-1, 480, 540, 600, 660, 720].map((end, i) => ({ title: String(i), end: end }))
        const beside = minute => Khal.nextThree(holiday, minute).map(event => event.title).join("")
        root._check(beside(0) === "012" && beside(560) === "034" && beside(700) === "045" && beside(800) === "045",
            "an all-day event does not hold the morning's finished ones on the card")
        const kept = Khal.merged({ "2026-12-31": ["old"], "2027-01-02": ["gone"], "2027-02-08": ["far"] }, "2026-12-28", "2027-02-07",
            { "2027-01-05": ["new"], "2026-12-31": ["read again"] })
        root._check(Object.keys(kept).sort().join() === "2026-12-31,2027-01-05,2027-02-08" && kept["2026-12-31"][0] === "read again"
                && Khal.dayAfter(kept, "2027-01-05") === "2027-02-08" && Khal.dayAfter(kept, "2027-02-08") === "",
            "reading another month keeps the days outside it, and a free day finds the next one with an event")
        root._check(["16", "18", "19", "21"].every(d => {
            const rows = days["2026-12-" + d] ?? []
            return rows.length === 1 && rows[0].allDay && rows[0].time === "All day"
        }), "all-day events use the same label with or without khal's continuation arrows")

        const noisy = Khal.parseList("critical: no config file\n07:00\x1fNo heading\x1fFalse\n"
            + "\x1e12/21/26\n07:00:00 AM-07:45:00 AM\x1fMeet Sam :: at home\x1fFalse\n"
            + "critical: bad date\x1fIgnored\x1fFalse\n\x1e02/30/26\n08:00\x1fBad heading\x1fFalse\n", c)
        const rows = noisy["2026-12-21"] ?? []
        root._check(Object.keys(noisy).length === 1 && rows.length === 1
                && rows[0].time === "07:00 AM-07:45 AM" && rows[0].title === "Meet Sam :: at home",
            "khal drops zero seconds, keeps title punctuation and ignores errors and rows without a valid day")
        const newYear = Khal.parseList("\x1e01/01/2027\n\x1fNew Year\x1fTrue\n", us)
        root._check(newYear["2027-01-01"] && newYear["2027-01-01"][0].title === "New Year",
            "khal's four-digit default year reads back under the same day key")
        root._check(Object.keys(Khal.parseList("", us)).length === 0
                && Object.keys(Khal.parseList("critical: invalid date\n", us)).length === 0,
            "empty and failed khal ranges mark no days")
    }

    function _checkWeather(): void {
        const codes = [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67,
            71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 97, 99]
        root._check(codes.every(c => Weather.conditionFor(c).length > 0
                && Weather.glyphFor(c, true).length > 0 && Weather.glyphFor(c, false).length > 0)
                && Weather.conditionFor(4) === "" && Weather.glyphFor(-1, true) === "",
            "every WMO code Open-Meteo reports has a label and a day and night glyph")
        root._check(Weather.glyphFor(0, true) !== Weather.glyphFor(0, false),
            "a clear night does not show the sun")

        const reading = Weather.parseForecast({ current: { temperature_2m: 8.6, weather_code: 3, is_day: 0 },
            daily: { temperature_2m_max: [11.4], temperature_2m_min: [7.5] } })
        root._check(reading && reading.temperature === 9 && reading.code === 3
                && reading.high === 11 && reading.low === 8 && reading.isDay === false,
            "a forecast reads as rounded current, high and low temperatures with the day flag")
        root._check(Weather.parseForecast(null) === null
                && Weather.parseForecast({ current: { temperature_2m: "9", weather_code: 3 },
                    daily: { temperature_2m_max: [11], temperature_2m_min: [7] } }) === null
                && Weather.parseForecast({ current: { temperature_2m: 9, weather_code: 3 },
                    daily: { temperature_2m_max: [], temperature_2m_min: [7] } }) === null,
            "a partial or malformed forecast is rejected rather than shown")
        const forecast = day => ({ current: { temperature_2m: 9, weather_code: 0, is_day: day },
            daily: { temperature_2m_max: [11], temperature_2m_min: [7] } })
        root._check(codes.every(code => {
            const data = forecast(1)
            data.current.weather_code = code
            return Weather.parseForecast(data)?.code === code
        }) && Weather.conditionFor(97) === "Heavy thunderstorm",
            "every documented weather code, including heavy thunderstorms, is accepted unchanged")
        root._check(Weather.parseForecast(forecast(1))?.isDay === true
                && [undefined, null, "0", 2].every(day => Weather.parseForecast(forecast(day)) === null),
            "a missing or invalid weather day flag cannot turn a night forecast into sunshine")
        const invertedRange = forecast(1)
        invertedRange.daily.temperature_2m_min = [12]
        root._check([2.5, 4, 52, 72, 4294967296, -4294967296].every(code => {
            const data = forecast(1)
            data.current.weather_code = code
            return Weather.parseForecast(data) === null
        }) && Weather.parseForecast(invertedRange) === null,
            "invalid weather codes and an inverted daily range do not replace the last forecast")

        const url = Weather.forecastUrl(37.9838, 23.7275, true)
        root._check(url.startsWith("https://api.open-meteo.com/") && url.indexOf("latitude=37.98") > 0
                && url.indexOf("longitude=23.73") > 0 && url.indexOf("temperature_unit=fahrenheit") > 0
                && Weather.forecastUrl(1, 2, false).indexOf("temperature_unit") < 0,
            "requests send rounded coordinates over https")
        root._check(Weather.forecastUrl(1, 2, false).indexOf("&hourly=temperature_2m,weather_code,is_day,precipitation_probability&forecast_hours=13") > 0,
            "the calendar's later-today forecast arrives in the same request as today's reading")
        // a city picked in Settings
        const found = Weather.parsePlaces({ results: [
            { name: "Hamburg", country: "Germany", country_code: "DE", latitude: 53.55073, longitude: 9.99302, admin1: "Hamburg" },
            { name: "Springfield", country: "United States", country_code: "US", latitude: 37.21533, longitude: -93.29824, admin1: "Missouri" },
            { name: "Springfield", country: "United States", country_code: "US", latitude: 39.80172, longitude: -89.64371, admin1: "Illinois" },
            { name: "Broken|Name", country: "X", country_code: "XX", latitude: 1, longitude: 2 }, { name: "Nowhere" }, null] })
        root._check(found.map(f => f.label).join(" / ") === "Hamburg, Germany / Springfield, Missouri, United States / "
                    + "Springfield, Illinois, United States / Broken Name, X"
                && found[0].value === "Hamburg, Germany|DE|53.55|9.99" && found[1].value.endsWith("|US|37.22|-93.30")
                && Weather.parsePlaces(null).length === 0 && Weather.parsePlaces({ results: "x" }).length === 0
                && Weather.searchUrl(" São Paulo, Brazil").endsWith("&name=S%C3%A3o%20Paulo"),
            "a searched city is named with its region only where two would read the same, and nothing malformed is offered")
        const placeSettingWas = ShellSettings.weatherPlace
        const weatherWas = ShellSettings.weatherEnabled
        ShellSettings.weatherEnabled = false
        ShellSettings.weatherPlace = found[0].value
        const zoneLat = NightLight._geoResolved ? NightLight._autoLat : 45
        root._check(Weather.chosen?.name === "Hamburg" && Weather.chosen.country === "DE" && !Weather.hasData
                && !Weather.forgetMovedPlace(12345) && Math.abs(NightLight._useLat - 53.55) < 0.001 && NightLight._useLon === 9.99
                && ShellSettings._exportText().indexOf("weatherPlace") < 0,
            "a picked city stands in for the time zone's, for the sun too, and an export leaves it out")
        ShellSettings.weatherPlace = ""
        root._check(Weather.chosen === null && NightLight._useLat === zoneLat
                && !ShellSettings._coerced(ShellSettings.schemaFor("weatherPlace"), "Hamburg").ok
                && ShellSettings._coerced(ShellSettings.schemaFor("weatherPlace"), "Oslo, Norway|NO|59.91|10.75").ok,
            "an empty place follows the time zone again, and a hand-written one without coordinates is refused")
        ShellSettings.weatherPlace = placeSettingWas
        ShellSettings.weatherEnabled = weatherWas
        const hourly = n => ({ hourly: {
            time: Array.from({ length: n }, (_, i) => "2026-11-21T" + String((18 + i) % 24).padStart(2, "0") + ":00"),
            temperature_2m: Array.from({ length: n }, (_, i) => 4.4 - i * 0.5),
            weather_code: Array.from({ length: n }, (_, i) => i < 6 ? 3 : 61),
            is_day: Array.from({ length: n }, () => 0) } })
        const slots = Weather.parseHours(hourly(13), 3, 4)
        root._check(slots.length === 4 && slots[0].hour === 21 && slots[1].hour === 0 && slots[3].hour === 6
                && slots[0].temp === 3 && slots[0].code === 3 && slots[1].code === 61 && slots[0].isDay === false,
            "the forecast takes four slots three hours apart, counted from the current hour")
        const holed = hourly(13)
        holed.hourly.weather_code[6] = 100
        const sky = codes => codes.map((code, i) => ({ at: i, hour: 13 + i, code: code }))
        const turnOf = (code, codes) => { const t = Weather.nextChange(code, sky(codes)); return t ? [t.word, t.wet, t.hour].join() : "none" }
        root._check(turnOf(3, [3, 3, 61, 0]) === "Rain,true,15" && turnOf(61, [80, 63, 3, 61]) === "Rain,false,15"
                && turnOf(0, [2, 45, 95]) === "Thunderstorm,true,15" && turnOf(73, [75, 1]) === "Snow,false,14"
                && turnOf(1, [66]) === "Freezing rain,true,13" && turnOf(3, [0, 1, 2]) === "none" && turnOf(61, [61, 80]) === "none"
                && Weather.nextChange(3, []) === null && Weather.parseHours(hourly(13), 1, 12).length === 12,
            "the forecast names the hour the rain starts, or the one it stops, and nothing when the sky stays as it is")
        root._check(Weather.parseHours(hourly(10), 3, 4).length === 0 && Weather.parseHours(holed, 3, 4).length === 0
                && Weather.parseHours({ hourly: { time: "x" } }, 3, 4).length === 0 && Weather.parseHours(null, 3, 4).length === 0,
            "a short or malformed hourly answer shows no forecast rather than one with a hole")
        const wet = hourly(13)
        wet.hourly.precipitation_probability = [0, 0, 0, 4, 41, 12, 88, 90, 97, 19, null, 3, 100]
        root._check(Weather.parseHours(wet, 3, 4).map(h => h.chance).join() === "40,95,20,100" && slots.every(h => h.chance === 0),
            "a slot says the highest chance of rain in its hours, in fives, and nothing under a fifth or where the answer has none: "
                + Weather.parseHours(wet, 3, 4).map(h => h.chance).join())
        // a failed refresh keeps the last reading, so the strip keeps only the hours still ahead
        const pad2 = n => String(n).padStart(2, "0")
        const stamp = d => d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()) + "T" + pad2(d.getHours()) + ":00"
        const evening = new Date(2026, 10, 21, 18, 0).getTime()
        const dated = { hourly: {
            time: Array.from({ length: 13 }, (_, i) => stamp(new Date(evening + i * 3600000))),
            temperature_2m: Array.from({ length: 13 }, () => 2), weather_code: Array.from({ length: 13 }, () => 3),
            is_day: Array.from({ length: 13 }, () => 0) } }
        const ahead = Weather.parseHours(dated, 3, 4)
        root._check(ahead.length === 4 && ahead[1].hour === 0 && ahead[1].at === new Date(2026, 10, 22, 0, 0).getTime()
                && Weather.upcoming(ahead, new Date(2026, 10, 21, 20, 59).getTime()).length === 4
                && Weather.upcoming(ahead, new Date(2026, 10, 22, 1, 30).getTime()).map(h => h.hour).join(",") === "3,6"
                && Weather.upcoming(ahead, new Date(2026, 10, 22, 7, 0).getTime()).length === 0
                && Weather.upcoming(null, 0).length === 0,
            "forecast hours that have passed drop off a kept reading, and none left hides the strip")
        root._check(Weather.forecastUrl(1, 2, false).indexOf("&daily=temperature_2m_max,temperature_2m_min,weather_code,precipitation_probability_max&forecast_days=5&") > 0,
            "the calendar's next four days arrive in the same request as today's reading")
        const daily = n => ({ daily: {
            time: Array.from({ length: n }, (_, i) => stamp(new Date(2026, 11, 30 + i, 0)).slice(0, 10)),
            temperature_2m_max: Array.from({ length: n }, (_, i) => 3.6 - i),
            temperature_2m_min: Array.from({ length: n }, (_, i) => -1.4 - i),
            weather_code: Array.from({ length: n }, (_, i) => i < 2 ? 3 : 71) } })
        const days = Weather.parseDays(daily(5), 4)
        root._check(days.length === 4 && days[0].at === new Date(2026, 11, 31).getTime()
                && days[1].at === new Date(2027, 0, 1).getTime() && days[0].high === 3 && days[0].low === -2
                && days[0].code === 3 && days[1].code === 71,
            "the days strip starts tomorrow, across a new year, with each day's rounded high and low")
        const wetDays = daily(5)
        wetDays.daily.precipitation_probability_max = [100, 22, 17, null, 101]
        root._check(Weather.parseDays(wetDays, 4).map(d => d.chance).join() === "20,0,0,0" && days.every(d => d.chance === 0),
            "a day says its chance of rain, and a missing or impossible one leaves the day without: " + Weather.parseDays(wetDays, 4).map(d => d.chance).join())
        const holedDays = daily(5)
        holedDays.daily.temperature_2m_min[2] = 9
        const codeless = daily(5)
        delete codeless.daily.weather_code
        root._check(Weather.parseDays(daily(4), 4).length === 0 && Weather.parseDays(holedDays, 4).length === 0
                && Weather.parseDays(codeless, 4).length === 0 && Weather.parseDays(null, 4).length === 0,
            "a short, inverted or codeless daily answer shows no days rather than a strip with a hole")
        root._check(Weather.daysAhead(days, new Date(2026, 11, 30, 23, 59).getTime()).length === 4
                && Weather.daysAhead(days, new Date(2026, 11, 31, 0, 0).getTime()).length === 3
                && Weather.daysAhead(days, new Date(2027, 0, 4, 9, 0).getTime()).length === 0
                && Weather.daysAhead(null, 0).length === 0,
            "a kept reading's days drop off at midnight, so today is never listed as a day ahead")
        root._check(Weather.hourLabel(21, false) === "21:00" && Weather.hourLabel(9, false) === "09:00"
                && Weather.hourLabel(0, true) === "12 AM" && Weather.hourLabel(12, true) === "12 PM"
                && Weather.hourLabel(21, true) === "9 PM",
            "forecast hours follow the clock's 12- or 24-hour format")

        const fetched = new Date(2026, 10, 1, 12, 0).getTime()
        const key = Weather._key(fetched)
        root._check(Weather.cacheFresh(fetched, key, fetched)
                && Weather.cacheFresh(fetched, key, fetched + Weather.maxAgeMs - 1)
                && !Weather.cacheFresh(fetched, key, fetched + Weather.maxAgeMs),
            "weather cache reuse ends at its thirty-minute boundary")
        root._check(!Weather.cacheFresh(fetched, key, fetched - 1)
                && !Weather.cacheFresh(0, key, fetched)
                && !Weather.cacheFresh(NaN, key, fetched)
                && !Weather.cacheFresh(fetched, "another unit", fetched),
            "a clock adjustment, missing timestamp, or different units cannot reuse a reading")
        const midnight = new Date(2026, 10, 2, 0, 0).getTime()
        root._check(!Weather.cacheFresh(midnight - 60000, Weather._key(midnight - 60000), midnight),
            "yesterday's daily high and low expire at midnight even inside the cache lifetime")
        const newYear = new Date(2027, 0, 1, 0, 0).getTime()
        root._check(!Weather.cacheFresh(newYear - 60000, Weather._key(newYear - 60000), newYear),
            "weather cache dates include the year when the calendar rolls over")

        const line = TimeZonePlace.parseLine("+3758+02343\tEurope/Athens\n")
        root._check(line && Math.abs(line.lat - 37.9667) < 0.001 && Math.abs(line.lon - 23.7167) < 0.001
                && line.zone === "Europe/Athens" && TimeZonePlace.parseLine("garbage") === null
                && TimeZonePlace.placeName("America/Argentina/Buenos_Aires") === "Buenos Aires",
            "the time zone lookup yields coordinates and a readable city name")
        const shared = TimeZonePlace.parseLine("+4339-07923\tAmerica/Toronto\tCA,BS\n")
        root._check(shared?.country === "CA" && line.country === ""
                && TimeZonePlace.usesFahrenheit("US") && TimeZonePlace.usesFahrenheit("BS")
                && !TimeZonePlace.usesFahrenheit("CA") && !TimeZonePlace.usesFahrenheit(""),
            "a zone shared by several countries reads as its city's own, for the weather unit")
        root._check(!Weather.fahrenheitFor("auto", true, "GR") && Weather.fahrenheitFor("auto", true, "US")
                && Weather.fahrenheitFor("auto", true, "") && !Weather.fahrenheitFor("auto", false, "US")
                && Weather.fahrenheitFor("f", false, "GR") && !Weather.fahrenheitFor("c", true, "US"),
            "the default US locale reads Fahrenheit only in a city that uses it, a metric locale holds, and a picked unit wins")
        // the lookup, run as written over a three-line tz database: $1 is the script
        const zoneRun = processFactory.createObject(root, { command: ["bash", "-c",
            "d=$(mktemp -d) || exit 1; trap 'rm -rf \"$d\"' EXIT; "
            + "printf 'L Europe/Berlin Europe/Stockholm\\nL Asia/Kolkata Asia/Calcutta\\n' > \"$d/tzdata.zi\"; "
            + "printf 'DE\\t+5230+01322\\tEurope/Berlin\\nIN\\t+2232+08822\\tAsia/Kolkata\\n' > \"$d/zone1970.tab\"; "
            + "printf 'SE\\t+5920+01803\\tEurope/Stockholm\\n' > \"$d/zone.tab\"; "
            + "run() { bash -c \"$script\" tz \"$1\" \"$d\"; }; script=\"$1\"; "
            + "[ \"$(run Europe/Stockholm)\" = \"$(printf '+5920+01803\\tEurope/Stockholm\\tSE')\" ] "
            + "&& [ \"$(run Asia/Calcutta)\" = \"$(printf '+2232+08822\\tAsia/Kolkata\\tIN')\" ] && [ -z \"$(run Nope/Zone)\" ]",
            "check", TimeZonePlace.script] })
        zoneRun.exited.connect(function(code) {
            root._check(code === 0, "a time zone merged into another country's keeps its own city, and an alias follows its link")
            root._zoneLinkDone = true
            zoneRun.destroy()
        })
        zoneRun.running = true
        root._check(!Weather.enabled && !Weather.loading && !Weather.hasData,
            "weather stays idle while it is switched off")
        ShellSettings.clockShowWeather = true
        root._check(!Weather.loading && !Weather.hasData && !Weather._zoneLookup.running,
            "showing weather on the bar fetches nothing while weather itself is off")
        ShellSettings.clockShowWeather = false
        const movedPlaceWas = Weather._place
        const movedFetchedWas = Weather._fetchedAt
        Weather._place = { lat: 1, lon: 2, name: "Here", offset: 120 }
        Weather._fetchedAt = 42
        const placeKept = !Weather.forgetMovedPlace(120) && Weather._place !== null && Weather._fetchedAt === 42
        const placeDropped = Weather.forgetMovedPlace(60) && Weather._place === null && Weather._fetchedAt === 0
        Weather._place = movedPlaceWas
        Weather._fetchedAt = movedFetchedWas
        root._check(placeKept && placeDropped,
            "weather drops a place found under another time zone offset, and keeps one found under this one")
        Weather._usePlace({ lat: 37.98, lon: 23.73, country: "GR", zone: "Europe/Athens" }, -120)
        Weather._fetchedAt = 42
        Weather._usePlace({ lat: 37.98, lon: 23.73, country: "GR", zone: "Europe/Athens" }, -120)
        const sameCityKept = Weather.hasData
        Weather._usePlace({ lat: 60.17, lon: 24.94, country: "FI", zone: "Europe/Helsinki" }, -120)
        root._check(sameCityKept && !Weather.hasData && Weather._place.name === "Helsinki",
            "weather discards a reading when the city changes at the same UTC offset")
        Weather._place = movedPlaceWas
        Weather._fetchedAt = movedFetchedWas
        const lookup = Weather._zoneLookup
        if (lookup) {
            const commandWas = lookup.command.slice()
            const placeWas = Weather._place
            lookup.command = ["sleep", "2"]
            // Park the request before enabling the row, even if another fixture left the calendar open.
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather._place = null
            Weather._fetchedAt = Date.now()
            Weather._fetchedFor = Weather._key(Weather._fetchedAt)
            Weather.loading = false
            Weather.request(false)
            root._check(!Weather.loading && !lookup.running,
                "opening a calendar with a fresh forecast does not start a lookup")
            const weatherClock = clockFactory.createObject(root)
            const barWeatherWas = ShellSettings.clockShowWeather
            ShellSettings.clockShowWeather = true
            const barShowsFresh = weatherClock._weather.length > 0
            Weather.failed = true
            const barHidesFailed = weatherClock._weather === ""
            Weather.failed = false
            ShellSettings.clockShowWeather = barWeatherWas
            weatherClock.destroy()
            root._check(barShowsFresh && barHidesFailed,
                "the bar shows a weather reading only while its refresh works")
            Weather.failed = true
            Weather._triedAt = Date.now() - 60000
            Weather._barTick()
            const barWaits = !Weather.loading && !lookup.running
            Weather._place = { lat: 0, lon: 0, name: "Probe", zone: "Etc/UTC", offset: new Date().getTimezoneOffset() }
            Weather._barTick()
            root._check(barWaits && Weather.loading && Date.now() - Weather._triedAt < 5000,
                "the bar waits out a time zone with no city, and asks again at the next tick after a network failure")
            root._check(Weather.loading && lookup.running,
                "reopening after a failed refresh retries even when its previous reading is inside the cache lifetime")
            ShellSettings.weatherEnabled = false
            if (lookup.running) lookup.running = false
            lookup.command = commandWas
            Weather._place = placeWas
            root._check(!Weather.loading && !Weather.failed && !Weather.hasData,
                "disabling weather clears a retried request and its previous reading")

            const onlineWas = { clock: ShellSettings.barShowClock, weather: ShellSettings.clockShowWeather,
                issue: Network.connectivityIssue }
            const settleDeadline = Date.now() + 1000
            while ((lookup.running || Weather._discardLookup) && Date.now() < settleDeadline) discoveryClock.wait(10)
            lookup.command = ["sleep", "2"]
            Weather._place = null
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather.loading = false
            Weather.failed = true
            Weather._triedAt = Date.now() + 3600000
            Weather._barTick()
            root._check(Weather.loading && lookup.running && Weather._triedAt <= Date.now(),
                "a weather failure from before a clock rollback can retry on the next bar tick")
            ShellSettings.weatherEnabled = false
            const rollbackDeadline = Date.now() + 1000
            while ((lookup.running || Weather._discardLookup) && Date.now() < rollbackDeadline) discoveryClock.wait(10)
            lookup.command = ["sleep", "2"]
            Weather._place = null
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather.loading = false
            Weather.failed = true
            Weather._triedAt = Date.now()
            ShellSettings.barShowClock = true
            ShellSettings.clockShowWeather = true
            const offlineWaits = !Weather.loading && !lookup.running
            Network.connectivityIssue = "portal"
            const portalWaits = !Weather.loading
            Network.connectivityIssue = ""
            const signedIn = Weather.loading && lookup.running
            root._check(offlineWaits && portalWaits && signedIn === Network.connected,
                "a bar weather refresh that failed behind a sign-in page retries once the internet answers, connected "
                    + Network.connected)
            Network.connectivityIssue = onlineWas.issue
            ShellSettings.clockShowWeather = onlineWas.weather
            ShellSettings.barShowClock = onlineWas.clock
            ShellSettings.weatherEnabled = false
            if (lookup.running) lookup.running = false
            lookup.command = commandWas
            Weather._place = placeWas

            // a wake from suspend: nothing failed, the reading predates the sleep, and the network comes back
            const wakeDeadline = Date.now() + 1000
            while ((lookup.running || Weather._discardLookup) && Date.now() < wakeDeadline) discoveryClock.wait(10)
            lookup.command = ["sleep", "2"]
            Weather._place = null
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather._fetchedAt = Date.now()
            Weather._fetchedFor = Weather._key(Weather._fetchedAt)
            Weather.loading = false
            Weather.failed = false
            ShellSettings.barShowClock = true
            ShellSettings.clockShowWeather = true
            Weather._networkBack(true)
            const freshKept = !Weather.loading && !lookup.running
            Weather._fetchedAt = Date.now() - Weather.maxAgeMs - 1
            Weather._networkBack(false)
            const offlineKept = !Weather.loading && !lookup.running
            Weather._networkBack(true)
            root._check(freshKept && offlineKept && Weather.loading && lookup.running,
                "a reconnect refreshes a bar weather reading that went stale during suspend, and leaves a fresh one")
            ShellSettings.weatherEnabled = false
            if (lookup.running) lookup.running = false
            const unitDeadline = Date.now() + 1000
            while ((lookup.running || Weather._discardLookup) && Date.now() < unitDeadline) discoveryClock.wait(10)
            const unitChoiceWas = ShellSettings.weatherUnit
            ShellSettings.weatherUnit = "c"
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather._fetchedAt = Date.now()
            Weather._fetchedFor = Weather._key(Weather._fetchedAt)
            Weather._readingFahrenheit = false
            Weather.loading = false
            Weather.failed = false
            ShellSettings.weatherUnit = "f"
            root._check(Weather.unit === "°C" && Weather.loading && lookup.running,
                "switching the weather unit fetches again, and the shown reading keeps the unit it came in")
            ShellSettings.weatherUnit = unitChoiceWas
            ShellSettings.clockShowWeather = onlineWas.weather
            ShellSettings.barShowClock = onlineWas.clock
            ShellSettings.weatherEnabled = false
            if (lookup.running) lookup.running = false
            lookup.command = commandWas
            Weather._place = placeWas

            const homeWas = { open: MenuState.open, active: MenuState._activeTab,
                calendar: CalendarState.open, bar: ShellSettings.clockShowWeather }
            const homeDeadline = Date.now() + 1000
            while ((lookup.running || Weather._discardLookup) && Date.now() < homeDeadline) discoveryClock.wait(10)
            CalendarState.open = false
            ShellSettings.clockShowWeather = false
            MenuState._activeTab = MenuState.homeTab
            MenuState.open = true
            lookup.command = ["sleep", "2"]
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather._usePlace({ lat: 37.98, lon: 23.73, country: "GR", zone: "Europe/Athens" },
                new Date().getTimezoneOffset())
            Weather.loading = false
            Weather.failed = true
            Weather._networkBack(false)
            const stillOffline = !lookup.running && !Weather.loading
            Weather._networkBack(true)
            root._check(MenuState.homeActive && stillOffline && lookup.running && Weather.loading,
                "Home retries weather and checks the city again when the network returns")
            ShellSettings.weatherEnabled = false
            MenuState.open = homeWas.open
            MenuState._activeTab = homeWas.active
            CalendarState.open = homeWas.calendar
            ShellSettings.clockShowWeather = homeWas.bar
            if (lookup.running) lookup.running = false
            lookup.command = commandWas
            Weather._place = placeWas

            discoveryClock.wait(30)
            let lookupStarts = 0
            const countLookupStart = () => { if (lookup.running) lookupStarts++ }
            lookup.runningChanged.connect(countLookupStart)
            lookup.command = ["sleep", "2"]
            Weather._place = null
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather.loading = false
            Weather.request(true)
            const firstStartDeadline = Date.now() + 1000
            while (lookupStarts < 1 && Date.now() < firstStartDeadline) discoveryClock.wait(10)
            root._check(lookupStarts === 1 && lookup.running && Weather.loading,
                "the weather cancellation fixture starts a location lookup")
            ShellSettings.weatherEnabled = false
            Weather.loading = true
            ShellSettings.weatherEnabled = true
            Weather.loading = false
            Weather.request(true)
            const restartDeadline = Date.now() + 1000
            while (lookupStarts < 2 && Date.now() < restartDeadline) discoveryClock.wait(10)
            root._check(lookupStarts === 2 && lookup.running && Weather.loading && !Weather.failed,
                "a quick weather off/on starts a fresh lookup instead of reusing the cancelled request")
            ShellSettings.weatherEnabled = false
            const stopDeadline = Date.now() + 1000
            while (lookup.running && Date.now() < stopDeadline) discoveryClock.wait(10)
            root._check(!lookup.running && !Weather.loading && !Weather.hasData,
                "switching weather off stops its location process")
            if (lookup.running) lookup.running = false
            lookup.runningChanged.disconnect(countLookupStart)
            lookup.command = commandWas
            Weather._place = placeWas
        }
    }

    function _checkSmoothGlide(): void {
        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        const wave = waveLineFactory.createObject(barFixtureHost)
        root._check(wave.flowAllowed(false, false)
                && !wave.flowAllowed(true, false) && !wave.flowAllowed(false, true),
            "continuous slider waves stop during quiet idle and reduced motion")
        wave.visible = false
        root._check(!wave.flowAllowed(false, false), "a hidden slider wave never starts its timer")
        wave.visible = true
        wave.waveOpacity = 0
        root._check(!wave.flowAllowed(false, false), "a transparent slider wave never starts its timer")
        wave.waveOpacity = 1
        wave.reveal = 0
        root._check(!wave.flowAllowed(false, false), "a fully clipped slider wave never starts its timer")
        wave.reveal = 1
        wave.flowing = false
        const line = root._shaderOf(wave)
        const shiftWas = line.shift
        wave.phase = 0.27
        root._check(Math.abs(line.shift - shiftWas - 0.27 * 2 * Math.PI) < 1e-6
                && Math.abs(line.turn * wave._waveLength - 2 * Math.PI) < 1e-6
                && line.span.x === wave.thickness / 2 && line.span.y === wave._len
                && line.span.x + line.span.y + wave.thickness / 2 <= wave._waveEnd + 1e-6,
            "a slider wave hands its shader a line that ends at the level and moves by its phase")
        const clocksWas = Motion.drifting
        const drift = Qt.createComponent("modules/common/Drift.qml").createObject(root)
        let moved = 0
        drift.stepped.connect(ms => moved += ms)
        Motion.drifted(33)
        const restedStill = moved === 0 && Motion.drifting === clocksWas
        drift.running = true
        Motion.drifted(33)
        const steps = moved === 33 && Motion.drifting === clocksWas + 1
        drift.destroy()
        for (let i = 0; Motion.drifting !== clocksWas && i < 20; i++) discoveryClock.wait(10)
        root._check(restedStill && steps && Motion.drifting === clocksWas,
            "a slow motion counts on the shared clock only while it runs, and leaves it when it is destroyed")
        wave._step(33)
        root._check(line.shift > 0.27 * 2 * Math.PI && line.span.y === wave._len,
            "a flow step moves the wave and leaves its line alone")
        wave.value = 0.04
        root._check(wave._drawn && line.amplitude === 0, "a short slider level keeps its simple straight path")
        wave.destroy()
        const glide = smoothGlideFactory.createObject(root, { target: 360, duration: 240 })
        root._check(glide.value === 360 && !glide.running,
            "a newly built panel glide starts at its destination")
        glide.target = 600
        let monotonic = true
        for (let i = 0; i < 12; i++) {
            const before = glide.value
            glide._advance(1 / 240)
            monotonic = monotonic && glide.value > before && glide.value < 600
        }
        root._check(monotonic, "panel geometry advances every high-refresh frame without overshoot")
        const slowFrames = smoothGlideFactory.createObject(root, { target: 0, duration: 240 })
        const fastFrames = smoothGlideFactory.createObject(root, { target: 0, duration: 240 })
        slowFrames.target = 240
        fastFrames.target = 240
        for (let i = 0; i < 12; i++) slowFrames._advance(1 / 60)
        for (let i = 0; i < 48; i++) fastFrames._advance(1 / 240)
        root._check(Math.abs(slowFrames.value - fastFrames.value) < 0.000001
                && Math.abs(slowFrames._velocity - fastFrames._velocity) < 0.000001,
            "panel timing is the same at 60 Hz and 240 Hz")
        slowFrames.destroy()
        fastFrames.destroy()
        const interruptedValue = glide.value
        const interruptedVelocity = glide._velocity
        glide.target = 612
        root._check(glide.value === interruptedValue && glide._velocity === interruptedVelocity,
            "content reflow retargets a panel without resetting its position or velocity")
        glide._advance(1 / 240)
        root._check(glide.value > interruptedValue && glide._velocity > 0,
            "a retargeted growing panel continues moving on the next frame")
        glide.target = 400
        for (let i = 0; i < 240; i++) glide._advance(1 / 240)
        root._check(glide.value === 400 && glide._velocity === 0 && !glide.running,
            "a reversed panel glide settles exactly without a bouncing edge")
        glide.target = 800
        glide._advance(1 / 60)
        ShellSettings.reduceMotion = true
        root._check(glide.value === 800 && glide._velocity === 0 && !glide.running,
            "reduced motion settles an interrupted panel glide immediately")
        ShellSettings.reduceMotion = false
        glide.target = 900
        glide._advance(1 / 60)
        glide.gate = false
        root._check(glide.value === 900 && !glide.running,
            "closing or hiding a panel settles its geometry and stops the frame loop")
        glide.target = 1000
        root._check(glide.value === 1000 && !glide.running,
            "hidden panel geometry follows new content without animating")
        glide.gate = true
        glide.duration = 0
        glide.target = 1100
        root._check(glide.value === 1100 && !glide.running,
            "a zero-duration panel glide is immediate and never divides by zero")
        glide.destroy()
        const slot = smoothGlideFactory.createObject(root, { precision: 0.001 })
        slot.target = 1
        for (let i = 0; i < 5; i++) slot._advance(0.05)
        root._check(slot.running && slot.value < 1 && slot.value > 0.99,
            "a normalized selection glide keeps its final pixels smooth instead of snapping a tenth of a row")
        for (let i = 0; i < 20; i++) slot._advance(0.05)
        root._check(slot.value === 1 && !slot.running,
            "a selection glide still settles exactly at its row")
        slot.destroy()
        const glidesWas = Motion.layoutGlides
        const barGlide = smoothGlideFactory.createObject(root, { target: 0, duration: 240 })
        barGlide.target = 50
        const barGlideCounted = Motion.layoutGlides !== glidesWas
        barGlide.destroy()
        root._check(!barGlideCounted,
            "a bar glide keeps pixel snaps following it frame by frame")
        const counted = smoothGlideFactory.createObject(root, { target: 0, duration: 240, holdsSnaps: true })
        counted.target = 50
        const countedWhileMoving = Motion.layoutGlides === glidesWas + 1 && Motion.layoutGliding
        counted._snap()
        root._check(countedWhileMoving && Motion.layoutGlides === glidesWas,
            "a moving panel glide is counted until it settles")
        const snapped = pixelSnapFactory.createObject(barFixtureHost)
        const snappedAtRest = Math.abs(snapped.snap.x - 0.1) < 1e-6
        counted.target = 80
        snapped.x = 10.7
        const heldWhileGliding = Math.abs(snapped.snap.x - 0.1) < 1e-6
        counted._snap()
        root._check(snappedAtRest && heldWhileGliding && Math.abs(snapped.snap.x + 0.3) < 1e-6,
            "a pixel snap holds its offset through a glide and re-snaps once it settles")
        snapped.destroy()
        counted.destroy()
        const page = flickableFactory.createObject(barFixtureHost)
        const row = pixelSnapFactory.createObject(page.contentItem)
        const rowAt = row.snap.y
        page.flick(0, -900)
        page.contentItem.y = -40.3
        const heldWhileScrolling = page.moving && Motion.layoutGlides === glidesWas + 1 && row.snap.y === rowAt
        page.cancelFlick()
        root._check(heldWhileScrolling && !page.moving && Motion.layoutGlides === glidesWas && Math.abs(row.snap.y - rowAt) > 0.01,
            "a page's pixel snaps hold through a scroll and settle where it stops ("
                + [heldWhileScrolling, page.moving, Motion.layoutGlides - glidesWas, rowAt, row.snap.y].join(" ") + ")")
        page.destroy()
        // torn down mid-flight with its owner, as a closing popup is; _finish reads the count once the deletion has run
        const host = glideHostFactory.createObject(barFixtureHost)
        host.glide.target = 120
        host.destroy()
        ShellSettings.reduceMotion = reduceWas
    }

    function _checkPageLayout(): void {
        const loader = pageLoaderFactory.createObject(root)
        root._check(loader.item !== null && loader.item.width === 332,
            "a page loader sizes its page to the settled content width")
        // MenuState announces the departure before changing shared geometry.
        loader.scrollOffset = 240
        loader.holdLayout()
        loader.shown = false
        for (let i = 0; i < 60; i++) loader.layoutWidth = 388 - i / 4
        root._check(loader.width === 332 && loader.item.width === 332,
            "a departing page does not reflow during the viewport's resize")
        loader.scrollOffset = 0
        root._check(loader.y === -240,
            "a departing page keeps its visible rows when the shared scroll resets")
        loader.holdLayout()
        root._check(loader.y === -240,
            "taking another departure snapshot preserves an already held scroll position")
        loader.layoutWidth = 388
        loader.shown = true
        root._check(loader.width === 388 && loader.item.width === 388 && loader.y === 0,
            "returning to a retained page restores its current layout width")
        loader.layoutWidth = 280
        root._check(loader.item.width === 280,
            "a visible page follows later screen or interface-size changes")
        loader.shown = false
        loader.layoutWidth = 240
        root._check(loader.item.width === 280,
            "hiding a loader preserves layout even without a pre-change snapshot")
        loader.destroy()
        const drawerFactory = Qt.createComponent("modules/menu/RailDrawer.qml")
        const drawer = drawerFactory.createObject(barFixtureHost, {
            shown: true, retained: true, width: 160, height: 200, content: drawerContentFactory
        })
        const drawerLoader = drawer.children.find(item => item.sourceComponent !== undefined)
        drawerLoader.asynchronous = false
        drawer.holdLayout()
        drawer.shown = false
        drawer.width = 112
        root._check(drawerLoader.item && drawerLoader.item.width === 160,
            "an outgoing sidebar preserves its label layout while the panel contracts")
        drawer.shown = true
        root._check(drawerLoader.item && drawerLoader.item.width === 112,
            "a returning sidebar reflows to the current panel width")
        drawer.destroy()
        drawerFactory.destroy()
        const flick = flickableFactory.createObject(root)
        flick.contentY = 400
        flick.flick(0, -1200)
        root._check(flick.flicking, "the scroll-reset probe starts with live flick momentum")
        flick.scrollToTop()
        root._check(!flick.flicking && flick.contentY === flick.originY,
            "returning to the top stops momentum before the next page can inherit it")
        flick.destroy()
    }

    function _checksMenuControls(): void {
        const motionWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        const onGrid = v => v > 0 && Math.abs(v / 4 - Math.round(v / 4)) < 0.001
        const grid = menuControlsWindowFactory.createObject(root)
        grid.input.wait(20)
        grid.select._setOpen(true)
        grid.input.wait(50)
        const selectHeight = grid.select.height
        grid.select._setOpen(false)
        const scaleWas = ShellSettings.uiScale
        const listHeights = []
        for (const scale of [1.0, 1.1, 1.2]) {
            ShellSettings.uiScale = scale
            grid.input.wait(30)
            listHeights.push(grid.entries.height)
        }
        ShellSettings.uiScale = scaleWas
        root._check(onGrid(selectHeight) && listHeights.every(onGrid),
            "an open dropdown and a short list end on the 4 px grid, so the rows below them stay on whole device pixels")
        grid.destroy()
        ShellSettings.reduceMotion = motionWas

        const host = keyboardFixtureFactory.createObject(root)
        const option = inlineOptionFactory.createObject(host.contentItem, { y: 240 })
        let presses = 0
        option.triggered.connect(() => { presses++; option.busy = true })
        host.requestActivate()
        host.input.wait(20)
        option.forceActiveFocus(Qt.TabFocusReason)
        const focusedFirst = option.activeFocus
        host.input.keyClick(Qt.Key_Return)
        host.input.wait(1)
        option.trigger()
        const heldWhileBusy = option.busy && option.activeFocus && option.activeFocusOnTab
            && option.Accessible.focusable && presses === 1
        option.busy = false
        option.trigger()
        root._check(focusedFirst && heldWhileBusy && option.activeFocus && presses === 2,
            "a row made busy by Enter keeps the keyboard focus, ignores presses meanwhile and takes them again once done")
        option.destroy()
        host.close()
        host.destroy()
    }

    // the shader item inside a component, by what every one of them has
    function _shaderOf(item): var {
        if (item.fragmentShader !== undefined) return item
        for (const child of item.children) {
            const found = root._shaderOf(child)
            if (found) return found
        }
        return null
    }

    function _checksSurfaceGatingAndDropdowns(): void {
        const openWas = OverlayCoordinator._openCount
        OverlayCoordinator._openCount = 0
        const boxOf = (x, w) => Qt.createQmlObject("import QtQuick; QtObject { property rect cardBox: Qt.rect(" + x
            + ", 40, " + w + ", 380); property var targetScreen: 'probe' }", root)
        const first = boxOf(1700, 300)
        const second = boxOf(1500, 260)
        const traySourceA = Qt.createQmlObject("import QtQuick; QtObject {}", root)
        const traySourceB = Qt.createQmlObject("import QtQuick; QtObject {}", root)
        TrayMenuState.toggleAt(100, null, null, null, traySourceA)
        OverlayCoordinator.cardOwner = first
        const boxShown = OverlayCoordinator.cardRect.x === 1700 && OverlayCoordinator.cardScreen === "probe"
        first.cardBox = Qt.rect(1700, 40, 300, 460)
        const boxFollows = OverlayCoordinator.cardRect.height === 460
        TrayMenuState.toggleAt(140, null, null, null, traySourceB)
        const stepKeeps = TrayMenuState.sourceItem === traySourceB && OverlayCoordinator.cardOwner === first
        // the calendar opens in the menu's place, its window still loading
        CalendarState.open = true
        const loadingKeeps = !TrayMenuState.open && OverlayCoordinator.cardOwner === first
        OverlayCoordinator.cardOwner = second
        const nextTakes = OverlayCoordinator.cardRect.x === 1500
        CalendarState.open = false
        root._check(boxShown && boxFollows && stepKeeps && loadingKeeps && nextTakes
                && OverlayCoordinator.cardOwner === null && OverlayCoordinator.cardRect.width === 0
                && OverlayCoordinator.cardScreen === null,
            "the open card's box follows it, stands while the next card loads or the tray steps on, and empties once nothing is open")
        first.destroy(); second.destroy(); traySourceA.destroy(); traySourceB.destroy()
        OverlayCoordinator._openCount = openWas
        root._check(!OverlayCoordinator._environmentBlocksControls(false, false)
                && OverlayCoordinator._environmentBlocksControls(true, false)
                && OverlayCoordinator._environmentBlocksControls(false, true),
            "screen blanking and overview activation retire open control surfaces")

        const fsSilenceWas = ShellSettings.notifFullscreenSilence
        const fsMediaWas = ShellSettings.mediaProgress
        const fsOsdWas = ShellSettings.osdEnabled
        const fsIntegratedWas = ShellSettings.osdBarIntegrated
        ShellSettings.notifFullscreenSilence = true
        ShellSettings.mediaProgress = false
        ShellSettings.osdEnabled = false
        root._check(FullscreenState.wanted,
            "notification silencing demands fullscreen tracking")
        ShellSettings.notifFullscreenSilence = false
        ShellSettings.osdEnabled = true
        ShellSettings.osdBarIntegrated = false
        root._check(!FullscreenState.wanted,
            "an OSD that is not part of the bar needs no fullscreen tracking")
        ShellSettings.osdBarIntegrated = true
        root._check(FullscreenState.wanted,
            "the integrated OSD demands fullscreen tracking")
        ShellSettings.notifFullscreenSilence = fsSilenceWas
        ShellSettings.mediaProgress = fsMediaWas
        ShellSettings.osdEnabled = fsOsdWas
        ShellSettings.osdBarIntegrated = fsIntegratedWas

        const settingsNavComponent = Qt.createComponent("file://"
            + Quickshell.shellDir + "/modules/menu/SettingsNav.qml")
        const settingsNav = settingsNavComponent.status === Component.Ready
            ? settingsNavComponent.createObject(root) : null
        root._check(settingsNav !== null,
            "the internal settings navigation is available to the behavior probe")
        if (settingsNav !== null) {
            const pages = settingsNav._pages
            root._check(pages.map(page => page.section).join() === MenuState.flatSections.join(),
                "the settings list shows every page once, in the tree's order")
            const gaps = pages.slice(1).map((page, i) => page.y - pages[i].y - settingsNav._rowH)
            const firsts = MenuState.settingsTree.map(group => group.children[0].section)
            root._check(gaps.every((gap, i) => gap === (firsts.indexOf(pages[i + 1].section) >= 0
                    ? settingsNav._groupGap : settingsNav._rowGap)) && settingsNav._groupGap > settingsNav._rowGap,
                "a wider gap in the settings list marks where a group starts")
            root._check(settingsNav._slotTop(1) === pages[1].y
                    && settingsNav._slotTop(0.5) === (pages[0].y + pages[1].y) / 2
                    && settingsNav._slotTop(-1) === 0 && settingsNav._slotTop(99) === settingsNav._footY
                    && settingsNav._slotHeight(1) === settingsNav._rowH && settingsNav._slotHeight(99) === settingsNav._footH,
                "the settings list's selection glides between rows and stops at both ends")
            settingsNav.height = settingsNav.implicitHeight + 80
            root._check(pages[pages.length - 1].section === "updates"
                    && settingsNav._footY >= pages[pages.length - 1].y + settingsNav._groupGap + 80,
                "Overview keeps to the foot of a taller settings list")
            const low = !settingsNav._captioned && settingsNav._firstGap === 0
            settingsNav.height = settingsNav.implicitHeight + 160
            const captions = settingsNav._pages.map(page => page.caption).filter(caption => caption.length > 0)
            const above = settingsNav._pages.filter(page => page.caption.length > 0)
                .every((page, i) => page.y >= settingsNav._captionH + 4 + (i === 0 ? 0 : settingsNav._rowH))
            root._check(low && settingsNav._captioned && captions.length === MenuState.settingsTree.length && above
                    && settingsNav._footY + settingsNav._footH + settingsNav._navBottom <= settingsNav.height,
                "a settings list with the room names its groups, and a low one keeps every page in view instead: " + captions)
            settingsNav.destroy()
        }
        settingsNavComponent.destroy()

        const firstSelect = selectRowFactory.createObject(root)
        const secondSelect = selectRowFactory.createObject(root)
        root._check(firstSelect !== null && secondSelect !== null,
            "shared settings selects build for coordination checks")
        if (firstSelect && secondSelect) {
            firstSelect._setOpen(true)
            secondSelect._setOpen(true)
            root._check(!firstSelect._open && secondSelect._open
                    && MenuState.settingsSelectOwner === secondSelect,
                "opening a settings select folds the previous dropdown")
            secondSelect.model = []
            root._check(!secondSelect._open
                    && MenuState.settingsSelectOwner === null,
                "an open settings select folds when its choices disappear")
            const sectionBeforeSelectProbe = MenuState.settingsSection
            const sectionAfterSelectProbe = sectionBeforeSelectProbe === "theme"
                ? "interface" : "theme"
            firstSelect._setOpen(true)
            MenuState.setSettingsSection(sectionAfterSelectProbe)
            root._check(!firstSelect._open
                    && MenuState.settingsSelectOwner === null,
                "leaving a settings page folds its open dropdown")
            MenuState.setSettingsSection(sectionBeforeSelectProbe)
        }
        // the label is the only name for the setting and the open list spells each value out, so a long value elides first
        const labelSelect = selectRowFactory.createObject(barFixtureHost, {
            width: 386, glyph: "󰌌", label: "Keyboard light", currentValue: "k",
            model: [{ value: "k", label: "Keyboard light · tpacpi::kbd_backlight" }]
        })
        const selectText = text => root._findTrayNode(labelSelect, item => item.text === text && item.truncated !== undefined)
        const keptLabel = selectText("Keyboard light")
        const elidedValue = selectText("Keyboard light · tpacpi::kbd_backlight")
        const longLabelKept = keptLabel !== null && !keptLabel.truncated && elidedValue !== null && elidedValue.truncated
        labelSelect.label = "Font"
        const shortLabelFloor = labelSelect._pillMaxW === Metrics.snap4Down(labelSelect._rowTextW - 96)
        labelSelect.label = "A setting whose name runs long enough to fill most of the row on its own"
        const halfForLabel = labelSelect._labelKeepW === labelSelect._rowTextW / 2
        root._check(longLabelKept && shortLabelFloor && halfForLabel,
            "a select keeps its label whole up to half the row and elides a long value first")
        labelSelect.destroy()
        const pickerHost = Qt.createQmlObject("import QtQuick; Item {}", barFixtureHost)
        const visibilitySelect = selectRowFactory.createObject(pickerHost)
        visibilitySelect._setOpen(true)
        root._check(visibilitySelect._open && MenuState.settingsSelectOwner === visibilitySelect,
            "a visible dropdown claims the shared settings-picker state")
        visibilitySelect.visible = false
        root._check(!visibilitySelect._open && MenuState.settingsSelectOwner === null
                && !visibilitySelect.Accessible.focusable,
            "hiding a dropdown folds it and releases its settings-picker state")
        visibilitySelect.Accessible.pressAction()
        visibilitySelect._setOpen(true)
        root._check(!visibilitySelect._open && MenuState.settingsSelectOwner === null,
            "a hidden dropdown rejects both accessible and direct open requests")
        visibilitySelect.visible = true
        visibilitySelect._setOpen(true)
        pickerHost.visible = false
        root._check(!visibilitySelect._open && MenuState.settingsSelectOwner === null,
            "hiding a dropdown's parent also releases its open-picker ownership")
        pickerHost.visible = true
        visibilitySelect.Accessible.pressAction()
        root._check(visibilitySelect._open && visibilitySelect.Accessible.focusable
                && MenuState.settingsSelectOwner === visibilitySelect,
            "a restored dropdown can open and claim ownership again")
        visibilitySelect._setOpen(false)
        pickerHost.destroy()
        if (firstSelect) firstSelect.destroy()
        if (secondSelect) secondSelect.destroy()

        // a page that failed to load offers a reload: the menu closes first, then comes back where it was
        const reloadWas = { open: MenuState.open, tab: MenuState.activeTab, section: MenuState.settingsSection }
        MenuState.setSettingsSection("popups")
        MenuState.showTab(MenuState.settingsTab)
        MenuState.reloadShell()
        const reloadClosed = !MenuState.open && MenuState.reloadPending
        // nothing may really reload the probe: with nothing pending, the shell's unload call and the fallback stand aside
        MenuState.reloadPending = false
        MenuState.setSettingsSection("theme")
        MenuState._returnAfterReload()
        const reloadReturned = MenuState.open && MenuState.activeTab === MenuState.settingsTab
            && MenuState.settingsSection === "popups"
        MenuState.close()
        MenuState._returnAfterReload()
        const reloadReturnedOnce = !MenuState.open
        MenuState.reloadNow()
        root._check(reloadClosed && reloadReturned && reloadReturnedOnce,
            "reloading from a failed page closes the menu, then reopens it once on the same tab and page")
        // the reload is given up when a changed file does not compile: Quickshell would drop the running shell first
        MenuState.showTab(MenuState.settingsTab)
        MenuState.reloadShell()
        MenuState.reloadPending = false
        MenuState._reloadTrial = Qt.createComponent("NoSuchShell.qml")
        MenuState._reloadTried()
        MenuState._returnAfterReload()
        root._check(MenuState._reloadTrial === null && !MenuState.open,
            "a reload whose files do not compile leaves the running shell as it is")
        MenuState.selectTab(reloadWas.tab)
        MenuState.setSettingsSection(reloadWas.section)
        if (reloadWas.open) MenuState.openUnanchored()
        else MenuState.close()
    }

    function _checksNowPlayingAndHomeDisplays(): void {
        // Now Playing loads by url as Settings and History do, and the menu's reload page reads this for all three
        const brokenPage = pageLoaderFactory.createObject(root)
        const loadedClean = brokenPage !== null && brokenPage.status === Loader.Ready && brokenPage.failed === false
        if (brokenPage) brokenPage.source = "modules/menu/no-such-page.qml"
        root._check(loadedClean && brokenPage.status === Loader.Error && brokenPage.failed === true,
            "a page loader reports a page that failed to load, and not one that loaded")
        if (brokenPage) brokenPage.destroy()
        const artWas = Media.stableArtUrl
        const mediaPageComponent = Qt.createComponent("modules/menu/MediaPage.qml")
        Media.stableArtUrl = ""
        const barePage = mediaPageComponent.status === Component.Ready
            ? mediaPageComponent.createObject(root, { width: 332, active: false, powerOpen: false }) : null
        const coverOf = page => root._findTrayNode(page, item => item.art !== undefined && item.disc !== undefined)
        const bareCover = coverOf(barePage)
        const recordWas = ShellSettings.mediaRecord
        ShellSettings.mediaRecord = true
        const bareRecord = bareCover !== null && bareCover.sleeveWidth === Metrics.snap4(332 * 0.68) && bareCover.sleeveHeight === bareCover.sleeveWidth
        ShellSettings.mediaRecord = false
        root._check(bareRecord && bareCover.width === 332 && bareCover.height === 140,
            "a track with no cover gets a record in a plain sleeve, or with the record off a low tile and not an empty square")
        barePage?.destroy()
        Media.stableArtUrl = "file:///silere-probe-cover.png"
        const mediaPage = mediaPageComponent.status === Component.Ready
            ? mediaPageComponent.createObject(root, { width: 332, active: false, powerOpen: false }) : null
        root._check(mediaPage !== null && mediaPage.implicitHeight > 332,
            "the now playing page builds around a full-width cover")
        const playerRow = root._findTrayNode(mediaPage, item => item.accessiblePrefix === "Media player")
        root._check(playerRow !== null && playerRow.ample && playerRow.wells && playerRow.height === Metrics.choiceRowH,
            "the player list has the size and the icon line of every other list")
        if (mediaPage) {
            // measured on the layout built at full width: a page outside a window never lays out again
            const pageCover = coverOf(mediaPage)
            const controls = root._findTrayNode(mediaPage, item => item.playWidth !== undefined)?.parent.parent ?? null
            const besideCover = controls ? controls.mapToItem(mediaPage, 0, controls.height).y - pageCover.height : -1
            mediaPage.viewportHeight = 420
            const shortSide = mediaPage._coverSide
            const followed = pageCover !== null && pageCover.width === shortSide
            mediaPage.viewportHeight = 2000
            const tallSide = mediaPage._coverSide
            mediaPage.viewportHeight = 0
            const light = root._shaderOf(mediaPage)
            const pictureA = light?.pictureA, pictureB = light?.pictureB
            root._check(light && !light.lit && light.box.x === 16 && light.box.z === pageCover.width
                    && light.box.y === pageCover.y && light.reach.z > 0 && light.reach.x === light.box.x,
                "a cover's light sits under the cover, ends inside its item, and is not drawn without a picture")
            if (light) {
                pictureA.z = 0; pictureB.z = 1
                pictureA.opacity = 1; pictureB.opacity = 0.25
                root._check(light.over === 0.25 && light.under === 1 && light.lit && light.next !== light.last,
                    "the light fades from one cover to the next as the covers do")
                const contrastWas = ShellSettings.highContrast
                ShellSettings.highContrast = true
                root._check(!light.lit, "high contrast leaves the cover's light out")
                ShellSettings.highContrast = contrastWas
                pictureA.opacity = 0; pictureB.opacity = 0
            }
            const level = root._findTrayNode(mediaPage, item => item.interactionKey !== undefined && item.accessibleName.endsWith(" volume"))
            root._check(level && level.width > 332 * 0.6 && level.x > 0,
                "the player's own volume has a line of its own beside the speaker: " + level?.width)
            ShellSettings.mediaRecord = true
            const sleeve = Metrics.snap4(332 * 0.68), wasOut = pageCover.out
            const place = out => { pageCover.out = out; return pageCover.width }
            const inside = place(0), half = place(1)
            root._check(pageCover.art.width === sleeve && light.box.x === 16 + pageCover.x && light.box.z === sleeve
                    && inside === sleeve && half > sleeve * 1.4 && half <= 332 && Math.abs(pageCover.x * 2 + half - 332) <= 1,
                "a record comes half out of its sleeve, goes back in whole, and both together stand in the middle: " + inside + " to " + half)
            place(wasOut)
            root._check(besideCover > 0 && shortSide < 332 && shortSide >= 96 && followed
                    && besideCover + shortSide <= 420 && tallSide === 332 && mediaPage._coverSide === 332,
                "on a short screen the now playing cover gives up height so the controls stay in view: "
                + shortSide + " + " + besideCover)
        }
        ShellSettings.mediaRecord = recordWas
        Media.stableArtUrl = artWas
        const barsWas = Media.barHeights
        Media.barHeights = [0.4, 0.6]
        root._check(Media.loudness() === -1 && mediaPage !== null && !mediaPage._swellClient
                && mediaPage.swellLevel() === -1,
            "with cava stopped a leftover frame is no reading for the seek wave, and the page holds no visualizer client")
        Media.barHeights = barsWas
        if (mediaPage) {
            const tabWas = MenuState.activeTab
            const openWas = MenuState.open
            const motionWas = ShellSettings.reduceMotion
            ShellSettings.reduceMotion = false
            MenuState.selectTab(MenuState.mediaTab)
            MenuState.open = true
            mediaPage.active = true
            const textSwap = mediaPage.data.find(item => item.animations?.length === 3)
            const playGlyph = root._findTrayNode(mediaPage, item => item._bars !== undefined)
            const cover = coverOf(mediaPage)?.art ?? null
            root._check(cover !== null && cover.live && textSwap && playGlyph !== null,
                "an active now playing page requests its cover and has its play button")
            const coverFile = Qt.createQmlObject("import Quickshell.Io; FileView { blockWrites: true; printErrors: false }", root)
            coverFile.path = ConfigStore.directory + "/media-probe-cover.svg"
            coverFile.setText('<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><rect width="8" height="8" fill="#336699"/></svg>')
            const artWas = Media.stableArtUrl
            const coverSettles = wanted => {
                for (let i = 0; i < 60 && cover && cover.shown !== wanted; i++)
                    discoveryClock.wait(50)
                return cover !== null && cover.shown === wanted
            }
            Media.stableArtUrl = "file://" + coverFile.path
            const coverShown = coverSettles(1)
            // the record on its way in: the next cover is decoded and waits, then takes over at once
            const firstUp = cover?._art ?? null
            const behind = cover ? (firstUp === cover.pictureA ? cover.pictureB : cover.pictureA) : null
            if (cover) cover.hold = true
            Media.stableArtUrl = "file://" + coverFile.path + "#next"
            for (let i = 0; i < 60 && behind && behind.status !== Image.Ready; i++) discoveryClock.wait(50)
            const waits = behind !== null && behind.status === Image.Ready && cover._art === firstUp && firstUp.opacity === 1
            if (cover) cover.hold = false
            root._check(waits && cover._art === behind,
                "the cover stays until the old record is back in its sleeve, and the next one is ready by then")
            Media.stableArtUrl = String(Qt.resolvedUrl("services/Media.qml"))
            const staleCleared = coverSettles(0)
            Media.stableArtUrl = artWas
            root._check(coverShown && staleCleared,
                "a cover that cannot be read takes the last track's cover down instead of showing it beside the new title")
            const appMark = cover ? root._findTrayNode(cover, item => item.asyncSource !== undefined) : null
            const noteGlyph = cover ? root._findTrayNode(cover, item => item.text === "󰝚") : null
            const plainTile = appMark !== null && noteGlyph !== null && appMark.asyncSource === "" && noteGlyph.opacity === 1
                && !root._shaderOf(cover).visible
            coverFile.setText('<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><circle cx="4" cy="4" r="4" fill="#33aa66"/></svg>')
            if (appMark) appMark.asyncSource = "file://" + coverFile.path
            for (let i = 0; i < 60 && appMark && !appMark.shown; i++) discoveryClock.wait(50)
            root._check(plainTile && appMark.shown && noteGlyph.opacity === 0,
                "without a cover the now playing tile shows the player's icon on a tinted tile, and the music glyph for a player that has none")
            coverFile.destroy()
            if (textSwap && playGlyph) {
                textSwap.restart()
                root._check(textSwap.running,
                    "the media motion probe begins with active animation work")
                mediaPage.active = false
                root._check(!textSwap.running && !playGlyph.animate
                        && mediaPage._textOpacity === 1 && mediaPage._textSlide === 0
                        && playGlyph._bars === (Media.playing ? 1 : 0),
                    "leaving now playing stops ongoing animations and settles the current playback icon")
                const held = () => [cover.pictureA, cover.pictureB].map(picture => String(picture.source)).join("")
                const urlWas = Media.stableArtUrl
                cover._art.source = cover._of = Media.stableArtUrl = "file:///silere-probe-none.png"
                cover.live = true
                cover.live = false
                const stays = held()
                Media.stableArtUrl = "file:///silere-probe-next.png"
                root._check(stays.endsWith("silere-probe-none.png") && held() === "" && cover._of === "",
                    "a cover out of sight keeps its picture for the way back, and loads none for the next track")
                Media.stableArtUrl = urlWas
            }
            // a running scroll stands in for the hover
            const titleClip = root._findTrayNode(mediaPage, item => item._slideMs !== undefined)
            const titleScroll = titleClip ? titleClip.data.find(item => item.animations?.length === 4) : null
            const titleText = titleClip ? root._findTrayNode(titleClip, item => item._unrolled !== undefined) : null
            let titleRestarts = 0
            const noteRestart = () => { if (titleScroll.running) titleRestarts++ }
            if (titleScroll && titleText) {
                mediaPage._shownTitle = "A long title that scrolls ".repeat(6)
                titleScroll.running = true
                titleScroll.runningChanged.connect(noteRestart)
                titleText.x = -60
                mediaPage._shownTitle = "The next long title ".repeat(4)
                titleScroll.runningChanged.disconnect(noteRestart)
            }
            root._check(titleScroll && titleText && titleText.x === 0 && titleScroll.running && titleRestarts > 0,
                "a track change mid-scroll starts the new title's scroll over from its first letter")
            mediaPage.settleVisuals()
            const host = keyboardFixtureFactory.createObject(root)
            mediaPage.parent = host.contentItem
            ShellSettings.reduceMotion = true
            mediaPage.active = true
            mediaPage.settleVisual(true)
            const openPlayer = root._findTrayNode(mediaPage,
                item => item.Accessible.name.indexOf("Open ") === 0)
            root._check(openPlayer !== null, "the media page exposes its open-player action")
            if (openPlayer) {
                // Reveal the real control without requiring a player on the desktop's bus.
                openPlayer.visible = true
                host.requestActivate()
                host.input.wait(10)
                const previous = openPlayer.nextItemInFocusChain(false)
                previous.forceActiveFocus(Qt.TabFocusReason)
                host.input.keyClick(Qt.Key_Tab)
                root._check(openPlayer.Accessible.focusable && openPlayer.activeFocusOnTab && openPlayer.activeFocus,
                    "Tab reaches the media page's open-player action")
                MenuState.close()
                host.input.wait(10)
                root._check(!openPlayer.Accessible.focusable && !openPlayer.activeFocusOnTab && !openPlayer.activeFocus,
                    "closing the menu releases its open-player keyboard focus")
                MenuState.open = true
                mediaPage.active = false
                openPlayer.Accessible.pressAction()
                host.input.wait(10)
                root._check(!openPlayer.Accessible.focusable && !openPlayer.activeFocusOnTab && !openPlayer.activeFocus,
                    "leaving the media page releases its open-player keyboard focus")
                root._check(MenuState.open,
                    "a stale open-player accessibility action cannot close the menu from an inactive page")
            }
            mediaPage.parent = null
            host.close()
            host.destroy()
            ShellSettings.reduceMotion = motionWas
            MenuState.selectTab(tabWas)
            MenuState.open = openWas
            mediaPage.destroy()
        }
        const homeComponent = Qt.createComponent("modules/menu/HomePage.qml")
        const home = homeComponent.status === Component.Ready
            ? homeComponent.createObject(root, { width: 332, active: false, powerOpen: false }) : null
        root._check(home !== null && home.implicitHeight > 0,
            "the home page builds as one column")
        if (home) {
            const host = keyboardFixtureFactory.createObject(root)
            home.parent = host.contentItem
            const vpn = root._findTrayNode(home, item => item.title === "VPN" && item.expandable !== undefined)
            const addressWas = Network.vpnAddress
            Network.vpnAddress = ""
            home.active = true
            home.settleVisual(true)
            {
                const tools = SystemTools._tools
                const lastError = PowerProfiles.lastError
                SystemTools._tools = Object.assign({}, tools, { busctl: true, "@powerprofiles": true })
                PowerProfiles.lastError = "Permission denied"
                const mode = PowerProfiles.label || "Unavailable"
                const modeRow = root._findTrayNode(home, item => item.title === "Power Mode")
                root._check(modeRow && modeRow.status === mode + " · Permission denied",
                    "Home keeps the active power mode beside the reason a change failed")
                SystemTools._tools = tools
                PowerProfiles.lastError = lastError
            }
            let vpnTappable = false
            if (vpn) {
                // The fixture has no NetworkManager; reveal its connectivity group explicitly.
                for (let item = vpn; item && item !== home; item = item.parent) item.visible = true
                vpn.expandable = true
                vpnTappable = vpn._canTap
                vpn.Accessible.pressAction()
            }
            root._check(vpnTappable && home._picker === "vpn",
                "the disconnected VPN row opens its saved-profile picker through the normal action")
            root._checkHomeWidgetPickers(home)
            Network.vpnAddress = addressWas
            const keyboardErrorWas = KeyboardBrightness._readError
            const backlightWas = Brightness.ready
            const externalWas = DisplayBrightness.displays
            const externalEnabledWas = ShellSettings.ddcBrightnessEnabled
            const toolsWas = SystemTools._tools
            Brightness.ready = false
            DisplayBrightness.displays = []
            KeyboardBrightness._readError = ""
            const displayHidden = !home._displayShown
            const ddcOffWas = ShellSettings.ddcDisabledDisplays
            const ddcKey = "card1-DP-1:" + "a".repeat(64)
            SystemTools._tools = Object.assign({}, toolsWas, { ddcutil: true, timeout: true })
            ShellSettings.ddcBrightnessEnabled = true
            DisplayBrightness.displays = [{ key: ddcKey, connector: "card1-DP-1", label: "DP-1", bus: "7",
                identity: "a".repeat(64), unreadable: false, percent: 50 }]
            const ddcShown = home._displayShown
            const ddc = root._findTrayNode(home, item => item.accessibleName === "DP-1 brightness")
            const ddcTrack = root._findTrayNode(ddc, item => item.Accessible.role === Accessible.Slider)
            if (ddcTrack) ddcTrack._press(ddcTrack.width)
            root._check(ddc && ddcTrack && ddcTrack.dragging && ddc.valueText === "100%" && ddc.value === 0.5,
                "the display brightness label previews a drag before sending a monitor write")
            if (ddcTrack) ddcTrack.cancelInteraction()
            const widget = brightnessPillFactory.createObject(host.contentItem)
            root._check(widget && widget.show && widget.accessibleName === "Brightness 50%, DP-1",
                "an external-only display has a brightness widget with its own reading")
            // the zone decides whether the widget is built at all: a backlight alone used to count
            const brightnessZone = Qt.createComponent("modules/bar/BarZone.qml").createObject(barFixtureHost, {
                orderKeys: ["brightness"], compact: false, height: 36,
                widgetComponents: { brightness: brightnessPillFactory }
            })
            root._check(brightnessZone && brightnessZone._widgetEnabled("brightness"),
                "the bar builds the brightness widget for an external display when there is no backlight")
            if (brightnessZone) brightnessZone.destroy()
            // a rescan that only read a new level, as opening Home after a bar scroll does, keeps the slider in use
            const glyphAtHalf = widget ? widget.glyph : ""
            const scanStateWas = { values: DisplayBrightness.values, lastScan: DisplayBrightness._lastScan }
            DisplayBrightness._acceptScanResult(DisplayBrightness._generation, 0, false,
                "card1-DP-1\t7\t" + "a".repeat(64) + "\t80\t100\n")
            const ddcAfterScan = root._findTrayNode(home, item => item.accessibleName === "DP-1 brightness")
            root._check(ddc !== null && ddcAfterScan === ddc && ddc.value === 0.8,
                "a rescan with a new level updates the external slider instead of rebuilding it")
            root._check(widget && glyphAtHalf === Brightness.iconFor(0.5) && widget.glyph === Brightness.iconFor(0.8)
                    && widget.glyph !== glyphAtHalf,
                "an external-only brightness widget's sun follows the display's level, as the backlight's does")
            DisplayBrightness.values = scanStateWas.values
            DisplayBrightness._lastScan = scanStateWas.lastScan
            if (widget) widget.destroy()
            ShellSettings.ddcDisabledDisplays = ddcKey
            const ddcOffHidden = !home._displayShown
            ShellSettings.ddcDisabledDisplays = ddcOffWas
            DisplayBrightness.displays = []
            root._check(displayHidden && ddcShown && ddcOffHidden,
                "Home's display group counts an external display only while its slider shows")
            KeyboardBrightness._readError = "Could not read keyboard lighting. Check UPower."
            const failedLight = home._openerOf("brightness")
            const stands = home._displayShown && failedLight.opens && !failedLight.interactive
            home._togglePicker("brightness")
            const keyboardHint = root._findTrayNode(home, item => item.text === KeyboardBrightness._readError
                && item.textColor !== undefined)
            root._check(displayHidden && !KeyboardBrightness.ready && stands && keyboardHint !== null,
                "a keyboard light that cannot be read keeps Home's light bar, and its list says why")
            home._closePicker()
            KeyboardBrightness._readError = keyboardErrorWas
            ShellSettings.ddcBrightnessEnabled = externalEnabledWas
            SystemTools._tools = toolsWas
            DisplayBrightness.displays = externalWas
            Brightness.ready = backlightWas
            // a wired desktop still has connectivity status before any VPN profile or radio appears
            const vpnWas = { profiles: Vpn.profiles, list: Vpn._listError, action: Vpn._actionError }
            home._wifiAvailable = false
            home._btAvailable = false
            home._btServiceOff = true
            const btRow = root._findTrayNode(home, item => item.title === "Bluetooth" && item.expandable !== undefined)
            root._check(btRow && btRow.visible && btRow.status === "Bluetooth service off" && !btRow.available,
                "an adapter with bluetooth.service stopped keeps Home's Bluetooth row, saying why its switch is off")
            home._btServiceOff = false
            Vpn.profiles = []
            Vpn._listError = ""
            Vpn._actionError = ""
            home._wiredShown = true
            const links = () => home._tiles.map(tile => tile.title).filter(title => ["Ethernet", "Wi-Fi", "VPN", "Bluetooth"].includes(title)).join()
            const wiredOnlyShown = links().startsWith("Ethernet") && !links().includes("Wi-Fi") && !links().includes("Bluetooth")
            home._wiredShown = false
            const emptyHidden = links() === (Network.hasVpn ? "VPN" : "")
            Vpn.profiles = [{ uuid: "probe-uuid", name: "Probe VPN", active: false }]
            const savedShown = links() === (Network.hasVpn || Vpn.available ? "VPN" : "")
            Vpn.profiles = vpnWas.profiles
            Vpn._listError = vpnWas.list
            Vpn._actionError = vpnWas.action
            root._check(wiredOnlyShown && emptyHidden && savedShown,
                "Home shows a link's tile for Ethernet alone, and none when there are no links, radios or VPNs")
            home._btServiceOff = Qt.binding(() => Bluetooth.serviceOff)
            home._wifiAvailable = true
            home._togglePicker("wifi")
            home._wifiAvailable = false
            const wifiPickerGone = home._picker === ""
            home._togglePicker("vpn")
            if (vpn) vpn.expandable = false
            root._check(wifiPickerGone && vpn && home._picker === "",
                "Home's Wi-Fi and VPN pickers close when their adapter or NetworkManager goes away")
            const vpnStateWas = Network._vpnState
            Vpn.profiles = []
            Vpn._listError = ""
            Vpn._actionError = ""
            Network._vpnState = ({ active: true, name: "probe VPN", uuid: "" })
            home._togglePicker("vpn")
            const vpnPickerOpen = home._picker === "vpn"
            Network._vpnState = ({ active: false, name: "", uuid: "" })
            root._check(vpnPickerOpen && home._picker === "",
                "Home's VPN picker closes with its row when the tunnel goes and no saved profile is left")
            Network._vpnState = vpnStateWas
            Vpn.profiles = vpnWas.profiles
            Vpn._listError = vpnWas.list
            Vpn._actionError = vpnWas.action
            home.destroy()
            host.close()
            host.destroy()
        }

        // the lights beside the backlight, on Home and in the brightness dropdown: a named choice of panel, and the displays
        // the selected kernel DDC backlight does not already drive
        const lightsWere = { devices: Brightness.devices, device: Brightness._device, ready: Brightness.ready, most: Brightness.maxBrightness,
            displays: DisplayBrightness.displays, values: DisplayBrightness.values, tools: SystemTools._tools }
        Brightness.devices = [{ name: "__silere_probe_panel__" }, { name: "ddcci8" }]
        const firstDisplay = "card1-DP-1:" + "b".repeat(64)
        SystemTools._tools = Object.assign({}, SystemTools._tools, { brightnessctl: true })
        Brightness.ready = true
        Brightness.maxBrightness = 100
        Brightness._device = "ddcci8"
        DisplayBrightness.displays = [
            { key: firstDisplay, connector: "card1-DP-1", label: "DP-1", bus: "7", identity: "b".repeat(64),
                unreadable: false, percent: 40, maximum: 100 },
            { key: "card1-DP-2:" + "c".repeat(64), connector: "card1-DP-2", label: "DP-2", bus: "8",
                identity: "c".repeat(64), unreadable: false, percent: 30, maximum: 100 }]
        DisplayBrightness.values = { [firstDisplay]: 40 }
        const lights = Qt.createComponent(Qt.resolvedUrl("modules/menu/LightRows.qml")).createObject(barFixtureHost, { width: 320 })
        const panelChoice = root._findTrayNode(lights, item => item.accessiblePrefix !== undefined && item.label === "__silere_probe_panel__")
        const displaySlider = root._findTrayNode(lights, item => item.accessibleName === "DP-1 brightness")
        root._check(panelChoice !== null && panelChoice.Accessible.name === "Brightness display: __silere_probe_panel__"
                && panelChoice.Accessible.role === Accessible.RadioButton && panelChoice.Accessible.checkable,
            "a backlight choice is announced as a named, checkable choice")
        root._check(Brightness.controllable && displaySlider !== null && displaySlider.value === 0.4
                && displaySlider.valueText === "40%" && displaySlider.commitOnRelease
                && root._findTrayNode(lights, item => item.accessibleName === "DP-2 brightness") === null,
            "an external display has a slider beside the backlight's, and the one its kernel backlight drives does not")
        root._check(DisplayBrightness.besideBacklight("ddcci8").map(d => d.label).join() === "DP-1"
                && DisplayBrightness.besideBacklight("").length === 2,
            "brightness keys, the wheel and Home's slider skip the monitor the kernel ddcci backlight already drives")
        if (lights) lights.destroy()
        SystemTools._tools = lightsWere.tools
        Brightness.ready = lightsWere.ready
        Brightness.maxBrightness = lightsWere.most
        Brightness._device = lightsWere.device
        Brightness.devices = lightsWere.devices
        DisplayBrightness.displays = lightsWere.displays
        DisplayBrightness.values = lightsWere.values
    }

    function _checksRailWavesAndAudioRoutes(): void {
        root._check(MenuState.tabPosition(MenuState.mediaTab) === 3
                && MenuState._validTab(MenuState.mediaTab) === MenuState.mediaTab
                && MenuState.mediaActive === (MenuState.open && MenuState.activeTab === MenuState.mediaTab)
                && Media.positionDemand(true, false, true) && !Media.positionDemand(false, false, false),
            "the now playing page sits after Settings in the rail and keeps the seek bar live while shown")
        const waveComponent = Qt.createComponent("modules/common/WaveLine.qml")
        const shortWave = waveComponent.status === Component.Ready
            ? waveComponent.createObject(root, { width: 120, height: 10, value: 0.06 }) : null
        const longWave = waveComponent.status === Component.Ready
            ? waveComponent.createObject(root, { width: 120, height: 10, value: 0.9 }) : null
        root._check(shortWave !== null && shortWave._drawn && shortWave._amp === 0
                && longWave !== null && longWave._drawn && longWave._amp > 0
                && longWave.thickness + longWave._len <= 120 * 0.9,
            "a wave level stays flat while shorter than a wavelength and never runs past its level")
        if (shortWave && longWave) {
            const reduceWas = ShellSettings.reduceMotion
            ShellSettings.reduceMotion = false
            shortWave.flowing = true
            longWave.flowing = true
            root._check(!shortWave._flowing && longWave._flowing,
                "flat short waves do not wake a flow timer")
            longWave.flowMs = 0
            root._check(!longWave._flowing,
                "a zero wave period stops flow instead of dividing by zero")
            longWave.flowMs = 1600
            longWave.visible = false
            root._check(!longWave._flowing, "a concealed wave stops its flow timer")
            longWave.visible = true
            longWave.reveal = 0
            root._check(!longWave._flowing, "an unrevealed wave does not keep ticking")
            longWave.reveal = 1
            ShellSettings.reduceMotion = true
            root._check(!longWave._flowing, "reduced motion stops a running wave")
            longWave.amplitude = 0
            root._check(longWave._drawn && root._shaderOf(longWave).amplitude === 0,
                "a paused flat wave is a straight line")
            longWave.wavelength = 0
            const flat = root._shaderOf(longWave)
            root._check(isFinite(longWave._amp) && isFinite(flat.turn) && isFinite(flat.span.z),
                "a zero wavelength keeps the wave geometry finite")
            ShellSettings.reduceMotion = reduceWas
        }
        if (shortWave) shortWave.destroy()
        if (longWave) longWave.destroy()
        // a 1% reading: too short for a line, so it shows its dot where every other bar starts; under a handle, nothing
        const dotWave = waveComponent.status === Component.Ready
            ? waveComponent.createObject(root, { width: 60, height: 8, thickness: 3, value: 0.01 }) : null
        if (dotWave) {
            const dotStart = dotWave._drawn && root._shaderOf(dotWave).span.x === 1.5
            dotWave.endInset = 11
            const underHandle = dotWave._drawn
            dotWave.endInset = 0
            dotWave.value = 0
            root._check(dotStart && dotWave._len === 0 && !underHandle && !dotWave._drawn,
                "a level too short for a line draws its dot at the bar's start, but not under a handle or at zero")
            dotWave.destroy()
        }
        const swellWave = waveComponent.status === Component.Ready
            ? waveComponent.createObject(root, { width: 160, height: 12, value: 0.9, amplitude: 2.5 }) : null
        if (swellWave) {
            const peak = () => root._shaderOf(swellWave).amplitude
            const rest = swellWave.swellFactor()
            let level = 1
            swellWave.swellSource = () => level
            for (let i = 0; i < 20; i++) swellWave._step(33)
            const loud = swellWave.swellFactor(), loudPeak = peak()
            level = 0
            for (let i = 0; i < 20; i++) swellWave._step(33)
            const quiet = swellWave.swellFactor(), quietPeak = peak()
            level = -1
            for (let i = 0; i < 40; i++) swellWave._step(33)
            const unknown = swellWave.swellFactor()
            swellWave.swellSource = null
            root._check(rest === 1 && loud > 1.3 && loud <= 1.45 && quiet >= 0.55 && quiet < 0.65
                    && loudPeak > quietPeak * 1.5 && loudPeak + swellWave.thickness / 2 <= swellWave.height / 2
                    && Math.abs(unknown - 1) < 0.02 && swellWave.swellFactor() === 1,
                "a seek wave swells with the music's level inside its own height, settles without a reading, and rests without a source")
            swellWave.destroy()
        }
        const L = Mp.MprisLoopState
        root._check(Media.nextLoopState(L.None) === L.Playlist
                && Media.nextLoopState(L.Playlist) === L.Track
                && Media.nextLoopState(L.Track) === L.None,
            "repeat cycles off, all, then one track")
        const firstMember = stableListMemberFactory.createObject(root)
        const secondMember = stableListMemberFactory.createObject(root)
        const stablePlayers = stableObjectListFactory.createObject(root, {
            source: [firstMember, secondMember]
        })
        const listObserver = stableListObserverFactory.createObject(root, { model: stablePlayers })
        const originalPlayers = stablePlayers.values
        let listChanges = 0
        const noteListChange = () => listChanges++
        stablePlayers.valuesChanged.connect(noteListChange)
        for (let i = 0; i < 1000; i++) stablePlayers.source = [firstMember, secondMember]
        root._check(stablePlayers.values === originalPlayers && listChanges === 0,
            "a thousand unchanged player lists preserve one model snapshot without rebuilding rows")
        firstMember.playing = true
        root._check(listObserver.playingCount === 1 && listChanges === 0,
            "player properties still update consumers without replacing the stable list")
        stablePlayers.source = [secondMember, firstMember]
        root._check(stablePlayers.values[0] === secondMember && listChanges === 1,
            "reordering players publishes exactly one new model snapshot")
        const replacementMember = stableListMemberFactory.createObject(root)
        stablePlayers.source = [secondMember, replacementMember]
        root._check(stablePlayers.values[1] === replacementMember && listChanges === 2
                && listObserver.playingCount === 0,
            "a replacement player updates the model even when its count stays unchanged")
        const mutablePlayers = [firstMember]
        stablePlayers.source = mutablePlayers
        mutablePlayers.push(secondMember)
        root._check(stablePlayers.values.length === 1,
            "a caller's mutation cannot silently change a published player list")
        stablePlayers.sync()
        root._check(stablePlayers.values.length === 2 && listChanges === 4,
            "explicit synchronization publishes an in-place source mutation once")
        stablePlayers.source = null
        root._check(stablePlayers.values.length === 0 && listChanges === 5,
            "an absent player source clears the model")
        stablePlayers.source = []
        root._check(listChanges === 5, "an unchanged empty player list produces no notification")
        stablePlayers.valuesChanged.disconnect(noteListChange)
        listObserver.destroy()
        stablePlayers.destroy()
        firstMember.destroy()
        secondMember.destroy()
        replacementMember.destroy()
        const emptyPlayer = { dbusName: "browser", playbackState: Mp.MprisPlaybackState.Stopped,
            trackTitle: "" }
        const loadedPlayer = { dbusName: "music", playbackState: Mp.MprisPlaybackState.Stopped,
            trackTitle: "Ready to resume" }
        const pausedPlayer = { dbusName: "video", playbackState: Mp.MprisPlaybackState.Paused,
            trackTitle: "" }
        const playable = Media.playablePlayers([null, emptyPlayer, loadedPlayer, pausedPlayer])
        root._check(playable.length === 2 && playable[0] === loadedPlayer
                && playable[1] === pausedPlayer,
            "the media switcher retains a stopped player with a loaded track but skips empty stopped players")
        const mirrorPlayer = { dbusName: "org.mpris.MediaPlayer2.playerctld",
            playbackState: Mp.MprisPlaybackState.Playing, trackTitle: "Mirror" }
        root._check(Media.playablePlayers([mirrorPlayer, loadedPlayer])[0] === loadedPlayer
                && Media.playablePlayers([mirrorPlayer]).length === 1
                && Media.playablePlayers([]).length === 0,
            "the media switcher hides duplicate mirrors while retaining a mirror-only session")
        const pausedState = Mp.MprisPlaybackState.Paused, playingState = Mp.MprisPlaybackState.Playing
        const music = { dbusName: "music", isPlaying: false, playbackState: pausedState }
        const video = { dbusName: "video", isPlaying: false, playbackState: pausedState }
        const radio = { dbusName: "radio", isPlaying: true, playbackState: playingState }
        const stream = { dbusName: "stream", isPlaying: true, playbackState: playingState }
        root._check(Media.pickPlayer([music, video], "", {}) === music
                && Media.pickPlayer([music, video], "", { music: 1, video: 2 }) === video
                && Media.pickPlayer([music, radio], "", { music: 5, radio: 1 }) === radio
                && Media.pickPlayer([radio, stream], "", { radio: 1, stream: 2 }) === stream
                && Media.pickPlayer([radio, video], "video", {}) === video
                && Media.pickPlayer([null, loadedPlayer], "", {}) === loadedPlayer,
            "the media card follows the most recently active player, like the media keys, unless one is pinned")
        const lastActive = Media._lastActive
        const departedPlayer = "org.mpris.MediaPlayer2.silere_probe"
        Media._lastActive = Object.assign({}, lastActive, { [departedPlayer]: 42 })
        Media._trackActivity()
        root._check(!(departedPlayer in Media._lastActive),
            "a departed paused player loses its rank even without a playback change")
        Media._lastActive = lastActive
        root._check(Audio._out._clampVolume(NaN) === 0
                && Audio._out._clampVolume(Infinity) === 0
                && Audio._out._clampVolume(1.5) === 1,
            "audio service normalizes non-finite backend volume")
    }

    property var _selectFadeProbe: null
    property bool _selectReduceWas: false

    function _startSelectFadeProbe(): void {
        root._selectReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        root._selectFadeProbe = selectRowFactory.createObject(root)
        root._selectFadeProbe._setOpen(true)
        _selectFadeSettle.start()
    }

    Timer {
        id: _selectFadeSettle
        interval: 300
        onTriggered: {
            const select = root._selectFadeProbe
            const option = root._findTrayNode(select, item =>
                typeof item.trigger === "function" && item.previewValue === "b")
            root._check(option !== null, "an open dropdown builds its option controls")
            if (option) {
                let choices = 0
                select.chosen.connect(function() { choices++ })
                select._setOpen(false)
                root._check(!option.enabled,
                    "closing a dropdown disables its retained option controls immediately")
                option.trigger()
                root._check(choices === 0,
                    "a fading dropdown option rejects accessibility activation")
                option.triggered()
                root._check(choices === 0,
                    "a late option signal cannot change a closed dropdown's setting")
                select._setOpen(true)
                option.trigger()
                root._check(choices === 1 && !select._open,
                    "a reopened dropdown accepts one choice and closes")
            }
            select.destroy()
            root._selectFadeProbe = null
            ShellSettings.reduceMotion = root._selectReduceWas
            root._next()
        }
    }

    property var _resourceProbe: null

    function _optionRows(item): var {
        let rows = item && item.optionFont !== undefined ? [item] : []
        for (const child of item?.children || []) rows = rows.concat(root._optionRows(child))
        return rows
    }

    function _startResourceProbe(): void {
        const state = { step: 0, reduce: ShellSettings.reduceMotion, open: MenuState.open }
        root._resourceProbe = state
        ShellSettings.reduceMotion = false
        MenuState.close()
        MenuState.requestWarm(probeAnchor, null)
        MenuState.requestWarm(invalidProbeAnchor, null)
        MenuState.cancelWarm(probeAnchor)
        state.select = selectRowFactory.createObject(root, {
            model: Array.from({ length: 1000 }, (_, i) => ({ value: "v" + i, label: "Option " + i })),
            currentValue: "v999"
        })
        state.select._setOpen(true)
        _resourceSettle.interval = Motion.medium + 150
        _resourceSettle.restart()
    }

    Timer {
        id: _resourceSettle
        onTriggered: {
            const s = root._resourceProbe
            const select = s.select
            const rows = root._optionRows(select)
            switch (s.step++) {
            case 0: {
                const selected = rows.find(row => row.previewValue === "v999")
                const point = selected ? selected.mapToItem(select, 0, 0) : null
                root._check(rows.length > 0 && rows.length <= 16,
                    "a thousand-choice dropdown builds only its viewport and reuse pool")
                root._check(point && point.y >= select._headerH - 0.5
                        && point.y + selected.height <= select.height + 0.5,
                    "an animated long dropdown keeps its selected option visible after expansion")
                select._revealOption(0)
                break
            }
            case 1:
                root._check(rows.some(row => row.previewValue === "v0") && rows.length <= 24,
                    "scrolling a long dropdown creates the first option with a bounded reuse pool")
                select._revealOption(999)
                break
            case 2: {
                const selected = rows.find(row => row.previewValue === "v999")
                const list = root._findTrayNode(select, item =>
                    typeof item.positionViewAtIndex === "function")
                let chosen = ""
                select.chosen.connect(value => { chosen = value })
                if (list) list.flick(0, 800)
                if (selected) selected.trigger()
                root._check(chosen === "v999" && !select._open,
                    "a recycled dropdown option chooses its current value and closes")
                root._check(list && !list.flicking && !list.interactive,
                    "closing a dropdown stops its inertia and releases wheel input during the fade")
                break
            }
            case 3:
                root._check(rows.length === 0,
                    "closing a long dropdown releases its rows and reuse pool")
                _resourceSettle.interval = 2600
                break
            case 4:
                root._check(!MenuState.warmRequested && MenuState.warmScreen === null,
                    "an unused workspace hover releases the prepared menu after its warm budget")
                select.destroy()
                ShellSettings.reduceMotion = s.reduce
                MenuState.open = s.open
                root._resourceProbe = null
                root._next()
                return
            }
            restart()
        }
    }

    function _startDirectAnchorProbe(): void {
        const popup = TrayMenuState
        popup.close()
        popup.openAt(17, null, invalidProbeAnchor)
        root._check(popup.open && popup.effectiveAnchorX === 17,
            "an invalid live popup anchor falls back to its captured x")
        popup._setAnchor(probeAnchor)
        root._check(popup.anchorSource === probeAnchor,
            "setting a popup anchor retains the requested live object")
        root._check(popup.effectiveAnchorX === 17,
            "a popup opened from a widget with no live x keeps its x when a live one takes the anchor")
        popup.openAt(17, null, probeAnchor)
        root._check(popup.effectiveAnchorX === probeAnchor.menuAnchorX
                && popup.effectiveAnchorWidth === probeAnchor.menuAnchorWidth,
            "a popup opened from a widget reads its current position and width")
        popup.adoptAnchor(invalidProbeAnchor)
        root._check(popup.anchorSource === probeAnchor,
            "a second widget cannot steal an adopted popup anchor")

        popup.close()
        popup.anchorX = 23
        popup.openUnanchored()
        root._check(popup.open && popup.anchorSource === null
                && popup.triggerScreen === null && popup.effectiveAnchorX === 23,
            "an unanchored popup opens on its retained fallback without a trigger screen")
        popup.adoptAnchor(probeAnchor)
        root._check(popup.anchorSource === probeAnchor && popup.effectiveAnchorX === probeAnchor.menuAnchorX
                && popup.effectiveAnchorWidth === 0,
            "a widget can give a keyboard-opened popup its position without changing its animation")
        // Simulate QObject destruction, which clears the property without calling _setAnchor().
        popup.anchorSource = null
        _directAnchorRegrabSettle.restart()
    }

    Timer {
        id: _directAnchorRegrabSettle
        interval: 220
        onTriggered: {
            root._check(!TrayMenuState.open && TrayMenuState.anchorSource === null,
                "an open popup closes when no widget reclaims its dropped anchor")
            TrayMenuState.openAt(17, null, probeAnchor)
            TrayMenuState._setAnchor(null)
            _anchorHoldSettle.restart()
        }
    }

    // the regrab timer stays private, so its effect is what gets read: a stray close lands within its 150 ms
    property int _anchorHoldStep: 0

    Timer {
        id: _anchorHoldSettle
        interval: 220
        onTriggered: {
            const popup = TrayMenuState
            if (root._anchorHoldStep === 0) {
                root._check(popup.open && popup.anchorSource === null,
                    "deliberately clearing a popup anchor arms no close")
                popup._setAnchor(probeAnchor)
                popup.anchorSource = null
                popup.close()
                popup.openUnanchored()
                root._anchorHoldStep = 1
                restart()
                return
            }
            root._check(popup.open,
                "closing a popup cancels the close its dropped anchor armed")
            popup.close()
            root._next()
        }
    }

    property var _motionPage: null
    property var _motionSettings: null
    property var _motionBodyItem: null
    property int _motionSectionSwaps: 0
    property bool _motionReduceWas: false
    property int _motionStep: 0
    property int _motionWaits: 0

    // the gate runs its probes side by side, so a load can outlast a fixed wait on a busy machine
    function _motionNotYet(ready: bool): bool {
        if (ready || root._motionWaits >= 30) {
            root._motionWaits = 0
            return false
        }
        root._motionWaits++
        root._motionStep--
        _pageMotionCheck.interval = 100
        _pageMotionCheck.restart()
        return true
    }

    function _startPageMotionChecks(): void {
        root._motionReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        MenuState.open = true
        root._motionPage = pageShellFactory.createObject(root, {
            active: true, powerOpen: false
        })
        // the first card into an empty stack builds while the stack still reads empty, so it is hidden as it completes
        root._entryHost = entryHostFactory.createObject(barFixtureHost)
        const freshId = 2147483590
        root._entryWasUnseen = !Notifications.isSeen(freshId)
        root._entryCard = notificationCardFactory.createObject(root._entryHost, { notifId: freshId })
        root._entryHeldHidden = root._entryCard._entryPending === true
        root._entryHost.visible = true
        root._entryShownAt = Date.now()
        root._motionStep = 0
        _pageMotionCheck.interval = 40
        _pageMotionCheck.restart()
    }

    Component { id: entryHostFactory; Item { visible: false; width: 360; height: 200 } }
    property var _entryHost: null
    property var _entryCard: null
    property bool _entryWasUnseen: false
    property bool _entryHeldHidden: false
    property real _entryShownAt: 0

    function _checkHiddenCardEntry(): void {
        const card = root._entryCard
        const rect = card ? card.children.find(c => c._behaviorEnabled !== undefined) : null
        // the slide, fade and height all run 200-280 ms; a check that came later than that cannot see them
        const inTime = Date.now() - root._entryShownAt < 180
        root._check(root._entryWasUnseen && root._entryHeldHidden && card && !card._entryPending && rect
                && rect._behaviorEnabled && (!inTime || (card.collapseRatio < 1 && rect.opacity < 1)),
            "a new card built while hidden plays its entrance when it is first shown, not in place")
        root._entryHost.destroy()
        root._entryHost = null
        root._entryCard = null
    }

    Timer {
        id: _pageMotionCheck
        onTriggered: {
            const page = root._motionPage
            switch (root._motionStep++) {
            case 0:
                root._checkHiddenCardEntry()
                page.active = false
                interval = Motion.pageOut + 80
                restart()
                break
            case 1:
                root._check(page.opacity === 0 && Math.abs(page._pageShift) > 0
                        && page._pageLift < 0,
                    "a departing page completes its fade and two-axis movement")
                MenuState.close()
                MenuState.open = true
                page.active = true
                root._check(page.opacity === 1 && page._pageShift === 0
                        && page._pageLift === 0,
                    "reopening a retained page resets the completed exit offset")
                page._menuOpenSettled = true
                page.active = false
                ShellSettings.reduceMotion = true
                root._check(page.opacity === 0 && page._pageShift === 0
                        && page._pageLift === 0,
                    "enabling reduced motion settles an interrupted page exit")
                page.active = true
                root._check(page.opacity === 1 && page._pageShift === 0
                        && page._pageLift === 0,
                    "reduced-motion page entry has no lingering offset")
                ShellSettings.reduceMotion = false
                root._motionSettings = settingsPageFactory.createObject(root, {
                    active: true, powerOpen: false, width: 400
                })
                interval = 500
                restart()
                break
            case 2: {
                const settings = root._motionSettings
                if (root._motionNotYet(settings.contentReady)) break
                const detail = settings.children.find(child => child._bodyGap !== undefined)
                const body = settings._body
                root._check(settings.contentReady, "settings content finishes its initial load")
                body.active = false
                settings._awaitingSectionEnter = true
                detail._fade = 0
                detail._startSectionEnter()
                root._check(settings._awaitingSectionEnter && detail._fade === 0,
                    "a settings section waits for its loader before starting its reveal")
                body.active = true
                interval = 500
                restart()
                break
            }
            case 3: {
                const settings = root._motionSettings
                const detail = settings.children.find(child => child._bodyGap !== undefined)
                const revealed = settings.contentReady && !settings._awaitingSectionEnter
                        && detail._fade === 1 && detail._shift === 0
                        && detail._lift === 0
                if (root._motionNotYet(revealed)) break
                root._check(revealed, "a ready settings section completes its reveal")
                // a section change moves the body alone; the header frame and the search toggle hold still
                const sectionBody = settings._body
                const headerTitle = root._findTrayNode(detail, item => item.font !== undefined
                    && item.font.weight === Font.DemiBold && item.text === settings._sectionMeta[settings._shownSection]?.label)
                detail._fade = 0.5
                root._check(detail.transform.length === 0 && sectionBody.transform.length === 1
                        && detail.opacity === 1 && sectionBody.parent.opacity === 0.5
                        && headerTitle !== null && headerTitle.parent.opacity === 0.5,
                    "a section change fades the header's words with the body but moves only the body")
                detail._fade = 1
                const enterDefer = detail.data.find(item => item.interval !== undefined && item.triggered !== undefined)
                const glidesWere = Motion.layoutGlides
                Motion.layoutGlides = 0
                const stillInterval = enterDefer ? enterDefer.interval : -1
                Motion.layoutGlides = glidesWere + 1
                const glidingInterval = enterDefer ? enterDefer.interval : -1
                Motion.layoutGlides = glidesWere
                root._check(stillInterval === 0 && glidingInterval === Motion.ms(55),
                    "a new section enters at once unless the panel is resizing under it")
                MenuState.close()
                MenuState.setSettingsSection("clock")
                root._check(settings._shownSection === "clock" && detail._fade === 1
                        && detail._lift === 0,
                    "a settings change while the menu is closed settles without a fade")

                // README promises Escape steps back before it closes; Home and the
                // history page fold their inline state, so Settings has to as well
                root._check(!settings.dismissInline(),
                    "escape on settings with nothing open falls through to closing the menu")
                const selectStub = selectStubFactory.createObject(root)
                MenuState.claimSettingsSelect(selectStub)
                root._check(MenuState.settingsSelectOpen,
                    "an open settings dropdown is visible to the page")
                root._check(settings.dismissInline() && selectStub.folded
                        && !MenuState.settingsSelectOpen,
                    "escape on settings folds an open dropdown instead of closing the menu")
                selectStub.destroy()
                MenuState.setSettingsSection("updates")
                interval = 500
                restart()
                break
            }
            case 4: {
                const settings = root._motionSettings
                if (root._motionNotYet(settings.contentReady)) break
                root._check(root._findTrayNode(settings, item => item.title === "Silere Shell") !== null
                        && root._findTrayNode(settings, item => item.title === "Health check") !== null
                        && root._findTrayNode(settings, item => item.key === "updatesWidget") !== null,
                    "the system overview builds update controls and diagnostics in one page")
                const detail = settings.children.find(child => child._bodyGap !== undefined)
                const body = settings._body
                root._motionBodyItem = body.item
                root._motionSectionSwaps = 0
                settings.sectionSwapped.connect(() => root._motionSectionSwaps++)
                MenuState.open = true
                MenuState.setSettingsSection("clock")
                MenuState.setSettingsSection("updates")
                interval = Motion.pageOut + Motion.pageIn + 80
                restart()
                break
            }
            case 5: {
                const settings = root._motionSettings
                const detail = settings.children.find(child => child._bodyGap !== undefined)
                const body = settings._body
                root._check(root._motionSectionSwaps === 0 && body.item === root._motionBodyItem
                        && detail._fade === 1 && detail._shift === 0 && detail._lift === 0,
                    "returning mid-fade keeps the settings body and reverses to a settled reveal")
                const exit = detail.data.find(item => item.animations?.length === 2)
                let exits = 0
                if (exit) exit.started.connect(() => exits++)
                const toggle = root._findTrayNode(settings, item => item.key === "updatesWidget")
                const checked = ShellSettings.updatesWidget
                MenuState.setSettingsSection("clock")
                if (toggle) toggle._activate()
                root._check(toggle && !toggle.enabled && ShellSettings.updatesWidget === checked,
                    "a departing settings section rejects changes from its retained controls")
                MenuState.setSettingsSection("theme")
                MenuState.setSettingsSection("media")
                root._check(exit && exits === 1,
                    "successive settings selections share one exit instead of restarting its fade")
                // Return to the retained body before continuing the page checks.
                MenuState.setSettingsSection("updates")
                root._check(detail.enabled,
                    "returning to the displayed settings section restores its controls")
                root._motionBodyItem = null
                page.active = false
                page.settleVisual(false)
                page.revealReady = false
                page._menuOpenSettled = true
                page.active = true
                interval = Motion.pageIn + 80
                restart()
                break
            }
            case 6:
                root._check(page._awaitingEnter && page.opacity === 0,
                    "a page with a pending body does not spend its fade on empty content")
                page.viewportReady = false
                page.revealReady = true
                root._check(page._awaitingEnter && page.opacity === 0,
                    "a ready page waits for the widening panel to make room for its reveal")
                page.active = false
                page.viewportReady = true
                root._check(!page._awaitingEnter && page.opacity === 0,
                    "body readiness cannot revive a page after another tab was selected")
                page.revealReady = false
                page.active = true
                ShellSettings.reduceMotion = true
                root._check(page.opacity === 1 && !page._awaitingEnter,
                    "reduced motion clears a pending reveal without leaving a page invisible")
                ShellSettings.reduceMotion = false
                {
                    const host = pageLoaderFactory.createObject(root), next = host.item
                    next.active = false
                    next.settleVisual(false)
                    next._menuOpenSettled = true
                    next.active = true
                    root._check(next.revealReady && next.viewportReady && next._awaitingEnter && next.opacity === 0,
                        "a page ready at once still lets the one before it fade first")
                    host.destroy()
                }
                page.active = false
                page.settleVisual(false)
                page.active = true
                page.revealReady = true
                interval = Motion.pageIn + 80
                restart()
                break
            case 7:
                root._check(page.opacity === 1 && page._pageShift === 0
                        && page._pageLift === 0 && !page._awaitingEnter,
                    "a retained page completes its reveal after its body becomes ready")
                root._motionPage.destroy()
                root._motionPage = pageShellFactory.createObject(root, {
                    active: true, powerOpen: false, animateOnCreate: true,
                    revealReady: true, viewportReady: false
                })
                interval = Motion.pageIn + 80
                restart()
                break
            case 8:
                root._check(page.opacity === 0 && page._awaitingEnter,
                    "a newly loaded page also waits for its panel viewport")
                page.active = false
                page.viewportReady = true
                interval = Motion.pageOut + 80
                restart()
                break
            case 9:
                root._check(page.opacity === 0 && !page._awaitingEnter,
                    "a cold page stays hidden when its body finishes after departure")
                MenuState.setSettingsSection("surface")
                MenuState.setSettingsSection("media")
                MenuState.setSettingsSection("workspaces")
                interval = Motion.pageOut + Motion.pageIn + 180
                restart()
                break
            case 10: {
                const settings = root._motionSettings
                const detail = settings.children.find(child => child._bodyGap !== undefined)
                const settled = settings.contentReady && !settings._awaitingSectionEnter
                    && detail._fade === 1 && detail._shift === 0 && detail._lift === 0
                if (root._motionNotYet(settled)) break
                root._check(settled && settings._shownSection === "workspaces"
                        && root._motionSectionSwaps === 1 && detail.enabled,
                    "a rapid settings sequence reveals only its latest destination")
                // the page's turn comes before it is built, as on a slow machine
                settings._awaitingSectionEnter = true
                detail._fade = 0
                settings._show("devices")
                interval = 500
                restart()
                break
            }
            case 11: {
                const settings = root._motionSettings
                const detail = settings.children.find(child => child._bodyGap !== undefined)
                const revealed = settings.contentReady && !settings._awaitingSectionEnter && detail._fade === 1
                if (root._motionNotYet(revealed)) break
                root._check(revealed && settings._shownSection === "devices", "a page that is built after its turn came is still revealed")
                settings._show("workspaces")
                const leaving = settings._body
                settings.active = false
                const kept = !leaving.enabled && leaving.opacity === 1
                settings.active = true
                root._check(kept, "a page on its way out keeps its rows until it has faded")
                const spare = settings._spare
                const was = spare.section
                settings._prepare("media")
                settings._prepare("theme")
                const building = spare.status === Loader.Loading && spare.section !== "theme" && spare.wanted === "theme"
                root._check(building && !spare.settled && spare.opacity === 0,
                    "a page being built is finished before the next is begun, never called off: " + was + " " + spare.section)
                MenuState.settingsPagePressed("media")
                const early = settings._spare.wanted === "media" && settings._shownSection === "workspaces" && settings._spare.opacity === 0
                    && !settings._spare.enabled
                MenuState.settingsPagePressed("")
                root._check(early && settings._spare.wanted === "" && settings._shownSection === "workspaces",
                    "a held row builds its page out of sight, and a row let go elsewhere drops it")
                MenuState.setSettingsSection("clock")
                ShellSettings.reduceMotion = true
                root._check(settings._shownSection === "clock" && detail._fade === 1
                        && detail._shift === 0 && detail._lift === 0,
                    "reduced motion settles an interrupted settings transition at its destination")
                MenuState.close()
                root._motionPage.destroy()
                root._motionSettings.destroy()
                root._motionPage = null
                root._motionSettings = null
                MenuState.setSettingsSection("theme")
                ShellSettings.reduceMotion = root._motionReduceWas
                root._next()
                break
            }
            }
        }
    }
}
