import QtQuick
import "../../../config"
import "../../common"

// a level's row: the tall bar, with a chevron beside it where the row opens a list
MenuRow {
    id: root

    // what the bar calls itself; the accessible name unless the page has a shorter word
    property string label:     root.accessibleName
    property real   value:     0
    property string valueText: ""
    property string wheelKey:  "quickslider"
    property alias interactionKey: _track.interactionKey
    property string accessibleName: ""
    property bool   glyphClickable: false
    // an icon in place of the glyph (an app's own); the glyph shows until it loads, or if it fails
    property string glyphSource: ""
    property bool   muted: false
    property bool   expandable: false
    property bool   expanded:   false
    property bool   opensBeside: false
    property bool   adjustable: true
    // hold the chevron gutter open on a non-expandable row so stacked sliders keep one track length
    property bool   reserveExpandSlot: false
    property alias  commitOnRelease: _track.commitOnRelease
    // for a level with only a few steps, as a keyboard's light has
    property alias  step: _track.step
    readonly property real shownValue: _track.shownValue
    readonly property bool _hasChevSlot: root.expandable || root.reserveExpandSlot
    readonly property bool _canInteract: root.enabled && root.visible

    signal moved(real value)
    signal glyphClicked()
    signal expandToggled()

    function restorePickerFocus(picker: Item): void { _expandFocus.restoreFrom(picker) }

    function _requestExpand(): void {
        if (root._canInteract && root.expandable) root.expandToggled()
    }

    height: Metrics.rowHeightFor(root.wells ? 56 : 48)

    // 4 px in from the card on every side: the bar's corners run round the card's own
    LevelBar {
        id: _track
        x: 4
        y: 4
        width: Math.max(1, root.width - 8 - _chev.width)
        height: root.height - 8

        interactive: root._canInteract && root.adjustable
        opacity: root.adjustable ? 1.0 : Theme.disabledOpacity
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
        glyph: root.glyph
        glyphSource: root.glyphSource
        lead: root.wells ? Metrics.wellGlyphX - _track.x : 10
        gap: root.wells ? Metrics.wellGlyphGap : 10
        glyphClickable: root._canInteract && root.glyphClickable
        label: root.label
        accessibleName: root.accessibleName
        valueText: root.valueText
        muted: root.muted
        value: root.value
        wheelKey: "qslider:" + root.wheelKey
            + (root.interactionKey.length > 0 ? ":" + root.interactionKey : "")
        onChanged: value => root.moved(value)
        onGlyphClicked: root.glyphClicked()
    }

    Item {
        id: _chev
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: root._hasChevSlot ? 36 : 0
        height: parent.height
        visible: root.expandable
        Accessible.role: Accessible.Button
        Accessible.name: (root.expanded ? "Hide " : "Show ")
            + root.accessibleName.toLowerCase() + " options"
        Accessible.focusable: root._canInteract && root.expandable
        Accessible.onPressAction: root._requestExpand()
        KeyboardFocus { id: _expandFocus; interactive: root._canInteract && root.expandable; ringSize: Metrics.rowHeightFor(28); onActivated: root._requestExpand() }
        opacity: (_chevHover.hovered) ? 1.0 : 0.7
        MotionBehavior on opacity {NumberAnimation { duration: Motion.fast } }

        HoverHandler { id: _chevHover; enabled: root._canInteract && root.expandable; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            enabled: root._canInteract && root.expandable
            onTapped: {
                root._requestExpand()
            }
        }

        ShellText {
            anchors.centerIn: parent
            text: "󰅀"
            color: root.expanded ? Theme.accentInk : Theme.withAlpha(Theme.subtext, 0.85)
            font.pixelSize: Settings.fontSize
            rotation: root.opensBeside ? -90 : root.expanded ? 180 : 0
            transformOrigin: Item.Center
            MotionBehavior on rotation {NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
            ColorFade on color {}
        }
    }
}
