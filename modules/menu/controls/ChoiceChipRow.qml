pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

MenuRow {
    id: root

    property string label: ""
    // one sentence under the name of a large row
    property string description: ""
    property string key: ""
    property var    model: []
    property var    currentValue: root.key.length > 0 ? ShellSettings[root.key] : undefined
    property color  accentColor: Theme.accent
    // the colour each choice stands for: it is drawn in it, and the chosen one takes a ring
    property var    fills: []
    readonly property bool _painted: root.fills.length > 0
    // the tint as a word or a glyph: fills and rings keep accentColor
    readonly property color _ink: Theme.inkFor(root.accentColor)

    rowHovered:     _rowHover.hovered
    rowInteractive: root.enabled

    signal chosen(var value)

    Connections {
        target: root
        function onChosen(value) {
            if (root.key.length > 0) ShellSettings.setValue(root.key, value)
        }
    }

    readonly property int _optionCount: Math.max(1, root.model.length)
    readonly property int _controlH: Metrics.ampleControlH
    // painted choices stand apart, or two dark ones run into each other
    readonly property int _apart: root._painted ? 8 : 0
    readonly property int _pad: root.wells ? Metrics.wellGlyphX : Metrics.amplePad
    readonly property int _gap: root.wells ? Metrics.wellGlyphGap : 10
    readonly property int _padRight: root.wells ? Metrics.wellTrail : Metrics.amplePad
    // the choices on a line of their own; a whole number of device pixels at 1.25, which 14 + 12 is not
    readonly property int _groupX: root.wells ? Metrics.wellPad : root._pad
    readonly property int _sides: 2 * root._groupX
    readonly property bool _described: root.description.length > 0
    // the name and its sentence, which stand as one block beside the choices or above them
    readonly property real _textH: _labelRow.height + (root._described ? 3 + _desc.implicitHeight : 0)
    // floor matches ToggleRow: every single-line settings row shares one height,
    // and the two-line rows (slider with a track, toggle with a description) share 56
    readonly property int _inlineH: Math.max(Metrics.ampleRowH, Metrics.snap4Up(Math.max(root._textH, _choiceGroup.height) + 24))
    readonly property int _stackedH: Metrics.snap4Up(12 + root._textH + 10 + _choiceGroup.height + 14)
    readonly property int _chipFont: Settings.fontAmpleControl
    // every option is as wide as the widest one
    FontMetrics {
        id: _chipFm
        font.family: Settings.font
        font.pixelSize: root._chipFont
        font.weight: Font.DemiBold
    }
    readonly property real _widestOptionW: {
        // advanceWidth() is a call, so it registers no dependency; reading the font does
        void _chipFm.font.pixelSize
        let w = 0
        for (let i = 0; i < root.model.length; i++) {
            const o = root.model[i]
            let cw = _chipFm.advanceWidth(String(o.label ?? ""))
            if (o.glyph !== undefined && o.glyph !== null
                    && String(o.glyph).length > 0) cw += 18
            w = Math.max(w, cw)
        }
        return w
    }
    // options and the leftover share step in 4px so every chip outline lands on whole device pixels at 1.25
    readonly property int naturalChipWidth: Math.max(64,
        Metrics.snap4Up(root._widestOptionW + 28))
    // rows of one card pass their widest natural width here, so their chip columns line up
    property int chipWidthFloor: 0
    readonly property int _chipW: Math.max(root.naturalChipWidth, Metrics.snap4Up(root.chipWidthFloor))
    // with nothing in the label column the row is a standalone control, not a setting:
    // holding it to the right cap leaves the gutter it would have used as dead space
    readonly property bool _headless: root.label.length === 0 && root.glyph.length === 0
    readonly property real _preferredControlW: root._headless
        ? Math.max(1, root.width - root._sides)
        : root._chipW * root._optionCount + root._apart * (root._optionCount - 1)
    readonly property real _inlineLabelW:
        Math.max(0, root.width - root._padRight - root._preferredControlW - root._pad - Metrics.ampleGap)
    // a sentence can wrap, but not into a column too narrow to read
    readonly property bool _stacked: root.width > 0
        && Math.max(_labelRow.neededW, root._described ? Math.min(200, Math.ceil(_desc.implicitWidth)) : 0) > root._inlineLabelW

    readonly property int _activeIndex: root.model.findIndex(o => o.value === root.currentValue)
    // separate row and column coordinates keep the selection inside a wrapped group
    // A resize can remove columns while their spring still holds an old slot;
    // keep the highlight inside the live grid, including spring overshoot
    readonly property real _selectionColumn: Math.max(0,
        Math.min(_choiceGroup.columns - 1, _columnGlide.value))
    readonly property real _selectionRow: Math.max(0,
        Math.min(_choiceGroup.rows - 1, _rowGlide.value))
    SpringGlide {
        id: _columnGlide
        target: Math.max(0, root._activeIndex) % _choiceGroup.columns
        gate: root.visible && root.enabled
    }
    SpringGlide {
        id: _rowGlide
        target: Math.floor(Math.max(0, root._activeIndex) / _choiceGroup.columns)
        gate: root.visible && root.enabled
    }

    height: root._stacked ? root._stackedH : root._inlineH
    // the settings pane width animates when the nav rail expands, and crossing the
    // stacking threshold mid-glide would pop this row 20px while everything else eases
    MotionBehavior on height {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.OutCubic }
    }
    opacity: root.enabled || MenuState.powerShown ? 1.0 : Theme.disabledOpacity

    MotionBehavior on opacity {
        NumberAnimation { duration: Motion.medium }
    }

    HoverHandler { id: _rowHover; enabled: root.enabled }

    Item {
        id: _labelRow

        x: root._pad
        y: root._stacked ? 12 : Math.round((root.height - root._textH) / 2)
        width: root._stacked
            ? Math.max(1, root.width - root._sides)
            : Math.max(1, _choiceGroup.x - x - Metrics.ampleGap)
        height: Math.max(_glyph.implicitHeight, _label.implicitHeight)
        readonly property real neededW: (root.glyph.length > 0 ? Metrics.glyphSlotWidth + root._gap : 0)
            + Math.ceil(_label.implicitWidth)

        RowGlyph {
            id: _glyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.glyph.length > 0
            width: root.glyph.length > 0 ? Metrics.glyphSlotWidth : 0
            text: root.glyph
            color: Theme.withAlpha(Theme.subtext, 0.82)
        }

        ShellText {
            id: _label
            anchors.left: _glyph.right
            anchors.leftMargin: root.glyph.length > 0 ? root._gap : 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth,
                Math.max(18, parent.width - anchors.leftMargin - _glyph.width))
            text: root.label
            elide: Text.ElideRight
            color: Theme.text
            font.pixelSize: Settings.fontAmple
        }
    }
    ShellText {
        id: _desc
        visible: root._described
        x: _labelRow.x
        y: _labelRow.y + _labelRow.height + 3
        width: _labelRow.width
        text: root.description
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: 3
        elide: Text.ElideRight
        color: Theme.menuTextDetail
        font.pixelSize: Settings.fontAmpleDetail
        lineHeight: 1.15
    }

    Item {
        id: _choiceGroup

        x: root._stacked || root._headless ? root._groupX : root.width - root._padRight - width
        y: root._stacked
            ? root.height - 14 - height
            : (root.height - height) / 2
        // under its label the choice has the line to itself, and takes it whole
        width: root._stacked ? Math.max(1, root.width - root._sides)
            : Math.min(root._preferredControlW, Math.max(1, root.width - root._sides))
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        transform: PixelSnap { item: _choiceGroup; dpr: _choiceGroup._dpr }
        height: rows * root._controlH

        readonly property int columns: {
            const fit = Math.max(1, Math.min(root._optionCount,
                Math.floor((width + root._apart) / (root._chipW + root._apart))))
            return Math.ceil(root._optionCount / Math.ceil(root._optionCount / fit))
        }
        readonly property int rows: Math.ceil(root._optionCount / columns)

        readonly property int contentW: Math.max(1, Math.floor(width) - root._apart * (columns - 1))
        readonly property int cellW: Math.max(4,
            Metrics.snap4Down(contentW / columns))
        // how many leading cells take an extra 4px
        readonly property int cellRemainder: Math.max(0,
            Math.floor((contentW - cellW * columns) / 4))

        // one well for the whole set: a box around every option read as so many separate buttons
        Rectangle {
            id: _well
            visible: !root._painted
            anchors.fill: parent
            radius: Theme.radiusField
            antialiasing: true
            color: Theme.menuControl
            OutlineBorder {
                radius: _well.radius
                outlineWidth: 1
                outlineColor: Theme.menuControlLine
            }
        }

        Rectangle {
            id: _selection
            z: root._painted ? 1 : 0
            readonly property int _column: Math.round(root._selectionColumn)
            x: root._selectionColumn * (_choiceGroup.cellW + root._apart)
                + 4 * Math.min(root._selectionColumn, _choiceGroup.cellRemainder)
            y: root._selectionRow * root._controlH
            width: _choiceGroup.cellW + (_column < _choiceGroup.cellRemainder ? 4 : 0)
            height: root._controlH
            radius: Theme.radiusField
            antialiasing: true
            visible: root._activeIndex >= 0
            color: root._painted ? "transparent" : Theme.withAlpha(root.accentColor, 0.26)

            OutlineBorder {
                visible: ShellSettings.highContrast || root._painted
                radius: _selection.radius
                outlineWidth: root._painted ? 2 : 1
                outlineColor: root._painted ? root.accentColor : Theme.controlLineActive(root.accentColor)
                ColorFade on outlineColor {}
            }
        }

        Grid {
            anchors.fill: parent
            columns: _choiceGroup.columns
            columnSpacing: root._apart

            Repeater {
                model: root.model

                delegate: Item {
                    id: _option

                    required property var modelData
                    required property int index

                    readonly property bool active: index === root._activeIndex
                    readonly property bool _canChoose: root.enabled && root.visible && _option.visible
                    function _choose(): void {
                        if (_option._canChoose) root.chosen(_option.modelData.value)
                    }
                    readonly property string optionLabel:
                        String(modelData.label ?? "")
                    readonly property string optionGlyph:
                        modelData.glyph === undefined || modelData.glyph === null
                            ? "" : String(modelData.glyph)

                    width: _choiceGroup.cellW
                        + (index % _choiceGroup.columns < _choiceGroup.cellRemainder ? 4 : 0)
                    height: root._controlH

                    Accessible.role: Accessible.RadioButton
                    Accessible.name: root.label.length > 0
                        ? root.label + ": " + _option.optionLabel
                        : _option.optionLabel
                    Accessible.focusable: _option._canChoose
                    Accessible.checkable: true
                    Accessible.checked: _option.active
                    Accessible.onPressAction: _option._choose()
                    KeyboardFocus { interactive: _option._canChoose; listNavigation: true; onActivated: _option._choose() }
                    Accessible.onToggleAction: if (!_option.active) _option._choose()

                    HoverHandler {
                        id: _hover
                        enabled: _option._canChoose
                        cursorShape: root.enabled
                            ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                    TapHandler {
                        id: _tap
                        enabled: _option._canChoose
                        onTapped: {
                            _option._choose()
                        }
                    }

                    Rectangle {
                        id: _paint
                        visible: root._painted
                        anchors.fill: parent
                        radius: Theme.radiusField
                        antialiasing: true
                        color: root._painted ? root.fills[_option.index] ?? "transparent" : "transparent"
                        OutlineBorder {
                            radius: _paint.radius
                            outlineWidth: 1
                            outlineColor: Theme.menuControlLine
                        }
                    }
                    Rectangle {
                        id: _surface
                        anchors.fill: parent
                        radius: Theme.radiusField
                        antialiasing: true
                        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                        transform: PixelScale {
                            item: _surface
                            dpr: _surface._dpr
                            factor: _tap.pressed ? Motion.pressScale
                                : _hover.hovered ? Motion.hoverScale : 1.0
                        }
                        // the well and the gliding selection carry the resting look, so this only adds hover and press
                        color: Theme.withAlpha(_option.active ? root.accentColor : Theme.text,
                            _tap.pressed ? 0.09 : _hover.hovered ? 0.045 : 0)
                        ColorFade on color {}
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        ShellText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: _option.optionGlyph.length > 0
                            text: _option.optionGlyph
                            color: _option.active
                                ? Theme.mix(Theme.text, root._ink, 0.24)
                                : Theme.withAlpha(Theme.subtext,
                                    _hover.hovered ? 0.88 : 0.68)
                            font.pixelSize: root._chipFont
                            font.weight: Font.Medium
                            ColorFade on color {}
                        }

                        ShellText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: _option.optionLabel.length > 0
                            width: Math.min(implicitWidth, Math.max(10,
                                _option.width - 14
                                    - (_option.optionGlyph.length > 0 ? 18 : 0)))
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: _option.optionLabel
                            elide: Text.ElideRight
                            color: _option.active
                                ? Theme.mix(Theme.text, root._ink,
                                    ShellSettings.highContrast ? 0 : 0.22)
                                : _hover.hovered ? Theme.mix(Theme.menuTextDetail, Theme.text, 0.35)
                                : Theme.menuTextDetail
                            font.pixelSize: root._chipFont
                            font.weight: _option.active
                                ? Font.DemiBold : Font.Medium
                            ColorFade on color {}
                        }
                    }

                }
            }
        }
    }
}
