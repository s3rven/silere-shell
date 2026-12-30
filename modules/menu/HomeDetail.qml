import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

// the card that takes a page's place while one of its lists is out: the row's name, a way back, and the list
SettingsCard {
    id: root

    // the list asked for, "" for none, and the one on the card: it stays until it has faded, and one asked for in its
    // place comes in once it has
    property string which: ""
    property string shown: ""
    property string heading: ""
    property string note: ""
    property Component content: null
    // the tile the list came from: one that switches keeps its switch, here, while it is out of sight
    property ControlRow opener: null
    readonly property bool _switches: root.opener !== null && root.opener.showSwitch
    // the room under the head, for a list that sets its last rows on the card's foot
    readonly property real room: _list.height
    signal back()

    enabled: root.which.length > 0
    visible: root._live
    readonly property bool _live: root.enabled || opacity > 0.001
    on_LiveChanged: if (!root._live) root.shown = ""
    onWhichChanged: {
        if (root.which.length === 0) return
        if (root.shown.length === 0 || !Motion.allowsMotion(Idle.isIdle, ShellSettings.reduceMotion)) {
            _swap.stop()
            root._show()
        } else if (root.which !== root.shown) _swap.restart()
    }
    function _show(): void {
        if (root.which.length > 0) root.shown = root.which
        _list.scrollToTop()
        root._ink = 1
        root._slide = 0
    }
    function takeFocus(): void { _back.forceActiveFocus(Qt.TabFocusReason) }

    property real _ink: 1
    property real _slide: 0
    SequentialAnimation {
        id: _swap
        NumberAnimation { target: root; property: "_ink"; to: 0; duration: Motion.pageOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel }
        ScriptAction { script: { root._show(); root._ink = 0; root._slide = Motion.pageOffset } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "_ink"; to: 1; duration: Motion.pageIn; easing.type: Easing.OutQuad }
            NumberAnimation { target: root; property: "_slide"; to: 0; duration: Motion.pageIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        }
    }

    // as the strip of a titled card, so its line meets the one beside it
    Item {
        id: _strip
        width: root.width
        height: Metrics.rowHeightFor(44)

        IconButton {
            id: _back
            // over the rows' icons, on the grid that keeps its outline crisp
            x: Metrics.snap4(Metrics.wellPad + (Metrics.wellSide - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            buttonSize: Metrics.rowHeightFor(28)
            glyphPixelSize: Settings.fontSize
            glyph: "󰅁"
            accessibleName: "Back"
            onTriggered: root.back()
        }
        ShellText {
            anchors.left: parent.left
            anchors.leftMargin: Metrics.wellTextX
            anchors.right: _note.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            opacity: root._ink
            text: root.heading
            elide: Text.ElideRight
            color: Theme.withAlpha(Theme.text, 0.92)
            font.pixelSize: Settings.fontAmple
            font.weight: Font.DemiBold
        }
        ShellText {
            id: _note
            anchors.right: root._switches ? _switch.left : parent.right
            anchors.rightMargin: root._switches ? 12 : Metrics.wellTrail
            anchors.verticalCenter: parent.verticalCenter
            opacity: root._ink
            width: Math.min(implicitWidth, parent.width * 0.5)
            text: root.note
            elide: Text.ElideRight
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
        }
        ToggleSwitch {
            id: _switch
            visible: root._switches
            enabled: root.enabled && root._switches && root.opener.available
            anchors.right: parent.right
            anchors.rightMargin: Metrics.wellTrail
            anchors.verticalCenter: parent.verticalCenter
            opacity: root._ink * (enabled || !root.enabled ? 1 : Theme.disabledOpacity)
            checked: root._switches && root.opener.active
            highlighted: _switchHover.hovered
            pressed: _switchTap.pressed
            function _flip(): void {
                if (!_switch.enabled) return
                _switch.armFlipAnimation()
                root.opener.flip()
            }
            Accessible.role: Accessible.CheckBox
            Accessible.name: root.heading
            Accessible.focusable: _switch.enabled
            Accessible.checkable: true
            Accessible.checked: _switch.checked
            Accessible.onPressAction: _switch._flip()
            Accessible.onToggleAction: _switch._flip()
            KeyboardFocus { interactive: _switch.enabled; radius: Theme.radiusField; onActivated: _switch._flip() }
            HoverHandler { id: _switchHover; margin: 10; enabled: _switch.enabled; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: _switchTap; margin: 10; enabled: _switch.enabled; onTapped: _switch._flip() }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.menuDivider
        }
    }
    Item {
        readonly property bool suppressDividerAbove: true
        width: root.width
        height: Math.max(0, root.height - _strip.height)

        ShellFlickable {
            id: _list
            width: parent.width
            // short of the corners, which a row's fill would run past
            height: Math.max(0, parent.height - 4)
            contentWidth: width
            contentHeight: _content.height
            followFocusOnLayout: true
            interactive: root.enabled && contentHeight > height
            opacity: root._ink

            Loader {
                id: _content
                x: root._slide
                width: _list.width
                height: item ? item.implicitHeight : 0
                sourceComponent: root.shown.length > 0 ? root.content : null
            }
        }
        ListEdgeLines {
            anchors.fill: _list
            anchors.leftMargin: 1
            anchors.rightMargin: 1
            list: _list
        }
        MenuScrollThumb {
            list: _list
            contextKey: root.shown
            shown: root.enabled
        }
    }
}
