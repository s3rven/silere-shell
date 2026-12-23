import QtQuick
import "../../../config"

// the list a tile unfolds: a card of its own across the page, under the tile's line, or over it with the bar below,
// where the page grows upward. The page places it; the space it leaves beside the line folds with it
Item {
    id: root

    required property Item tile
    property bool open: false
    property Component content: null
    // set while another list opens as this one closes: both fold on one curve, so the page's height moves one way
    property bool symmetric: false
    readonly property bool above: Metrics.barAtBottom
    // the height the fold heads for, known only at the content's first layout: a frame after a list is built
    readonly property real foldTarget: _section.radiusColumn.implicitHeight
    property int gap: 8

    height: _section.height + Math.min(root.gap, _section.height)
    visible: _section.height > 0.5

    ScrollHold {
        id: _hold
        item: root.tile
        watched: root
    }
    onOpenChanged: if (root.above) _hold.arm(root.open)

    SettingsCard {
        CollapsibleSection {
            id: _section
            expanded: root.open
            symmetric: root.symmetric

            Loader {
                id: _list
                // the list's own first and last rows take the card's corners
                readonly property bool isRadiusGroup: item !== null
                readonly property Item radiusColumn: item
                width: parent.width
                // the section animates to 0, not this Loader's parent: the content column never shrinks
                active: root.open || _section.height > 0.5
                height: item ? item.implicitHeight : 0
                sourceComponent: root.content
            }
        }
    }
}
