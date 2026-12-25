import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Pill {
    id: root

    property var screen: null

    readonly property var _externalDisplay: DisplayBrightness.available
        ? (DisplayBrightness.controllableDisplays[0] ?? null) : null
    readonly property bool canControl: Brightness.controllable || root._externalDisplay !== null
    readonly property int _percent: Brightness.controllable ? Brightness.percent
        : root._externalDisplay ? DisplayBrightness.levelFor(root._externalDisplay.key) : 0
    readonly property string _label: root._percent + "%"
    show: ShellSettings.barShowBrightness && canControl

    glyph:           Brightness.controllable ? Brightness.icon : Brightness.iconFor(root._percent / 100)
    // the sun's rays fill its whole em, a quarter more ink than the bar's other glyphs at the same size
    glyphPixelSize:  Settings.iconSize
    accessibleName: root.canControl
        ? "Brightness " + root._label + (!Brightness.controllable && root._externalDisplay ? ", " + root._externalDisplay.label : "")
        : "Brightness unavailable"
    glyphColor:      canControl ? Theme.barText : Theme.barSubtext
    reserveText: "00%"
    text:        !valueShown() ? "" : canControl ? root._label : "—"
    textColor:   Theme.barSubtext
    interactive: root.show
    adjustable: canControl
    pressed: _tap.pressed
    onActivated: if (root.canActivate) ControlPopupState.toggleAt("brightness", root, root.screen)

    TapHandler {
        id: _tap
        enabled: root.canActivate
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.activated()
    }
    levelValue: Brightness.controllable ? Brightness.pct : (canControl ? root._percent / 100 : -1)
    levelColor: Theme.barAccentMark


    wheelKey: "brightness:" + root + ":" + (Brightness.controllable ? Brightness.deviceName : (root._externalDisplay?.key ?? ""))

    function scrollBy(notches: int): void { Brightness.stepAll(notches) }

    WheelHandler {
        enabled: root.canControl && root.hoverEnabled
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            event.accepted = true
            if (!root.canControl || !root.hoverEnabled) return
            const n = Scroll.processLevelWheel(event, root.wheelKey)
            if (n !== 0) root.scrollBy(n)
        }
    }
}
