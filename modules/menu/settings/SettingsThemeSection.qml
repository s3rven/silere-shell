import QtQuick
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"

CardColumns {
    id: root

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
            return "Matugen has not written a palette yet. Run it on your wallpaper, or Repair it in Overview. "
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

    // the look in use by name, a saved one first; none of them once something was tuned since
    readonly property var _look: Looks.current()
    readonly property string _savedLook: Looks.saved.find(l => Looks.holds(root._look, l.values))?.name ?? ""

    SettingsCard {
        title: "Look"
        SelectRow {
            label: "Current look"
            description: "Sets the bar's shape, the background and the lines in one step"
            model: Looks.shipped.concat(Looks.saved)
                .concat(Looks.previous && !Looks.holds(root._look, Looks.previous) ? [{ name: "Previous", note: "Your last unsaved look" }] : [])
                .map(l => ({ value: l.name, label: l.name, note: l.note ?? "Yours" }))
            currentValue: root._savedLook.length > 0 ? root._savedLook
                : Looks.shipped.find(l => Looks.holds(root._look, l.values))?.name ?? ""
            fallbackLabel: "Custom"
            onChosen: name => Looks.apply(Looks.find(name))
        }
        LookActions { savedName: root._savedLook }
        HintText {
            visible: Looks.error.length > 0
            text: Looks.error
            textColor: Theme.menuTextWarning
        }
    }

    SettingsCard {
        title: "Colors"
        ChoiceChipRow {
            label: "Color source"
            description: "Neutral is a dark grey; Wallpaper takes every color from your picture"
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

            SwatchPickerRow {
                id: _accentPicker
                label: "Accent"
                description: "Marks what is on or chosen; Auto follows the wallpaper"
                searchKey: "neutralAccentAuto"
                tintedReadout: true
                options: _options
                colors: _options.map(o => o.auto ? Theme.wallpaperAccent : o.custom ? _accentPicker._curColor : o.color)
                activeIndex: _customOpen ? _customIndex : _presetIndex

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

                readonly property var _options:
                    [{ auto: true, custom: false, color: "", name: "Auto" }]
                    .concat(Theme.neutralAccentPresets.map(o => ({
                        auto: false, custom: false,
                        color: o.color, name: o.name
                    })))
                    .concat([{ auto: false, custom: true, color: "", name: "Custom", spectrum: true }])
                // a preset reads by name; a custom colour has none, so it says what it is
                activeName: _customOpen ? String(ShellSettings.neutralAccent).toUpperCase() : ""
                readonly property int _customIndex: Theme.neutralAccentPresets.length + 1
                readonly property int _presetIndex: {
                    if (ShellSettings.neutralAccentAuto) return 0
                    const current = String(ShellSettings.neutralAccent).toLowerCase()
                    const at = Theme.neutralAccentPresets.findIndex(o => o.color.toLowerCase() === current)
                    return at < 0 ? -1 : at + 1
                }
                // tapping Custom keeps the strips open even while the colour still equals a preset
                property bool _customPinned: false
                readonly property bool _customOpen: !ShellSettings.neutralAccentAuto
                    && (_customPinned || _presetIndex < 0)
                onPicked: (i) => {
                    const opt = _options[i]
                    _customPinned = opt.custom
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
            CollapsibleSection {
                expanded: _accentPicker._customOpen

                Item {
                    readonly property bool suppressDividerAbove: true
                    width: parent.width
                    height: _mixCaption.height + 6 + _mixField.height + 16

                    ShellText {
                        id: _mixCaption
                        x: Metrics.amplePad
                        text: "Hue " + Math.round(_accentPicker._curHue * 360) % 360 + "°"
                        color: _mixField.dragging ? Theme.accentInk : Theme.menuTextDetail
                        ColorFade on color {}
                        font.pixelSize: Settings.fontAmpleDetail
                    }
                    ShellText {
                        anchors.right: _mixField.right
                        text: "Intensity " + Math.round(_accentPicker._curSat * 100) + "%"
                        color: _mixCaption.color
                        font.pixelSize: _mixCaption.font.pixelSize
                    }
                    AccentField {
                        id: _mixField
                        x: Metrics.amplePad
                        y: _mixCaption.height + 6
                        width: parent.width - 2 * x
                        hue: _accentPicker._curHue
                        intensity: _accentPicker._curSat
                        lightness: _accentPicker._accentL
                        maxChroma: _accentPicker._accentCMax
                        thumbColor: _accentPicker._curColor
                        onPicked: (hue, intensity) => _accentPicker._writeStrips(hue, intensity)
                    }
                }
            }
        }

        CollapsibleSection {
            expanded: root._usesPalette
            symmetric: true

            SwatchPickerRow {
                label: "Accent from wallpaper"
                description: "Which of the wallpaper's three main colors to use"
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
            flush: true
            label: "Reload palette"
            action: "Reload"
            status: root._paletteStatus
            warning: MatugenTheme.loadState === "invalid" || MatugenTheme.loadState === "unreadable"
            onTriggered: MatugenTheme.reload()
        }
        HintText {
            visible: root._usesPalette && root._paletteNote.length > 0
            text: root._paletteNote
        }

        // outside both groups on purpose: a Source switch recolours this row, never collapses it. A light palette
        // keeps its own base, so there is nothing here to choose
        CollapsibleSection {
            expanded: !Theme.paletteLight
            symmetric: true

            ChoiceChipRow {
                readonly property bool _neutral: ShellSettings.neutralTheme
                searchKey: _neutral ? "baseTone" : "matugenDepth"
                label: "Background"
                description: "How dark the bar and the menus are"
                model: _neutral
                    ? [{ value: "black",  label: "Black" }, { value: "charcoal", label: "Charcoal" }, { value: "graphite", label: "Graphite" }]
                    : [{ value: "deeper", label: "Black" }, { value: "deep",     label: "Charcoal" }, { value: "none",     label: "Graphite" }]
                // Theme.background exactly: the raised surface read lighter than what is applied
                fills: _neutral ? model.map(tone => Theme.toneBase(tone.value))
                    : model.map(depth => Theme.mix(MatugenTheme.background, Theme.depthSink, Theme.depths[depth.value]))
                currentValue: _neutral ? ShellSettings.baseTone : ShellSettings.matugenDepth
                onChosen: value => {
                    if (_neutral) ShellSettings.baseTone = value
                    else ShellSettings.matugenDepth = value
                }
            }
        }

        ToggleRow {
            label: "Colored bar icons"
            key: "barAccentPills"
            description: "Icons on the bar use the accent color; warnings keep their own"
        }
        CollapsibleSection {
            expanded: root._usesPalette
            MoreRows {
                title: "More color options"
                description: "How bright the wallpaper's accent is"
                ToggleRow {
                    label: "Adjust accent brightness"
                    key: "matugenAccentBalance"
                    description: "Makes the wallpaper's accent as bright as the built-in ones"
                }
            }
        }
    }

    SettingsCard {
        title: "Transparency"
        SliderRow {
            label: "Bar opacity"
            description: "Lower lets the wallpaper show through; blur needs less than 100%"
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
                label: "Background blur"
                description: "Blurs what you see through the bar, and through popups if they match it"
                key: "surfaceBlur"
                available: Compositor.blurBlocker.length === 0
                dependsNote: Compositor.blurBlocker
            }
            ToggleRow {
                label: "Popups match bar opacity"
                description: Theme.frosted && ShellSettings.popupMatchBarOpacity && Theme.panelOpacity < Theme.glassFloor
                    ? "Held at " + Math.round(Theme.glassFloor * 100) + "% so text stays readable"
                    : "Menus and notifications let the background through as the bar does"
                key: "popupMatchBarOpacity"
                available: Theme.frosted
                dependsNote: "Needs background blur"
            }
        }
    }

    SettingsCard {
        title: "Lines & shadows"
        SliderRow {
            label: "Outline strength"
            description: "How clear the thin lines around menus, cards and buttons are"
            key: "outlineStrength"
            displayValue: Math.round(ShellSettings.outlineStrength * 100) + "%"
        }

        // shell-wide, not a bar setting: every floating card casts one whether the bar is docked or not, and only the bar's own shadow needs the floating gate
        ToggleRow {
            label: "Shadows"
            description: "A soft shadow behind popups, notifications and a floating bar"
            key: "barShadow"
        }
        CollapsibleSection {
            expanded: ShellSettings.barShadow
            SliderRow {
                label: "Shadow strength"
                key: "barShadowStrength"
                step: 0.1
                displayValue: Math.round(ShellSettings.barShadowStrength * 100) + "%"
            }
        }
    }
}
