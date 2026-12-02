import QtQuick
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

Column {
    id: root

    width: parent ? parent.width : 0

    readonly property bool _usesPalette: !ShellSettings.neutralTheme || ShellSettings.neutralAccentAuto
    readonly property string _paletteStatus: ({ missing: "Missing", invalid: "Invalid", unreadable: "Unreadable" })[MatugenTheme.loadState] ?? ""
    readonly property string _paletteNote: {
        switch (MatugenTheme.loadState) {
        case "invalid":
            return "The palette has missing or invalid colors. " + root._paletteFallback
        case "unreadable":
            return "The palette file could not be read. " + root._paletteFallback
        case "missing":
            if (SystemTools.ready && !SystemTools.hasMatugen)
                return "Install Matugen to generate wallpaper colors. " + root._paletteFallback
            if (MatugenTheme.paletteStale) return "The palette file is missing. " + root._paletteFallback
            return "Matugen has not written a palette yet. Run it on your wallpaper, or Repair it in System › Overview. "
                + root._paletteFallback
        case "ready":
            if (SystemTools.ready && !SystemTools.hasMatugen)
                return "Using a saved palette. Install Matugen to generate new colors."
            return Theme.accentColorless ? "This palette has no accent color." : ""
        default:
            return ""
        }
    }
    readonly property string _paletteFallback: MatugenTheme.paletteStale
        ? "Showing the last colors." : "Showing the built-in colors."

    // the blur row names what stops it, read fresh each visit since a compositor config can change underneath
    Component.onCompleted: Compositor.checkBlur()

    function _hex2(v): string {
        const s = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)
        return s.length < 2 ? "0" + s : s
    }

    SectionLabel { label: "COLORS"; first: true }
    SettingsCard {
        ChoiceChipRow {
            glyph: "󰉦"; label: "Source"
            searchKey: "neutralTheme"
            currentValue: ShellSettings.neutralTheme ? "neutral" : "wallpaper"
            model: [
                { value: "neutral",   label: "Neutral"   },
                { value: "wallpaper", label: "Wallpaper" }
            ]
            onChosen: (v) => ShellSettings.neutralTheme = (v === "neutral")
        }
        CollapsibleSection {
            expanded: ShellSettings.neutralTheme
            symmetric: true

            Item {
                id: _accentPicker
                width: parent.width
                // a search for "accent" lands on the swatches, not on Source above them; the flash reads a row's corners
                property string searchKey: "neutralAccentAuto"
                property real topRadius: 0
                property real bottomRadius: 0
                property real cardInset: 1
                // derived, not a constant: the swatch row and title grow with uiScale and a fixed box clips them.
                // same formula as SwatchPickerRow._headerH so this header shares the neighbouring rows' rhythm
                readonly property int _titleH: 4 * Math.ceil(Math.max(40,
                    _accentGlyph.implicitHeight + 12, _accentTitle.implicitHeight + 12) / 4)
                readonly property int _swatchH: Metrics.rowHeightFor(32)
                height: _titleH + _swatchH + _customStrips.height + 8

                // the palette's working point: presets hold L* 70.8 and use C* 20-36
                readonly property real _accentL: 70.8
                readonly property real _accentCMax: 38
                function _accentForCh(hue01, c01): string {
                    const c = Theme.lchColor(_accentPicker._accentL,
                        c01 * _accentPicker._accentCMax, hue01 * 360)
                    return "#" + root._hex2(c.r) + root._hex2(c.g) + root._hex2(c.b)
                }
                readonly property color _curColor: ShellSettings.neutralAccentAuto
                    ? Theme.wallpaperAccent : ShellSettings.neutralAccent

                // the strips own hue and intensity; the stored hex is only their output.
                // reading both back out of one 8-bit colour made each axis inherit the
                // other's rounding, and the untouched thumb animated that drift
                property real _hueMemo: 0
                property real _satMemo: 0
                property bool _stripWrite: false
                // an 8-bit near-grey carries no hue: below this the recovered angle is noise
                readonly property real _hueFloorC: 3.0

                function _syncFromColor(): void {
                    // read the colour at the point of use; a second derived binding can still hold the previous value when _curColor's change handler runs
                    const l = Theme.lchOf(_accentPicker._curColor)
                    if (l.C >= _accentPicker._hueFloorC) _accentPicker._hueMemo = l.h / 360
                    _accentPicker._satMemo = Math.min(1, l.C / _accentPicker._accentCMax)
                }
                function _writeStrips(hue01: real, sat01: real): void {
                    _accentPicker._hueMemo = hue01
                    _accentPicker._satMemo = sat01
                    _accentPicker._stripWrite = true
                    try {
                        ShellSettings.batch(() => {
                            ShellSettings.neutralAccentAuto = false
                            ShellSettings.neutralAccent = _accentPicker._accentForCh(hue01, sat01)
                        }, false)
                    } finally {
                        _accentPicker._stripWrite = false
                    }
                }
                on_CurColorChanged: if (!_stripWrite) _syncFromColor()
                Component.onCompleted: _syncFromColor()

                readonly property real _curHue: _hueMemo
                readonly property real _curSat: _satMemo
                // the hue rail must stay readable at zero intensity, where the colour is grey
                readonly property real _railC: Math.max(_satMemo * _accentCMax, 20)

                readonly property var _options:
                    [{ auto: true, custom: false, color: "", name: "Auto" }]
                    .concat(Theme.neutralAccentPresets.map(o => ({
                        auto: false, custom: false,
                        color: o.color, name: o.name
                    })))
                    .concat([{
                        auto: false, custom: true, color: "",
                        name: "Mix", spectrum: true
                    }])
                readonly property int _customIndex: _options.length - 1
                readonly property int _presetIndex: {
                    if (ShellSettings.neutralAccentAuto) return 0
                    const current = String(ShellSettings.neutralAccent).toLowerCase()
                    for (let i = 1; i < _customIndex; i++)
                        if (String(_options[i].color).toLowerCase() === current) return i
                    return -1
                }
                // tapping Custom keeps the strips open even while the colour still equals a preset
                property bool _customPinned: false
                readonly property bool _customOpen: !ShellSettings.neutralAccentAuto
                    && (_customPinned || _presetIndex < 0)
                readonly property int _activeIndex: _customOpen ? _customIndex : _presetIndex

                readonly property var _swColors: _options.map(o => o.auto
                    ? Theme.wallpaperAccent
                    : o.custom ? _accentPicker._curColor : o.color)
                // dependent bindings settle in stages, so an index can be transiently out of range here even though no steady state produces one
                function _nameAt(i: int): string {
                    const o = i >= 0 && i < _options.length ? _options[i] : null
                    return o ? o.name : ""
                }
                // a preset reads by name; a custom colour has none, so show what it actually is
                readonly property string _activeName: _customOpen
                    ? String(ShellSettings.neutralAccent).toUpperCase()
                    : _nameAt(_activeIndex)
                readonly property string _shownName: _swatchRow.hoveredIndex >= 0
                    ? _nameAt(_swatchRow.hoveredIndex) : _activeName
                readonly property color  _shownColor: _swatchRow.hoveredIndex >= 0
                    && _swatchRow.hoveredIndex < _swColors.length
                    ? _swColors[_swatchRow.hoveredIndex] : _curColor

                // glyph cell and margins mirror SwatchPickerRow's header, or this stacked block sits 26px off the label column every neighbouring row shares
                ShellText {
                    id: _accentGlyph
                    anchors.left:   parent.left; anchors.leftMargin: 14
                    y: Math.round((_accentPicker._titleH - height) / 2)
                    width: Metrics.glyphSlotWidth
                    horizontalAlignment: Text.AlignHCenter
                    text:           "󰔎"
                    color:          Theme.withAlpha(Theme.subtext, 0.85)
                    font.pixelSize: Settings.iconSize + 2
                }
                ShellText {
                    id: _accentTitle
                    anchors.left:           _accentGlyph.right; anchors.leftMargin: 10
                    anchors.verticalCenter: _accentGlyph.verticalCenter
                    anchors.right:          _accentReadout.left; anchors.rightMargin: 10
                    text:           "Accent"
                    color:          Theme.withAlpha(Theme.text, 0.85)
                    font.pixelSize: Settings.fontSize
                    elide:          Text.ElideRight
                }
                ShellText {
                    id: _accentReadout
                    anchors.right:          parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: _accentGlyph.verticalCenter
                    width:                  Math.min(84, implicitWidth)
                    horizontalAlignment:    Text.AlignRight
                    text:           _accentPicker._shownName
                    color:          ShellSettings.highContrast
                        ? Theme.menuTextDetail
                        : Theme.inkFor(Theme.mix(Theme.subtext, _accentPicker._shownColor, 0.62))
                    ColorFade on color { rawSource: true }
                    font.pixelSize: Settings.fontCaption
                    elide:          Text.ElideRight
                }

                ShellFlickable {
                    id: _swatchViewport
                    anchors.top:        parent.top
                    anchors.topMargin:  _accentPicker._titleH
                    anchors.left:       parent.left;  anchors.leftMargin:  12
                    anchors.right:      parent.right; anchors.rightMargin: 12
                    height: _accentPicker._swatchH
                    contentWidth: _swatchRow.width
                    contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width + 1
                    property bool _revealPending: false

                    function requestReveal(): void {
                        _revealPending = true
                        _revealDefer.restart()
                    }
                    onWidthChanged: requestReveal()
                    onContentWidthChanged: requestReveal()
                    onMovementEnded: if (_revealPending) _revealDefer.restart()

                    Timer {
                        id: _revealDefer
                        interval: 0
                        onTriggered: {
                            if (_swatchViewport.moving) return
                            _swatchViewport._revealPending = false
                            _swatchViewport.revealIndex(_swatchRow.activeIndex)
                        }
                    }

                    function revealIndex(index: int): void {
                        const maximum = Math.max(0, contentWidth - width)
                        let target = Math.max(0, Math.min(maximum, contentX))
                        if (!interactive || index < 0) { contentX = target; return }
                        const left = _swatchRow.itemLeft(index) - _swatchRow.edgePadding
                        const right = _swatchRow.itemRight(index) + _swatchRow.edgePadding
                        if (left < target) target = left
                        else if (right > target + width) target = right - width
                        contentX = Math.max(0, Math.min(maximum, target))
                    }

                    SwatchRow {
                        id: _swatchRow
                        accessiblePrefix: _accentTitle.text
                        width: Math.max(_swatchViewport.width, implicitWidth)
                        height: parent.height
                        spread: true
                        options: _accentPicker._options
                        colors:  _accentPicker._swColors
                        activeIndex: _accentPicker._activeIndex
                        // timer, not Qt.callLater: this dies with the section, where a deferred call survives the swap and fires against a destroyed viewport
                        onActiveIndexChanged: _swatchViewport.requestReveal()
                        onPicked: (i) => {
                            const opt = _accentPicker._options[i]
                            _accentPicker._customPinned = !!opt.custom
                            ShellSettings.batch(() => {
                                if (opt.auto) {
                                    ShellSettings.neutralAccentAuto = true
                                    return
                                }
                                // custom opens on the colour already stored, or from Auto on the wallpaper's own, the one
                                // in view; only a preset overwrites it
                                if (opt.custom && ShellSettings.neutralAccentAuto)
                                    ShellSettings.neutralAccent = String(Theme.wallpaperAccent)
                                ShellSettings.neutralAccentAuto = false
                                if (!opt.custom) ShellSettings.neutralAccent = opt.color
                            })
                        }
                    }
                }

                Item {
                    id: _customStrips
                    anchors.top:   _swatchViewport.bottom
                    anchors.left:  parent.left
                    anchors.right: parent.right
                    clip: true
                    height: _accentPicker._customOpen ? _stripCol.implicitHeight : 0
                    visible: height > 0.5
                    enabled: _accentPicker._customOpen

                    Disclosure on height {}

                    Column {
                        id: _stripCol
                        width: parent.width
                        topPadding: 4
                        opacity: _accentPicker._customOpen ? 1.0 : 0.0
                        MotionBehavior on opacity {
                            id: _stripFade
                            NumberAnimation {
                                duration: Motion.fast
                                easing.type: _stripFade.targetValue > 0.5 ? Easing.OutCubic : Easing.InCubic
                            }
                        }

                        Item {
                            width: parent.width
                            height: Math.max(_hueRing.height, _intensityRow.height) + 4

                            GradientSlider {
                                id: _hueRing
                                round: true
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: Metrics.snap4Up(Metrics.rowHeightFor(48) * 5 / 3)
                                accessibleName: "Hue"
                                accessibleValueText: _hueValue.text
                                position: _accentPicker._curHue
                                thumbColor: _accentPicker._curColor
                                ringColor: p => Theme.lchColor(_accentPicker._accentL, _accentPicker._railC, p * 360)
                                onPicked: hue => _accentPicker._writeStrips(hue, _accentPicker._satMemo)

                                Column {
                                    anchors.centerIn: parent
                                    ShellText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "Hue"
                                        color: Theme.menuTextQuiet
                                        font.pixelSize: Settings.fontCaption
                                    }
                                    ShellText {
                                        id: _hueValue
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: Math.round(_accentPicker._curHue * 360) % 360 + "°"
                                        color: _hueRing.dragging ? Theme.accentInk : Theme.withAlpha(Theme.text, 0.58)
                                        ColorFade on color {}
                                        font.pixelSize: Settings.fontLabel
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            GradientSliderRow {
                                id: _intensityRow
                                x: _hueRing.x + _hueRing.width
                                width: parent.width - x
                                anchors.verticalCenter: parent.verticalCenter
                                labelInset: 14
                                label: "Intensity"
                                displayValue: Math.round(_accentPicker._curSat * 100) + "%"
                                position: _accentPicker._curSat
                                thumbColor: _accentPicker._curColor
                                wraps: false
                                displayScale: 100
                                wheelKey: "accent-chroma"
                                trackGradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: Theme.lchColor(_accentPicker._accentL, 0, _accentPicker._curHue * 360) }
                                    GradientStop { position: 1.0; color: Theme.lchColor(_accentPicker._accentL, _accentPicker._accentCMax, _accentPicker._curHue * 360) }
                                }
                                onPicked: sat => _accentPicker._writeStrips(_accentPicker._hueMemo, sat)
                            }
                        }
                    }
                }
            }

        }

        CollapsibleSection {
            expanded: root._usesPalette
            symmetric: true

            SwatchPickerRow {
                glyph: "󰢵"; label: "Accent role"
                searchKey: "matugenAccentRole"
                options: [
                    { value: "primary",   name: "Primary"   },
                    { value: "secondary", name: "Secondary" },
                    { value: "tertiary",  name: "Tertiary"  }
                ]
                colors: [Theme.sourcedAccent(MatugenTheme.accent),
                         Theme.sourcedAccent(MatugenTheme.success),
                         Theme.sourcedAccent(MatugenTheme.warning)]
                activeIndex: options.findIndex(o => o.value === ShellSettings.matugenAccentRole)
                tintedReadout: true
                onPicked: (i) => ShellSettings.matugenAccentRole = options[i].value
            }
        }

        // only when it has something to say: a loaded palette is watched live, so reloading it did nothing
        InlineOptionRow {
            visible: root._usesPalette && MatugenTheme.palettePath.length > 0 && root._paletteStatus.length > 0
            glyph: "󰑓"
            label: "Reload palette"
            status: root._paletteStatus
            warning: MatugenTheme.loadState === "invalid" || MatugenTheme.loadState === "unreadable"
            onTriggered: MatugenTheme.reload()
        }
        HintText {
            visible: root._usesPalette && root._paletteNote.length > 0
            text: root._paletteNote
        }

        CollapsibleSection {
            expanded: root._usesPalette
            symmetric: true

            ToggleRow {
                glyph: "󰆖"; label: "Balance accent"
                key: "matugenAccentBalance"
                description: "Keeps its hue at the presets' brightness"
            }
        }

        // outside both groups on purpose: a Source switch recolours this row, never collapses it. A light palette
        // keeps its own base, so there is nothing here to choose
        CollapsibleSection {
            expanded: !Theme.paletteLight
            symmetric: true

            SwatchPickerRow {
                readonly property bool _neutral: ShellSettings.neutralTheme
                searchKey: _neutral ? "baseTone" : "matugenDepth"
                glyph: "󰏘"; label: "Base"
                options: _neutral
                    ? [{ value: "black",  name: "Black" },
                       { value: "charcoal", name: "Charcoal" },
                       { value: "graphite", name: "Graphite" }]
                    : [{ value: "deeper", name: "Black" },
                       { value: "deep",   name: "Charcoal" },
                       { value: "none",   name: "Graphite" }]
                // preview Theme.background exactly: the elevated surface read lighter than the applied color
                colors: _neutral
                    ? [Theme.tones.black.background,
                       Theme.tones.charcoal.background,
                       Theme.tones.graphite.background]
                    : [Theme.mix(MatugenTheme.background, Theme.depthSink, Theme.depths.deeper),
                       Theme.mix(MatugenTheme.background, Theme.depthSink, Theme.depths.deep),
                       Theme.mix(MatugenTheme.background, Theme.depthSink, Theme.depths.none)]
                activeIndex: options.findIndex(o => o.value ===
                    (_neutral ? ShellSettings.baseTone : ShellSettings.matugenDepth))
                outlined: true
                ringColor: Theme.accent
                onPicked: (i) => {
                    if (_neutral) ShellSettings.baseTone = options[i].value
                    else ShellSettings.matugenDepth = options[i].value
                }
            }
        }

        ToggleRow {
            glyph: "󰃣"; label: "Accent widget icons"
            key: "barAccentPills"
            description: "Bar icons take the accent, except warnings"
        }
    }

    SectionLabel { label: "SURFACES" }
    SettingsCard {
        SliderRow {
            glyph: "󰗌"; label: "Bar opacity"
            key: "barOpacity"
            step: 0.02
            displayValue: Math.round(Theme.panelOpacity * 100) + "%"
        }
        HintText {
            visible: Theme.panelOpacity > ShellSettings.barOpacity
            text: "High contrast keeps the bar at least 90% opaque."
        }
        CollapsibleSection {
            expanded: Theme.panelOpacity < 1
            ToggleRow {
                glyph: "󰂵"; label: "Background blur"
                key: "surfaceBlur"
                available: Compositor.blurBlocker.length === 0
                dependsNote: Compositor.blurBlocker
            }
            ToggleRow {
                glyph: "󱡓"; label: "Popups match bar opacity"
                // the note alone: appended to the list it wraps the row to two lines
                description: !Theme.frosted ? ""
                    : ShellSettings.popupMatchBarOpacity && Theme.panelOpacity < Theme.glassFloor
                        ? "Held at " + Math.round(Theme.glassFloor * 100) + "% so text stays readable"
                        : ""
                key: "popupMatchBarOpacity"
                available: Theme.frosted
                dependsNote: "Needs background blur"
            }
        }
        SliderRow {
            glyph: "󰃇"; label: "Outline strength"
            key: "outlineStrength"
            displayValue: Math.round(ShellSettings.outlineStrength * 100) + "%"
        }

        // shell-wide, not a bar setting: every floating card casts one whether the bar is docked or not, and only the bar's own shadow needs the floating gate
        ToggleRow {
            glyph: "󰘷"; label: "Shell shadows"
            key: "barShadow"
        }
        CollapsibleSection {
            expanded: ShellSettings.barShadow
            SliderRow {
                glyph: "󰘷"; label: "Depth"
                key: "barShadowStrength"
                step: 0.1
                displayValue: Math.round(ShellSettings.barShadowStrength * 100) + "%"
            }
        }
    }
}
