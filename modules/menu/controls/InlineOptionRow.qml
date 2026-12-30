import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    property string glyph: ""
    property string label: ""
    property string accessiblePrefix: ""
    property string status: ""
    // one sentence under the name of a large row
    property string description: ""
    property color accentColor: Theme.accent
    // the tint as a word or a glyph: fills and rings keep accentColor
    readonly property color _ink: Theme.inkFor(root.accentColor)
    property bool selected: false
    property bool highlighted: false
    property bool warning: false
    property bool failed: false
    property bool interactive: true
    property bool busy: false
    // same contract as MenuRow: the container says which end of the card this row is at,
    // and the highlight takes that corner instead of inventing one of its own
    property real topRadius: 0
    property real bottomRadius: 0
    property real cardInset: 1
    // an action among settings: its words start where theirs do, and what it does ends the row in a button, where their
    // controls sit
    property bool flush: false
    property string action: ""
    property string labelFontFamily: Settings.font
    property Component preview: null
    property var previewValue

    signal triggered()

    // a row of its own stands as tall as its neighbours; a dropdown's options, which no card hands `ample` to, are a step
    // smaller, and so is a choice in a popup
    property bool ample: parent?.ample === true
    property bool wells: parent?.wells === true
    readonly property int _pad: root.wells ? Metrics.wellGlyphX : Metrics.amplePad
    readonly property int _gap: root.wells ? Metrics.wellGlyphGap : 10
    readonly property int _trail: root.wells ? Metrics.wellTrail : Metrics.amplePad
    readonly property bool _described: root.ample && root.description.length > 0
    readonly property int rowHeight: root.wells ? Metrics.choiceRowH : root.ample ? Math.max(Metrics.ampleRowH, Metrics.snap4Up(_words.implicitHeight + 24))
        : Metrics.rowHeightFor(40)
    // a pooled row rebinds holding the previous row's values: gate every animation below
    property bool motionReady: true
    // the gate must already be shut when the row rebinds, which happens before onReused;
    // stop the pending settle too, or it reopens the gate while the row sits in the pool
    ListView.onPooled: { _settle.stop(); root.motionReady = false; root.focus = false }
    ListView.onReused: { root.motionReady = false; _settle.restart() }
    Timer { id: _settle; interval: 0; onTriggered: root.motionReady = true }
    Component.onDestruction: _settle.stop()
    readonly property bool _hot: _hover.hovered || _tap.pressed
    readonly property bool _canActivate: root.enabled && root.visible && root.interactive && !root.busy
    // a row pressed with the focus on it keeps that focus until it leaves: busy and interactive: !busy flip one after the other
    property bool _keepFocus: false
    readonly property bool _focusable: root.enabled && root.visible && (root._keepFocus || (root.interactive && !root.busy))
    Connections {
        target: root
        function onActiveFocusChanged() { if (!root.activeFocus) root._keepFocus = false }
    }
    readonly property bool  _attentive: root.warning || root.failed
    readonly property color _attention: root.failed ? Theme.error : Theme.warning

    function trigger(): void {
        if (!root._canActivate) return
        root._keepFocus = root.activeFocus
        root.triggered()
    }

    function revealFocusAfterMove(): void {
        _keyboard.reveal(true)
    }

    width: parent ? parent.width : 0
    implicitHeight: rowHeight
    height: implicitHeight
    opacity: (root.enabled || MenuState.powerShown) && (root.interactive || root.busy) ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity { gate: root.motionReady; NumberAnimation { duration: Motion.medium } }

    Accessible.role: root.accessiblePrefix.length > 0
        ? Accessible.RadioButton : Accessible.Button
    Accessible.name: root.accessiblePrefix.length > 0
        ? root.accessiblePrefix + ": " + root.label : root.label
    Accessible.description: root.status
    Accessible.focusable: root._focusable
    Accessible.checkable: root.accessiblePrefix.length > 0
    Accessible.checked: root.accessiblePrefix.length > 0 && root.selected
    Accessible.selected: root.selected
    Accessible.onPressAction: root.trigger()
    KeyboardFocus { id: _keyboard; interactive: root._focusable; listNavigation: true; onActivated: root.trigger() }
    Accessible.onToggleAction: if (root.accessiblePrefix.length > 0 && !root.selected)
        root.trigger()

    HoverHandler {
        id: _hover
        enabled: root._canActivate
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        id: _tap
        enabled: root._canActivate
        onTapped: {
            root.trigger()
        }
    }

    Rectangle {
        readonly property real _topR: Math.max(0, root.topRadius - root.cardInset)
        readonly property real _botR: Math.max(0, root.bottomRadius - root.cardInset)

        x: root.cardInset
        y: root.topRadius > 0 ? root.cardInset : 0
        width:  Math.max(0, root.width - root.cardInset * 2)
        height: Math.max(0, root.height
            - (root.topRadius > 0 ? root.cardInset : 0)
            - (root.bottomRadius > 0 ? root.cardInset : 0))

        topLeftRadius:     _topR
        topRightRadius:    _topR
        bottomLeftRadius:  _botR
        bottomRightRadius: _botR
        antialiasing: _topR > 0 || _botR > 0

        color: root._attentive
            ? Theme.withAlpha(root._attention,
                _tap.pressed ? 0.15 : root._hot ? 0.10 : root.selected ? 0.085 : 0.055)
            : root.selected
                ? Theme.withAlpha(root.accentColor,
                    _tap.pressed ? 0.16 : ShellSettings.highContrast ? 0.14
                        : root._hot ? 0.115
                        : ShellSettings.neutralTheme ? 0.065 : 0.085)
                : root.highlighted
                    ? Theme.withAlpha(root.accentColor, _tap.pressed ? 0.12 : root._hot ? 0.085 : 0.050)
                    : _tap.pressed ? Theme.withAlpha(Theme.text, 0.10)
                        : _hover.hovered ? Theme.withAlpha(Theme.text, 0.055)
                            : "transparent"
        ColorFade on color { gate: root.motionReady }
    }

    RowGlyph {
        id: _glyph
        x: root._pad
        anchors.verticalCenter: parent.verticalCenter
        visible: root.preview === null && !root.flush
        text: root.glyph
        color: root._attentive ? root._attention
            : root.selected || root.highlighted ? root._ink
            : Theme.withAlpha(Theme.subtext, 0.78)
        font.pixelSize: Settings.iconSize + (root.wells ? 3 : 1)
        ColorFade on color { gate: root.motionReady }
    }

    Loader {
        anchors.left: _glyph.left
        anchors.verticalCenter: parent.verticalCenter
        width: _glyph.width
        height: parent.height
        active: root.preview !== null
        sourceComponent: root.preview
        // the component is shared by every row, so it reads its subject off the Loader it lands in
        readonly property var optionValue: root.previewValue
    }

    Column {
        id: _words
        anchors.left: parent.left
        anchors.leftMargin: root.flush ? root._pad : root._pad + Metrics.glyphSlotWidth + root._gap
        anchors.right: _status.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        ShellText {
            width: parent.width
            text: root.label
            elide: Text.ElideRight
            color: root.selected || root.highlighted || root.ample ? Theme.text
                : Theme.withAlpha(Theme.text, root._hot ? 0.92 : 0.76)
            font.family: root.labelFontFamily
            font.pixelSize: root.ample ? Settings.fontAmple : Settings.fontAmpleControl
            font.weight: root.selected ? Font.DemiBold : Font.Normal
            ColorFade on color { gate: root.motionReady }
        }
        ShellText {
            visible: root._described
            width: parent.width
            text: root.description
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 3
            elide: Text.ElideRight
            color: Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
            lineHeight: 1.15
        }
    }

    ShellText {
        id: _status
        anchors.right: _check.left
        anchors.rightMargin: root.selected ? 6 : 0
        MotionBehavior on anchors.rightMargin { gate: root.motionReady; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, Math.max(0, root.width * 0.34))
        horizontalAlignment: Text.AlignRight
        text: root.status
        elide: Text.ElideRight
        color: root._attentive ? root._attention
            : root.selected ? Theme.mix(root._ink, Theme.text, 0.14)
            : root._hot ? Theme.mix(Theme.menuTextDetail, Theme.text, 0.35) : Theme.menuTextDetail
        font.pixelSize: Settings.fontAmpleDetail
        font.weight: root._attentive || root.selected ? Font.Medium : Font.Normal
        ColorFade on color { gate: root.motionReady }
    }

    LatePart {
        id: _action
        wanted: root.action.length > 0
        visible: wanted
        anchors.right: parent.right
        anchors.rightMargin: root._trail
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: ActionChip {
            height: Math.min(Metrics.rowHeightFor(32), root.height - 12)
            label: root.action
            accentColor: root._attentive ? root._attention : root.accentColor
            hovered: root._hot
            pressed: _tap.pressed
        }
    }

    ShellText {
        id: _check
        anchors.right: root.action.length > 0 ? _action.left : parent.right
        anchors.rightMargin: root.action.length > 0 ? 12 : root._trail
        anchors.verticalCenter: parent.verticalCenter
        width: root.selected ? Metrics.glyphSlotWidth : 0
        horizontalAlignment: Text.AlignHCenter
        text: "󰄬"
        color: root._attentive ? root._attention : root._ink
        font.pixelSize: Settings.fontSize
        opacity: root.selected ? 0.90 : 0.0
        MotionBehavior on width { gate: root.motionReady; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
        MotionBehavior on opacity { gate: root.motionReady; NumberAnimation { duration: Motion.fast } }
    }
}
