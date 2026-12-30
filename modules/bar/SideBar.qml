pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../common"
import "widgets"

// the bar down the left or right edge (beta): the top bar's widgets a glyph wide, its zones top to bottom. Its height
// setting is the bar's thickness here, and a floating one runs its width setting of the screen's height
PanelWindow {
    id: bar

    required property ShellScreen targetScreen

    WlrLayershell.namespace: "silere-bar"
    screen: bar.targetScreen
    color: "transparent"

    readonly property bool onRight: Metrics.barOnRight
    readonly property bool concealed: OverviewState.active || Monitors.barsHidden || _autoHide.hidden
    readonly property bool floating: ShellSettings.barFloating
    readonly property int inset: Metrics.barEdgeInset
    readonly property int thickness: Metrics.barHeight
    readonly property real _screenH: bar.targetScreen ? bar.targetScreen.height : bar.height
    readonly property real _minimumLength: _zones.minimumLength
    // a floating bar is never shorter than its widgets; a docked one takes the whole edge
    readonly property int surfaceLength: bar.floating
        ? Metrics.snap4Up(Math.min(bar.height - 2 * bar.inset,
            Math.max(bar._screenH * ShellSettings.barWidth, bar._minimumLength)))
        : bar.height
    readonly property real radius: bar.floating ? Math.min(ShellSettings.barRadius, bar.thickness / 2) : 0
    // against the screen edge (no edge gap) its corners there are square and its outline runs on past the edge, as a top
    // bar's does against the top
    readonly property bool edgeFlush: bar.inset < 0.5
    readonly property int _bleed: bar.edgeFlush && bar.floating ? Math.ceil(bar.radius) + 2 : 0
    readonly property real lineAlpha: Math.min(0.9, (ShellSettings.neutralTheme ? 0.22 : 0.28) * ShellSettings.barLineStrength)
    // room past the surface for its shadow, and for the details shown beside a hovered widget
    readonly property int effectPad: 36
    readonly property int detailRoom: Metrics.sideDetailRoom

    Component.onCompleted: OverlayCoordinator.addBar(bar)
    Component.onDestruction: OverlayCoordinator.removeBar(bar)

    anchors { top: true; bottom: true; left: !bar.onRight; right: bar.onRight }
    exclusiveZone: ShellSettings.barAutoHide || bar.concealed && (!Compositor.overviewIsLive || Monitors.barsHidden) ? 0 : bar.thickness + bar.inset
    implicitWidth: 4 * Math.ceil((bar.thickness + bar.inset + Math.max(bar.effectPad, bar.detailRoom)) / 4)

    // where the bar takes clicks, in screen coordinates: the surface and the gap between it and the screen's edge
    readonly property real _windowX: bar.onRight ? (bar.targetScreen ? bar.targetScreen.width : 0) - bar.width : 0
    readonly property rect inputRect: bar.concealed ? Qt.rect(0, 0, 0, 0)
        : bar.onRight ? Qt.rect(bar._windowX + surface.x, surface.y, bar.width - surface.x, surface.height)
        : Qt.rect(0, surface.y, surface.x + surface.width, surface.height)

    mask: Region {
        item: bar.concealed ? null : surface
        // a floating bar's gap to the screen edge takes input too, as a top bar's does
        Region {
            x: bar.onRight ? surface.x + surface.width : 0
            y: surface.y
            width: bar.concealed ? 0 : bar.onRight ? bar.width - surface.x - surface.width : surface.x
            height: surface.height
        }
        // hidden until the pointer comes for it: the edge alone listens
        Region {
            x: bar.onRight ? bar.width - _autoHide.strip : 0
            y: surface.y
            width: _autoHide.hidden && !Monitors.barsHidden ? _autoHide.strip : 0
            height: surface.height
        }
    }
    ContextMenuGuard {}
    BackgroundEffect.blurRegion: Region {
        item: ShellSettings.surfaceBlur && Theme.panelOpacity < 1 && !bar.concealed ? surface : null
        topLeftRadius: bar.edgeFlush && !bar.onRight ? 0 : Math.round(bar.radius)
        bottomLeftRadius: bar.edgeFlush && !bar.onRight ? 0 : Math.round(bar.radius)
        topRightRadius: bar.edgeFlush && bar.onRight ? 0 : Math.round(bar.radius)
        bottomRightRadius: bar.edgeFlush && bar.onRight ? 0 : Math.round(bar.radius)
    }

    Item {
        id: surface
        x: bar.onRight ? bar.width - bar.inset - width + _slide : bar.inset - _slide
        y: Metrics.snap4((bar.height - height) / 2)
        width: bar.thickness
        height: bar.surfaceLength
        opacity: bar.concealed ? 0 : 1
        visible: opacity > 0.001
        MotionBehavior on opacity { NumberAnimation { duration: Motion.ms(170); easing.type: Easing.OutCubic } }
        // out from its edge, as a top bar comes down from its own. By x, not a transform: the input region follows
        // the item's place, and kept the one it had in the first frame of a transform
        property real _slide: bar.concealed ? 14 : 0
        MotionBehavior on _slide { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutQuart } }

        // what draws the surface reaches past an edge it touches, so its rounded corners never notch the screen edge
        Item {
            id: _backdrop
            anchors.fill: parent
            anchors.leftMargin: bar.onRight ? 0 : -bar._bleed
            anchors.rightMargin: bar.onRight ? -bar._bleed : 0
        }

        Loader {
            anchors.fill: _backdrop
            active: ShellSettings.barShadow && bar.floating
            sourceComponent: FloatingShadow {
                hollow: Theme.panel.a < 0.999
                radius: bar.radius
                atBottom: false
                blur: 28
                offset: 8
                depth: 1.35
            }
        }

        Rectangle {
            anchors.fill: _backdrop
            radius: bar.radius
            antialiasing: bar.radius > 0
            color: _autoHide.surfaceColor
        }

        Loader {
            anchors.fill: _backdrop
            active: ShellSettings.barBorderVisible && bar.floating
            sourceComponent: OutlineBorder {
                radius: bar.radius
                outlineColor: Theme.withAlpha(Theme.barLine, Math.min(0.62, 0.20 * ShellSettings.barLineStrength))
            }
        }

        // docked, the line runs down the edge that faces the windows
        Hairline {
            vertical: true
            visible: ShellSettings.barBorderVisible && !bar.floating
            x: bar.onRight ? 0 : parent.width - width
            height: parent.height
            color: Theme.withAlpha(Theme.barLine, bar.lineAlpha)
        }

        BarEdgeEffects {
            anchors.fill: _backdrop
            screen: bar.targetScreen
            active: !bar.concealed
            floatingProgress: bar.floating ? 1 : 0
            wrapRadius: bar.radius
            innerRadius: bar.radius
        }

        // Media and Center have no title or centre slot here: the wave runs down the free middle, behind any widgets
        // there as a top bar's does behind its centre. It rises from the edge that faces the windows, as a top bar's
        // does, and its progress reads top to bottom on either side
        Item {
            id: _vizSlot
            readonly property real freeTop: _top.y + _top.height + _zones.pad
            readonly property real freeBottom: _end.y - _zones.pad
            readonly property bool behindWidgets: _middle.height > 0
            // snapped to an 8px grid: the canvas reallocates its texture at every size it takes
            readonly property int length: 8 * Math.round(Math.max(0, Math.min(560, (freeBottom - freeTop) * 0.68)) / 8)
            readonly property real lift: ShellSettings.barBorderVisible ? 1 / Math.max(1, bar.devicePixelRatio) : 0
            width: parent.width
            height: _vizSlot.length
            y: Metrics.centeredSpanStart(_vizSlot.behindWidgets ? _middle.y + _middle.height / 2
                : (_vizSlot.freeTop + _vizSlot.freeBottom) / 2, height, _vizSlot.freeTop, _vizSlot.freeBottom)
            transform: Scale { origin.x: _vizSlot.width / 2; xScale: bar.onRight ? 1 : -1 }

            Item {
                anchors.centerIn: parent
                width: parent.height
                height: parent.width
                rotation: 90

                VisualizerLoader {
                    screen: bar.targetScreen
                    placement: ShellSettings.mediaVisualizerPosition === "center" ? "center" : "media"
                    requested: !bar.concealed && _vizSlot.length >= 48
                    peakOpacity: _vizSlot.behindWidgets ? 0.30 : 1
                    lowPower: ShellSettings.barCompact || _vizSlot.length < 260 || _vizSlot.behindWidgets
                    width: parent.width
                    height: parent.height - _vizSlot.lift
                }
            }
        }

        Item {
            id: _zones
            anchors.fill: parent
            // grow both ways so the targets reach the screen edge and the icons stay centred
            anchors.leftMargin: -Metrics.barWidgetReach
            anchors.rightMargin: -Metrics.barWidgetReach
            // as far from the bar's ends as a top bar's widgets sit from its sides, less the pill's own padding
            readonly property int pad: Math.max(6, Settings.hPad - Metrics.pillPadFor(ShellSettings.barCompact) - 4)
            readonly property real minimumLength: _top.height + _middle.height + _end.height + 4 * pad

            EmptyBarTap {
                anchors.fill: parent
                zones: [_top, _middle, _end]
                screen: bar.targetScreen
            }
            SideZone {
                id: _top
                width: parent.width
                y: _zones.pad
                orderKeys: ShellSettings.barWidgetOrderLeftKeys
                widgetComponents: bar._widgetComponents
            }
            SideZone {
                id: _middle
                width: parent.width
                y: Metrics.centeredSpanStart(parent.height / 2, height,
                    _top.y + _top.height + _zones.pad, _end.y - _zones.pad)
                orderKeys: ShellSettings.barWidgetOrderCenterKeys
                widgetComponents: bar._widgetComponents
            }
            SideZone {
                id: _end
                width: parent.width
                y: parent.height - height - _zones.pad
                orderKeys: ShellSettings.barWidgetOrderRightKeys
                widgetComponents: bar._widgetComponents
            }
        }
    }

    readonly property bool _active: !bar.concealed

    // a reading a top bar shows inside the pill shows here, beside the hovered widget
    readonly property Item _hoverSlot: _top.hoveredSlot ?? _middle.hoveredSlot ?? _end.hoveredSlot
    readonly property Item _hoverItem: _top.hoveredItem ?? _middle.hoveredItem ?? _end.hoveredItem
    readonly property Item _detailItem: bar._hoverItem?.sideDetailItem ?? null
    on_DetailItemChanged: if (bar._detailItem) bar._placeDetail()
    readonly property string _detail: {
        const it = bar._hoverItem
        if (!it) return ""
        const d = it.sideDetail ?? it.text
        // a reading already standing under the glyph needs no label repeating it
        if (typeof d !== "string" || (it.sideValueShown === true && d === it.sideValueText)) return ""
        return d.trim()
    }
    property bool _dwelled: false
    on_HoverSlotChanged: {
        if (bar._hoverSlot) {
            bar._placeDetail()
            _detailDwell.restart()
        } else {
            _detailDwell.stop()
            bar._dwelled = false
        }
    }
    // taken when the pointer arrives and again as the label shows: a widget above can still be folding away
    function _placeDetail(): void {
        const it = bar._detailItem ?? bar._hoverSlot
        // the centre survives the tray's quarter turn
        if (it) _flyout.slotY = it.mapToItem(surface, it.width / 2, it.height / 2).y + surface.y - _flyout.height / 2
    }
    // as long as a pill takes to reveal its reading on a top bar
    Timer {
        id: _detailDwell
        interval: 80
        onTriggered: {
            bar._placeDetail()
            bar._dwelled = true
        }
    }
    readonly property bool _detailShown: bar._dwelled && bar._detail.length > 0 && !bar.concealed
        && !OverlayCoordinator.anyOpen

    Item {
        id: _flyout
        property real slotY: 0
        readonly property int gap: 8
        readonly property int textPadding: 20
        width: Math.min(Math.ceil(_label.implicitWidth) + textPadding, bar.detailRoom - gap)
        height: Metrics.barRowHeight
        x: bar.onRight ? surface.x - gap - width : surface.x + surface.width + gap
        y: Math.round(_flyout.slotY)
        opacity: bar._detailShown ? 1 : 0
        visible: opacity > 0.001
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        MotionBehavior on y {
            gate: _flyout.opacity > 0.5
            NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            radius: Metrics.hoverRadiusFor(height)
            antialiasing: true
            color: Theme.popup
        }
        OutlineBorder {
            radius: Metrics.hoverRadiusFor(_flyout.height)
            outlineColor: Theme.outline
        }
        ShellText {
            id: _label
            anchors.centerIn: parent
            width: _flyout.width - _flyout.textPadding
            elide: Text.ElideRight
            text: bar._detail
            color: Theme.text
            font.pixelSize: Settings.fontLabel
        }
    }

    // a row of its own turned to run down the bar; what it draws upright turns back inside it
    component Turned: Item {
        id: _turned
        default property alias inner: _turn.data
        readonly property Item turnedItem: _turn.children.length > 0 ? _turn.children[0] : null
        readonly property bool layoutVisible: turnedItem ? (turnedItem.layoutVisible ?? turnedItem.show ?? true) : false
        readonly property string sideDetail: turnedItem?.sideDetail ?? ""
        readonly property Item sideDetailItem: turnedItem?.sideDetailItem ?? null
        // the zone's hold, handed on to the row inside: it unfolds a folded tray
        property bool holdOpen: false
        Binding {
            target: _turned.turnedItem && _turned.turnedItem.holdOpen !== undefined ? _turned.turnedItem : null
            property: "holdOpen"
            value: _turned.holdOpen
        }
        height: turnedItem ? Math.ceil(turnedItem.implicitWidth) : 0
        Item {
            id: _turn
            anchors.centerIn: parent
            width: _turned.height
            height: _turned.width
            rotation: 90
        }
    }

    Component { id: _cWorkspaces; Turned { Workspaces { anchors.fill: parent; screen: bar.targetScreen; barActive: bar._active } } }
    Component { id: _cTray;       Turned { TrayWidget { anchors.fill: parent; screen: bar.targetScreen; barActive: bar._active } } }
    Component { id: _cIndicators; IndicatorsWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cClock;      Clock { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cShellUpdate; ShellUpdateWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cUpdates;     UpdatesWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cNetwork;     NetworkWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cBluetooth;   BluetoothWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cSystem;      SystemWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cKeyboard;    KeyboardWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cVolume;      Volume { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cMic;         MicWidget { barActive: bar._active } }
    Component { id: _cBrightness;  BrightnessWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cBattery;     BatteryWidget { screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cMedia;       MediaMark { screen: bar.targetScreen; barActive: bar._active } }

    readonly property var _widgetComponents: ({
        workspaces: _cWorkspaces, tray: _cTray, indicators: _cIndicators, clock: _cClock,
        shellUpdate: _cShellUpdate, updates: _cUpdates, network: _cNetwork, bluetooth: _cBluetooth,
        system: _cSystem, keyboard: _cKeyboard, volume: _cVolume, microphone: _cMic,
        brightness: _cBrightness, battery: _cBattery, media: _cMedia
    })

    BarAutoHide { id: _autoHide; hovered: _windowHover.hovered }
    HoverHandler { id: _windowHover; enabled: ShellSettings.barAutoHide }

    // above every widget, and passive: it sees each press on the bar without taking it from the widget under it
    Item {
        anchors.fill: parent
        z: 1
        PointHandler {
            acceptedButtons: Qt.AllButtons
            onActiveChanged: active ? OverlayCoordinator.barPressed() : OverlayCoordinator.barReleased()
        }
    }
}
