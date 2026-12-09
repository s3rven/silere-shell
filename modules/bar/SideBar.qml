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
    readonly property bool concealed: OverviewState.active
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
    readonly property real lineAlpha: Math.min(0.9, (ShellSettings.neutralTheme ? 0.22 : 0.28) * ShellSettings.barLineStrength)
    // room past the surface for its shadow, as the top bar keeps below itself
    readonly property int effectPad: 36

    Component.onCompleted: OverlayCoordinator.addBar(bar)
    Component.onDestruction: OverlayCoordinator.removeBar(bar)

    anchors { top: true; bottom: true; left: !bar.onRight; right: bar.onRight }
    exclusiveZone: bar.concealed && !Compositor.overviewIsLive ? 0 : bar.thickness + bar.inset
    implicitWidth: 4 * Math.ceil((bar.thickness + bar.inset + bar.effectPad) / 4)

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
    }
    ContextMenuGuard {}
    BackgroundEffect.blurRegion: Region {
        item: ShellSettings.surfaceBlur && Theme.panelOpacity < 1 && !bar.concealed ? surface : null
        radius: Math.round(bar.radius)
    }

    Item {
        id: surface
        x: bar.onRight ? bar.width - bar.inset - width : bar.inset
        y: Metrics.snap4((bar.height - height) / 2)
        width: bar.thickness
        height: bar.surfaceLength
        opacity: bar.concealed ? 0 : 1
        visible: opacity > 0.001
        MotionBehavior on opacity { NumberAnimation { duration: Motion.ms(170); easing.type: Easing.OutCubic } }

        Loader {
            anchors.fill: parent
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
            anchors.fill: parent
            radius: bar.radius
            antialiasing: bar.radius > 0
            color: Theme.panel
        }

        Loader {
            anchors.fill: parent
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

        Item {
            id: _zones
            anchors.fill: parent
            readonly property int pad: 6
            readonly property real minimumLength: _top.height + _middle.height + _end.height + 4 * pad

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
                y: Metrics.snap4((parent.height - height) / 2)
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

    // a row of its own turned to run down the bar; what it draws upright turns back inside it
    component Turned: Item {
        id: _turned
        default property alias inner: _turn.data
        readonly property Item turnedItem: _turn.children.length > 0 ? _turn.children[0] : null
        readonly property bool layoutVisible: turnedItem ? (turnedItem.layoutVisible ?? turnedItem.show ?? true) : false
        width: bar.thickness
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
    Component { id: _cShellUpdate; ShellUpdateWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cUpdates;     UpdatesWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cNetwork;     NetworkWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cBluetooth;   BluetoothWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cSystem;      SystemWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cKeyboard;    KeyboardWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cVolume;      Volume { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cMic;         MicWidget { height: Metrics.barRowHeight; barActive: bar._active } }
    Component { id: _cBrightness;  BrightnessWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }
    Component { id: _cBattery;     BatteryWidget { height: Metrics.barRowHeight; screen: bar.targetScreen; barActive: bar._active } }

    readonly property var _widgetComponents: ({
        workspaces: _cWorkspaces, tray: _cTray, indicators: _cIndicators, clock: _cClock,
        shellUpdate: _cShellUpdate, updates: _cUpdates, network: _cNetwork, bluetooth: _cBluetooth,
        system: _cSystem, keyboard: _cKeyboard, volume: _cVolume, microphone: _cMic,
        brightness: _cBrightness, battery: _cBattery
    })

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
