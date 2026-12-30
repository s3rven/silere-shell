pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../common"
import "../menu/controls"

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
    readonly property int _pillH: ShellSettings.osdMatchBar ? Math.max(28, Metrics.barHeight) : Metrics.rowHeightFor(40)

    // the middle of that widget down the screen, NaN with none
    readonly property real _along: {
        const newest = OsdBarState.entries.count > 0 ? OsdBarState.entries.get(OsdBarState.entries.count - 1).kind : ""
        const key = ({ volume: "volume", microphone: "microphone", brightness: "brightness", battery: "battery", charge: "battery", temp: "system" })[newest]
        const bar = Metrics.barVertical && key ? OverlayCoordinator.bars.find(b => b.targetScreen === osd.targetScreen) : null
        return bar?.alongOf && !OsdBarState.barConcealed ? bar.alongOf(key) : NaN
    }
    readonly property real _sideTop: Metrics.snap4(Math.max(8, Math.min((osd.targetScreen?.height ?? 0) - osd.implicitHeight,
        osd._along - osd._pillH / 2 - 8)))
    function _clear(place: string): bool {
        const screen = osd.targetScreen
        if (!screen) return true
        // the pill stands 8 in from its window's edge; with a little air around it, so it touches nothing either
        const w = Math.round(300 * Metrics.typeGain), h = osd._pillH + 8
        const x = place !== "side" ? (screen.width - w) / 2
            : Metrics.barOnRight ? screen.width - osd._sideMargin - osd._sidePad - w : osd._sideMargin + osd._sidePad
        const y = place === "side" ? osd._sideTop + 4 : place === "top" ? osd._edgeY + 4 : screen.height - osd._edgeY - 4 - h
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

                // a level is a bar of water with its words in it; anything else is a line of text
                readonly property var words: card.hasBar ? OsdBarState.levelWords(card.kind, card.label) : null
                readonly property int glyphW: card.hasBar ? Metrics.glyphSlotWidth : Math.max(20, Metrics.iconCellFor(Settings.fontSize + 4))
                readonly property int pillH: osd._pillH
                readonly property int _pad: 14
                // the number's room is the same for every level, or the pill changed size as it was muted
                readonly property int wantedW: Math.ceil(2 * card._pad + card.glyphW + 10 + _nameText.advanceWidth
                    + (card.hasBar ? 24 + Math.max(_fullText.advanceWidth, _mutedText.advanceWidth) : 2))
                readonly property int pillW: Math.min(osd._pillLimit, 2 * Metrics.snap4(
                    Math.max(Math.round(268 * Metrics.typeGain), Math.min(520, card.wantedW)) / 2))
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
                property real _lastLevel: -1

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

                component Measure: TextMetrics {
                    font.family: Settings.font
                    font.pixelSize: Settings.fontAmple
                    font.weight: Font.DemiBold
                }
                Measure { id: _nameText; text: card.words ? card.words.name : card.label }
                Measure { id: _fullText; text: "100%" }
                Measure { id: _mutedText; text: "Muted" }

                Connections {
                    target: OsdBarState
                    function onEntryBumped(kind) {
                        if (kind !== card.kind) return
                        // the water answers for a level; pressed on past an end, the bar gives
                        const end = card.clamped >= 1 ? 1 : card.clamped <= 0 && !card.muted ? -1 : 0
                        if (!card.hasBar) { if (!_bumpAnim.running) _bumpAnim.restart() }
                        else if (end !== 0 && card._lastLevel === card.clamped) _level.item?.feelEnd(end)
                        card._lastLevel = card.clamped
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

                        Loader {
                            id: _level
                            active: card.hasBar
                            anchors.fill: parent
                            sourceComponent: LevelBar {
                                // a charger's charge flows in once the pill is there
                                value: card.kind === "charge" && !card._ready ? 0 : card.clamped
                                interactive: false
                                animate: !card.closing
                                lead: card._pad
                                corner: card.pillRadius
                                ground: "transparent"
                                tint: card.fillColor
                                muted: card.muted
                                glyph: card.icon
                                label: card.words?.name ?? ""
                                valueText: card.words?.level ?? ""
                                Accessible.ignored: true
                            }
                        }

                        OutlineBorder {
                            radius: _osdPillFill.radius
                            // two device pixels at 1.25: one reads as a broken hairline over whatever is behind a floating card
                            outlineWidth: 1.5
                            outlineColor: _osdPillFill._outlineColor
                            ColorFade on outlineColor { duration: Motion.medium }
                        }

                        Row {
                            id: _content
                            visible: !card.hasBar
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
                                color:          card.fillColor
                                font.pixelSize: Settings.fontSize + 4
                                ColorFade on color { duration: Motion.medium }
                            }

                            ShellText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(Math.ceil(implicitWidth), card.pillW - card.glyphW - 10 - 2 * card._pad)
                                elide:          Text.ElideMiddle
                                text:           card.label
                                // the glyph and rim carry the alert; a coloured readout only costs contrast
                                color:          Theme.text
                                font.pixelSize: Settings.fontAmple
                                font.weight:    Font.DemiBold
                            }
                        }
                    }
                }
            }
        }
    }
}
