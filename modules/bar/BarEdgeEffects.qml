pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"

Item {
    id: root

    required property var screen
    required property bool active
    required property real floatingProgress
    required property real wrapRadius
    required property real innerRadius

    Item {
        anchors.centerIn: parent
        width: Metrics.barVertical ? root.height : root.width
        height: Metrics.barVertical ? root.width : root.height
        rotation: Metrics.barVertical ? 90 : 0

        Item {
            id: _track
            anchors.fill: parent
            // keep the sweep running from the start to the end of the bar while putting the line next to the desktop
            transform: Scale {
                origin.y: _track.height / 2
                yScale: Metrics.barAtBottom || (Metrics.barVertical && !Metrics.barOnRight) ? -1 : 1
            }

            Loader {
                id: _underline
                anchors.fill: parent
                active: root.active && ShellSettings.underlineGlow
                // compile the reactive outline only when enabled
                source: "BarUnderline.qml"
                onLoaded: {
                    item.floatingProgress = Qt.binding(() => root.floatingProgress)
                    item.wrapRadius = Qt.binding(() => root.wrapRadius)
                }
            }

            Loader {
                anchors.fill: parent
                active: root.active && ShellSettings.mediaVisualizerPosition === "underline"
                sourceComponent: Item {
                    BarSpectrum {
                        screen: root.screen
                        rimRadius: root.innerRadius
                        duck: _underline.item ? Math.min(0.82, _underline.item.eventGlow * 1.7) : 0
                    }
                }
            }
        }
    }
}
