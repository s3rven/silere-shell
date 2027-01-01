pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris as Mp
import Quickshell.Services.SystemTray as St
import "config"
import "config/PixelGeometry.js" as PixelGeometry
import "services/TimeZonePlace.js" as TimeZonePlace
import "services"
import "modules/bar"
import "modules/common"
import "modules/bar/widgets"
import "modules/bar/widgets/workspaces"
import "modules/menu/controls"
import "modules/menu/settings"

// The bar: its widgets, pills, zones, underline, title, tray cells and the pointer over them.
LogicProbe {
    id: root

    checks: [
        root._checkHandledLevels,
        root._checkSwitchKnob,
        root._checkHiddenBarControls,
        root._checkPillTextBaseline,
        root._checkClockSettings,
        root._checkBarSizing,
        root._checkWorkspaceIndicators,
        root._checkAccentPills,
        root._checkSystemWidget,
        root._checkSystemRings,
        root._checkReadingsOutlastFade,
        root._checksControlFillsAndWidgetCatalog,
        root._checksWorkspaceScrollAndMenuWarm,
        root._checksWindowActivationAndMarker,
        root._checksBarPills,
        root._checksUnderline,
        root._checksVisualizerAndRim,
        root._checksWindowTitle,
        root._checkSideMediaMark,
        root._checksMediaWidgetAndTime,
        root._checksBarFrameAndPopups
    ]
    waits: [
        root._startBarLayoutProbe,
        root._startBarBudgetProbe,
        root._startTrayProbe,
        root._startBarPointerProbe,
        root._runClockAnchorCheck
    ]
    settled: root._trayScanDone
        && root._zonePrefixDone
        && root._localArtDone
        && root._launchFailDone
    function _closing(): void {
        root._check(root._trayScanDone, "the tray orphan scan check completes")
        root._check(root._zonePrefixDone, "the time zone prefix check completes")
        root._check(root._localArtDone, "the file copy check completes")
        root._check(root._launchFailDone, "the launch failure check completes")
    }

    property bool _trayScanDone: false
    property bool _zonePrefixDone: false
    property bool _localArtDone: false
    property bool _launchFailDone: false

    QtObject {
        id: pulseTarget
        property real value: 1
    }

    Component { id: fadingRimFactory; FadingRim {} }

    Component {
        id: foldCardFactory
        SettingsCard {
            width: 320
            property alias head: _foldHead
            property alias fold: _foldSection
            property alias tail: _foldTail
            ToggleRow { id: _foldHead; label: "Probe head" }
            CollapsibleSection { id: _foldSection; ToggleRow { id: _foldTail; label: "Probe tail" } }
        }
    }

    Component {
        id: amplePageFactory
        CardColumns {
            width: 864
            property alias card: _ampleCard
            property alias toggle: _ampleToggle
            property alias slider: _ampleSlider
            property alias choice: _ampleChoice
            property alias more: _ampleMore
            property alias rare: _ampleRare
            SettingsCard {
                id: _ampleCard
                title: "Probe section"
                ToggleRow { id: _ampleToggle; label: "Probe switch"; description: "What the switch does" }
                SliderRow { id: _ampleSlider; label: "Probe level"; description: "What the level does" }
                ChoiceChipRow {
                    id: _ampleChoice
                    label: "Probe choice"
                    description: "What the choice does"
                    model: [{ value: 1, label: "One" }, { value: 2, label: "Two" }]
                }
                MoreRows { id: _ampleMore; title: "More probe options"; ToggleRow { id: _ampleRare; label: "Probe rare" } }
            }
        }
    }

    Component { id: springGlideFactory; SpringGlide { target: 0 } }
    Component { id: levelBarFactory; LevelBar { width: 200; height: 40; label: "Probe level"; valueText: "40%"; glyph: "󰕾"; glyphClickable: true; value: 0.4 } }
    Component { id: systemWidgetFactory; SystemWidget {} }
    Component { id: ringGaugeFactory; RingGauge {} }
    Component { id: mediaVisualizerFactory; VisualizerLoader { screen: null; placement: "media"; requested: false; lowPower: false } }
    Component { id: barUnderlineFactory; BarUnderline {} }
    Component { id: barCenterFactory; Item { property bool show: true; implicitWidth: 120; implicitHeight: 24 } }

    Component {
        id: barRightFactory
        Item {
            property bool show: true
            readonly property bool layoutVisible: show
            readonly property bool collapsed: !show
            implicitWidth: 60
            implicitHeight: 24
        }
    }

    Component {
        id: barFlexibleFactory
        Item {
            property bool show: true
            readonly property bool layoutVisible: implicitWidth > 0.5
            property real preferredWidth: 180
            property real layoutWidthLimit: -1
            implicitWidth: layoutWidthLimit >= 0 ? Math.min(preferredWidth, layoutWidthLimit) : preferredWidth
            implicitHeight: 24
        }
    }

    Component {
        id: barPointerFactory
        Window {
            id: fixture
            visible: true
            width: 420; height: 170
            color: Theme.panel
            property alias cell: cell
            property alias pill: hoverPill
            property alias input: inputDriver
            property alias tray: pointerTray
            property alias media: pointerMedia
            property var reports: []
            WorkspaceButton {
                id: cell
                x: 12; y: 20
                wsId: 2; monitorReady: true; active: false; occupied: true
                urgent: false; apps: []; iconSize: 12
                cellWidth: 26; rowHeight: 24; barActive: true
                paging: false; markerCovers: true
                onHoverReported: (id, on) => fixture.reports = fixture.reports.concat(id + ":" + on)
            }
            Pill {
                id: hoverPill
                x: 80; y: 20
                width: implicitWidth; height: 24
                glyph: "V"; text: "42%"; interactive: true
                wheelKey: "probe:hover-pill"
            }
            TrayWidget { id: pointerTray; x: 170; y: 12; height: 48; trayModel: [] }
            MediaWidget { id: pointerMedia; x: 12; y: 110; height: 36; screen: null; layoutWidthLimit: 180 }
            TestCase { id: inputDriver; when: false }
        }
    }

    property var _barPointerWindow: null

    // the clock in a centred zone, the layout where its resize moves its middle least and its anchor most
    Component {
        id: clockAnchorFactory
        Window {
            visible: true
            width: 600; height: 60
            color: Theme.panel
            property alias clock: anchorClock
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                Item { width: 40; height: 20 }
                Clock { id: anchorClock; screen: null }
            }
        }
    }

    property var _clockAnchorWindow: null
    property int _clockAnchorStep: 0
    property bool _clockAnchorReduceWas: false
    property bool _clockAnchorDateWas: false
    Component { id: pillFactory; Pill { visible: true; glyph: "a" } }
    Component { id: detailPillFactory; Pill { glyph: "a"; text: expanded ? "45% · A long detail" : "45%" } }
    Component { id: foldingWidgetFactory; Item { property bool show: true; property bool fading: false; readonly property bool layoutVisible: show || fading; implicitWidth: 20; height: 36 } }
    Component { id: rollingTextFactory; RollingText { visible: true; text: "one" } }
    Component { id: collapsingTextFactory; CollapsingText { animate: false; tabularDigits: true; reserveText: ":00" } }
    Component { id: mediaWidgetFactory; MediaWidget { screen: null; height: 36 } }

    Component {
        id: mediaMarkPlayerFactory
        QtObject {
            readonly property string dbusName: "org.mpris.MediaPlayer2.silere_probe"
            readonly property int playbackState: Mp.MprisPlaybackState.Playing
            readonly property bool isPlaying: true
            readonly property bool canTogglePlaying: true
            readonly property bool canGoNext: false
            readonly property bool canGoPrevious: false
            readonly property bool canSeek: false
            readonly property bool canControl: false
            readonly property bool shuffle: false
            readonly property int loopState: Mp.MprisLoopState.None
            readonly property bool lengthSupported: true
            readonly property bool positionSupported: true
            readonly property real rate: 0
            property real length: 100
            property real position: 25.1
            property string trackTitle: "Probe track"
            signal trackChanged()
        }
    }

    Component { id: volumePillFactory; Volume {} }
    Component { id: microphonePillFactory; MicWidget {} }
    Component { id: updatesWidgetFactory; UpdatesWidget { screen: null } }

    Component {
        id: trayItemFactory
        QtObject {
            property string id: ""
            property string title: ""
            property string tooltipTitle: ""
            property string tooltipDescription: "Probe tooltip"
            property string icon: ""
            property int status: St.Status.Active
            property bool onlyMenu: false
            property bool hasMenu: false
            property QtObject menu: null
            property int activations: 0
            property int wheelDelta: 0
            property int horizontalWheelDelta: 0
            function activate(): void { activations++ }
            function secondaryActivate(): void {}
            function scroll(delta: int, horizontal: bool): void {
                if (horizontal) horizontalWheelDelta += delta
                else wheelDelta += delta
            }
        }
    }

    Component {
        id: trayWidgetFactory
        TrayWidget { trayModel: root._trayProbeItems; height: 36 }
    }

    FileView {
        id: trayIconFixture
        path: ConfigStore.directory + "/tray-probe.svg"
        blockWrites: true
        printErrors: false
    }

    Component { id: pulseLoopFactory; PulseLoop {} }
    Component { id: motionHostFactory; Item { property real v: 0; MotionBehavior on v { NumberAnimation { duration: 2000 } } } }

    Component {
        id: windowTitleFactory
        WindowTitle {
            screen: Quickshell.screens[0] ?? null
            barActive: false
        }
    }

    Component { id: workspaceStripFactory; Workspaces { screen: null } }

    Component {
        id: workspaceSlotModelFactory
        WorkspaceSlotModel {
            monitorName: "DP-1"
            activeId: 1
            effectiveWsCount: 4
            perOutputWorkspaceIds: false
            workspaces: []
        }
    }

    Component {
        id: workspaceAppModelFactory
        WorkspaceAppModel {
            monitorName: "DP-1"
            visibleIdsKey: "1,2"
            visibleIndexById: ({ 1: 0, 2: 1 })
            workspaceToplevels: []
        }
    }

    function _showsText(item, expected: string): bool {
        if (!item || item.visible === false) return false
        if (item.text === expected && item.contentWidth !== undefined) return true
        const children = item.children || []
        for (let i = 0; i < children.length; i++)
            if (root._showsText(children[i], expected)) return true
        return false
    }

    function _checkHiddenBarControls(): void {
        const reduceWas = ShellSettings.reduceMotion
        const clockWas = ShellSettings.barShowClock
        const mediaWas = ShellSettings.barShowMedia
        const shownWas = Media.shown
        const shiftWas = ShellSettings.workspaceShift
        const urgentWas = ShellSettings.wsUrgentPulse
        ShellSettings.reduceMotion = false
        ShellSettings.barShowClock = true
        ShellSettings.barShowMedia = true
        ShellSettings.workspaceShift = true
        ShellSettings.wsUrgentPulse = true
        Media.shown = true
        CalendarState.close()
        const host = Qt.createQmlObject("import QtQuick; Item {}", barFixtureHost)
        const clock = clockFactory.createObject(host)
        const media = mediaWidgetFactory.createObject(host)
        const marker = workspaceMarkerFactory.createObject(host)
        const urgentTick = workspaceUrgentTickFactory.createObject(host, {
            liveId: 2, rowHeight: 24, barActive: true
        })
        const workspace = workspaceButtonFactory.createObject(host, {
            wsId: 2, monitorReady: true, active: false, occupied: false,
            urgent: false, apps: [], iconSize: 12,
            cellWidth: 26, rowHeight: 24, barActive: true,
            paging: false, markerCovers: true
        })
        let switches = 0
        workspace.activateRequested.connect(() => switches++)
        clock.Accessible.pressAction()
        workspace.Accessible.pressAction()
        root._check(CalendarState.open && switches === 1 && media.Accessible.focusable,
            "visible bar widgets expose their accessible actions")
        CalendarState.close()
        clock._datePeek = true
        const clip = root._findTrayNode(media, item => item.preferredMaxW !== undefined)
        clip.opacity = 0.4
        clip._shown = "Previous track"
        workspace.playMarkerPass(0)
        marker.pulse()
        marker.targetX = 80
        root._check(workspace.markerPassActive && media._animatable,
            "visible bar widgets allow their transient motion")
        root._check(marker._travel.running && urgentTick._motionActive,
            "visible workspace markers allow travel and urgency motion")
        host.visible = false
        clock.Accessible.pressAction()
        clock._openCalendar()
        workspace.Accessible.pressAction()
        workspace._activate()
        root._check(!CalendarState.open && !clock._datePeek && !clock.Accessible.focusable,
            "hiding the clock's parent clears date peek and rejects retained calendar actions")
        root._check(switches === 1 && !workspace.Accessible.focusable,
            "hiding the workspace strip rejects retained workspace actions")
        root._check(!workspace.markerPassActive && workspace._markerPassCover === 0,
            "hiding a workspace cell retires its marker hand-off")
        workspace.playMarkerPass(0)
        root._check(!workspace.markerPassActive,
            "a hidden workspace cannot start a new marker hand-off")
        workspace.urgent = true
        const urgentFx = root._findTrayNode(workspace, item => item.motionActive !== undefined)
        root._check(urgentFx && !urgentFx.motionActive,
            "a hidden workspace runs no urgency pulse")
        if (urgentFx) urgentFx.settled = true
        workspace.wsId = 3
        root._check(urgentFx && !urgentFx.settled,
            "a workspace slot paged onto another urgent workspace pulses for it again")
        workspace.wsId = 2
        root._check(!marker._travel.running && marker._glint === -1.15 && marker._tapScale === 1
                && !urgentTick._motionActive && urgentTick._pulse === 1,
            "hiding the workspace strip settles its marker and urgency indicator")
        marker.pulse()
        root._check(!marker._motionAllowed() && marker._tapScale === 1,
            "a hidden workspace marker rejects a retained pulse request")
        root._check(!media.Accessible.focusable && !media._canInteract && !media._animatable
                && clip.opacity === 1 && clip._shown === Media.label,
            "hiding media controls disables input and settles their label transition")
        root._check(!clock._animatable,
            "a hidden clock disables its readout animations")
        host.visible = true
        clock.Accessible.pressAction()
        workspace.Accessible.pressAction()
        root._check(CalendarState.open && switches === 2 && media.Accessible.focusable
                && media._animatable && clock._animatable,
            "revealing the bar restores its controls and motion gates")
        CalendarState.close()
        host.destroy()
        Media.shown = shownWas
        ShellSettings.workspaceShift = shiftWas
        ShellSettings.wsUrgentPulse = urgentWas
        ShellSettings.barShowMedia = mediaWas
        ShellSettings.barShowClock = clockWas
        ShellSettings.reduceMotion = reduceWas
    }

    function _checkBarSizing(): void {
        const scaleWas = ShellSettings.uiScale
        const heightWas = ShellSettings.barHeight
        const motionWas = ShellSettings.reduceMotion
        const helperWas = ShellSettings.mediaWidgetHelper
        ShellSettings.reduceMotion = true
        ShellSettings.mediaWidgetHelper = true
        const media = mediaWidgetFactory.createObject(barFixtureHost)
        for (const scale of [1, 1.25, 1.5]) {
            ShellSettings.uiScale = scale
            root._check(Metrics.sideDetailRoom % 4 === 0 && Metrics.sideDetailRoom >= 360 * Metrics.typeGain
                    && Metrics.sideDetailRoom < 360 * Metrics.typeGain + 4,
                "the side label keeps its room as type grows at " + scale + "x")
            for (const height of [24, 28, 36, 44]) {
                ShellSettings.barHeight = height
                const actualHeight = Metrics.barHeight ?? ShellSettings.barHeight
                root._check(actualHeight >= Metrics.barRowHeight + 4 && actualHeight >= height,
                    "bar height leaves room for its controls at " + scale + "x / " + height + "px")
                root._check(Metrics.popupClearance(8) >= Metrics.barEdgeInset + actualHeight + 8,
                    "popups clear the actual bar height at " + scale + "x / " + height + "px")
            }
            const icon = root._findTrayNode(media, item => item.text === media._playGlyph && item.font !== undefined)
            root._check(icon && icon.parent.width >= Metrics.iconCellFor(icon.font.pixelSize),
                "the media helper keeps a full icon cell at " + scale + "x")
        }
        media.destroy()
        ShellSettings.uiScale = scaleWas
        const positionWas = ShellSettings.barPosition
        ShellSettings.barPosition = "left"
        const pill = pillFactory.createObject(barFixtureHost)
        pill.text = Qt.binding(() => pill.expanded ? "12 updates" : "12")
        pill.sideValue = "12"
        const restHeight = pill.height
        pill.hoverActive = true
        root._check(pill.sideValueShown && pill.sideValueText === "12" && pill.sideDetail === "12 updates"
                && pill.height === restHeight,
            "a widget that names its short reading keeps it, and its side pill's height, under a longer hover label")
        pill.hoverActive = false
        pill.sideValue = Qt.binding(() => pill.text.split(" · ")[0].replace(/%$/, ""))
        pill.text = Qt.binding(() => pill.expanded ? "45%" : "")
        const bare = !pill.sideValueShown, bareHeight = pill.height
        pill.hoverActive = true
        const onCard = !pill.sideValueShown && pill.sideDetail === "45%" && pill.height === bareHeight
        pill.hoverActive = false
        pill.text = "100%"
        root._check(bare && onCard && pill.sideValueShown && pill.sideValueText === "100",
            "a side bar's reading stands under its glyph without its percent sign, and one that waits for the hover moves nothing")
        pill.sideSegments = [{ glyph: "a", value: "16", ring: 0.16 }, { glyph: "b", value: "" }]
        const tall = pill.height
        pill.sideSegments = []
        root._check(tall === pill.height + 2 * pill.pillH + pill._sideValueH,
            "further readings stand under the first down a side bar, each as tall as what it shows")
        const levelRingsWas = ShellSettings.levelRings
        pill.levelValue = 0.4
        ShellSettings.levelRings = false
        const plain = pill.glyphRing
        ShellSettings.levelRings = true
        root._check(plain === -1 && pill.glyphRing === 0.4 && !pill.levelVisible,
            "Level rings draws a pill's level round its glyph in place of the line under it")
        ShellSettings.levelRings = levelRingsWas
        pill.destroy()
        const leftClear = Metrics.barSideClearanceOn(null, false, 0)
        const rightClearOnLeft = Metrics.barSideClearanceOn(null, true, 0)
        const sideTopClear = Metrics.popupClearance(8)
        ShellSettings.barPosition = "right"
        const rightClear = Metrics.barSideClearanceOn(null, true, 0)
        ShellSettings.barPosition = positionWas
        root._check(leftClear === Metrics.barEdgeInset + Metrics.barHeight && rightClearOnLeft === 0
                && rightClear === leftClear && sideTopClear === 8 && !Metrics.barVertical
                && Metrics.barSideClearanceOn(null, true, 0) === 0,
            "a side bar is cleared beside it, on its own side only, and leaves the top edge to popups")
        ShellSettings.barHeight = heightWas
        ShellSettings.reduceMotion = motionWas
        ShellSettings.mediaWidgetHelper = helperWas
    }

    function _checkWorkspaceIndicators(): void {
        const keys = ["reduceMotion", "wsShowNumbers", "wsShowAppIcons", "wsUrgentPulse",
            "valuesOnHover", "uiScale", "barIconSize", "wsActiveMarker"]
        const saved = keys.map(key => ShellSettings[key])
        ShellSettings.reduceMotion = true
        ShellSettings.wsShowNumbers = false
        ShellSettings.wsShowAppIcons = false
        ShellSettings.wsUrgentPulse = false
        const cell = workspaceButtonFactory.createObject(barFixtureHost, {
            wsId: 12, monitorReady: true, active: false, occupied: false,
            urgent: false, apps: [], iconSize: 14,
            cellWidth: 100, rowHeight: 24, barActive: true,
            paging: false, markerCovers: true,
            workspaceName: "Research"
        })
        const dot = root._findTrayNode(cell, item => item.objectName === "workspace-dot")
        const urgent = root._findTrayNode(cell, item => item.objectName === "workspace-urgent-mark")
        root._check(dot && dot.color.a === 0 && dot.children.some(child => child.outlineColor?.a > 0),
            "an empty workspace uses an outlined indicator rather than a dim occupied dot")
        const emptyWidth = dot ? dot.width : 0
        cell.occupied = true
        root._check(dot && dot.color.a > 0 && dot.width > emptyWidth,
            "an occupied workspace has a larger filled indicator")
        ShellSettings.wsShowAppIcons = true
        cell.apps = [{ icon: "", fallback: "F", name: "Firefox", count: 1 }]
        cell.hiddenAppCount = 2
        cell.urgent = true
        root._check(urgent && urgent.visible && cell._pulseOpacity === 1
                && !ShellSettings.wsUrgentPulse,
            "an urgent workspace remains marked with app icons and urgency animation disabled")
        root._check(cell.Accessible.name.indexOf("Research") >= 0
                && cell.Accessible.description.indexOf("Needs attention") >= 0
                && cell.Accessible.description.indexOf("Firefox") >= 0
                && cell.Accessible.description.indexOf("2 more applications") >= 0,
            "workspace accessibility exposes its name, urgency and hidden applications")
        const overflow = root._findTrayNode(cell, item => item.objectName === "workspace-app-overflow")
        root._check(overflow && overflow.visible && overflow.text === "+2" && overflow.width >= overflow.implicitWidth,
            "hidden workspace apps have a readable overflow count")
        const findIcon = () => root._findTrayNode(cell, item => item.objectName === "workspace-app-icon")
        const icon = findIcon()
        cell.apps = [{ icon: "", fallback: "F", name: "Firefox", count: 2 }]
        root._check(icon && icon === findIcon(),
            "a second window of the same app keeps the workspace icon delegate")
        const letter = root._findTrayNode(cell, item => item.objectName === "workspace-app-fallback")
        root._check(letter && letter.visible, "a workspace app with no icon shows its letter")
        cell.apps = [{ icon: "file:///nonexistent/silere-workspace-probe.svg", fallback: "F", name: "Firefox", count: 2 }]
        root._check(icon.status === Image.Loading && letter && !letter.visible,
            "a workspace app icon that is still loading shows no letter in its place")
        cell.apps = [{ icon: "", fallback: "F", name: "Firefox", count: 2 }]
        ShellSettings.wsShowNumbers = true
        const number = root._findTrayNode(cell, item => item.objectName === "workspace-number")
        root._check(number && number.opacity === 1 && icon
                && number.mapToItem(cell, number.width, 0).x < icon.mapToItem(cell, 0, 0).x,
            "workspace numbers stay visible beside icons without requiring a hover")
        cell.hiddenAppCount = 20
        root._check(overflow && overflow.text === "9+",
            "large app overflow counts stay within their reserved cell")
        cell.active = true
        root._check(number && number.opacity === 0 && !cell._showIcons,
            "the Gem and Dot markers cover the active workspace number and icons")
        cell.markerCovers = false
        root._check(number && number.opacity === 1 && cell._showIcons,
            "the Line marker keeps the active workspace number and icons visible")
        const lineIcon = findIcon()
        root._check(lineIcon && lineIcon.mapToItem(cell, 0, lineIcon.height).y + 1
                < cell.rowHeight - Metrics.workspaceLineInset,
            "the active Line marker leaves room under the workspace app icons and their badges")
        cell.active = false
        cell.markerHere = true
        cell.markerCovers = true
        let returnedToNumber = false
        cell.activateRequested.connect(() => { returnedToNumber = true })
        cell._activate()
        root._check(number.opacity === 0 && !cell._showIcons && !cell.Accessible.selected && returnedToNumber,
            "a marker on a named workspace hides the underlying number and icons while a primary click returns to that number")
        cell.markerHere = false
        cell.urgent = false
        root._check(urgent && !urgent.visible,
            "the persistent urgent indicator clears when the workspace no longer needs attention")
        cell.destroy()
        // the first window on an empty workspace: the ring hands over to the icon over a fade, not in one frame
        ShellSettings.reduceMotion = false
        ShellSettings.wsShowNumbers = false
        ShellSettings.wsShowAppIcons = true
        const fadeCell = workspaceButtonFactory.createObject(barFixtureHost, {
            wsId: 13, monitorReady: true, active: false, occupied: false,
            urgent: false, apps: [], iconSize: 14,
            cellWidth: 100, rowHeight: 24, barActive: true,
            paging: false, markerCovers: true, workspaceName: ""
        })
        const fadeDot = root._findTrayNode(fadeCell, item => item.objectName === "workspace-dot")
        const ringShown = fadeDot && fadeDot.visible && fadeCell._iconsIn === 0
        fadeCell.occupied = true
        fadeCell.apps = [{ icon: "", fallback: "K", name: "Kitty", count: 1 }]
        root._check(ringShown && fadeDot.visible && fadeCell._iconsIn < 0.5,
            "a workspace's first app icon fades in over its ring instead of replacing it in one frame")
        fadeCell.destroy()
        ShellSettings.reduceMotion = true
        const strip = workspaceStripFactory.createObject(barFixtureHost)
        ShellSettings.wsShowNumbers = true
        for (const scale of [1, 1.5]) {
            ShellSettings.uiScale = scale
            const measure = Qt.createQmlObject('import QtQuick; TextMetrics {}', root)
            measure.font.family = Settings.font
            measure.font.pixelSize = Settings.fontLabel
            measure.text = "1000000"
            root._check(strip._btnW(1000000) >= Math.ceil(measure.advanceWidth * 1.12) + 10,
                "long workspace numbers fit their cells at " + scale + "x")
            ShellSettings.barIconSize = 20
            ShellSettings.wsActiveMarker = "dot"
            const coveredRoom = strip._iconSz <= strip.btnH - 4
            ShellSettings.wsActiveMarker = "bar"
            root._check(coveredRoom && strip._iconSz <= strip.btnH - (Metrics.workspaceLineInset + 3),
                "large workspace icons leave room for state indicators and the Line marker at " + scale + "x")
            measure.destroy()
        }
        strip._pendingId = 2
        const roomy = strip._idCap === 0 || strip._idCap >= 3
        root._check(!roomy || (strip._scrollTarget(-1) === 3 && strip._scrollTarget(1) === 1),
            "a wheel notch before the compositor answers counts on from the workspace already asked for")
        strip.activate(3)
        const queuedReversal = strip._queuedId === 3 && strip._pendingId === 2
        strip.activate(1)
        const queuedLatest = strip._queuedId === 1 && (!roomy || strip._scrollTarget(-1) === 2)
        strip.activate(2)
        root._check(queuedReversal && queuedLatest && strip._queuedId === 0 && strip._pendingId === 2,
            "notches before the compositor answers wait as one target, and a notch back to the one asked for is kept")
        strip._queuedId = 3
        strip._settlePending()
        root._check(strip._pendingId === 0 && strip._queuedId === 0,
            "the queued workspace goes once the one asked for lands or expires")
        strip._displayIds = [1, 2, 3, 4, 5]
        strip._pendingId = 5
        const spinStops = strip._idCap > 0 || strip._scrollTarget(-3) === 5
        strip._pendingId = 2
        root._check(spinStops && (strip._idCap > 0 || strip._scrollTarget(-2) === 4),
            "a workspace spin stops at the page's last workspace when none past it has windows")
        const urgentTops = [
            { ref: "0xa", wsId: 3, wsName: "3", output: "eDP-1" },
            { ref: "0xb", wsId: -1338, wsName: "special:scratch", output: "eDP-1" },
            { ref: "0xc", wsId: 13, wsName: "13", output: "DP-1" },
            { ref: "0xd", wsId: -1338, wsName: "chat", output: "eDP-1" }]
        root._check(strip.urgentWindowAmong(["0xa"], urgentTops, ["DP-1"]) === null
                && strip.urgentWindowAmong(["0xa", "0xb"], urgentTops, ["DP-1"]) === urgentTops[1]
                && strip.urgentWindowAmong(["0xc"], urgentTops, ["DP-1"]) === urgentTops[2]
                && strip.urgentWindowAmong(["0xd"], urgentTops, []) === urgentTops[3]
                && strip.urgentWindowAmong(["0xc"], urgentTops, []) === null,
            "the urgent tick looks past the strip only to a scratchpad, a named workspace or a monitor with no bar")
        strip._pendingId = 0
        strip.destroy()
        const tick = workspaceUrgentTickFactory.createObject(barFixtureHost, {
            liveId: 17, rowHeight: 24, barActive: true, before: true
        })
        root._check(tick.Accessible.description.indexOf("Before") >= 0 && tick.width >= 24,
            "an urgent workspace outside the page has a full-size directional target")
        tick.before = false
        root._check(tick.Accessible.description.indexOf("After") >= 0,
            "the urgent target follows its side of the current page")
        tick.destroy()
        {
            const highlightWas = ShellSettings.barHoverHighlight, pulseWas = ShellSettings.wsUrgentPulse
            ShellSettings.wsUrgentPulse = false
            const host = keyboardFixtureFactory.createObject(root)
            const hovered = workspaceUrgentTickFactory.createObject(host.contentItem, {
                liveId: 4, rowHeight: 24, barActive: true, x: 200, y: 300
            })
            const label = root._findTrayNode(hovered, item => item.text !== undefined && item._hot !== undefined)
            host.requestActivate()
            ShellSettings.barHoverHighlight = false
            host.input.mouseMove(hovered, hovered.width / 2, hovered.height / 2)
            const quiet = label && label.opacity === 0.9 && label.scale === 1
            ShellSettings.barHoverHighlight = true
            root._check(quiet && label._hot && label.opacity === 1,
                "an urgent workspace tick brightens under the pointer only with hover highlights on")
            hovered.destroy()
            host.destroy()
            ShellSettings.barHoverHighlight = highlightWas
            ShellSettings.wsUrgentPulse = pulseWas
        }
        for (let i = 0; i < keys.length; i++) ShellSettings[keys[i]] = saved[i]
    }

    function _checkAccentPills(): void {
        const was = ShellSettings.barAccentPills
        // a see-through bar and a dark accent, so the mark, the label and the menu's accent are three colours
        const themeKeys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent", "barOpacity"]
        const themeWas = themeKeys.map(key => ShellSettings[key])
        ShellSettings.reduceMotion = true
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = false
        ShellSettings.neutralAccent = "#23509a"
        ShellSettings.barOpacity = 0.58
        const pill = pillFactory.createObject(root, { text: "48%" })
        ShellSettings.barAccentPills = false
        root._check(Qt.colorEqual(pill._hoverGlyphColor, Theme.barText),
            "bar icons rest at the neutral text colour by default")
        ShellSettings.barAccentPills = true
        root._check(Qt.colorEqual(pill._hoverGlyphColor, Theme.barAccentMark)
                && !Qt.colorEqual(Theme.barAccentMark, Theme.barAccent)
                && Qt.colorEqual(pill.levelColor, Theme.barAccentMark)
                && Qt.colorEqual(pill.textColor, Theme.barSubtext),
            "accent widget icons tint the glyph and leave the text alone")
        pill.glyphColor = Theme.subtext
        const inactive = Qt.colorEqual(pill._hoverGlyphColor, Theme.subtext)
        pill.glyphColor = Theme.warning
        const warning = Qt.colorEqual(pill._hoverGlyphColor, Theme.warning)
        pill.glyphColor = Theme.error
        root._check(inactive && warning && Qt.colorEqual(pill._hoverGlyphColor, Theme.error),
            "accent widget icons keep inactive, warning and error glyphs meaningful")
        pill.destroy()
        ShellSettings.barAccentPills = was
        for (let i = themeKeys.length - 1; i >= 0; i--) ShellSettings[themeKeys[i]] = themeWas[i]
    }

    function _checkSystemWidget(): void {
        const was = {
            show: ShellSettings.barShowSystem, cpu: ShellSettings.systemShowCpu,
            mem: ShellSettings.systemShowMemory, temp: ShellSettings.systemShowTemp,
            ready: SysInfo.cpuReady, pct: SysInfo.cpuPct, high: SysInfo.cpuHigh,
            busy: SysInfo._cpuBusySamples, active: SysInfo._active,
            cpuTotal: SysInfo._lastCpuTotal, cpuIdle: SysInfo._lastCpuIdle,
            total: SysInfo.memTotalKb, avail: SysInfo.memAvailKb,
            hoverValues: ShellSettings.valuesOnHover, rings: ShellSettings.systemRings
        }
        ShellSettings.valuesOnHover = false
        // off, so SysInfo stays inactive and keeps the readings written here
        ShellSettings.barShowSystem = false
        ShellSettings.systemShowCpu = true
        ShellSettings.systemShowMemory = true
        ShellSettings.systemShowTemp = false
        // the readings below are the text style's
        ShellSettings.systemRings = false
        SysInfo.cpuReady = true
        SysInfo.cpuPct = 0.14
        SysInfo.cpuHigh = false
        SysInfo._cpuBusySamples = 0
        SysInfo.memTotalKb = 32 * 1048576
        SysInfo.memAvailKb = 32 * 1048576 * 0.68
        const w = systemWidgetFactory.createObject(barFixtureHost)
        const wRow = w.children.find(item => typeof item.forceLayout === "function")
        root._check(w.text === "14%" && w.glyph === "󰍛" && w.severity === 0
                && w.segments.length === 1 && w.segments[0].glyph === "󰘚" && w.segments[0].text === "32%"
                && w._parts[1].detail === "10 GB of 32 GB",
            "the system monitor reads CPU then memory, each beside its own glyph, with the amounts on hover")
        root._check(w.reserveText === "00%" && w.segments[0].reserve === "00%",
            "the monitor reserves two digits per reading so ticking values keep its width")
        wRow.forceLayout()
        const twoDigitW = w.rowWidth
        SysInfo.cpuPct = 0.06
        wRow.forceLayout()
        root._check(w.text === "6%" && w.rowWidth === twoDigitW && twoDigitW > 0,
            "a one-digit reading fills its reserve and keeps to its own glyph")
        SysInfo._active = true
        SysInfo._clearCpuSample()
        SysInfo._applyCpuStat("cpu 100 0 0 100 0 0 0 0\n")
        SysInfo._applyCpuStat("cpu 200 0 0 100 0 0 0 0\n")
        const single = w.severity === 0
        SysInfo._applyCpuStat("cpu 300 0 0 100 0 0 0 0\n")
        const rose = w.severity === 1
        const second = systemWidgetFactory.createObject(barFixtureHost)
        root._check(single && rose && SysInfo.cpuPct === 1 && second.severity === 1,
            "identical 100% CPU samples warn on every monitor, including a newly created widget")
        second.destroy()
        SysInfo._applyCpuStat("cpu 380 0 0 120 0 0 0 0\n")
        const held = w.severity === 1
        SysInfo._applyCpuStat("cpu 440 0 0 160 0 0 0 0\n")
        root._check(held && w.severity === 0,
            "the CPU warning holds as load eases and lets go only well below its entry threshold")
        SysInfo._applyCpuStat("cpu 540 0 0 160 0 0 0 0\n")
        SysInfo._applyCpuStat("cpu 620 0 0 180 0 0 0 0\n")
        SysInfo._applyCpuStat("cpu 720 0 0 180 0 0 0 0\n")
        root._check(w.severity === 0,
            "separate CPU spikes do not count as consecutive busy samples")
        SysInfo._applyCpuStat("cpu 820 0 0 180 0 0 0 0\n")
        SysInfo._applyCpuStat("cpu broken\n")
        root._check(!SysInfo.cpuHigh && SysInfo._cpuBusySamples === 0 && w.severity === 0,
            "a failed CPU read clears both the warning and its sample count")
        SysInfo._active = was.active
        SysInfo.memAvailKb = 32 * 1048576 * 0.24
        const memWarned = w.severity === 1
        SysInfo.memAvailKb = 32 * 1048576 * 0.26
        const memHeld = w.severity === 1
        SysInfo.memAvailKb = 32 * 1048576 * 0.29
        root._check(memWarned && memHeld && w.severity === 0
                && SysInfo.usageLevel(0.88, 2) === 2 && SysInfo.usageLevel(0.86, 2) === 1
                && SysInfo.usageLevel(0.74, 0) === 0 && SysInfo.usageLevel(0.95, 0) === 2,
            "the memory warning lets go only three points under its line, so a reading on it does not blink")
        const gb = 1048576
        root._check(SysInfo.diskLevelFor(0.91, 90 * gb, 1000 * gb, 0) === 1 && SysInfo.diskLevelFor(0.88, 120 * gb, 1000 * gb, 1) === 1
                && SysInfo.diskLevelFor(0.88, 120 * gb, 1000 * gb, 0) === 0 && SysInfo.diskLevelFor(0.999, 1 * gb, 1000 * gb, 1) === 2
                && SysInfo.diskLevelFor(0.96, 0.8 * gb, 20 * gb, 0) === 2 && SysInfo.diskLevelFor(0.93, 1.4 * gb, 20 * gb, 0) === 1,
            "Disk turns amber past 90% and red only where the low-disk alert speaks")
        SysInfo.cpuReady = true
        SysInfo.cpuPct = 0.14
        SysInfo.memAvailKb = 32 * 1048576 * 0.03
        root._check(w.severity === 2 && Qt.colorEqual(w.segments[0].color, Theme.error)
                && Qt.colorEqual(w.glyphColor, Theme.barText),
            "nearly full memory turns its own glyph red, not the CPU's")
        ShellSettings.systemShowCpu = false
        root._check(w.glyph === "󰘚" && w.text === "97%",
            "with CPU off the monitor leads with memory")
        SysInfo.cpuReady = false
        ShellSettings.systemShowCpu = true
        root._check(w.text.startsWith("—") && w.severity === 2,
            "a CPU reading not yet sampled shows a dash rather than a stale value")
        ShellSettings.valuesOnHover = true
        root._check(w.text === "" && w.glyph === "󰍛" && w.segments.length === 0
                && Qt.colorEqual(w.glyphColor, Theme.error),
            "with values on hover the monitor rests as its glyph, still tinted")

        const topWas = { shown: SysInfo.topShown, name: SysInfo.topName, pid: SysInfo.topPid,
            samples: SysInfo._topSamples, last: SysInfo._topLast, active: SysInfo._active }
        const procLine = (pid, name, utime, stime, started = 1) => pid + " (" + name + ") R 1 " + pid + " " + pid
            + " 0 -1 0 0 0 0 0 " + utime + " " + stime + " 0 0 20 0 1 0 " + started + " 0 0"
        const statAt = (user, idle, procs) => ["cpu " + user + " 0 0 " + idle + " 0 0 0 0",
            "cpu0 " + user / 2 + " 0 0 " + idle / 2 + " 0 0 0 0", "cpu1 " + user / 2 + " 0 0 " + idle / 2 + " 0 0 0 0",
            "intr 1 2 3"].concat(procs).join("\n") + "\n"
        const firstTop = SysInfo.processSample(statAt(1000, 1000,
            [procLine(41, "ffmpeg", 100, 20), procLine(42, "Web Content (2)", 50, 10), procLine(43, "make", 5, 5)]))
        const secondTop = SysInfo.processSample(statAt(1300, 1100,
            [procLine(41, "ffmpeg", 250, 50), procLine(42, "Web Content (2)", 90, 20), procLine(43, "make", 400, 5, 2)]))
        const thirdTop = SysInfo.processSample(statAt(1600, 1200,
            [procLine(41, "ffmpeg", 400, 80), procLine(42, "Web Content (2)", 100, 20)]))
        const busiestTop = SysInfo.busiestProcess(firstTop, secondTop)
        root._check(firstTop.cpus === 2 && firstTop.processes["42"].name === "Web Content (2)"
                && firstTop.processes["41"].ticks === 120
                && busiestTop !== null && busiestTop.pid === 41 && busiestTop.name === "ffmpeg"
                && Math.abs(busiestTop.share - 0.45) < 1e-9 && Math.abs(busiestTop.cores - 0.9) < 1e-9
                && busiestTop.load === 0.75
                && SysInfo.busiestProcess(null, secondTop) === null && SysInfo.busiestProcess(secondTop, firstTop) === null,
            "a process with a reused PID and the same name cannot inherit the old process's CPU sample")
        const renamedTop = SysInfo.processSample(statAt(1300, 1100, [procLine(41, "encoder", 250, 50)]))
        root._check(SysInfo.busiestProcess(firstTop, renamedTop)?.name === "encoder"
                && SysInfo.busiestProcess(firstTop, Object.assign({}, secondTop, { cpus: 1 })) === null
                && SysInfo.busiestProcess(firstTop, Object.assign({}, secondTop, { idle: 999 })) === null,
            "process renames preserve identity and changes in CPU accounting discard the interval")
        const oddTop = SysInfo.processSample(statAt(10, 10, [procLine(77, "a) b (c", 11, 12),
            procLine(79, "z", "", 13), procLine(80, "w", 11, 12, "broken"),
            "81 (cut) R 1 2 3 4 5 6 7 8 9 10 11\nabc (q) R 1\n82 (nope R 1 2"]))
        root._check(oddTop.processes["77"]?.name === "a) b (c" && oddTop.processes["77"].ticks === 23
                && Object.keys(oddTop.processes).length === 1 && oddTop.total === 20
                && SysInfo.processSample("cpu 1 0 broken 10 0 0 0 0\n" + procLine(77, "a", 11, 12)) === null,
            "the CPU sampler handles parentheses in names and rejects missing or malformed counters")
        const sharing = SysInfo.processSample(statAt(10, 10, [procLine(77, "web", 11, 12).replace(/0$/, "390"), procLine(78, "web", 1, 1).replace(/0$/, "300"),
            "/proc/77/statm:9000 500 400 30 0 200 0", "/proc/99/statm:9 5 4 3 0 2 0"]))
        root._check(sharing.processes["77"].rss === 100 && sharing.processes["78"].rss === 300
                && Object.keys(sharing.processes).length === 2,
            "pages a process shares with others are left out of its memory, whatever stat's rough total says; one gone before the second read keeps its row")
        const exited = SysInfo.processSample(statAt(10, 10, [procLine(77, "left", 11, 12).replace(") R ", ") Z "),
            procLine(78, "Zed", 1, 1)]))
        root._check(Object.keys(exited.processes).join() === "78",
            "a process that has exited and waits for its parent is not counted")
        const nul = "\u0000"
        root._check(SysInfo.commandName("node" + nul + "/app/node_modules/.bin/next" + nul + "dev" + nul, "node-MainThread") === "next"
                && SysInfo.commandName("/opt/zen-browser-bin/zen-bin -contentproc -isForBrowser" + nul, "Isolated Web Co") === "zen-bin"
                && SysInfo.commandName("/usr/lib/xdg-desktop-portal-hyprland" + nul, "xdg-desktop-por") === "xdg-desktop-portal-hyprland"
                && SysInfo.commandName("/usr/bin/bash" + nul + "/home/u/build.sh" + nul, "bash") === "build.sh"
                && SysInfo.commandName("/usr/bin/python3" + nul + "-m" + nul + "http.server" + nul, "python3") === "http.server"
                && SysInfo.commandName("python3" + nul + "-c" + nul + "import time" + nul, "python3") === "python3"
                && SysInfo.commandName("node" + nul + "--inspect" + nul + "/app/server.js" + nul, "node-MainThread") === "server.js"
                && SysInfo.commandName("Z:\\games\\SomeGame\\Bin64\\SomeLongGame.x64.exe" + nul, "SomeLongGame.x6")
                    === "SomeLongGame.x64.exe"
                && SysInfo.commandName("/opt/wine/drive_c/App/App.exe" + nul + "-flag" + nul, "Main") === "App.exe"
                && SysInfo.commandName("Z:\\apps\\Tool.exe" + nul + "--flag" + nul, "Main") === "Tool.exe",
            "a cut, renamed-thread or interpreter process name gives way to the program its command line names")
        root._check(SysInfo.commandName("/home/u/.steam/ubuntu12_64/exe" + nul + "-x" + nul, "steamwebhelper") === "steamwebhelper"
                && SysInfo.commandName("sshd: user@pts/0" + nul, "sshd") === "sshd"
                && SysInfo.commandName("", "kworker/0:1") === "kworker/0:1"
                && SysInfo.commandName("/games/Some Game/game.x86_64" + nul, "game.x86_64_lon") === "game.x86_64_lon"
                && SysInfo.commandName("-bash" + nul, "bash") === "bash" && SysInfo.commandName("-sh" + nul, "sh") === "sh",
            "a whole process name, a written title, a kernel thread, a login shell and a lone path with a space keep the kernel's name")
        const parentLine = (pid, name, ppid) => pid + " (" + name + ") S " + ppid + " " + pid + " " + pid
            + " 0 -1 0 0 0 0 0 1 1 0 0 20 0 1 0 1 0 0"
        const family = SysInfo.processSample(statAt(10, 10, [parentLine(100, "firefox", 1), parentLine(101, "Isolated Web Co", 100),
            parentLine(200, "kitty", 1), parentLine(201, "fish", 200), parentLine(202, "cc1plus", 201),
            parentLine(300, "game.exe", 299), parentLine(400, "loop", 400)])).processes
        const familyWindows = [{ pid: 100, appId: "firefox" }, { pid: 200, appId: "kitty" }, { pid: 300, appId: "steam_app_1" },
            { pid: 400, appId: "" }, { pid: -1, appId: "ghost" }]
        root._check(family["101"].ppid === "100" && firstTop.processes["42"].ppid === "1"
                && SysInfo.windowApp(family, 101, "firefox", familyWindows) === "firefox"
                && SysInfo.windowApp(family, 100, "", familyWindows) === "firefox"
                && SysInfo.windowApp(family, 300, "game.exe", familyWindows) === "steam_app_1",
            "a busy process is named by the app whose window it owns, or by a window of the same program above it")
        root._check(SysInfo.windowApp(family, 202, "cc1plus", familyWindows) === ""
                && SysInfo.windowApp(family, 201, "fish", familyWindows) === ""
                && SysInfo.windowApp(family, 101, "", familyWindows) === ""
                && SysInfo.windowApp(family, 400, "loop", familyWindows) === ""
                && SysInfo.windowApp(family, 101, "firefox", []) === "" && SysInfo.windowApp(null, 101, "firefox", familyWindows) === ""
                && SysInfo.windowApp(family, 999, "x", familyWindows) === "",
            "a program run in a terminal keeps its own name, as does a process its parent chain cannot tie to a window")
        const played = [{ pid: 1, appId: "kitty", title: "fish" }, { pid: 300, appId: "steam_app_0", title: " Lab\nGame " }]
        root._check(SysInfo.appNamed("steam_app_0", played) === "Lab Game" && SysInfo.appNamed("steam_app_0", []) === ""
                && SysInfo.appNamed("", played) === "",
            "a Proton game is listed by its window's title, not by its engine's main thread")
        const heavyTop = { cores: 0.9 }, easingTop = { cores: 0.7 }, lightTop = { cores: 0.2 }
        root._check([SysInfo.topSamplesAfter(heavyTop, 0.1, 0), SysInfo.topSamplesAfter(heavyTop, 0.1, 1),
                SysInfo.topSamplesAfter(easingTop, 0.1, 2), SysInfo.topSamplesAfter(lightTop, 0.1, 2),
                SysInfo.topSamplesAfter(lightTop, 0.6, 0), SysInfo.topSamplesAfter(easingTop, 0.1, 1),
                SysInfo.topSamplesAfter(null, 0.9, 2)].join() === "1,2,2,0,1,0,0",
            "a busy machine or a process holding a core is named after two samples and let go under a lower line")
        root._check(!SysInfo.topPossible(true, 0.03, 16) && SysInfo.topPossible(true, 0.04, 16)
                && SysInfo.topPossible(true, 0.35, 1) && !SysInfo.topPossible(true, 0.34, 1)
                && SysInfo.topPossible(true, 0.3, 2) && !SysInfo.topPossible(false, 0.9, 16)
                && !SysInfo.topPossible(true, 0, 0),
            "the process table is worth reading only while the machine uses at least 0.6 of a core or 35% of itself")
        SysInfo.cpuReady = true
        SysInfo.cpuPct = 0.62
        SysInfo._topLast = null
        SysInfo._topSamples = 0
        SysInfo._applyTop(firstTop)
        SysInfo._applyTop(secondTop)
        const topNotYet = !SysInfo.topShown && w._parts[0].detail === "62%"
        SysInfo._applyTop(thirdTop)
        root._check(topNotYet && SysInfo.topShown && SysInfo.topName === "ffmpeg" && SysInfo.topPid === 41
                && w._parts[0].detail === "62% · ffmpeg" && w._parts[0].value === "62%"
                && w.sideDetail.includes("62% · ffmpeg")
                && w._parts[0].spoken === "CPU 62%, most by ffmpeg",
            "the monitor's hover names the busiest process while the CPU is busy")
        const topOwner = ({})
        SysInfo._active = false
        SysInfo.requestTopProcess(topOwner, true)
        const topQuietOff = !SysInfo._topWanted && SysInfo.topShown
        SysInfo._active = true
        const topWantedOn = SysInfo._topWanted
        SysInfo.requestTopProcess(topOwner, false)
        // held while the page that asked fades out, then forgotten
        const topHeld = !SysInfo._topWanted && SysInfo.topShown && SysInfo._topRelease.running
        SysInfo._topRelease.stop()
        SysInfo._topRelease.triggered()
        root._check(topQuietOff && topWantedOn && topHeld && !SysInfo._topWanted && !SysInfo.topShown
                && SysInfo.topName === "" && w._parts[0].detail === "62%",
            "the busiest process is read only while a view asks for it, and forgotten once that view has faded out")
        const cpuCountWas = SysInfo._cpuCount
        SysInfo._cpuCount = 16
        SysInfo.requestTopProcess(topOwner, true)
        const busyStarts = SysInfo._topWanted && SysInfo._topPrime.running
        SysInfo._topLast = thirdTop
        SysInfo._topSamples = 2
        SysInfo.topShown = true
        SysInfo.topName = "ffmpeg"
        SysInfo.cpuPct = 0.02
        const idleDrops = !SysInfo._topPossible && !SysInfo._topPrime.running && SysInfo._topLast === null
            && !SysInfo.topShown && SysInfo.topName === ""
        const idleSkips = !SysInfo._sampleTop()
        SysInfo.cpuPct = 0.06
        const busyResumes = SysInfo._topPossible && SysInfo._topPrime.running
        SysInfo.requestTopProcess(topOwner, false)
        SysInfo._topRelease.stop()
        SysInfo._topRelease.triggered()
        SysInfo.cpuPct = 0.62
        SysInfo._cpuCount = cpuCountWas
        root._check(busyStarts && idleDrops && idleSkips && busyResumes && !SysInfo._topPrime.running,
            "an idle machine reads no process table for an open Home or hover, and a busy one starts again at once")
        SysInfo._topLast = thirdTop
        SysInfo._topSamples = 2
        SysInfo._applyTop(SysInfo.processSample(statAt(1620, 1580, [procLine(41, "ffmpeg", 410, 80)])))
        root._check(!SysInfo.topShown && w._parts[0].detail === "62%",
            "a busy bar percentage from a different interval cannot keep the busiest process shown")
        SysInfo.topName = "cc1plus"
        SysInfo.topPid = 48211
        w._minW = 999
        SysInfo.topShown = true
        const heldOnArrival = w._minW
        w._minW = 999
        SysInfo.topPid = 48212
        const heldOnSwap = w._minW
        SysInfo.topShown = false
        root._check(heldOnArrival === 0 && heldOnSwap === 999 && w._minW === 0,
            "the busiest process coming or going lets the monitor's width go at once; another taking its place is held")
        SysInfo._active = topWas.active
        SysInfo.topShown = topWas.shown
        SysInfo.topName = topWas.name
        SysInfo.topPid = topWas.pid
        SysInfo._topSamples = topWas.samples
        SysInfo._topLast = topWas.last
        w.destroy()
        ShellSettings.valuesOnHover = was.hoverValues
        ShellSettings.systemRings = was.rings
        ShellSettings.barShowSystem = was.show
        ShellSettings.systemShowCpu = was.cpu
        ShellSettings.systemShowMemory = was.mem
        ShellSettings.systemShowTemp = was.temp
        SysInfo.cpuReady = was.ready
        SysInfo.cpuPct = was.pct
        SysInfo.cpuHigh = was.high
        SysInfo._cpuBusySamples = was.busy
        SysInfo._lastCpuTotal = was.cpuTotal
        SysInfo._lastCpuIdle = was.cpuIdle
        SysInfo.memTotalKb = was.total
        SysInfo.memAvailKb = was.avail
    }

    function _checkSystemRings(): void {
        const was = {
            show: ShellSettings.barShowSystem, cpu: ShellSettings.systemShowCpu, mem: ShellSettings.systemShowMemory,
            temp: ShellSettings.systemShowTemp, rings: ShellSettings.systemRings, hoverValues: ShellSettings.valuesOnHover,
            ready: SysInfo.cpuReady, pct: SysInfo.cpuPct, high: SysInfo.cpuHigh, busy: SysInfo._cpuBusySamples,
            total: SysInfo.memTotalKb, avail: SysInfo.memAvailKb
        }
        // off, so SysInfo stays inactive and keeps the readings written here
        ShellSettings.barShowSystem = false
        ShellSettings.systemShowCpu = true
        ShellSettings.systemShowMemory = true
        ShellSettings.systemShowTemp = false
        ShellSettings.valuesOnHover = false
        ShellSettings.systemRings = false
        SysInfo.cpuReady = true
        SysInfo.cpuPct = 0.14
        SysInfo.cpuHigh = false
        SysInfo._cpuBusySamples = 0
        SysInfo.memTotalKb = 32 * 1048576
        SysInfo.memAvailKb = 32 * 1048576 * 0.68
        const w = systemWidgetFactory.createObject(barFixtureHost)
        root._check(w.glyphRing === -1 && w.segments.length === 1 && w.segments[0].ring === -1,
            "the system monitor draws no rings unless its style asks for them")
        ShellSettings.systemRings = true
        root._check(Math.abs(w.glyphRing - 0.14) < 1e-9 && Math.abs(w.segments[0].ring - 0.32) < 1e-9
                && w.text === "14%" && w.segments[0].text === "32%"
                && Qt.colorEqual(w.glyphRingColor, Theme.barAccentMark),
            "rings fill to each reading beside its number, in the bar's accent")
        ShellSettings.valuesOnHover = true
        root._check(w.text === "" && w.segments.length === 1 && w.segments[0].text === ""
                && w.segments[0].reserve === "" && w.segments[0].ring > 0.3,
            "with values on hover every reading keeps its ring on the bar, and no hidden number holds room")
        ShellSettings.valuesOnHover = false
        SysInfo.memAvailKb = 32 * 1048576 * 0.03
        root._check(Qt.colorEqual(w.segments[0].ringColor, Theme.barError)
                && Qt.colorEqual(w.glyphRingColor, Theme.barAccentMark),
            "nearly full memory turns its own ring red and leaves the CPU's in the accent")
        const positionWas = ShellSettings.barPosition
        ShellSettings.barPosition = "right"
        root._check(w.segments.length === 0 && w.glyphRing >= 0 && Qt.colorEqual(w.glyphColor, Theme.barText)
                && Qt.colorEqual(w.sideSegments[0].color, Theme.barError) && w.sideSegments[0].value === "97"
                && w.sideRows.some(row => row.name === "Memory" && row.value.startsWith("97%")),
            "down a side bar nearly full memory warns on its own ring, beside a quiet CPU's")
        ShellSettings.valuesOnHover = true
        const ringsAlone = w.sideSegments.length > 0 && w.sideSegments.every(cell => cell.value === "")
        const ringsWas = ShellSettings.systemRings
        ShellSettings.systemRings = false
        root._check(ringsAlone && w.sideSegments.length === 0 && Qt.colorEqual(w.glyphColor, Theme.barError),
            "without rings or numbers one glyph is left on a side bar, and warns for every reading")
        ShellSettings.systemRings = ringsWas
        ShellSettings.valuesOnHover = false
        ShellSettings.barPosition = positionWas
        SysInfo.cpuReady = false
        root._check(w.glyphRing === 0 && w.text === "—" && Qt.colorEqual(w.glyphColor, Theme.barSubtext)
                && w.accessibleName.includes("CPU usage unavailable"),
            "an unsampled CPU has a muted glyph and an unavailable reading")
        const tempWas = [CpuTemp.temp, CpuTemp.reading, CpuTemp._probeComplete]
        CpuTemp._probeComplete = false
        CpuTemp.temp = 0
        CpuTemp.reading = 0
        ShellSettings.systemShowTemp = true
        const tempWithoutReading = w._parts[2]
        CpuTemp.reading = 65
        CpuTemp.temp = 65
        root._check(tempWithoutReading.detail === "—" && !tempWithoutReading.ready
                && tempWithoutReading.spoken === "CPU temperature unavailable"
                && w._parts[2].detail === "65°C" && w._parts[2].spoken === "CPU temperature 65 degrees Celsius",
            "the temperature unit appears only with a reading, which screen readers hear in degrees Celsius")
        ShellSettings.barShowSystem = true
        w.hoverActive = true
        const wideMemory = w.segments[0].text
        const reserved = 2 * w.horizontalPadding + 3 * (w.ringSize + w._gap)
            + 2 * (w._gap + Math.round(w._gap / 2))
        w.layoutWidthBudget = reserved + 12 * Settings.fontSize
        root._check(wideMemory.includes("of 32 GB") && w.segments[0].text === "97%"
                && w.Accessible.name.includes(wideMemory) && w.rowWidth + 2 * w.horizontalPadding <= w.layoutWidthBudget,
            "a narrow system monitor uses short readings within its budget and keeps full memory detail for accessibility")
        w.layoutWidthBudget = reserved - 2 * w._gap + w._readoutWidth("00%")
        root._check(w.text === "—" && w.segments.every(part => part.text === "" && part.ring >= 0),
            "a crowded system monitor keeps a complete reading and the other rings when only one number fits")
        w.layoutWidthBudget = -1
        root._check(w.segments[0].text === wideMemory,
            "returning space restores the system monitor's hover details")
        const largeTypeWas = ShellSettings.uiScale
        const swapWas = [SysInfo.swapTotalKb, SysInfo.swapUsedKb, SysInfo._memStalled]
        ShellSettings.uiScale = 1
        w.compact = false
        const usualDetailWidth = w.segments[0].maxTextWidth
        SysInfo.swapTotalKb = 16 * 1048576
        SysInfo.swapUsedKb = 8 * 1048576
        SysInfo._memStalled = true
        ShellSettings.uiScale = 1.5
        root._check(w.segments[0].text.includes("swap") && w.segments[0].maxTextWidth > usualDetailWidth,
            "with room to spare, the bar still shows swap detail at the largest text size")
        ShellSettings.uiScale = largeTypeWas
        SysInfo.swapTotalKb = swapWas[0]
        SysInfo.swapUsedKb = swapWas[1]
        SysInfo._memStalled = swapWas[2]
        ShellSettings.barShowSystem = false
        CpuTemp.temp = tempWas[0]
        CpuTemp.reading = tempWas[1]
        CpuTemp._probeComplete = tempWas[2]
        root._check(w.ringSize === Metrics.iconCellFor(w.glyphPixelSize) + 2 && w.pillH - w.ringSize >= 6
                && w._ringGlyphSize === w.glyphPixelSize - 2,
            "a ring keeps to the icon's cell, clear of the hover capsule, round a glyph one size down")
        w.destroy()
        const ring = ringGaugeFactory.createObject(barFixtureHost, { width: 20, height: 20, value: 0.144 })
        const whole = Math.abs(ring._shown - 0.14) < 1e-9
        ring.value = 1.7
        const full = ring._shown === 1
        ring.value = -0.4
        root._check(whole && full && ring._shown === 0 && ring._radius > 8 && ring._radius < 10,
            "a ring moves in whole percents, stays between empty and full, and fits inside its box")
        ring.destroy()
        const entry = ShellSettings.schemaFor("systemRings")
        root._check(ShellSettings.gateFolded({ master: "lockProvider", on: "custom" }) === (ShellSettings.lockProvider !== "custom")
                && !ShellSettings.gateFolded({ master: "lockProvider", on: ShellSettings.lockProvider })
                && ShellSettings.sectionGates.devices.some(g => g.hides.indexOf("lockCommandCustom") >= 0),
            "a custom lock command folded away with Automatic chosen no longer dots Devices")
        root._check(entry && entry.t === "bool" && entry.sec === "widgets"
                && ["ring", "circle", "gauge"].every(q => MenuState.searchSettings(q).some(row => row.section === "widgets")),
            "the monitor's style is a setting under the monitor, found by ring, circle or gauge")
        ShellSettings.valuesOnHover = was.hoverValues
        ShellSettings.systemRings = was.rings
        ShellSettings.barShowSystem = was.show
        ShellSettings.systemShowCpu = was.cpu
        ShellSettings.systemShowMemory = was.mem
        ShellSettings.systemShowTemp = was.temp
        SysInfo.cpuReady = was.ready
        SysInfo.cpuPct = was.pct
        SysInfo.cpuHigh = was.high
        SysInfo._cpuBusySamples = was.busy
        SysInfo.memTotalKb = was.total
        SysInfo.memAvailKb = was.avail
    }

    // Home lets go of its readings as it starts to fade out, on a close or a tab switch; a tile blanked on that first frame
    function _checkReadingsOutlastFade(): void {
        const was = {
            show: ShellSettings.barShowSystem, cpu: ShellSettings.systemShowCpu, warn: ShellSettings.osdTempWarn,
            active: SysInfo._active, ready: SysInfo.cpuReady, pct: SysInfo.cpuPct,
            path: CpuTemp._sensorPath, probed: CpuTemp._probeComplete, temp: CpuTemp.temp
        }
        // with the monitor off the bar: on, it wants both readings for as long as it shows
        ShellSettings.barShowSystem = false
        const unwanted = !SysInfo._homeWanted && !CpuTemp._wanted
        ShellSettings.systemShowCpu = true
        ShellSettings.barShowSystem = true
        const coveredWas = Motion.barCovered, unseenWas = Motion.unseen
        Motion.unseen = false
        Motion.barCovered = false
        const openBarWanted = SysInfo._barWanted
        const keysWas = ShellSettings.barShowKeyboard
        ShellSettings.barShowKeyboard = true
        const capsOpen = InputState._wanted || Idle.isQuiet || OverviewState.active
        Motion.barCovered = true
        root._check(openBarWanted && !SysInfo._barWanted,
            "the bar's system reader rests while a fullscreen window covers the only bar, even with an OSD drawn above it")
        root._check(capsOpen && !InputState._wanted && DateTime.overviewOpen && DateTime._stepMs === 60000,
            "the Caps Lock reader and the bar's seconds rest under a fullscreen window too")
        ShellSettings.barShowKeyboard = keysWas
        Motion.barCovered = coveredWas
        Motion.unseen = unseenWas
        // active by hand, as in _checkSystemWidget: activating for real would read /proc after this check restores
        SysInfo._active = true
        SysInfo.cpuReady = true
        SysInfo.cpuPct = 0.42
        ShellSettings.barShowSystem = false
        const cpuHeld = SysInfo._active && SysInfo.cpuReady && SysInfo.cpuPct === 0.42 && SysInfo._releaseHold.running
        SysInfo._releaseHold.stop()
        SysInfo._releaseHold.triggered()
        root._check(unwanted && cpuHeld && !SysInfo._active && !SysInfo.cpuReady,
            "the CPU reading outlasts the fade of the page that stops wanting it, then stops")

        // no sensor to read or to look for, so only the hold moves the reading
        CpuTemp._sensorPath = ""
        CpuTemp._probeComplete = true
        const warmedWas = CpuTemp._warmedUp
        ShellSettings.osdTempWarn = true
        CpuTemp._sample(55)
        CpuTemp._warmedUp = true
        ShellSettings.osdTempWarn = false
        const tempHeld = CpuTemp.temp === 55 && CpuTemp._releaseHold.running
        ShellSettings.osdTempWarn = true
        // nothing was reset, so its alerts are not held back by a fresh warm-up either
        const tempResumed = !CpuTemp._releaseHold.running && CpuTemp.temp === 55 && CpuTemp._warmedUp
        ShellSettings.osdTempWarn = false
        CpuTemp._releaseHold.stop()
        CpuTemp._releaseHold.triggered()
        root._check(tempHeld && tempResumed && CpuTemp.temp === 0,
            "the temperature outlasts the fade of the page that stops wanting it, and carries on when wanted again first")

        ShellSettings.osdTempWarn = was.warn
        CpuTemp._warmedUp = warmedWas
        CpuTemp._sensorPath = was.path
        CpuTemp._probeComplete = was.probed
        CpuTemp.temp = was.temp
        ShellSettings.barShowSystem = was.show
        ShellSettings.systemShowCpu = was.cpu
        SysInfo._releaseHold.stop()
        SysInfo._active = was.active
        SysInfo.cpuReady = was.ready
        SysInfo.cpuPct = was.pct
    }

    function _checkClockSettings(): void {
        const savedClock = ShellSettings.barShowClock
        const savedWeather = ShellSettings.weatherEnabled
        const savedBarWeather = ShellSettings.clockShowWeather
        const savedUnits = ShellSettings.weatherUnit
        const savedDate = ShellSettings.clockShowDate
        const savedSchedule = ShellSettings.dndSchedule
        const savedDndUntil = ShellSettings.dndUntil
        const savedAwakeUntil = Idle.keepAwakeUntil
        const savedTab = MenuState.activeTab
        const savedSection = MenuState.settingsSection
        const savedOpen = MenuState.open

        ShellSettings.barShowClock = false
        ShellSettings.dndSchedule = false
        ShellSettings.dndUntil = 0
        Idle.keepAwakeUntil = 0
        MenuState.selectTab(MenuState.settingsTab)
        MenuState.setSettingsSection("clock")
        MenuState.open = true
        root._check(DateTime.wanted, "the Clock settings page keeps its preview ticking with the bar clock hidden")
        MenuState.setSettingsSection("theme")
        root._check(DateTime.wanted === Battery.onBattery,
            "leaving Clock settings only keeps the clock ticking on battery, for wake detection")
        // ISO weeks at the year's edges: a Thursday decides which year a week belongs to (checked against Python's
        // isocalendar for every day 2000-2040 in seven time zones, DST and Samoa's skipped day included)
        root._check([[2020, 11, 31, 53], [2021, 0, 3, 53], [2021, 0, 4, 1], [2024, 11, 30, 1], [2026, 11, 31, 53],
                     [2027, 0, 1, 53], [2027, 0, 4, 1], [2015, 11, 31, 53], [2016, 0, 1, 53], [2018, 11, 31, 1]]
                .every(c => DateTime.isoWeek(new Date(c[0], c[1], c[2])) === c[3]),
            "week numbers follow ISO 8601 across year ends, week 53 included")

        ShellSettings.clockShowWeather = false
        ShellSettings.weatherEnabled = true
        ShellSettings.weatherUnit = "f"
        ShellSettings.clockShowDate = true
        const component = Qt.createComponent("modules/menu/settings/SettingsClockSection.qml")
        const page = component.createObject(barFixtureHost, { width: 340 })
        root._check(page !== null, "Clock settings build with weather visible")
        if (page) {
            const auto = root._findTrayNode(page, item => item.optionLabel === "Auto")
            if (auto) auto.Accessible.pressAction()
            root._check(auto && auto.Accessible.checked && ShellSettings.weatherUnit === "auto",
                "the visible Units control can return a manual weather override to Auto")

            const format = root._findTrayNode(page, item => item.searchKey === "clock12h")
            const style = root._findTrayNode(page, item => item.searchKey === "compactDate")
            const first = new Date(2026, 0, 4, 23, 59)
            const next = new Date(2026, 0, 5, 0, 0)
            DateTime._update(first)
            const timeChip = root._findTrayNode(format, item => item.modelData?.value === "24h")
            const dateChip = root._findTrayNode(style, item => item.modelData?.value === "normal")
            DateTime._update(next)
            root._check(timeChip && timeChip.optionLabel === Qt.formatDateTime(next, "HH:mm")
                    && timeChip === root._findTrayNode(format, item => item.modelData?.value === "24h")
                    && dateChip && dateChip.optionLabel === Qt.formatDateTime(next, "ddd MMM dd")
                    && dateChip === root._findTrayNode(style, item => item.modelData?.value === "normal"),
                "time and date previews update across midnight without replacing their controls")
            const sample = DateTime.minuteSample.getTime()
            DateTime._update(new Date(next.getTime() + 30000))
            root._check(DateTime.minuteSample.getTime() === sample,
                "a seconds tick does not refresh the format previews")
            const positionWas = ShellSettings.barPosition
            ShellSettings.barPosition = "left"
            const date = root._findTrayNode(page, item => item.key === "clockShowDate")
            if (date) date.Accessible.pressAction()
            root._check(date && !date.blocked && !ShellSettings.clockShowDate,
                "the date can be switched on a side bar too")
            ShellSettings.clockShowDate = true
            ShellSettings.barPosition = positionWas
            page.destroy()
        }
        component.destroy()
        DateTime._update()
        ShellSettings.weatherEnabled = savedWeather
        {
            const was = { left: ShellSettings.barWidgetOrderLeft, center: ShellSettings.barWidgetOrderCenter,
                right: ShellSettings.barWidgetOrderRight, title: ShellSettings.showWindowTitle,
                osd: ShellSettings.osdEnabled, inBar: ShellSettings.osdBarIntegrated }
            ShellSettings.setBarWidgetLayout(ShellSettings.barWidgetOrderLeftKeys.filter(k => k !== "windowTitle"),
                ["windowTitle"], ShellSettings.barWidgetOrderRightKeys.filter(k => k !== "windowTitle"))
            ShellSettings.showWindowTitle = false
            ShellSettings.osdBarIntegrated = false
            const spacing = Qt.createComponent("modules/menu/settings/SettingsSeparatorsSection.qml")
                .createObject(barFixtureHost, { width: 340 })
            const centre = spacing ? root._findTrayNode(spacing, item => item.key === "barCenterInGap") : null
            const idle = centre && !centre.available
            ShellSettings.showWindowTitle = true
            const titled = centre && centre.available
            ShellSettings.showWindowTitle = false
            ShellSettings.osdEnabled = true
            ShellSettings.osdBarIntegrated = true
            root._check(idle && titled && centre.available,
                "Center between widgets says it waits for a centre widget or the OSD in the bar, and comes back with either")
            const positionWas = ShellSettings.barPosition
            ShellSettings.barPosition = "right"
            const osd = Qt.createComponent("modules/menu/settings/SettingsOsdSection.qml")
                .createObject(barFixtureHost, { width: 340 })
            const row = (page, key) => root._findTrayNode(page, item => item.key === key)
            const unavailable = item => item && item.blocked
                && item.dependsNote === "Only on a top or bottom bar"
            const osdOnly = !centre.available
            ShellSettings.showWindowTitle = true
            root._check(osdOnly && centre.available && centre.enabled,
                "on a side bar Center in the free space waits for a middle widget, not for an OSD that never shows there")
            ShellSettings.showWindowTitle = false
            const media = Qt.createComponent("modules/menu/settings/SettingsMediaSection.qml")
                .createObject(barFixtureHost, { width: 340 })
            root._check(media && unavailable(root._findTrayNode(media, item => item.searchKey === "mediaWidgetFormat")),
                "Artist says it needs a top or bottom bar: a side bar has no title to put it before")
            if (media) media.destroy()
            root._check(unavailable(row(spacing, "barAutoCompact"))
                    && row(spacing, "dotStyle").enabled && row(spacing, "barSeparatorMode").enabled
                    && unavailable(row(osd, "osdBarIntegrated")) && row(osd, "osdMatchBar").enabled
                    && row(osd, "osdMatchBar").visible && ShellSettings.osdBarIntegrated,
                "a side bar explains horizontal spacing and OSD options, keeps its dividers and Match bar shape in reach")
            if (osd) osd.destroy()
            ShellSettings.barPosition = positionWas
            if (spacing) spacing.destroy()
            ShellSettings.barWidgetOrderLeft = was.left
            ShellSettings.barWidgetOrderCenter = was.center
            ShellSettings.barWidgetOrderRight = was.right
            ShellSettings.showWindowTitle = was.title
            ShellSettings.osdEnabled = was.osd
            ShellSettings.osdBarIntegrated = was.inBar
        }
        ShellSettings.weatherUnit = savedUnits
        ShellSettings.clockShowDate = savedDate
        ShellSettings.clockShowWeather = savedBarWeather
        ShellSettings.barShowClock = savedClock
        ShellSettings.dndSchedule = savedSchedule
        ShellSettings.dndUntil = savedDndUntil
        Idle.keepAwakeUntil = savedAwakeUntil
        MenuState.setSettingsSection(savedSection)
        MenuState.selectTab(savedTab)
        MenuState.open = savedOpen
    }

    function _checkPillTextBaseline(): void {
        let mismatched = []
        for (let h = 28; h <= 44; h++) {
            const host = Qt.createQmlObject("import QtQuick; Item {}", barFixtureHost)
            host.height = h
            const pill = pillFactory.createObject(host, { text: "48%" })
            pill.anchors.verticalCenter = host.verticalCenter
            const label = Qt.createQmlObject("import \"modules/common\"; import \"config\"; ShellText { text: \"20:30\"; font.pixelSize: Settings.fontSize }", host)
            label.anchors.verticalCenter = host.verticalCenter
            const text = root._findTrayNode(pill, item => item !== pill && item.text === "48%")
            if (!text || text.mapToItem(host, 0, 0).y !== label.mapToItem(host, 0, 0).y) mismatched.push(h)
            host.destroy()
        }
        root._check(mismatched.length === 0,
            "a pill's value sits on the same line as the clock at every bar height, mismatched at " + mismatched.join(","))
    }

    // the parts a hand moves: the number is true at once, the handle is under the pointer, and every spring comes to rest
    function _settleSpring(glide): real {
        let spent = 0
        while (glide.running && spent < 2) { glide._advance(1 / 240); spent += 1 / 240 }
        return spent
    }

    function _springsOf(item): var {
        return Array.prototype.filter.call(item.resources, r => r && r._advance !== undefined && r.displace !== undefined)
    }

    function _checkHandledLevels(): void {
        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        try {
            const near = (a, b) => Math.abs(a - b) < 0.001
            const times = [Motion.springTravel, Motion.springLead, Motion.springTrail, Motion.springRecoil].map(law => {
                const glide = springGlideFactory.createObject(root, { spring: law.spring, damping: law.damping, precision: 0.25 })
                glide.displace(12, 0)
                const started = glide.running && near(glide.value, 12)
                let low = 12, spent = 0
                while (glide.running && spent < 2) { glide._advance(1 / 240); spent += 1 / 240; low = Math.min(low, glide.value) }
                const out = { ok: started && glide.value === 0, spent: spent, low: low }
                glide.destroy()
                return out
            })
            root._check(times.every(t => t.ok && t.spent > 0.05 && t.spent < 0.4),
                "a displaced spring comes back to its target and stops inside 0.4 s")
            root._check(times[0].low > -0.01, "the spring that carries a value never passes it")

            const track = sliderTrackFactory.createObject(root, { width: 204, height: 20, value: 0.25 })
            track.changed.connect(value => track.value = value)
            const slip = root._springsOf(track)[0]
            const placeOf = v => 2 + 200 * v
            track.value = 0.75
            const numberFirst = track.shownValue === 0.75 && near(track.at, placeOf(0.25)) && slip.running
            root._settleSpring(slip)
            root._check(numberFirst && near(track.at, placeOf(0.75)),
                "a level changed from elsewhere shows its number at once while the handle travels there")
            track.width = 304
            const resized = near(track.at, 2 + 300 * 0.75) && !slip.running
            track.width = 204
            track.value = 0.753
            root._check(resized && !slip.running && near(track.at, placeOf(0.753)),
                "a resized track, or a change under two pixels, moves the handle with no spring")
            track.value = 0.75

            track._press(placeOf(0.75) + 4)
            const followed = [110, 111, 140.4, 60].every(x => {
                track._drag(x)
                return near(track.at, x - 4) && near(track.shownValue, Math.round((x - 6) / 200 / 0.05) * 0.05)
            })
            root._check(followed, "a dragged handle is exactly under the hand while the number keeps to its steps")
            const pulls = [212, 222, 232, 400].map(x => { track._drag(x); return track.trackEnd - 204 })
            const held = track.shownValue === 1 && pulls[0] > 0 && pulls[1] - pulls[0] > pulls[2] - pulls[1] && pulls[3] < 12
            track._release()
            const letGo = root._springsOf(track)[1]
            root._check(held && letGo.running && root._settleSpring(letGo) < 0.4 && track.trackEnd === 204,
                "a track pulled past its end gives less for every pixel more, holds 100%, and springs back when let go")
            let asked = 0
            track.changed.connect(() => asked++)
            track.nudge(1, 1)
            const pushed = letGo.running
            root._settleSpring(letGo)
            track.nudge(1, 1)
            root._check(pushed && !letGo.running && asked === 0,
                "a step at the end of a track is felt once and asks for nothing")

            track.detent = 0.62
            track._press(placeOf(0.4))
            track._drag(placeOf(0.62) + 5)
            const caught = track.shownValue === 0.62
            track._drag(placeOf(0.62) + 9)
            root._check(caught && near(track.shownValue, 0.65), "a drag catches at a slider's marked value and leaves it easily")
            track._release()

            ShellSettings.reduceMotion = true
            track.value = 0.1
            track._press(placeOf(0.6))
            track._drag(400)
            root._check(!slip.running && track.trackEnd === 204 && near(track.at, placeOf(1)),
                "reduce motion leaves a slider with no spring and no give")
            track._release()
            ShellSettings.reduceMotion = false
            track.destroy()

            const bar = levelBarFactory.createObject(barFixtureHost)
            let moves = 0, taps = 0
            bar.changed.connect(value => { moves++; bar.value = value })
            bar.glyphClicked.connect(() => taps++)
            bar._press(16)
            bar._release()
            const tapped = taps === 1 && moves === 0
            bar._press(16)
            bar._drag(56)
            bar._release()
            root._check(tapped && taps === 1 && near(bar.value, 0.6),
                "a click on a level bar's glyph is the glyph's, and a drag begun there moves the level from where it is")
            // the number and the surface never stand on each other, at either end of the number
            const number = root._findTrayNode(bar, item => item.text === "40%")
            const clear = [0, 0.3, 0.6, 0.8, 0.84, 0.88, 0.92, 0.96, 1].filter(level => {
                bar.animate = false
                bar.value = level
                return Math.min(bar.at - number.x, number.x + number.width - bar.at) > 0
            })
            bar.animate = true
            root._check(number !== null && clear.length === 0, "a level bar's number stays clear of its level (" + clear.join(", ") + ")")
            const water = bar._water
            // the surface at a wall, 0 or 1: three waves, each highest there
            const wall = side => side === 0 ? water.waves.x + water.waves.y + water.waves.z : -water.waves.x + water.waves.y - water.waves.z
            const run = seconds => { for (let t = 0; t < seconds && water.running; t += 1 / 240) water._advance(1 / 240) }
            water._still()
            water.push(40, 0.95)
            run(0.06)
            const leans = wall(1) > 1 && wall(1) > wall(0) + 1
            run(3)
            root._check(leans && !water.running && water.waves.x === 0 && water.waves.y === 0,
                "a level bar's water rises where the hand pulls it, swings, and comes to rest by itself")
            let highest = 0
            for (let i = 0; i < 60; i++) {
                water.push(i % 2 ? 90 : -90, i % 3 / 2)
                water._advance(1 / 60)
                highest = Math.max(highest, Math.abs(wall(0)), Math.abs(wall(1)))
            }
            root._check(highest > 1 && highest < bar.height * 0.35, "a wild hand stirs no storm (" + highest.toFixed(1) + " px)")
            water._still()
            bar.width = 240
            const calm = !water.running
            bar.width = 200
            bar.value = 0.3
            const stirred = water.running
            ShellSettings.reduceMotion = true
            bar.value = 0.6
            root._check(calm && stirred && !water.running && water.waves.x === 0,
                "a bar that changes length stirs no water, a level that changes does, and reduce motion leaves it flat")
            ShellSettings.reduceMotion = false
            const words = []
            root._findTrayNode(bar, item => { if (item.text === "Probe level") words.push(item.parent.parent); return false })
            root._check(words.length === 2 && near(words[0].width + words[1].width, 200) && !Qt.colorEqual(words[0].ink, words[1].ink)
                    && words.every(side => Theme.contrastRatio(side.ink, Theme.mix(Theme.menuControlSolid, side.fill, side.fill.a)) >= 4.5),
                "a level bar's words are inked for the fill and for the track, and the two meet at the level")
            bar.destroy()
        } finally {
            ShellSettings.reduceMotion = reduceWas
        }
    }

    function _checkSwitchKnob(): void {
        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        try {
            const row = toggleRowFactory.createObject(barFixtureHost, { checked: false })
            row.toggled.connect(next => row.checked = next)
            const sw = root._findTrayNode(row, item => item.armFlipAnimation !== undefined)
            const knob = root._findTrayNode(sw, item => item._across !== undefined)
            const springs = root._springsOf(sw)
            const off = { x: knob.x, width: knob.width, height: knob.height }
            row.Accessible.pressAction()
            const waits = row.checked && springs.every(s => s.running) && Math.abs(knob.x - off.x) < 1
            let widest = 0
            for (let i = 0; i < 480 && springs.some(s => s.running); i++) {
                springs.forEach(s => { if (s.running) s._advance(1 / 240) })
                widest = Math.max(widest, knob.width)
            }
            root._check(waits && widest > knob.width + 3 && !springs.some(s => s.running)
                    && Math.abs(knob.x + knob.width - 33) < 0.5,
                "a flipped switch's knob stretches on its way and settles at the other side")
            root._check(knob.width > off.width && knob.height > off.height,
                "a switch that is on has a larger knob than one that is off")
            sw._dragged = 0.2
            const under = !sw._lit && knob.x < 16
            sw._dragged = NaN
            sw._flip()
            const flipped = !row.checked
            row.available = false
            sw._flip()
            root._check(under && flipped && !row.checked, "a dragged switch asks its row, and a row that cannot be used stays as it is")
            sw._expected = false
            row.available = true
            springs.forEach(s => root._settleSpring(s))
            row.checked = true
            root._check(!springs.some(s => s.running) && Math.abs(knob.x + knob.width - 33) < 0.5,
                "a switch that changes with its page, not by hand, does not replay the slide")
            row.destroy()
        } finally {
            ShellSettings.reduceMotion = reduceWas
        }
    }

    function _checksBarFrameAndPopups(): void {
        // the orphan scan as written, against a busctl that lists two orphans, one item registered by bus address and
        // one name that is no tray item; with the watcher's list unreadable nothing may be registered
        const fakeBusctl = [
            "#!/bin/sh",
            "case \"$2\" in",
            "get-property) [ -n \"$FAKE_NOPROP\" ] && exit 1; echo 'as 1 \":1.55/StatusNotifierItem\"' ;;",
            "list) printf '%s\\n' 'org.kde.StatusNotifierItem-10-1 10' 'org.freedesktop.StatusNotifierItem-20-1 20'"
                + " 'org.freedesktop.StatusNotifierItem-30-1 30' 'org.example.Other 40' ;;",
            "call) case \"$6\" in",
            "GetNameOwner) [ \"$8\" = org.freedesktop.StatusNotifierItem-20-1 ] || exit 1; echo 's \":1.55\"' ;;",
            "RegisterStatusNotifierItem) echo \"$8\" >> \"$FAKE_LOG\" ;;",
            "esac ;;",
            "esac"
        ].join("\n")
        const scanRun = processFactory.createObject(root, { command: ["bash", "-c",
            "d=$(mktemp -d) || exit 1; trap 'rm -rf \"$d\"' EXIT; printf '%s\\n' \"$2\" > \"$d/busctl\"; chmod +x \"$d/busctl\"; "
            + "run() { : > \"$d/log\"; PATH=\"$d:$PATH\" FAKE_LOG=\"$d/log\" FAKE_NOPROP=\"$1\" sh -c \"$scan\"; sort \"$d/log\" | tr '\\n' ' '; }; "
            + "scan=\"$1\"; [ \"$(run '')\" = 'org.freedesktop.StatusNotifierItem-30-1 org.kde.StatusNotifierItem-10-1 ' ] "
            + "&& [ -z \"$(run 1)\" ]",
            "check", TrayMenuState._orphanScan.command[2], fakeBusctl] })
        scanRun.exited.connect(function(code) {
            root._check(code === 0,
                "the tray orphan scan adopts both name prefixes, skips an item registered by its bus address, and stops when the watcher's list cannot be read")
            root._trayScanDone = true
            scanRun.destroy()
        })
        scanRun.running = true

        // a zone named through the tz database's posix/ or right/ copies is the same place
        const zonePrefixRun = processFactory.createObject(root, { command: ["bash", "-c",
            "d=$(mktemp -d) || exit 1; trap 'rm -rf \"$d\"' EXIT; printf 'GR\\t+3758+02343\\tEurope/Athens\\n' > \"$d/zone1970.tab\"; "
            + "want=\"$(printf '+3758+02343\\tEurope/Athens\\tGR')\"; "
            + "[ \"$(bash -c \"$1\" tz posix/Europe/Athens \"$d\")\" = \"$want\" ] && [ \"$(bash -c \"$1\" tz right/Europe/Athens \"$d\")\" = \"$want\" ]",
            "check", TimeZonePlace.script] })
        zonePrefixRun.exited.connect(function(code) {
            root._check(code === 0, "a time zone read through the posix/ or right/ tables still finds its city")
            root._zonePrefixDone = true
            zonePrefixRun.destroy()
        })
        zonePrefixRun.running = true
    }

    // Settings is a surface of its own with one column of rows
    function _checkSettingsSurface(): void {
        const tabWas = MenuState.activeTab
        const openWas = MenuState.open
        MenuState.selectTab(MenuState.recentTab)
        MenuState.open = true
        const panelUp = MenuState.menuOpen && !MenuState.settingsActive && MenuState.menuTab === MenuState.recentTab
            && MenuState.anchored
        MenuState.selectTab(MenuState.settingsTab)
        const settingsUp = MenuState.open && !MenuState.menuOpen && MenuState.settingsActive
            && MenuState.menuTab === MenuState.recentTab && !MenuState.anchored
        MenuState.close()
        MenuState.selectTab(tabWas)
        if (openWas) MenuState.open = true
        root._check(panelUp && settingsUp,
            "Settings takes the open state to its own surface: the panel closes on the tab it had, and no bar widget holds Settings")

        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        try {
            const page = amplePageFactory.createObject(root)
            const plain = toggleRowFactory.createObject(root)
            discoveryClock.wait(20)
            root._check([page.toggle, page.slider, page.choice, page.rare, plain].every(row => row.height >= Metrics.ampleRowH),
                "a row has one size, on a Settings page and anywhere else")
            root._check(page.card._open && page.card.color.a === 0
                    && [page.toggle, page.slider].every(row => row.topRadius === page.card.radius && row.bottomRadius === page.card.radius),
                "on a Settings page a section is its title and its rows with no card round them, and each row's fill is a shape of its own")
            root._check(!page.slider._stacked && page.slider._inlineTrackW === Metrics.ampleSliderW && !page.choice._stacked,
                "a slider is one fixed width beside its name, and a short choice stays on the name's line")
            page.width = 300
            discoveryClock.wait(20)
            root._check(page.slider._stacked && page.choice._stacked,
                "a slider and a choice take a line of their own where the name would be squeezed")
            page.width = 864
            const closed = !page.more.open && !page.more.rowsWanted
            page.more.open = true
            discoveryClock.wait(20)
            root._check(closed && page.rare.bottomRadius === page.card.radius,
                "a list folded behind its name opens from it, and its last row is rounded too")
            plain.destroy()
            page.destroy()
        } finally {
            ShellSettings.reduceMotion = reduceWas
        }

        const overlayHits = MenuState.searchSettings("overlay display").filter(r => r.key === "overlayMonitor").length
        root._check((overlayHits === 0) === MenuState._keyAbsent("overlayMonitor"),
            "search leaves out the display choice on a machine with one display, where the row is not shown")
    }

    // a card's corners and dividers follow what is on screen: a folding section is still there, and a Roundness change reshapes rows that stay put
    function _checkSettingsFolds(): void {
        // no motion: a Behavior would turn the stand-in heights below into glides
        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        // restored even if a step throws, or every motion check after this one runs without motion
        try {
            const card = foldCardFactory.createObject(root)
            discoveryClock.wait(20)
            const r0 = card.radius
            const settled = card.head.topRadius === r0 && card.head.bottomRadius === 0 && card.tail.bottomRadius === r0
            // stand in for a frame mid-fold: the section is closing but still shows part of its row
            card.fold.expanded = false
            card.fold.height = 20
            discoveryClock.wait(20)
            const midFold = card.fold.layoutPresent === true && card.head.bottomRadius === 0 && card.tail.bottomRadius === r0
            card.fold.height = 0
            discoveryClock.wait(20)
            const folded = card.fold.layoutPresent === false && card.head.bottomRadius === r0
            root._check(settled && midFold && folded,
                "the row above a folding section keeps its divider and square corners until the fold is gone")
            card.radius = r0 + 6
            discoveryClock.wait(20)
            root._check(card.head.topRadius === r0 + 6 && card.head.bottomRadius === r0 + 6,
                "a card's end rows take its new corners when Roundness changes")
            card.destroy()
        } finally {
            ShellSettings.reduceMotion = reduceWas
        }

        // the end slope of a cubic bezier, relative to the average speed: above 1 the motion is still accelerating as it stops
        const endSlope = c => (1 - c[3]) / Math.max(1e-6, 1 - c[2])
        const host = foldDisclosureFactory.createObject(root)
        const d = host.disclosure
        root._check(d.exitEasing === Easing.BezierSpline && endSlope(d.exitCurve) < 1
                && d.enterEasing === Easing.BezierSpline && endSlope(d.enterCurve) < 1,
            "a fold eases into rest both ways, so the rows below never land at full speed")
        host.destroy()
    }

    function _checksControlFillsAndWidgetCatalog(): void {
        root._checkSettingsFolds()
        root._checkSettingsSurface()
        const buttonIdle = Theme.buttonFill(Theme.accent, false, false)
        const buttonHover = Theme.buttonFill(Theme.accent, true, false)
        const buttonPress = Theme.buttonFill(Theme.accent, true, true)
        root._check(buttonIdle.a < buttonHover.a && buttonHover.a < buttonPress.a,
            "shared button fills deepen from rest through hover to press")
        const buttonLineIdle = Theme.buttonLine(Theme.accent, false, false)
        const buttonLineHover = Theme.buttonLine(Theme.accent, true, false)
        const buttonLinePress = Theme.buttonLine(Theme.accent, true, true)
        root._check(buttonLineIdle.a < buttonLineHover.a
                && buttonLineHover.a < buttonLinePress.a,
            "shared button outlines strengthen with interaction")

        const grooveIdle = Theme.controlTrackFill(Theme.accent, false, false, false)
        const grooveHover = Theme.controlTrackFill(Theme.accent, false, true, false)
        const groovePress = Theme.controlTrackFill(Theme.accent, false, true, true)
        root._check(Theme.lchOf(grooveIdle).L < Theme.lchOf(grooveHover).L
                && Theme.lchOf(grooveHover).L < Theme.lchOf(groovePress).L,
            "toggle and slider grooves brighten from rest through hover to press")
        const activeTrackIdle = Theme.controlTrackFill(
            Theme.accent, true, false, false)
        const activeTrackPress = Theme.controlTrackFill(
            Theme.accent, true, true, true)
        root._check(Theme.lchOf(activeTrackIdle).L
                < Theme.lchOf(activeTrackPress).L,
            "checked toggles and slider fills deepen on press")
        const activeLineIdle = Theme.controlTrackLine(
            Theme.accent, true, false, false)
        const activeLineHover = Theme.controlTrackLine(
            Theme.accent, true, true, false)
        const activeLinePress = Theme.controlTrackLine(
            Theme.accent, true, true, true)
        root._check(activeLineIdle.a < activeLineHover.a
                && activeLineHover.a < activeLinePress.a,
            "active toggle and slider outlines strengthen with interaction")

        let accentMinL = Infinity
        let accentMaxL = -Infinity
        let accentNames = ({})
        for (let i = 0; i < Theme.neutralAccentPresets.length; i++) {
            const preset = Theme.neutralAccentPresets[i]
            const lch = Theme.lchOf(preset.color)
            accentMinL = Math.min(accentMinL, lch.L)
            accentMaxL = Math.max(accentMaxL, lch.L)
            accentNames[preset.name] = true
        }
        root._check(Theme.neutralAccentPresets.length === 8
                && Object.keys(accentNames).length === 8,
            "neutral accent presets keep eight distinct named choices")
        root._check(accentMaxL - accentMinL < 0.35,
            "neutral accent presets carry equal perceived lightness")

        const layout = ShellSettings._normaliseBarWidgetLayout(
            ["media", "media", "unknown"], ["clock"], ["workspaces"])
        const combined = layout.left.concat(layout.center, layout.right)
        root._check(combined.length === ShellSettings.barWidgetKeys.length,
            "widget layout restores every known key")
        root._check(new Set(combined).size === combined.length,
            "widget layout removes duplicates")
        root._check(combined.indexOf("unknown") < 0,
            "widget layout drops unknown keys")
        root._check(layout.loc.media.zone === "left" && layout.loc.clock.zone === "center",
            "widget layout reports normalized locations")
        const legacyLayout = ShellSettings._normaliseBarWidgetLayout(
            "workspaces,media", "", "shellUpdate,tray,updates,network,volume,brightness,battery,clock")
        root._check(legacyLayout.center.length === 1
                && legacyLayout.center[0] === "windowTitle",
            "an older saved widget layout migrates the new window title to its center default")
        const homeLayout = ShellSettings._normaliseBarWidgetLayout("workspaces", "windowTitle", "clock")
        root._check(homeLayout.loc.media.zone === "left" && homeLayout.loc.battery.zone === "right",
            "a widget missing from every zone returns to its catalog zone")
        const savedRight = ShellSettings._normaliseBarWidgetLayout("workspaces,media", "windowTitle",
            "clock,shellUpdate,tray,updates,system,network,bluetooth,keyboard,volume,microphone,brightness,battery").right
        root._check(savedRight[0] === "clock" && savedRight.indexOf("indicators") === savedRight.indexOf("shellUpdate") - 1
                && legacyLayout.right.join(",") === ShellSettings._defaults.barWidgetOrderRight,
            "a widget an update adds takes its catalog place in a saved layout, not the end of its zone")
        root._check(ShellSettings._defaults.barWidgetOrderLeft === "workspaces,media"
                && ShellSettings._defaults.barWidgetOrderCenter === "windowTitle"
                && ShellSettings._defaults.barWidgetOrderRight
                    === "indicators,shellUpdate,tray,updates,system,network,bluetooth,keyboard,volume,microphone,brightness,battery,clock",
            "the widget catalog derives the shipped default layout")
    }

    function _checksWorkspaceScrollAndMenuWarm(): void {
        const workspaceStrip = workspaceStripFactory.createObject(root)
        const workspaceScrollWas = ShellSettings.wsScrollSwitch
        ShellSettings.wsScrollSwitch = true
        root._check(workspaceStrip._wheelKey === "workspaces:" + workspaceStrip.monitorName,
            "workspace scroll gestures are keyed by the targeted monitor")
        Scroll._processDelta(30, workspaceStrip._wheelKey, 60, 1, 0)
        workspaceStrip.barActive = false
        root._check(!workspaceStrip._scrollEnabled && Scroll._accums[workspaceStrip._wheelKey] === undefined,
            "concealing a workspace strip disables scrolling and clears its partial gesture")
        workspaceStrip.barActive = true
        Scroll._processDelta(30, workspaceStrip._wheelKey, 60, 1, 0)
        ShellSettings.wsScrollSwitch = false
        root._check(Scroll._accums[workspaceStrip._wheelKey] === undefined,
            "disabling workspace scrolling forgets its unfinished touchpad gesture")
        ShellSettings.wsScrollSwitch = workspaceScrollWas
        const forwardCrossing = workspaceStrip._intermediateIndexes(0, 2)
        const reverseCrossing = workspaceStrip._intermediateIndexes(3, 0)
        root._check(forwardCrossing.length === 1 && forwardCrossing[0] === 1
                && reverseCrossing.join(",") === "2,1",
            "workspace hand-offs retain every crossed cell in travel order")
        root._check(workspaceStrip._intermediateIndexes(0, 1).length === 0,
            "adjacent workspace switches add no intermediate fade")
        root._check(workspaceStrip.visibleIds.length > 0
                && workspaceStrip._visibleIndex(workspaceStrip.visibleIds[0]) === 0
                && workspaceStrip._visibleIndex(999999) === -1,
            "workspace page IDs resolve through the shared index")
        const slots = workspaceSlotModelFactory.createObject(root)
        let pageCasesMatch = true
        for (let scenario = 0; scenario < 120; scenario++) {
            const rows = []
            for (let id = 1; id <= 16; id++) {
                if ((id * 7 + scenario) % 5 === 0) continue
                rows.push({ wsId: id, output: (id + scenario) % 3 === 0 ? "HDMI-A-1" : "DP-1" })
            }
            slots.workspaces = rows
            slots.activeId = scenario % 19 + 1
            slots.effectiveWsCount = scenario % 5 + 1
            slots.perOutputWorkspaceIds = scenario % 2 === 0
            slots.monitorName = scenario % 11 === 0 ? "" : "DP-1"
            const own = rows.filter(row => row.output === slots.monitorName)
            const lowest = Math.min(slots.activeId, ...own.map(row => row.wsId))
            const follows = !slots.perOutputWorkspaceIds
                && rows.some(row => row.wsId < lowest && row.output !== slots.monitorName)
            const anchor = follows ? lowest : 1
            const cap = slots.perOutputWorkspaceIds && own.length > 0
                ? Math.max(...own.map(row => row.wsId)) : 0
            const allowed = []
            for (let id = anchor; id <= (cap || 40); id++) {
                if (!slots.perOutputWorkspaceIds && slots.monitorName.length > 0
                        && rows.some(row => row.wsId === id && row.output !== slots.monitorName)) continue
                allowed.push(id)
            }
            // Count the uncapped positions before active, including when it exceeds the cap.
            let before = 0
            for (let id = anchor; id < slots.activeId; id++) {
                if (!slots.perOutputWorkspaceIds && slots.monitorName.length > 0
                        && rows.some(row => row.wsId === id && row.output !== slots.monitorName)) continue
                before++
            }
            const start = Math.floor(before / slots.effectiveWsCount) * slots.effectiveWsCount
            const expected = allowed.slice(start, start + slots.effectiveWsCount).join(",")
            if (slots.visibleIdsKey !== expected) pageCasesMatch = false
        }
        root._check(pageCasesMatch,
            "workspace page arithmetic preserves output ownership, gaps, caps and slot counts")
        slots.monitorName = "DP-1"
        slots.perOutputWorkspaceIds = false
        slots.effectiveWsCount = 4
        slots.workspaces = [{ wsId: 1, output: "DP-1" }, { wsId: 2, output: "HDMI-A-1" }]
        slots.activeId = 1000000
        root._check(slots.visibleIdsKey === "999998,999999,1000000,1000001",
            "high workspace IDs resolve directly without scanning the intervening integers")
        slots.effectiveWsCount = 5
        slots.workspaces = [{ wsId: 4, output: "DP-1" }]
        slots.activeId = 4
        root._check(slots.visibleIdsKey === "1,2,3,4,5",
            "a lone monitor keeps the first page after Hyprland drops the empty workspaces below")
        slots.workspaces = [{ wsId: 2, output: "DP-1" }, { wsId: 7, output: "HDMI-A-1" }]
        slots.activeId = 2
        const firstMonitor = slots.visibleIdsKey
        slots.monitorName = "HDMI-A-1"
        slots.activeId = 7
        root._check(firstMonitor === "1,2,3,4,5" && slots.visibleIdsKey === "7,8,9,10,11",
            "the first monitor pages from 1 while the next one keeps its own ids")
        const homes = {}
        for (let id = 1; id <= 10; id++) homes[id] = id <= 5 ? "DP-1" : "HDMI-A-1"
        slots.workspaceHomes = homes
        slots.workspaces = [{ wsId: 1, output: "DP-1" }, { wsId: 7, output: "HDMI-A-1" }]
        root._check(slots.visibleIdsKey === "6,7,8,9,10",
            "a monitor whose workspaces a rule homes pages from its first homed id after that one empties")
        slots.monitorName = "DP-1"
        slots.activeId = 1
        slots.effectiveWsCount = 7
        root._check(slots.visibleIdsKey === "1,2,3,4,5,11,12",
            "another monitor's homed ids stay off this bar before they are opened")
        slots.workspaces = [{ wsId: 1, output: "DP-1" }, { wsId: 8, output: "DP-1" }, { wsId: 7, output: "HDMI-A-1" }]
        const movedHere = slots.visibleIdsKey
        slots.monitorName = "HDMI-A-1"
        slots.activeId = 7
        slots.effectiveWsCount = 5
        root._check(movedHere === "1,2,3,4,5,8,11" && slots.visibleIdsKey === "6,7,9,10,11",
            "a homed workspace open on another monitor shows on that monitor's bar, not its home's")
        slots.perOutputWorkspaceIds = true
        slots.workspaces = [{ wsId: 1, output: "HDMI-A-1" }, { wsId: 2, output: "HDMI-A-1" }]
        slots.activeId = 1
        root._check(slots.visibleIdsKey === "1,2",
            "workspace ids counted per output ignore rule homes")
        slots.destroy()
        const appIconsWere = ShellSettings.wsShowAppIcons
        ShellSettings.wsShowAppIcons = true
        const workspaceApps = workspaceAppModelFactory.createObject(root, { workspaceToplevels: [
            { output: "DP-1", wsId: 1, appId: "foot" },
            { output: "DP-1", wsId: 5, appId: "foot" },
            { output: "HDMI-A-1", wsId: 2, appId: "foot" }] })
        workspaceApps.rebuild()
        root._check(workspaceApps.appsFor(1).length === 1 && workspaceApps.appsFor(5).length === 0
                && workspaceApps.appsFor(2).length === 0,
            "workspace app icons cover only this output's visible workspaces")
        const iconsBefore = workspaceApps.workspaceApps
        const visibleKeyBefore = workspaceApps._workspaceAppsKey
        workspaceApps.workspaceToplevels = workspaceApps.workspaceToplevels.concat([
            { output: "DP-1", wsId: 5, appId: "hidden app" }])
        root._check(workspaceApps._workspaceAppsKey === visibleKeyBefore
                && workspaceApps.workspaceApps === iconsBefore,
            "a window on a hidden workspace cannot rebuild the drawn workspace icons")
        workspaceApps.visibleIdsKey = "5"
        workspaceApps.visibleIndexById = ({ 5: 0 })
        root._check(workspaceApps.appsFor(1).length === 0 && workspaceApps.appsFor(5).length === 2,
            "switching workspace pages picks up identities deferred while their page was hidden")
        const pageIconsBefore = workspaceApps.appsFor(5)
        workspaceApps.rebuild()
        root._check(workspaceApps.appsFor(5) === pageIconsBefore,
            "equal workspace icon fields retain their existing delegates")
        workspaceApps.workspaceToplevels = workspaceApps.workspaceToplevels.concat([
            { output: "DP-1", wsId: 5, appId: "foot" }])
        root._check(workspaceApps.appsFor(5)[0].count === 2
                && workspaceApps.appsFor(5) !== pageIconsBefore,
            "a visible app count change refreshes its workspace icons")
        workspaceApps.visibleIdsKey = "1"
        workspaceApps.visibleIndexById = ({ 1: 0 })
        const workspaceWindows = ["app.one", "app.two", "app.three", "app.four", "app.five"]
            .map(appId => ({ output: "DP-1", wsId: 1, appId: appId }))
        workspaceApps.workspaceToplevels = workspaceWindows
        workspaceApps.rebuild()
        root._check(workspaceApps.appsFor(1).length === 3 && workspaceApps.appCountFor(1) === 5,
            "workspace icons keep three delegates while counting apps beyond the visible limit")
        const orderedApps = workspaceApps.appsFor(1)
        workspaceApps.workspaceToplevels = workspaceWindows.slice().reverse()
        workspaceApps.rebuild()
        root._check(workspaceApps.appsFor(1) === orderedApps,
            "compositor window reordering keeps workspace icon positions and delegates stable")
        workspaceApps.workspaceToplevels = workspaceWindows.slice(1)
        workspaceApps.rebuild()
        root._check(workspaceApps.appsFor(1).map(app => app.appId).join(",") === "app.two,app.three,app.four"
                && workspaceApps.appCountFor(1) === 4,
            "closing an app retains surviving icons and fills only the released slot")
        workspaceApps.workspaceToplevels = workspaceWindows.slice(1).concat(workspaceWindows[1])
        workspaceApps.rebuild()
        root._check(workspaceApps.appCountFor(1) === 4 && workspaceApps.appsFor(1)[0].count === 2,
            "multiple windows of an app affect its badge without inflating app overflow")
        ShellSettings.wsShowAppIcons = false
        root._check(workspaceApps._appMetaCacheSize === 0 && workspaceApps.appsFor(1).length === 0,
            "switching off workspace icons drops cached desktop metadata before entries can change")
        workspaceApps.destroy()
        ShellSettings.wsShowAppIcons = appIconsWere

        root._check(workspaceStrip._btnW(-1) === 0,
            "a slot with no workspace behind it takes no width in the row")
        root._check(workspaceStrip.slotCount === workspaceStrip.effectiveWsCount,
            "the strip renders exactly the slots it is set to")
        const earlyHandoff = workspaceStrip._handoffDelayAt(0, 100, 25)
        const laterHandoff = workspaceStrip._handoffDelayAt(0, 100, 75)
        root._check(earlyHandoff === 0 && laterHandoff > earlyHandoff,
            "workspace hand-off timing follows the marker's eased travel")
        root._check(workspaceStrip._handoffDelayAt(100, 0, 25) === laterHandoff,
            "a reversed jump staggers by distance travelled, not by index")
        root._check(workspaceStrip._handoffDelayAt(50, 50, 50) === 0,
            "a hand-off with no distance to cover waits for nothing")
        const targetPage = workspaceStrip.visibleIds.join(",")
        workspaceStrip._displayIds = [999999]
        workspaceStrip._displayActiveId = 999999
        root._check(workspaceStrip._displayIdsKey === "999999"
                && workspaceStrip._displayIndexById[999999] === 0
                && workspaceStrip.activeIndex === 0
                && workspaceStrip.visibleIds.join(",") === targetPage,
            "workspace page keeps its drawn cells and marker separate from the incoming page")
        workspaceStrip._initialized = true
        workspaceStrip._displayIds = workspaceStrip.visibleIds.slice(0, 1)
        workspaceStrip._displayActiveId = 999999
        workspaceStrip.visibleIdsChanged()
        root._check(workspaceStrip._displayIdsKey === targetPage
                && workspaceStrip._displayActiveId === workspaceStrip.activeId,
            "a page that grows without changing its first workspace also commits the active marker")
        workspaceStrip._displayIds = [999999]
        workspaceStrip._displayActiveId = 999999
        workspaceStrip.opacity = 0.4
        workspaceStrip._pageShift = 8
        workspaceStrip._settleGroupMotion()
        root._check(workspaceStrip.opacity === 1 && workspaceStrip._pageShift === 0
                && workspaceStrip._displayIdsKey === targetPage
                && workspaceStrip._displayActiveId === workspaceStrip.activeId,
            "retiring workspace page motion restores the target page and settled layout")
        MenuState.requestWarm(workspaceStrip, null)
        root._check(MenuState.warmRequested
                && MenuState.warmSource === workspaceStrip,
            "an active workspace can request asynchronous menu preparation")
        MenuState.requestWarm(probeAnchor, null)
        MenuState.cancelWarm(workspaceStrip)
        root._check(MenuState.warmSource === probeAnchor,
            "an older bar cannot cancel a newer menu warm request")
        MenuState.cancelWarm(probeAnchor)
        root._check(!MenuState.warmRequested && MenuState.warmScreen === null,
            "releasing the warm owner returns the menu loader to idle")
        workspaceStrip.destroy()
    }

    function _checksWindowActivationAndMarker(): void {
        const kittyGuess = { pid: 1638, cls: "kitty", ref: "c" }
        root._check(WindowActions.focusIsSourceApp(kittyGuess, [
                    { pid: 1638, cls: "kitty", ref: "a", focused: false },
                    { pid: 1638, cls: "kitty", ref: "b", focused: true }])
                && !WindowActions.focusIsSourceApp(kittyGuess, [
                    { pid: 1638, cls: "kitty", ref: "a", focused: false },
                    { pid: 900, cls: "zen", ref: "z", focused: true }])
                && !WindowActions.focusIsSourceApp(kittyGuess, [])
                && !WindowActions.focusIsSourceApp(null, [{ pid: 1, cls: "x", focused: true }]),
            "a notification click keeps the window the app raised itself instead of guessing another")
        // niri gives every X11 window xwayland-satellite's pid
        const steam = { pid: 4242, cls: "steam", ref: "s" }
        root._check(!WindowActions.focusIsSourceApp(steam, [{ pid: 4242, cls: "jetbrains-idea", ref: "i", focused: true }])
                && WindowActions.focusIsSourceApp(steam, [{ pid: 4242, cls: "", ref: "s2", focused: true }])
                && WindowActions.raisedSource([{ ref: "0xi", pid: 4242, cls: "jetbrains-idea" }], ["0xi"], [], steam) === null,
            "two X11 apps sharing one pid are not taken for each other")
        const movedSender = { pid: kittyGuess.pid, cls: kittyGuess.cls, ref: kittyGuess.ref, wsId: 6 }
        root._check(WindowActions._fallbackSource(kittyGuess, [movedSender], "here", "here") === movedSender
                && WindowActions._fallbackSource(kittyGuess, [movedSender], "here", "somewhere else") === null
                && WindowActions._fallbackSource(kittyGuess, [], "here", "here") === null
                && WindowActions._fallbackSource(kittyGuess, [{ pid: 900, cls: "zen",
                    ref: kittyGuess.ref, wsId: 6 }], "here", "here") === null,
            "the delayed notification fallback stops after focus changes and only uses the surviving source window")
        const raisedPool = [{ ref: "0xa", pid: 1638, cls: "kitty" }, { ref: "0xb", pid: 1638, cls: "kitty" }]
        root._check(WindowActions.raisedSource(raisedPool, ["0xb"], []).ref === "0xb"
                && WindowActions.raisedSource(raisedPool, ["0xa", "0xb"], ["0xa"]).ref === "0xb"
                && WindowActions.raisedSource(raisedPool, ["0xa"], ["0xa"]) === null
                && WindowActions.raisedSource(raisedPool, [], []) === null
                && WindowActions.raisedSource(null, ["0xb"], []) === null
                && WindowActions.raisedSource(raisedPool, ["0xb"], [], kittyGuess).ref === "0xb"
                && WindowActions.raisedSource(raisedPool, ["0xb"], [], { pid: 900, cls: "zen" }) === null
                && WindowActions.raisedSource(raisedPool, ["0xb"], [], { pid: 0, cls: "kitty" }).ref === "0xb"
                && Array.isArray(Compositor.urgentRefs),
            "a notification click follows the window its app just marked urgent, not one already asking")
        WindowActions._watchRaise(kittyGuess, false)
        const buttonWatch = WindowActions._pendingSource === kittyGuess && WindowActions._sourceFallback.running
        WindowActions._sourceFallback.triggered()
        const buttonGuessed = WindowActions._pendingSource !== null || WindowActions._guessSource
        WindowActions.focusNotificationSourceAfterAction(null)
        root._check(buttonWatch && !buttonGuessed && WindowActions._guessSource && WindowActions._pendingSource === null,
            "a notification button's click follows only its sender's raise and guesses no window, the default action still may")
        WindowActions._sourceFallback.stop()
        WindowActions._guessSource = false
        root._check(WindowActions._norm("  Org.Example.App.desktop  ") === "org.example.app"
                && WindowActions._norm(null) === "",
            "window matching normalizes desktop ids and empty hints")
        root._check(WindowActions._compact("Org.Example-App.desktop") === "orgexampleapp",
            "window matching compacts punctuation after normalizing desktop ids")
        root._check(WindowActions._hasBrowserToken("org.mozilla.firefox", "firefox")
                && WindowActions._hasBrowserToken("microsoft-edge", "edge")
                && !WindowActions._hasBrowserToken("zenity", "zen")
                && !WindowActions._hasBrowserToken("operator", "opera"),
            "browser window matching uses complete class tokens")
        root._check(WindowActions._toPid("42.9") === 42
                && WindowActions._toPid(0) === -1
                && WindowActions._toPid("not-a-pid") === -1,
            "window matching accepts only positive numeric process ids")

        root._check(WindowActions._parentPid(2147483647) === -1 && WindowActions._parentPid(1) === -1
                && WindowActions._parentPid(Quickshell.processId) > 0,
            "a notification's process leads to its parent, and one that is gone to none")

        const hereRef = WindowActions._hereWorkspace().ref
        const elsewhereRef = hereRef === 2147483647 ? hereRef - 1 : hereRef + 1
        const matchingClients = [
            { ref: "hidden", wsId: -1, wsRef: elsewhereRef, focusRank: 0 },
            { ref: "here", wsId: 1, wsRef: hereRef, focusRank: 1,
                pid: "77", cls: "org.example.App", initialClass: "" },
            { ref: "elsewhere", wsId: 2, wsRef: elsewhereRef, focusRank: 9,
                pid: 77, cls: "Example-App", initialClass: "org.example.Startup" },
            { wsId: 3, wsRef: elsewhereRef, focusRank: -1 }
        ]
        root._check(WindowActions._chooseMatchingSource(
                    matchingClients, function() { return true }).ref === "elsewhere",
            "window matching prefers the best client away from the current workspace")
        root._check(WindowActions._chooseMatchingSource(
                    matchingClients, function(c) { return c.ref === "here" }).ref === "here",
            "window matching falls back to the current workspace when it is the only match")
        const namedClients = [
            { ref: "mail", wsId: -1338, wsRef: -1338, wsName: "mail", focusRank: 0 },
            { ref: "chat", wsId: -1338, wsRef: -1338, wsName: "chat", focusRank: 4 }
        ]
        const onMail = { ref: -1338, name: "mail" }
        root._check(WindowActions._chooseMatchingSource(namedClients, () => true, onMail).ref === "chat"
                && WindowActions._chooseMatchingSource(namedClients, c => c.ref === "mail", onMail).ref === "mail"
                && WindowActions._chooseMatchingSource(namedClients, () => true, { ref: 3, name: "3" }).ref === "mail"
                && WindowActions._chooseMatchingSource([{ ref: "here", wsId: 1, wsRef: 11, focusRank: 0 },
                    { ref: "away", wsId: 2, wsRef: 12, focusRank: 4 }], () => true, { ref: 11, name: "chat" }).ref === "away",
            "on a named workspace, a window on another named one counts as elsewhere")
        const pidMatches = WindowActions._pidMatches(matchingClients, 77)
        root._check(pidMatches.length === 2 && pidMatches[0].ref === "here"
                && pidMatches[1].ref === "elsewhere",
            "window matching collects every client for a normalized process id")
        root._check(WindowActions._classMatches(matchingClients[1], "ORG.EXAMPLE.APP.desktop")
                && WindowActions._classMatches(matchingClients[2], "org-example-startup")
                && !WindowActions._classMatches(matchingClients[1], "different"),
            "window matching compares exact and punctuation-compacted classes")
        root._check(WindowActions._appMatches(matchingClients[1], "Example App")
                && WindowActions._appMatches(matchingClients[2], "Launcher Example App")
                && !WindowActions._appMatches(matchingClients[1], "Ex"),
            "window matching accepts bounded app-name suffixes without tiny fuzzy matches")
        const named = cls => ({ cls: cls, initialClass: cls })
        root._check(!WindowActions._appMatches(named("code"), "Claude Code")
                && !WindowActions._appMatches(named("send"), "notify-send")
                && WindowActions._appMatches(named("chrome"), "Google Chrome")
                && WindowActions._appMatches(named("org.mozilla.firefox"), "Firefox")
                && WindowActions._appMatches(named("dev.zed.Zed"), "Zed")
                && WindowActions._appMatches(named("code"), "Code"),
            "a word in front of a short class is not its vendor: Claude Code never matches VS Code's window")
        const playerWindows = [
            { ref: "app", cls: "Spotify", initialClass: "Spotify", title: "Spotify Premium", wsId: 3, wsRef: 3, focusRank: 5 },
            { ref: "tab", cls: "zen", initialClass: "zen", title: "Spotify - Web Player — Zen", wsId: 2, wsRef: 2, focusRank: 0 },
            { ref: "film", cls: "kitty", initialClass: "kitty", title: "celluloid: night.mkv", wsId: 4, wsRef: 4, focusRank: 1 }
        ]
        // on a workspace of its own, so neither window counts as here whatever the desktop shows
        const away = { ref: 99, name: "99" }
        root._check(WindowActions.mediaPlayerSource(playerWindows, "spotify", "A Song", away)?.ref === "app"
                && WindowActions.mediaPlayerSource(playerWindows, "celluloid", "", away)?.ref === "film"
                && WindowActions.mediaPlayerSource(playerWindows.slice(1), "spotify", "A Song", away, false) === null,
            "the media card goes to the player's own window before one that only names it in a title, and a player that can raise itself is not guessed from titles")
        const playingWindows = [
            { ref: "mail", cls: "chromium", initialClass: "chromium", title: "Inbox - Chromium", wsId: 3, wsRef: 3, focusRank: 0 },
            { ref: "video", cls: "chromium", initialClass: "chromium", title: "Night Drive - YouTube - Chromium", wsId: 2, wsRef: 2, focusRank: 4 }
        ]
        root._check(WindowActions.mediaPlayerSource(playingWindows, "chromium", "Night Drive", away)?.ref === "video"
                && WindowActions.mediaPlayerSource(playingWindows, "chromium", "Night Drive", away, false)?.ref === "video"
                && WindowActions.mediaPlayerSource(playingWindows, "chromium", "Another Song", away)?.ref === "mail"
                && WindowActions.isBrowser("zen") && !WindowActions.isBrowser("spotify"),
            "of a browser's two windows the media card goes to the one whose title carries the track, and to the last used one when neither does")
        const byStartup = WindowActions._resolveByDesktopEntry(
            matchingClients, "Probe.desktop", function(identity) {
                return identity === "probe"
                    ? { startupClass: "org.example.Startup", id: "missing" } : null
            })
        const byDesktopId = WindowActions._resolveByDesktopEntry(
            matchingClients, "Probe", function() {
                return { startupClass: "missing", id: "org.example.App.desktop" }
            })
        root._check(byStartup?.ref === "elsewhere" && byDesktopId?.ref === "here"
                && WindowActions._resolveByDesktopEntry(
                    matchingClients, "", function() { return ({}) }) === null,
            "desktop-entry matching tries startup class, desktop id and empty input safely")
        root._check(WindowActions._matchNotificationClient({
                    appName: "org.example.App", hints: { "desktop-entry": "Org.Example.Launcher.desktop" }
                }, false, matchingClients, id => id === "Org.Example.Launcher"
                    ? { startupClass: "org.example.Startup" } : null)?.ref === "elsewhere",
            "an explicit desktop-entry hint uses the launcher's StartupWMClass ahead of the reported app name")
        const browserWindows = [
            { ref: "suffix", wsId: 1, wsRef: elsewhereRef, cls: "com.example.OtherFirefox", focusRank: 0 },
            { ref: "exact", wsId: 2, wsRef: hereRef, cls: "firefox", focusRank: 8 }
        ]
        root._check(WindowActions._matchNotificationClient({ appName: "Firefox" }, false, browserWindows)?.ref === "exact",
            "an exact notification app match outranks a class that merely ends with the same name")

        const terminals = [
            { ref: "a", wsId: 2, wsRef: 2, pid: 11, cls: "kitty", title: "* fix the login page", focusRank: 1 },
            { ref: "b", wsId: 3, wsRef: 3, pid: 12, cls: "kitty", title: "* write the release notes", focusRank: 2 },
            { ref: "c", wsId: 3, wsRef: 3, pid: 13, cls: "firefox", title: "Inbox", focusRank: 3 }
        ]
        const sureSource = (n, windows) => WindowActions._matchNotificationClient(n, false, windows ?? terminals, () => null, true)?.ref
        root._check(sureSource({ appName: "kitty", summary: "Write the release notes" }) === "b"
                && sureSource({ appName: "Some Agent", summary: "fix the login page" }) === "a"
                && sureSource({ appName: "Some Agent", summary: "Inbox" }) === undefined
                && sureSource({ appName: "Some Agent", summary: "* f" }) === undefined
                && WindowActions._matchNotificationClient({ appName: "kitty", summary: "done" }, false, terminals, () => null) !== null
                && sureSource({ appName: "kitty", summary: "done" }) === undefined
                && sureSource({ appName: "kitty", summary: "done" }, terminals.map(w => Object.assign({}, w, { wsRef: 3 }))) === "a"
                && sureSource({ appName: "firefox", summary: "done" }) === "c",
            "a window's title tells apart the windows of one app, and with nothing to tell them apart no workspace is named")
        const sourcesWas = [NotificationSources._sources, NotificationSources._waiting]
        NotificationSources._sources = [{ id: 7, ref: "a", pid: 11, cls: "kitty" }, { id: 8, ref: "b", pid: 12, cls: "kitty" }]
        const reused = terminals.map(w => Object.assign({}, w, { pid: w.pid + 100 }))
        root._check(NotificationSources.marked([7, 8], terminals, [1]).join() === "2,3"
                && NotificationSources.marked([7, 8], terminals, [3]).join() === "2"
                && NotificationSources.marked([7, 9], terminals, [2]).length === 0
                && NotificationSources._windowOf(8, terminals)?.ref === "b"
                && NotificationSources._windowOf(8, reused) === null,
            "a notification marks its window's workspace until that is on screen or the window is gone, and history goes back to that window")
        NotificationSources._waiting = [7, 8]
        NotificationSources.unmark(7)
        root._check(NotificationSources._waiting.join() === "8", "dismissing a notification by hand takes its own mark away")
        NotificationSources._waiting = [7, 8]
        Notifications._unmarkRow({ id: 7, sessionCurrent: false })
        Notifications._unmarkRow({ id: 8, sessionCurrent: true })
        root._check(NotificationSources._waiting.join() === "7",
            "removing this session's row from history takes its mark away, an older row with the same id does not")
        NotificationSources._sources = sourcesWas[0]
        NotificationSources._waiting = sourcesWas[1]

        root._check(Motion.allowsMotion(false, false)
                && !Motion.allowsMotion(true, false)
                && !Motion.allowsMotion(false, true),
            "visible motion is disabled by idle and reduce-motion states")

        const pulseReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        const pulseLoop = pulseLoopFactory.createObject(root, {
            target: pulseTarget, targetProperty: "value", active: true,
            duration: 50, restValue: 1
        })
        root._check(pulseLoop !== null && pulseLoop.running,
            "a positive-duration pulse starts while motion is allowed")
        pulseLoop.duration = 0
        root._check(!pulseLoop.running && pulseTarget.value === 1,
            "a live pulse settles instead of restarting as a zero-duration infinite loop")
        pulseLoop.destroy()
        // an alert that settles mid-swing: a dim pulse (1 -> 0.4) caught at 0.6
        const easingPulse = pulseLoopFactory.createObject(root, {
            target: pulseTarget, targetProperty: "value", active: true, duration: 400, peak: 0.4, floor: 1, restValue: 1
        })
        pulseTarget.value = 0.6
        easingPulse.active = false
        root._check(easingPulse !== null && !easingPulse.running && pulseTarget.value === 0.6
                && easingPulse._settle.running && easingPulse._settle.to === 1
                && easingPulse._settle.duration === Math.round(400 * Math.min(1, Math.abs(0.6 - 1) / Math.abs(0.4 - 1))),
            "a pulse stopped mid-swing eases back to rest at its own pace instead of jumping there")
        easingPulse.active = true
        root._check(easingPulse.running && !easingPulse._settle.running,
            "a pulse that starts again takes over from its easing back to rest")
        easingPulse.destroy()
        pulseTarget.value = 1

        // under a fullscreen window nothing draws a frame, and a job left in flight there stops every Timer
        ShellSettings.reduceMotion = false
        const unseenWas = Motion.unseen
        const motionHost = motionHostFactory.createObject(root)
        const unseenGlide = smoothGlideFactory.createObject(root, { target: 0, duration: 240 })
        unseenGlide.target = 360
        const unseenPulse = pulseLoopFactory.createObject(root, {
            target: pulseTarget, targetProperty: "value", active: true, duration: 50, restValue: 1
        })
        const pulsing = unseenPulse.running
        Motion.unseen = true
        motionHost.v = 100
        root._check(motionHost.v === 100 && unseenGlide.value === 360
                && pulsing && !unseenPulse.running && pulseTarget.value === 1 && !Motion.allowsMotion(false, false),
            "while a fullscreen window hides the shell, changes land at once, glides snap and loops rest")
        Motion.unseen = unseenWas
        motionHost.destroy()
        unseenGlide.destroy()
        unseenPulse.destroy()
        ShellSettings.reduceMotion = pulseReduceWas

        const workspaceMarker = workspaceMarkerFactory.createObject(root)
        root._check(workspaceMarker !== null && workspaceMarker._motionAllowed(),
            "the active workspace marker permits effects while visible and awake")
        workspaceMarker.barActive = false
        root._check(!workspaceMarker._motionAllowed(),
            "a sleeping bar suppresses workspace marker effects")
        workspaceMarker._tapScale = 1.12
        workspaceMarker._moveScale = 1.08
        workspaceMarker._specialScale = 1.05
        workspaceMarker._glint = 0.4
        workspaceMarker._settleMotion()
        root._check(workspaceMarker._tapScale === 1
                && workspaceMarker._moveScale === 1
                && workspaceMarker._specialScale === 1
                && workspaceMarker._glint === -1.15,
            "retiring workspace effects restores every animated marker value")
        workspaceMarker.destroy()

        const unseenMarker = workspaceMarkerFactory.createObject(root)
        const markerUnseenWas = Motion.unseen, markerReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        Motion.unseen = false
        unseenMarker._glint = 0.4
        Motion.unseen = true
        root._check(unseenMarker._glint === -1.15, "a bar going unseen settles the workspace marker's motion")
        Motion.unseen = markerUnseenWas
        ShellSettings.reduceMotion = markerReduceWas
        unseenMarker.destroy()

        const glideMarker = workspaceMarkerFactory.createObject(root, { style: "dot" })
        const travel = glideMarker._travel, lead = glideMarker._lead, resting = glideMarker.width
        glideMarker.targetX = 100
        root._check(travel.running && glideMarker.x === 0,
            "a workspace switch glides the marker instead of jumping to the new cell")
        for (let i = 0; i < 5; i++) { travel._advance(1 / 240); lead._advance(1 / 240) }
        root._check(glideMarker.x === travel.value && Math.abs(glideMarker.x + glideMarker.width - resting - lead.value) < 0.01
                && lead.value > travel.value,
            "the marker's front edge runs ahead and its back edge follows")
        const outward = travel._velocity
        glideMarker.targetX = 0
        travel._advance(1 / 240)
        root._check(outward > 0 && glideMarker.x > 0 && glideMarker.x < 100
                && travel._velocity > -outward,
            "switching back mid-travel slows the marker through the turn instead of reversing in one frame")
        glideMarker.paging = true
        glideMarker.targetX = 300
        root._check(glideMarker.x === 300 && glideMarker.width === resting && !travel.running,
            "a page change still places the marker at once")
        glideMarker.destroy()

        const lineHost = Qt.createQmlObject("import QtQuick; Item { y: 2 }", root)
        const lineMarker = workspaceMarkerFactory.createObject(lineHost, { style: "bar" })
        lineMarker._dpr = 1.25
        const lineTop = lineMarker.mapToItem(null, 0, 0).y * 1.25
        const lineBottom = lineMarker.mapToItem(null, 0, lineMarker.height).y * 1.25
        root._check(Math.abs(lineTop - Math.round(lineTop)) < 0.01
                && Math.abs(lineBottom - Math.round(lineBottom)) < 0.01
                && Math.round(lineBottom - lineTop) === 4,
            "the line marker sits on whole device pixels at 1.25, four of them tall")
        lineMarker.destroy()
        lineHost.destroy()

        const hitCell = workspaceButtonFactory.createObject(root, {
            wsId: 3, monitorReady: true, active: false, occupied: true,
            urgent: false, apps: [], iconSize: 14,
            cellWidth: 26, rowHeight: 24, barActive: true,
            paging: false, markerCovers: true,
            hitTop: 6, hitBottom: 6, hitGap: 3
        })
        const hit = root._findTrayNode(hitCell, item => item.objectName === "workspace-hit")
        root._check(hit && hit.x === -1.5 && hit.y === -6 && hit.width === 29 && hit.height === 36
                && hit.data.filter(o => o.cursorShape !== undefined).length === 2,
            "a workspace's click target spans the bar's height and half the gap to each neighbour")
        hitCell.destroy()
        const hitTick = workspaceUrgentTickFactory.createObject(root, {
            liveId: 9, rowHeight: 24, barActive: true, hitTop: 6, hitBottom: 6
        })
        const tickHit = root._findTrayNode(hitTick, item => item.objectName === "workspace-tick-hit")
        root._check(tickHit && tickHit.y === -6 && tickHit.height === 36 && tickHit.width === hitTick.width
                && tickHit.data.filter(o => o.cursorShape !== undefined).length === 2,
            "the off-page urgent arrow's click target spans the bar's height too")
        hitTick.destroy()
        const tallStrip = workspaceStripFactory.createObject(root)
        const stripRow = root._findTrayNode(tallStrip, item => item.objectName === "workspace-strip")
        root._check(tallStrip.implicitHeight === Metrics.barHeight && tallStrip._rowY > 0
                && Math.abs(tallStrip._rowY + tallStrip.btnH + tallStrip._rowBelow - tallStrip.height) < 0.01
                && Math.abs(tallStrip._rowY - tallStrip._rowBelow) < 0.01
                && stripRow && stripRow.y === tallStrip._rowY && stripRow.height === tallStrip.btnH,
            "the workspace strip takes the bar's height and keeps its row centred in it")
        // a floating bar's widgets run into its edge gap (Metrics.barWidgetReach); Qt only delivers a point there to a
        // button's click target if every box on the way contains it, so the row must span the widget, not the strip
        tallStrip.height = Metrics.barHeight + 16
        const reachRow = root._findTrayNode(tallStrip, item => item.objectName === "workspace-row")
        root._check(reachRow && reachRow.mapToItem(tallStrip, 0, 0).y === 0 && reachRow.height === tallStrip.height
                && stripRow.y === tallStrip._rowY && Math.abs(tallStrip._rowY - tallStrip._rowBelow) < 0.01,
            "in a taller bar box the workspace row spans it, and the buttons stay centred")
        tallStrip.destroy()
        const modeStrip = workspaceStripFactory.createObject(root)
        const modeChip = root._findTrayNode(modeStrip, item => item.objectName === "workspace-submap")
        const modeRow = root._findTrayNode(modeStrip, item => item.objectName === "workspace-row")
        const modeRestW = modeStrip.implicitWidth
        const modeRestHidden = modeChip && !modeChip.visible && modeChip.collapsed
        modeStrip._mode = "resize"
        const modeShown = !modeChip.collapsed && modeChip.visible && modeChip.text === "resize" && modeChip.interactive
            && modeChip.accessibleName === "Keyboard mode resize, press to leave it"
            && modeChip.parent === modeStrip && modeChip.height === modeStrip.height
            && modeRow && Math.abs(modeChip.x - (modeRow.x + modeRow.implicitWidth + modeStrip._tickRoom)) < 0.01
        modeStrip._mode = ""
        root._check(modeRestHidden && modeShown && modeChip.collapsed && !modeChip.interactive && modeChip.text === "resize",
            "a submap shows as a keyboard mode after the workspaces, and its name stays while the chip folds away")
        modeStrip.destroy()
        {
            const keys = ["reduceMotion", "neutralTheme", "baseTone", "barOpacity", "highContrast", "wsUrgentPulse"]
            const saved = keys.map(key => ShellSettings[key])
            ShellSettings.reduceMotion = true
            ShellSettings.neutralTheme = true
            ShellSettings.baseTone = "charcoal"
            ShellSettings.barOpacity = 0.58
            ShellSettings.highContrast = false
            ShellSettings.wsUrgentPulse = false
            const overWhite = Theme.mix(Qt.color("#ffffff"), Theme.background, Math.max(Theme.panelOpacity, Theme.glassFloor))
            const overBlack = Theme.mix(Qt.color("#000000"), Theme.background, Math.max(Theme.panelOpacity, Theme.glassFloor))
            const legible = ink => Math.min(Theme.contrastRatio(ink, overWhite), Theme.contrastRatio(ink, overBlack))
            const urgentCell = workspaceButtonFactory.createObject(barFixtureHost, {
                wsId: 7, monitorReady: true, active: false, occupied: true,
                urgent: true, apps: [], iconSize: 14,
                cellWidth: 26, rowHeight: 24, barActive: true,
                paging: false, markerCovers: true
            })
            const number = root._findTrayNode(urgentCell, item => item.text === "7" && item.font !== undefined)
            const urgentTick = workspaceUrgentTickFactory.createObject(barFixtureHost, {
                liveId: 9, rowHeight: 24, barActive: true
            })
            const arrow = root._findTrayNode(urgentTick, item => item._hot !== undefined)
            root._check(legible(Theme.barWarning) < 4.49 && number !== null && arrow !== null
                    && legible(number.color) >= 4.49 && legible(arrow.color) >= 4.49,
                "an urgent workspace's number and its off-page arrow are words: a label's contrast on a see-through bar, not a mark's")
            urgentCell.destroy()
            urgentTick.destroy()
            for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
        }
    }

    function _checksBarPills(): void {
        const pill = pillFactory.createObject(root)
        pill._ready = true
        pill.interactive = true
        let activations = 0
        pill.activated.connect(() => activations++)
        pill.Accessible.pressAction()
        root._check(activations === 1, "an awake bar pill accepts its accessible action")
        root._check(pill !== null && pill.motionActive,
            "an awake pill on a visible bar permits content motion")
        pill.glyph = "b"
        root._check(pill._shownGlyph === "a",
            "an awake pill animates a glyph swap instead of jumping to it")
        pill.hoverActive = true
        pill.barActive = false
        pill.Accessible.pressAction()
        root._check(activations === 1 && !pill.Accessible.focusable,
            "a sleeping bar pill rejects accessible activation")
        root._check(!pill.motionActive && pill._shownGlyph === "b",
            "a sleeping bar lands the pending glyph without animating")
        root._check(!pill.hoverEnabled && !pill.expanded && !pill.hoverActive,
            "a sleeping pill clears a previously revealed hover value")
        pill.barActive = true
        pill.hoverActive = true
        pill.collapsed = true
        pill.Accessible.pressAction()
        root._check(activations === 1,
            "a fading bar pill rejects activation before its width finishes collapsing")
        root._check(!pill.hoverEnabled && !pill.expanded && !pill.motionActive,
            "a collapsing pill stops revealing values and animating content")
        pill.collapsed = false
        pill.hoverActive = true
        pill.enabled = false
        pill.Accessible.pressAction()
        root._check(activations === 1, "a disabled bar pill rejects accessible activation")
        root._check(!pill.hoverEnabled && !pill.hoverActive,
            "a disabled pill clears hover state even without a pointer exit")
        pill.enabled = true
        {
            const hoverRow = pill.children.find(item => typeof item.forceLayout === "function")
            pill.shrinkDelay = 2400
            pill.text = Qt.binding(() => pill.expanded ? "English (US)" : "us")
            pill.hoverActive = true
            hoverRow.forceLayout()
            const revealedW = pill.rowWidth
            root._check(pill.expanded && pill._minW >= revealedW,
                "a hover reveal widens the pill to its full label")
            pill.hoverActive = false
            hoverRow.forceLayout()
            root._check(!pill.expanded && pill._minW <= pill.rowWidth && pill.rowWidth < revealedW,
                "a hover reveal closes without holding the wide label's width")
            pill.shrinkDelay = 600
        }
        {
            const held = pillFactory.createObject(root, { text: "12.4 MB/s" })
            const heldRow = held.children.find(item => typeof item.forceLayout === "function")
            heldRow.forceLayout()
            held.width = heldRow.width + held.horizontalPadding * 2 + 30
            const pinned = heldRow.x === held.horizontalPadding
            // as in the first frame of a hover reveal: the reading has grown, the width has not caught up
            held.width = heldRow.width + held.horizontalPadding * 2 - 20
            const revealing = heldRow.x === held.horizontalPadding && held.clip
            held.collapsed = true
            const folding = heldRow.x < held.horizontalPadding && heldRow.width > 0
            held.collapsed = false
            root._check(pinned && revealing && folding && heldRow.x < held.horizontalPadding,
                "an open pill keeps its content at its padding while its edge uncovers a longer reading, and folds it into the centre and out of it")
            held.destroy()
        }
        {
            const motionWas = ShellSettings.reduceMotion
            ShellSettings.reduceMotion = true
            const narrow = pillFactory.createObject(root, { text: "" })
            const wide = pillFactory.createObject(root, { text: "A long reading on a wide pill" })
            const capOf = p => p.children.find(item => item.hot !== undefined && item.selected !== undefined)
            const caps = [capOf(narrow), capOf(wide)]
            const at = () => caps.map(c => c.parent.width - c.width)
            const rest = at()
            caps.forEach(c => c.hot = true)
            const hot = at()
            const shown = caps.every(c => c.opacity === 1 && c.visible)
            caps.forEach(c => { c.hot = false; c.pressed = true })
            const pressed = at()
            root._check(caps.every(c => c !== undefined) && wide.width > narrow.width * 3
                    && rest.every(d => d === 2) && hot.every(d => d === 0) && shown
                    && pressed.every(d => Math.abs(d - 0.8) < 1e-6),
                "the bar's hover capsule settles the same pixel onto a narrow pill and a wide one, and dips less on a press")
            narrow.destroy()
            wide.destroy()
            ShellSettings.reduceMotion = false
            const lv = pillFactory.createObject(root, { text: "45% · A long output name",
                levelValue: 1, levelVisible: true, shrinkDelay: 0 })
            lv._ready = true
            const lvRow = lv.children.find(item => typeof item.forceLayout === "function")
            const track = lv.children.find(item => item.height === 2 && item.children.length === 2)
            const glide = lv.data.find(item => item.precision !== undefined && item._advance !== undefined)
            lv.text = "45%"
            lvRow.forceLayout()
            let worst = 0, steps = 0
            for (; steps < 12 && glide && glide.running; steps++) {
                glide._advance(0.016)
                worst = Math.max(worst, track.children[1].width - track.width)
            }
            root._check(track !== undefined && steps > 3 && worst < 1,
                "a pill's level fill keeps inside its track while the pill shrinks, not " + Math.round(worst) + " px past it")
            lv.destroy()

            // the system monitor's hover: its first reading grows in the middle of the row, between glyphs
            const sp = pillFactory.createObject(root, { text: "20%", reserveText: "00%", shrinkDelay: 0,
                segments: [{ glyph: "b", text: "50°", reserve: "00°" }] })
            sp._ready = true
            const spRow = sp.children.find(item => typeof item.forceLayout === "function")
            const glidesOf = obj => (obj.data ?? []).reduce((out, it) =>
                out.concat(it._advance !== undefined && it.precision !== undefined ? [it] : [], it.data ? glidesOf(it) : []), [])
            const tailOf = () => spRow.children.filter(item => item._finalW !== undefined).pop()
            const settle = () => { sp.width = Math.ceil(sp.implicitWidth); spRow.forceLayout() }
            // the trailing reading's distance from the pill's far edge, which stays put in a right-hand zone
            const tailGap = () => sp.width - (tailOf().mapToItem(sp, 0, 0).x)
            settle()
            const restGap = tailGap()
            sp.text = "12 GB of 62 GB"
            // the relayout a real frame does before the first glide step
            spRow.forceLayout()
            const finalAtOnce = sp.rowWidth > 100
            let drift = 0, frames = 0
            const targets = []
            for (; frames < 40 && glidesOf(sp).some(g => g.running); frames++) {
                glidesOf(sp).forEach(g => g._advance(0.016))
                // read before the relayout: the Row measures at polish, after the glide step in the same frame
                targets.push(sp.rowWidth)
                settle()
                drift = Math.max(drift, Math.abs(tailGap() - restGap))
            }
            root._check(tailOf() !== undefined && finalAtOnce && frames > 3 && drift < 1.5,
                "a reading growing between a pill's glyphs uncovers in place: the readings after it hold within a pixel, not "
                    + Math.round(drift) + " px")
            root._check(targets.length > 3 && targets.every(w => w === sp.rowWidth)
                    && sp.rowWidth === Math.ceil(spRow.implicitWidth),
                "a segmented pill heads for the row's laid-out width through its readings' glides, between relayouts too: "
                    + [...new Set(targets)].join(", ") + " for " + Math.ceil(spRow.implicitWidth))
            sp.destroy()

            root._check(lv.concealsAs("45% · Speakers", "45%", true) && lv.concealsAs("45%", "", true)
                    && !lv.concealsAs("100%", "10%", false) && !lv.concealsAs("45% · Speakers", "46%", true)
                    && !lv.concealsAs("45%", "45% · Speakers", true),
                "only a reading cut back to its own start as a hover closes is drawn on the way out")
            const gp = pillFactory.createObject(root)
            gp.text = Qt.binding(() => gp.expanded ? "45% · Speakers" : "45%")
            gp._ready = true
            const gpRow = gp.children.find(item => typeof item.forceLayout === "function")
            const gpGlide = gp.data.find(item => item.precision !== undefined && item._advance !== undefined)
            gp.hoverActive = true
            gpRow.forceLayout()
            gpGlide._snap()
            const openW = gp.width
            discoveryClock.wait(1)
            gp.hoverActive = false
            gpRow.forceLayout()
            const ghost = root._findTrayNode(gp, item => item.text === "45% · Speakers" && item.visible)
            const drawnShort = root._findTrayNode(gp, item => item !== gp && item.text === "45%" && item.visible)
            const closing = gp._ghostText === "45% · Speakers" && ghost !== null && drawnShort === null
                && gpGlide.running && gp.clip
            for (let i = 0; i < 200 && gpGlide.running; i++) gpGlide._advance(0.016)
            const settled = gp._ghostText === "" && gp.width < openW && !gp.clip
                && root._findTrayNode(gp, item => item !== gp && item.text === "45%" && item.visible) !== null
            gp._expandedBefore = false
            gp.text = "46%"
            root._check(closing && settled && gp._ghostText === "",
                "a hover closing keeps the cut-back reading drawn until the pill's edge has closed over it, and a new value never lingers")
            gp.destroy()

            // the pointer moving from one pill to the next inside a zone keeps the first one's detail open. The pointer is
            // stood in for: under a loaded check.sh synthetic moves stopped reaching the zone at all. Measured with real
            // moves in a standalone walk: aimed at a neighbour's centre, 1 of 3 landed before, 3 of 3 after
            // a widget switched on later unfolds out of nothing; the zone's first widgets and a reorder's rebuilt ones do not
            {
                const growZone = Qt.createComponent("modules/bar/BarZone.qml").createObject(barFixtureHost, {
                    orderKeys: ["network"], compact: false, height: 36,
                    widgetComponents: { network: detailPillFactory, volume: detailPillFactory }
                })
                const pillsOf = () => {
                    const out = []
                    const walk = it => { if (it.holdOpen !== undefined) out.push(it); for (const c of it.children) walk(c) }
                    walk(growZone)
                    return out
                }
                const firstWide = pillsOf().length === 1 && pillsOf()[0].implicitWidth > 0
                const builtDeadline = Date.now() + 1000
                while ((!growZone._built || growZone.visibleKeys.length !== 1) && Date.now() < builtDeadline) discoveryClock.wait(10)
                growZone.orderKeys = ["network", "volume"]
                const pills = pillsOf()
                const fresh = pills.find(p => p.implicitWidth === 0 && p._unfoldPending)
                const kept = pills.find(p => p !== fresh)
                const startDeadline = Date.now() + 1000
                while (fresh && fresh._unfoldPending && Date.now() < startDeadline) discoveryClock.wait(5)
                const glide = fresh ? fresh.data.find(it => it.precision !== undefined && it._advance !== undefined) : null
                if (glide) for (let i = 0; i < 3; i++) glide._advance(0.016)
                const opening = fresh && fresh.implicitWidth > 0 && glide && glide.value < glide.target
                root._check(firstWide, "a bar zone's first widgets arrive with the bar, whole")
                root._check(pills.length === 2 && fresh !== undefined && opening,
                    "a bar widget switched on later unfolds out of nothing instead of landing whole")
                root._check(pills.length === 2 && kept !== undefined && kept !== fresh && kept.implicitWidth > 0,
                    "a widget rebuilt in place by a reorder arrives whole")
                growZone.destroy()
            }
            root._checkZoneHolds()
            // a widget folding away keeps its layout until the fold ends; its divider goes as the fold starts, beside it
            {
                const foldZone = Qt.createComponent("modules/bar/BarZone.qml").createObject(barFixtureHost, {
                    orderKeys: ["network", "volume"], compact: false, height: 36,
                    widgetComponents: { network: foldingWidgetFactory, volume: foldingWidgetFactory }
                })
                const deadline = Date.now() + 1000
                while (foldZone.visibleKeys.length !== 2 && Date.now() < deadline) discoveryClock.wait(10)
                const both = foldZone.visibleKeys.length === 2
                const folding = root._findTrayNode(foldZone, item => item.fading !== undefined)
                folding.fading = true
                folding.show = false
                discoveryClock.wait(10)
                root._check(both && folding.layoutVisible && foldZone.visibleKeys.length === 1,
                    "a bar widget folding away gives up its divider as the fold starts, not in one step after it")
                foldZone.destroy()
            }
            // a title cut to a sliver leaves with its dividers, and the room they free alone does not bring it back
            {
                const was = { mode: ShellSettings.barSeparatorMode, title: ShellSettings.showWindowTitle }
                ShellSettings.barSeparatorMode = "widgets"
                ShellSettings.showWindowTitle = true
                const squeezeZone = Qt.createComponent("modules/bar/BarZone.qml").createObject(barFixtureHost, {
                    orderKeys: ["network", "windowTitle", "volume"], compact: false, height: 36,
                    widgetComponents: { network: barCenterFactory, windowTitle: barFlexibleFactory, volume: barCenterFactory }
                })
                const keysAre = keys => squeezeZone.visibleKeys.join(",") === keys
                const settle = keys => {
                    const deadline = Date.now() + 1000
                    while (!keysAre(keys) && Date.now() < deadline) discoveryClock.wait(10)
                    return keysAre(keys)
                }
                const all = "network,windowTitle,volume"
                const whole = settle(all)
                const title = root._findTrayNode(squeezeZone, item => item.preferredWidth !== undefined)
                squeezeZone.textFitScale = 0.1
                const out = settle("network,volume") && title.layoutWidthLimit === 0 && title.implicitWidth === 0
                // inside the room the two dividers free: still out
                squeezeZone.textFitScale = (2 * Metrics.glyphSlotWidth + Metrics.dividerSpanFor(false)) / 180
                discoveryClock.wait(40)
                const held = keysAre("network,volume") && title.layoutWidthLimit === 0
                squeezeZone.textFitScale = 0.8
                const back = settle(all) && title.layoutWidthLimit === 144
                title.preferredWidth = 26
                squeezeZone.textFitScale = 0.9
                discoveryClock.wait(40)
                const shortKept = keysAre(all) && title.layoutWidthLimit === 23
                root._check(whole && out && held && back,
                    "a title cut below two glyphs leaves the bar with its dividers and returns only past the room they free")
                root._check(shortKept, "a short title trimmed a little keeps its place and dividers")
                squeezeZone.destroy()
                ShellSettings.barSeparatorMode = was.mode
                ShellSettings.showWindowTitle = was.title
            }
            const valuesWas = ShellSettings.valuesOnHover
            ShellSettings.valuesOnHover = false
            const zone = Qt.createComponent("modules/bar/BarZone.qml").createObject(barFixtureHost, {
                orderKeys: ["network", "volume"], compact: false, height: 36,
                widgetComponents: { network: detailPillFactory, volume: detailPillFactory }
            })
            const netPill = zone ? root._findTrayNode(zone, item => item.holdOpen !== undefined) : null
            const volPill = zone ? root._findTrayNode(zone, item => item.holdOpen !== undefined && item !== netPill) : null
            // the slot's key, read from the pill's own Loader: the hold is claimed by key
            const keyOf = pill => pill?.parent?.loadedKey ?? ""
            let held = false, bound = false, closed = false, alone = false, handed = false, kept = false
            if (netPill && volPill && netPill !== volPill) {
                zone.pointerInside = true
                zone.claimHold(keyOf(volPill))
                bound = volPill.holdOpen && !netPill.holdOpen
                volPill.hoverActive = true
                volPill._pointerChanged(false)
                held = volPill.expanded
                // settling on the next widget hands it the hold, and the detail left behind closes
                netPill.hoverActive = true
                zone.claimHold(keyOf(netPill))
                handed = !volPill.holdOpen && !volPill.expanded && netPill.holdOpen && netPill.expanded
                netPill._pointerChanged(false)
                kept = netPill.expanded
                zone.pointerInside = false
                closed = !netPill.holdOpen && !volPill.expanded && !netPill.expanded
                volPill.hoverActive = true
                volPill._pointerChanged(false)
                alone = !volPill.expanded
            }
            root._check(bound && held && closed && alone,
                "a pill's hover detail stays open while the pointer moves on inside its bar zone, and every one closes as it leaves")
            root._check(handed && kept,
                "settling on another widget in the zone closes the detail left behind, so only one shows at a time")
            // hung from the right, a detail to the right of the widget settled on stays: folding it would slide that widget away
            let rightKept = false, rightLeft = false
            if (netPill && volPill && netPill !== volPill) {
                zone.anchoredAt = Qt.AlignRight
                zone.pointerInside = true
                zone.claimHold(keyOf(volPill))
                zone.claimHold(keyOf(netPill))
                rightKept = volPill.holdOpen && netPill.holdOpen
                zone._heldKeys = []
                zone.claimHold(keyOf(netPill))
                zone.claimHold(keyOf(volPill))
                rightLeft = !netPill.holdOpen && volPill.holdOpen
                zone.pointerInside = false
                zone.anchoredAt = Qt.AlignLeft
            }
            root._check(rightKept && rightLeft && !netPill.holdOpen && !volPill.holdOpen,
                "in a zone hung from the right, a detail folding never slides the widget settled on; the rest close on leaving")
            // a popup opened from the zone takes the pointer; the details it found open wait for it to close
            let popupHeld = false, popupBridged = false, popupReleased = false, elsewhere = false
            if (netPill && volPill && netPill !== volPill) {
                const openWas = OverlayCoordinator._openCount
                zone.pointerInside = true
                zone.claimHold(keyOf(volPill))
                volPill.hoverActive = true
                OverlayCoordinator._openCount = 1
                zone.pointerInside = false
                volPill._pointerChanged(false)
                popupHeld = volPill.expanded && zone.holding
                OverlayCoordinator._openCount = 0
                // the pointer is heard again only after the popup lets go: the detail waits that gap out
                popupBridged = volPill.expanded && zone.holding && zone._popupRelease.running
                zone._popupRelease.stop()
                popupReleased = !volPill.expanded && !zone.holding
                // a popup opened while the pointer was elsewhere holds nothing here
                OverlayCoordinator._openCount = 1
                elsewhere = !zone.holding
                OverlayCoordinator._openCount = openWas
            }
            root._check(popupHeld && popupBridged && popupReleased && elsewhere,
                "a popup opened from a bar zone keeps the details it found open until the pointer is back after it closes, and one opened elsewhere holds none")
            zone?.destroy()
            ShellSettings.valuesOnHover = valuesWas
            ShellSettings.reduceMotion = motionWas
        }
        pill.text = "A current label"
        pill.animateText = true
        root._check(root._showsText(pill, "A current label"),
            "enabling animated pill text keeps the current label visible")
        pill.glyph = "c"
        pill.animateGlyph = false
        root._check(pill._shownGlyph === "c",
            "disabling glyph motion settles the latest icon")
        const label = root._findTrayNode(pill, item => item._hasShownText !== undefined
            && item._shown !== undefined)
        const swap = label?.parent.data.find(item => item.animations?.length === 3)
        let swaps = 0
        if (swap) swap.started.connect(() => swaps++)
        pill.text = "First reading"
        pill.text = "Second reading"
        pill.text = "Latest reading"
        root._check(swap && swaps === 1,
            "rapid pill readings share a text fade instead of postponing it with every update")
        pill.destroy()

        const rolling = rollingTextFactory.createObject(root)
        root._check(rolling !== null, "a rolling readout builds")
        rolling._ready = true
        rolling.text = "two"
        root._check(rolling.clip, "an awake readout rolls between two values")
        rolling.animate = false
        root._check(!rolling.clip && rolling._shown === "two",
            "a sleeping readout drops the roll and lands on the value")
        rolling.tabularDigits = true
        rolling.reserveText = "00"
        rolling.text = "11"
        const clockDigitWidth = rolling.implicitWidth
        rolling.text = "88"
        root._check(rolling.implicitWidth === clockDigitWidth,
            "tabular clock digits hold their width across a digit change")
        rolling.text = "9"
        root._check(rolling.implicitWidth === clockDigitWidth,
            "a one-digit 12-hour hour retains the two-digit clock slot")
        rolling.destroy()

        const seconds = collapsingTextFactory.createObject(root)
        seconds.text = ":11"
        const secondsWidth = seconds.width
        seconds.text = ":58"
        root._check(seconds.width === secondsWidth,
            "seconds reserve space using the same numeral features as their text")
        seconds.text = ":100"
        root._check(seconds.width > secondsWidth && !seconds.clip,
            "a reserved readout grows rather than clipping text wider than its reserve")
        seconds.expanded = false
        root._check(seconds.width === 0, "a reserved readout still folds completely closed")
        seconds.destroy()

        const barClock = clockFactory.createObject(root)
        CalendarState.openAt(17, null, barClock)
        root._check(barClock._calendarOpen,
            "the clock reflects its open calendar even without pointer hover")
        CalendarState.close()
        root._check(!barClock._calendarOpen, "closing the calendar clears the clock's active state")
        barClock._datePeek = true
        barClock.barActive = false
        barClock.Accessible.pressAction()
        root._check(!CalendarState.open && !barClock._datePeek,
            "a sleeping clock clears its date peek and rejects opening the calendar")
        barClock.barActive = true
        barClock.enabled = false
        barClock.Accessible.pressAction()
        root._check(!CalendarState.open, "a disabled clock rejects opening the calendar")
        const digitSlot = (after) => root._findTrayNode(barClock, item => item !== after
            && item.reserveText !== undefined && item.horizontalAlignment === Text.AlignRight)
        const hourSlot = digitSlot(null), minuteSlot = digitSlot(hourSlot)
        const clock12Before = ShellSettings.clock12h, hourBefore = DateTime.cachedHour
        ShellSettings.clock12h = true
        DateTime.cachedHour = "3"
        const narrowHour = hourSlot.implicitWidth < minuteSlot.implicitWidth
        DateTime.cachedHour = "10"
        root._check(narrowHour && hourSlot.implicitWidth === minuteSlot.implicitWidth,
            "a one-digit 12-hour hour leaves no blank digit before it, and 10-12 still take two")
        ShellSettings.clock12h = clock12Before
        DateTime.cachedHour = hourBefore
        barClock.destroy()

        const statusClock = clockFactory.createObject(root)
        const statusGlyph = glyph => root._findTrayNode(statusClock, item => item.text === glyph && item.expanded !== undefined)
        const statusDndWas = ShellSettings.dnd, statusMissedWas = Notifications.missedCount
        // the bell claims no more than History holds, so the held-back ones are in it, as they would be
        const seedMissed = () => [9101, 9102].forEach(id =>
            Notifications._prependHistory({ id: id, appName: "probe", summary: "held " + id, time: Date.now() }))
        const unseedMissed = () => {
            for (let i = Notifications.historyModel.count - 1; i >= 0; i--)
                if ([9101, 9102].indexOf(Notifications.historyModel.get(i).id) >= 0) Notifications.removeFromHistory(i)
        }
        seedMissed()
        ShellSettings.dnd = false
        Notifications.presentationMode = true
        Notifications.missedCount = 2
        root._check(statusGlyph("󰐨 ").expanded && !statusGlyph("󱒃 ").expanded
                && statusGlyph("󰂛 ").expanded && Qt.colorEqual(statusGlyph("󰂛 ").color, Theme.barAccentMark)
                && statusClock.accessibleName.indexOf(", 2 missed notifications") >= 0,
            "presentation mode shows a quiet glyph and the bell takes the accent for held-back notifications")
        Idle.keepAwake = true
        root._check(!statusGlyph("󰅶 ").expanded,
            "presentation mode already keeps the screen awake, so the clock shows no second cup")
        Idle.keepAwake = false
        Notifications.presentationMode = false
        // the bar stays where it is: the zone destroyed above is still alive this turn, and its pills loop if turned
        Idle.keepAwake = true
        ShellSettings.dnd = true
        root._check(statusClock.sideName.startsWith(DateTime.cachedWeekday)
                && statusClock.sideDetail === "Keep Awake · Do Not Disturb · 2 missed notifications"
                && statusClock._marksText.startsWith("Keep Awake") && !statusClock._marksText.includes("Do Not Disturb"),
            "the side clock's card names every mode that is on, its own mark first, and a top bar's clock the first one alone")
        Idle.setKeepAwake(true, Date.now() + 3600000)
        Notifications.setDnd(true, Date.now() + 7200000)
        const timed = statusClock._marksText.startsWith("Awake until " + DateTime.clockText(new Date(Idle.keepAwakeUntil)))
            && statusClock.sideDetail.includes("Do Not Disturb until " + DateTime.clockText(new Date(Notifications.dndUntil)))
        const shareWas = Compositor.screenSharing
        Compositor.screenSharing = true
        root._check(timed && statusClock._marksText.startsWith("Sharing screen") && statusClock.sideDetail.startsWith("Sharing screen · Awake until "),
            "the clock says until when a mode is on, and a shared screen comes before them all")
        Compositor.screenSharing = shareWas
        Notifications.setDnd(false, 0)
        ShellSettings.dnd = false
        Idle.keepAwake = false
        const unseenBell = statusGlyph("󱅫 ")
        root._check(Notifications.missedCount === 2 && statusGlyph("󰂛 ") === null && unseenBell !== null
                && unseenBell.expanded && Qt.colorEqual(unseenBell.color, Theme.barAccentMark)
                && statusClock.accessibleName.indexOf(", 2 missed notifications") >= 0,
            "after the silence the held-back count stays, on a badged bell rather than Do Not Disturb's, until History opens")
        // History's retention letting one go takes it off the count, and the last one takes the bell
        unseedMissed()
        Notifications._prependHistory({ id: 9101, appName: "probe", summary: "held 9101", time: Date.now() })
        const oneLeft = Notifications.missedShown === 1 && statusClock.accessibleName.indexOf(", 1 missed notification") >= 0
        unseedMissed()
        root._check(oneLeft && Notifications.missedCount === 2 && Notifications.missedShown === 0 && !unseenBell.expanded,
            "the bell counts only missed notifications History still holds")
        Notifications.missedCount = 0
        root._check(unseenBell !== null && !unseenBell.expanded && statusClock.accessibleName.indexOf("missed") < 0,
            "with nothing missed and nothing held back the bell folds")
        ShellSettings.dnd = statusDndWas
        Notifications.missedCount = statusMissedWas
        statusClock.destroy()
        {
            const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent", "barOpacity", "highContrast"]
            const saved = keys.map(key => ShellSettings[key])
            ShellSettings.reduceMotion = true
            ShellSettings.neutralTheme = true
            ShellSettings.neutralAccentAuto = false
            ShellSettings.neutralAccent = "#23509a"
            ShellSettings.barOpacity = 0.58
            ShellSettings.highContrast = false
            Notifications.presentationMode = true
            seedMissed()
            Notifications.missedCount = 2
            const markClock = clockFactory.createObject(root)
            const bell = root._findTrayNode(markClock, item => item.text === "󰂛 " && item.expanded !== undefined)
            const activeCell = workspaceButtonFactory.createObject(barFixtureHost, {
                wsId: 2, monitorReady: true, active: true, occupied: true,
                urgent: false, apps: [], compact: false, iconSize: 14,
                cellWidth: 26, rowHeight: 24, barActive: true,
                paging: false, markerCovers: false
            })
            const activeDot = root._findTrayNode(activeCell, item => item.objectName === "workspace-dot")
            root._check(!Qt.colorEqual(Theme.barAccentMark, Theme.barAccent)
                    && bell !== null && bell.expanded && Qt.colorEqual(bell.color, Theme.barAccentMark)
                    && activeDot !== null && Qt.colorEqual(activeDot.color, Theme.barAccentMark),
                "on a see-through bar the missed-notification bell and the active workspace dot keep the accent a label gives up")
            markClock.destroy()
            activeCell.destroy()
            Notifications.presentationMode = false
            Notifications.missedCount = statusMissedWas
            unseedMissed()
            for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
        }

        const updateBadge = updatesWidgetFactory.createObject(barFixtureHost)
        updateBadge.show = true
        updateBadge.busy = true
        root._check(updateBadge.interactive,
            "package details remain reachable while an update check is running")
        updateBadge.activated()
        root._check(ControlPopupState.open && ControlPopupState.kind === "updates"
                && ControlPopupState.anchorSource === updateBadge && !MenuState.open,
            "the system updates badge drops its details down from the triggering widget")
        ControlPopupState.close()
        MenuState.close()
        updateBadge.barActive = false
        updateBadge.activated()
        root._check(!MenuState.open && !ControlPopupState.open,
            "a sleeping update badge rejects a late activation signal")
        updateBadge.destroy()

        {
            // a write through the fade's behaviour would only start a fade
            const reduceWas = ShellSettings.reduceMotion
            ShellSettings.reduceMotion = true
            const systemWas = ShellSettings.barShowSystem
            ShellSettings.barShowSystem = false
            for (const name of ["SystemWidget", "KeyboardWidget"]) {
                const pill = Qt.createComponent("modules/bar/widgets/" + name + ".qml").createObject(barFixtureHost)
                pill.shownOpacity = 0.5
                const fading = !pill.show && pill.layoutVisible === true && pill.visible && pill.opacity === 0.5
                pill.shownOpacity = 0
                root._check(fading && pill.layoutVisible === false && !pill.visible,
                    name + " keeps its bar slot while it fades out, as the other pills do, and gives it up once faded")
                pill.destroy()
            }
            ShellSettings.barShowSystem = systemWas
            ShellSettings.reduceMotion = reduceWas
        }
        {
            const capsWas = { path: InputState._capsPath, caps: InputState.capsLock }
            InputState._capsPath = "/sys/class/leds/silere-probe::capslock/brightness"
            InputState.capsLock = true
            const keys = Qt.createComponent("modules/bar/widgets/KeyboardWidget.qml").createObject(barFixtureHost)
            root._check(InputState.layout.length > 0
                    || (keys.text === "CAPS" && keys.accessibleName === "Keyboard, Caps Lock on"),
                "a keyboard pill lit only by its Caps Lock light reads and speaks without an empty layout slot")
            keys.destroy()
            InputState._capsPath = capsWas.path
            InputState.capsLock = capsWas.caps
        }
        {
            const screen = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
            const vol = Qt.createComponent("modules/bar/widgets/Volume.qml").createObject(barFixtureHost, { screen: screen })
            root._check(vol !== null && vol.warnsForOutput(false, 1) && vol.warnsForOutput(true, 2)
                    && !vol.warnsForOutput(true, 1),
                "the volume glyph warns for a dying headset unless a shown Bluetooth pill reads that lone device's charge")
            if (vol) {
                // routing only: no PipeWire is needed for the click to reach the dropdown
                const mutedWas = Audio.muted
                vol.interactive = true
                vol.collapsed = false
                vol.visible = true
                MenuState.close()
                ControlPopupState.close()
                vol.Accessible.pressAction()
                root._check(ControlPopupState.open && ControlPopupState.kind === "volume" && !MenuState.open
                        && ControlPopupState.anchorSource === vol && ControlPopupState.triggerScreen === screen
                        && Audio.muted === mutedWas,
                    "a click on the volume pill drops down its sound controls on its own screen and mutes nothing")
                vol.Accessible.pressAction()
                root._check(!ControlPopupState.open, "a second click on the volume pill closes its dropdown")
                vol.destroy()
            }
        }
    }

    function _checksUnderline(): void {
        const underline = barUnderlineFactory.createObject(root)
        root._check(underline !== null, "the reactive underline builds")
        if (underline) {
            const lineEffect = underline.children.find(child =>
                typeof child._clearNetLossFlash === "function")
            root._check(lineEffect !== undefined,
                "the reactive underline exposes its network flash reset")
            if (lineEffect) {
                const networkFlash = lineEffect.resources.find(r => r.objectName === "networkFlash")
                const networkFade = lineEffect.resources.find(r => r.objectName === "networkFade")
                root._check(networkFlash !== undefined && networkFade !== undefined,
                    "network glow animations can be inspected independently")
                const netGlowWas = ShellSettings.underlineNetGlow
                const netReduceWas = ShellSettings.reduceMotion
                ShellSettings.underlineNetGlow = true
                ShellSettings.reduceMotion = false
                lineEffect._lastNetConnected = true
                lineEffect._updateNetGlow(true, false, false)
                root._check(networkFlash.running,
                    "the first disconnect after a connected startup flashes immediately")
                lineEffect._stopTransient()
                lineEffect._lastNetConnected = true
                lineEffect._updateNetGlow(true, false, true)
                const radioOffQuiet = !networkFlash.running
                lineEffect._lastNetConnected = true
                lineEffect._updateNetGlow(true, false, false)
                root._check(radioOffQuiet && networkFlash.running,
                    "losing Wi-Fi to its own radio switched off raises no alarm; a lost cable with the radio off does")
                lineEffect._stopTransient()
                lineEffect._networkGlow = 0.3
                lineEffect._updateNetGlow(true, true, false)
                root._check(networkFade.running,
                    "reconnecting fades a visible network glow")
                lineEffect._stopTransient()
                root._check(!networkFlash.running && !networkFade.running
                        && lineEffect._networkGlow === 0,
                    "settling transient glows also stops the reconnect fade")
                lineEffect._updateNetGlow(true, true, false)
                root._check(!networkFade.running,
                    "an already dark network glow starts no reconnect animation")
                ShellSettings.reduceMotion = true
                lineEffect._networkGlow = 0.3
                lineEffect._updateNetGlow(true, true, false)
                root._check(lineEffect._networkGlow === 0 && !networkFade.running,
                    "reduced motion settles a reconnect without animating")
                ShellSettings.underlineNetGlow = false
                lineEffect._lastNetConnected = true
                ShellSettings.underlineNetGlow = true
                root._check(lineEffect._lastNetConnected === (Network.available && Network.connected),
                    "re-enabling network feedback seeds the current connection state")
                ShellSettings.underlineNetGlow = netGlowWas
                ShellSettings.reduceMotion = netReduceWas
                networkFlash.spread = 0.19
                networkFlash.bloom = 0.14
                lineEffect._clearNetLossFlash()
                root._check(networkFlash.spread === 0.28
                        && networkFlash.bloom === 0,
                    "a canceled network flash restores its spread and bloom")
                const notificationFlash = lineEffect.resources.find(r => r.objectName === "notificationFlash")
                const notifGlowWas = ShellSettings.underlineNotifGlow
                const screenshotGlowWas = ShellSettings.underlineScreenshotGlow
                ShellSettings.reduceMotion = false
                ShellSettings.underlineNotifGlow = true
                ShellSettings.underlineNetGlow = true
                ShellSettings.underlineScreenshotGlow = true
                const arrivalCount = Notifications.activeCount
                Notifications.notificationShown("Probe", "First arrival", false)
                root._check(notificationFlash.running && !lineEffect._notifCritical
                        && Notifications.activeCount === arrivalCount,
                    "a notification arrival flashes without needing the active popup count to change")
                lineEffect._stopTransient()
                Notifications.notificationShown("Probe", "Critical arrival", true)
                root._check(notificationFlash.running && lineEffect._notifCritical,
                    "the arrival signal supplies the notification's own critical color")
                const criticalWas = CpuTemp.critical
                const tempGlowWas = ShellSettings.underlineTempGlow
                ShellSettings.underlineTempGlow = true
                CpuTemp.critical = true
                underline.quiet = true
                root._check(!notificationFlash.running && !networkFlash.running
                        && lineEffect._tempSteady && lineEffect._tempGlow === 0.5,
                    "quiet idle stops underline motion while retaining a steady critical temperature warning")
                Notifications.notificationShown("Probe", "Quiet arrival", true)
                Screenshot.flashed()
                root._check(!notificationFlash.running && !lineEffect._shotActive
                        && !lineEffect._skipNextNotif && !lineEffect._canRunEventMotion(),
                    "quiet arrivals start no underline flash and leave no screenshot suppression behind")
                underline.quiet = false
                Notifications.notificationShown("Probe", "After quiet", false)
                root._check(notificationFlash.running && !lineEffect._notifCritical,
                    "the first arrival after quiet idle can flash immediately")
                CpuTemp.critical = criticalWas
                ShellSettings.underlineTempGlow = tempGlowWas
                lineEffect._stopTransient()
                lineEffect._playNotification(true)
                notificationFlash.spread = 0.19
                notificationFlash.bloom = 0.14
                lineEffect._lastNetConnected = true
                lineEffect._updateNetGlow(true, false, false)
                lineEffect._playScreenshot()
                root._check(notificationFlash.running && networkFlash.running
                        && notificationFlash.spread === 0.19 && notificationFlash.bloom === 0.14,
                    "network and screenshot arrivals preserve an active notification envelope")
                root._check(lineEffect._notifCritical
                        && lineEffect._effectColorTarget === Theme.error,
                    "a critical notification keeps its semantic color during a screenshot")
                lineEffect._clearNetLossFlash()
                root._check(notificationFlash.running && lineEffect._sweepSpread === 0.19
                        && lineEffect._bloomBoost >= 0.14,
                    "canceling a network pulse does not reset notification geometry")
                ShellSettings.underlineScreenshotGlow = false
                root._check(notificationFlash.running && notificationFlash.bloom === 0.14,
                    "disabling screenshot feedback preserves the other event envelopes")
                networkFlash.play(0)
                networkFlash.glow = 0.42
                networkFlash.bloom = 0.22
                ShellSettings.underlineNotifGlow = false
                root._check(!notificationFlash.running && networkFlash.running
                        && lineEffect._networkGlow === 0.42 && networkFlash.bloom === 0.22,
                    "disabling notification feedback preserves an active network pulse")
                lineEffect._stopTransient()
                root._check(!notificationFlash.running && !networkFlash.running
                        && notificationFlash.glow === 0 && networkFlash.glow === 0
                        && lineEffect._bloomBoost === 0 && lineEffect._sweepSpread === 0.28,
                    "settling all event envelopes leaves no geometry or glow behind")
                const fullWidthWas = ShellSettings.underlineFullWidth
                const softLayers = underline.children.filter(item => item.modelData !== undefined
                    && item.center !== undefined)
                ShellSettings.reduceMotion = true
                lineEffect._sweepCenter = 0.2
                ShellSettings.underlineFullWidth = true
                root._check(softLayers.length === 6 && softLayers.every(layer => layer.center === 0.5
                        && layer.spread === 0.46 && layer.edge === lineEffect._renderEdge),
                    "full-width underline feedback spreads every soft layer across the bar")
                ShellSettings.underlineFullWidth = false
                root._check(softLayers.every(layer => layer.center === 0.2),
                    "localized underline feedback keeps its event position when full width is turned off")
                ShellSettings.underlineFullWidth = fullWidthWas
                ShellSettings.underlineNotifGlow = notifGlowWas
                ShellSettings.underlineNetGlow = netGlowWas
                ShellSettings.underlineScreenshotGlow = screenshotGlowWas
                ShellSettings.reduceMotion = true
                lineEffect._effectColor = Qt.rgba(0.25, 0.5, 0.75, 1)
                root._check(Math.abs(lineEffect._stopColor.r - lineEffect._effectColor.r) < 0.002
                        && Math.abs(lineEffect._stopColorMid.b - lineEffect._effectColor.b) < 0.002
                        && Math.abs(lineEffect._stopColor.a - 0.9) < 0.002
                        && Math.abs(lineEffect._stopColorMid.a - 0.45) < 0.002,
                    "every underline stop derives its RGB from the same eased effect color")
                ShellSettings.reduceMotion = netReduceWas
            }
        }
        underline.destroy()
    }

    function _checksVisualizerAndRim(): void {
        const loader = mediaVisualizerFactory.createObject(barFixtureHost, { width: 200, height: 20 })
        root._check(!loader.active && !loader.item, "the visualizer stays unloaded without playback")
        // load from outside the widgets folder, as the centre and underline do, without starting Cava
        loader.active = true
        const visualizer = loader.item
        root._check(visualizer !== null, "the visualizer finds its shaders' item from another folder")
        if (!visualizer) { loader.destroy(); return }
        const band = visualizer.textBand(40, 12, 28)
        root._check(band && band.top === 0.3 && band.bottom === 0.7 && visualizer.textBand(40, -1, -1) === null
                && visualizer.textBand(40, 30, 20) === null && visualizer.textBand(40, 0, 40).top === 0.05
                && visualizer.textBand(40, 0, 40).bottom === 0.97,
            "the media wave goes quiet across the title's own band, kept inside the gradient")
        loader.textTop = 6
        loader.textBottom = 14
        root._check(Math.abs(visualizer.knees.width - 0.3) < 1e-6 && Math.abs(visualizer.knees.height - 0.7) < 1e-6,
            "the band moves with the title")
        loader.textTop = -1
        root._check(visualizer.fade === 22 && visualizer.corner < 0 && visualizer.run.x === 0 && visualizer.run.y === 200,
            "a spectrum behind a title spans its item and fades at both ends")
        const levelsWas = Media.barHeights, stoppedWas = visualizer.bars
        Media.barHeights = Array.from({ length: 20 }, (_, i) => i / 20)
        root._check(visualizer.bars === stoppedWas, "a spectrum on its way out keeps its last frame")
        visualizer._registered = true
        visualizer._registeredLowPower = visualizer.lowPower
        loader.item.presentationActive = true
        root._check(visualizer.bars === 20 && Math.abs(visualizer.levelsA.m22 - 0.25) < 1e-6
                && Math.abs(visualizer.levelsB.m11 - 0.8) < 1e-6 && visualizer.levelsB.m21 === 0
                && Math.abs(visualizer.loud - 0.475) < 1e-6 && visualizer.mesh.resolution.width === 162,
            "every level reaches the shader in its place, sixteen to a matrix")
        visualizer._registered = false
        loader.item.presentationActive = false
        Media.barHeights = levelsWas
        visualizer.followRim = true
        visualizer.rimRadius = 16
        root._check(visualizer.corner === 16 && visualizer.run.x === 16 && visualizer.run.y === 184 && visualizer.fade === 12,
            "a rim spectrum runs straight between its corner arcs and fades over them")
        visualizer.rimRadius = 400
        root._check(visualizer.corner === 100, "a rim radius never exceeds half the surface")
        loader.destroy()

        const glowComponent = Qt.createComponent("modules/bar/GlowLine.qml")
        root._check(glowComponent.status === Component.Ready, "the glow gradient builds")
        const glowLine = glowComponent.createObject(root, {
            width: 200, peak: Qt.rgba(0.8, 0.6, 0.2, 0.9), edge: Qt.rgba(0.2, 0.4, 0.8, 0.45)
        })
        for (const bounds of [[0.02, 0.98], [-0.5, 1.5], [0.8, 0.2], [1, 1], [-1, -1]]) {
            glowLine.loClamp = bounds[0]
            glowLine.hiClamp = bounds[1]
            for (const center of [-1, 0, 0.01, 0.5, 0.99, 1, 2]) {
                glowLine.center = center
                for (const spread of [-1, 0, 0.02, 0.28, 1, 2]) {
                    glowLine.spread = spread
                    const stops = glowLine.gradient.stops
                    let ordered = true, previous = 0
                    for (let i = 0; i < stops.length; i++) {
                        const position = stops[i].position
                        if (!isFinite(position) || position < previous || position > 1) ordered = false
                        previous = position
                    }
                    root._check(ordered,
                        "glow stops stay ordered and bounded for " + bounds + "/" + center + "/" + spread)
                }
            }
        }
        root._check(glowLine._shoulderLow.a > glowLine.edge.a
                && glowLine._shoulderHigh.a < glowLine.peak.a
                && glowLine._edgeLow.a < glowLine._edgeHigh.a
                && glowLine._edgeHigh.a < glowLine.edge.a,
            "smooth glow shoulders preserve the translucent color hierarchy")
        glowLine.loClamp = 0.02
        glowLine.hiClamp = 0.98
        glowLine.center = 0.5
        glowLine.spread = 0.28
        const smoothStops = glowLine.gradient.stops
        let smoothEnergy = 0
        for (let i = 1; i < smoothStops.length; i++) {
            smoothEnergy += (smoothStops[i].position - smoothStops[i - 1].position)
                * (smoothStops[i].color.a + smoothStops[i - 1].color.a) / 2
        }
        const linearEnergy = glowLine.edge.a * (glowLine._l + 1 - glowLine._r) / 2
            + (glowLine.edge.a + glowLine.peak.a) * (glowLine._r - glowLine._l) / 2
        root._check(Math.abs(smoothEnergy - linearEnergy) < 0.002,
            "smoothing a glow preserves its integrated opacity instead of making it brighter")
        const halfGlow = glowLine._mixColor(glowLine.edge, glowLine.peak, 0.5)
        root._check(Math.abs(halfGlow.a - 0.675) < 0.002
                && Math.abs(halfGlow.r - 0.5) < 0.002,
            "glow color interpolation preserves alpha together with RGB")
        glowLine.peak = "transparent"
        glowLine.edge = "transparent"
        root._check(!glowLine.visible, "a fully transparent glow gradient does not render")
        glowLine.destroy()

        for (const dpr of [1, 1.25, 1.5, 1.75, 2, 2.5]) {
            for (const width of [1, 1.5, 2]) {
                const stroke = PixelGeometry.stroke(width, dpr)
                const inset = PixelGeometry.inset(1, stroke, dpr)
                root._check(Math.abs(stroke * dpr - Math.round(stroke * dpr)) < 1e-6
                        && Math.abs((inset - stroke / 2) * dpr
                            - Math.round((inset - stroke / 2) * dpr)) < 1e-6,
                    "outline and countdown edges share the device pixel grid at " + dpr + "x")
            }
        }
        root._check(PixelGeometry.stroke(1, 1.5) === 1 / 1.5
                && PixelGeometry.stroke(0, 1.25) === 0,
            "thin strokes round half pixels down and zero width stays disabled")
        const fadingRim = fadingRimFactory.createObject(root, {
            width: 100, height: 40, radius: 50, band: 1.25, rimColor: "white"
        })
        root._check(fadingRim._band === 1 && fadingRim._radius === 20,
            "a floating glow rim snaps its band and clamps oversized corners")
        fadingRim.band = 0
        root._check(!fadingRim.visible, "a zero-width glow rim is not drawn")
        fadingRim.band = 100
        root._check(fadingRim._band === 20,
            "an oversized glow band cannot invert its inner rectangle")
        fadingRim.destroy()
    }

    function _checksWindowTitle(): void {
        const titleWidget = windowTitleFactory.createObject(root, {
            widthBudget: 10000
        })
        root._check(titleWidget !== null,
            "the window-title widget builds for formatting checks")
        if (titleWidget) {
            root._check(titleWidget._labelKey("notes.md") === "notes md"
                    && titleWidget._labelKey("md") === "md",
                "window-title comparison keeps a dotted document name intact")
            root._check(titleWidget._withoutAppSuffix(
                    "Silere settings — Mozilla Firefox", "Firefox")
                    === "Silere settings",
                "a separately shown app is removed from branded title suffixes")
            root._check(titleWidget._withoutAppSuffix(
                    "Learn Firefox internals — Documentation", "Firefox")
                    === "Learn Firefox internals — Documentation",
                "ordinary title words that mention an app are left untouched")
            root._check(titleWidget._withoutAppSuffix(
                    "Topic — All about Firefox", "Firefox")
                    === "Topic — All about Firefox",
                "a descriptive suffix ending in an app name is not mistaken for branding")
            root._check(titleWidget._withoutAppSuffix(
                    "Daily note - vault - Obsidian v1.8.10", "Obsidian")
                    === "Daily note - vault",
                "a version after the app's name is part of its branding")
            root._check(titleWidget._withoutAppSuffix(
                    "Discord | #general | Server", "Discord") === "#general | Server"
                    && titleWidget._withoutAppSuffix(
                    "Firefox tips | Blog", "Firefox") === "Firefox tips | Blog",
                "a title led by the app's own name drops it, one merely starting with it does not")
            titleWidget.openMenu()
            root._check(!ControlPopupState.open && !titleWidget.Accessible.focusable,
                "a title naming no window opens no window menu")
            root._check(IconResolver.namelessGame("steam_app_0") && IconResolver.namelessGame("steam_app_default")
                    && IconResolver.namelessGame("gamescope") && !IconResolver.namelessGame("steam") && !IconResolver.namelessGame(""),
                "a game under Proton or gamescope goes by its window's title, and Steam itself keeps its name")
            const cardComponent = Qt.createComponent("modules/menu/WindowCard.qml")
            const card = cardComponent.status === Component.Ready ? cardComponent.createObject(root) : null
            const open = [{ wsId: 7, output: "A" }, { wsId: 2, output: "B" }, { wsId: -98, output: "A" }]
            root._check(card !== null && card.targets(open, false, "A", 3).join() === "1,2,3,7"
                    && card.targets(open, true, "A", 3).join() === "7",
                "the window menu offers the strip's workspaces and any past them, or its own output's where each counts its own")
            if (card) card.destroy()
            cardComponent.destroy()
            titleWidget._shownVisible = true
            titleWidget._shownShowApp = true
            titleWidget._shownApp = "Firefox"
            titleWidget._shownTitle = "Silere settings — Mozilla Firefox"
            root._check(titleWidget._displayText === "Firefox "
                    + ShellSettings.dotTextGlyph + " Silere settings"
                    && titleWidget._spokenText === "Firefox, Silere settings",
                "the visual and spoken window labels share the de-duplicated title")
            titleWidget._shownShowApp = false
            root._check(titleWidget._displayTitle
                    === "Silere settings — Mozilla Firefox",
                "title-only mode preserves application branding from the client")
            titleWidget._shownShowApp = true
            titleWidget._shownTitle = "Mozilla Firefox"
            root._check(!titleWidget._showAppAndTitle
                    && titleWidget._displayText === "Mozilla Firefox",
                "a branded app-only title is not repeated beside the app name")
            root._check(titleWidget._widthCap === Metrics.windowTitleWidthFor(false),
                "an ultrawide window title stops at the shared readable-width cap")
            titleWidget.compact = true
            root._check(titleWidget._widthCap === Metrics.windowTitleWidthFor(true)
                    && titleWidget._widthCap < Metrics.windowTitleWidthFor(false),
                "compact mode gives the window title a smaller readable-width cap")
            titleWidget.layoutWidthLimit = 32
            root._check(titleWidget._naturalWidth <= 32 && titleWidget.preferredWidth > 32
                    && titleWidget._spokenText.length > 0,
                "a crowded title elides to its layout budget while retaining its natural width and accessible text")
            titleWidget.layoutWidthLimit = 0
            root._check(titleWidget._naturalWidth === 0 && titleWidget._measuredContentWidth === 0,
                "a title can yield all of its space without retaining padding over adjacent controls")
            titleWidget.barActive = false
        root._check(!titleWidget._widthGlide._motionAllowed && !titleWidget._widthGlide.running,
            "a title under the overview does not run its per-frame width glide")
        titleWidget.barActive = true
        // as in a bar slot: the slot hides with the title, and hiding stops the glide
        const reduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        const slot = Qt.createQmlObject("import QtQuick; Item { property Item title: null; visible: title !== null && title.layoutVisible }", barFixtureHost)
        titleWidget.layoutWidthLimit = -1
        titleWidget.parent = slot
        slot.title = titleWidget
        titleWidget._shownVisible = true
        titleWidget._shownShowApp = false
        titleWidget._shownTitle = "A title on its way out"
        titleWidget._widthGlide._snap()
        titleWidget._op = 0
        titleWidget._shownTitle = ""
        const glide = titleWidget._widthGlide
        for (let i = 0; i < 200 && glide.running; i++) glide._advance(0.016)
        root._check(glide.value === 0 && titleWidget.implicitWidth === 0 && !slot.visible,
            "a title gliding shut ends at zero width instead of stopping a fraction short when its slot hides")
        titleWidget._shownTitle = "A title on its way out"
        glide._snap()
        titleWidget._shownTitle = ""
        glide._advance(0.016)
        const midway = glide.running && glide.value > 0.5 && slot.visible
        ShellSettings.reduceMotion = true
        root._check(midway && !glide.running && glide.value === 0 && titleWidget.implicitWidth === 0 && !slot.visible,
            "Reduce motion switched on while a title glides shut ends the glide at zero as its slot hides")
        ShellSettings.reduceMotion = reduceWas
        titleWidget.destroy()
        slot.destroy()
        {
            // first: switching it on settles the title back onto the compositor's
            ShellSettings.reduceMotion = true
            const host = keyboardFixtureFactory.createObject(root)
            const cut = windowTitleFactory.createObject(host.contentItem, { widthBudget: 10000, barActive: true, y: 200 })
            cut.layoutWidthLimit = 120
            cut._shownVisible = true
            cut._shownShowApp = false
            cut._shownTitle = "A window title far too long for the bar to show it whole"
            cut._widthGlide._snap()
            cut._op = 1
            const drawn = root._findTrayNode(cut, item => item.textFormat === Text.StyledText)
            host.requestActivate()
            host.input.mouseMove(cut, 30, cut.height / 2)
            const end = drawn && drawn.elide === Text.ElideLeft && !cut._marqueeLive
            host.input.mouseMove(host.contentItem, 400, 20)
            const start = drawn && drawn.elide === Text.ElideRight
            root._check(cut._overflow > 2 && end && start,
                "under Reduce motion a cut-short title shows its end under the pointer instead of scrolling, and its start again after")
            ShellSettings.reduceMotion = reduceWas
            cut.destroy()
            host.destroy()
        }
        {
            const cut = windowTitleFactory.createObject(root, { widthBudget: 10000 })
            cut.layoutWidthLimit = 120
            cut._shownVisible = true
            cut._shownShowApp = false
            cut._shownTitle = "A window title far too long for the bar to show it whole"
            cut._widthGlide._snap()
            cut._op = 1
            const drawn = root._findTrayNode(cut, item => item.textFormat === Text.StyledText)
            const titleInk = cut._overflow > 2 && drawn && drawn.elide === Text.ElideRight
                && Qt.colorEqual(drawn.color, Theme.barText)
            cut._shownShowApp = true
            cut._shownApp = "Files"
            cut._shownTitle = ""
            root._check(titleInk && Qt.colorEqual(drawn.color, Theme.barSubtext),
                "a cut-short title's ellipsis takes the title's ink, or the app name's when only the app shows")
            cut.destroy()
        }
        {
            const rtl = windowTitleFactory.createObject(root, { widthBudget: 10000 })
            rtl.layoutWidthLimit = 120
            rtl._shownVisible = true
            rtl._shownShowApp = false
            rtl._shownTitle = "عنوان نافذة طويل جدا لا يتسع له الشريط كاملا أبدا"
            rtl._widthGlide._snap()
            rtl._op = 1
            const drawn = root._findTrayNode(rtl, item => item.textFormat === Text.StyledText)
            const rest = drawn && drawn.x === 0
            rtl._scrollX = -1
            const start = drawn && rtl._marqueeLive && Math.abs(drawn.x - (1 - rtl._overflow)) < 0.5
            rtl._scrollX = -rtl._overflow
            const end = drawn && Math.abs(drawn.x) < 0.5
            rtl._scrollX = 0
            root._check(rtl._overflow > 2 && rtl._rtl && rest && start && end,
                "a cut-short Hebrew or Arabic title scrolls from its start at the right edge toward its end")
            rtl.destroy()
        }
        }
        root._check(Settings.fallbackTextFont(["Hack Nerd Font", "Symbols Nerd Font"]) === "Hack Nerd Font"
                && Settings.fallbackTextFont(["Symbols Nerd Font"]) === Settings.defaultFont
                && Settings.fallbackTextFont(["Symbols Nerd Font Mono", "Hack Nerd Font"]) === "Hack Nerd Font"
                && Settings.fallbackTextFont([]) === Settings.defaultFont,
            "without the default font another Nerd Font stands in, never the symbols-only one or the first font installed")
        {
            const fontWas = ShellSettings.fontFamily
            const wantedWas = FontScan._wanted
            const knownAtStart = !Settings._fontUnknownToQt
                === (Qt.fontFamilies().indexOf(fontWas.length > 0 ? fontWas : Settings.defaultFont) >= 0)
            FontScan._wanted = false
            ShellSettings.fontFamily = "Silere No Such Font"
            const asked = Settings._fontUnknownToQt && FontScan._wanted
            ShellSettings.fontFamily = fontWas
            FontScan._wanted = wantedWas || FontScan._wanted
            root._check(knownAtStart && asked,
                "a font Qt does not know makes the font list load at start, so the fallback to an installed font can act")
        }
        // two real fonts or nothing to tell apart: a missing DejaVu Sans is substituted by fontconfig, as in a container
        // that carries only the Nerd Font, and the measurement then compares two routes to one face
        if (Qt.fontFamilies().indexOf("DejaVu Sans") >= 0) {
            const fontWas = ShellSettings.fontFamily
            ShellSettings.fontFamily = "DejaVu Sans"
            const glyphTitle = windowTitleFactory.createObject(root, { widthBudget: 10000 })
            glyphTitle._shownVisible = true
            glyphTitle._shownShowApp = false
            glyphTitle._shownTitle = "\uF489 notes.md in a project"
            const drawn = root._findTrayNode(glyphTitle, item => item.textFormat === Text.StyledText)
            root._check(Settings.font !== Settings.iconFont && drawn !== null
                    && Math.abs(glyphTitle._fullTextWidth - Math.ceil(drawn.implicitWidth)) <= 1,
                "a title carrying an icon glyph is measured in the font it is drawn in, so it elides only where it overflows")
            glyphTitle.destroy()
            ShellSettings.fontFamily = fontWas
        }
    }

    // with the pointer on a zone nothing there moves: an arrival waits, a departure leaves its room empty
    function _checkZoneHolds(): void {
        const was = { reduce: ShellSettings.reduceMotion, position: ShellSettings.barPosition, bluetooth: ShellSettings.barShowBluetooth }
        ShellSettings.reduceMotion = true
        ShellSettings.barShowBluetooth = false
        for (const side of [false, true]) {
            ShellSettings.barPosition = side ? "left" : "top"
            const zone = Qt.createComponent(side ? "modules/bar/SideZone.qml" : "modules/bar/BarZone.qml").createObject(barFixtureHost,
                Object.assign({ orderKeys: ["network", "volume", "microphone"], widgetComponents: { network: foldingWidgetFactory,
                    volume: foldingWidgetFactory, microphone: foldingWidgetFactory } }, side ? { width: 36 } : { height: 36, compact: false }))
            const widgets = []
            const walk = item => { if (item.fading !== undefined) widgets.push(item); for (const c of item.children) walk(c) }
            walk(zone)
            const [network, volume, microphone] = widgets
            // the rooms of the slots on show: with no window to polish it, a Row keeps its first width
            const span = () => {
                discoveryClock.wait(30)
                return zone.children.reduce((sum, slot) => sum + (slot.visible ? slot._hold?.room ?? 0 : 0), 0)
            }
            const keys = () => zone.visibleKeys.join()
            volume.show = false
            microphone.show = false
            const one = span()
            const name = side ? "a side bar's zone" : "a bar zone"
            zone.pointerInside = true
            volume.show = true
            const waits = span() === one && keys() === "network"
            microphone.show = true
            const urgent = span() > one && keys() === "network,microphone"
            microphone.show = false
            zone.pointerInside = false
            const two = span()
            root._check(widgets.length === 3 && one > 0 && waits && two > one && keys() === "network,volume",
                name + " holds back a widget that arrives under the pointer, and shows it once the pointer has gone")
            root._check(urgent, name + " shows the microphone at once, pointer or not")
            zone.pointerInside = true
            network.show = false
            const kept = span() === two && network.parent.opacity === 0 && keys() === "network,volume"
            network.show = true
            const back = span() === two && network.parent.opacity === 1
            network.show = false
            zone.pointerInside = false
            root._check(kept && back && span() < two && keys() === "volume",
                name + " keeps an emptied slot's room under the pointer and closes it after")
            network.show = true
            // an open dropdown holds the zone its widget sits in, however it was opened
            zone.pointerInside = false
            const settled = span()
            ControlPopupState.openAt(10, null, volume)
            network.show = false
            const held = zone.holding && span() === settled
            ControlPopupState.close()
            discoveryClock.wait(260)
            root._check(held && !zone.holding && span() < settled, name + " holds still while a dropdown hangs from one of its widgets")
            // the switch in Settings is no arrival
            network.show = true
            ShellSettings.barShowNetwork = false
            span()
            const off = keys()
            zone.pointerInside = true
            ShellSettings.barShowNetwork = true
            span()
            root._check(off === "volume" && keys() === "network,volume", name + " shows a widget switched on in Settings under any hold")
            zone.destroy()
        }
        // down a side bar the room opens as a glide, and the widget is unloaded only once it has closed
        ShellSettings.reduceMotion = false
        const zone = Qt.createComponent("modules/bar/SideZone.qml").createObject(barFixtureHost, { width: 36,
            orderKeys: ["network", "volume"], widgetComponents: { network: foldingWidgetFactory, volume: foldingWidgetFactory } })
        discoveryClock.wait(20)
        const slot = zone.itemFor("volume").parent.parent.parent
        const whole = slot.widgetHeight
        ShellSettings.barShowVolume = false
        const closing = slot.widget !== null && slot.widgetHeight > 0 && slot._hold.moving && zone.itemFor("volume") === null
        for (let i = 0; i < 60 && slot._hold.moving; i++) slot._hold._share._advance(0.016)
        const gone = slot.widgetHeight === 0 && slot.widget === null
        ShellSettings.barShowVolume = true
        const starts = slot.widget !== null && slot.widgetHeight < whole / 2
        slot._hold._share._advance(0.03)
        const opens = slot.widgetHeight > 0 && slot.widgetHeight < whole
        for (let i = 0; i < 60 && slot._hold.moving; i++) slot._hold._share._advance(0.016)
        root._check(whole === 36 && closing && gone && starts && opens && slot.widgetHeight === whole,
            "a side bar's widget glides its room open and shut, and is built until the room has closed")
        zone.destroy()
        ShellSettings.barShowBluetooth = was.bluetooth
        ShellSettings.barPosition = was.position
        ShellSettings.reduceMotion = was.reduce
    }

    // an auto-hidden bar comes out by itself for what its screen has to say
    function _checkAutoHideCalls(f): void {
        const was = { hide: ShellSettings.barAutoHide, reduce: ShellSettings.reduceMotion, sharing: Compositor.screenSharing }
        ShellSettings.barAutoHide = true
        ShellSettings.reduceMotion = false
        Compositor.screenSharing = false
        const hide = Qt.createComponent("modules/bar/BarAutoHide.qml").createObject(f.contentItem,
            { width: 420, height: 170, _output: "PROBE-1", _workspace: { occupied: true } })
        f.input.wait(800)
        let turns = 0
        hide.hiddenChanged.connect(() => turns++)
        hide.call(500)
        const quiet = hide.hidden
        hide.data.find(it => it.interval === 3000).stop()
        Compositor.screenSharing = true
        const shared = !hide.hidden
        hide.call(100)
        f.input.wait(200)
        const longest = !hide.hidden && turns === 1
        hide._calling = false
        const left = hide.hidden
        turns = 0
        hide.call(150)
        f.input.wait(80)
        hide.call(150)
        f.input.wait(100)
        const once = !hide.hidden && turns === 1
        f.input.wait(150)
        root._check(quiet && shared && longest && left && once && hide.hidden,
            "an auto-hidden bar comes out for a share, once for several calls at a time, and for nothing as the shell starts")
        Compositor.workspaceActivated("PROBE-2")
        const elsewhere = hide.hidden
        Compositor.workspaceActivated("PROBE-1")
        root._check(elsewhere && !hide.hidden, "an auto-hidden bar shows a workspace switch on its own screen alone")
        hide._calling = false
        hide._workspace = { occupied: false }
        const waits = hide.hidden
        f.input.wait(1000)
        const roomy = !hide.hidden
        hide._workspace = { occupied: true }
        f.input.wait(800)
        root._check(waits && roomy && hide.hidden, "an auto-hidden bar stays out while its workspace is empty")
        if (Compositor.backend === "hyprland") {
            Compositor._be.submap = "resize"
            const named = !hide.hidden
            Compositor._be.submap = ""
            root._check(named && hide.hidden, "an auto-hidden bar stays out as long as a submap has the keys")
        }
        const touch = f.input.touchEvent(hide)
        touch.press(0, hide, 200, 1).commit()
        const pressed = !hide.hidden
        touch.release(0, hide, 200, 1).commit()
        root._check(pressed && !hide.hidden && !hide.hovered, "a finger on the edge brings an auto-hidden bar out, and lifted it leaves time to tap")
        hide.destroy()
        Compositor.screenSharing = was.sharing
        ShellSettings.reduceMotion = was.reduce
        ShellSettings.barAutoHide = was.hide
    }

    // out for the pointer or a panel, in once neither is there, and never while the setting is off
    function _checkAutoHide(input): void {
        const was = ShellSettings.barAutoHide
        ShellSettings.barAutoHide = false
        const hide = Qt.createComponent("modules/bar/BarAutoHide.qml").createObject(root)
        const off = !hide.hidden
        ShellSettings.barAutoHide = true
        const lingers = !hide.hidden
        input.wait(800)
        const gone = hide.hidden
        hide.hovered = true
        input.wait(60)
        const passing = hide.hidden
        input.wait(160)
        const out = !hide.hidden
        hide.hovered = false
        input.wait(300)
        const stays = !hide.hidden
        hide.hovered = true
        hide.hovered = false
        ShellSettings.barAutoHide = false
        root._check(off && lingers && gone && passing && out && stays && !hide.hidden,
            "an auto-hidden bar comes out for a pointer that rests on its edge, and waits before it leaves")
        hide.destroy()
        ShellSettings.barAutoHide = was
    }

    function _checkSideMediaMark(): void {
        const keys = ["barPosition", "barHeight", "barCompact", "uiScale", "reduceMotion", "barShowMedia", "mediaWidgetHelper"]
        const saved = keys.map(key => ShellSettings[key])
        const shownWas = Media.shown
        ShellSettings.barPosition = "left"
        ShellSettings.barHeight = 24
        ShellSettings.barCompact = false
        ShellSettings.uiScale = 1.25
        ShellSettings.reduceMotion = true
        ShellSettings.barShowMedia = true
        ShellSettings.mediaWidgetHelper = false
        root._check(ShellSettings.barWidgetKeys.every(key => ShellSettings.barWidgetSupportsOrientation(key, true)),
            "every widget has a form for a side bar")

        const players = Media._players
        players.source = []
        Media.shown = false
        const player = mediaMarkPlayerFactory.createObject(root)
        const component = Qt.createComponent("modules/bar/widgets/MediaMark.qml")
        const mark = component.createObject(barFixtureHost)
        root._check(mark !== null, "the side media mark builds")
        if (mark) {
            const hiddenWithoutPlayer = !mark.show
            players.source = [player]
            root._check(hiddenWithoutPlayer && mark.show && mark.text === "",
                "the side media mark shows a glyph alone when playback starts")
            player.trackTitle = "Another probe track"
            root._check(mark.sideName === player.trackTitle && mark.sideCover && mark.glyphItem === null
                    && mark.accessibleName === "Pause " + Media.label,
                "the side media mark names the track beside the bar, and keeps its glyph without a cover")
            root._check(mark.glyphRing < 0 && !Media.positionVisible,
                "the side media mark requests no ring or position ticks without Playback status")
            ShellSettings.mediaWidgetHelper = true
            const ringStarted = Media.positionVisible && mark.glyphRing === 0.25
            let ringChanges = 0
            mark.glyphRingChanged.connect(() => ringChanges++)
            player.position = 25.4
            const sameStep = mark.glyphRing === 0.25 && ringChanges === 0
            player.position = 25.6
            root._check(ringStarted && sameStep && mark.glyphRing === 0.26 && ringChanges === 1,
                "Playback status on a side bar ticks the ring in whole percents")
            root._check(mark.layoutWidthTarget <= Metrics.barHeight && mark.ringSize <= mark.height,
                "the ring fits the narrow side bar at 1.25 scale")
            player.length = 0
            root._check(mark.glyphRing < 0, "a track with unknown length has no progress ring")
            ShellSettings.barShowMedia = false
            root._check(!mark.show && !Media.positionVisible,
                "hiding the media widget hides the side mark and releases position ticks")
            mark.destroy()
        }
        component.destroy()
        players.source = Qt.binding(() => Media.playablePlayers(Mp.Mpris.players.values))
        player.destroy()
        Media.shown = shownWas
        keys.forEach((key, index) => ShellSettings[key] = saved[index])
    }

    function _checksMediaWidgetAndTime(): void {
        const mediaComponent = Qt.createComponent("modules/bar/widgets/MediaWidget.qml")
        const mediaShownWas = Media.shown
        const showMediaWas = ShellSettings.barShowMedia
        const helperWas = ShellSettings.mediaWidgetHelper
        const mediaReduceWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = true
        ShellSettings.barShowMedia = true
        ShellSettings.mediaWidgetHelper = true
        Media.shown = true
        const mediaWidget = mediaComponent.createObject(barFixtureHost, { height: 36 })
        root._check(mediaWidget !== null, "the media widget builds for crowded layout checks")
        if (mediaWidget) {
            const clip = root._findTrayNode(mediaWidget, item => item.preferredMaxW !== undefined)
            const contentRow = mediaWidget.children.find(item => typeof item.forceLayout === "function")
            clip._shown = "A long track title for a crowded bar"
            contentRow.forceLayout()
            const preferred = mediaWidget.preferredWidth
            mediaWidget.layoutWidthLimit = 48
            contentRow.forceLayout()
            root._check(mediaWidget.implicitWidth > 0 && mediaWidget.implicitWidth <= 48
                    && mediaWidget.preferredWidth === preferred
                    && clip.width <= 48 - mediaWidget._contentOverhead,
                "media text contracts around its play control without feeding the fitted width back into measurement")
            mediaWidget.layoutWidthLimit = 0
            contentRow.forceLayout()
            root._check(mediaWidget.implicitWidth === 0 && clip.width === 0,
                "a media widget with no layout room keeps nonnegative clipped geometry")
            mediaWidget.layoutWidthLimit = -1
            contentRow.forceLayout()
            root._check(clip.width > 0
                    && Math.abs(contentRow.implicitWidth + mediaWidget._pillPad * 2 - preferred) < 1,
                "removing a media layout limit restores the preferred text space")
            mediaWidget.layoutWidthLimit = 0
            contentRow.forceLayout()
            ShellSettings.reduceMotion = false
            root._check(!clip.needsScroll,
                "a fully squeezed-out media label runs no invisible marquee animation")
            // as when a neighbour's glide narrows the fit limit on every frame of a crowded bar
            const mediaGlide = mediaWidget.data.find(item => item._advance !== undefined)
            const squeezeStart = Math.floor(preferred) - 4
            mediaWidget.layoutWidthLimit = squeezeStart
            contentRow.forceLayout()
            mediaGlide?._snap()
            const squeezeFrom = mediaWidget.implicitWidth
            let followed = 0
            for (let i = 1; i <= 10; i++) {
                const before = mediaWidget.implicitWidth
                mediaWidget.layoutWidthLimit = squeezeStart - i * 6
                contentRow.forceLayout()
                mediaGlide?._advance(0.016)
                if (mediaWidget.implicitWidth < before) followed++
            }
            root._check(mediaGlide !== undefined && squeezeFrom === squeezeStart && followed === 10
                    && mediaWidget.implicitWidth >= squeezeStart - 60,
                "a media title follows a fit limit that moves on every frame, rather than holding until it stops")
            mediaWidget.layoutWidthLimit = -1
            clip._shown = "A long track title for a crowded bar, long enough to slide past its cap"
            contentRow.forceLayout()
            const track = root._findTrayNode(clip, item => item.elide !== undefined && item.text === clip._shown)
            const waits = track && clip._overflow > 2 && track.elide === Text.ElideRight && track.x === 0
                && track.width === clip.maxW
            clip._sliding = true
            const whole = track && track.elide === Text.ElideNone && track.width === track.implicitWidth
            clip._shown = "Another long track title for a crowded bar, long enough to slide"
            contentRow.forceLayout()
            root._check(waits && whole && !clip._sliding && track.elide === Text.ElideRight,
                "a long media title waits elided rather than cut mid-letter, and a new title starts from rest")
            clip._shown = "ليلة على الطريق الطويل نحو البحر، النسخة الكاملة الممتدة"
            contentRow.forceLayout()
            const shifted = root._findTrayNode(clip, item => item._shift !== undefined)
            clip._sliding = true
            const fromRight = shifted && clip._overflow > 2 && Math.abs(shifted.x + clip._overflow) < 0.5
            shifted._shift = clip._overflow
            const toLeft = shifted && Math.abs(shifted.x) < 0.5
            clip._shown = "A long track title for a crowded bar, long enough to slide past its cap"
            contentRow.forceLayout()
            clip._sliding = true
            shifted._shift = 5
            const ltr = Math.abs(shifted.x + 5) < 0.5
            clip._sliding = false
            shifted._shift = 0
            root._check(fromRight && toLeft && ltr,
                "a Hebrew or Arabic media title slides from its start at the right, a Latin one from the left")
            mediaWidget.destroy()
        }
        mediaComponent.destroy()
        ShellSettings.barShowMedia = false
        const splitIdle = !Media.positionVisible
        Media.registerVisualizer(true)
        const splitLive = Media.positionVisible
        Media.unregisterVisualizer(true)
        root._check(splitIdle && splitLive && !Media.positionVisible,
            "a center or underline visualizer keeps the playback position live for its progress split without the media widget")
        Media.shown = mediaShownWas
        ShellSettings.barShowMedia = showMediaWas
        ShellSettings.mediaWidgetHelper = helperWas
        ShellSettings.reduceMotion = mediaReduceWas

        const longMediaText = "m".repeat(Media.maxMetadataChars + 20)
        root._check(SafeText.singleLineText(longMediaText, Media.maxMetadataChars).length
                === Media.maxMetadataChars,
            "media service bounds player metadata")
        root._check(Media.artSource(" data:image/png;base64,AAAA") === "data:image/png;base64,AAAA"
                && Media.artSource("data:image/jpeg;base64,/9j/") === "data:image/jpeg;base64,/9j/"
                && Media.artSource("data:text/html;base64,AAAA") === ""
                && Media.artSource("data:image/svg+xml;base64,AAAA") === ""
                && Media.artSource("data:image/png,AAAA") === ""
                && Media.artSource("data:image/png;base64," + "A".repeat(Media.maxInlineArtChars)) === "",
            "media service shows a player's inline cover, as mpv-mpris sends embedded art, and no other or oversized data")
        const remoteArtWas = ShellSettings.mediaRemoteArt
        root._check(!Media.artDemand(true, true, false, false, false)
                && !Media.artDemand(true, false, true, false, false),
            "a closed menu does not download covers for the bar's text-only media widget")
        root._check(Media.artDemand(true, true, false, true, false)
                && Media.artDemand(true, false, true, true, false),
            "a visible media rail or Now Playing page resumes cover fetching")
        root._check(!Media.artDemand(true, false, false, true, false),
            "an open menu with no visible cover leaves artwork downloads asleep")
        root._check(!Media.artDemand(true, true, true, true, true)
                && !Media.artDemand(false, true, true, true, false),
            "quiet idle and an absent player suspend cover requests")
        ShellSettings.mediaRemoteArt = false
        root._check(Media.artSource("https://example.invalid/cover.jpg") === "",
            "remote artwork stays unfetched while the setting is off")
        ShellSettings.mediaRemoteArt = true
        root._check(Media.artSource("https://example.invalid/cover.jpg")
                === "https://example.invalid/cover.jpg",
            "remote artwork is fetched once the setting allows it")
        root._check(Media.fileTitle("file:///home/probe/A%20Film%20(2019).mkv") === "A Film (2019)"
                && Media.fileTitle("file:///home/probe/100%.mp4") === "100%"
                && Media.fileTitle("https://example.invalid/watch") === "" && Media.fileTitle("") === "",
            "a video file with no title tag goes by its file name, and a web address never does")
        root._check(Media.artSource("http://example.invalid/cover.jpg") === "",
            "plaintext artwork urls are refused at either setting")
        ShellSettings.mediaRemoteArt = remoteArtWas
        root._check(/^[0-9a-f]{32}\.img$/.test(Media.remoteArtName("https://example.invalid/a b.jpg")),
            "a saved cover is named by the url's hash, never by the url")
        const artFilesWas = Media._artFiles
        Media._artFetched("https://example.invalid/fetched.jpg", true)
        const savedArt = Media._artFiles["https://example.invalid/fetched.jpg"] ?? ""
        root._check(savedArt.startsWith("file://")
                && savedArt.endsWith("/" + Media.remoteArtName("https://example.invalid/fetched.jpg")),
            "remote artwork reaches the view only as the file curl saved")
        Media._artFetched("https://example.invalid/next.jpg", true,
            [Media.remoteArtName("https://example.invalid/fetched.jpg")])
        root._check(Media._artFiles["https://example.invalid/fetched.jpg"] === undefined
                && Media._artFiles["https://example.invalid/next.jpg"] !== undefined,
            "evicted cover art loses its cached URL so revisiting it can fetch again")
        Media._artFiles = artFilesWas
        const wantedArt = ["https://example.invalid/300.jpg", "https://example.invalid/640.jpg"]
        root._check(Media.nextArtFetch(wantedArt, {}, {}) === wantedArt[0]
                && Media.nextArtFetch(wantedArt, { [wantedArt[0]]: "file:///a" }, {}) === ""
                && Media.nextArtFetch(wantedArt, {}, { [wantedArt[0]]: true }) === wantedArt[1]
                && Media.nextArtFetch(wantedArt, {}, { [wantedArt[0]]: true, [wantedArt[1]]: true }) === "",
            "a cover's fallback url is downloaded only when the preferred one failed")
        const artMissesWas = Media._artMisses
        const artRetryWas = Media._artRetryPending
        const unrelatedArt = "https://example.invalid/old-track.jpg"
        Media._artMisses = { [wantedArt[0]]: true, [wantedArt[1]]: true, [unrelatedArt]: true }
        root._check(Media._clearArtMisses(wantedArt)
                && Media.nextArtFetch(wantedArt, {}, Media._artMisses) === wantedArt[0]
                && Media._artMisses[unrelatedArt] === true,
            "an artwork retry reopens the current cover without retrying unrelated dead URLs")
        root._check(!Media._clearArtMisses(wantedArt) && !Media._clearArtMisses([]),
            "an artwork retry with no relevant misses leaves the cache unchanged")
        Media._artRetryPending = true
        Media._artFetched(wantedArt[0], false)
        Media._finishArtRetry(wantedArt)
        root._check(!Media._artRetryPending
                && Media.nextArtFetch(wantedArt, {}, Media._artMisses) === wantedArt[0]
                && Media._artMisses[unrelatedArt] === true,
            "a reconnect during a failing download retains its retry until after the failure is recorded")
        Media._artMisses = { [wantedArt[0]]: true }
        Media._finishArtRetry(wantedArt)
        root._check(Media._artMisses[wantedArt[0]] === true,
            "a consumed artwork retry does not reopen the same failed URL repeatedly")
        const artFetch = Media._artDownload
        root._check(artFetch !== null && !artFetch.running,
            "the internet recovery fixture finds an idle artwork downloader")
        if (artFetch && !artFetch.running) {
            const commandWas = artFetch.command
            const issueWas = Network.connectivityIssue
            ShellSettings.mediaRemoteArt = true
            artFetch.exec(["sleep", "2"])
            for (const issue of ["portal", "limited"]) {
                Media._artRetryPending = false
                Network.connectivityIssue = issue
                root._check(!Media._artRetryPending,
                    "an internet issue does not retry an artwork request: " + issue)
                Network.connectivityIssue = ""
                root._check(Media._artRetryPending === Network.connected,
                    "internet recovery queues an artwork retry even during a download: " + issue)
            }
            Network.connectivityIssue = issueWas
            artFetch.running = false
            artFetch.command = commandWas
            ShellSettings.mediaRemoteArt = remoteArtWas
        }
        Media._artMisses = artMissesWas
        Media._artFiles = artFilesWas
        Media._artRetryPending = artRetryWas
        root._check(Media.artSource("file://example.invalid/cover.jpg") === "",
            "media service rejects remote file artwork")
        root._check(Media.artSource("https://example.invalid/bad\ncover.jpg") === "",
            "media service rejects control characters in artwork URLs")
        root._check(Media.artSource("image://icon/x?path=/etc/passwd") === ""
                && Media.artSource("IMAGE://icon/x?path=/etc/passwd") === "",
            "media artwork cannot reach the filesystem-backed icon provider")
        root._check(Media.artSource("image://qsimage/1") === "" && Media.artSource("image://QsPixmap/4/0") === "",
            "a player's art url naming one of quickshell's in-memory images shows nothing of it")
        root._check(Media.normalizedArtUrl("https://open.spotify.com/image/abc")
                === "https://i.scdn.co/image/abc",
            "media artwork rewrites Spotify's dead image host")
        root._check(Media.sizedArtUrl(
                    "https://i.scdn.co/image/ab67616d00004851deadbeef")
                === "https://i.scdn.co/image/ab67616d00001e02deadbeef"
                && Media.sizedArtUrl(
                    "https://i.scdn.co/image/ab67616d0000b273deadbeef")
                === "https://i.scdn.co/image/ab67616d00001e02deadbeef"
                && Media.sizedArtUrl(
                    "https://i.scdn.co/image/ab67616d00001e02deadbeef") === ""
                && Media.sizedArtUrl("https://example.invalid/cover.jpg") === "",
            "media artwork asks Spotify for the 300px cover the tile needs, not a thumbnail or the 640px original")
        root._check(Media.trackDirectory("file:///home/u/Music/A%20B/song.mp3")
                === "/home/u/Music/A B"
                && Media.trackDirectory("https://example.invalid/song.mp3") === ""
                && Media.trackDirectory("file:///home/u/../etc/song.mp3") === "",
            "media artwork resolves a local album directory without climbing out of it")
        const offered = [{ source: "file:///a.jpg", check: true }, { source: "file:///b.jpg", check: true },
            { source: "file:///saved.img", check: false }, { source: "image://qsimage/1", check: false }]
        const copied = { "file:///a.jpg": "file:///covers/a", "file:///b.jpg": false }
        root._check(JSON.stringify(Media.shownArt(offered, s => copied[s]))
                === JSON.stringify(["file:///covers/a", "file:///saved.img", "image://qsimage/1"])
                && Media.shownArt(offered, s => undefined).indexOf("file:///b.jpg") < 0,
            "a player's local cover shows only as Silere's own copy of a regular file; saved downloads need no check")
        root._check(Media.localArtPath("file:///home/u/A%20B/cover.jpg") === "/home/u/A B/cover.jpg"
                && Media.localArtPath("file:/x.png") === "/x.png" && Media.localArtPath("file:///bad%E0") === ""
                && Media.localArtPath("image://qsimage/1") === "",
            "a local cover url maps back to the path that is checked")
        {
            const before = IconResolver._copies
            IconResolver._copies = { "/a.jpg": "file:///copies/a", "/b.jpg": false }
            IconResolver.recheckMissingCopies()
            const kept = JSON.stringify(IconResolver._copies)
            IconResolver._copies = before
            root._check(kept === '{"/a.jpg":"file:///copies/a"}' && IconResolver.fileCopy("relative", false) === false,
                "a file found missing is looked at again on the next opening, a copied one is kept")
        }
        // the check, run as written: a regular file is copied; a fifo, a directory, an unreadable or missing file and a
        // browser's own logo (here the letter x) are not
        const artRun = processFactory.createObject(root, { command: ["bash", "-c",
            "d=$(mktemp -d) || exit 1; trap 'chmod 600 \"$d/locked\" 2>/dev/null; rm -rf \"$d\"' EXIT; "
            + "printf x > \"$d/ok\"; printf x > \"$d/.logo\"; mkfifo \"$d/fifo\"; mkdir \"$d/dir\"; printf x > \"$d/locked\"; chmod 000 \"$d/locked\"; "
            + "mkdir \"$d/c\"; printf old > \"$d/c/stale\"; "
            + "out=$(timeout 5 sh -c \"$1\" check \"$d/c\" 1 \"$d/fifo\" f1 \"$d/ok\" f2 \"$d/dir\" f3 \"$d/locked\" f4 "
            + "\"$d/none\" f5 \"$d/.logo\" f6 | tr '\\n' ,); [ \"$(cat \"$d/c/f2\")\" = x ] && [ ! -e \"$d/c/stale\" ] "
            + "&& { [ \"$out\" = 2, ] || { [ \"$(id -u)\" = 0 ] && [ \"$out\" = 2,4, ]; }; }",
            "check", IconResolver._copyScript.replace(IconResolver._browserLogos[0], "11f6ad8ec52a2984abaafd7c3b516503785c2072")] })
        artRun.exited.connect(function(code) {
            root._check(code === 0, "the file copy check copies a regular file into a fresh folder and refuses a fifo, a directory, an unreadable file and a browser's logo")
            root._localArtDone = true
            artRun.destroy()
        })
        artRun.running = true
        // capture both transports' arguments and count alerts before and after a long-running command fails
        const alertTitle = "-Probe's tool failed"
        const launchToolsWas = SystemTools._tools
        SystemTools._tools = Object.assign({}, launchToolsWas, { "notify-send": true })
        const fastFailure = SystemAlerts.launchArgv(["false"], alertTitle)
        const lateFailure = SystemAlerts.launchArgv(["sh", "-c", "sleep 6; exit 1"], alertTitle)
        SystemTools._tools = Object.assign({}, launchToolsWas, { "notify-send": false, busctl: true })
        const busFailure = SystemAlerts.launchArgv(["false"], alertTitle)
        SystemTools._tools = launchToolsWas
        const captureAlert = "#!/bin/sh\nprintf '%s\\n' \"$@\" >> \"$SILERE_PROBE_ALERTS\"\n"
        const launchRun = processFactory.createObject(root, { command: ["bash", "-c",
            "d=$(mktemp -d) || exit 1; trap 'rm -rf \"$d\"' EXIT; "
            + "printf '%s' \"$1\" > \"$d/notify-send\"; cp \"$d/notify-send\" \"$d/busctl\"; chmod +x \"$d/notify-send\" \"$d/busctl\"; "
            + "export PATH=\"$d:$PATH\" SILERE_PROBE_ALERTS=\"$d/alerts\"; "
            + "bash -c \"$2\" bash false; "
            + "grep -Fxq -- -- \"$d/alerts\" && grep -Fxq -- \"$4\" \"$d/alerts\" || exit 1; "
            + "bash -c \"$2\" bash sh -c 'sleep 6; exit 1'; [ \"$(grep -Fxc -- \"$4\" \"$d/alerts\")\" = 1 ] || exit 1; "
            + "SILERE_PROBE_ALERTS=\"$d/bus-alerts\" bash -c \"$3\" bash false; "
            + "grep -Fxq -- \"$4\" \"$d/bus-alerts\" && grep -Fxq -- -1 \"$d/bus-alerts\"",
            "check", captureAlert, fastFailure[2], busFailure[2], alertTitle] })
        launchRun.exited.connect(function(code) {
            root._check(code === 0 && lateFailure.slice(4).join(" ") === "sh -c sleep 6; exit 1"
                    && fastFailure[2].indexOf("false quit with an error") >= 0
                    && SystemAlerts.launchArgv(["systemctl", "suspend"], alertTitle)[2].indexOf("may require authorization") >= 0
                    && SystemAlerts.launchArgv(["sh", "-c", "x"], alertTitle, true)[2].indexOf("may require authorization") >= 0
                    && SystemAlerts.launchArgv(["sh", "-c", "x"], alertTitle)[2].indexOf("sh quit with an error") >= 0,
                "launch failures preserve the title over either alert transport and stay silent after a normal long-running command closes")
            root._launchFailDone = true
            launchRun.destroy()
        })
        launchRun.running = true
        root._check(Media.privacyPlaceholderSource("Zen is playing media") === "Zen"
                && Media.privacyPlaceholderSource("Song is playing") === "",
            "media recognises a browser's generic playback placeholder")
        const anyEntry = (DesktopEntries.applications.values || []).find(e => e.id && e.name && !/\)$/.test(e.name))
        root._check(Media.nameOf(null) === ""
                && Media.nameOf({ desktopEntry: "silere-probe-no-such-entry", identity: "Mozilla probe" }) === "Mozilla probe"
                && Media.nameOf({ desktopEntry: "silere-probe-no-such-entry", identity: "" }) === "silere-probe-no-such-entry"
                && (!anyEntry || Media.nameOf({ desktopEntry: anyEntry.id, identity: "Mozilla probe" }) === anyEntry.name),
            "a player is named by its desktop entry, then what it calls itself, the same in the header and the Players card")
        root._check(Media.metadataIsPrivacyProtected(
                "Zen is playing media", "", "", "Zen", "firefox",
                "org.mpris.MediaPlayer2.firefox")
                && !Media.metadataIsPrivacyProtected(
                    "Zen is playing media", "", "https://youtube.com/watch?v=test",
                    "Zen", "firefox", "org.mpris.MediaPlayer2.firefox")
                && !Media.metadataIsPrivacyProtected(
                    "A real video", "Creator", "", "Zen", "firefox",
                    "org.mpris.MediaPlayer2.firefox"),
            "media distinguishes privacy-redacted browser playback from real metadata")
        root._check(["eco", "balanced", "smooth", "nonsense"].every(p => {
                    const v = Media.vizNoiseReduction(p)
                    return Number.isInteger(v) && v > 10 && v <= 100
                })
                && Media.vizNoiseReduction("eco") > Media.vizNoiseReduction("balanced")
                && Media.vizNoiseReduction("balanced") > Media.vizNoiseReduction("smooth")
                && Media._cavaConfigText.includes("noise_reduction = " + Media.vizNoiseReduction(Media._vizPreset) + "\n"),
            "cava smoothing is a percentage above the falloff floor, calmest on Eco")
        root._check(Media._cavaConfigText.includes("method = pipewire")
                && Media._cavaConfigText.includes("method = raw")
                && Media._cavaConfigText.includes("data_format = ascii")
                && Media._cavaConfigText.includes("ascii_max_range = " + Media._cavaRange),
            "media service emits a valid bounded Cava raw-output profile")
        const previousBars = Media.barHeights
        const previousFrame = Media._cavaHasFrame
        const previousWorked = Media._cavaWorked
        Media.barHeights = []
        Media._cavaHasFrame = false
        Media._cavaWorked = false
        root._check(Media._cavaGiveUpCodes.indexOf(1) >= 0,
            "a cava that exits 1 before its first frame is given up on")
        const silence = "0;".repeat(Media._cavaBars)
        Media._consumeCavaFrame(silence + "invalid;")
        Media._consumeCavaFrame("Infinity;" + silence.slice(2))
        Media._consumeCavaFrame(" ;" + silence.slice(2))
        root._check(!Media._cavaHasFrame && Media.barHeights.length === 0,
            "a malformed Cava line cannot replace the media widget's fallback")
        Media._consumeCavaFrame(silence)
        root._check(Media._cavaHasFrame && Media.barHeights.length === Media._cavaBars
                && Media.barHeights.every(level => level === 0),
            "an intact silent Cava frame counts as ready")
        root._check(Media._cavaGiveUpCodes.indexOf(1) < 0,
            "after a frame, cava's exit 1 is PipeWire restarting under it and respawns")
        Media.barHeights = previousBars
        Media._cavaHasFrame = previousFrame
        Media._cavaWorked = previousWorked
        root._check(Media.vizLevel(0, 64) === 0 && Media.vizLevel(64, 64) === 1
                && Media.vizLevel(99, 64) === 1 && Media.vizLevel(-3, 64) === 0
                && Media.vizLevel(NaN, 64) === 0 && Media.vizLevel(10, 0) === 0,
            "visualizer levels stay inside the bar for any cava value")
        root._check(Media.vizLevel(10, 64) > 0.3 && Media.vizLevel(1, 64) < 0.1,
            "a typical cava band reads as a third of the bar while the first step stays small")
        root._check(Media.vizDensity("underline") === 4 && Media.vizDensity("center") === 2
                && Media.vizDensity("media") === 1 && Media.vizDensity("nonsense") === 1,
            "wider visualizer positions get proportionally more bars")
        root._check(Media.vizPresetFor("smooth", true) === "eco"
                && Media.vizPresetFor("smooth", false) === "smooth"
                && Media.vizPresetFor("eco", true) === "eco",
            "the visualizer runs at Eco on battery and keeps the chosen preset on the charger")
        root._check(Media.finiteNonnegative(NaN) === 0
                && Media.finiteNonnegative(Infinity) === 0
                && Media.finiteNonnegative(12.5) === 12.5,
            "media service normalizes non-finite timing metadata")
        root._check(Media.positionDemand(false, true, false)
                && !Media.positionDemand(false, true, true)
                && Media.positionDemand(true, false, true),
            "media progress pauses with a concealed bar but stays live for the menu")
        root._check(Media.placeFrom("x 61500000\n") === 61.5 && Media.placeFrom("") === -1 && Media.placeFrom("x -5") === -1
                && Media.driftFor(2, 64, 66, 0) === -64 && Media.driftFor(3.4, 2, 67.2, -64) === -64
                && Media.driftFor(0, 0, 66, 0) === 0 && Media.driftFor(2, -1, 66, 0) === 0,
            "a player that starts over unannounced is followed; one whose answer never moves is not believed")
        root._check(Media.formatElapsed(66, 3725) === "0:01:06"
                && Media.formatElapsed(600, 3725) === "0:10:00"
                && Media.formatElapsed(3725, 3725) === "1:02:05"
                && Media.formatElapsed(136, 302) === "2:16"
                && Media.formatElapsed(NaN, 0) === "0:00",
            "elapsed time takes the total's shape so both ends of the seek bar match")
        root._check(Media.formatRemaining(64.9, 485.4) === "\u22127:01"
                && Media.formatRemaining(66, 3725) === "\u22121:00:59"
                && Media.formatRemaining(9999, 302) === "\u22120:00"
                && Media.formatElapsed(64.9, 485.4) === "1:04",
            "the time left and the elapsed time add up to the length shown, and never run below zero")
    }

    property var _barLayoutProbe: null

    function _startBarLayoutProbe(): void {
        const settings = {}
        for (const key of ["reduceMotion", "barCompact", "barAutoCompact", "barCenterInGap",
                "osdEnabled", "osdBarIntegrated", "osdBatteryWarn", "osdChargedNotify", "osdTempWarn",
                "barShowClock", "barShowVolume", "showWindowTitle", "barFloating", "barHeight", "barRadius",
                "barBorderVisible", "barShowSystem", "barShowBattery"])
            settings[key] = ShellSettings[key]
        // the widths below were measured on a docked 36 px bar
        ShellSettings.barFloating = false
        ShellSettings.barHeight = 36
        ShellSettings.barRadius = 14
        ShellSettings.barBorderVisible = false
        ShellSettings.barShowSystem = false
        // a laptop with under an hour left shows the time too, and that width crowds the zone
        ShellSettings.barShowBattery = false
        const osd = {}
        for (const key of ["showing", "kind", "label", "muted", "icon", "nextIcon", "value"])
            osd[key] = OsdBarState[key]
        ShellSettings.reduceMotion = true
        ShellSettings.barCompact = false
        ShellSettings.barAutoCompact = true
        ShellSettings.barCenterInGap = true
        ShellSettings.osdBatteryWarn = false
        ShellSettings.osdChargedNotify = false
        ShellSettings.osdTempWarn = false
        // a conflict-warning expiry from an earlier test must not replace this fixture's volume state
        OsdBarState._clearEntries()
        ShellSettings.osdEnabled = true
        ShellSettings.osdBarIntegrated = true
        ShellSettings.barShowClock = true
        ShellSettings.barShowVolume = true
        ShellSettings.showWindowTitle = true
        OsdBarState.showing = false
        const component = Qt.createComponent("modules/bar/BarContent.qml")
        const bar = component.createObject(root, {
            screen: Quickshell.screens[0] ?? null, width: 330, fitWidth: 330, height: 36
        })
        component.destroy()
        root._check(bar !== null, "responsive bar fixture builds")
        if (!bar) {
            for (const key of Object.keys(settings)) ShellSettings[key] = settings[key]
            for (const key of Object.keys(osd)) OsdBarState[key] = osd[key]
            root._next()
            return
        }
        const zones = bar.children.filter(item => item.orderKeys !== undefined)
        zones[0].widgetComponents = { workspaces: barLeftFactory }
        zones[0].orderKeys = ["workspaces"]
        zones[1].widgetComponents = { volume: barCenterFactory }
        zones[1].orderKeys = []
        zones[2].widgetComponents = { clock: barRightFactory }
        zones[2].orderKeys = ["clock"]
        // The offscreen platform has no ShellScreen. Exercise the real loader's
        // geometry while bypassing only its monitor-selection gate.
        const loader = bar.children.find(item => item.sourceComponent !== undefined && item.z === 2)
        loader.active = true
        root._barLayoutProbe = { step: 0, bar: bar, zones: zones, settings: settings, osd: osd }
        _barLayoutSettle.start()
    }

    Timer {
        id: _barLayoutSettle
        interval: 100
        onTriggered: {
            const s = root._barLayoutProbe
            const bar = s.bar
            const loader = bar.children.find(item => item.item && item.item._shouldShow !== undefined)
            const osd = loader ? loader.item : null
            switch (s.step++) {
            case 0:
                root._check(!bar.effectiveCompact && !bar.centerHasWidgets,
                    "an empty middle does not force a fitting bar into compact mode")
                bar.width = 600
                bar.fitWidth = 600
                s.zones[1].orderKeys = ["volume"]
                OsdBarState.kind = "volume"
                OsdBarState.label = "Volume"
                OsdBarState.icon = "V"
                OsdBarState.nextIcon = "V"
                OsdBarState.value = 1
                OsdBarState.muted = false
                OsdBarState.showing = true
                break
            case 1:
                root._check(osd && osd.state === "visible",
                    "the integrated OSD shows when enabled")
                root._check(loader && loader.x >= bar.titleFreeLeft
                        && loader.x + loader.width <= bar.titleFreeRight + 0.5,
                    "an integrated OSD stays clear of uneven side zones")
                ShellSettings.barCenterInGap = false
                bar.width = 440
                bar.fitWidth = 440
                break
            case 2: {
                // the side zones carry the live window title, so a fixed width can leave the gap uncrowded; narrow until it is
                const room = osd ? osd._availableWidth - osd._labelWidth : 0
                if (room >= 80 && (s.crowds || 0) < 3) {
                    s.crowds = (s.crowds || 0) + 1
                    bar.width = Math.max(1, bar.width - (room - 40))
                    bar.fitWidth = bar.width
                    s.step--
                    restart()
                    return
                }
                root._check(loader && loader.x >= bar.titleFreeLeft
                        && loader.x + loader.width <= bar.titleFreeRight + 0.5,
                    "a screen-centred OSD shifts into the available gap when crowded")
                const track = root._findTrayNode(osd, item => item.radius === 3
                    && item.height === 6)
                root._check(track && track.width > 0 && track.width < 80,
                    "a crowded integrated volume track contracts while retaining its reading"
                        + " (track " + (track ? track.width : "missing") + ", room " + room
                        + ", kind " + OsdBarState.kind + ", label width " + (osd ? osd._labelWidth : 0)
                        + ", font " + Settings.fontSize + ", bar " + bar.width
                        + ", edges " + bar.titleFreeLeft + "/" + bar.titleFreeRight + ")")
                s.track = track
                OsdBarState.value = 0.01
                bar.width = 300 + bar.gap * 2 + osd._iconWidth + osd._labelWidth + 17
                bar.fitWidth = bar.width
                break
            }
            case 3:
                // The compact transition also changes divider widths. Trim
                // the measured remainder after those widths have settled.
                if (s.track && s.track.width > 1.5 && (s.trims || 0) < 3) {
                    s.trims = (s.trims || 0) + 1
                    bar.width = Math.max(1, bar.width + 1 - s.track.width)
                    bar.fitWidth = bar.width
                    s.step--
                    restart()
                    return
                }
                root._check(s.track && Math.abs(s.track.width - 1) < 0.5
                        && s.track.children[0].width <= s.track.width,
                    "a nearly squeezed-out volume track keeps its fill within its bounds"
                        + " (track " + (s.track ? s.track.width : "missing") + ")")
                bar.width = 1
                bar.fitWidth = 1
                break
            case 4:
                root._check(osd && osd.width === 0 && osd.clip,
                    "an OSD with no free space clips its content instead of covering side widgets")
                OsdBarState.kind = "temp"
                OsdBarState.label = "A very long thermal warning ".repeat(20)
                bar.width = 600
                bar.fitWidth = 600
                break
            case 5: {
                const label = root._findTrayNode(osd, item => item.text === OsdBarState.label)
                root._check(osd && osd._labelWidth <= 240 * ShellSettings.uiScale
                        && label && label.truncated,
                    "long OSD alerts elide within a bounded width")
                root._check(osd && osd.Accessible.name === OsdBarState.label,
                    "an elided OSD alert retains its full accessible description")
                ShellSettings.osdEnabled = false
                root._check(osd && osd.state === "hidden" && !osd.visible,
                    "disabling OSD presentation hides a displayed integrated alert immediately")
                break
            }
            case 6: {
                const pill = pillFactory.createObject(barFixtureHost, {
                    compact: false, glyph: "V", shrinkDelay: 2400, height: 24
                })
                pill.text = Qt.binding(() => pill.compact ? "Short" : "A much longer reading")
                const row = pill.children.find(item => typeof item.forceLayout === "function")
                row.forceLayout()
                pill._minW = pill.rowWidth
                s.pill = pill
                s.expandedPillWidth = pill.implicitWidth
                pill.compact = true
                row.forceLayout()
                // headless rows never polish, so their implicit widths stay stale without this
                s.layout = () => s.zones.forEach(zone => {
                    zone.children.forEach(slot => { if (slot.forceLayout) slot.forceLayout() })
                    zone.forceLayout()
                })
                s.zones[1].widgetComponents = { windowTitle: barFlexibleFactory, volume: barCenterFactory }
                s.zones[1].orderKeys = ["windowTitle"]
                ShellSettings.barCenterInGap = true
                bar.width = 400
                bar.fitWidth = 400
                break
            }
            case 7:
                root._check(s.pill._minW <= s.pill.rowWidth
                        && s.pill.implicitWidth < s.expandedPillWidth && s.pill.shrinkDelay === 2400,
                    "compact mode releases a pill's old width without waiting for its reading-jitter delay")
                s.layout()
                root._check(bar.effectiveCompact && bar.textFitScale < 1
                        && bar._widgetLayoutWidth <= bar.width + 0.5
                        && s.zones[1].x >= bar.titleFreeLeft - 0.5
                        && s.zones[1].x + s.zones[1].width <= bar.titleFreeRight + 0.5,
                    "a crowded compact bar fits its middle title between controls instead of growing or overlapping")
                bar.width = 600
                bar.fitWidth = 600
                break
            case 8:
                root._check(!bar.effectiveCompact && bar.textFitScale === 1,
                    "a widened bar restores expanded widgets and their preferred text widths")
                ShellSettings.barCenterInGap = false
                break
            case 9:
                s.layout()
                root._check(bar.textFitScale < 1 && bar._widgetLayoutWidth <= bar.width + 0.5
                        && s.zones[1].x >= bar.titleFreeLeft - 0.5
                        && s.zones[1].x + s.zones[1].width <= bar.titleFreeRight + 0.5,
                    "screen-centred text budgets clear the wider side zone")
                s.zones[0].widgetComponents = { workspaces: barLeftFactory, windowTitle: barFlexibleFactory }
                s.zones[0].orderKeys = ["workspaces", "windowTitle"]
                s.zones[1].orderKeys = ["volume"]
                bar.width = 700
                bar.fitWidth = 700
                break
            case 10:
                s.layout()
                root._check(bar.textFitScale < 1 && bar._widgetLayoutWidth <= bar.width + 0.5,
                    "moving a long title to a side preserves space for screen-centred controls")
                s.zones[0].orderKeys = ["workspaces"]
                s.zones[2].widgetComponents = { clock: barRightFactory, windowTitle: barFlexibleFactory }
                s.zones[2].orderKeys = ["clock", "windowTitle"]
                break
            case 11:
                s.layout()
                root._check(bar.textFitScale === 1 && bar._widgetLayoutWidth <= bar.width + 0.5,
                    "moving flexible text to a roomier zone restores its preferred width")
                bar.width = 1
                bar.fitWidth = 1
                break
            case 12:
                root._check(bar.textFitScale === 0 && s.zones[2].widthMetrics.flexible === 180,
                    "a fully squeezed-out title remains measured without oscillating between visible and hidden")
                bar.width = 900
                bar.fitWidth = 900
                break
            case 13:
                root._check(bar.textFitScale === 1 && s.zones[2].widthMetrics.flexible === 180,
                    "a title with a zero-width slot reappears when space returns")
                bar.width = 1
                bar.fitWidth = 1
                break
            case 14:
                root._check(bar.effectiveCompact, "the crowded bar is compact before a hover")
                s.zones[2].pointerInside = true
                s.zones[2].orderKeys = ["clock"]
                bar.width = 900
                bar.fitWidth = 900
                break
            case 15:
                root._check(bar.effectiveCompact && bar._compactRemeasurePending,
                    "a widget disappearing from a compact bar defers remeasurement during a hover")
                s.zones[2].pointerInside = false
                break
            case 16:
                if (bar.effectiveCompact && (s.leaveWaits || 0) < 5) {
                    s.leaveWaits = (s.leaveWaits || 0) + 1
                    s.step--
                    restart()
                    return
                }
                root._check(!bar.effectiveCompact && !bar._compactRemeasurePending,
                    "the bar remeasures its expanded layout after the pointer leaves")
                const closingSlot = s.zones[2].children.find(item => item.key === "clock")
                const closingWidget = root._findTrayNode(closingSlot, item => item.collapsed !== undefined)
                if (closingWidget) {
                    closingWidget.show = false
                    closingWidget.implicitWidth = 7
                }
                root._check(closingWidget !== null && closingSlot?.visible,
                    "a widget whose content has faded keeps its slot while its width closes")
                if (closingWidget) closingWidget.implicitWidth = 0
                root._check(closingSlot !== undefined && !closingSlot.visible,
                    "the bar drops the closing slot once its width reaches zero")
                s.clock = closingWidget
                s.zones[1].orderKeys = ["windowTitle"]
                break
            case 17:
                // full, the 180 px title would ask 678 of 650; at its compact track width the widgets fit as they are
                s.layout()
                bar.width = 650
                bar.fitWidth = 650
                break
            case 18:
                s.layout()
                root._check(!bar.effectiveCompact && bar.textFitScale < 1,
                    "a long title shortens on a crowded bar before the bar tightens its widgets")
                bar.width = 560
                bar.fitWidth = 560
                break
            case 19:
                if ((s.tightenWaits || 0) < 3) {
                    s.tightenWaits = (s.tightenWaits || 0) + 1
                    s.step--
                    restart()
                    return
                }
                root._check(bar.effectiveCompact, "a bar too narrow for its widgets tightens")
                s.flips = 0
                s.countFlip = () => s.flips++
                bar.effectiveCompactChanged.connect(s.countFlip)
                if (s.clock) {
                    s.clock.implicitWidth = 60
                    s.clock.show = true
                }
                break
            case 20:
                if ((s.showWaits || 0) < 4) {
                    s.showWaits = (s.showWaits || 0) + 1
                    s.step--
                    restart()
                    return
                }
                if (s.clock) s.clock.show = false
                break
            case 21:
                if ((s.hideWaits || 0) < 4) {
                    s.hideWaits = (s.hideWaits || 0) + 1
                    s.step--
                    restart()
                    return
                }
                bar.effectiveCompactChanged.disconnect(s.countFlip)
                root._check(s.clock !== null && bar.effectiveCompact && s.flips === 0,
                    "a widget showing or hiding on a tightened bar leaves its density alone (flips " + s.flips + ")")
                s.pill.destroy()
                bar.destroy()
                for (const key of Object.keys(s.settings)) ShellSettings[key] = s.settings[key]
                for (const key of Object.keys(s.osd)) OsdBarState[key] = s.osd[key]
                OsdBarState._clearEntries()
                root._barLayoutProbe = null
                root._next()
                return
            }
            restart()
        }
    }

    // a bar window starts at a placeholder width before the compositor sizes it: the system monitor's budget must not
    // read the monitor's own width on the way up, or every resize logs a binding loop (the suite fails on those)
    property var _barBudgetProbe: null

    function _startBarBudgetProbe(): void {
        const settings = { barShowSystem: ShellSettings.barShowSystem, systemShowCpu: ShellSettings.systemShowCpu,
            valuesOnHover: ShellSettings.valuesOnHover }
        ShellSettings.barShowSystem = true
        ShellSettings.systemShowCpu = true
        // readings shown at rest: only then does the monitor's resting width follow the budget
        ShellSettings.valuesOnHover = false
        const component = Qt.createComponent("modules/bar/BarContent.qml")
        const bar = component.createObject(root, {
            screen: Quickshell.screens[0] ?? null, width: 100, fitWidth: 100, height: 36
        })
        component.destroy()
        root._check(bar !== null, "a bar starting at a placeholder width builds")
        if (!bar) {
            for (const key of Object.keys(settings)) ShellSettings[key] = settings[key]
            root._next()
            return
        }
        const zones = bar.children.filter(item => item.orderKeys !== undefined)
        zones[0].orderKeys = []
        zones[1].orderKeys = []
        zones[2].orderKeys = ["system", "clock"]
        root._barBudgetProbe = { step: 0, bar: bar, zones: zones, settings: settings }
        _barBudgetSettle.start()
    }

    Timer {
        id: _barBudgetSettle
        interval: 150
        onTriggered: {
            const s = root._barBudgetProbe
            const bar = s.bar
            if (s.step++ === 0) {
                bar.width = 1500
                bar.fitWidth = 1500
                restart()
                return
            }
            const slot = s.zones[2].children.find(item => item.key === "system")
            root._check(slot?.show === true && bar.systemWidthBudget > 0
                    && bar.systemWidthBudget <= bar.maximumWidth - s.zones[2].budgetMetrics.fixedWithoutMonitor,
                "the system monitor's budget follows a bar widening from its placeholder width")
            bar.destroy()
            for (const key of Object.keys(s.settings)) ShellSettings[key] = s.settings[key]
            root._barBudgetProbe = null
            root._next()
        }
    }

    property var _trayProbeItems: []
    property var _trayProbe: null

    function _checkWidgetAccessibility(settings): void {
        const parentToggle = root._findTrayNode(settings, item =>
            item.Accessible.role === Accessible.CheckBox
                && item.Accessible.name === ShellSettings.barWidgetMeta.tray.label)
        const appToggle = root._findTrayNode(settings, item => item.modelData === "probe-a"
            && typeof item.toggleShown === "function")
        root._check(parentToggle !== null && appToggle !== null,
            "widget settings expose both parent and per-app checkbox controls")
        if (parentToggle === null || appToggle === null) return
        root._check(parentToggle.Accessible.checkable && appToggle.Accessible.checkable,
            "widget settings checkboxes advertise that their states can be changed")
        parentToggle.Accessible.pressAction()
        root._check(!ShellSettings.trayWidget,
            "accessible widget checkbox press updates its configured visibility")
        parentToggle.Accessible.toggleAction()
        root._check(ShellSettings.trayWidget,
            "accessible widget checkbox toggle restores its configured visibility")
        settings.enabled = false
        parentToggle.Accessible.toggleAction()
        appToggle.Accessible.toggleAction()
        root._check(ShellSettings.trayWidget && !ShellSettings.trayItemHidden("probe-a"),
            "disabled widget settings reject accessible parent and per-app toggles")
        settings.enabled = true
        // recover the fixture even if the disabled-state assertion failed
        ShellSettings.trayWidget = true
        ShellSettings.setTrayItemHidden("probe-a", false)
        appToggle.Accessible.pressAction()
        root._check(ShellSettings.trayItemHidden("probe-a"),
            "accessible per-app checkbox press hides its tray icon")
        appToggle.Accessible.toggleAction()
        root._check(!ShellSettings.trayItemHidden("probe-a"),
            "accessible per-app checkbox toggle shows its tray icon")
        settings._showPanel("", true)
        appToggle.Accessible.toggleAction()
        root._check(!ShellSettings.trayItemHidden("probe-a"),
            "a closed tray disclosure rejects retained accessible checkbox actions")
        settings._showPanel("tray", true)
        settings._beginDrag("clock")
        parentToggle.Accessible.toggleAction()
        appToggle.Accessible.toggleAction()
        root._check(ShellSettings.trayWidget && !ShellSettings.trayItemHidden("probe-a"),
            "widget reordering cannot change visibility through accessible toggle actions")
        settings._finishDrag("clock")
        ShellSettings.trayWidget = true
        ShellSettings.setTrayItemHidden("probe-a", false)

        const layoutWas = [ShellSettings.barWidgetOrderLeft, ShellSettings.barWidgetOrderCenter,
            ShellSettings.barWidgetOrderRight]
        const barWas = { position: ShellSettings.barPosition, media: ShellSettings.barShowMedia,
            title: ShellSettings.showWindowTitle }
        const centerKeys = ["media", "windowTitle"]
        const withoutCenter = keys => keys.filter(key => !centerKeys.includes(key))
        ShellSettings.setBarWidgetLayout(withoutCenter(ShellSettings.barWidgetOrderLeftKeys),
            centerKeys, withoutCenter(ShellSettings.barWidgetOrderRightKeys))
        ShellSettings.barShowMedia = true
        ShellSettings.showWindowTitle = true
        ShellSettings.barPosition = "right"
        const [mediaToggle, titleToggle] = centerKeys.map(key => root._findTrayNode(settings, item =>
            item.Accessible.role === Accessible.CheckBox && item.Accessible.name === ShellSettings.barWidgetMeta[key].label))
        const sideLabels = mediaToggle?.Accessible.checked && mediaToggle.Accessible.description === "After playback starts"
            && titleToggle?.Accessible.checked && titleToggle.Accessible.description === ""
        const sideCount = root._findTrayNode(settings, item => item.zone === "center" && item.enabledCount === 2) !== null
        ShellSettings.barPosition = "top"
        root._check(sideLabels && sideCount
                && root._findTrayNode(settings, item => item.zone === "center" && item.enabledCount === 2) !== null
                && mediaToggle.Accessible.checked && titleToggle.Accessible.checked && titleToggle.Accessible.description === "",
            "widget settings count media and the focused window on every edge")
        ShellSettings.barPosition = barWas.position
        ShellSettings.barShowMedia = barWas.media
        ShellSettings.showWindowTitle = barWas.title
        ShellSettings.setBarWidgetLayout(layoutWas[0], layoutWas[1], layoutWas[2])
        const where = key => ShellSettings.barWidgetLocate(key)
        const rightKeys = ShellSettings.barWidgetOrderRightKeys
        const lastKey = rightKeys[rightKeys.length - 1]
        settings._moveBy(lastKey, -1)
        const steppedUp = where(lastKey).index === rightKeys.length - 2
        settings._moveBy(lastKey, 1)
        settings._moveBy(lastKey, 1)
        const heldAtEnd = where(lastKey).zone === "right" && where(lastKey).index === rightKeys.length - 1
        const firstRight = ShellSettings.barWidgetOrderRightKeys[0]
        const centerCount = ShellSettings.barWidgetOrderCenterKeys.length
        settings._moveBy(firstRight, -1)
        const crossed = where(firstRight).zone === "center" && where(firstRight).index === centerCount
        settings._moveBy(firstRight, 1)
        root._check(steppedUp && heldAtEnd && crossed
                && where(firstRight).zone === "right" && where(firstRight).index === 0,
            "arrow keys on a widget's grip move it one place, across a zone edge, and stop at the bar's end")
        const grip = root._findTrayNode(settings, item =>
            item.Accessible.name === "Move " + ShellSettings.barWidgetMeta.clock.label)
        root._check(grip !== null && grip.Accessible.role === Accessible.Button && grip.activeFocusOnTab,
            "each widget's grip is a keyboard stop a screen reader names as moving that widget")
        ShellSettings.setBarWidgetLayout(ShellSettings.barWidgetOrderLeftKeys, ShellSettings.barWidgetOrderCenterKeys,
            ["clock"].concat(ShellSettings.barWidgetOrderRightKeys.filter(k => k !== "clock")))
        if (grip) grip.Accessible.pressAction()
        const pressedOn = where("clock").zone === "right" && where("clock").index === 1
        ShellSettings.setBarWidgetLayout(ShellSettings.barWidgetOrderLeftKeys, ShellSettings.barWidgetOrderCenterKeys,
            ["clock"].concat(ShellSettings.barWidgetOrderRightKeys.filter(k => k !== "clock")))
        root._check(pressedOn, "pressing a widget's grip, as a screen reader does, moves it one place along the bar")
        const toggleOf = key => root._findTrayNode(settings, item => item.Accessible.role === Accessible.CheckBox
            && item.Accessible.name === ShellSettings.barWidgetMeta[key].label)
        const gripOf = key => root._findTrayNode(settings, item =>
            item.Accessible.name === "Move " + ShellSettings.barWidgetMeta[key].label)
        const readingsWas = [ShellSettings.systemShowCpu, ShellSettings.systemShowMemory, ShellSettings.systemShowTemp]
        ShellSettings.systemShowCpu = false
        ShellSettings.systemShowMemory = false
        ShellSettings.systemShowTemp = false
        const emptyMonitor = !SysInfo.monitorHasReadings && settings._noteFor("system") === "No readings to show"
        ShellSettings.systemShowMemory = true
        root._check(emptyMonitor && SysInfo.monitorHasReadings && settings._noteFor("system") === "",
            "widget settings explain a monitor with no usable readings and clear the note when one is selected")
        ShellSettings.systemShowCpu = readingsWas[0]
        ShellSettings.systemShowMemory = readingsWas[1]
        ShellSettings.systemShowTemp = readingsWas[2]
        const notesWas = { tools: SystemTools._tools, ddc: ShellSettings.ddcBrightnessEnabled, ready: SystemTools.ready }
        SystemTools.ready = true
        SystemTools._tools = Object.assign({}, notesWas.tools,
            { "@backlight": false, brightnessctl: false, ddcutil: true, timeout: true })
        ShellSettings.ddcBrightnessEnabled = false
        const ddcOffNote = settings._noteFor("brightness")
        SystemTools._tools = Object.assign({}, notesWas.tools, { "@backlight": false, brightnessctl: false, ddcutil: false })
        const noDdcNote = settings._noteFor("brightness")
        SystemTools._tools = notesWas.tools
        ShellSettings.ddcBrightnessEnabled = notesWas.ddc
        SystemTools.ready = notesWas.ready
        root._check(ddcOffNote === "Needs External brightness" && noDdcNote === "No backlight",
            "a desktop with ddcutil and External brightness off is told to turn it on, not that it has no backlight")
        const switchless = ShellSettings.barWidgetKeys.filter(k => ShellSettings.barWidgetMeta[k].setting === "")
        root._check(switchless.length >= 2 && switchless.every(k => settings._noteFor(k).length > 0),
            "every widget row without a switch says why: " + switchless.join(", "))
        const secondRight = ShellSettings.barWidgetOrderRightKeys[1]
        // a row's first stop is its options disclosure where it has one, else its grip
        const firstStop = (list, key) => {
            const row = root._findTrayNode(list, item => item.key === key && typeof item.tabStops === "function")
            return row ? row.tabStops().find(stop => stop && stop.activeFocusOnTab) ?? null : null
        }
        const collapseRow = root._findTrayNode(settings, item => item.key === "trayCollapsed" && item.visible)
        root._check(firstStop(settings, secondRight) !== null
                && settings._tabTarget(toggleOf("clock"), true) === firstStop(settings, secondRight)
                && settings._tabTarget(firstStop(settings, secondRight), false) === toggleOf("clock")
                && settings._tabTarget(gripOf("clock"), true) === toggleOf("clock")
                && collapseRow !== null && settings._tabTarget(toggleOf("tray"), true) === collapseRow
                && settings._tabTarget(collapseRow, true) === appToggle,
            "Tab walks each row's grip, switch, options and tray apps in the order drawn, not the order the rows were built")
        // a list of its own in a real window: the shared fixture has none, and moving it into one upsets the tray checks
        const keyHost = keyboardFixtureFactory.createObject(root)
        const keyList = Qt.createComponent("modules/menu/settings/DraggableWidgetList.qml")
            .createObject(keyHost.contentItem, { width: 320 })
        keyHost.requestActivate()
        keyHost.input.wait(80)
        const inList = (label, key) => root._findTrayNode(keyList, item => item.Accessible.name === label
            && item.visible && (key === undefined || item.Accessible.role === key))
        const label = key => ShellSettings.barWidgetMeta[key].label
        inList(label("clock"), Accessible.CheckBox).forceActiveFocus(Qt.TabFocusReason)
        keyHost.input.keyClick(Qt.Key_Tab)
        const tabbed = firstStop(keyList, secondRight).activeFocus
        keyHost.input.keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
        const backtabbed = inList(label("clock"), Accessible.CheckBox).activeFocus
        // clock is built last, so first on the right its drawn neighbour is not its built one
        const afterClock = ShellSettings.barWidgetOrderRightKeys.slice(1).find(key => ShellSettings.barWidgetMeta[key].setting.length > 0)
        keyHost.input.keyClick(Qt.Key_Down)
        const downDrawn = inList(label(afterClock), Accessible.CheckBox).activeFocus
        keyHost.input.keyClick(Qt.Key_Up)
        root._check(downDrawn && inList(label("clock"), Accessible.CheckBox).activeFocus,
            "arrow keys walk the widget switches in the order drawn, not the order the rows were built")
        const gripStops = []
        for (let i = 0, it = firstStop(keyList, ShellSettings.barWidgetOrderLeftKeys[0]); it && i < 40; i++) {
            gripStops.push(it.ownArrows === true)
            it = FocusWalk.next(it, Qt.Key_Down, it.mapToItem(null, 0, 0).x)
        }
        root._check(gripStops.length > 8 && !gripStops.includes(true),
            "Down through the widget list never lands on a grip, where the next press would move the widget")
        firstStop(keyList, ShellSettings.barWidgetOrderLeftKeys[0]).forceActiveFocus(Qt.TabFocusReason)
        keyHost.input.keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
        const leftList = keyHost.activeFocusItem !== null && keyList._rowOf(keyHost.activeFocusItem) === null
        // clock is built last: drawn first, the row Shift+Tab reaches from Reset below the list is not the last one built
        const drawnWas = [ShellSettings.barWidgetOrderLeftKeys, ShellSettings.barWidgetOrderCenterKeys, ShellSettings.barWidgetOrderRightKeys]
        ShellSettings.setBarWidgetLayout(["clock"].concat(drawnWas[0].filter(k => k !== "clock")),
            drawnWas[1].filter(k => k !== "clock"), drawnWas[2].filter(k => k !== "clock"))
        ShellSettings.setTrayItemHidden("probe-a", true)
        keyList._showPanel("tray", true)
        keyHost.input.wait(80)
        const resetButton = inList("Reset", Accessible.Button)
        if (resetButton) resetButton.forceActiveFocus(Qt.TabFocusReason)
        keyHost.input.keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
        const drawnNow = ShellSettings.barWidgetOrderLeftKeys.concat(ShellSettings.barWidgetOrderCenterKeys, ShellSettings.barWidgetOrderRightKeys)
        const backRow = keyHost.activeFocusItem ? keyList._rowOf(keyHost.activeFocusItem) : null
        const backFromReset = resetButton !== null && backRow !== null && backRow.key === drawnNow[drawnNow.length - 1]
        keyHost.input.keyClick(Qt.Key_Tab)
        const fromReset = backFromReset && resetButton.activeFocus
        const showAllApps = inList("Show all apps")
        if (showAllApps) showAllApps.forceActiveFocus(Qt.TabFocusReason)
        keyHost.input.keyClick(Qt.Key_Tab)
        const drawn = ShellSettings.barWidgetOrderLeftKeys.concat(ShellSettings.barWidgetOrderCenterKeys, ShellSettings.barWidgetOrderRightKeys)
        const afterTray = drawn[drawn.indexOf("tray") + 1]
        const pastTray = showAllApps !== null && keyHost.activeFocusItem !== null && (afterTray
            ? firstStop(keyList, afterTray).activeFocus : keyList._rowOf(keyHost.activeFocusItem) === null)
        keyList._showPanel("windowTitle", true)
        keyHost.input.wait(40)
        const iconRow = root._findTrayNode(keyList, item => item.key === "showWindowTitleIcon" && item.visible)
        if (iconRow) iconRow.forceActiveFocus(Qt.TabFocusReason)
        keyHost.input.keyClick(Qt.Key_Tab)
        const afterTitle = drawn[drawn.indexOf("windowTitle") + 1]
        const pastOptions = iconRow !== null && afterTitle !== undefined && firstStop(keyList, afterTitle)?.activeFocus === true
        const nameRow = root._findTrayNode(keyList, item => item.key === "showWindowTitleApp" && item.visible)
        if (nameRow) nameRow.forceActiveFocus(Qt.TabFocusReason)
        keyHost.input.keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
        const backToSwitch = nameRow !== null && inList(label("windowTitle"), Accessible.CheckBox)?.activeFocus === true
        ShellSettings.setTrayItemHidden("probe-a", false)
        ShellSettings.setBarWidgetLayout(drawnWas[0], drawnWas[1], drawnWas[2])
        keyHost.destroy()
        root._check(pastOptions && backToSwitch,
            "Tab from a widget's last option moves on to the next widget, and Shift+Tab from its first returns to its switch")
        root._check(fromReset,
            "Reset sits below the list: Shift+Tab from it reaches the last widget drawn, and Tab from there returns to it")
        root._check(pastTray,
            "Tab from the tray's Show all apps row moves on to the next widget instead of back to the tray's grip")
        root._check(tabbed && backtabbed && leftList,
            "real Tab and Shift+Tab keys follow the drawn order and leave the list past its first row")
        const chevron = root._findTrayNode(settings, item => item.visible
            && /^(Show|Hide) System tray options$/.test(String(item.Accessible.name)))
        const trayOpen = () => settings._panelOpen && settings._panelKey === "tray"
        const trayWasOpen = trayOpen()
        if (chevron) chevron.Accessible.pressAction()
        root._check(chevron !== null && chevron.Accessible.role === Accessible.Button && chevron.activeFocusOnTab
                && trayOpen() !== trayWasOpen,
            "the tray's app list opens and closes from the keyboard")
        // each row's options are the settings its panel lists, so a search result unfolds the row that holds it
        const keyedIn = item => {
            const found = []
            const walk = it => {
                if (!it) return
                const k = it.key || it.searchKey
                if (it.topRadius !== undefined && typeof k === "string" && k.length > 0) found.push(k)
                for (let i = 0; i < it.children.length; i++) walk(it.children[i])
            }
            walk(item)
            return found.sort().join(",")
        }
        const rowOf = key => root._findTrayNode(settings, item => item.key === key && item.panelHeight !== undefined)
        const panelsMatch = Object.keys(settings._panels).every(key => {
            settings._showPanel(key, true)
            const row = rowOf(key)
            const loader = row ? root._findTrayNode(row, item => item.objectName === "widget-options") : null
            const panel = loader ? loader.item : null
            return panel && row.panelHeight > 0 && settings._panelExtra === row.panelHeight
                && keyedIn(panel) === settings._panels[key].keys.slice().sort().join(",")
        })
        root._check(panelsMatch,
            "every widget's options panel holds exactly the settings it lists, and unfolds to its own height")
        settings._showPanel("", true)
        settings.revealOptions("networkSpeedInline")
        const revealed = settings._panelOpen && settings._panelKey === "network" && settings._panelReveal === 1
        const speed = root._findTrayNode(settings, item => item.key === "networkSpeedInline")
        ShellSettings.barPosition = "right"
        const sideSpeed = speed && speed.blocked && speed.dependsNote === "Only on a top or bottom bar"
        ShellSettings.barPosition = barWas.position
        root._check(sideSpeed && !speed.blocked,
            "Always show speed is available again when the bar returns to a horizontal edge")
        settings._showPanel("", true)
        settings.revealOptions("showWindowTitleApp")
        ShellSettings.barPosition = "right"
        const titleRows = ["showWindowTitleApp", "showWindowTitleIcon"].map(key => root._findTrayNode(settings, item => item.key === key))
        root._check(titleRows.every(row => row && row.blocked),
            "the title's app name and icon are off the table on a side bar, which shows the icon alone")
        ShellSettings.barPosition = barWas.position
        settings._showPanel("", true)
        settings.revealOptions("networkSpeedInline")
        settings.revealOptions("barHeight")
        root._check(revealed && settings._panelKey === "network",
            "a search result inside a widget's options unfolds that row at once; another page's setting unfolds none")
        settings._showPanel("", true)
        const sectionWas = MenuState.settingsSection
        const clockLink = root._findTrayNode(settings, item => item.visible && item.Accessible.name === "Clock settings")
        if (clockLink) clockLink.Accessible.pressAction()
        root._check(clockLink !== null && MenuState.settingsSection === "clock"
                && MenuState.flatSections.indexOf("indicators") < 0,
            "a widget with a settings page of its own links there from its row")
        MenuState.setSettingsSection(sectionWas)
        settings._showPanel(trayWasOpen ? "tray" : "", true)
        ShellSettings.setBarWidgetLayout(layoutWas[0], layoutWas[1], layoutWas[2])
    }

    function _checkTrayCell(s, widget, tile, icon): void {
        const label = tile ? root._findTrayNode(tile, item => item.reserveText !== undefined && item.expanded !== undefined) : null
        if (!widget || !tile || !icon || !label) {
            root._check(false, "the tray cell checks found the widget, its tile, icon and name")
            return
        }
        const pad = Metrics.pillPadFor(widget.compact)
        root._check(tile.width === widget.cellWidth && widget.cellWidth === widget.iconSize + 2 * pad
                && icon.width === Metrics.devicePx(widget.iconSize, icon.dpr)
                && Math.abs(icon.x + icon.width / 2 - widget.cellWidth / 2) < 0.01,
            "a tray icon sits centred in a cell with a glyph pill's padding, on whole device pixels")

        const spacingWas = ShellSettings.barSpacing
        ShellSettings.barSpacing = 4
        const tightGap = widget.itemGap
        ShellSettings.barSpacing = 12
        const wideGap = widget.itemGap
        const wideWidgetGap = Metrics.widgetGapFor(widget.compact)
        ShellSettings.barSpacing = spacingWas
        root._check(tightGap === 0 && wideGap > 0 && wideGap < wideWidgetGap,
            "tray icons abut at the tightest widget gap and stay closer than the widgets as it widens")

        const statusWas = s.first.status
        s.first.status = St.Status.Passive
        root._check(tile.opacity === 1 && icon.opacity === 1,
            "a passive tray app is idle, not off, and keeps its full colour")
        s.first.status = statusWas

        const hoverWas = ShellSettings.valuesOnHover
        const restRight = tile.width - (icon.x + icon.width)
        ShellSettings.valuesOnHover = false
        tile._dwelled = true
        root._check(!label.expanded && tile.width === widget.cellWidth,
            "with hover reveals off the tray names no app, like the clock's date and the workspace names")
        ShellSettings.valuesOnHover = true
        tile.syncMenuAnchor()
        const iconCentre = tile.mapToItem(null, icon.x + icon.width / 2, 0).x
        root._check(widget.labelLeads && label.expanded && label.width > 0 && label.x + label.width <= icon.x
                && Math.abs(tile.width - (icon.x + icon.width) - restRight) < 0.01
                && Math.abs(tile.menuAnchorX - iconCentre) < 0.5,
            "in the right zone a tray name grows to the icon's left, so the icon and its menu stay under the pointer")
        ShellSettings.setBarWidgetLayout("tray," + s.layout[0], s.layout[1],
            s.layout[2].split(",").filter(k => k !== "tray").join(","))
        root._check(!widget.labelLeads && label.x >= icon.x + icon.width && icon.x === pad,
            "in the left zone the name grows to the right, away from the edge that zone is pinned to")
        ShellSettings.setBarWidgetLayout(s.layout[0], s.layout[1], s.layout[2])
        tile._dwelled = false
        // resting on the next icon names it and drops the one left behind, as across the bar
        const next = root._findTrayNode(s.zone, item => typeof item.syncMenuAnchor === "function"
            && item.modelData === s.second)
        let handed = false
        if (next) {
            tile._dwelled = true
            widget._heldTile = tile
            next._dwelled = true
            widget._heldTile = next
            handed = !tile._dwelled && next._dwelled
            next._dwelled = false
            widget._heldTile = null
        }
        root._check(handed, "resting on another tray icon closes the name left behind, so only one shows at a time")
        // as in a bar zone: a name whose fold would slide the icon now rested on stays out until the hold ends
        const after = widget.labelLeads ? next : null
        let trayKept = false, trayFreed = false
        if (next && after) {
            s.zone.pointerInside = true
            s.zone.claimHold("tray")
            next._dwelled = true
            widget._heldTile = next
            tile._dwelled = true
            widget._heldTile = tile
            trayKept = widget.holdOpen && next._dwelled && tile._dwelled
            s.zone.pointerInside = false
            trayFreed = !next._dwelled && !tile._dwelled && widget._heldTile === null
        }
        root._check(trayKept && trayFreed,
            "a tray name whose fold would slide the icon rested on stays out until the pointer leaves the zone")
        ShellSettings.valuesOnHover = hoverWas
    }

    // the tray folded behind its arrow: only the arrow in the bar until the pointer settles on it, the arrow is pressed or
    // a menu or the keyboard is inside it; the arrow keeps the zone's outer side
    function _checkTrayFold(s, widget, tile): void {
        const openW = widget.implicitWidth
        const collapsedWas = ShellSettings.trayCollapsed
        ShellSettings.trayCollapsed = true
        const arrow = root._findTrayNode(widget, item => item.Accessible.name === "Show tray icons")
        const folded = !widget.unfolded && widget.implicitWidth === widget._arrowW && !tile.visible
        widget.holdOpen = true
        const held = widget.unfolded && tile.visible
            && Math.abs(widget.implicitWidth - (widget._arrowW + widget.itemGap + openW)) < 0.5
        const outer = arrow !== null && (widget.labelLeads ? Math.abs(arrow.x + arrow.width - widget.width) < 1 : arrow.x === 0)
        widget.holdOpen = false
        const refolded = !widget.unfolded && widget.implicitWidth === widget._arrowW
        root._check(arrow !== null && folded && held && outer && refolded,
            "a collapsed tray shows only its arrow, on the zone's outer side, and unfolds while the pointer holds the zone")
        if (arrow) arrow.Accessible.pressAction()
        const pressed = widget.unfolded
        if (arrow) arrow.Accessible.pressAction()
        root._check(pressed && !widget.unfolded, "the tray's arrow opens and folds it from the keyboard")
        s.first.status = St.Status.NeedsAttention
        const lit = widget._attentionFolded
        widget.holdOpen = true
        const litOpen = widget._attentionFolded
        widget.holdOpen = false
        s.first.status = St.Status.Active
        root._check(lit && !litOpen && !widget._attentionFolded,
            "an app asking for attention behind the fold lights the arrow, and only while folded")
        const second = root._findTrayNode(widget, item => item.modelData === s.second && item.pinned !== undefined)
        const rowOf = t => t.parent.children.filter(c => c.pinned !== undefined)
        ShellSettings.setTrayItemPinned("probe-a", true)
        // a row lays its icons out in the next frame
        tile.parent.forceLayout()
        const pinnedOut = tile.visible && tile.parent !== second.parent && !widget.unfolded && !second.visible
            && Math.abs(widget.implicitWidth - (tile.width + widget.itemGap + widget._arrowW)) < 0.5
        s.first.status = St.Status.NeedsAttention
        const pinnedQuiet = !widget._attentionFolded
        s.first.status = St.Status.Active
        ShellSettings.setTrayItemPinned("probe-b", true)
        const noArrow = widget._arrowW === 0 && !arrow.visible && second.visible
        ShellSettings.setTrayItemPinned("probe-b", false)
        ShellSettings.setTrayItemPinned("probe-a", false)
        const order = rowOf(tile)
        root._check(pinnedOut && pinnedQuiet && noArrow && tile.parent === second.parent
                && order.indexOf(tile) >= 0 && order.indexOf(tile) < order.indexOf(second),
            "a pinned app stays on the bar beside the folded arrow, no arrow when all are pinned, back in order unpinned")
        ShellSettings.trayCollapsed = false
        root._check(widget.implicitWidth === openW && arrow && !arrow.visible,
            "turning the collapse off gives the tray back its width with no arrow")
        ShellSettings.trayCollapsed = collapsedWas
    }

    function _startTrayProbe(): void {
        const state = {
            step: 0, enabled: ShellSettings.trayWidget, hidden: ShellSettings.trayHidden,
            reduce: ShellSettings.reduceMotion,
            layout: [ShellSettings.barWidgetOrderLeft, ShellSettings.barWidgetOrderCenter,
                ShellSettings.barWidgetOrderRight]
        }
        root._trayProbe = state
        ShellSettings.reduceMotion = true
        ShellSettings.trayWidget = true
        ShellSettings.trayHidden = ""
        trayIconFixture.setText('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16" fill="#ff6600"/></svg>')
        const source = "file://" + trayIconFixture.path
        state.first = trayItemFactory.createObject(root, { id: "probe-a", title: "First app", icon: source })
        state.second = trayItemFactory.createObject(root, { id: "probe-b", title: "Second app", icon: source })
        root._trayProbeItems = [state.first, state.second]
        const zoneComponent = Qt.createComponent("modules/bar/BarZone.qml")
        state.zone = zoneComponent.createObject(barFixtureHost, {
            orderKeys: ["tray"], widgetComponents: { tray: trayWidgetFactory },
            compact: true, height: 36
        })
        const settingsComponent = Qt.createComponent("modules/menu/settings/DraggableWidgetList.qml")
        state.settings = settingsComponent.createObject(root, {
            width: 320, trayItems: Qt.binding(() => root._trayProbeItems)
        })
        state.settings._showPanel("tray", true)
        _trayProbeSettle.restart()
    }

    Timer {
        id: _trayProbeSettle
        interval: 100
        onTriggered: {
            const s = root._trayProbe
            const tile = root._findTrayNode(s.zone, item => typeof item.syncMenuAnchor === "function"
                && item.modelData === s.first)
            const icon = root._findTrayNode(tile, item => item.backer !== undefined)
            const widget = root._findTrayNode(s.zone, item => item.trayModel !== undefined)
            // Image decoding is asynchronous; a busy test host can take longer
            // than one tick even for this local SVG. Keep a bound so a broken
            // fixture still fails, and do not wait past an explicit image error.
            if (s.step === 0 && (!tile || !icon || icon.status === Image.Loading)
                    && (s.readyTicks ?? 0) < 20) {
                s.readyTicks = (s.readyTicks ?? 0) + 1
                _trayProbeSettle.restart()
                return
            }
            switch (s.step++) {
            case 0:
                s.tile = tile
                root._check(tile && icon && icon.status === Image.Ready && s.zone.implicitWidth > 0,
                    "a tray icon renders in its real bar zone")
                root._checkTrayCell(s, widget, tile, icon)
                root._checkTrayFold(s, widget, tile)
                root._checkWidgetAccessibility(s.settings)
                s.settings._setTrayItemShown("probe-a", false)
                break
            case 1:
                root._check(tile === s.tile && tile.hidden && !tile.visible
                        && s.zone.implicitWidth > 0,
                    "hiding one tray app preserves its delegate and the other icon")
                s.settings._setTrayItemShown("probe-a", true)
                break
            case 2:
                root._check(tile === s.tile && tile.visible && icon && icon.status === Image.Ready,
                    "showing a hidden tray app reloads its icon without recreating its delegate")
                ShellSettings.setTrayItemHidden("probe-a", true)
                ShellSettings.setTrayItemHidden("probe-b", true)
                _trayProbeSettle.interval = 300
                break
            case 3:
                root._check(widget && !widget.show && widget.implicitWidth === 0
                        && s.zone.visibleKeys.length === 0,
                    "hiding every tray app removes the tray and its divider from the bar")
                s.settings._setTrayItemShown("probe-a", true)
                _trayProbeSettle.interval = 100
                break
            case 4:
                root._check(tile && tile.visible && icon && icon.status === Image.Ready
                        && s.zone.implicitWidth > 0 && s.zone.visibleKeys[0] === "tray"
                        && ShellSettings.trayItemHidden("probe-b"),
                    "showing an app restores an entirely hidden tray without unhiding other apps")
                ShellSettings.trayWidget = false
                break
            case 5:
                root._check(tile === s.tile && widget && !widget.show,
                    "a brief tray disable retains its delegates during the bar's unload delay")
                ShellSettings.trayWidget = true
                break
            case 6:
                root._check(tile === s.tile && tile.visible && icon && icon.status === Image.Ready,
                    "a quick tray off/on restores the same rendered icon")
                ShellSettings.trayWidget = false
                _trayProbeSettle.interval = 400
                break
            case 7:
                root._check(tile === null, "a persistently disabled tray releases its bar widget")
                ShellSettings.trayWidget = true
                _trayProbeSettle.interval = 100
                break
            case 8: {
                root._check(tile && tile.visible && icon && icon.status === Image.Ready
                        && s.zone.implicitWidth > 0,
                    "enabling an unloaded tray rebuilds its icons")
                ShellSettings.trayWidget = false
                const row = root._findTrayNode(s.settings, item => item.modelData === "probe-a"
                    && typeof item.toggleShown === "function")
                root._check(row && row.statusText === "Tray off" && !row.Accessible.checked,
                    "tray settings distinguish a saved visibility preference from the tray being off")
                if (row) row.toggleShown()
                root._check(ShellSettings.trayWidget && !ShellSettings.trayItemHidden("probe-a"),
                    "showing an app from its settings row also enables the tray")
                ShellSettings.setTrayItemHidden("probe-a", true)
                ShellSettings.setTrayItemHidden("stopped-app", true)
                s.settings._showAllTrayItems()
                root._check(ShellSettings.trayWidget && ShellSettings.trayHiddenIds.length === 0
                        && s.settings._trayIds.indexOf("stopped-app") >= 0
                        && s.layout[0] === ShellSettings.barWidgetOrderLeft
                        && s.layout[1] === ShellSettings.barWidgetOrderCenter
                        && s.layout[2] === ShellSettings.barWidgetOrderRight,
                    "show all restores running and stopped app preferences without resetting bar layout")
                const stopped = root._findTrayNode(s.settings, item => item.modelData === "stopped-app"
                    && item.statusText !== undefined)
                root._check(stopped && stopped.statusText === "Not running",
                    "restoring a stopped tray app explains why its icon is absent")

                const popup = TrayMenuState
                const handle = selectStubFactory.createObject(root)
                popup.toggleAt(17, null, handle, tile, s.first)
                popup.toggleAt(33, null, null, tile, s.second)
                root._check(popup.open && popup.sourceItem === s.second && popup.menuHandle === null,
                    "switching to a menu-less tray app keeps its own hide menu and source")
                popup.toggleAt(33, null, null, tile, s.second)
                root._check(!popup.open, "clicking the same tray menu's source closes it")
                popup.toggleAt(17, null, handle, tile, s.first)
                popup.menuHandle = null
                root._check(!popup.open, "a tray app losing its live menu closes the popup")
                popup.toggleAt(33, null, null, tile, s.second)
                popup.sourceItem = null
                root._check(!popup.open, "a menu-less app disappearing also closes its popup")
                popup.toggleAt(17, null, null, tile, s.first)
                ShellSettings.setTrayItemHidden("probe-a", true)
                root._check(!popup.open,
                    "hiding an app while its tray menu is open also closes that menu")
                ShellSettings.trayHidden = ""
                s.first.onlyMenu = true
                if (widget && tile) widget._activateItem(s.first, tile)
                root._check(popup.open && popup.sourceItem === s.first && s.first.activations === 0,
                    "a menu-only tray item's primary action always opens its menu")
                popup.close()
                handle.destroy()
                s.first.onlyMenu = false
                s.first.icon = ""
                root._check(tile && tile.fallbackVisible,
                    "a tray app without an icon shows its initial immediately")
                break
            }
            case 9: {
                root._check(tile && tile.visible && tile.fallbackVisible && s.zone.implicitWidth > 0,
                    "an icon-less app keeps a visible tray button and its bar slot")
                const initial = root._findTrayNode(tile, item => item.text === "F")
                root._check(initial && initial.visible && initial.parent.visible,
                    "the tray fallback contains the app's initial")
                if (widget && tile) widget._activateItem(s.first, tile)
                root._check(s.first.activations === 1,
                    "an icon-less tray app still responds to its primary action")
                const row = root._findTrayNode(s.settings, item => item.modelData === "probe-a"
                    && item.statusText !== undefined)
                const settingsInitial = root._findTrayNode(row, item => item.text === "F")
                root._check(row && row.statusText === "Shown" && settingsInitial && settingsInitial.visible,
                    "tray settings show a fallback without changing the app's visibility preference")
                s.first.icon = "file://" + ConfigStore.directory + "/missing-tray-icon.png"
                break
            }
            case 10:
                root._check(tile && tile.fallbackVisible && tile._providedIconFailed,
                    "a failed tray image falls back instead of leaving an empty button")
                if (widget && tile) {
                    widget.barActive = false
                    widget._activateItem(s.first, tile)
                    widget._openMenu(s.first, tile)
                }
                root._check(s.first.activations === 1 && !TrayMenuState.open,
                    "a sleeping tray rejects both app activation and menu opening")
                widget.barActive = true
                s.zone.visible = false
                tile.Accessible.pressAction()
                widget._activateItem(s.first, tile)
                widget._openMenu(s.first, tile)
                root._check(s.first.activations === 1 && !TrayMenuState.open
                        && !tile.Accessible.focusable,
                    "hiding the tray's parent rejects retained app and menu actions")
                TrayMenuState.close()
                s.first.activations = 1
                s.zone.visible = true
                root._check(tile.Accessible.focusable,
                    "revealing the tray's parent restores its app controls")
                s.first.icon = "file://" + trayIconFixture.path
                break
            case 11: {
                root._check(tile && icon && icon.status === Image.Ready
                        && !tile.fallbackVisible && !tile._providedIconFailed,
                    "a tray app gaining a valid icon replaces its fallback")
                s.first.icon = "file://" + trayIconFixture.path + "?frame=2"
                root._check(icon.status === Image.Loading && icon.opacity === 1 && !tile.fallbackVisible,
                    "a tray icon stays up while the app's next icon loads")
                s.trayFullWidth = widget ? widget.implicitWidth : 0
                root._trayProbeItems = []
                break
            }
            case 12: {
                // the last app's tile is gone before the fold starts; reduced motion snaps it, so hold it halfway
                // a Row lays out on polish, which this unrendered bar never reaches
                const trayRow = widget ? widget.children.find(c => typeof c.forceLayout === "function") : null
                if (trayRow) trayRow.forceLayout()
                if (widget) widget._showProgress = 0.5
                root._check(trayRow && trayRow.implicitWidth === 0 && s.trayFullWidth > 0
                        && Math.abs(widget.implicitWidth - s.trayFullWidth / 2) < 1,
                    "a tray whose last app leaves folds from the width it had, not from nothing")
                s.zone.destroy()
                s.settings.destroy()
                root._trayProbeItems = []
                s.first.destroy()
                s.second.destroy()
                ShellSettings.trayHidden = s.hidden
                ShellSettings.trayWidget = s.enabled
                ShellSettings.reduceMotion = s.reduce
                root._trayProbe = null
                root._next()
                return
            }
            }
            _trayProbeSettle.restart()
        }
    }

    function _startBarPointerProbe(): void {
        root._barPointerWindow = barPointerFactory.createObject(root)
        root._check(root._barPointerWindow !== null, "the bar pointer fixture creates an offscreen window")
        if (root._barPointerWindow) _barPointerSettle.restart()
        else Qt.callLater(root._next)
    }

    function _checkSidePointer(f, trayTile): void {
        const keys = ["barPosition", "barFloating", "barGap", "barHeight", "uiScale",
            "clock12h", "clockShowDate", "showSeconds"]
        const saved = keys.map(key => ShellSettings[key])
        ShellSettings.barPosition = "left"
        ShellSettings.barFloating = true
        ShellSettings.barGap = 8
        ShellSettings.barHeight = 28
        ShellSettings.uiScale = 1
        ShellSettings.clock12h = true
        ShellSettings.clockShowDate = true
        ShellSettings.showSeconds = false
        if (trayTile) {
            f.input.mouseMove(trayTile, 8, 12)
            f.input.wait(120)
            const initial = root._findTrayNode(trayTile, item => item.text === "B")
            root._check(f.tray.sideDetailItem === trayTile && f.tray.sideDetail === "Bar pointer app"
                    && initial && initial.parent.rotation === -90,
                "a dwelled side tray icon lends its name and position to the bar and keeps its fallback upright")
        }
        const strip = workspaceStripFactory.createObject(f.contentItem, { y: 80 })
        strip._mode = "resize"
        f.input.wait(20)
        const chip = root._findTrayNode(strip, item => item.objectName === "workspace-submap")
        if (chip) {
            strip.x = 240 - chip.x
            f.input.mouseMove(chip, chip.width / 2, chip.height / 2)
        }
        root._check(chip && strip.sideDetailItem === chip && strip.sideDetail === "resize",
            "the side workspace strip names the submap at its keyboard mark")
        strip.destroy()
        root._checkAutoHide(f.input)
        root._checkAutoHideCalls(f)
        const previous = Indicators.items
        Indicators.items = []
        Indicators.set("vpn", "󰦝", "Work VPN")
        Indicators.set("build", "󰔟", "Building")
        const zone = Qt.createComponent("modules/bar/SideZone.qml").createObject(f.contentItem, {
            x: 288, y: 4, width: Metrics.barHeight + 2 * Metrics.barWidgetReach,
            orderKeys: ["media", "indicators", "clock"],
            widgetComponents: { media: Qt.createComponent("modules/bar/widgets/MediaMark.qml"),
                indicators: Qt.createComponent("modules/bar/widgets/IndicatorsWidget.qml"), clock: clockFactory }
        })
        f.input.wait(20)
        const mark = root._findTrayNode(zone, item => item.wheelKey?.startsWith("media-mark:"))
        const clock = root._findTrayNode(zone, item => item.accessibleName?.startsWith("Clock, "))
        const marks = root._findTrayNode(zone, item => item.sideDetailItem !== undefined)
        root._check(mark && marks && clock, "the side zone loads the play mark, script indicators and stacked clock")
        if (mark && marks && clock) {
            f.input.mouseMove(marks, 1, 8)
            const first = marks.sideDetailItem
            const named = marks.sideDetail === "Work VPN"
            f.input.mouseMove(marks, 1, marks.height - 8)
            root._check(named && first && marks.sideDetailItem !== first && marks.sideDetail === "Building",
                "moving within one script slot changes both the label and the mark it belongs to")
            f.input.mouseWheel(mark, 0, 8, 0, 60, Qt.NoButton, Qt.NoModifier, 0)
            const scrolled = Scroll._accums[mark.wheelKey] === 60
            Scroll.resetControl(mark.wheelKey)
            f.input.mouseClick(mark, 0, 8, Qt.RightButton)
            const cap = root._findTrayNode(mark, item => item.hot !== undefined && item.selected !== undefined)
            root._check(scrolled && MenuState.anchorSource === mark && mark.width === zone.width
                    && cap && cap.width === mark.implicitWidth && cap.width < mark.width,
                "the play mark takes a wheel and right click at the screen edge without stretching its capsule")
            MenuState.close()
            f.input.mouseClick(clock, 0, 8, Qt.MiddleButton)
            f.input.wait(20)
            const suffix = root._findTrayNode(clock, item => item.visible && item.text === DateTime.cachedAmPm
                && item.font?.pixelSize === Settings.fontCaption)
            const digits = suffix ? suffix.parent.children.filter(item => item.visible && item.tabularDigits) : []
            const seconds = digits.length === 3 && digits[2].text === DateTime.cachedSeconds.slice(1)
            f.input.mouseClick(clock, clock.width - Metrics.barWidgetReach - 1, 8, Qt.MiddleButton)
            root._check(seconds && !digits[2].visible && !ShellSettings.showSeconds && DateTime.cachedSeconds === ""
                    && !ShellSettings.clockShowDate,
                "the stacked clock adds seconds above AM or PM, and its middle clicks go through the date as a top bar's do")
            ShellSettings.clockShowDate = true
            f.input.wait(20)
            root._check(root._findTrayNode(clock, item => item.text === DateTime.formatDate(DateTime.minuteSample, "ddd")) !== null,
                "the stacked clock has the day under its digits with Date on")
            const weatherWas = [ShellSettings.weatherEnabled, ShellSettings.clockShowWeather, Weather.loading, Weather._fetchedAt,
                Weather.temperature, Weather.failed, Weather.code]
            // a request under way keeps the check off the network
            Weather.loading = true
            Weather.failed = false
            Weather._fetchedAt = Date.now()
            Weather.temperature = -12
            Weather.code = 3
            ShellSettings.weatherEnabled = true
            ShellSettings.clockShowWeather = true
            f.input.wait(60)
            const degrees = root._findTrayNode(clock, item => item.visible && item.text === "-12°")
            const day = root._findTrayNode(clock, item => item.visible && item.text === DateTime.formatDate(DateTime.minuteSample, "d")
                && item.font?.pixelSize === Settings.fontCaption)
            root._check(degrees && day && degrees.mapToItem(clock, 0, 0).y > day.mapToItem(clock, 0, day.height).y
                    && degrees.width <= clock.implicitWidth && clock.sideDetail.indexOf("-12°") < 0,
                "Weather on the bar puts the temperature under the stacked clock's day, inside the bar's width")
            ShellSettings.clockShowWeather = weatherWas[1]
            ShellSettings.weatherEnabled = weatherWas[0]
            Weather.temperature = weatherWas[4]
            Weather._fetchedAt = weatherWas[3]
            Weather.failed = weatherWas[5]
            Weather.code = weatherWas[6]
            Weather.loading = weatherWas[2]
            const awakeWas = Idle.keepAwake, dndWas = ShellSettings.dnd
            Idle.keepAwake = true
            ShellSettings.dnd = true
            f.input.wait(60)
            const line = glyph => root._findTrayNode(clock, item => item.visible && item.text === glyph)
            const cup = line("󰅶"), bell = line("󰂛")
            root._check(cup && bell && cup.mapToItem(clock, 0, 0).y < bell.mapToItem(clock, 0, 0).y,
                "the stacked clock shows the bell under Keep Awake's mark, as a top bar shows both")
            Idle.keepAwake = awakeWas
            ShellSettings.dnd = dndWas
        }
        if (zone) zone.destroy()
        Indicators.items = previous
        keys.forEach((key, index) => ShellSettings[key] = saved[index])
    }

    function _checkBarWheelLifetimes(f, app, tile): void {
        const wheel = (target, x, y) => f.input.mouseWheel(target,
            target.width / 2, target.height / 2, x, y, Qt.NoButton, Qt.NoModifier, 0)
        const trayKey = item => item._wheelKey ?? ("tray:" + item.modelData.id)
        const resetTray = item => {
            Scroll.resetControl(trayKey(item) + ":h")
            Scroll.resetControl(trayKey(item) + ":v")
        }
        for (const gate of ["bar", "app", "widget"]) {
            resetTray(tile)
            app.wheelDelta = 0
            app.horizontalWheelDelta = 0
            wheel(f.tray, 0, 60)
            wheel(f.tray, 60, 0)
            if (gate === "bar") { f.tray.barActive = false; f.tray.barActive = true }
            if (gate === "app") {
                ShellSettings.setTrayItemHidden(app.id, true)
                ShellSettings.setTrayItemHidden(app.id, false)
            }
            if (gate === "widget") { ShellSettings.trayWidget = false; ShellSettings.trayWidget = true }
            wheel(f.tray, 0, 60)
            wheel(f.tray, 60, 0)
            root._check(app.wheelDelta === 0 && app.horizontalWheelDelta === 0,
                "tray scroll input starts fresh after concealing the " + gate)
        }
        resetTray(tile)
        const replacement = trayItemFactory.createObject(f, { id: app.id, title: "Replacement app" })
        wheel(f.tray, 0, 60)
        tile.modelData = replacement
        wheel(f.tray, 0, 60)
        root._check(replacement.wheelDelta === 0,
            "a replacement tray app cannot finish the previous app's partial scroll")
        tile.modelData = app
        replacement.destroy()
        resetTray(tile)
        const other = trayWidgetFactory.createObject(f.contentItem, {
            trayModel: Qt.binding(() => [app]), x: 300, y: 12, height: 48
        })
        f.input.wait(10)
        const otherTile = root._findTrayNode(other, item => item.modelData === app)
        app.wheelDelta = 0
        wheel(f.tray, 0, 60)
        wheel(other, 0, 60)
        root._check(app.wheelDelta === 0,
            "the same tray app on two bars has independent partial scroll gestures")
        wheel(f.tray, 0, 60)
        wheel(other, 0, 60)
        root._check(app.wheelDelta === 240,
            "each tray bar completes its own wheel notch")
        resetTray(tile)
        if (otherTile) resetTray(otherTile)
        other.destroy()
        const before = app.activations
        f.input.mousePress(f.tray, f.tray.width / 2, f.tray.height / 2, Qt.LeftButton, Qt.NoModifier, 0)
        for (let i = 0; i < 4; i++) {
            app.icon = i % 2 ? "utilities-terminal" : "application-x-executable"
            app.tooltipTitle = "Updating icon " + i
            f.input.wait(15)
        }
        f.input.mouseRelease(f.tray, f.tray.width / 2, f.tray.height / 2, Qt.LeftButton, Qt.NoModifier, 0)
        root._check(app.activations === before + 1
                && root._findTrayNode(f.tray, item => item.modelData === app) === tile,
            "tray icon and tooltip updates preserve an in-progress click and its delegate")

        const mediaKey = f.media._wheelKey ?? "media"
        Scroll.resetControl(mediaKey)
        wheel(f.media, 0, 60)
        const received = Scroll._accums[mediaKey] === 60
        f.media.barActive = false
        f.media.barActive = true
        root._check(received && Scroll._accums[mediaKey] === undefined,
            "concealing the media bar discards its partial track-switch gesture")
        Scroll.resetControl(mediaKey)
        wheel(f.media, 0, 60)
        Media.playerChanged()
        root._check(Scroll._accums[mediaKey] === undefined,
            "changing the media player discards a gesture meant for the previous player")
        Scroll.resetControl(mediaKey)
        wheel(f.media, 0, 60)
        f.media.layoutWidthLimit = 0
        root._check(Scroll._accums[mediaKey] === undefined,
            "squeezing media out of the bar discards its partial scroll")
        f.media.layoutWidthLimit = 180
        Scroll.resetControl(mediaKey)
        const otherMedia = mediaWidgetFactory.createObject(f.contentItem, {
            x: 220, y: 110, width: 140, layoutWidthLimit: 140
        })
        wheel(f.media, 0, 60)
        wheel(otherMedia, 0, 60)
        const otherMediaKey = otherMedia._wheelKey ?? "media"
        root._check(Scroll._accums[mediaKey] === 60 && Scroll._accums[otherMediaKey] === 60,
            "two media bars keep their partial track-switch gestures separate")
        Scroll.resetControl(mediaKey)
        Scroll.resetControl(otherMediaKey)
        otherMedia.destroy()
    }

    Timer {
        id: _barPointerSettle
        interval: 150
        onTriggered: {
            const f = root._barPointerWindow
            f.requestActivate()
            f.input.mouseMove(f.cell, 12, 12)
            root._check(f.cell.hovered && f.reports.join(",") === "2:true",
                "a real pointer entering a workspace reports its identity")
            f.cell.wsId = 3
            root._check(f.reports.join(",") === "2:true,2:false,3:true",
                "reassigning a hovered workspace slot clears its old identity before reporting the new one")
            f.cell.barActive = false
            root._check(f.reports.join(",") === "2:true,2:false,3:true,3:false",
                "concealing a hovered workspace clears the reported identity")
            f.cell.barActive = true
            f.input.mouseMove(f.contentItem, 260, 80)
            root._check(f.cell._reportedHoverId === -1,
                "leaving a reassigned workspace clears its hover identity")
            let quickActions = 0
            f.cell.quickActionsRequested.connect(() => { quickActions++ })
            f.input.mouseClick(f.cell, 12, 12, Qt.RightButton)
            root._check(quickActions === 1 && !f.cell.active, "right-click opens Quick Actions from any workspace")
            f.input.mouseMove(f.pill, 12, 12)
            f.input.wait(100)
            const passing = f.pill.expanded
            f.input.wait(Motion.pointerRest - 60)
            root._check(f.pill.hovered && !passing && f.pill.expanded,
                "a pointer that rests on a bar pill reveals it, and one that crosses it does not")
            let seconds = 0
            f.pill.secondaryActivated.connect(() => seconds++)
            f.input.mouseClick(f.pill, 12, 12, Qt.RightButton)
            const unoffered = seconds
            f.pill.hasSecondary = true
            f.input.mouseClick(f.pill, 12, 12, Qt.LeftButton)
            f.input.mouseClick(f.pill, 12, 12, Qt.RightButton)
            f.pill.barActive = false
            f.input.mouseClick(f.pill, 12, 12, Qt.RightButton)
            f.pill.barActive = true
            f.pill.hasSecondary = false
            root._check(unoffered === 0 && seconds === 1,
                "a right-click runs a pill's second action once: not where none is offered, not from a left click, not on a sleeping bar")
            Scroll._processDelta(30, f.pill.wheelKey, 60, 1, 0)
            f.pill.barActive = false
            root._check(!f.pill.hoverActive && !f.pill.expanded
                    && Scroll._accums[f.pill.wheelKey] === undefined,
                "concealing a hovered pill clears its reveal and partial wheel gesture")
            f.pill.barActive = true
            const oldKey = f.pill.wheelKey
            Scroll._processDelta(30, oldKey, 60, 1, 0)
            f.pill.wheelKey = "probe:replacement-route"
            root._check(Scroll._accums[oldKey] === undefined,
                "retargeting a pill forgets scroll input from the previous device")
            Scroll._processDelta(30, f.pill.wheelKey, 60, 1, 0)
            f.pill.collapsed = true
            root._check(Scroll._accums[f.pill.wheelKey] === undefined,
                "a collapsing pill discards its unfinished scroll gesture")
            const controls = [[volumePillFactory, "volume"], [microphonePillFactory, "microphone"],
                [brightnessPillFactory, "brightness"]]
            for (const [factory, name] of controls) {
                const first = factory.createObject(f.contentItem)
                const second = factory.createObject(f.contentItem)
                const firstPartial = Scroll._processDelta(60, first.wheelKey, 120, 2, 0)
                const secondPartial = Scroll._processDelta(60, second.wheelKey, 120, 2, 0)
                second._resetWheel()
                const firstNotch = Scroll._processDelta(60, first.wheelKey, 120, 2, 0)
                root._check(firstPartial === 0 && secondPartial === 0 && firstNotch === 1,
                    "each " + name + " pill has a separate wheel gesture even when both control the same device")
                first.destroy()
                second.destroy()
            }
            const barWas = { tray: ShellSettings.trayWidget, hidden: ShellSettings.trayHidden,
                scale: ShellSettings.uiScale, reduce: ShellSettings.reduceMotion,
                hover: ShellSettings.valuesOnHover, media: ShellSettings.barShowMedia, shown: Media.shown }
            ShellSettings.reduceMotion = true
            ShellSettings.valuesOnHover = false
            ShellSettings.trayWidget = true
            ShellSettings.trayHidden = ""
            const app = trayItemFactory.createObject(f, { id: "__bar_pointer_tray__", title: "Bar pointer app" })
            f.tray.trayModel = [app]
            f.input.wait(20)
            const trayTile = root._findTrayNode(f.tray, item => item.modelData === app)
            root._check(trayTile !== null, "the bar pointer fixture builds a tray app")
            if (trayTile) {
                for (const scale of [1, 1.5]) {
                    ShellSettings.uiScale = scale
                    for (const h of [32, 48]) {
                        f.tray.height = h
                        f.input.wait(10)
                        const before = app.activations
                        f.input.mouseClick(f.tray, f.tray.cellWidth / 2, 1, Qt.LeftButton)
                        f.input.mouseClick(f.tray, f.tray.cellWidth / 2, h - 1, Qt.LeftButton)
                        root._check(app.activations === before + 2,
                            "tray clicks reach both bar edges at height " + h + " and interface scale " + scale)
                    }
                }
                const cap = root._findTrayNode(trayTile, item => item.radius !== undefined
                    && item.color !== undefined && item.width === trayTile.width)
                f.input.mouseMove(f.contentItem, 390, 85)
                TrayMenuState.sourceItem = app
                // the tile is the anchor, as _openMenu passes it: only its own bar lights
                TrayMenuState.anchorSource = trayTile
                TrayMenuState.open = true
                root._check(cap && cap.height === Metrics.barRowHeight
                        && Math.abs(cap.y + cap.height / 2 - trayTile.height / 2) < 0.01
                        && cap.opacity === 1 && Qt.colorEqual(cap.color, Theme.barSelected),
                    "an open tray menu keeps a centred row-sized highlight on its full-height bar target")
                TrayMenuState.close()
                root._check(cap && cap.opacity === 0,
                    "closing a tray menu releases its selected highlight when the pointer is elsewhere")
            }
            ShellSettings.uiScale = barWas.scale
            ShellSettings.barShowMedia = true
            Media.shown = true
            const mediaClip = root._findTrayNode(f.media, item => item.preferredMaxW !== undefined)
            const longTrack = "The beginning of a long song title and its distinctive ending"
            if (mediaClip) mediaClip._shown = longTrack
            const mediaText = root._findTrayNode(f.media, item => item.text === longTrack && item.elide !== undefined)
            f.input.wait(20)
            f.input.mouseMove(f.media, Math.max(1, f.media.width / 2), 18)
            root._check(mediaText && mediaText.elide === Text.ElideLeft,
                "hovering a shortened media title reveals its ending with reduced motion")
            f.input.mouseMove(f.contentItem, 390, 85)
            root._check(mediaText && mediaText.elide === Text.ElideRight,
                "leaving the media title restores its beginning with reduced motion")
            const clockWas = ShellSettings.barShowClock
            const tabWas = MenuState.activeTab
            ShellSettings.barShowClock = true
            const clock = clockFactory.createObject(f.contentItem, { x: 215, y: 62, width: 160, height: 36 })
            CalendarState.close()
            MenuState.close()
            for (let tap = 0; tap < 2; tap++) {
                const touch = f.input.touchEvent(clock)
                touch.press(0, clock, 28, 18).commit()
                touch.release(0, clock, 28, 18).commit()
            }
            root._check(CalendarState.open && CalendarState.anchorSource === clock,
                "a double tap on the clock opens the calendar once")
            // on Hyprland the focus grab takes the click on the bar that closes it, so Qt counts the next tap a repeat
            CalendarState.close()
            {
                const touch = f.input.touchEvent(clock)
                touch.press(0, clock, 28, 18).commit()
                touch.release(0, clock, 28, 18).commit()
            }
            root._check(CalendarState.open,
                "a repeat tap on the clock opens the calendar again after a click elsewhere closed it")
            CalendarState.close()
            f.input.mouseClick(clock, 28, 18, Qt.RightButton)
            root._check(MenuState.open && MenuState.activeTab === MenuState.recentTab && MenuState.anchorSource === clock,
                "a right click on the clock opens History")
            MenuState.close()
            f.input.mouseClick(f.media, f.media.width / 2, 18, Qt.RightButton)
            root._check(MenuState.open && MenuState.activeTab === MenuState.mediaTab && MenuState.anchorSource === f.media,
                "a right click on the media widget opens Now Playing")
            MenuState.close()
            root._checkSidePointer(f, trayTile)
            MenuState.selectTab(tabWas)
            clock.destroy()
            const positionWas = ShellSettings.barPosition
            Capture._file = "/probe/recording.mp4"
            {
                // hung from the right, as the clock is by default
                const topClock = clockFactory.createObject(f.contentItem, { y: 62 })
                topClock.x = Qt.binding(() => 400 - topClock.width)
                f.input.wait(300)
                const dot = root._findTrayNode(topClock, item => item.visible && String(item.text ?? "").startsWith("󰑊"))
                const at = dot ? dot.mapToItem(f.contentItem, 0, 0).x : NaN
                const narrow = topClock.width
                topClock.holdOpen = true
                topClock._datePeek = true
                f.input.wait(400)
                root._check(dot && topClock.width > narrow && Math.abs(dot.mapToItem(f.contentItem, 0, 0).x - at) < 1
                        && root._showsText(topClock, " Click the red dot to stop  "),
                    "the clock names its recording mark on hover without moving the mark from under the pointer")
                topClock.destroy()
            }
            for (const edge of ["left", "right"]) {
                ShellSettings.barPosition = edge
                const sideClock = clockFactory.createObject(f.contentItem, { x: 215, y: 62 })
                f.input.wait(10)
                const mark = root._findTrayNode(sideClock, item => item.visible && item.text === "󰑊")
                if (mark) {
                    const point = mark.mapToItem(sideClock, mark.width / 2, mark.height / 2)
                    f.input.mouseClick(sideClock, point.x, point.y, Qt.LeftButton)
                }
                root._check(mark && !CalendarState.open && sideClock.sideDetail.includes("Click the red dot to stop"),
                    "the " + edge + " bar's recording mark takes a click instead of opening the calendar")
                f.input.mouseClick(sideClock, sideClock.width / 2, sideClock.height - 8, Qt.LeftButton)
                root._check(CalendarState.open && CalendarState.anchorSource === sideClock,
                    "the " + edge + " bar's time still opens the calendar during recording")
                CalendarState.close()
                sideClock.destroy()
            }
            Capture._file = ""
            ShellSettings.barPosition = positionWas
            ShellSettings.barShowClock = clockWas
            if (trayTile) root._checkBarWheelLifetimes(f, app, trayTile)
            f.media.forceActiveFocus(Qt.TabFocusReason)
            f.media.layoutWidthLimit = 0
            f.input.wait(10)
            root._check(f.media.width === 0 && !f.media.Accessible.focusable && !f.media.activeFocus,
                "a media widget squeezed completely out of the bar releases keyboard focus and its tab stop")
            f.tray.trayModel = []
            app.destroy()
            ShellSettings.trayWidget = barWas.tray
            ShellSettings.trayHidden = barWas.hidden
            ShellSettings.valuesOnHover = barWas.hover
            ShellSettings.barShowMedia = barWas.media
            Media.shown = barWas.shown
            ShellSettings.reduceMotion = barWas.reduce
            f.input.mouseMove(f.contentItem, 260, 80)
            f.close()
            f.destroy()
            root._barPointerWindow = null
            Qt.callLater(root._next)
        }
    }

    // reduced motion makes the resize one step, the case where a stale read stayed put until the calendar closed
    function _runClockAnchorCheck(): void {
        root._clockAnchorReduceWas = ShellSettings.reduceMotion
        root._clockAnchorDateWas = ShellSettings.clockShowDate
        ShellSettings.reduceMotion = true
        ShellSettings.clockShowDate = false
        root._clockAnchorStep = 0
        root._clockAnchorWindow = clockAnchorFactory.createObject(root)
        root._check(root._clockAnchorWindow !== null, "the clock anchor fixture creates an offscreen window")
        if (root._clockAnchorWindow) _clockAnchorSettle.restart()
        else Qt.callLater(root._next)
    }

    Timer {
        id: _clockAnchorSettle
        interval: 200
        onTriggered: {
            const clock = root._clockAnchorWindow.clock
            const middle = clock.mapToItem(null, clock.width / 2, 0).x
            const held = CalendarState.open && Math.abs(CalendarState.effectiveAnchorX - middle) < 1
            if (root._clockAnchorStep === 0) {
                clock._openCalendar()
                root._check(CalendarState.open && CalendarState.anchorSource === clock,
                    "a clock in a centred zone opens the calendar from itself")
                root._clockAnchorWidth = clock.width
                ShellSettings.clockShowDate = true
            } else if (root._clockAnchorStep === 1) {
                root._check(held && clock.width > root._clockAnchorWidth,
                    "a centred clock gaining its date keeps the open calendar on its middle")
                ShellSettings.clockShowDate = false
            } else {
                root._check(held, "a centred clock losing its date keeps the open calendar on its middle")
                CalendarState.close()
                root._clockAnchorWindow.close()
                root._clockAnchorWindow.destroy()
                root._clockAnchorWindow = null
                ShellSettings.clockShowDate = root._clockAnchorDateWas
                ShellSettings.reduceMotion = root._clockAnchorReduceWas
                Qt.callLater(root._next)
                return
            }
            root._clockAnchorStep++
            restart()
        }
    }

    property real _clockAnchorWidth: 0
}
