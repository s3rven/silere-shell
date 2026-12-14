pragma ComponentBehavior: Bound

import QtQuick
import "../../../config"
import "../../../services"

// compile the canvas only when a playing track has somewhere to draw
Loader {
    id: root

    required property var screen
    required property string placement
    property bool requested: true
    required property bool lowPower
    property real textTop: -1
    property real textBottom: -1
    readonly property bool followRim: placement === "underline"
    readonly property int fadeDuration: followRim ? Motion.slow : Motion.fast
    property real rimRadius: 0
    property real rimInset: 0
    property real peakOpacity: 1

    readonly property bool wanted: ShellSettings.mediaVisualizerPosition === placement && requested
        && Media.cavaReady && !ShellSettings.reduceMotion && !Idle.isQuiet && !Motion.unseen
        && Media.shown && Media.playing && Monitors.isActive(screen)
    // stop painting immediately, but retain the last frame until the fade finishes
    active: wanted || opacity > 0.001
    opacity: wanted && Media.cavaHasFrame ? peakOpacity : 0
    visible: opacity > 0.001
    MotionBehavior on opacity {
        NumberAnimation { duration: root.fadeDuration; easing.type: Easing.OutCubic }
    }

    source: Qt.resolvedUrl("MediaVisualizer.qml")
    onLoaded: {
        item.lowPower = Qt.binding(() => root.lowPower)
        if (root.followRim) {
            item.followRim = true
            item.rimRadius = Qt.binding(() => root.rimRadius)
            item.rimInset = Qt.binding(() => root.rimInset)
        } else {
            item.textTop = Qt.binding(() => root.textTop)
            item.textBottom = Qt.binding(() => root.textBottom)
        }
        item.presentationActive = Qt.binding(() => root.wanted)
    }
}
