import QtQuick
import "../services"

// a press that is felt: what it is put on (`scale: spring.scale`) gives a few px under the finger and springs back once
SpringGlide {
    id: root

    property bool pressed: false
    // the longer side of what gives, so a wide tile and a small button move by the same few px
    property real length: 64
    readonly property real scale: 1 - 5 * root.value / Math.max(40, root.length)

    target: root.pressed && !ShellSettings.reduceMotion ? 1 : 0
    spring: Motion.springRecoil.spring
    damping: Motion.springRecoil.damping
    precision: 0.02
}
