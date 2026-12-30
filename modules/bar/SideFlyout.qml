pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../common"

// what a side bar's widget says beside the bar while the pointer is on it: its name over a line of detail, a row for
// each of several readings, or what plays with its cover
Item {
    id: root

    // the widget under the pointer, and its name where it gives none
    property Item widget: null
    property string fallbackName: ""
    property bool shown: false
    property real maximumWidth: 320
    readonly property bool filled: root._now !== null

    readonly property var _now: {
        const it = root.widget
        if (!it) return null
        const rows = it.sideRows ?? []
        // a pill has a name; a tray icon or a script's mark is one already
        const name = it.sideName === undefined ? "" : it.sideName || root.fallbackName
        const detail = String(it.sideDetail ?? "").trim()
        if (rows.length === 0 && name.length === 0 && detail.length === 0) return null
        return { name, detail, rows, cover: it.sideCover === true }
    }
    // the last one stays while the card fades
    property var _card: null
    on_NowChanged: if (root._now) root._card = root._now
    readonly property var _rows: root._card?.rows ?? []
    readonly property bool _cover: root._card?.cover ?? false
    readonly property bool _single: root._rows.length === 0 && ((root._card?.name ?? "").length === 0 || (root._card?.detail ?? "").length === 0)

    readonly property int _padX: root._single ? 10 : 12
    readonly property int _coverSpan: root._cover ? _art.width + 10 : 0
    readonly property real _textRoom: root.maximumWidth - 2 * root._padX - root._coverSpan
    width: Math.min(root.maximumWidth, 2 * root._padX + root._coverSpan
        + Math.ceil(root._rows.length > 0 ? _table.implicitWidth : Math.max(_name.implicitWidth, _detail.implicitWidth)))
    height: Metrics.snap4Up(Math.max(root._single ? Metrics.barRowHeight : 0, _body.implicitHeight + (root._single ? 8 : 18), root._cover ? _art.height + 16 : 0))
    opacity: root.shown && root.filled ? 1 : 0
    visible: opacity > 0.001
    MotionBehavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: root._single ? Metrics.hoverRadiusFor(height) : Theme.radiusControl
        antialiasing: true
        // nothing blurs what is under it
        color: Theme.withAlpha(Theme.background, Math.max(Theme.popupOpacity, 0.96))
    }
    OutlineBorder {
        radius: root._single ? Metrics.hoverRadiusFor(root.height) : Theme.radiusControl
        outlineColor: Theme.outline
    }
    CoverArt {
        id: _art
        visible: root._cover
        live: root.visible && root._cover
        x: root._padX - 4
        anchors.verticalCenter: parent.verticalCenter
        side: 40
        glyphSize: Settings.iconSize + 4
    }
    Column {
        id: _body
        x: root._padX + root._coverSpan - (root._cover ? 4 : 0)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        ShellText {
            id: _name
            visible: root._rows.length === 0 && text.length > 0
            width: Math.min(implicitWidth, root._textRoom)
            text: root._card?.name ?? ""
            textFormat: Text.PlainText
            maximumLineCount: 1
            elide: Text.ElideRight
            color: Theme.text
            font.pixelSize: root._single ? Settings.fontLabel : Settings.fontSize
            font.weight: root._single ? Font.Normal : Font.DemiBold
        }
        ShellText {
            id: _detail
            visible: root._rows.length === 0 && text.length > 0
            width: Math.min(implicitWidth, root._textRoom)
            text: root._card?.detail ?? ""
            textFormat: Text.PlainText
            // the clock's modes and who was missed can take two
            wrapMode: Text.WordWrap
            maximumLineCount: root._single ? 1 : 2
            elide: Text.ElideRight
            color: root._single ? Theme.text : Theme.menuTextDetail
            font.pixelSize: Settings.fontLabel
        }
        Column {
            id: _table
            visible: root._rows.length > 0
            spacing: 4
            readonly property real _nameW: Math.max(0, ..._lines.names)
            QtObject {
                id: _lines
                property var names: []
                function measure(): void {
                    const all = []
                    for (let i = 0; i < _repeat.count; i++) all.push(_repeat.itemAt(i)?.nameWidth ?? 0)
                    _lines.names = all
                }
            }
            Repeater {
                id: _repeat
                model: root._rows.length
                onCountChanged: Qt.callLater(_lines.measure)
                Row {
                    id: _line
                    required property int index
                    readonly property var row: root._rows[index] ?? ({})
                    readonly property real nameWidth: Math.ceil(_rowName.implicitWidth)
                    onNameWidthChanged: Qt.callLater(_lines.measure)
                    spacing: 8
                    ShellText {
                        width: Metrics.iconCellFor(Settings.fontSize)
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: _line.row.glyph ?? ""
                        color: _line.row.color ?? Theme.text
                        font.pixelSize: Settings.fontSize
                    }
                    ShellText {
                        id: _rowName
                        width: _table._nameW
                        anchors.verticalCenter: parent.verticalCenter
                        text: _line.row.name ?? ""
                        color: Theme.menuTextDetail
                        font.pixelSize: Settings.fontLabel
                    }
                    ShellText {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 6
                        text: _line.row.value ?? ""
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.pixelSize: Settings.fontLabel
                        font.features: ({ "tnum": 1 })
                    }
                }
            }
        }
    }
}
