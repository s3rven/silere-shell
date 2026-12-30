import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

MenuRow {
    id: root

    property string label:        ""
    property string description:  ""
    property string key:          ""
    property bool   checked:      root.key.length > 0 ? !!ShellSettings[root.key] : false
    property bool   available:    true
    property string dependsNote:  ""
    // for a row that refuses on its own: enabled also goes false with the whole page during a
    // transition, so reading it here flashed the note and resized the panel on every page switch
    property bool   blocked:      false
    enabled: !root.blocked

    rowHovered:     _hover.hovered
    rowPressed:     _tap.pressed
    rowInteractive: root._canToggle

    signal toggled(bool nextChecked)

    // Connections, not an onToggled handler: a handler here would be replaced by one written at the use site instead of running alongside it
    Connections {
        target: root
        function onToggled(nextChecked) {
            if (root.key.length > 0) ShellSettings.setValue(root.key, nextChecked)
        }
    }

    readonly property bool _canToggle: root.enabled && root.visible && (root.available || root.checked)
    readonly property bool _showDependsNote: root.dependsNote.length > 0
                                            && (root.blocked || !root.available)
    readonly property bool _hasDetail: root.description.length > 0
                                    || root._showDependsNote
    readonly property string _detailText: {
        if (!root._showDependsNote) return root.description
        if (root.description.length === 0) return root.dependsNote
        return root.description + " · " + root.dependsNote
    }

    function _activate(): void {
        if (!_canToggle) return
        // animate the knob only on a real user flip; section switches re-run layout and would otherwise slide every checked knob
        _toggle.armFlipAnimation()
        root.toggled(!root.checked)
        MenuState.settingsRevealRequested(root)
    }

    // a description grows the row to fit its wrapping subtitle, still on the shared grid
    readonly property int _descPadV: 11
    height:         root.ample ? Math.max(Metrics.ampleRowH, Metrics.snap4Up(_textCol.implicitHeight + (root.wells ? 16 : 24)))
                  : _hasDetail ? 4 * Math.ceil((_descPadV * 2 + _textCol.implicitHeight) / 4)
                               : Math.max(Metrics.rowHeightFor(44), Metrics.snap4Up(_textCol.implicitHeight + 22))
    // a live dependsNote lengthens the detail text mid-interaction (toggling the update
    // timer appends "Working"), which can rewrap and change this height under the cursor
    // armed a tick late, or every row animates its first layout when a page opens
    property bool _heightReady: false
    Timer { interval: 0; running: true; onTriggered: root._heightReady = true }
    Component.onCompleted: _textCol.forceLayout()
    MotionBehavior on height {
        gate: root._heightReady
        NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
    }

    readonly property bool _reachable: root.enabled || MenuState.powerShown
    readonly property real _controlOpacity: root._reachable && root.available
        ? 1.0 : (root._reachable && root.checked ? 0.72 : Theme.disabledOpacity)
    opacity: root._showDependsNote ? 1.0 : root._controlOpacity
    MotionBehavior on opacity {NumberAnimation { duration: Motion.medium } }

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.description: root._detailText
    Accessible.focusable: root._canToggle
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.onPressAction: root._activate()
    Accessible.onToggleAction: root._activate()
    KeyboardFocus { interactive: root._canToggle; onActivated: root._activate() }

    HoverHandler { id: _hover; cursorShape: root._canToggle ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler {
        id: _tap
        enabled: root._canToggle
        onTapped: {
            root._activate()
        }
    }

    IconWell {
        id: _well
        visible: root.wells && root.glyph.length > 0
        x: Metrics.wellPad
        anchors.verticalCenter: parent.verticalCenter
        opacity: _glyph.opacity
        lit: root.checked
    }
    RowGlyph {
        id: _glyph
        anchors.left:           parent.left
        anchors.leftMargin:     root.wells ? Metrics.wellGlyphX : root.ample ? Metrics.amplePad : 14
        anchors.verticalCenter: parent.verticalCenter
        width: root.glyph.length > 0 ? Metrics.glyphSlotWidth : 0
        text:           root.glyph
        opacity: root._showDependsNote ? root._controlOpacity : 1.0
        font.pixelSize: Settings.iconSize + (root.wells ? 6 : 2)
        color:          !root.checked ? Theme.withAlpha(Theme.subtext, 0.85)
            : root.wells ? _well.ink : Theme.withAlpha(Theme.accentInk, 0.9)
        ColorFade on color {}
    }

    Column {
        id: _textCol
        anchors.left:           _glyph.right
        anchors.leftMargin:     root.glyph.length === 0 ? 0 : root.wells ? Metrics.wellGlyphGap : 10
        anchors.right:          _rightSlot.left
        anchors.rightMargin:    root.ample ? Metrics.ampleGap : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.ample ? 3 : 2

        ShellText {
            width: parent.width
            text:           root.label
            opacity: root._showDependsNote ? root._controlOpacity : 1.0
            wrapMode:       Text.WrapAtWordBoundaryOrAnywhere
            color:          root.checked || root.ample
                ? Theme.text
                : Theme.withAlpha(Theme.text, 0.85)
            font.pixelSize: root.ample ? Settings.fontAmple : Settings.fontSize
            ColorFade on color {}
        }

        ShellText {
            visible: root._hasDetail
            width:   parent.width
            text:           root._detailText
            wrapMode:       Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: root._showDependsNote ? 2147483647 : root.ample ? 3 : 2
            elide:          Text.ElideRight
            color:          root._showDependsNote
                ? Theme.menuTextWarning
                : Theme.menuTextDetail
            font.pixelSize: root.ample ? Settings.fontAmpleDetail : Settings.fontCaption
            lineHeight:     root.ample ? 1.15 : 1.1
        }
    }

    Item {
        id: _rightSlot
        anchors.right:          parent.right
        anchors.rightMargin:    root.wells ? Metrics.wellTrail : root.ample ? Metrics.amplePad : 12
        anchors.verticalCenter: parent.verticalCenter
        // a large row takes the switch at the size it comes in
        width: root.ample ? _toggle.implicitWidth : 36
        height: root.ample ? _toggle.implicitHeight : 20

        ToggleSwitch {
            id: _toggle
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: root.ample ? implicitWidth : 36
            height: root.ample ? implicitHeight : 20
            checked: root.checked
            opacity: root._showDependsNote ? root._controlOpacity : 1.0
            highlighted: _hover.hovered && root._canToggle
            pressed: _tap.pressed
        }
    }
}
