import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

MenuRow {
    id: root

    property string title:       ""
    property string status:      ""
    property string valueText:   ""
    // its list opens in a place of its own, not under it: the chevron points across
    property bool opensBeside: false
    // an app's own icon in place of the glyph, which stays up while it loads or if it cannot
    property string glyphSource: ""
    property color  accentColor: Theme.accent
    // the tint as a word or a glyph: fills and rings keep accentColor
    readonly property color _ink: Theme.inkFor(root.accentColor)
    // transparent follows the normal active/inactive hierarchy. A semantic colour lets a failure remain recognisable even when the control is off
    property color  statusColor: "transparent"
    property bool   active:       false
    property bool   available:    true
    property bool   showSwitch:   false
    // keeps the switch's width with no switch, so this row's chevron lines up with its neighbours'
    property bool   reserveSwitchSlot: false
    // the chevron behind the value, its slot kept without one, as on the System card's rows
    property bool   chevronLast:  false
    // the value is what the row is for, and reads as loud as its title
    property bool   valueLeads:   false
    property bool   expandable:   false
    property bool   expanded:     false
    property bool   passive:      false
    property bool   valueIsAction: false
    property int    badgeCount:   0

    rowHovered:     _hover.hovered
    rowPressed:     _tap.pressed
    rowInteractive: root._canTap

    signal activated()
    signal expandToggled()
    signal badgeActivated()

    function restorePickerFocus(picker: Item): void { (root._apart ? _rowFocus : _expandFocus).restoreFrom(picker) }

    // beside its list, a row's name opens it and only the switch switches: a click meant for the networks cut the
    // connection. With nothing to open, the whole row is the switch, as a row without a list is
    readonly property bool _apart: root.opensBeside && root.showSwitch
    readonly property bool _opens: root._apart && root.expandable

    readonly property bool _canTap: !root.passive && root.enabled && root.visible && root.available
    function _activate(): void {
        if (!_canTap) return
        // animate the knob only on a real user flip, not section-driven re-checks
        if (showSwitch) _switch.armFlipAnimation()
        root.activated()
    }

    function _press(): void { if (root._opens) root._toggleExpanded(); else root._activate() }

    function _activateBadge(): void {
        if (root._canTap && root.badgeCount > 0) root.badgeActivated()
    }

    function _toggleExpanded(): void {
        if (root._canTap && root.expandable) root.expandToggled()
    }

    function _insideChevron(pos): bool {
        if (!root.expandable || !_chevron.visible) return false
        const x0 = _rightSlot.x + _chevron.x - 4
        const x1 = _rightSlot.x + _chevron.x + _chevron.width + 4
        return pos.x >= x0 && pos.x <= x1
    }

    function _insideSwitch(pos): bool { return pos.x >= _rightSlot.x + _switch.x - 8 }

    function _insideBadge(pos): bool {
        if (root.badgeCount <= 0 || !_badge.visible) return false
        const mapped = _badge.mapFromItem(root, pos.x, pos.y)
        return mapped.x >= -4 && mapped.x <= _badge.width + 4
            && mapped.y >= -4 && mapped.y <= _badge.height + 4
    }

    // a list of names, such as search results, wants more of them on screen than a page of controls does
    property bool compact: false
    // a column of these shares out what room it has left over
    property real extraHeight: 0
    height: root.naturalHeight + root.extraHeight
    // beside a square the words need less air of their own: one line or two, the row is one height
    readonly property real naturalHeight: root.ample && !root.compact
        ? Math.max(Metrics.ampleRowH, Metrics.snap4Up(_textCol.implicitHeight + (root.wells ? 16 : 24)))
        : Math.max(Metrics.rowHeightFor(root.compact ? (root.ample ? 44 : 36) : 48), Metrics.snap4Up(_textCol.implicitHeight + 16))

    // visibility gates input, but should not change the resting appearance. A row that says why it cannot be used (the
    // hardware switch) stays readable, as Quick Actions and Settings keep theirs; only its switch dims
    readonly property bool _explainsUnavailable: root.enabled && !root.available && root.statusColor.a > 0
    opacity: root.passive || ((root.enabled || MenuState.powerShown) && root.available) || root._explainsUnavailable
        ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity {NumberAnimation { duration: Motion.medium } }

    Accessible.role: root.showSwitch && !root._apart ? Accessible.CheckBox
        : root._canTap ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.title
    Accessible.description: root.status.length > 0 && root.valueText.length > 0
        ? root.status + " · " + root.valueText
        : root.status.length > 0 ? root.status : root.valueText
    Accessible.focusable: root._canTap
    Accessible.checkable: root.showSwitch && !root._apart
    Accessible.checked: root.showSwitch && root.active
    Accessible.onPressAction: root._press()
    Accessible.onToggleAction: if (root.showSwitch) root._activate()
    KeyboardFocus { id: _rowFocus; interactive: root._canTap; onActivated: root._press() }

    HoverHandler { id: _hover; cursorShape: root._canTap ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler {
        id: _tap
        enabled: root._canTap
        onTapped: (eventPoint) => {
            if (!root._insideChevron(eventPoint.position) && !root._insideBadge(eventPoint.position)) {
                if (root._insideSwitch(eventPoint.position)) root._activate()
                else root._press()
            }
        }
    }

    Item {
        id: _iconSlot
        anchors.left:           parent.left
        anchors.leftMargin:     root.wells ? Metrics.wellPad : root.ample ? Metrics.amplePad : 14
        anchors.verticalCenter: parent.verticalCenter
        readonly property bool _used: root.glyph.length > 0 || root.glyphSource.length > 0
        width: !_iconSlot._used ? 0 : root.wells ? Metrics.wellSide : Metrics.glyphSlotWidth
        height: root.wells ? Metrics.wellSide : 18

        IconWell {
            id: _well
            visible: root.wells && _iconSlot._used
            lit: root.active
            tint: root.accentColor
        }

        ShellText {
            anchors.centerIn: parent
            visible: !_appIcon.visible
            text:           root.glyph
            color:          root.active ? (root.wells ? _well.ink : Theme.withAlpha(root._ink, 0.95))
                                        : Theme.withAlpha(Theme.subtext, 0.85)
            font.pixelSize: Settings.iconSize + (root.wells ? 6 : 2)
            ColorFade on color {}
        }
        ShellIcon {
            id: _appIcon
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            side: 16
            asynchronous: true
            visible: root.glyphSource.length > 0 && status === Image.Ready
            source: root.glyphSource
        }

        Rectangle {
            id: _badge
            opacity: root.badgeCount > 0 ? 1.0 : 0.0
            scale:   root.badgeCount > 0 ? 1.0 : 0.5
            visible: opacity > 0.01
            transformOrigin: Item.Center
            MotionBehavior on opacity {NumberAnimation { duration: Motion.fast } }
            MotionBehavior on scale   {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter:   parent.top
            anchors.horizontalCenterOffset: -2
            anchors.verticalCenterOffset:    1
            // whole device pixels at a snapped position: 15px is 18.75 at 1.25 and blurs one side
            readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
            width:  Metrics.devicePx(Math.max(height, _badgeTxt.implicitWidth + 7), _dpr)
            height: Metrics.devicePx(Math.max(15, Settings.fontTiny + 4), _dpr)
            radius: height / 2
            transform: PixelSnap { item: _badge; dpr: _badge._dpr }
            antialiasing: true
            z: 2

            color: (_badgeMouse.containsMouse)
                ? Theme.mix(root.accentColor, Theme.text, 0.10)
                : root.accentColor
            ColorFade on color {}

            OutlineBorder {
                radius: _badge.radius
                outlineWidth: 1
                outlineColor: Theme.blend(Theme.menuCard, root.accentColor, _badgeMouse.containsMouse ? 0.42 : 0.55)
                ColorFade on outlineColor {}
            }

            ShellText {
                id: _badgeTxt
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                text:  root.badgeCount > 99 ? "99+" : root.badgeCount
                color: Theme.background
                font.pixelSize: Settings.fontTiny
                font.weight: Font.Bold
            }

            MouseArea {
                id: _badgeMouse
                enabled: root._canTap && root.badgeCount > 0
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: root.badgeCount === 1
                    ? "1 missed notification" : root.badgeCount + " missed notifications"
                Accessible.focusable: enabled
                Accessible.onPressAction: root._activateBadge()
                KeyboardFocus { onActivated: root._activateBadge() }
                onClicked: {
                    root._activateBadge()
                }
            }
        }
    }

    Column {
        id: _textCol
        anchors.left:           _iconSlot.right
        anchors.leftMargin:     !_iconSlot._used ? 0 : root.wells ? Metrics.wellPad : 10
        anchors.right:          _rightSlot.left
        anchors.rightMargin:    root.ample ? Metrics.ampleGap : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.ample ? 3 : 1

        ShellText {
            width:          parent.width
            text:           root.title
            color:          root.active || root.ample ? Theme.text : Theme.withAlpha(Theme.text, 0.85)
            font.pixelSize: root.ample ? Settings.fontAmple : Settings.fontSize
            // a large row's name is as plain as its neighbours': weight is for titles
            font.weight:    root.ample ? Font.Normal : Font.DemiBold
            wrapMode:       Text.WrapAtWordBoundaryOrAnywhere
            ColorFade on color {}
        }

        ShellText {
            visible:        root.status.length > 0
            width:          parent.width
            text:           root.status
            color:          root.statusColor.a > 0
                ? Theme.withAlpha(Theme.mix(root.statusColor, Theme.text,
                    ShellSettings.highContrast ? 0.22 : 0.10), 0.94)
                // a filled square has said that it is on
                : root.active && !root.wells ? Theme.mix(root._ink, Theme.text, 0.12)
                              : Theme.menuTextDetail
            font.pixelSize: root.ample ? Settings.fontAmpleDetail : Settings.fontCaption
            font.weight:    root.ample ? Font.Normal : Font.Medium
            wrapMode:       Text.WrapAtWordBoundaryOrAnywhere
            ColorFade on color {}
        }
    }

    Item {
        id: _rightSlot
        anchors.right:          parent.right
        anchors.rightMargin:    root.wells ? Metrics.wellTrail : root.ample ? Metrics.amplePad : 12
        anchors.verticalCenter: parent.verticalCenter
        height: root.height
        readonly property real _chevronW: root.chevronLast ? 20 : _chevron.visible ? _chevron.width + 8 : 0
        // the label's own layout, not TextMetrics: distance-field text measures wider than hinted metrics
        readonly property real _valNatural: Math.ceil(_valText.implicitWidth)
        // the title names the setting and the value only qualifies it, so a long value
        // gives way first: 42 of label inset + 22 of margins + the same 96 label floor
        // SelectRow reserves. Uncapped, the value took its full width and elided the title
        readonly property real _valMax: Math.max(0, root.width - 160 - _chevronW)
        readonly property real _ctrlW: root.showSwitch || root.reserveSwitchSlot ? 36
            : root.valueText.length === 0 ? 0
            : root.width <= 0 ? _valNatural
            : Math.min(_valNatural, _valMax)
        width: _chevronW + _ctrlW

        ToggleSwitch {
            id: _switch
            visible: root.showSwitch
            anchors.right:          parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked:     root.active
            opacity:     root._explainsUnavailable ? Theme.disabledOpacity : 1.0
            highlighted: _hover.hovered && root._canTap && (!root._opens || root._insideSwitch(_hover.point.position))
            pressed: _tap.pressed && (!root._opens || root._insideSwitch(_tap.point.position))
            accentColor: root.accentColor
            // the row is the list's, so the switch has a stop and a name of its own
            Accessible.ignored: !root._apart
            Accessible.role: Accessible.CheckBox
            Accessible.name: root.title
            Accessible.focusable: root._apart && root._canTap
            Accessible.checkable: true
            Accessible.checked: root.active
            Accessible.onPressAction: root._activate()
            Accessible.onToggleAction: root._activate()
            KeyboardFocus { interactive: root._apart && root._canTap; radius: Theme.radiusField; onActivated: root._activate() }
        }

        ShellText {
            id: _valText
            visible: !root.showSwitch && root.valueText.length > 0
            anchors.right:          parent.right
            anchors.rightMargin:    root.chevronLast ? 20 : 0
            anchors.verticalCenter: parent.verticalCenter
            width:          _rightSlot._ctrlW
            horizontalAlignment: Text.AlignRight
            elide:          Text.ElideRight
            text:           root.valueText
            color:          (root.active || (root.valueIsAction && root._canTap))
                                ? Theme.mix(root._ink, Theme.text, 0.18)
                                : Theme.withAlpha(Theme.text, root.valueLeads ? 0.92 : 0.60)
            font.pixelSize: root.ample ? Settings.fontAmpleControl : root.valueLeads ? Settings.fontSize : Settings.fontLabel
            font.weight:    root.valueLeads ? Font.DemiBold : Font.Medium
            ColorFade on color {}
        }

        // MouseArea (not TapHandler) so it doesn't fire the row body tap too
        Item {
            id: _chevron
            visible: root.expandable
            width:  !root.expandable ? 0 : root.chevronLast ? 20 : 24
            height: parent.height
            readonly property bool _beside: !root.chevronLast && (root.showSwitch || root.reserveSwitchSlot || root.valueText.length > 0)
            anchors.right: _beside ? undefined : parent.right
            x: _beside
                ? parent.width - _rightSlot._ctrlW - 8 - width
                : 0

            ShellText {
                anchors.centerIn: parent
                text: "󰅀"
                color: (_chevHover.hovered) ? Theme.text
                     : root.expanded && root.opensBeside ? Theme.accentInk
                     : root.expanded ? Theme.menuTextDetail : Theme.menuTextQuiet
                font.pixelSize: Settings.fontSize
                rotation: root.opensBeside ? -90 : root.expanded ? 180 : 0
                transformOrigin: Item.Center
                MotionBehavior on rotation {NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
                ColorFade on color {}
            }

            HoverHandler { id: _chevHover; enabled: root._canTap && root.expandable; cursorShape: Qt.PointingHandCursor }
            MouseArea {
                anchors.fill: parent
                anchors.leftMargin: -4
                anchors.rightMargin: -4
                enabled: root._canTap && root.expandable
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: (root.expanded ? "Hide " : "Show ") + root.title + " options"
                // the row itself does the same
                Accessible.ignored: root._apart
                Accessible.focusable: enabled && !root._apart
                Accessible.onPressAction: root._toggleExpanded()
                KeyboardFocus { id: _expandFocus; interactive: !root._apart; ringSize: Metrics.rowHeightFor(28); onActivated: root._toggleExpanded() }
                onClicked: {
                    root._toggleExpanded()
                }
            }
        }
    }
}
