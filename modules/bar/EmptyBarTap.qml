import QtQuick
import Quickshell
import "../../config"
import "../../services"

// a right-click on the bar beside its widgets opens the bar's settings there. Passive, so it never takes a press from
// a widget; with a popup open the click only closes it, as anywhere else outside
Item {
    id: root

    required property var zones
    required property ShellScreen screen

    function beside(point): bool {
        return !root.zones.some(zone => zone.visible && zone.contains(zone.mapFromItem(root, point)))
    }
    function openAt(point): void {
        if (OverlayCoordinator.anyOpen || !root.beside(point)) return
        _spot.x = Math.round(point.x - _spot.width / 2)
        _spot.y = Math.round(point.y - _spot.height / 2)
        MenuState.showSettingsAt("surface", _spot, root.screen)
    }

    // what the menu hangs from and grows out of, in place of a widget
    Item { id: _spot; width: Metrics.barRowHeight; height: width }

    TapHandler {
        acceptedButtons: Qt.RightButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onTapped: eventPoint => root.openAt(eventPoint.position)
    }
}
