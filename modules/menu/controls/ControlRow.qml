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
    // on Home it is a tile: filled while it is on, a click anywhere switches it, and its list opens in the tiles' place
    // from an arrow at its end. The page hands this down, with the tile's size
    readonly property bool tile: parent?.tile === true
    readonly property bool _filled: root.tile && root.active
    // what the list is of, where a chevron says too little: a clock for durations
    property string expandGlyph: ""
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
    // a switch ends its row; with none the chevron does, behind the value, its tip on the line the switches end on
    readonly property bool _chevronLast: !root.showSwitch
    // the value is what the row is for, and reads as loud as its title
    property bool   valueLeads:   false
    property bool   expandable:   false
    property bool   expanded:     false
    property bool   passive:      false
    // the value says what a click does, and stands in a button
    property bool   valueIsAction: false
    property int    badgeCount:   0

    rowHovered:     _hover.hovered && !root.tile
    rowPressed:     _tap.pressed && !root.tile
    rowInteractive: root._canTap

    signal activated()
    signal expandToggled()
    signal badgeActivated()

    function restorePickerFocus(picker: Item): void { (root.apart ? _rowFocus : _chevronPart.item?.keys)?.restoreFrom(picker) }

    // a row's name opens its list and only the switch switches: a click meant for the networks cut the connection. With
    // nothing to open, the whole row is the switch, as a row without a list is
    property bool apart: false
    readonly property bool _opens: root.apart && root.expandable

    // off while its popup closes: it looks as it did and takes nothing more
    property bool live: true
    readonly property bool _canTap: root.live && !root.passive && root.enabled && root.visible && root.available
    function _activate(): void {
        if (!_canTap) return
        // animate the knob only on a real user flip, not section-driven re-checks
        if (showSwitch) _switch.item?.armFlipAnimation()
        root.activated()
    }

    // the switch over this tile's list, while the list stands in the tile's place
    function flip(): void { if (root.live && root.available && !root.passive) root.activated() }

    function _press(): void { if (root._opens) root._toggleExpanded(); else root._activate() }

    function _activateBadge(): void {
        if (root._canTap && root.badgeCount > 0) root.badgeActivated()
    }

    function _toggleExpanded(): void {
        if (root._canTap && root.expandable) root.expandToggled()
    }

    function _insideChevron(pos): bool {
        if (!root.expandable || !_chevron.visible) return false
        const x0 = _rightSlot.x + _chevron.x - _chevron.reach
        const x1 = _rightSlot.x + _chevron.x + _chevron.width + _chevron.reach
        return pos.x >= x0 && pos.x <= x1
    }

    function _insideSwitch(pos): bool { return pos.x >= _rightSlot.x + _switch.x - 8 }

    function _insideBadge(pos): bool {
        if (root.badgeCount <= 0 || !_badge.visible) return false
        const mapped = _badge.mapFromItem(root, pos.x, pos.y)
        return mapped.x >= -4 && mapped.x <= _badge.width + 4
            && mapped.y >= -4 && mapped.y <= _badge.height + 4
    }

    // a list of names, such as search results, wants more of them on screen than a page of controls does. In a popup it
    // is a row that only names something: one line, and no square for its icon
    property bool compact: false
    width: !parent ? 0 : root.tile ? parent.tileWidth(root) : parent.width
    // beside a square the words need less air of their own: one line or two, the row is one height
    height: root.tile ? parent.tileHeight : !root.compact
        ? Math.max(Metrics.ampleRowH, Metrics.snap4Up(_textCol.implicitHeight + (root.wells ? 16 : 24)))
        : Math.max(Metrics.rowHeightFor(root.wells ? 40 : 44), Metrics.snap4Up(_textCol.implicitHeight + 16))

    // visibility gates input, but should not change the resting appearance. A row that says why it cannot be used (the
    // hardware switch) stays readable, as Quick Actions and Settings keep theirs; only its switch dims
    readonly property bool _explainsUnavailable: root.enabled && !root.available && root.statusColor.a > 0
    opacity: root.passive || ((root.enabled || MenuState.powerShown) && root.available) || root._explainsUnavailable
        ? 1.0 : Theme.disabledOpacity
    MotionBehavior on opacity {NumberAnimation { duration: Motion.medium } }

    Accessible.role: root.showSwitch && !root.apart ? Accessible.CheckBox
        : root._canTap ? Accessible.Button : Accessible.StaticText
    Accessible.name: root.title
    Accessible.description: root.status.length > 0 && root.valueText.length > 0
        ? root.status + " · " + root.valueText
        : root.status.length > 0 ? root.status : root.valueText
    Accessible.focusable: root._canTap
    Accessible.checkable: root.showSwitch && !root.apart
    Accessible.checked: root.showSwitch && root.active
    Accessible.onPressAction: root._press()
    Accessible.onToggleAction: if (root.showSwitch) root._activate()
    KeyboardFocus {
        id: _rowFocus
        interactive: root._canTap
        radius: root.tile ? Theme.radiusCard : Theme.radiusControl
        ringColor: root._filled ? _well.ink : Theme.accent
        onActivated: root._press()
    }

    HoverHandler { id: _hover; cursorShape: root._canTap ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler {
        id: _tap
        enabled: root._canTap
        // the right button is the arrow, from anywhere on the row
        acceptedButtons: root.expandable ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        onTapped: (eventPoint, button) => {
            if (button === Qt.RightButton) root._toggleExpanded()
            else if (!root._insideChevron(eventPoint.position) && !root._insideBadge(eventPoint.position)) {
                if (root._insideSwitch(eventPoint.position)) root._activate()
                else root._press()
            }
        }
    }

    // behind the icon of a row on Home's icon line, or the whole of a tile
    IconWell {
        id: _well
        visible: root.tile || _iconSlot._square
        x: root.tile ? 0 : _iconSlot.x
        anchors.verticalCenter: parent.verticalCenter
        width: root.tile ? root.width : Metrics.wellSide
        height: root.tile ? root.height : Metrics.wellSide
        radius: root.tile ? Theme.radiusCard : Theme.radiusControl
        lit: root.active
        tint: root.tile ? Theme.accent : root.accentColor
        base: root.tile ? Theme.menuCard : Theme.menuControl
        hovered: root.tile && root._canTap && _hover.hovered && !root._insideChevron(_hover.point.position)
        pressed: root.tile && _tap.pressed && !root._insideChevron(_tap.point.pressPosition)
    }

    Item {
        id: _iconSlot
        anchors.left:           parent.left
        anchors.leftMargin:     root.wells || root.tile ? Metrics.wellPad : Metrics.amplePad
        anchors.verticalCenter: parent.verticalCenter
        readonly property bool _used: root.glyph.length > 0 || root.glyphSource.length > 0
        readonly property bool _square: root.wells && !root.compact && _iconSlot._used
        // beside squares the words keep their line, icon or not
        width: root.tile ? Metrics.snap4(40 * Metrics.typeGain) : root.wells ? Metrics.wellSide : _iconSlot._used ? Metrics.glyphSlotWidth : 0
        height: root.tile ? width : root.wells ? Metrics.wellSide : 18

        Rectangle {
            visible: root.tile
            anchors.fill: parent
            radius: Theme.radiusControl
            antialiasing: true
            color: Theme.withAlpha(root._filled ? _well.ink : Theme.text, root._filled ? 0.13 : 0.055)
            ColorFade on color {}
        }

        ShellText {
            anchors.centerIn: parent
            visible: _appIcon.item?.shown !== true
            text:           root.glyph
            color:          root.active ? (root.tile || _iconSlot._square ? _well.ink : Theme.withAlpha(root._ink, 0.95))
                                        : Theme.withAlpha(Theme.subtext, 0.85)
            font.pixelSize: Settings.iconSize + (root.tile ? 7 : _iconSlot._square ? 6 : root.wells ? 3 : 2)
            ColorFade on color {}
        }
        LatePart {
            id: _appIcon
            wanted: root.glyphSource.length > 0
            anchors.fill: parent
            sourceComponent: Item {
                readonly property bool shown: _app.visible
                ShellIcon {
                    id: _app
                    anchors.centerIn: parent
                    anchors.alignWhenCentered: false
                    side: root.wells ? 20 : 16
                    asynchronous: true
                    visible: root.glyphSource.length > 0 && status === Image.Ready
                    source: root.glyphSource
                }
            }
        }

        LatePart {
            id: _badge
            wanted: root.badgeCount > 0
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter:   parent.top
            anchors.horizontalCenterOffset: -2
            anchors.verticalCenterOffset:    1
            z: 2
            sourceComponent: Rectangle {
                id: _count
                opacity: root.badgeCount > 0 ? 1.0 : 0.0
                scale:   root.badgeCount > 0 ? 1.0 : 0.5
                visible: opacity > 0.01
                transformOrigin: Item.Center
                MotionBehavior on opacity {NumberAnimation { duration: Motion.fast } }
                MotionBehavior on scale   {NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                // whole device pixels at a snapped position: 15px is 18.75 at 1.25 and blurs one side
                readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                width:  Metrics.devicePx(Math.max(height, _badgeTxt.implicitWidth + 7), _dpr)
                height: Metrics.devicePx(Math.max(15, Settings.fontTiny + 4), _dpr)
                radius: height / 2
                transform: PixelSnap { item: _count; dpr: _count._dpr }
                antialiasing: true

                readonly property color _fill: root._filled ? _well.ink : root.accentColor
                color: _badgeMouse.containsMouse ? Theme.mix(_fill, Theme.text, 0.10) : _fill
                ColorFade on color {}

                OutlineBorder {
                    visible: !root.tile
                    radius: _count.radius
                    outlineWidth: 1
                    outlineColor: Theme.blend(Theme.menuCard, root.accentColor, _badgeMouse.containsMouse ? 0.42 : 0.55)
                    ColorFade on outlineColor {}
                }

                ShellText {
                    id: _badgeTxt
                    anchors.centerIn: parent
                    anchors.alignWhenCentered: false
                    text:  root.badgeCount > 99 ? "99+" : root.badgeCount
                    color: root._filled ? _well.color : Theme.background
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
    }

    Column {
        id: _textCol
        anchors.left:           _iconSlot.right
        anchors.leftMargin:     root.wells || root.tile ? Metrics.wellPad : _iconSlot._used ? 10 : 0
        anchors.right:          _rightSlot.left
        anchors.rightMargin:    !root.tile ? Metrics.ampleGap : root.expandable ? _chevron.reach + 4 : 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.tile ? 1 : 3

        ShellText {
            width:          parent.width
            text:           root.title
            color:          root._filled ? _well.ink : Theme.text
            font.pixelSize: Settings.fontAmple
            // a large row's name is as plain as its neighbours': weight is for titles, and a tile's name is one
            font.weight:    root.tile ? Font.DemiBold : Font.Normal
            wrapMode:       root.tile ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
            elide:          root.tile ? Text.ElideRight : Text.ElideNone
            ColorFade on color {}
        }

        ShellText {
            visible:        text.length > 0
            width:          parent.width
            // a tile shows no switch, so it says how that stands
            text:           root.status || (root.tile && root.showSwitch ? (root.active ? "On" : "Off") : "")
            maximumLineCount: root.tile ? 2 : 100
            elide:          root.tile ? Text.ElideRight : Text.ElideNone
            color:          root._filled ? Theme.withAlpha(_well.ink, 0.86) : root.statusColor.a > 0
                ? Theme.withAlpha(Theme.mix(root.statusColor, Theme.text,
                    ShellSettings.highContrast ? 0.22 : 0.10), 0.94)
                // a filled square has said that it is on
                : root.active && !root.wells ? Theme.mix(root._ink, Theme.text, 0.12)
                              : Theme.menuTextDetail
            font.pixelSize: Settings.fontAmpleDetail
            font.weight:    Font.Normal
            wrapMode:       Text.WrapAtWordBoundaryOrAnywhere
            ColorFade on color {}
        }
    }

    Item {
        id: _rightSlot
        anchors.right:          parent.right
        // a tile's arrow keeps the icon's distance from the edges
        anchors.rightMargin:    root.tile ? Metrics.wellPad : root.wells ? Metrics.wellTrail : Metrics.amplePad
        anchors.verticalCenter: parent.verticalCenter
        height: root.height
        readonly property real _chevronW: root.tile ? _chevron.width : !_chevron.visible ? 0 : root._chevronLast ? 16 : _chevron.width + 8
        // the label's own layout, not TextMetrics: distance-field text measures wider than hinted metrics
        readonly property real _valNatural: root.valueIsAction ? _action.item?.natural ?? 0 : Math.ceil(_valText.implicitWidth)
        // the title names the setting and the value only qualifies it, so a long value
        // gives way first: 42 of label inset + 22 of margins + the same 96 label floor
        // SelectRow reserves. Uncapped, the value took its full width and elided the title
        readonly property real _valMax: Math.max(0, root.width - (root.wells ? Metrics.wellTextX + 128 : 160) - _chevronW)
        readonly property real _ctrlW: root.tile ? 0 : root.showSwitch ? 36
            : root.valueText.length === 0 ? 0
            : root.width <= 0 ? _valNatural
            : Math.min(_valNatural, _valMax)
        width: _chevronW + _ctrlW

        LatePart {
            id: _switch
            wanted: root.showSwitch && !root.tile
            visible: !root.tile
            anchors.right:          parent.right
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: ToggleSwitch {
                visible: root.showSwitch
                checked:     root.active
                opacity:     root._explainsUnavailable ? Theme.disabledOpacity : 1.0
                highlighted: _hover.hovered && root._canTap && (!root._opens || root._insideSwitch(_hover.point.position))
                pressed: _tap.pressed && (!root._opens || root._insideSwitch(_tap.point.position))
                accentColor: root.accentColor
                // the row is the list's, so the switch has a stop and a name of its own
                Accessible.ignored: !root.apart
                Accessible.role: Accessible.CheckBox
                Accessible.name: root.title
                Accessible.focusable: root.apart && root._canTap
                Accessible.checkable: true
                Accessible.checked: root.active
                Accessible.onPressAction: root._activate()
                Accessible.onToggleAction: root._activate()
                KeyboardFocus { interactive: root.apart && root._canTap; radius: Theme.radiusField; onActivated: root._activate() }
            }
        }

        ShellText {
            id: _valText
            visible: !root.tile && !root.showSwitch && !root.valueIsAction && root.valueText.length > 0
            anchors.right:          parent.right
            anchors.rightMargin:    _rightSlot._chevronW
            anchors.verticalCenter: parent.verticalCenter
            width:          _rightSlot._ctrlW
            horizontalAlignment: Text.AlignRight
            elide:          Text.ElideRight
            text:           root.valueText
            color:          root.active
                                ? Theme.mix(root._ink, Theme.text, 0.18)
                                : Theme.withAlpha(Theme.text, root.valueLeads ? 0.92 : 0.60)
            font.pixelSize: root.valueLeads ? Settings.fontSize + 8 : Settings.fontAmpleControl
            font.weight:    root.valueLeads ? Font.DemiBold : Font.Medium
            ColorFade on color {}
        }

        LatePart {
            id: _action
            wanted: root.valueIsAction
            visible: !root.tile && !root.showSwitch && root.valueIsAction && root.valueText.length > 0
            anchors.right: parent.right
            anchors.rightMargin: _rightSlot._chevronW
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: ActionChip {
                width: _rightSlot._ctrlW
                height: Math.min(Metrics.rowHeightFor(32), _rightSlot.height - 12)
                label: root.valueText
                accentColor: root.accentColor
                hovered: _hover.hovered && root._canTap
                pressed: _tap.pressed
            }
        }

        // MouseArea (not TapHandler) so it doesn't fire the row body tap too
        Item {
            id: _chevron
            visible: root.expandable
            width:  !root.expandable ? 0 : root.tile ? Metrics.snap4(20 * Metrics.typeGain) : 24
            height: parent.height
            readonly property int reach: root.tile ? Metrics.wellPad : 4
            x: root.tile ? 0 : root._chevronLast ? parent.width - width + 8 : parent.width - _rightSlot._ctrlW - 8 - width

            LatePart {
                id: _chevronPart
                wanted: root.expandable
                anchors.fill: parent
                sourceComponent: Item {
                    readonly property KeyboardFocus keys: _expandFocus

                    // a target of its own beside the switch, which shows under the pointer. On a tile it is the tile's own end,
                    // behind a line: a square there was a box in the box
                    Rectangle {
                        id: _chevFill
                        visible: root.tile || root.wells && !root._chevronLast
                        anchors.centerIn: parent
                        width: root.tile ? parent.width + 2 * _chevron.reach : Metrics.rowHeightFor(32)
                        height: root.tile ? parent.height : width
                        radius: root.tile ? 0 : Theme.capsuleRadius(width)
                        topRightRadius: root.tile ? Theme.radiusCard : radius
                        bottomRightRadius: topRightRadius
                        antialiasing: true
                        color: Theme.withAlpha(root._filled ? _well.ink : Theme.text, _chevTap.pressed ? 0.14 : _chevHover.hovered ? 0.085 : 0)
                        ColorFade on color {}
                        Hairline {
                            visible: root.tile
                            vertical: true
                            taper: height / 3
                            anchors.verticalCenter: parent.verticalCenter
                            height: Math.round(parent.height * 0.62)
                            color: Theme.withAlpha(root._filled ? _well.ink : Theme.text, root._filled ? 0.26 : 0.14)
                        }
                    }
                    ShellText {
                        anchors.centerIn: parent
                        // towards what it opens, under the pointer
                        anchors.horizontalCenterOffset: root.tile && _chevHover.hovered ? 2 : 0
                        MotionBehavior on anchors.horizontalCenterOffset { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                        text: root.expandGlyph || "󰅀"
                        color: root._filled ? _well.ink : _chevHover.hovered ? Theme.text
                             : root.expanded && root.expandGlyph.length > 0 ? Theme.accentInk
                             : root.expanded ? Theme.menuTextDetail : Theme.menuTextQuiet
                        font.pixelSize: root.expandGlyph.length > 0 ? Settings.iconSize + 2 : Settings.fontSize + (root.tile ? 3 : 0)
                        rotation: root.tile ? -90 : root.expanded && root.expandGlyph.length === 0 ? 180 : 0
                        transformOrigin: Item.Center
                        MotionBehavior on rotation {NumberAnimation { duration: Motion.medium; easing.type: Easing.OutCubic } }
                        ColorFade on color {}
                    }

                    MouseArea {
                        id: _chevTap
                        // lit wherever a click on it lands
                        HoverHandler { id: _chevHover; enabled: root._canTap && root.expandable; cursorShape: Qt.PointingHandCursor }
                        anchors.fill: parent
                        anchors.leftMargin: -_chevron.reach
                        anchors.rightMargin: -_chevron.reach
                        enabled: root._canTap && root.expandable
                        cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.Button
                        Accessible.name: (root.expanded ? "Hide " : "Show ") + root.title + " options"
                        // the row itself does the same
                        Accessible.ignored: root.apart
                        Accessible.focusable: enabled && !root.apart
                        Accessible.onPressAction: root._toggleExpanded()
                        KeyboardFocus {
                            id: _expandFocus
                            interactive: !root.apart
                            ringSize: Metrics.rowHeightFor(28)
                            ringColor: root._filled ? _well.ink : Theme.accent
                            onActivated: root._toggleExpanded()
                        }
                        onClicked: {
                            root._toggleExpanded()
                        }
                    }
                }
            }
        }
    }
}
