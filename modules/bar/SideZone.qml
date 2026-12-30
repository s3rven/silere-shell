pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"

// one zone of a side bar, top to bottom: the same widgets and the same rules for which show as a top bar's zone
Column {
    id: zone

    required property var orderKeys
    required property var widgetComponents
    property bool barActive: true
    // each widget owns the gap below it, as on a top bar: the Spacing gap, or a divider's span where one is marked
    spacing: 0

    // the widgets on show, top to bottom: the last has no gap after it, and a group's last has a divider
    property int _shownRevision: 0
    readonly property var visibleKeys: {
        void zone._shownRevision
        const keys = []
        for (let i = 0; i < _slots.count; i++) {
            const slot = _slots.itemAt(i)
            if (slot && slot.shown) keys.push(slot.modelData)
        }
        return keys
    }

    // the widget on show under that key, null with none
    function itemFor(key: string): Item {
        for (let i = 0; i < _slots.count; i++) {
            const slot = _slots.itemAt(i)
            if (slot?.modelData === key) return slot.present && slot.shown ? slot.widget : null
        }
        return null
    }

    // the widget under the pointer and its slot, for the details shown beside the bar
    property Item hoveredSlot: null
    property Item hoveredItem: null
    property string hoveredKey: ""

    // as in a top bar's zone, the pointer anywhere over the zone holds open the widget it last settled on: that is
    // what unfolds a folded tray, and a detail closing never slides the next widget out from under the pointer
    // not readonly, so a test can stand in for the pointer
    property bool pointerInside: _zoneHover.hovered || _leaveGrace.running
    property string _heldKey: ""
    onPointerInsideChanged: if (!pointerInside) _heldKey = ""
    HoverHandler {
        id: _zoneHover
        onHoveredChanged: if (hovered) _leaveGrace.stop(); else _leaveGrace.restart()
    }
    Timer { id: _leaveGrace; interval: 200 }

    readonly property WidgetGate _gate: WidgetGate {}
    readonly property bool _popupHere: zone._gate.popupFrom(zone)
    on_PopupHereChanged: if (!zone._popupHere) _leaveGrace.restart()
    // and by the same rule no widget comes or goes meanwhile
    readonly property bool holding: zone.pointerInside || zone._popupHere

    Repeater {
        id: _slots
        model: zone.orderKeys.filter(key => ShellSettings.barWidgetSupportsOrientation(key, true))
        onCountChanged: zone._shownRevision++
        delegate: Item {
            id: _slot
            required property string modelData
            readonly property bool wanted: zone._gate.enabled(modelData)
            property bool keepLoaded: false
            readonly property Item widget: _loader.item
            readonly property bool present: wanted && _loader.item !== null
                && (_loader.item.show ?? _loader.item.layoutVisible ?? true)
            readonly property SlotHold _hold: SlotHold {
                holding: zone.holding
                present: _slot.present
                length: _slot.present ? Metrics.snap4Up(_loader.item.height) : 0
                // a privacy mark
                urgent: _slot.modelData === "microphone"
                barActive: zone.barActive
            }
            readonly property bool shown: _hold.shown
            onShownChanged: zone._shownRevision++
            readonly property bool _configured: ShellSettings.barWidgetConfiguredVisible(modelData)
            on_ConfiguredChanged: Qt.callLater(() => { if (_slot) _slot._hold.apply() })
            readonly property int visibleIndex: zone.visibleKeys.indexOf(modelData)
            readonly property bool hasNext: visibleIndex >= 0 && visibleIndex + 1 < zone.visibleKeys.length
            readonly property bool groupBreak: hasNext
                && ShellSettings.barWidgetMeta[modelData]?.group !== ShellSettings.barWidgetMeta[zone.visibleKeys[visibleIndex + 1]]?.group
            readonly property int widgetHeight: Math.round(_hold.room)
            width: zone.width
            height: widgetHeight + _gap.height
            visible: height > 0

            // built until it has faded and its room has closed
            onWantedChanged: if (wanted) keepLoaded = true
            readonly property bool _spent: !wanted && !shown && !_hold.moving
            on_SpentChanged: if (_spent) keepLoaded = false
            Component.onCompleted: {
                keepLoaded = wanted
                _hold.live = true
            }

            // the widget alone: the gap below is no part of it, so its details centre on it
            Item {
                id: _cell
                width: parent.width
                height: _slot.widgetHeight
                clip: _slot._hold.moving

                HoverHandler {
                    enabled: _slot.present
                    onHoveredChanged: {
                        if (hovered) {
                            zone.hoveredSlot = _cell
                            zone.hoveredItem = _loader.item
                            zone.hoveredKey = _slot.modelData
                            _claim.restart()
                        } else {
                            _claim.stop()
                            if (zone.hoveredSlot === _cell) {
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
                    value: zone.pointerInside && zone._heldKey === _slot.modelData
                }
                Binding {
                    target: _slot.modelData === "indicators" ? _loader.item : null
                    property: "layoutHeld"
                    value: zone.holding
                }

                Loader {
                    id: _loader
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    active: _slot.keepLoaded
                    opacity: _slot.present && _slot.shown ? 1 : 0
                    visible: opacity > 0.001
                    MotionBehavior on opacity {
                        gate: _slot._hold.live && zone.barActive
                        NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic }
                    }
                    sourceComponent: zone.widgetComponents[_slot.modelData] ?? null
                }
            }

            // a top bar's divider turned to lie across this one, with the same spans and the same placement rules
            Item {
                id: _gap
                y: _slot.widgetHeight
                width: parent.width
                height: Math.round(_divider.implicitWidth)

                Item {
                    anchors.centerIn: parent
                    width: parent.height
                    height: parent.width
                    rotation: 90

                    BarDivider {
                        id: _divider
                        compact: ShellSettings.barCompact
                        hasNext: _slot.hasNext
                        readonly property bool _wide: ShellSettings.barSeparatorMode === "widgets" || _slot.groupBreak
                        // an emptied slot keeps its span and lets the mark go, which would stand beside nothing
                        marked: _slot.hasNext && _wide && !_slot._hold.emptied
                        groupBreak: _slot.groupBreak || (_slot._hold.emptied && _wide && ShellSettings.dotStyle !== "none")
                    }
                }
            }
        }
    }
}
