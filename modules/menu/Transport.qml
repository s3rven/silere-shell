import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// back, play and on, as one control in three pieces: round at its two ends and cut square where the pieces meet
Row {
    id: root

    property bool live: true
    property real side: Metrics.snap4(44 * Metrics.typeGain)
    property real playWidth: Metrics.snap4(68 * Metrics.typeGain)
    signal skipped(int by)

    spacing: 4

    component Skip: IconWell {
        id: _skip
        required property int by
        required property bool available
        readonly property bool _on: root.live && root.visible && _skip.available
        readonly property real _round: Theme.capsuleRadius(height)
        readonly property real _cut: 8 * Theme.roundness
        width: Metrics.snap4(root.side * 1.18)
        height: root.side
        radius: _skip._cut
        topLeftRadius: _skip.by < 0 ? _skip._round : _skip._cut
        bottomLeftRadius: topLeftRadius
        topRightRadius: _skip.by > 0 ? _skip._round : _skip._cut
        bottomRightRadius: topRightRadius
        hovered: _hover.hovered
        pressed: _tap.pressed
        opacity: _skip._on ? 1 : Theme.disabledOpacity
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
        Accessible.role: Accessible.Button
        Accessible.name: _skip.by < 0 ? "Previous track" : "Next track"
        Accessible.focusable: _skip._on
        Accessible.onPressAction: if (_skip._on) root.skipped(_skip.by)
        KeyboardFocus { interactive: _skip._on; listNavigation: true; onActivated: root.skipped(_skip.by) }
        HoverHandler { id: _hover; enabled: _skip._on; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: _tap; enabled: _skip._on; onTapped: root.skipped(_skip.by) }
        ShellText {
            anchors.centerIn: parent
            // off the round end, towards the cut one
            anchors.horizontalCenterOffset: -2 * _skip.by
            text: _skip.by < 0 ? "󰒮" : "󰒭"
            color: Theme.withAlpha(Theme.text, _hover.hovered ? 0.96 : 0.78)
            font.pixelSize: Settings.fontSize + 9
            ColorFade on color {}
        }
    }

    Skip { by: -1; available: Media.canGoPrevious }
    PlayButton { live: root.live; width: root.playWidth; height: root.side }
    Skip { by: 1; available: Media.canGoNext }
}
