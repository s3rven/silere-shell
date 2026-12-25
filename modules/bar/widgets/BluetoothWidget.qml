import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Pill {
    id: root

    property var screen: null

    show: ShellSettings.barShowBluetooth && Bluetooth.available
    readonly property bool _linked: Bluetooth.enabled && Bluetooth.connectedCount > 0

    // dimmed while the radio is off; the base fades it in and out
    property real _dim: Bluetooth.enabled ? 1.0 : 0.45
    opacity: shownOpacity * _dim
    MotionBehavior on _dim {
        NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic }
    }

    // routing, not the rendered glyph: the volume pill swaps to mute and would hand the device straight back here on every mute
    readonly property bool _glyphEchoesVolume: ShellSettings.barShowVolume
        && Audio.sinkClass === "headset"
        && Bluetooth.connectedGlyph === Bluetooth.deviceGlyph("headset")

    glyph: !Bluetooth.enabled ? "󰂲"
        : root._linked && Bluetooth.connectedCount === 1
              && Bluetooth.connectedGlyph.length > 0 && !root._glyphEchoesVolume
            ? Bluetooth.connectedGlyph : root._linked ? "󰂱" : "󰂯"
    // one device's charge, -1 for none or for several: a lone number beside two headsets would name neither
    readonly property int _battery: root._linked && Bluetooth.connectedCount === 1 ? Bluetooth.connectedBattery : -1
    // a device about to run out warns on the glyph, at the mark its desktop alert uses
    function lowCharge(battery: int): bool {
        return battery >= 0 && battery <= SystemAlerts.btLowPct
    }
    readonly property bool _batteryLow: root._linked && root.lowCharge(Bluetooth.lowestBattery)
    glyphColor: root._batteryLow ? Theme.barWarning : root._linked ? Theme.barText : Theme.barSubtext
    textColor:  Theme.barSubtext
    animateText: false
    maxTextWidth: Math.round((compact ? 130 : 220) * Metrics.typeGain)

    // with values shown at rest, the charge reads beside the glyph as the volume's level does; a low one always does
    function restText(valuesOnHover: bool, battery: int): string {
        return battery >= 0 && (!valuesOnHover || root.lowCharge(battery)) ? battery + "%" : ""
    }
    readonly property string _restText: root.restText(ShellSettings.valuesOnHover, root._battery)
    reserveText: root._restText.length > 0 ? "00%" : ""
    text: !expanded ? root._restText : root._battery >= 0 && !Bluetooth.hardBlocked
        ? root._battery + "% · " + Bluetooth.connectedName : Bluetooth.statusText
    accessibleName: "Bluetooth, " + Bluetooth.statusText
    interactive: root.show
    pressed: _tap.pressed
    onActivated: if (root.canActivate) ControlPopupState.toggleAt("bt", root, root.screen)
    hasSecondary: Settings.bluetoothSettingsCommand.length > 0
    onSecondaryActivated: SystemAlerts.runOrNotify(Settings.bluetoothSettingsCommand, "Bluetooth manager failed")

    TapHandler {
        id: _tap
        enabled: root.canActivate
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.activated()
    }
}
