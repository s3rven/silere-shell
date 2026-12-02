pragma Singleton

import QtQuick
import "../config"

// the dropdown a network, Bluetooth, volume or brightness pill opens: that one control, without the menu around it
AnchoredPopupState {
    id: root

    readonly property bool armed: true
    property var surfaceScreen: null
    controlSurface: true
    property bool barBottom: false
    // "network", "bt", "volume", "brightness", "battery", "system" or "updates"; kept after a close so the card keeps its rows while
    // it fades
    property string kind: ""

    function toggleAt(which: string, source, screen): void {
        if (root.open && root.kind === which) {
            root.close()
            return
        }
        const point = source ? source.mapToItem(null, source.width / 2, 0) : null
        // close first, as the tray does stepping between apps: the card must not move with the old rows in it
        OverlayCoordinator.swap(() => {
            if (root.open) root.close()
            root.kind = which
            root.barBottom = Metrics.barAtBottom
            root.openAt(point && isFinite(point.x) ? point.x : 10, screen, source)
        })
    }
}
