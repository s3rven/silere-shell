pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Pill {
    id: root

    property var screen: null

    show: ShellSettings.barShowMedia && Media.shown
    sideName: Media.displayTitle || Media.label
    sideDetail: Media.displayTitle.length > 0 ? Media.displayArtist || Media.sourceLabel : ""
    readonly property bool sideCover: true
    glyph: Media.playing ? "󰏤" : "󰐊"
    glyphColor: Media.playing ? Theme.withAlpha(Theme.barAccentMark, 0.92)
        : Theme.withAlpha(Theme.barSubtext, 0.72)
    // the cover takes most of the bar's width; without one the glyph keeps its size
    readonly property bool _cover: ShellSettings.mediaWidgetCover && Media.stableArtUrl.length > 0
    glyphPixelSize: root._cover ? Math.round(Math.min(Metrics.barHeight - 10, Metrics.barRowHeight - 4) / 1.1) : Settings.iconSize + 1
    glyphItem: root._cover ? _coverArt : null
    Component {
        id: _coverArt
        CoverArt {
            radius: root.glyphRing >= 0 ? width / 2 : 5
            live: root.show
            glyphSize: Settings.iconSize
            overlayGlyph: root.hovered || !Media.playing ? root.glyph : ""
        }
    }
    // a narrow bar uses the compact padding so the ring and capsule both fit
    compact: ShellSettings.barCompact || root.ringSize + 2 * Metrics.pillPadFor(false) > Metrics.barHeight
    glyphRing: ShellSettings.mediaWidgetHelper && Media.lengthKnown
        ? Math.round(Media.positionRatio * 100) / 100 : -1

    interactive: true
    readonly property string _playAction: !Media.canTogglePlaying ? "" : Media.playing ? "Pause" : "Play"
    accessibleName: [root._playAction, Media.label].filter(part => part.length > 0).join(" ") || "Media"
    pressed: _tap.pressed
    onActivated: Media.togglePlay()

    TapHandler {
        id: _tap
        enabled: root.canActivate
        gesturePolicy: TapHandler.ReleaseWithinBounds
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onTapped: (eventPoint, button) => {
            if (!root.canActivate) return
            if (button === Qt.MiddleButton)
                Media.focusPlayer()
            else if (button === Qt.RightButton) {
                // a repeat tap may not close what the first opened
                if (_tap.tapCount === 1 || !(MenuState.open && MenuState.activeTab === MenuState.mediaTab))
                    MenuState.toggleTabAt(MenuState.mediaTab, root, root.screen)
            } else {
                root.activated()
            }
        }
    }

    wheelKey: "media-mark:" + root
    Connections {
        target: Media
        function onPlayerChanged() { Scroll.resetControl(root.wheelKey) }
    }
    WheelHandler {
        enabled: root.wheelEnabled
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            if (!root.wheelEnabled) { event.accepted = false; return }
            event.accepted = true
            const n = Scroll.processControlWheel(event, root.wheelKey)
            if (n > 0)      Media.next()
            else if (n < 0) Media.previous()
        }
    }
}
