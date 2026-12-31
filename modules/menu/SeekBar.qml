import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// how far the track is, on a line as wide as there is room, with its two times under the ends of it
Item {
    id: root

    property bool live: true
    property bool flowing: false
    property var swell: null
    property string wheelKey: ""
    property color ink: Theme.menuTextDetail
    readonly property real _position: _track.previewing ? _track.shownValue : Media.positionNow

    readonly property bool shown: Media.hasPosition
    visible: root.shown
    height: root.shown ? _track.height + 2 + _elapsed.implicitHeight : 0

    SliderTrack {
        id: _track
        width: parent.width
        height: 20
        min: 0; max: Media.length; step: 0
        nudgeStep: 5
        value: Media.positionNow
        interactive: root.live && Media.canSeek && Media.lengthKnown
        showThumb: interactive
        railHeight: 4
        thumbHeight: 20
        bubbleText: Media.formatElapsed(_track.shownValue, Media.length)
        wavy: true
        waveAmplitude: Media.playing ? 3 : 0
        waveFlowing: Media.playing && root.flowing && !_track.previewing
        waveSwellSource: root.swell
        hitPad: 4
        commitOnRelease: true
        interactionKey: String(Media.trackRevision)
        wheelKey: root.wheelKey + Media.trackRevision
        wheelNeedsRest: true
        accessibleName: "Playback position"
        accessibleValueText: Media.formatTime(root._position) + " of "
            + (Media.lengthKnown ? Media.formatTime(Media.length) : Media.endless ? "live" : "unknown")
        onChanged: position => Media.seekToPosition(position)
    }

    component Time: ShellText {
        y: _track.height + 2
        color: root.ink
        font.pixelSize: Settings.fontLabel
        // the colon at the digits' height, as the bar clock's: the font's own sits on the x-height
        font.features: ({ "case": 1 })
        ColorFade on color {}
    }
    Time {
        id: _elapsed
        text: Media.formatElapsed(root._position, Media.length)
        color: _track.previewing ? Theme.withAlpha(Theme.text, 0.85) : root.ink
    }
    Time {
        id: _total
        // a click swaps the length for the time left, as players do; it lasts the session
        readonly property bool _remaining: Media.showRemaining && Media.lengthKnown
        readonly property bool _on: root.live && _total.visible && Media.lengthKnown
        anchors.right: parent.right
        text: _total._remaining ? Media.formatRemaining(root._position, Media.length)
            : Media.lengthKnown ? Media.formatTime(Media.length)
            : Media.endless ? "LIVE" : "--:--"
        color: _totalHover.hovered || (_total._remaining && _track.previewing) ? Theme.withAlpha(Theme.text, 0.85) : root.ink
        Accessible.role: Accessible.Button
        Accessible.name: _total._remaining ? "Time left, press to show the length" : "Length, press to show the time left"
        Accessible.focusable: _total._on
        Accessible.onPressAction: if (_total._on) Media.showRemaining = !Media.showRemaining
        KeyboardFocus { interactive: _total._on; listNavigation: true; onActivated: Media.showRemaining = !Media.showRemaining }
        HoverHandler { id: _totalHover; enabled: _total._on; margin: 6; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: _total._on; margin: 6; onTapped: Media.showRemaining = !Media.showRemaining }
    }
}
