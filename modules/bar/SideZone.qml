pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"

// one zone of a side bar, top to bottom: the same widgets and the same rules for which show as a top bar's zone
Column {
    id: zone

    required property var orderKeys
    required property var widgetComponents
    // the gap between widgets, as Settings › Bar › Spacing sets it for a top bar
    spacing: Metrics.widgetGapFor(ShellSettings.barCompact)

    // the widget under the pointer and its slot, for the details shown beside the bar
    property Item hoveredSlot: null
    property Item hoveredItem: null

    // as in a top bar's zone, the pointer anywhere over the zone holds open the widget it last settled on: that is
    // what unfolds a folded tray, and a detail closing never slides the next widget out from under the pointer
    readonly property bool _pointerInside: _zoneHover.hovered || _leaveGrace.running
    property string _heldKey: ""
    on_PointerInsideChanged: if (!_pointerInside) _heldKey = ""
    HoverHandler {
        id: _zoneHover
        onHoveredChanged: if (hovered) _leaveGrace.stop(); else _leaveGrace.restart()
    }
    Timer { id: _leaveGrace; interval: 200 }

    readonly property WidgetGate _gate: WidgetGate {}

    Repeater {
        // the window title and the track title are text a glyph-wide bar has no room for
        model: zone.orderKeys.filter(k => k !== "windowTitle" && k !== "media")
        delegate: Item {
            id: _slot
            required property string modelData
            readonly property bool wanted: zone._gate.enabled(modelData)
            readonly property bool shown: wanted && _loader.item !== null
                && (_loader.item.layoutVisible ?? _loader.item.show ?? true)
            width: zone.width
            height: shown ? Metrics.snap4Up(_loader.item.height) : 0
            visible: shown

            HoverHandler {
                onHoveredChanged: {
                    if (hovered) {
                        zone.hoveredSlot = _slot
                        zone.hoveredItem = _loader.item
                        _claim.restart()
                    } else {
                        _claim.stop()
                        if (zone.hoveredSlot === _slot) {
                            zone.hoveredSlot = null
                            zone.hoveredItem = null
                        }
                    }
                }
            }
            // settled on, not passed over on the way to another: as long as a pill's reveal waits
            Timer { id: _claim; interval: 80; onTriggered: zone._heldKey = _slot.modelData }
            Binding {
                target: _loader.item && _loader.item.holdOpen !== undefined ? _loader.item : null
                property: "holdOpen"
                value: zone._pointerInside && zone._heldKey === _slot.modelData
            }

            Loader {
                id: _loader
                anchors.centerIn: parent
                active: _slot.wanted
                sourceComponent: zone.widgetComponents[_slot.modelData] ?? null
            }
        }
    }
}
