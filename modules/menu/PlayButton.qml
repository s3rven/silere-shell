import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// play and pause, the one button of a player that is always wanted: filled, round at the ends while it waits and squarer
// while it plays
Item {
    id: root

    property bool live: true
    readonly property bool _on: root.live && root.visible && Media.canTogglePlaying

    width: Metrics.snap4(64 * Metrics.typeGain)
    height: Metrics.snap4(40 * Metrics.typeGain)
    opacity: root._on ? 1 : Theme.disabledOpacity
    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }

    Accessible.role: Accessible.Button
    Accessible.name: Media.playing ? "Pause" : "Play"
    Accessible.focusable: root._on
    Accessible.onPressAction: if (root._on) Media.togglePlay()
    KeyboardFocus { interactive: root._on; radius: _face.radius; listNavigation: true; onActivated: Media.togglePlay() }
    HoverHandler { id: _hover; enabled: root._on; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: _tap; enabled: root._on; onTapped: Media.togglePlay() }

    IconWell {
        id: _face
        anchors.fill: parent
        radius: Media.playing ? Math.min(Theme.radiusCard, height / 2) : Theme.capsuleRadius(height)
        MotionBehavior on radius { gate: root.live; NumberAnimation { duration: Motion.normal; easing.type: Easing.InOutCubic } }
        lit: true
        hovered: _hover.hovered
        pressed: _tap.pressed
    }
    PlayGlyph {
        anchors.centerIn: parent
        side: Math.round(root.height * 0.4)
        playing: Media.playing
        color: _face.ink
        animate: root.live
    }
}
