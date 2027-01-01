pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../config"
import "../../services"
import "../common"

Item {
    id: root

    readonly property bool active: MenuState.settingsActive
    readonly property bool compact: width < 132

    signal currentPageRetapped()
    // the right arrow goes into the page
    signal pageRequested()

    // a list read at a glance: a row the pointer finds, a name as large as a setting's, a clear gap between groups
    readonly property int _rowH:     Metrics.rowHeightFor(40)
    readonly property int _rowGap:   2
    readonly property int _captionH: Metrics.rowHeightFor(20)
    // a group stands under its name; a screen too low for those keeps the gaps alone, and every page in view
    readonly property bool _captioned: root.height >= root._heightWith(14 + root._captionH + 4, root._captionH + 8)
    readonly property int _firstGap: root._captioned ? root._captionH + 8 : 0
    readonly property int _groupGap: root._captioned ? 14 + root._captionH + 4 : 16
    readonly property int _navBottom: 12
    readonly property int _side: 12
    // the Overview page sits at the foot with the version under its name, apart from the pages that change something
    readonly property int _footH: Metrics.rowHeightFor(52)
    readonly property int _footIndex: root._pages.length - 1
    readonly property real _footY: Math.max((root._pages[root._footIndex]?.y ?? 0) + root._groupGap,
        root.height - root._navBottom - root._footH - _nav.listTop)

    function _heightWith(groupGap: int, firstGap: int): int {
        const groups = MenuState.settingsTree, count = MenuState.flatSections.length
        return _nav.listTop + firstGap + (count - 1) * root._rowH + (count - groups.length - 1) * root._rowGap
            + groups.length * groupGap + root._footH + root._navBottom
    }
    // every page in the order shown, with the space above it
    readonly property var _pages: {
        const out = []
        let y = root._firstGap
        for (const group of MenuState.settingsTree) {
            const leaves = group.children || [group]
            for (let i = 0; i < leaves.length; i++) {
                if (out.length > 0) y += i === 0 ? root._groupGap : root._rowGap
                out.push({ section: leaves[i].section, label: leaves[i].label, glyph: leaves[i].glyph ?? "", y: y,
                    caption: i === 0 ? group.caption ?? group.label : "" })
                y += root._rowH
            }
        }
        return out
    }
    readonly property bool _searching: MenuState.settingsSearching
    readonly property int _activeIndex: root._pages.findIndex(page => page.section === MenuState.settingsSection)

    implicitHeight: _nav.listTop + (root._pages[root._footIndex]?.y ?? 0) + root._groupGap + root._footH + root._navBottom

    // between two rows while the selection glides from one to the other
    function _slotTop(slot: real): real {
        const s = Math.max(0, Math.min(root._footIndex, slot))
        const a = root._rowTop(Math.floor(s))
        return a + (root._rowTop(Math.ceil(s)) - a) * (s - Math.floor(s))
    }
    function _rowTop(index: int): real {
        return index === root._footIndex ? root._footY : root._pages[index].y
    }
    function _slotHeight(slot: real): real {
        return root._rowH + (root._footH - root._rowH) * Math.max(0, Math.min(1, slot - root._footIndex + 1))
    }

    function _revealSelection(): void {
        if (!root.active || root._activeIndex < 0) return
        const y = _nav.listTop + root._rowTop(root._activeIndex)
        _nav.reveal(y, y + root._slotHeight(root._activeIndex))
    }

    // the last thing to choose a page was the pointer: the ring waits until a key moves the focus
    property bool _clicked: false
    function _pick(section: string): void {
        const retapped = MenuState.settingsSection === section
        MenuState.setSettingsSection(section)
        if (retapped) root.currentPageRetapped()
    }

    function focusCurrentSection(): void {
        const row = _rows.itemAt(Math.max(0, root._activeIndex))
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
        root._revealSelection()
    }

    Component.onCompleted: _settle.restart()
    onActiveChanged: root.active ? _settle.restart() : _settle.stop()
    on_ActiveIndexChanged: {
        _settle.restart()
        // a keybind that names another page takes the ring along; a click takes the focus, and shows no ring
        if (!root._pages.some((page, i) => _rows.itemAt(i)?.activeFocus)) return
        const clicked = root._clicked
        root.focusCurrentSection()
        root._clicked = clicked
    }
    // the outer panel resizes over several frames: reveal once it rests
    Timer {
        id: _settle
        interval: ShellSettings.reduceMotion ? 0 : 50
        onTriggered: root._revealSelection()
    }

    NavDrawerScroll {
        id: _nav
        anchors.fill: parent
        title: ""
        headTop: 16
        headHeight: Metrics.rowHeightFor(40)
        contentHeight: Math.max(root.implicitHeight, root.height)
        onViewportResized: if (root.active) _settle.restart()

        Rectangle {
            id: _field
            x: root._side
            y: _nav.headTop
            width: parent.width - root._side * 2
            height: _nav.headHeight
            radius: Theme.radiusInline
            antialiasing: true
            color: Theme.menuControl
            readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
            transform: PixelSnap { item: _field; dpr: _field._dpr }
            // a fill like the rows', and a line only while it is typed in
            OutlineBorder {
                radius: _field.radius
                outlineWidth: 1
                outlineColor: _input.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha)
                    : ShellSettings.highContrast ? Theme.menuControlLine : "transparent"
                ColorFade on outlineColor {}
            }
            HoverHandler { cursorShape: Qt.IBeamCursor }
            TapHandler { onTapped: { _input.forceActiveFocus(); MenuState.settingsResultsReturned() } }
            ShellText {
                id: _fieldGlyph
                x: 12
                width: Metrics.iconCellFor(font.pixelSize)
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍉"
                color: _input.activeFocus ? Theme.accentInk : Theme.menuTextDetail
                font.pixelSize: Settings.fontSize + 4
                ColorFade on color {}
            }
            ShellTextInput {
                id: _input
                anchors.left: _fieldGlyph.right
                anchors.leftMargin: 12
                anchors.right: text.length > 0 ? _clear.left : parent.right
                anchors.rightMargin: text.length > 0 ? 0 : 8
                anchors.verticalCenter: parent.verticalCenter
                enabled: root.active
                font.pixelSize: Settings.fontSize + 2
                maximumLength: 256
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                placeholder: "Search"
                revealTarget: _field
                Accessible.name: "Search settings"
                Accessible.description: "By name or an everyday word (Ctrl+F)"
                onTextChanged: MenuState.settingsQuery = text
                // a click in the text: the words left there from a result bring the others back
                PointHandler { onActiveChanged: if (active) MenuState.settingsResultsReturned() }
                // dim while they are not what the page shows
                color: activeFocus || root._searching ? Theme.text : Theme.menuTextDetail
                onAccepted: {
                    if (root._searching) MenuState.settingsResultsRequested(true)
                    else MenuState.settingsResultsReturned()
                }
                Keys.onDownPressed: event => {
                    event.accepted = true
                    if (text.trim().length > 0 || root._searching) {
                        MenuState.settingsResultsReturned()
                        MenuState.settingsResultsRequested(false)
                    }
                    else root.focusCurrentSection()
                }
                Keys.onEscapePressed: event => {
                    event.accepted = text.length > 0
                    text = ""
                }
            }
            IconButton {
                id: _clear
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                visible: _input.text.length > 0
                buttonSize: Metrics.rowHeightFor(32)
                glyph: "󰅖"
                accessibleName: "Clear settings query"
                onTriggered: { _input.text = ""; _input.forceActiveFocus() }
            }
            Connections {
                target: MenuState
                function onSettingsQueryChanged() {
                    if (_input.text !== MenuState.settingsQuery) _input.text = MenuState.settingsQuery
                }
                function onSettingsFieldRequested(typed) {
                    if (!root.active) return
                    _input.forceActiveFocus(Qt.TabFocusReason)
                    if (typed.length > 0) {
                        _input.text = typed
                        _input.cursorPosition = typed.length
                    } else {
                        _input.selectAll()
                    }
                    MenuState.settingsResultsReturned()
                }
            }
        }

        Divider {
            x: root._side + 8
            y: _nav.listTop + root._footY - 8
            width: parent.width - 2 * x
        }

        Item {
            id: _list
            x: root._side
            y: _nav.listTop
            width: parent.width - root._side * 2

            RailSelection {
                id: _selection
                width: _list.width
                index: root._activeIndex
                rowHeight: root._slotHeight(_selection.slot)
                rowTop: root._slotTop(_selection.slot)
                // the results on the page are from every page
                shown: root.active && !root._searching
            }

            Repeater {
                model: root._captioned ? root._pages.filter(page => page.caption.length > 0) : []
                delegate: ShellText {
                    required property var modelData
                    x: 12
                    y: modelData.y - root._captionH - 4
                    width: _list.width - 2 * x
                    height: root._captionH
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.caption
                    elide: Text.ElideRight
                    color: Theme.menuTextQuiet
                    font.pixelSize: Settings.fontSize
                }
            }
            Repeater {
                id: _rows
                model: root._pages

                delegate: Rectangle {
                    id: _row

                    required property var modelData
                    required property int index
                    objectName: "settings-section"
                    readonly property bool foot: index === root._footIndex
                    readonly property bool active: MenuState.settingsSection === modelData.section && !root._searching
                    y: root._rowTop(index)
                    width: _list.width
                    height: _row.foot ? root._footH : root._rowH
                    enabled: root.active
                    radius: Theme.radiusInline
                    antialiasing: true
                    // the gliding selection underneath carries the resting fill and outline
                    color: _row.active
                        ? Theme.withAlpha(Theme.text, _tap.pressed ? 0.06 : _hover.hovered ? 0.03 : 0)
                        : _tap.pressed ? Theme.withAlpha(Theme.text, 0.10)
                        : _hover.hovered ? Theme.withAlpha(Theme.text, 0.042) : "transparent"
                    ColorFade on color {}

                    Accessible.role: Accessible.PageTab
                    Accessible.name: _row.modelData.label
                    Accessible.description: _version.visible ? _version.text : ""
                    Accessible.focusable: true
                    Accessible.selected: _row.active
                    Accessible.onPressAction: root._pick(_row.modelData.section)
                    KeyboardFocus { listNavigation: true; ringShown: !root._clicked; onActivated: root._pick(_row.modelData.section) }
                    onActiveFocusChanged: if (_row.activeFocus) root._clicked = false
                    Keys.onLeftPressed: event => event.accepted = true
                    Keys.onRightPressed: event => { event.accepted = true; root.pageRequested() }

                    HoverHandler { id: _hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        id: _tap
                        onTapped: { root._clicked = true; root._pick(_row.modelData.section) }
                        // a turn after the release, which picks the page first
                        onPressedChanged: {
                            if (_tap.pressed) MenuState.settingsPagePressed(_row.modelData.section)
                            else Qt.callLater(() => MenuState.settingsPagePressed(""))
                        }
                    }

                    ShellText {
                        id: _glyph
                        visible: !root.compact
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: Metrics.iconCellFor(font.pixelSize)
                        horizontalAlignment: Text.AlignHCenter
                        text: _row.modelData.glyph
                        color: _row.active
                            ? Theme.mix(Theme.accentInk, Theme.text, 0.10)
                            : Theme.withAlpha(Theme.subtext, _hover.hovered ? 1.0 : 0.88)
                        font.pixelSize: Settings.fontSize + 4
                        ColorFade on color {}
                    }

                    ShellText {
                        id: _version
                        visible: _row.foot && text.length > 0
                        anchors.left: _label.left
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.top: _label.bottom
                        anchors.topMargin: 1
                        text: ShellUpdate.pending ? "Update ready" : ShellUpdate.versionLabel
                        elide: Text.ElideRight
                        color: ShellUpdate.pending ? Theme.accentInk : Theme.menuTextDetail
                        font.pixelSize: Settings.fontSize
                    }

                    ShellText {
                        id: _label
                        anchors.left: !root.compact ? _glyph.right : parent.left
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: _version.visible ? -Math.round(_version.height / 2) : 0
                        text: _row.modelData.label
                        elide: Text.ElideRight
                        color: _row.active ? Theme.text
                            : Theme.withAlpha(Theme.mix(Theme.subtext, Theme.text, 0.30), _hover.hovered ? 1.0 : 0.94)
                        font.pixelSize: Settings.fontSize + 2
                        font.weight: _row.active ? Font.DemiBold : Font.Normal
                        ColorFade on color {}
                    }
                }
            }
        }
    }
}
