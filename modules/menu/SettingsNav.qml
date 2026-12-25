pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"

Item {
    id: root

    property bool powerOpen: false
    property bool overlay: false
    readonly property bool active: MenuState.settingsActive && !powerOpen
    readonly property bool compact: width < 132

    signal currentPageRetapped()
    signal dismissRequested()
    // the left arrow from a docked list goes back to the rail, as the right one came in
    signal railRequested()
    function backToRail(): bool {
        if (root.overlay) return false
        root.railRequested()
        return true
    }

    readonly property int _rowH:     Metrics.rowHeightFor(28)
    readonly property int _rowGap:   2
    readonly property int _groupGap: 10
    readonly property int _navBottom: 8

    // every page in the order shown, with the space above it: a group is told by the gap before it
    readonly property var _pages: {
        const out = []
        let y = 0
        for (const group of MenuState.settingsTree) {
            const leaves = group.children || [group]
            for (let i = 0; i < leaves.length; i++) {
                if (out.length > 0) y += i === 0 ? root._groupGap : root._rowGap
                out.push({ section: leaves[i].section, label: leaves[i].label, glyph: leaves[i].glyph ?? "", y: y })
                y += root._rowH
            }
        }
        return out
    }
    readonly property int _activeIndex: root._pages.findIndex(page => page.section === MenuState.settingsSection)

    implicitHeight: _nav.listTop + (root._pages[root._pages.length - 1]?.y ?? 0) + root._rowH + root._navBottom

    // between two rows while the selection glides from one to the other
    function _slotTop(slot: real): real {
        const s = Math.max(0, Math.min(root._pages.length - 1, slot))
        const a = root._pages[Math.floor(s)].y
        return a + (root._pages[Math.ceil(s)].y - a) * (s - Math.floor(s))
    }

    function _revealSelection(): void {
        if (!root.active || root._activeIndex < 0) return
        const y = _nav.listTop + root._pages[root._activeIndex].y
        _nav.reveal(y, y + root._rowH)
    }

    function _pick(section: string): void {
        const retapped = MenuState.settingsSection === section
        MenuState.setSettingsSection(section)
        if (retapped) root.currentPageRetapped()
        if (root.overlay) root.dismissRequested()
    }

    function focusCurrentSection(): void {
        const row = _rows.itemAt(Math.max(0, root._activeIndex))
        if (row) row.forceActiveFocus(Qt.TabFocusReason)
        root._revealSelection()
    }

    Component.onCompleted: _settle.restart()
    onActiveChanged: root.active ? _settle.restart() : _settle.stop()
    on_ActiveIndexChanged: _settle.restart()
    // the outer panel resizes over several frames: reveal once it rests
    Timer {
        id: _settle
        interval: ShellSettings.reduceMotion ? 0 : 50
        onTriggered: root._revealSelection()
    }

    NavDrawerScroll {
        id: _nav
        anchors.fill: parent
        title: "Settings"
        closeLabel: root.overlay ? "Close settings sections" : ""
        onCloseRequested: root.dismissRequested()
        contentHeight: root.implicitHeight
        onViewportResized: if (root.active) _settle.restart()

        Item {
            id: _list
            x: 6
            y: _nav.listTop
            width: parent.width - 12

            RailSelection {
                id: _selection
                width: _list.width
                index: root._activeIndex
                rowHeight: root._rowH
                rowTop: root._slotTop(_selection.slot)
                shown: root.active
            }

            Repeater {
                id: _rows
                model: root._pages

                delegate: Rectangle {
                    id: _row

                    required property var modelData
                    objectName: "settings-section"
                    readonly property bool active: MenuState.settingsSection === modelData.section
                    readonly property bool showDot: ShellSettings.modifiedSections[modelData.section] === true
                    y: modelData.y
                    width: _list.width
                    height: root._rowH
                    enabled: root.active
                    radius: Theme.radiusInline
                    antialiasing: true
                    // the gliding selection underneath carries the resting fill and outline
                    color: _row.active
                        ? Theme.withAlpha(Theme.accent, _tap.pressed ? 0.09 : _hover.hovered ? 0.04 : 0)
                        : _tap.pressed ? Theme.withAlpha(Theme.accent, 0.12)
                        : _hover.hovered ? Theme.withAlpha(Theme.text, 0.042) : "transparent"
                    ColorFade on color {}

                    Accessible.role: Accessible.PageTab
                    Accessible.name: _row.modelData.label
                    Accessible.description: _row.showDot ? "Changed from its defaults" : ""
                    Accessible.focusable: true
                    Accessible.selected: _row.active
                    Accessible.onPressAction: root._pick(_row.modelData.section)
                    KeyboardFocus { listNavigation: true; onActivated: root._pick(_row.modelData.section) }
                    Keys.onLeftPressed: event => event.accepted = root.backToRail()
                    FocusScroll { enabled: root.overlay }

                    HoverHandler { id: _hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: _tap; onTapped: root._pick(_row.modelData.section) }

                    ShellText {
                        id: _glyph
                        visible: !root.compact
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        // the rail cap is fixed while the label grows with uiScale, so the slot beside it has to give the type its width back
                        width: Metrics.iconCellFor(font.pixelSize)
                        horizontalAlignment: Text.AlignHCenter
                        text: _row.modelData.glyph
                        color: _row.active
                            ? Theme.mix(Theme.accentInk, Theme.text, 0.10)
                            : Theme.withAlpha(Theme.subtext, _hover.hovered ? 1.0 : 0.88)
                        font.pixelSize: Settings.fontSize + 1
                        ColorFade on color {}
                    }

                    // 4px on a 7/5 inset: the rail is a fixed 160 and the dot eats the label's budget, which "Notifications" fills
                    Rectangle {
                        id: _dot
                        visible: _row.showDot
                        anchors.right: parent.right
                        anchors.rightMargin: 7
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4; height: 4; radius: 2
                        antialiasing: true
                        color: Theme.withAlpha(Theme.accent, _row.active ? 0.92 : 0.66)
                        ColorFade on color {}
                    }

                    ShellText {
                        anchors.left: !root.compact ? _glyph.right : parent.left
                        anchors.leftMargin: !root.compact ? 8 : 18
                        anchors.right: _row.showDot ? _dot.left : parent.right
                        anchors.rightMargin: _row.showDot ? 5 : 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: _row.modelData.label
                        elide: Text.ElideRight
                        color: _row.active ? Theme.text
                            : Theme.withAlpha(Theme.mix(Theme.subtext, Theme.text, 0.12), _hover.hovered ? 1.0 : 0.90)
                        font.pixelSize: Settings.fontLabel
                        font.weight: _row.active ? Font.DemiBold : Font.Normal
                        ColorFade on color {}
                    }
                }
            }
        }
    }
}
