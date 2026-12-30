pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../common"
import "controls"

// the panel's left edge: the tab strip, the drawers that slide out of it and the power slot.
// The panel owns tabs and geometry; this owns what is drawn in that strip
Item {
    id: rail

    required property var menu
    signal scrollToTopRequested()

    // a drawer names the tabs itself, unless the panel is too narrow to show it
    readonly property bool labelsShown: !rail.menu._navOverlay
        && (!rail.menu._railExpanded || rail.menu.navW < rail.menu._navMinW)
    readonly property real settingsNavHeight: _settingsDrawer.item?.implicitHeight ?? 0
    readonly property real _overlayOpacity: rail.menu._compactSettingsNav ? _settingsDrawer.opacity
        : rail.menu._compactRecentNav ? _recentDrawer.opacity : 0
    readonly property bool _overlayDrawn: rail.menu._navOverlay || rail._overlayOpacity > 0.001

    function holdDrawerLayouts(): void {
        _settingsDrawer.holdLayout()
        _recentDrawer.holdLayout()
    }

    // leaving the power rows with Escape hands the keys back to Power, as Home's lists hand them to their row
    function closePower(): void {
        _railPower.restoreFocusFrom(_powerRailSurface)
        rail.menu.powerOpen = false
    }

    // the power key lands on Lock, the one action there that takes nothing with it
    function focusPowerList(): void {
        const lock = _powerRailLoader.item?.lockRow ?? null
        const row = lock && lock.enabled ? lock : lock?.nextItemInFocusChain(true)
        if (rail.menu.powerOpen && row) row.forceActiveFocus(Qt.TabFocusReason)
    }

    // it only goes there: a letter meant for a window that lost the keys must never end the session
    function powerLetter(event): void {
        const row = InputState.rowForLetter(_powerRailLoader.item?.usableRows() ?? [], event)
        if (!row) return
        event.accepted = true
        row.forceActiveFocus(Qt.TabFocusReason)
    }

    // the right arrow on a tab: its docked section or app list first, else the page's first control. A tab just
    // switched to loads and fades its page in first, and the tab chain skips a page not yet shown (wrapping to Home), so
    // this tries again on a short beat while the keys are still on the rail
    function enterTab(index: int): void {
        if (rail.menu.activeTab !== index) rail.menu.switchTab(index)
        rail._enterTries = 0
        rail._enterFrom = rail.Window.window ? rail.Window.window.activeFocusItem : null
        _enterRetry.restart()
    }
    property int _enterTries: 0
    // where Right was pressed: a page landing after the keys moved on along the rail no longer pulls them in
    property Item _enterFrom: null
    Timer {
        id: _enterRetry
        interval: 40
        repeat: true
        onTriggered: {
            if (!rail._keysOnRail() || rail._enterActive() || ++rail._enterTries >= 15) stop()
        }
    }
    function _keysOnRail(): bool {
        const window = rail.Window.window
        return window !== null && window.activeFocusItem === rail._enterFrom
            && rail._within(window.activeFocusItem, _railNav)
    }
    function _within(item, ancestor): bool {
        for (let it = item; it; it = it.parent) if (it === ancestor) return true
        return false
    }
    function _enterActive(): bool {
        const tab = rail.menu.activeTab
        const drawer = tab === MenuState.settingsTab && rail.menu._settingsNavVisible && !rail.menu._compactSettingsNav
            ? _settingsDrawer : tab === MenuState.recentTab && rail.menu._recentNavDocked ? _recentDrawer : null
        if (!drawer) return rail.menu.focusPage()
        if (!drawer.item || !drawer.item.visible) return false
        if (tab === MenuState.settingsTab) drawer.item.focusCurrentSection()
        else drawer.item.focusCurrentFilter()
        const window = rail.Window.window
        return window !== null && rail._within(window.activeFocusItem, drawer.item)
    }

    function _activeTabItem(): Item {
        const tab = MenuState.activeTab
        return tab === MenuState.settingsTab ? _railSettings : tab === MenuState.recentTab ? _railRecent
            : tab === MenuState.mediaTab ? _railMedia : _railHome
    }
    function focusActiveTab(): void {
        rail._activeTabItem().forceActiveFocus(Qt.TabFocusReason)
    }
    // a keyboard open: the keys start on the open tab, which the selection already marks; ring and label wait for them
    function focusEntryTab(): void {
        const item = rail._activeTabItem()
        _railLabels.quietItem = item
        item.forceActiveFocus(Qt.TabFocusReason)
    }

    function stopWarmDelays(): void {
        _settingsWarmDelay.stop()
        _recentWarmDelay.stop()
    }

    width: rail._overlayDrawn ? rail.menu.railCollapsedW + rail.menu._navOverlayW : rail.menu.railW
    height: rail.menu.height

    RailLabelGroup { id: _railLabels }

    Timer {
        id: _recentWarmDelay
        interval: 90
        onTriggered: if (_railRecent.hovered) rail.menu.warmRecent()
    }

    Timer {
        id: _settingsWarmDelay
        // ignore incidental sweeps down the icon rail; this is input intent detection, not visual motion, so reduce-motion does not collapse the delay to zero
        interval: 90
        onTriggered: if (_railSettings.hovered) rail.menu.warmSettings()
    }

    Rectangle {
        id: _railSelection
        // the strip's order, which is not the tabs' numbering
        readonly property int _slotIndex: Math.max(0, [MenuState.homeTab, MenuState.recentTab, MenuState.settingsTab,
            MenuState.mediaTab].indexOf(rail.menu.activeTab))
        readonly property real _slot: _slotGlide.value
        SmoothGlide {
            id: _slotGlide
            target: _railSelection._slotIndex
            precision: 0.001
            gate: rail.menu._horizontalMotion
        }
        x: _railNav.x + (rail.menu.railCollapsedW - width) / 2
        y: _railNav.y + (_railHome.height - height) / 2
            + _slot * (_railHome.height + _railNav.spacing)
        // 30px is 37.5 device px at 1.25; whole pixels at a snapped position keep its outline even
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        width: Metrics.devicePx(30, _dpr); height: width; radius: Theme.radiusInline
        antialiasing: true
        color: Theme.menuControl
        transform: PixelSnap { item: _railSelection; dpr: _railSelection._dpr }
        OutlineBorder {
            radius: _railSelection.radius
            outlineColor: Theme.menuControlLine
        }
    }

    Column {
        id: _railNav
        width: rail.menu.railCollapsedW
        x: 0
        y: 10
        spacing: 6

        RailNavItem {
            id: _railHome
            labels: _railLabels
            glidingSelection: true
            railW: rail.menu.railCollapsedW
            glyph: "󰋜"
            label: "Home"
            labelPillEnabled: rail.labelsShown
            active: rail.menu.activeTab === MenuState.homeTab
            onTapped: rail.menu.switchTab(MenuState.homeTab)
            onEntered: rail.enterTab(MenuState.homeTab)
        }

        RailNavItem {
            id: _railRecent
            labels: _railLabels
            glidingSelection: true
            railW: rail.menu.railCollapsedW
            glyph: "󰋚"
            label: "Notifications"
            labelPillEnabled: rail.labelsShown
            active: rail.menu.activeTab === MenuState.recentTab
            onTapped: rail.menu.switchTab(MenuState.recentTab)
            onEntered: rail.enterTab(MenuState.recentTab)
            onHoveredChanged: {
                if (hovered) _recentWarmDelay.restart()
                else _recentWarmDelay.stop()
            }

            Rectangle {
                id: _railBadge
                // what you missed, as the clock's bell and Home count it: the whole history sat at its limit for good
                readonly property bool _show: Notifications.missedShown > 0 && !_railRecent.active
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                anchors.horizontalCenter: parent.horizontalCenter
                // follows the icon's corner, which moves out as the rail's glyphs scale
                readonly property int _corner: Math.max(8, Math.round(Settings.iconSize * 0.62))
                anchors.horizontalCenterOffset: _corner
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -_corner
                // whole device pixels at a snapped position, like the rail selection beside it
                width: Metrics.devicePx(Math.max(height, _railBadgeCount.implicitWidth + 7), _dpr)
                height: Metrics.devicePx(Math.max(14, Settings.fontTiny + 4), _dpr); radius: height / 2
                transform: PixelSnap { item: _railBadge; dpr: _railBadge._dpr }
                color: Theme.accent; antialiasing: true
                opacity: _show ? 1.0 : 0.0
                scale:   _show ? 1.0 : 0.5
                visible: opacity > 0.01
                transformOrigin: Item.Center
                MotionBehavior on opacity {NumberAnimation { duration: Motion.fast } }
                MotionBehavior on scale   {NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutCubic } }
                OutlineBorder {
                    radius: parent.radius
                    outlineWidth: 2
                    outlineColor: Theme.menuPane
                }
                ShellText {
                    id: _railBadgeCount
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Notifications.missedShown > 99 ? "99+" : Notifications.missedShown
                    color: Theme.background
                    font.pixelSize: Settings.fontTiny
                    font.weight: Font.Bold
                }
            }
        }

        RailNavItem {
            id: _railSettings
            labels: _railLabels
            glidingSelection: true
            railW: rail.menu.railCollapsedW
            glyph: "󰒓"
            label: "Settings"
            labelPillEnabled: rail.labelsShown
            active: rail.menu.activeTab === MenuState.settingsTab
            onTapped: rail.menu.switchTab(MenuState.settingsTab)
            onEntered: rail.menu.switchTab(MenuState.settingsTab)
            onHoveredChanged: {
                if (hovered) _settingsWarmDelay.restart()
                else _settingsWarmDelay.stop()
            }
        }

        RailNavItem {
            id: _railMedia
            readonly property string _title: Media.displayTitle.length > 0
                ? Media.displayTitle : "Now Playing"
            visible: opacity > 0.01
            enabled: Media.available
            opacity: Media.available ? 1 : 0
            scale: Media.available ? 1 : 0.8
            MotionBehavior on opacity { NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
            MotionBehavior on scale { NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
            labels: _railLabels
            glidingSelection: true
            railW: rail.menu.railCollapsedW
            label: SafeText.boundedText(_title, 32)
            labelPillEnabled: rail.labelsShown
            active: rail.menu.activeTab === MenuState.mediaTab
            onTapped: rail.menu.switchTab(MenuState.mediaTab)
            onEntered: rail.enterTab(MenuState.mediaTab)

            ClippingRectangle {
                id: _railCover
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                width: Metrics.devicePx(22, _dpr); height: width
                radius: Theme.radiusField
                // a frame round a cover; a bare note stands in the rail as the other icons do
                color: _railArt.visible ? Theme.menuControl : "transparent"
                opacity: Media.playing ? 1 : 0.55
                transform: PixelSnap { item: _railCover; dpr: _railCover._dpr }
                MotionBehavior on opacity { NumberAnimation { duration: Motion.medium } }

                ShellText {
                    anchors.centerIn: parent
                    opacity: _railApp.shown ? 0 : 1 - _railArt.opacity
                    visible: opacity > 0.01
                    text: Media.metadataPrivacyProtected ? "󰌾" : "󰝚"
                    color: _railMedia.active ? Theme.accentInk : Theme.withAlpha(Theme.subtext, 0.70)
                    ColorFade on color {}
                    font.pixelSize: Settings.iconSize
                }
                // without a cover, the player's own icon, as on the Now Playing page
                ShellIcon {
                    id: _railApp
                    readonly property bool shown: status === Image.Ready
                    anchors.centerIn: parent
                    anchors.alignWhenCentered: false
                    side: 16
                    opacity: 1 - _railArt.opacity
                    visible: opacity > 0.01
                    asyncSource: !_railMedia.visible || Media.metadataPrivacyProtected ? ""
                        : (IconResolver.appMeta(Media.playerName)?.icon ?? "")
                }
                Image {
                    id: _railArt
                    // the last cover stays up while the next one decodes, instead of blinking to the glyph
                    property bool _shown: false
                    anchors.fill: parent
                    source: _railMedia.visible ? Media.stableArtUrl : ""
                    onSourceChanged: if (String(source).length === 0) _shown = false
                    // a cover that fails to decode moves Media to the next candidate, as Now Playing does
                    onStatusChanged: {
                        if (status === Image.Ready) _shown = true
                        else if (status === Image.Error) { _shown = false; Media.artFailed(Media.stableArtUrl) }
                    }
                    retainWhileLoading: true
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: Math.ceil(_railCover.width * _railCover._dpr)
                    sourceSize.height: Math.ceil(_railCover.width * _railCover._dpr)
                    opacity: _shown ? 1 : 0
                    visible: opacity > 0.01
                    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                OutlineBorder {
                    z: 2
                    visible: _railArt.visible
                    radius: _railCover.radius
                    outlineWidth: 1
                    outlineColor: Theme.menuControlLine
                }
            }
        }
    }

    Item {
        id: _railPowerSlot
        readonly property int gap: 10
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        anchors.left: parent.left
        width: rail.menu.railCollapsedW
        // derived, not summed: RailNavItem is rowHeightFor(34), which grows with the
        // font, so a hardcoded total drops the icon below its own inset at larger type
        height: _railDivider.height + _railPowerSlot.gap + _railPower.height
        z: 9

        Hairline {
            id: _railDivider
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: 18
            color: Theme.menuDivider
        }

        RailNavItem {
            id: _railPower
            labels: _railLabels
            anchors.top: _railDivider.bottom
            anchors.topMargin: _railPowerSlot.gap
            anchors.horizontalCenter: parent.horizontalCenter
            railW: rail.menu.railCollapsedW
            glyph: "󰐥"
            label: "Power"
            labelPillEnabled: rail.labelsShown
            accentColor: Theme.error
            active: rail.menu.powerOpen
            onTapped: rail.menu.powerOpen = !rail.menu.powerOpen
        }
    }

    Item {
        // declared after the rail's buttons, so Tab reaches them before the section list or the power rows; z keeps
        // it painted beneath them
        z: -1
        anchors.fill: parent
        clip: true

        Rectangle {
            x: 0; y: 0
            width: (rail._overlayDrawn ? rail.menu.railCollapsedW : parent.width) + rail.menu.radius
            height: parent.height
            radius: rail.menu.radius
            antialiasing: true
            color: Theme.menuPane
        }

        Rectangle {
            x: rail.menu.railCollapsedW
            width: Math.max(0, parent.width - x)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: Theme.blend(Theme.menuPane, Theme.menuControl, 0.14)
            visible: parent.width > rail.menu.railCollapsedW + 0.5
            opacity: rail._overlayDrawn ? rail._overlayOpacity : 1
        }

        RailDrawer {
            id: _settingsDrawer
            x: rail.menu.railCollapsedW
            width: rail.menu._compactSettingsNav ? rail.menu._navOverlayW : rail.menu.navW
            revealedWidth: rail.menu._settingsNavOverlay ? width
                : Math.max(0, rail.menu.railW - rail.menu.railCollapsedW)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            shown: rail.menu._settingsNavVisible
            retained: rail.menu._settingsNavRetained
                || (MenuState.open && rail.menu.activeTab === MenuState.settingsTab)
            onEnabledChanged: if (enabled && rail.menu._settingsNavOverlay) item?.focusCurrentSection()
            content: Component {
                SettingsNav {
                    powerOpen: rail.menu.powerOpen
                    overlay: rail.menu._compactSettingsNav
                    onCurrentPageRetapped: rail.scrollToTopRequested()
                    onDismissRequested: rail.menu.dismissNav()
                    onRailRequested: rail.focusActiveTab()
                }
            }
        }

        RailDrawer {
            id: _recentDrawer
            x: rail.menu.railCollapsedW
            width: rail.menu._compactRecentNav ? rail.menu._navOverlayW : rail.menu.navW
            revealedWidth: rail.menu._recentNavOverlay ? width
                : Math.max(0, rail.menu.railW - rail.menu.railCollapsedW)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            shown: rail.menu._recentNavVisible
            retained: rail.menu._recentRetained
                || (MenuState.open && rail.menu.activeTab === MenuState.recentTab)
            onEnabledChanged: if (enabled && rail.menu._recentNavOverlay) item?.focusCurrentFilter()
            content: Component {
                RecentNav {
                    overlay: rail.menu._compactRecentNav
                    onFilterPicked: {
                        rail.scrollToTopRequested()
                        rail.menu.dismissNav()
                    }
                    onDismissRequested: rail.menu.dismissNav()
                    onRailRequested: rail.focusActiveTab()
                }
            }
        }

        ShellFlickable {
            id: _powerRailSurface
            x: rail.menu.railCollapsedW
            // the closing rows keep their open width while the rail clips them away, as the drawers keep their labels:
            // navW drops to the compact share the moment power closes, and every row reflowed 48 px narrower first
            property real _openW: rail.menu.navW
            Connections {
                target: rail.menu
                function onNavWChanged() { if (rail.menu.powerOpen) _powerRailSurface._openW = rail.menu.navW }
                function onPowerOpenChanged() { if (rail.menu.powerOpen) _powerRailSurface.scrollToTop() }
            }
            width: rail.menu.powerOpen ? rail.menu.navW : _powerRailSurface._openW
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            height: rail.menu.powerOpen
                ? Math.max(0, Math.min(contentHeight, rail.height - 20)) : 0
            contentWidth: width
            contentHeight: _powerRailLoader.height
            followFocusOnLayout: true
            interactive: rail.menu.powerOpen && contentHeight > height
            opacity: rail.menu.powerOpen ? 1 : 0
            visible: height > 0.5 || opacity > 0.001
            enabled: rail.menu.powerOpen

            MotionBehavior on height {
                id: _powerRailHeight
                NumberAnimation {
                    duration: _powerRailHeight.targetValue > 0 ? Motion.panelResize : Motion.panelCollapse
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: _powerRailHeight.targetValue > 0
                        ? Motion.emphasizedDecel : Motion.emphasizedAccel
                }
            }
            MotionBehavior on opacity {
                id: _powerRailFade
                NumberAnimation {
                    duration: Motion.fast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: _powerRailFade.targetValue > 0.5
                        ? Motion.standardDecel : Motion.standardAccel
                }
            }

            Loader {
                id: _powerRailLoader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                height: item ? item.implicitHeight : 0
                active: rail.menu.powerOpen || _powerRailSurface.height > 0.5
                sourceComponent: Component {
                    PowerRailContent { active: rail.menu.powerOpen }
                }
            }
        }
        MenuScrollThumb { list: _powerRailSurface; shown: rail.menu.powerOpen; rightInset: 2 }

    }
}
