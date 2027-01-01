import QtQuick
import "../../../config"
import "../../../services"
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
    Component.onCompleted: { root._readMix(); Compositor.checkBlur() }

    // a colour of your own: the presets' lightness, any hue, and up to a little past their strongest. The sliders keep
    // hue and intensity themselves: read back out of the stored code, each took on the other's rounding, and a near-grey
    // has no hue to read
    readonly property real _mixL: 70.8
    readonly property real _mixC: 38
    property real _hue: 0
    property real _intensity: 0
    readonly property color _ownAccent: ShellSettings.neutralAccentAuto ? Theme.wallpaperAccent : ShellSettings.neutralAccent
    property bool _mixing: false
    on_OwnAccentChanged: if (!root._mixing) root._readMix()
    function _readMix(): void {
        const own = Theme.lchOf(root._ownAccent)
        if (own.C >= 3) root._hue = own.h
        root._intensity = Math.min(1, own.C / root._mixC)
    }
    function _mix(hue: real, intensity: real): void {
        root._mixing = true
        root._hue = hue
        root._intensity = intensity
        ShellSettings.batch(() => {
            ShellSettings.neutralAccentAuto = false
            ShellSettings.neutralAccent = String(Theme.lchColor(root._mixL, intensity * root._mixC, hue))
        }, false)
        root._mixing = false
    }
    // three or six digits, with or without the hash; empty for anything else
    function _codeOf(text: string): string {
        const digits = text.trim().replace(/^#/, "").toLowerCase()
        if (/^[0-9a-f]{3}$/.test(digits)) return "#" + digits.replace(/./g, d => d + d)
        return /^[0-9a-f]{6}$/.test(digits) ? "#" + digits : ""
    }

    // the look in use by name, a saved one first; none of them once something was tuned since
    readonly property var _look: Looks.current()
    readonly property string _savedLook: Looks.saved.find(l => Looks.holds(root._look, l.values))?.name ?? ""

    SettingsCard {
        title: "Look"
        SelectRow {
            label: "Current look"
            searchKey: "row:look"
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
        SwatchPickerRow {
            id: _accent
            label: "Accent"
            description: "Marks what is on or chosen"
            searchKey: "neutralAccentAuto"
            key: "matugenAccentRole"
            tintedReadout: true
            // the wallpaper's three, and beside the neutral theme the built-in ones and one of your own
            readonly property var _roles: ["primary", "secondary", "tertiary"]
            readonly property var _presets: ShellSettings.neutralTheme ? Theme.neutralAccentPresets : []
            readonly property int _customIndex: ShellSettings.neutralTheme ? _roles.length + _presets.length : -1
            options: _roles.map((role, i) => ({ name: "Wallpaper " + (i + 1), mark: i === 0 ? "󰸉" : "" }))
                .concat(_presets.map((o, i) => ({ name: o.name, group: i === 0 })))
                .concat(ShellSettings.neutralTheme ? [{ name: "Custom", group: true, spectrum: true }] : [])
            colors: [MatugenTheme.accent, MatugenTheme.success, MatugenTheme.warning].map(c => Theme.sourcedAccent(c))
                .concat(_presets.map(o => o.color)).concat([root._ownAccent])
            readonly property int _presetIndex: _presets.findIndex(o => o.color.toLowerCase() === String(ShellSettings.neutralAccent).toLowerCase())
            // the last dot keeps its sliders open while its colour is still a preset's
            property bool _customPinned: false
            readonly property bool _customOpen: !root._usesPalette && (_customPinned || _presetIndex < 0)
            activeIndex: root._usesPalette ? _roles.indexOf(ShellSettings.matugenAccentRole)
                : _customOpen ? _customIndex : _roles.length + _presetIndex
            // a preset reads by name; a colour of your own has none, so it says what it is
            activeName: _customOpen ? String(ShellSettings.neutralAccent).toUpperCase() : ""
            onPicked: i => {
                _customPinned = i === _customIndex
                ShellSettings.batch(() => {
                    if (i < _roles.length) {
                        ShellSettings.matugenAccentRole = _roles[i]
                        if (ShellSettings.neutralTheme) ShellSettings.neutralAccentAuto = true
                        return
                    }
                    // it opens on the colour in view: the one stored, or the wallpaper's own
                    if (i !== _customIndex) ShellSettings.neutralAccent = _presets[i - _roles.length].color
                    else if (ShellSettings.neutralAccentAuto) ShellSettings.neutralAccent = String(Theme.wallpaperAccent)
                    ShellSettings.neutralAccentAuto = false
                })
            }
        }
        CollapsibleSection {
            expanded: _accent._customOpen
            SliderRow {
                label: "Hue"
                min: 0; max: 359; step: 3
                value: root._hue
                displayValue: Math.round(root._hue) % 360 + "°"
                paint: at => Theme.lchColor(root._mixL, root._mixC, at * 359)
                knobColor: root._ownAccent
                onChanged: value => root._mix(value, root._intensity)
            }
            SliderRow {
                label: "Intensity"
                min: 0; max: 1; step: 0.02
                value: root._intensity
                paint: at => Theme.lchColor(root._mixL, at * root._mixC, root._hue)
                knobColor: root._ownAccent
                onChanged: value => root._mix(root._hue, value)
            }
            FieldRow {
                label: "Color code"
                description: "Type or paste one, such as #8DB2D0, and press Enter"
                value: String(ShellSettings.neutralAccent).toUpperCase()
                maximumLength: 9
                onSubmitted: text => {
                    const code = root._codeOf(text)
                    if (code.length > 0) ShellSettings.neutralAccent = code
                    revert()
                }
            }
        }
        CollapsibleSection {
            expanded: root._usesPalette
            ToggleRow {
                label: "Adjust accent brightness"
                key: "matugenAccentBalance"
                description: "Makes the wallpaper's accent as bright as the built-in ones"
            }
        }

        // only when it has something to say: a loaded palette is watched live, so reloading it did nothing
        InlineOptionRow {
            visible: root._usesPalette && MatugenTheme.palettePath.length > 0 && root._paletteStatus.length > 0
            flush: true
            label: "Reload palette"
            description: root._paletteNote
            action: "Reload"
            status: root._paletteStatus
            warning: MatugenTheme.loadState === "invalid" || MatugenTheme.loadState === "unreadable"
            onTriggered: MatugenTheme.reload()
        }
        HintText {
            visible: root._usesPalette && root._paletteStatus.length === 0 && root._paletteNote.length > 0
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

        CollapsibleSection {
            expanded: ShellSettings.neutralTheme && !Theme.accentColorless
            SliderRow {
                label: "Background tint"
                description: "How much of the accent color the greys take on"
                key: "neutralTint"
                step: 0.25
                displayValue: Math.round(ShellSettings.neutralTint * 100) + "%"
            }
        }
        ChoiceChipRow {
            label: "Background pattern"
            description: ShellSettings.highContrast ? "High contrast keeps every background plain" : "Behind every menu and popup"
            searchKey: "panelBackdrop"
            model: [{ value: "glow", label: "Glow" }, { value: "aurora", label: "Aurora" }, { value: "dots", label: "Dots" },
                { value: "grid", label: "Grid" }, { value: "contours", label: "Contours" }, { value: "plain", label: "Plain" }]
            currentValue: ShellSettings.panelBackdrop
            onChosen: value => ShellSettings.panelBackdrop = value
        }
        CollapsibleSection {
            expanded: ShellSettings.panelBackdrop !== "plain"
            SliderRow {
                label: "Pattern strength"
                key: "panelStrength"
                step: 0.25
                displayValue: Math.round(ShellSettings.panelStrength * 100) + "%"
            }
        }

        ToggleRow {
            label: "Colored bar icons"
            key: "barAccentPills"
            description: "Icons on the bar use the accent color; warnings keep their own"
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
