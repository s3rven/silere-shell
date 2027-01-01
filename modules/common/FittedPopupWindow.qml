pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../services"

PanelWindow {
    id: win

    required property ShellScreen targetScreen
    property bool open: false
    property bool acceptsKeyboard: true
    property string layerNamespace: "silere-popup"
    property FloatingPopupCard popupCard: null
    default property alias stageData: _stage.data
    // screen coordinates, for anything placed beside the card such as submenus
    readonly property Item stage: _stage
    // room the strip keeps past the card on each side, for what opens beside it
    property real reachLeft: 0
    property real reachRight: 0
    readonly property PanelWindow cardWindow: cardWin

    signal dismissed()
    signal escapePressed()

    readonly property string _output: Compositor.monitorName(win.screen)

    Connections {
        target: Compositor
        function onWorkspaceActivated(output) {
            if (output === win._output && win.open) win.dismissed()
        }
    }

    // a compositor that grabs outside clicks for the card window needs no full-screen catcher
    readonly property bool _grabsClicks: Compositor.popupGrab !== null
    property QtObject _grab: null
    Component.onCompleted: {
        if (Compositor.popupGrab) win._grab = Compositor.popupGrab.createObject(win, { popup: win })
        win._opened()
    }
    // a compositor setting changed at runtime sends no event (Hyprland's hl.config): read it as a popup opens, or a
    // frosted card shows the desktop through with nothing blurring it
    onOpenChanged: win._opened()
    function _opened(): void {
        if (!win.open) return
        OverlayCoordinator.cardOwner = win
        if (ShellSettings.surfaceBlur) Compositor.checkBlur()
    }

    // the card on the screen, with any submenu open beside it
    readonly property rect cardBox: {
        const c = win.popupCard
        if (!c) return Qt.rect(0, 0, 0, 0)
        let left = c.x, top = c.y, right = c.x + c.width, bottom = c.y + c.height
        const kids = _stage.children
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i]
            if (!k || k.popupSurface !== true) continue
            left = Math.min(left, k.x)
            top = Math.min(top, k.y)
            right = Math.max(right, k.x + k.width)
            bottom = Math.max(bottom, k.y + k.height)
        }
        return Qt.rect(left, top, right - left, bottom - top)
    }

    // open, or the card still fading out
    readonly property bool shown: win.open || cardWin.visible
    // the card's window has drawn its first frame, which puts it over every layer up by then
    property bool presented: false
    Connections {
        target: win.presented ? null : _stage.Window.window
        function onFrameSwapped() { win.presented = cardWin.visible }
    }

    // full screen only to catch the closing click; with a compositor grab it stays unmapped, since every mapped window redraws and re-runs every running animation while any animation runs, which is also why the card animates in its own narrow window
    screen:        targetScreen
    color:         "transparent"
    exclusiveZone: -1
    WlrLayershell.namespace: win.layerNamespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    visible: !win._grabsClicks && win.shown
    // layer surfaces stack in map order: mapped after the card, this window would cover it and take its clicks
    property bool _cardMayMap: false
    onVisibleChanged: {
        if (visible) Qt.callLater(() => win._cardMayMap = win.visible)
        else win._cardMayMap = false
    }

    anchors { top: true; left: true; right: !win._grabsClicks; bottom: !win._grabsClicks }
    implicitWidth: 1
    implicitHeight: 1

    OutsideTapGuard {
        id: _tapGuard
        open: win.open
    }
    // for a compositor grab: its cleared signal comes from the same click the guard swallows here
    readonly property bool ignoringTaps: _tapGuard.ignoring

    Item { id: _fillArea; anchors.fill: parent }
    // the bar stays clickable through it, as through Hyprland's grab, so a click on another pill opens that one's popup,
    // and so do the notifications showing beside the card
    readonly property var _bar: OverlayCoordinator.bars.find(b => b.targetScreen === win.screen) ?? null
    readonly property var _notices: NotificationKeys.surface?.targetScreen === win.screen ? NotificationKeys.surface : null
    mask: Region {
        item: win.open && !win._grabsClicks ? _fillArea : null
        Region {
            intersection: Intersection.Subtract
            x: win._bar ? win._bar.inputRect.x : 0
            y: win._bar ? win._bar.inputRect.y : 0
            width: win._bar ? win._bar.inputRect.width : 0
            height: win._bar ? win._bar.inputRect.height : 0
        }
        Region {
            intersection: Intersection.Subtract
            x: win._notices ? win._notices.inputRect.x : 0
            y: win._notices ? win._notices.inputRect.y : 0
            width: win._notices ? win._notices.inputRect.width : 0
            height: win._notices ? win._notices.inputRect.height : 0
        }
    }
    // an empty region, not none: the popup's layer rule would otherwise blur the whole screen behind this window
    BackgroundEffect.blurRegion: Region { item: null }

    // a stage item beside the card that a click may land on marks itself popupSurface, as a submenu does
    readonly property bool _surfaceOpen: {
        const kids = _stage.children
        for (let i = 0; i < kids.length; i++)
            if (kids[i] && kids[i].popupSurface === true) return true
        return false
    }

    // such an item brings its own blurShape region for what shows through it
    readonly property var _surfaceBlurShapes: {
        const shapes = []
        const kids = _stage.children
        for (let i = 0; i < kids.length; i++)
            if (kids[i] && kids[i].blurShape) shapes.push(kids[i].blurShape)
        return shapes
    }

    function _overSurface(p: point): bool {
        const kids = _stage.children
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i]
            if (!k || k.popupSurface !== true) continue
            const local = k.mapFromItem(_stage, p.x, p.y)
            if (local.x >= 0 && local.x <= k.width && local.y >= 0 && local.y <= k.height) return true
        }
        return false
    }

    function _outsideCard(p: point): bool {
        const c = win.popupCard
        if (c && p.x >= c.x && p.x <= c.x + c.width && p.y >= c.y && p.y <= c.y + c.height) return false
        return !win._overSurface(p)
    }

    function _closeIfOutside(p: point): void {
        if (!_tapGuard.ignoring && _outsideCard(p)) win.dismissed()
    }

    ContextMenuGuard {}

    TapHandler {
        id: _dismiss
        enabled: win.open
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onTapped: win._closeIfOutside(_dismiss.point.position)
    }

    PanelWindow {
        id: cardWin

        // room for the shadow; snapped so a moving anchor rarely reconfigures the surface
        readonly property int _slack: 48
        readonly property real _screenW: win.screen ? win.screen.width : 0
        readonly property point _span: win.popupCard ? win.popupCard.placementSpan : Qt.point(0, 0)
        readonly property real _targetW: win.popupCard ? win.popupCard.targetWidth : 0
        // the widget a card grows out of, which a wide one can stretch past the card's slack
        readonly property point _src: win.popupCard ? win.popupCard.sourceSpanX : Qt.point(Infinity, -Infinity)
        readonly property int _left: Math.max(0, 64 * Math.floor(Math.min(cardWin._span.x - _slack - win.reachLeft,
            cardWin._src.x - 8) / 64))
        readonly property int _right: Math.min(Math.ceil(_screenW), 64 * Math.ceil(Math.max(
            cardWin._span.y + cardWin._targetW + _slack + win.reachRight, cardWin._src.y + 8) / 64))

        screen:        win.screen
        color:         "transparent"
        exclusiveZone: -1
        WlrLayershell.namespace: win.layerNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: win.open && win.acceptsKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        visible: (win.open || (win.popupCard !== null && win.popupCard.drawn))
            && (win._grabsClicks || win._cardMayMap)
        onVisibleChanged: if (!visible) win.presented = false

        ContextMenuGuard {}

        Shortcut { sequence: "Escape"; context: Qt.ApplicationShortcut; enabled: win.open; onActivated: win.escapePressed() }

        anchors { top: true; bottom: true; left: true }
        margins.left: cardWin._left
        implicitWidth: Math.max(1, cardWin._right - cardWin._left)

        // the card alone: anywhere else in the strip has to fall through, to the closing window or the compositor's grab. With a surface open beside it the whole strip, so a gap between the two still reaches the outside catch
        mask: Region {
            item: !win.open || !win.popupCard ? null : win._surfaceOpen ? _stage : _cardHit
            Region { item: _stage; intersection: Intersection.Intersect }
        }
        BackgroundEffect.blurRegion: Region {
            item: win.popupCard ? win.popupCard.blurItem : null
            radius: win.popupCard ? Math.round(win.popupCard.surface.radius) : 0
            regions: win._surfaceBlurShapes.concat([_stageClip])
        }
        // a region rebuilds only when one of its own items moves, and the stage carries every card x shift
        Region { id: _stageClip; item: _stage; intersection: Intersection.Intersect }

        // screen coordinates: the card places itself as it did in a full-screen window
        Item {
            id: _stage
            x: -cardWin._left
            width: cardWin._screenW
            height: parent.height

            // hyprland hands every click to the exclusive-focus surface, so one outside the card lands here, not on the window below; a MouseArea because pointer handlers drop points outside their window, oversized because a click on another monitor arrives offset by the layout
            MouseArea {
                id: _outsideCatch
                anchors.fill: parent
                anchors.margins: -16384
                enabled: win.open
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPressed: mouse => mouse.accepted = win._outsideCard(_outsideCatch.mapToItem(_stage, mouse.x, mouse.y))
                onClicked: mouse => win._closeIfOutside(_outsideCatch.mapToItem(_stage, mouse.x, mouse.y))
            }

            // the card's resting box for the input mask: a Region maps its item through transforms but re-reads it only on a geometry change, so the card itself froze its open scale and slide into the mask and a click on its far edge fell through and closed the popup
            Item {
                id: _cardHit
                x: win.popupCard ? win.popupCard.x : 0
                y: win.popupCard ? win.popupCard.y : 0
                width: win.popupCard ? win.popupCard.width : 0
                height: win.popupCard ? win.popupCard.height : 0
            }

            // the shell is pointer-first, so a mouse's own back button steps back the way Escape does
            TapHandler {
                enabled: win.open
                acceptedButtons: Qt.BackButton
                onTapped: win.escapePressed()
            }
        }
    }
}
