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
    readonly property bool layoutVisible: show
    readonly property Item sideDetailItem: Metrics.barVertical ? children.find(p => p.hovered) ?? null : null
    readonly property string sideDetail: sideDetailItem?.sideDetail ?? ""
    visible: show

    function unfold(): void {
        for (const pill of children) if (typeof pill.unfold === "function") pill.unfold()
    }

    Repeater {
        // names only: any change to an array model rebuilds every delegate, so a script updating its text each second
        // rebuilt every pill
        model: Indicators.items.map(i => i.name)
        Pill {
            id: pill
            required property string modelData
            readonly property var mark: Indicators.items.find(i => i.name === modelData) ?? { glyph: "", label: "" }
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
