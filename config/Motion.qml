pragma Singleton

import QtQuick
import Quickshell
import "../services"

Singleton {
    id: root

    readonly property bool _rm: ShellSettings.reduceMotion

    // set by shell.qml while a fullscreen window hides all the shell draws: an animation in flight then stops every Timer
    property bool unseen: false
    // set by shell.qml while a fullscreen window covers the only bar, or a key hid them all: the bar's own readers rest,
    // even while an OSD, a card or a popup draws above the window (those make unseen false, the bar stays covered)
    property bool barCovered: false

    function ms(base: int): int { return _rm ? 0 : base }

    // panel glides and page scrolls in flight; PixelSnap holds its offset until the last one settles
    property int layoutGlides: 0
    readonly property bool layoutGliding: layoutGlides > 0

    // one clock for all that only drifts, a wave or a record: each on a timer of its own, they redrew the window in turns
    property int drifting: 0
    signal drifted(int ms)
    Timer {
        id: _drift
        running: root.drifting > 0
        interval: 33
        repeat: true
        onTriggered: root.drifted(interval)
    }

    // folds in flight: what stands around one follows it frame by frame instead of gliding after it
    property int folds: 0
    readonly property bool folding: folds > 0

    // idle and reduce motion both mean "no visible motion"; taking both as arguments keeps it testable without a live idle state
    function allowsMotion(idle: bool, reduceMotion: bool): bool { return !idle && !reduceMotion && !root.unseen }

    // a pointer that has come to rest: with less, a widget unfolds while the pointer crosses it and pushes the one aimed at away
    readonly property int pointerRest: 250
    readonly property int instant: _rm ? 0 : 80
    readonly property int fast:    _rm ? 0 : 130
    readonly property int normal:  _rm ? 0 : 165
    readonly property int medium:  _rm ? 0 : 190
    readonly property int slow:    _rm ? 0 : 260
    readonly property int width:   _rm ? 0 : 180
    readonly property int color:   _rm ? 0 : 160
    // the whole shell recolours at once, so this is a scene change, not a state change
    readonly property int palette: _rm ? 0 : 420

    readonly property int hoverIn:  _rm ? 0 : 145
    readonly property int hoverOut: _rm ? 0 : 190
    readonly property int press:    _rm ? 0 : 90
    readonly property real hoverScale: 1.018
    readonly property real pressScale: 0.965

    // one tactile acknowledgement for the whole shell; surfaces vary the amplitude, never the timing
    readonly property int bumpRise:   _rm ? 0 : 70
    readonly property int bumpSettle: _rm ? 0 : 140

    // springs in SpringGlide's terms (spring = 0.016 k, damping = 0.032 z sqrt k), all still to the eye inside 0.4 s. A
    // place never passes its mark, or the control would lie for a moment; a shape may, and only after a hand has moved it
    readonly property var springTravel: ({ spring: 11.2, damping: 0.85 })   // a handle on its way (k 700, z 1)
    readonly property var springLead:   ({ spring: 12.8, damping: 0.543 })  // the edge in front (k 800, z 0.6)
    readonly property var springTrail:  ({ spring: 6.1, damping: 0.499 })   // the edge behind it (k 380, z 0.8)
    readonly property var springRecoil: ({ spring: 7.0, damping: 0.503 })   // a pulled end let go (k 440, z 0.75)

    // shared curves keep surfaces, content and shadows on the same velocity profile. The trailing 1,1 is the bezier end point Qt requires
    readonly property var standard:        [0.2, 0.0, 0.0, 1.0, 1, 1]
    readonly property var standardDecel:   [0.0, 0.0, 0.0, 1.0, 1, 1]
    readonly property var standardAccel:   [0.3, 0.0, 1.0, 1.0, 1, 1]
    // ease-out-cubic, not M3's emphasized decelerate: that curve opens at 14x linear velocity, which
    // spends half the travel in the first frame and crawls the rest. Nothing here moves far enough
    readonly property var emphasizedDecel: [0.215, 0.61, 0.355, 1.0, 1, 1]
    readonly property var emphasizedAccel: [0.3, 0.0, 0.8, 0.15, 1, 1]

    readonly property real popScaleFrom: 0.985
    // the card starts behind the bar and clears it inside the first frame, while it is still
    // near-transparent: travel shorter than the 8px popup gap reads as a twitch, not a drop
    readonly property real popEdgeOffset: 12
    readonly property int  popIn:      _rm ? 0 : 240
    readonly property int  popInFade:  _rm ? 0 : 160
    readonly property int  popOut:     _rm ? 0 : 150
    // the popup window unmaps on opacity, so the fade has to outlast the travel or the card dissolves two thirds of the way through its own exit
    readonly property int  popOutFade: _rm ? 0 : 190
    readonly property int  popSettle:  _rm ? 0 : 240

    // scroll physics are user-driven, not animation: they stay put under reduce-motion
    readonly property real flickDeceleration: 1800
    readonly property real flickVelocity:     2200

    // the largest moving surface in the shell: a pill's duration reads as a snap at this size
    readonly property int panelResize:   _rm ? 0 : 240
    readonly property int panelCollapse: _rm ? 0 : 150
    // quiet window a viewport must hold before scroll affordances trust it (see ScrollSettle)
    readonly property int panelSettle:   _rm ? 0 : 180
    // never shorter than panelResize, or content lands opaque inside a still-resizing panel
    readonly property int pageIn:      _rm ? 0 : panelResize
    readonly property int pageOut:     _rm ? 0 : 120
    readonly property real pageOffset: 10
    readonly property real pageLift: 4

    readonly property int barMorph: _rm ? 0 : 260
}
