pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../common"

// another workspace's windows beside the bar, drawn to scale or listed by title. It never takes a click or a key
PanelWindow {
    id: win

    screen: WorkspacePreview.surfaceScreen
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "silere-preview"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    readonly property real _dpr: win.devicePixelRatio
    readonly property real _screenW: Math.max(1, win.screen ? win.screen.width : 1)
    readonly property real _screenH: Math.max(1, win.screen ? win.screen.height : 1)
    // a little under a fifth of the screen: small enough to glance at, large enough to tell one terminal from another
    readonly property real _scale: Math.min(Math.max(0.18, 280 / win._screenW), 300 / win._screenH)
    readonly property int stageW: Metrics.snap4(win._screenW * win._scale)
    readonly property int stageH: Metrics.snap4(win._screenH * win._scale)
    readonly property int inset: 8
    readonly property bool _drawn: WorkspacePreview.drawn
    readonly property int _mostRows: 8
    readonly property int _rowH: Metrics.rowHeightFor(28)
    property var _rows: []
    readonly property int _listH: Math.min(win._rows.length, win._mostRows) * win._rowH
    readonly property int cardW: (win._drawn ? win.stageW : Metrics.snap4(264 * Settings.fontSize / 12)) + 2 * win.inset
    readonly property int cardH: win.inset + _heading.height + (win._drawn ? win.stageH : win._listH)
        + (win._caption.length > 0 ? _label.height : win.inset)
    // no input reaches this window, so it stays as tall as its longest list instead of resizing from cell to cell
    readonly property int _roomH: win._drawn || Metrics.barVertical ? win.cardH
        : 2 * win.inset + (win._mostRows + 2) * win._rowH

    readonly property int _pad: 24
    readonly property int _along: Metrics.barVertical
        ? WorkspacePreview.startFor(win.cardH, win._screenH, 8)
        : WorkspacePreview.startFor(win.cardW, win._screenW, Math.max(8, Metrics.barSideGapOn(win.screen, win._screenW)))
    readonly property int _clear: Metrics.snap4Up(Metrics.barVertical
        ? Metrics.barSideClearanceOn(win.screen, Metrics.barOnRight, 8)
        : Metrics.popupClearanceOn(win.screen, 8))

    anchors {
        top: Metrics.barVertical || !Metrics.barAtBottom
        bottom: !Metrics.barVertical && Metrics.barAtBottom
        left: !Metrics.barVertical || !Metrics.barOnRight
        right: Metrics.barVertical && Metrics.barOnRight
    }
    margins.top: (Metrics.barVertical ? win._along : win._clear) - win._pad
    margins.bottom: win._clear - win._pad
    margins.left: (Metrics.barVertical ? win._clear : win._along) - win._pad
    margins.right: win._clear - win._pad
    implicitWidth: win.cardW + 2 * win._pad
    implicitHeight: win._roomH + 2 * win._pad

    // it fades in from the compositor's first frame, as the OSD does
    property bool presented: false
    Connections {
        target: win.presented ? null : _card.Window.window
        function onFrameSwapped() { win.presented = true }
    }
    readonly property bool _shown: win.presented && WorkspacePreview.open
    // where a capture would stop to ask first, each window is its outline and its app's icon
    readonly property bool _live: !Compositor.capturePrompts

    // each workspace shown is a page laid over the last, which goes once the new one covers it
    ListModel { id: _pages }
    property var _sets: ({})
    property int _serial: 0
    property string _caption: ""
    property string _name: ""
    function _take(): void {
        if (!WorkspacePreview.open) return
        if (!win._drawn) {
            win._name = WorkspacePreview.name
            win._rows = WorkspacePreview.windows
            const more = win._rows.length - win._mostRows
            win._caption = more > 0 ? "+" + more + " more" : ""
            return
        }
        win._serial++
        win._sets[win._serial] = WorkspacePreview.windows
        win._caption = [WorkspacePreview.name, WorkspacePreview.captionOf(WorkspacePreview.windows,
            id => IconResolver.appMeta(id)?.name ?? "")].filter(part => part.length > 0).join(" · ")
        _pages.append({ serial: win._serial })
    }
    function _covered(serial: int): void {
        while (_pages.count > 0 && _pages.get(0).serial < serial) {
            delete win._sets[_pages.get(0).serial]
            _pages.remove(0)
        }
    }
    Component.onCompleted: win._take()
    Connections {
        target: WorkspacePreview
        function onWsIdChanged() { win._take() }
    }

    BackgroundEffect.blurRegion: Region {
        item: Theme.frosted && _fill.color.a < 1 && _card.opacity > 0 ? _card : null
        radius: Math.round(_fill.radius)
    }

    Item {
        id: _card
        x: win._pad
        y: win._pad + (Metrics.barAtBottom && !Metrics.barVertical ? win._roomH - height : 0)
        width: win.cardW
        height: win.cardH
        MotionBehavior on height { gate: win._shown; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        opacity: win._shown ? 1 : 0
        MotionBehavior on opacity {
            id: _cardFade
            NumberAnimation { duration: _cardFade.targetValue > 0 ? Motion.popInFade : Motion.popOut; easing.type: Easing.OutCubic }
        }

        Loader {
            active: ShellSettings.barShadow
            anchors.fill: parent
            sourceComponent: FloatingShadow {
                hollow: _fill.color.a < 0.999
                radius: _fill.radius
                atBottom: Metrics.barAtBottom
            }
        }
        Rectangle {
            id: _fill
            anchors.fill: parent
            radius: Math.min(Theme.surfaceRadius, Theme.radiusPanel)
            antialiasing: true
            color: Theme.popup
            OutlineBorder { radius: _fill.radius; outlineColor: Theme.outline }
        }

        ShellText {
            id: _heading
            x: win.inset + 2
            y: win.inset
            width: _card.width - 2 * x
            height: win._name.length > 0 ? win._rowH : 0
            visible: win._name.length > 0
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: win._name
            color: Theme.text
            font.weight: Font.DemiBold
        }

        Item {
            x: win.inset + 2
            y: win.inset + _heading.height
            width: _card.width - 2 * x
            height: Math.max(0, Math.min(win._listH, _card.height - y))
            clip: true
            visible: !win._drawn
            Column {
                width: parent.width
                Repeater {
                    model: win._rows.slice(0, win._mostRows)
                    Item {
                        id: _row
                        required property var modelData
                        readonly property var _app: IconResolver.appMeta(modelData.appId)
                        width: parent.width
                        height: win._rowH
                        SenderIcon {
                            id: _icon
                            anchors.verticalCenter: parent.verticalCenter
                            primary: _row._app?.icon ?? ""
                            initial: _row._app?.fallback ?? "?"
                        }
                        ShellText {
                            anchors.left: _icon.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: _row.modelData.title || (_row._app?.name ?? "")
                            color: Theme.text
                        }
                    }
                }
            }
        }

        ClippingRectangle {
            id: _stage
            visible: win._drawn
            x: win.inset
            y: win.inset
            width: win.stageW
            height: win.stageH
            radius: Math.max(0, _fill.radius - win.inset)
            color: "transparent"

            Repeater {
                model: _pages
                Item {
                    id: _page
                    required property int serial
                    required property int index
                    anchors.fill: parent
                    // a window with nothing to hand over, or a slow one, holds the rest up no longer than this
                    property bool _waited: false
                    property int _ready: 0
                    readonly property bool _drawn: _page._waited || _page._ready >= _windows.count
                    property bool _first: false
                    Component.onCompleted: _page._first = _page.index === 0
                    opacity: _page._first || _page._drawn ? 1 : 0
                    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                    onOpacityChanged: if (_page.opacity === 1) win._covered(_page.serial)
                    Timer { interval: 150; running: !_page._drawn; onTriggered: _page._waited = true }

                    Rectangle { anchors.fill: parent; color: Theme.menuCardSolid }
                    Repeater {
                        id: _windows
                        model: win._sets[_page.serial]
                        Item {
                            id: _thumb
                            required property var modelData
                            x: Metrics.devicePx((modelData.x - (win.screen ? win.screen.x : 0)) * win._scale, win._dpr)
                            y: Metrics.devicePx((modelData.y - (win.screen ? win.screen.y : 0)) * win._scale, win._dpr)
                            width: Metrics.devicePx(modelData.width * win._scale, win._dpr)
                            height: Metrics.devicePx(modelData.height * win._scale, win._dpr)

                            Rectangle { anchors.fill: parent; color: Theme.background }
                            ScreencopyView {
                                id: _view
                                anchors.fill: parent
                                // halved, then mipmapped: sampled straight down to a sixth, text broke into loose pixels
                                layer.enabled: hasContent
                                layer.mipmap: true
                                layer.smooth: true
                                layer.textureSize: Qt.size(Math.ceil(sourceSize.width / 2), Math.ceil(sourceSize.height / 2))
                                onHasContentChanged: if (hasContent) _page._ready++
                                Component.onCompleted: {
                                    if (!win._live) {
                                        _page._ready++
                                        return
                                    }
                                    Compositor.expectCapture()
                                    _view.captureSource = _thumb.modelData.source
                                }
                            }
                            ShellIcon {
                                visible: !win._live
                                anchors.centerIn: parent
                                side: Math.round(Math.max(12, Math.min(32, Math.min(parent.width, parent.height) * 0.45)))
                                source: win._live ? "" : (IconResolver.appMeta(_thumb.modelData.appId)?.icon ?? "")
                                asynchronous: true
                            }
                            OutlineBorder { outlineColor: Theme.outline }
                        }
                    }
                }
            }
        }

        ShellText {
            id: _label
            x: win.inset + 2
            y: win.cardH - height
            width: _card.width - 2 * x
            height: win._rowH
            visible: win._caption.length > 0
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: win._caption
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontSize
        }
    }
}
