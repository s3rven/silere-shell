import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Pill {
    id: batteryPill

    property var screen: null

    readonly property bool autoHidden: ShellSettings.batteryAutoHide && !Battery.onBattery && !Battery.weakCharger
    readonly property var _device: Battery.lowPeripheral
    show: ShellSettings.barShowBattery && (Battery.available ? !autoHidden : _device !== null)

    glyph:          _device ? _device.glyph : Battery.icon
    accessibleName: {
        if (_device) return _device.name + " battery " + _device.pct + "%"
        if (!Battery.available) return "Battery"
        const parts = []
        if (Battery.label.length > 0)       parts.push(Battery.label)
        if (Battery.statusLabel.length > 0) parts.push(Battery.statusLabel)
        if (Battery.estimateLabel.length > 0) parts.push(Battery.estimateLabel)
        return parts.length > 0 ? "Battery " + parts.join(", ") : "Battery"
    }
    glyphColor:     _device ? Theme.barWarning : Battery.barIconColor
    textColor:      Theme.barSubtext
    animateGlyph:   false
    shrinkDelay:    0
    reserveText:    "00%"
    levelValue:     Battery.pct > 0 ? Battery.pct / 100 : -1
    levelColor:     Qt.colorEqual(Battery.barIconColor, Theme.barText) ? Theme.barAccentMark : Battery.barIconColor
    opacity: shownOpacity * (Battery.critical ? 1.0 - Battery.alertPulse * 0.60
                           : (Battery.low     ? 1.0 - Battery.alertPulse * 0.18 : 1.0))
    interactive: show && !_device
    pressed: _tap.pressed
    onActivated: if (batteryPill.canActivate) ControlPopupState.toggleAt("battery", batteryPill, batteryPill.screen)

    TapHandler {
        id: _tap
        enabled: batteryPill.canActivate
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: batteryPill.activated()
    }


    // the time left stands beside the charge once it is short
    function restText(shown: bool, charge: string, left: string): string {
        return left.length > 0 ? charge + " · " + left : shown ? charge : ""
    }
    text: {
        // the reading first, as the laptop's own is: a long device name is cut, not the percent
        if (_device) return expanded ? _device.pct + "% · " + _device.name : _device.pct + "%"
        if (!expanded)
            return restText(valueShown() || Battery.low || Battery.critical, Battery.label,
                Battery.shortTime ? Battery.timeLabel : "")

        const detail = Battery.estimateLabel
            || Battery.statusLabel.charAt(0).toUpperCase() + Battery.statusLabel.slice(1)
        if (Battery.label.length === 0)
            return detail
        if (detail.length > 0)
            return Battery.label + " · " + detail
        return Battery.label
    }
}
