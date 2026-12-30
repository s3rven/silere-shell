import QtQuick
import "../../../config"
import "../../common"

MenuRow {
    id: root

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
    readonly property real shownValue: _track.shownValue
    readonly property bool _hasChevSlot: root.expandable || root.reserveExpandSlot
    readonly property bool _canInteract: root.enabled && root.visible

    rowHovered:     _rowHover.hovered
    rowPressed:     _track.dragging
    rowInteractive: root._canInteract && (root.adjustable || root.glyphClickable || root.expandable)

    signal moved(real value)
    signal glyphClicked()
    signal expandToggled()

    function restorePickerFocus(picker: Item): void { _expandFocus.restoreFrom(picker) }

    function _requestGlyph(): void {
        if (root._canInteract && root.glyphClickable) root.glyphClicked()
    }

    function _requestExpand(): void {
        if (root._canInteract && root.expandable) root.expandToggled()
    }

    height: Metrics.rowHeightFor(48)

    HoverHandler { id: _rowHover; enabled: root._canInteract }

    Item {
        id: _g
        anchors.left:           parent.left
        anchors.leftMargin:     14
        anchors.verticalCenter: parent.verticalCenter
        width: Metrics.glyphSlotWidth; height: 18

        ShellText {
            anchors.centerIn: parent
            // not while the icon loads, or the glyph flashes in before its first decode
            visible: _icon.status === Image.Null || _icon.status === Image.Error
            text: root.glyph
            color: root.glyphClickable && (_glyphHover.hovered || _glyphTap.pressed)
                ? Theme.text : Theme.withAlpha(Theme.subtext, 0.85)
            font.pixelSize: Settings.iconSize + 2
            ColorFade on color {}
        }

        ShellIcon {
            id: _icon
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            side: 16
            asynchronous: true
            visible: status === Image.Ready
            source: root.glyphSource
            opacity: root.glyphClickable && (_glyphHover.hovered || _glyphTap.pressed) ? 1 : 0.88
        }

        HoverHandler { id: _glyphHover; enabled: root._canInteract && root.glyphClickable; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            id: _glyphTap
            enabled: root._canInteract && root.glyphClickable
            margin: 6
            onTapped: root._requestGlyph()
        }

        Accessible.role: root.glyphClickable
            ? Accessible.Button : Accessible.StaticText
        Accessible.name: root.glyphClickable
            ? (root.muted ? "Unmute " : "Mute ") + root.accessibleName.toLowerCase() : ""
        Accessible.focusable: root._canInteract && root.glyphClickable
        Accessible.onPressAction: root._requestGlyph()
        KeyboardFocus { interactive: root._canInteract && root.glyphClickable; onActivated: root._requestGlyph() }
    }

    TextMetrics { id: _vm; font.family: Settings.font; font.pixelSize: Settings.fontLabel; text: "100%" }
    ShellText {
        id: _v
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: Math.ceil(_vm.advanceWidth)
        horizontalAlignment: Text.AlignRight
        text: root.valueText
        color: _track.dragging ? Theme.accentInk : Theme.withAlpha(Theme.text, 0.60)
        ColorFade on color {}
        font.pixelSize: Settings.fontLabel
        elide: Text.ElideRight
    }

    Item {
        id: _chev
        // on the column ControlRow keeps beside its 36px switch, so chevrons line up across the page
        anchors.right: _v.right
        anchors.rightMargin: Math.max(36, _v.width) + 8
        anchors.verticalCenter: parent.verticalCenter
        width: root._hasChevSlot ? 24 : 0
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

    SliderTrack {
        id: _track
        anchors.left: _g.right;  anchors.leftMargin: 10
        anchors.right: root._hasChevSlot ? _chev.left : _v.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 20

        interactive: root._canInteract && root.adjustable
        opacity: root.adjustable ? 1.0 : Theme.disabledOpacity
        MotionBehavior on opacity { NumberAnimation { duration: Motion.fast } }
        accessibleName: root.accessibleName
        accessibleValueText: root.valueText
        value: root.value
        wheelKey: "qslider:" + root.wheelKey
            + (root.interactionKey.length > 0 ? ":" + root.interactionKey : "")
        onChanged: value => root.moved(value)
    }
}
