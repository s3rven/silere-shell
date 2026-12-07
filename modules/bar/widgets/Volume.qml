import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Pill {
    id: root

    property var screen: null

    show: ShellSettings.barShowVolume

    // a Bluetooth output about to run out warns here at its desktop alert's mark; a shown Bluetooth pill does only for a lone device
    function warnsForOutput(bluetoothShown: bool, connected: int): bool {
        return !(bluetoothShown && connected === 1)
    }
    readonly property int _outputBattery: Audio.sinkBluetoothAddress.length > 0
            && root.warnsForOutput(ShellSettings.barShowBluetooth, Bluetooth.connectedCount)
        ? Bluetooth.batteryForAddress(Audio.sinkBluetoothAddress) : -1
    function outputLow(battery: int): bool {
        return battery >= 0 && battery <= SystemAlerts.btLowPct
    }
    readonly property bool _outputLow: root.outputLow(root._outputBattery)
    readonly property string _outputNote: root._outputLow ? "battery " + root._outputBattery + "%" : ""

    glyph:      Audio.icon
    accessibleName: !Audio.ready ? "Volume"
        : (Audio.muted ? "Volume muted" : "Volume " + Math.round(Audio.uiVolume * 100) + "%")
          + (Audio.sinkName.length > 0 ? ", " + Audio.sinkName : "")
          + (root._outputLow ? ", " + root._outputNote : "")
    glyphColor: Audio.muted ? Theme.barSubtext : root._outputLow ? Theme.barWarning : Theme.barText
    textColor:  Theme.barSubtext
    interactive: Audio.ready
    // two digits is the common case; reserving "100%" left a character of air after every reading
    reserveText: "00%"
    readonly property string _level: Math.round(Audio.uiVolume * 100) + "%"
    text: !Audio.ready || !valueShown() ? ""
        : (expanded && Audio.muted ? "Muted" : root._level)
            + (expanded && root._outputLow ? " · " + root._outputNote : "")
    maxTextWidth: Math.round((compact ? 150 : 260) * Metrics.typeGain)
    levelValue: Audio.ready ? Audio.uiVolume : -1
    levelColor: Audio.muted ? Theme.barSubtext : Theme.barAccentMark

    wheelKey: "audio:" + root + ":" + (Audio.sink ? String(Audio.sink.id) : "")

    WheelHandler {
        enabled: Audio.ready && root.hoverEnabled
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            event.accepted = true
            if (!Audio.ready || !root.hoverEnabled) return
            const n = Scroll.processLevelWheel(event, root.wheelKey)
            if (n !== 0) Audio.bumpBy(n * Audio.stepPct)
        }
    }

    pressed: _tap.pressed && Audio.ready
    // outputs, input and app volumes, as the Wi-Fi and brightness pills drop theirs; mute moves to the middle button, as
    // Plasma's, and to a double click
    onActivated: if (root.canActivate) ControlPopupState.toggleAt("volume", root, root.screen)

    // a double click mutes, as fast as a click did before the dropdown: its two clicks leave the dropdown as it was
    function leftTap(count: int): void {
        root.activated()
        if (count % 2 === 0) Audio.toggleMute()
    }

    TapHandler {
        id: _tap
        enabled: root.canActivate
        acceptedButtons: Qt.LeftButton
        onTapped: root.leftTap(_tap.tapCount)
    }

    TapHandler {
        enabled: root.canActivate
        acceptedButtons: Qt.MiddleButton | (Audio.hasSoundSettings ? Qt.RightButton : Qt.NoButton)
        gesturePolicy: TapHandler.ReleaseWithinBounds
        // every middle click toggles once, a quick second one included; a double right click opens one window
        onTapped: (point, button) => { if (root.canActivate && button === Qt.MiddleButton) Audio.toggleMute() }
        onSingleTapped: (point, button) => { if (root.canActivate && button === Qt.RightButton) Audio.openSoundSettings() }
    }
}
