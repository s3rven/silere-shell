pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../common"

PanelWindow {
    id: osd

    required property ShellScreen targetScreen

    screen:         targetScreen
    color:          "transparent"
    exclusiveZone:  -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "silere-osd"

    implicitHeight: Math.max(150, Math.ceil((stack.implicitHeight + 24) / 64) * 64)
    // cap the surface for both the output and the cost of recompositing it on every animated frame
    implicitWidth: Math.max(1, Math.min(576, 8 * Math.floor((osd.targetScreen?.width ?? 576) / 8)))
    // leave room for the shadow; a multiple of eight centres the pill on the four-pixel grid
    readonly property int _pillLimit: Math.max(1, 8 * Math.floor((implicitWidth - 32) / 8))

    // the first place nothing open covers: beside the widget it speaks for on a side bar, the bar's end of the screen, the
    // other end. Kept while it shows, as moving a mapped surface blinks
    property var _held: null
    readonly property string _place: osd._held ?? osd._freePlace
    readonly property string _freePlace: {
        const at = Metrics.barAtBottom ? ["bottom", "top"] : ["top", "bottom"]
        if (!isNaN(osd._along)) at.unshift("side")
        return at.find(place => osd._clear(place)) ?? at[at.length - 1]
    }
    readonly property bool _side: osd._place === "side"
    readonly property bool _bottom: osd._place === "bottom"
    readonly property real _edgeY: Metrics.popupClearanceOn(osd.targetScreen, 2)
    readonly property int _sidePad: 16
    readonly property int _pillRoom: Metrics.rowHeightFor(40) + 8

    // the middle of that widget down the screen, NaN with none
    readonly property real _along: {
        const newest = OsdBarState.entries.count > 0 ? OsdBarState.entries.get(OsdBarState.entries.count - 1).kind : ""
        const key = ({ volume: "volume", microphone: "microphone", brightness: "brightness", battery: "battery", charge: "battery", temp: "system" })[newest]
        const bar = Metrics.barVertical && key ? OverlayCoordinator.bars.find(b => b.targetScreen === osd.targetScreen) : null
        return bar?.alongOf && !OsdBarState.barConcealed ? bar.alongOf(key) : NaN
    }
    readonly property real _sideTop: Metrics.snap4(Math.max(8, Math.min((osd.targetScreen?.height ?? 0) - osd.implicitHeight,
        osd._along - osd._pillRoom / 2 - 4)))
    function _clear(place: string): bool {
        const screen = osd.targetScreen
        if (!screen) return true
        const w = Math.round(300 * Metrics.typeGain), h = osd._pillRoom + 8
        const x = place !== "side" ? (screen.width - w) / 2
            : Metrics.barOnRight ? screen.width - osd._sideMargin - osd._sidePad - w : osd._sideMargin + osd._sidePad
        const y = place === "side" ? osd._sideTop : place === "top" ? osd._edgeY : screen.height - osd._edgeY - h
        const meets = box => !!box && box.width > 0 && box.height > 0
            && box.x < x + w && box.x + box.width > x && box.y < y + h && box.y + box.height > y
        const notices = NotificationKeys.surface
        return !(OverlayCoordinator.cardScreen === screen && meets(OverlayCoordinator.cardRect))
            && !(notices?.targetScreen === screen && meets(notices.inputRect))
    }
    readonly property real _sideMargin: Metrics.snap4Up(Metrics.barSideClearanceOn(osd.targetScreen, Metrics.barOnRight, 8)) - osd._sidePad
    // a side bar has no room for the OSD inside it, so it shows here instead
    readonly property bool _active: !ShellSettings.osdBarIntegrated || OsdBarState.barConcealed || Metrics.barVertical

    anchors {
        top:    !osd._bottom
        bottom: osd._bottom
        left:   osd._side && !Metrics.barOnRight
        right:  osd._side && Metrics.barOnRight
    }

    // at 1.25 only multiples of 4 land on whole output pixels, so every offset down to the pill stays on that grid
    margins.top:    osd._side ? osd._sideTop : osd._bottom ? 0 : Metrics.snap4Up(osd._edgeY)
    margins.bottom: osd._bottom ? Metrics.snap4Up(osd._edgeY) : 0
    margins.left:   osd._side && !Metrics.barOnRight ? osd._sideMargin : 0
    margins.right:  osd._side && Metrics.barOnRight ? osd._sideMargin : 0
    mask: Region {}
    BackgroundEffect.blurRegion: Region { regions: osd._blurShapes }
    property var _blurShapes: []

    visible: osd._active && OsdBarState.activeCount > 0
    // loaded for a key press, the window draws only once the compositor has configured it; a pill that rose before
    // that first frame showed already 70% faded in. Shown again after a hide, it waits once more
    property bool presented: false
    onVisibleChanged: {
        osd._held = visible ? osd._place : null
        if (!visible) osd.presented = false
    }
    Component.onCompleted: if (osd.visible) osd._held = osd._place
    Connections {
        target: osd.presented ? null : stack.Window.window
        function onFrameSwapped() { osd.presented = true }
    }

    Column {
        id: stack
        x: !osd._side ? Metrics.snap4((parent.width - width) / 2) : Metrics.barOnRight ? parent.width - osd._sidePad - width : osd._sidePad
        spacing: 8

        states: [
            State {
                name: "top"
                when: !osd._bottom
                AnchorChanges { target: stack; anchors.top: parent.top; anchors.bottom: undefined }
                PropertyChanges { stack.anchors.topMargin: 8; stack.anchors.bottomMargin: 0 }
            },
            State {
                name: "bottom"
                when: osd._bottom
                AnchorChanges { target: stack; anchors.top: undefined; anchors.bottom: parent.bottom }
                PropertyChanges { stack.anchors.topMargin: 0; stack.anchors.bottomMargin: 8 }
            }
        ]

        Repeater {
            model: osd._active ? OsdBarState.entries : null
            onItemAdded: (index, item) => osd._blurShapes = osd._blurShapes.concat([item.blurShape])
            onItemRemoved: (index, item) => osd._blurShapes = osd._blurShapes.filter(s => s !== item.blurShape)

            delegate: Item {
                id: card

                required property string kind
                required property string icon
                required property string label
                required property bool muted
                required property bool hasBar
                required property real clamped
                required property bool closing
                required property int serial
                required property var fillColor

                readonly property int glyphW: Math.max(20, Metrics.iconCellFor(Settings.fontSize + 4))
                readonly property int _preferredTrackW: Metrics.snap4(136 * Metrics.typeGain)
                readonly property int _labelW: Metrics.snap4Up(_readout.wanted)
                readonly property int pillH: ShellSettings.osdMatchBar ? Math.max(28, Metrics.barHeight) : Metrics.rowHeightFor(40)
                readonly property int _preferredChromeW: glyphW + (hasBar ? _preferredTrackW + 20 : 10) + 40
                readonly property int pillW: Math.min(osd._pillLimit, 2 * Metrics.snap4(
                    Math.max(Math.round(268 * Metrics.typeGain), Math.min(520, _preferredChromeW + _labelW)) / 2))
                readonly property int _sideSpace: Math.min(40, Math.floor(pillW / 5))
                readonly property int _levelRoom: Math.max(0, pillW - _sideSpace - glyphW - 20)
                // give the readout most of the remaining room when its full device label cannot fit
                readonly property int _labelShare: Math.max(Math.ceil(_readout.levelWidth) + 2, Math.floor(_levelRoom * 0.6))
                readonly property int trackW: hasBar ? Math.min(_preferredTrackW,
                    Math.max(0, Metrics.snap4Down(_levelRoom - Math.min(_labelW, _labelShare)))) : 0
                readonly property int chromeW: glyphW + (trackW > 0 ? trackW + 20 : 10) + _sideSpace
                readonly property int _labelFit: Math.min(_labelW, Math.max(0, pillW - chromeW))
                readonly property real pillRadius: ShellSettings.osdMatchBar
                    ? Math.min(ShellSettings.barRadius, pillH / 2)
                    : Math.min(Theme.surfaceRadius, pillH / 2)
                // out of the edge it stands by
                readonly property real _hiddenSlide: osd._bottom || (osd._side && Metrics.barOnRight) ? 7 : -7
                readonly property Item blurItem: Theme.frosted
                    && _osdPillFill.color.a < 1 && card._op > 0 ? _blurBox : null
                readonly property Region blurShape: Region {
                    item: card.blurItem
                    radius: Math.round(card.pillRadius)
                }
                // a region follows only its own item, and the pill moves by transform in a moving column
                Item {
                    id: _blurBox
                    parent: stack.parent
                    x: stack.x + card.x + pillWrap.x + (osd._side ? card._slide : 0)
                    y: stack.y + card.y + pillWrap.y + (osd._side ? 0 : card._slide)
                    width: pillWrap.width
                    height: pillWrap.height
                }

                property bool _built: false
                readonly property bool _ready: _built && osd.presented
                property real _op: 0
                property real _slide: _hiddenSlide
                property real _bump: 1.0

                onClosingChanged: {
                    if (!closing) return
                    _bumpAnim.retire()
                }

                width: pillW
                // a Column only stacks: unset, a narrower pill hangs off the wider one's left edge
                x: OsdBarState.pillX(osd._side ? (Metrics.barOnRight ? 2 * stack.width - width : width) : stack.width, width)
                height: 0
                visible: osd._active && (_ready || _op > 0.001 || height > 0.5)
                z: serial
                Accessible.role: Accessible.StaticText
                Accessible.name: card.label

                Component.onCompleted: _built = true

                OsdReadout {
                    id: _readout
                    label: card.label
                    level: card.hasBar
                    font.family:    Settings.font
                    font.pixelSize: Settings.fontSize + 2
                    font.weight:    Font.DemiBold
                    room: card._labelFit
                }

                Connections {
                    target: OsdBarState
                    function onEntryBumped(kind) {
                        if (kind === card.kind && !_bumpAnim.running) _bumpAnim.restart()
                    }
                }

                Connections {
                    target: Idle
                    function onIsIdleChanged() { if (Idle.isIdle) _bumpAnim.retire() }
                }

                states: [
                    State {
                        name: "hidden"
                        when: !card._ready || card.closing
                        PropertyChanges { card.height: 0; card._op: 0; card._slide: card._hiddenSlide }
                    },
                    State {
                        name: "visible"
                        when: card._ready && !card.closing
                        PropertyChanges { card.height: card.pillH; card._op: 1.0; card._slide: 0 }
                    }
                ]

                transitions: [
                    Transition {
                        to: "visible"
                        enabled: !Idle.isIdle
                        ParallelAnimation {
                            NumberAnimation { target: card; property: "height"; duration: Motion.ms(150); easing.type: Easing.OutCubic }
                            NumberAnimation { target: card; property: "_op";    duration: Motion.ms(105); easing.type: Easing.OutCubic }
                            NumberAnimation { target: card; property: "_slide"; duration: Motion.ms(165); easing.type: Easing.OutQuart }
                        }
                    },
                    Transition {
                        to: "hidden"
                        enabled: !Idle.isIdle
                        ParallelAnimation {
                            NumberAnimation { target: card; property: "_slide"; duration: Motion.ms(105); easing.type: Easing.InCubic }
                            // soft at both ends: on the accelerating curve the pill went from 42% to nothing in its last
                            // frame, a blink rather than a fade, and a decelerating one dropped half of it in the first
                            NumberAnimation { target: card; property: "_op";    duration: Motion.ms(115); easing.type: Easing.InOutQuad }
                            NumberAnimation { target: card; property: "height"; duration: Motion.ms(165); easing.type: Easing.InCubic }
                        }
                    }
                ]

                BumpAnimation {
                    id: _bumpAnim
                    target: card
                    targetProperty: "_bump"
                }

                MotionBehavior on width {
                    NumberAnimation { duration: Motion.ms(80); easing.type: Easing.OutCubic }
                }

                Item {
                    id: pillWrap
                    // the card's glide: bound to pillW, a new device label snapped the pill 36 px wider while the
                    // card's animation moved nothing drawn. The readout sits 40 px inside each edge, so it never overhangs
                    width: card.width
                    height: card.pillH
                    anchors.horizontalCenter: parent.horizontalCenter
                    opacity: card._op
                    transform: Translate { x: osd._side ? card._slide : 0; y: osd._side ? 0 : card._slide }

                    Loader {
                        active: ShellSettings.barShadow
                        anchors.fill: parent
                        sourceComponent: FloatingShadow {
                            hollow: _osdPillFill.color.a < 0.999
                            radius: card.pillRadius
                            atBottom: osd._bottom
                        }
                    }

                    Rectangle {
                        id: _osdPillFill
                        anchors.fill: parent
                        radius: card.pillRadius
                        antialiasing: true
                        // every OSD follows the same opacity and blur policy as the popups
                        color: Theme.popup

                        readonly property color _outlineColor: !card.hasBar
                            ? Theme.withAlpha(card.fillColor, 0.55)
                            : Theme.outline

                        OutlineBorder {
                            radius: _osdPillFill.radius
                            // two device pixels at 1.25: one reads as a broken hairline over whatever is behind a floating card
                            outlineWidth: 1.5
                            outlineColor: _osdPillFill._outlineColor
                            ColorFade on outlineColor { duration: Motion.medium }
                        }

                        Row {
                            id: _content
                            anchors.centerIn: parent
                            spacing: 10
                            // the bump rides the content: a scaled frame takes its outline off the pixel grid and past its blur region
                            transform: Scale {
                                origin.x: _content.width / 2
                                origin.y: _content.height / 2
                                xScale: card._bump
                                yScale: card._bump
                            }

                            ShellText {
                                anchors.verticalCenter: parent.verticalCenter
                                width:               card.glyphW
                                horizontalAlignment: Text.AlignHCenter
                                text:           card.icon
                                color:          card.hasBar ? Theme.text : card.fillColor
                                font.pixelSize: Settings.fontSize + 4
                                ColorFade on color { duration: Motion.medium }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: card.trackW > 0
                                width:  card.trackW
                                height: 6
                                radius: Theme.capsuleRadius(height)
                                color:  Theme.menuTrack

                                Rectangle {
                                    id: _fill
                                    readonly property real _target: {
                                        // a charger's charge flows in once the pill is there
                                        const v = card.kind === "charge" && !card._ready ? 0 : card.clamped
                                        return v <= 0 ? 0 : Math.min(parent.width,
                                            Math.max(parent.radius * 2, parent.width * v))
                                    }
                                    // a glide follows held keys smoothly; a restarted ease kicked on every step
                                    width: Math.min(parent.width, _fillGlide.value)
                                    readonly property SmoothGlide _fillGlide: SmoothGlide {
                                        target: _fill._target; gate: !card.closing
                                        duration: card.kind === "charge" ? Motion.palette : Motion.normal
                                    }
                                    height: parent.height
                                    radius: parent.radius
                                    color: card.muted
                                        ? Theme.withAlpha(Theme.subtext, 0.58)
                                        : Theme.withAlpha(card.fillColor, 0.88)
                                    // muting greys the level with its glyph and label, which fade
                                    ColorFade on color { duration: Motion.medium }
                                }
                            }

                            ShellText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: card._labelFit
                                horizontalAlignment: Text.AlignRight
                                // an output switch reads "name · 45%": a long device name cut the level off its end
                                elide:          Text.ElideMiddle
                                text:           _readout.fitted
                                // the glyph and rim carry the alert; a coloured readout only costs contrast
                                color:          card.muted
                                    ? Theme.withAlpha(Theme.subtext, 0.82)
                                    : Theme.text
                                font.pixelSize: Settings.fontSize + 2
                                font.weight:    Font.DemiBold

                                ColorFade on color { duration: Motion.medium }
                            }
                        }
                    }
                }
            }
        }
    }
}
