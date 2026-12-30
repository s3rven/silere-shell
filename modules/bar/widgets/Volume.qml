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
    sideDetail: !Audio.ready ? "" : [Audio.muted ? "Muted" : root._level, root._outputNote, Audio.sinkName]
        .filter(part => part.length > 0).join(" · ")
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
    // a click mutes, the quickest thing a volume pill is for; the outputs, input and app volumes drop down on a
    // right click, and from the keyboard
    onActivated: if (root.canActivate) ControlPopupState.toggleAt("volume", root, root.screen)

    // every click toggles once, a quick second one included
    function leftTap(): void {
        Scroll.noteTurned("audio")
        Audio.toggleMute()
    }

    TapHandler {
        id: _tap
        enabled: root.canActivate
        gesturePolicy: TapHandler.ReleaseWithinBounds
        acceptedButtons: Qt.LeftButton
        onTapped: root.leftTap()
    }

    TapHandler {
        enabled: root.canActivate
        acceptedButtons: Qt.RightButton | (Audio.hasSoundSettings ? Qt.MiddleButton : Qt.NoButton)
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        gesturePolicy: TapHandler.ReleaseWithinBounds
        // a double right click opens and closes the dropdown, as a double click on any pill does; one window per middle click
        onTapped: (point, button) => { if (root.canActivate && button === Qt.RightButton) root.activated() }
        onSingleTapped: (point, button) => { if (root.canActivate && button === Qt.MiddleButton) Audio.openSoundSettings() }
    }
}
