import QtQuick
import "../../../config"
import "../../../services"
import "../../common"

// one row on a top or bottom bar, one column down a side bar
Grid {
    id: root
    rows: Metrics.barVertical ? -1 : 1
    columns: Metrics.barVertical ? 1 : -1
    verticalItemAlignment: Grid.AlignVCenter
    horizontalItemAlignment: Grid.AlignHCenter
    property var screen: null
    property bool compact: ShellSettings.barCompact
    property bool barActive: true
    readonly property bool show: Indicators.items.length > 0
    readonly property bool layoutVisible: show || _marks.count > 0
    // the zone keeps its slot until the last mark has folded, and a floating bar widens with the marks
    readonly property bool collapsed: !show
    readonly property real layoutWidthTarget: children.reduce((sum, pill) => sum + (pill.layoutWidthTarget ?? 0), 0)
    readonly property Item sideDetailItem: Metrics.barVertical ? children.find(p => p.hovered) ?? null : null
    readonly property string sideDetail: sideDetailItem?.sideDetail ?? ""
    visible: layoutVisible

    // a list of its own, so a mark builds and drops only its own pill, and one cleared stays until it has folded: from an
    // array every change rebuilt them all, and the bar jumped by the mark's whole width
    ListModel { id: _marks }
    function _at(name: string): int {
        for (let i = 0; i < _marks.count; i++) if (_marks.get(i).modelData === name) return i
        return -1
    }
    property bool _built: false
    function _sync(): void {
        for (const item of Indicators.items) {
            if (root._at(item.name) >= 0) continue
            _marks.append({ modelData: item.name })
            if (root._built) _pills.itemAt(_marks.count - 1).unfold()
        }
    }
    function _drop(name: string): void {
        const at = root._at(name)
        if (at >= 0 && !Indicators.items.some(i => i.name === name)) _marks.remove(at)
    }
    Connections { target: Indicators; function onItemsChanged() { root._sync() } }
    Component.onCompleted: {
        root._sync()
        root._built = true
    }

    function unfold(): void {
        for (const pill of children) if (typeof pill.unfold === "function") pill.unfold()
    }

    Repeater {
        id: _pills
        model: _marks
        Pill {
            id: pill
            required property string modelData
            readonly property var _live: Indicators.items.find(i => i.name === modelData) ?? null
            // a cleared mark folds as it last stood
            property var _last: ({ glyph: "", label: "" })
            readonly property var mark: _live ?? _last
            on_LiveChanged: if (_live) _last = _live
            Component.onCompleted: if (_live) _last = _live
            show: _live !== null
            visible: layoutVisible || implicitWidth > 0.5
            readonly property bool _folded: !show && !layoutVisible && implicitWidth <= 0.5
            on_FoldedChanged: if (_folded) Qt.callLater(root._drop, modelData)
            width: Metrics.barVertical ? root.width : implicitWidth
            height: Metrics.barVertical ? pill.implicitHeight : root.height
            compact: root.compact
            barActive: root.barActive
            glyph: mark.glyph
            text: mark.label
            // room for the 32 characters a mark's text may hold
            maxTextWidth: Math.round(264 * Metrics.typeGain)
            glyphColor: mark.warn ? Theme.barWarning : Theme.barSubtext
            textColor: Theme.barSubtext
            readonly property int progress: mark.progress ?? -1
            glyphRing: progress >= 0 ? progress / 100 : -1
            glyphRingColor: mark.warn ? Theme.barWarning : Theme.barAccentMark
            accessibleName: modelData + (mark.label.length > 0 ? ": " + mark.label : "")
                + (progress >= 0 ? ", " + progress + "%" : "")
            interactive: (mark.click?.length ?? 0) > 0
            pressed: _click.pressed
            onActivated: if (pill.canActivate) Indicators.activate(pill.modelData)

            TapHandler {
                id: _click
                enabled: pill.canActivate
                acceptedButtons: Qt.LeftButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: pill.activated()
            }
        }
    }
}
