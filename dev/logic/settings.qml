pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Networking as Net
import "config"
import "services/KeybindList.js" as KeybindList
import "services/BarControls.js" as BarControls
import "services/SettingsTree.js" as SettingsTree
import "services"
import "modules/bar"
import "modules/common"
import "modules/bar/widgets"
import "modules/menu/controls"
import "modules/menu/settings"
import "services/SettingsMigrations.js" as SettingsMigrations

// Settings and what they keep: pages, search, looks, theme and contrast, the settings file.
LogicProbe {
    id: root

    checks: [
        root._checkMenuContrast,
        root._checkLeaningGreys,
        root._checkAccentContrast,
        root._checkLightPalette,
        root._checkContrastKeepsHue,
        root._checkGlassInks,
        root._checkAccentInk,
        root._checkStatusApart,
        root._checksWorkspaceHandoffAndSettingsFile,
        root._checksSettingsMarksAndVisualizerProfiles,
        root._checkLooks,
        root._checksSettingsSearchAndText,
        root._checksAlertAndOverviewPages,
        root._checksKeybindList,
        root._checksAccentBalanceAndAnchors,
        root._checksThemeAndPrimitives,
        root._checkAccentRow
    ]
    waits: [
        // on its own: a save that fails on purpose further down has the palette read once more
        root._checkPaletteWatch,
        root._startLockEditorProbe,
        root._startSettingsSearchProbe,
        root._startAnchorTeardown,
        root._runPersistenceGuardsProbe
    ]
    settled: root._paletteWatchDone
        && !ShellSettings._persistence.pending
        && !ShellSettings._persistence._reloading
    function _closing(): void {
        root._check(root._paletteWatchDone, "the palette watch check completes")
        // here, well after the theme checks flipped the source and contrast, so no mode switch is still settling
        root._checkModeSwitchFades()
        root._check(Motion.layoutGlides === 0 && !Motion.layoutGliding,
            "every panel glide gives its count back, including one destroyed mid-flight")
        root._runSettingsDiagnosticsProbe()
        ShellSettings.dnd = true
        ShellSettings.nightLightTemp = ShellSettings._defaults.nightLightTemp - 500
        ShellSettings.showSeconds = !ShellSettings._defaults.showSeconds
        root._check(ShellSettings.modifiedTotal >= 3,
            "the restore row counts settings no page lists, or it could not be pressed for them")
        root._check(ShellSettings.resetToDefaults() === true, "a restore with room for its copy goes ahead")
        root._check(ShellSettings.dnd === false && ShellSettings.modifiedTotal === 0
                && ShellSettings.nightLightTemp === ShellSettings._defaults.nightLightTemp
                && ShellSettings.showSeconds === ShellSettings._defaults.showSeconds,
            "restoring settings resets every one of them, Do Not Disturb and night light too")
        root._check(ShellSettings.canUndoReset, "a restore keeps a way back")
        // held, so the probe sees whether the undo left a write owed: the file on disk still holds the defaults
        ShellSettings._persistence.writePaused = true
        ShellSettings.undoReset()
        root._check(ShellSettings.canUndoReset
                && ShellSettings._persistence.lastSavedText !== ShellSettings._serialize(),
            "undo keeps its backup if the restored settings cannot be saved yet")
        ShellSettings.dnd = false
        ShellSettings._persistence.writePaused = false
        ShellSettings.undoReset()
        root._check(ShellSettings.dnd === true && ShellSettings.showSeconds !== ShellSettings._defaults.showSeconds
                && ShellSettings.nightLightTemp === ShellSettings._defaults.nightLightTemp - 500
                && !ShellSettings.canUndoReset
                && ShellSettings._persistence.lastSavedText === ShellSettings._serialize(),
            "a successful undo saves every restored setting before spending its backup")
        root._check(ShellSettings.resetToDefaults() === true && ShellSettings.canUndoReset, "a second restore keeps a way back")
        ShellSettings._persistence.writePaused = true
        ShellSettings.undoReset()
        ShellSettings._persistence.writePaused = false
        ShellSettings._persistence.flush(false)
        root._check(!ShellSettings.canUndoReset && ShellSettings.dnd === true
                && ShellSettings._persistence.lastSavedText === ShellSettings._serialize(),
            "an undo whose save lands later spends its backup then, so it cannot restore over newer settings")
    }

    // a faded control fill, as on a slider or switch track
    Rectangle {
        id: glassFadeProbe
        visible: false
        color: Theme.menuControl
        ColorFade on color {}
    }

    // the same fill at the slower pace the OSD's colours keep
    Rectangle {
        id: slowFadeProbe
        visible: false
        color: Theme.menuControl
        ColorFade on color { id: slowFade; duration: Motion.medium }
    }

    Component {
        id: insetScrollFactory
        Flickable {
            property real revealTopInset: 40
            property alias target: _insetTarget
            property alias pinnedTarget: _insetPinned
            width: 200; height: 100; contentWidth: 200; contentHeight: 600
            Item { id: _insetTarget; y: 300; width: 200; height: 20; activeFocusOnTab: true; FocusScroll {} }
            Item {
                readonly property bool pinnedToViewport: true
                y: 500; width: 200; height: 20
                Item { id: _insetPinned; width: 200; height: 20; activeFocusOnTab: true; FocusScroll {} }
            }
        }
    }

    Component { id: persistedFileFactory; PersistedFile { writeAllowed: false } }

    Component {
        id: settingsSearchWindowFactory
        Window {
            visible: true
            // tall enough for the whole page list, whose search field would scroll out of a shorter one
            width: 232 + 380; height: 720
            color: Theme.panel
            property alias search: searchLoader.item
            property alias nav: navLoader.item
            property alias input: inputDriver
            Loader {
                id: navLoader
                width: 232
                height: parent.height
                source: "modules/menu/SettingsNav.qml"
            }
            Loader {
                id: searchLoader
                x: navLoader.width
                width: parent.width - x
                source: "modules/menu/settings/SettingsSearch.qml"
                onLoaded: item.sectionChosen.connect(section => MenuState.setSettingsSection(section))
            }
            TestCase { id: inputDriver; when: false }
        }
    }

    Component {
        id: lockEditorWindowFactory
        Window {
            visible: true
            width: 380; height: 250
            color: Theme.panel
            property alias editor: editorLoader.item
            property alias input: inputDriver
            Loader {
                id: editorLoader
                width: parent.width
                source: "modules/menu/settings/LockCommandEditor.qml"
            }
            TestCase { id: inputDriver; when: false }
        }
    }

    Component { id: shellIconFactory; ShellIcon {} }

    FileView {
        id: persistenceGuardFixture
        path: ConfigStore.directory + "/persistence-guard-probe.json"
        blockLoading: true
        blockAllReads: true
        blockWrites: true
        printErrors: false
    }

    // setValue is the same coercion the settings file goes through on load
    function _checkCoerce(key: string, value, expected, label: string): void {
        const before = ShellSettings[key]
        ShellSettings.setValue(key, value)
        const got = ShellSettings[key]
        ShellSettings[key] = before
        const same = (typeof expected === "number" && typeof got === "number")
            ? Math.abs(got - expected) < 0.0001 : got === expected
        root._check(same, label + " (" + key + " became " + got + ", expected " + expected + ")")
    }

    function _hueDistance(a: real, b: real): real {
        const d = Math.abs(a - b) % 360
        return Math.min(d, 360 - d)
    }

    // the neutral greys lean to the accent and keep their lightness, and a grey accent leaves them as they are
    function _checkLeaningGreys(): void {
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent", "baseTone", "highContrast", "neutralTint",
            "panelBackdrop"]
        const saved = keys.map(key => ShellSettings[key])
        ShellSettings.reduceMotion = true
        ShellSettings.highContrast = false
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = false
        let worst = "", plain = true
        for (const tone of ["black", "charcoal", "graphite"]) {
            ShellSettings.baseTone = tone
            const own = Theme.lchOf(Theme.tones[tone].background)
            for (const accent of Theme.neutralAccentPresets) {
                ShellSettings.neutralAccent = accent.color
                const base = Theme.lchOf(Theme.background), text = Theme.lchOf(Theme.text)
                if (Math.abs(base.L - own.L) > 0.5 || base.C > 4 || text.C > 3 || Math.abs(text.L - 92.8) > 1
                        || (tone === "graphite" && root._hueDistance(base.h, Theme.lchOf(accent.color).h) > 30))
                    worst += " " + tone + "/" + accent.name + " " + JSON.stringify(base)
                if (!Qt.colorEqual(Theme.toneBase(tone), Theme.background)) worst += " swatch/" + tone
            }
            ShellSettings.neutralAccent = "#c9c9c9"
            plain = plain && Qt.colorEqual(Theme.background, Theme.tones[tone].background)
        }
        // the whole range of the tint, on the hue that shows it most
        let off = ""
        ShellSettings.neutralAccent = "#9aa7e8"
        for (const tone of ["black", "charcoal", "graphite"]) {
            ShellSettings.baseTone = tone
            ShellSettings.neutralTint = 0
            const before = [Theme.contrastRatio(Theme.text, Theme.background), Theme.contrastRatio(Theme.subtext, Theme.surface)]
            if (Theme.lchOf(Theme.background).C > 1 || Theme.lchOf(Theme.surface).C > 1) off += " plain/" + tone
            ShellSettings.neutralTint = 4
            const after = [Theme.contrastRatio(Theme.text, Theme.background), Theme.contrastRatio(Theme.subtext, Theme.surface)]
            if (after.some((ratio, i) => Math.abs(ratio - before[i]) > 0.06 * before[i])) off += " reads/" + tone + " " + before + " -> " + after
            if (Theme.lchOf(Theme.surface).C < 6) off += " tint/" + tone
        }
        root._check(off === "", "the background tint runs from plain grey to a clear color, and text reads the same on both:" + off)
        const patterns = ["glow", "dots", "grid", "contours", "aurora", "plain"].map(kind => {
            ShellSettings.panelBackdrop = kind
            return Theme.panelPattern + (Theme.panelLight.a > 0 ? "+" : "")
        })
        ShellSettings.panelBackdrop = "dots"
        ShellSettings.highContrast = true
        root._check(patterns.join(" ") === "0+ 1+ 2+ 3+ 4+ 0" && Theme.panelPattern === 0,
            "a panel has light, a pattern or nothing behind it, and nothing in high contrast: " + patterns.join(" "))
        ShellSettings.highContrast = false
        root._check(worst === "" && plain, "the neutral greys lean to the accent's hue at their own lightness, and stay plain beside a grey one:" + worst)
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    function _checkAccentContrast(): void {
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent",
            "highContrast", "baseTone", "barOpacity", "surfaceBlur", "popupMatchBarOpacity",
            "matugenAccentBalance", "matugenAccentRole"]
        const saved = keys.map(key => ShellSettings[key])
        const paletteWas = MatugenTheme._palette
        ShellSettings.reduceMotion = true
        ShellSettings.neutralAccentAuto = false
        ShellSettings.matugenAccentBalance = false
        ShellSettings.matugenAccentRole = "primary"
        ShellSettings.surfaceBlur = true
        ShellSettings.popupMatchBarOpacity = true
        const marker = workspaceMarkerFactory.createObject(barFixtureHost)
        for (const neutral of [true, false]) for (const hc of [false, true])
        for (const opacity of [1, 0.62]) for (const tone of ["black", "charcoal", "graphite"])
        for (const color of ["#000000", "#111111", "#103323", "#23509a", "#9babe9", "#ffffff"]) {
            ShellSettings.neutralTheme = neutral
            ShellSettings.highContrast = hc
            ShellSettings.barOpacity = opacity
            ShellSettings.baseTone = tone
            ShellSettings.neutralAccent = color
            MatugenTheme._palette = Object.assign({}, paletteWas, { accent: color })
            const context = [neutral, hc, opacity, tone, color].join("/")
            root._check(Qt.colorEqual(Theme.accent, Qt.color(color))
                    && Theme.contrastRatio(Theme.barAccent, Theme.background) >= (hc ? 6.99 : 4.49)
                    && marker && Qt.colorEqual(marker.tint, Theme.barAccentMark),
                "bar indicators stay readable without changing the chosen accent: " + context)
            const barOverWhite = Theme.mix(Qt.color("#ffffff"), Theme.background, Math.max(Theme.panelOpacity, Theme.glassFloor))
            const barOverBlack = Theme.mix(Qt.color("#000000"), Theme.background, Math.max(Theme.panelOpacity, Theme.glassFloor))
            let mark = Infinity
            for (const ink of [Theme.barAccentMark, Theme.barError, Theme.barWarning, Theme.barSuccess])
                for (const bar of [barOverWhite, barOverBlack]) mark = Math.min(mark, Theme.contrastRatio(ink, bar))
            root._check(mark >= (hc ? 4.49 : 2.99),
                "the bar's marks and status glyphs hold a shape's contrast over light and dark wallpapers: "
                    + context + " contrast " + mark)
            // a mark asks less than a label, so it keeps at least the colour the label does
            root._check(Theme.lchOf(Theme.barAccentMark).C >= Theme.lchOf(Theme.barAccent).C - 0.5,
                "a bar mark keeps at least its label's colour: " + context)
            root._check(Theme.contrastRatio(Theme.barAccent, barOverWhite) >= (hc ? 6.99 : 4.49)
                    && Theme.contrastRatio(Theme.barText, barOverWhite) >= (hc ? 6.99 : 4.49)
                    && Theme.contrastRatio(Theme.barText, barOverBlack) >= (hc ? 6.99 : 4.49)
                    && Theme.contrastRatio(Theme.barSubtext, barOverWhite) >= (hc ? 6.99 : 2.99)
                    && Theme.contrastRatio(Theme.barSubtext, barOverBlack) >= (hc ? 6.99 : 2.99),
                "bar labels and accents remain readable over light and dark wallpapers: " + context)
            let lowest = Infinity
            for (const hovered of [false, true]) for (const pressed of [false, true]) {
                const knob = Theme.controlKnobFill(Theme.accent, true, hovered, pressed)
                const track = Theme.switchTrackFill(Theme.accent, true, hovered, pressed)
                for (const backdrop of ["#000000", "#ffffff"]) {
                    const card = Theme.glass
                        ? Theme.mix(Theme.mix(Qt.color(backdrop), Theme.background, Theme.popupOpacity),
                            Theme.text, Theme._cardK)
                        : Theme.menuCardSolid
                    lowest = Math.min(lowest, Theme.contrastRatio(knob, Theme.mix(card, track, track.a)))
                }
            }
            root._check(lowest >= 2.99,
                "selected switch knobs survive hover, press and light or dark glass backdrops: "
                    + context + " contrast " + lowest)
        }
        if (marker) marker.destroy()
        MatugenTheme._palette = paletteWas
        // restore motion last so returning to the original palette is immediate
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    // contrast used to be bought with an srgb blend toward white, which greys a colour on the way
    function _checkContrastKeepsHue(): void {
        const hueGap = (a, b) => { const d = Math.abs(Theme.lchOf(a).h - Theme.lchOf(b).h); return Math.min(d, 360 - d) }
        // a see-through bar over a white wallpaper: the mid grey a label has to clear by 4.5:1
        const grey = Qt.color("#717273"), dark = Qt.color("#060708")
        // what the srgb blend left of the same ink at the same contrast
        const blended = ink => {
            let low = 0, high = 1
            for (let i = 0; i < 12; i++) {
                const middle = (low + high) / 2
                if (Theme.contrastRatio(Theme.blend(ink, Qt.color("white"), middle), grey) >= 4.5) high = middle
                else low = middle
            }
            return Theme.blend(ink, Qt.color("white"), high)
        }
        for (const hex of ["#b4d087", "#8fd6a8", "#e6c26a", "#ffb4a8", "#b9c3ff", "#d9b9ff"]) {
            const ink = Qt.color(hex)
            const lifted = Theme._readableAcross(ink, dark, grey, 4.5)
            root._check(Theme.contrastRatio(lifted, grey) >= 4.49 && hueGap(lifted, ink) < 4
                    && Theme.lchOf(lifted).C >= Theme.lchOf(blended(ink)).C - 0.3,
                "a lifted accent keeps its hue and no less colour than a blend toward white: " + hex
                    + " -> " + lifted + " chroma " + Theme.lchOf(lifted).C.toFixed(1))
        }
        const green = Theme._readableAcross(Qt.color("#b4d087"), dark, grey, 4.5)
        root._check(Theme.lchOf(green).C >= 20 && Theme.lchOf(blended(Qt.color("#b4d087"))).C < 8,
            "a green accent lifted to a label's contrast is still green, where the blend left an off-white: "
                + green + " chroma " + Theme.lchOf(green).C.toFixed(1))
        for (const hex of ["#ffb4a8", "#b9c3ff", "#d9b9ff", "#dd92a2", "#d4ad77"]) {
            const ink = Qt.color(hex)
            const mark = Theme._readableAcross(ink, dark, grey, 3.0)
            root._check(Theme.contrastRatio(mark, grey) >= 2.99 && hueGap(mark, ink) < 4
                    && Theme.lchOf(mark).C >= Theme.lchOf(ink).C * 0.8,
                "a mark's 3:1 leaves an accent its colour on a see-through bar: " + hex
                    + " -> " + mark + " chroma " + Theme.lchOf(mark).C.toFixed(1))
        }
        // the same split on the live theme: a see-through bar's mark keeps the accent its label has to give up
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent", "highContrast",
            "baseTone", "barOpacity"]
        const saved = keys.map(key => ShellSettings[key])
        ShellSettings.reduceMotion = true
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = false
        ShellSettings.highContrast = false
        ShellSettings.baseTone = "charcoal"
        ShellSettings.barOpacity = 0.58
        for (const hex of ["#b9c3ff", "#ffb4a8", "#c99fd3"]) {
            ShellSettings.neutralAccent = hex
            const accent = Theme.lchOf(Theme.accent), mark = Theme.lchOf(Theme.barAccentMark)
            root._check(mark.C >= accent.C * 0.8 && Theme.lchOf(Theme.barAccent).C <= mark.C + 0.5
                    && hueGap(Theme.barAccentMark, Theme.accent) < 4,
                "a see-through bar's marks keep the accent's colour: " + hex + " -> " + Theme.barAccentMark
                    + " chroma " + mark.C.toFixed(1) + " of " + accent.C.toFixed(1))
        }
        // under the popups' floor no ink reads over a white wallpaper, white text included: a 40% bar kept solving for one
        // and drew its accent and captions white while the menu kept the theme
        ShellSettings.baseTone = "graphite"
        ShellSettings.neutralAccent = "#cca870"
        ShellSettings.barOpacity = Theme.glassFloor
        const atFloor = [Theme.barAccentMark, Theme.barAccent, Theme.barSubtext].map(String)
        ShellSettings.barOpacity = 0.4
        const clear = Theme.lchOf(Theme.barAccentMark)
        root._check(Theme.glassFloor > 0.5
                && JSON.stringify([Theme.barAccentMark, Theme.barAccent, Theme.barSubtext].map(String)) === JSON.stringify(atFloor)
                && clear.C >= Theme.lchOf(Theme.accent).C * 0.8 && hueGap(Theme.barAccentMark, Theme.accent) < 4
                && Theme.lchOf(Theme.barSubtext).L < Theme.lchOf(Theme.barText).L - 5,
            "a bar clearer than the popups' floor keeps the accent and its captions as at the floor: "
                + Theme.barAccentMark + " for " + Theme.accent + ", floor " + Theme.glassFloor.toFixed(2))
        ShellSettings.baseTone = "charcoal"
        ShellSettings.barOpacity = 0.58
        // an alert's tint arrives on the bar as a value: the icon and level are marks, the words a label
        const overWhite = Theme.mix(Qt.color("#ffffff"), Theme.background, Math.max(Theme.panelOpacity, Theme.glassFloor))
        const alert = Qt.color("#dd92a2")
        root._check(Theme.contrastRatio(Theme.barInk(alert, false), overWhite) >= 2.99
                && Theme.contrastRatio(Theme.barInk(alert, true), overWhite) >= 4.49
                && Theme.contrastRatio(alert, overWhite) < 2.99
                && Theme.lchOf(Theme.barInk(alert, false)).C >= Theme.lchOf(alert).C * 0.8,
            "an alert's tint is lifted for the bar it lands on, as a mark and as a label")
        ShellSettings.barOpacity = 1
        root._check(Qt.colorEqual(Theme.barAccentMark, Theme.accent) && Qt.colorEqual(Theme.barAccent, Theme.accent)
                && Qt.colorEqual(Theme.barInk(alert, false), alert) && Qt.colorEqual(Theme.barInk(alert, true), alert),
            "an opaque bar leaves the accent and an alert's tint alone, mark and label")
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
        // dark ink on a pale surface walks down, not up, and a translucent ink keeps its alpha
        const pale = Qt.color("#eeeeee")
        const down = Theme.readableText(Qt.color("#c9a227"), pale, 4.5)
        const sheer = Theme.readableText(Qt.rgba(0.6, 0.6, 0.65, 0.85), Qt.color("#68696b"), 3.0)
        root._check(Theme.contrastRatio(down, pale) >= 4.49 && Theme.lchOf(down).L < Theme.lchOf(Qt.color("#c9a227")).L
                && hueGap(down, Qt.color("#c9a227")) < 4 && Math.abs(sheer.a - 0.85) < 0.001
                && Theme.contrastRatio(sheer, Qt.color("#68696b")) >= 2.99,
            "ink on a pale surface darkens along its hue, and a translucent ink keeps its alpha")
        const grayInk = Theme.readableText(Qt.color("#777777"), Qt.color("#777777"), 4.5)
        root._check(Theme.lchOf(grayInk).C < 1.5 && Theme.contrastRatio(grayInk, Qt.color("#777777")) >= 4.49,
            "a colourless ink stays colourless when lifted")
    }

    // ink on a see-through popup has two backdrops to survive, a white window and a dark one. Solved against
    // the worse alone, white text put that backdrop at mid grey, where black beats white by a hair
    // the accent drawn as a word or a glyph: every accent the theme can choose, on glass and opaque
    function _checkAccentInk(): void {
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent", "highContrast", "baseTone",
            "barOpacity", "surfaceBlur", "popupMatchBarOpacity", "matugenAccentBalance", "matugenAccentRole", "matugenDepth"]
        const saved = keys.map(key => ShellSettings[key])
        const paletteWas = MatugenTheme._palette
        ShellSettings.reduceMotion = true
        ShellSettings.surfaceBlur = true
        ShellSettings.highContrast = false
        ShellSettings.barOpacity = 0.58
        ShellSettings.matugenDepth = "none"
        const dark = { background: "#121318", surface: "#1e1f25", text: "#e3e1e9", subtext: "#c6c5d0", accent: "#b9c3ff",
            error: "#ffb4ab", warning: "#e5bad8", success: "#c3c5dd" }
        const light = { background: "#fbf8ff", surface: "#efedf4", text: "#1b1b21", subtext: "#46464f", accent: "#525a92",
            error: "#ba1a1a", warning: "#77536d", success: "#5b5d72" }
        const cases = []
        for (const preset of Theme.neutralAccentPresets)
            cases.push({ neutral: true, auto: false, accent: preset.color, palette: dark, name: preset.name, preset: true })
        // a dark custom hex sinks under 3:1 even on an opaque menu
        for (const custom of ["#23509a", "#103323"])
            cases.push({ neutral: true, auto: false, accent: custom, palette: dark, name: "custom " + custom })
        cases.push({ neutral: true, auto: true, palette: dark, name: "auto" })
        for (const palette of [dark, light]) for (const role of ["primary", "secondary", "tertiary"])
            for (const balance of [false, true])
                cases.push({ neutral: false, auto: true, palette, role, balance,
                    name: (palette === light ? "light " : "") + role + (balance ? " balanced" : "") })
        const white = Qt.rgba(1, 1, 1, 1), black = Qt.rgba(0, 0, 0, 1)
        const lowestFor = ink => Theme.glass
            ? Math.min(Theme.contrastRatio(ink, Theme._controlOverBackdrop(Theme.background, Theme.text, Theme.popupOpacity, white)),
                Theme.contrastRatio(ink, Theme._controlOverBackdrop(Theme.background, Theme.text, Theme.popupOpacity, black)))
            : Theme.contrastRatio(ink, Theme._glassWorst)
        const hueGap = (a, b) => Math.abs(((a - b) % 360 + 540) % 360 - 180)
        const failed = { reads: [], hue: [], chosen: [], own: [], opaque: [], inkFor: [] }
        let liftedRuns = 0, runs = 0
        for (const glass of [true, false]) for (const tone of ["black", "charcoal"]) for (const c of cases) {
            ShellSettings.popupMatchBarOpacity = glass
            ShellSettings.baseTone = tone
            ShellSettings.neutralTheme = c.neutral
            ShellSettings.neutralAccentAuto = c.auto
            if (c.accent) ShellSettings.neutralAccent = c.accent
            ShellSettings.matugenAccentRole = c.role ?? "primary"
            ShellSettings.matugenAccentBalance = c.balance ?? false
            MatugenTheme._palette = c.palette
            runs++
            const context = (glass ? "glass/" : "opaque/") + tone + "/" + c.name
            const ink = Theme.accentInk, accent = Theme.accent
            const reads = lowestFor(ink)
            if (!(reads >= 2.99)) failed.reads.push(context + " " + reads.toFixed(2))
            const inkLch = Theme.lchOf(ink), accentLch = Theme.lchOf(accent)
            if (accentLch.C >= 4 && inkLch.C >= 4 && hueGap(inkLch.h, accentLch.h) > 4) failed.hue.push(context)
            if (!Qt.colorEqual(accent, Theme._tAccent) || (c.accent && !Qt.colorEqual(accent, Qt.color(c.accent))))
                failed.chosen.push(context)
            if (lowestFor(accent) >= 3.0 && !Qt.colorEqual(ink, accent)) failed.own.push(context)
            if (!glass && c.preset && !Qt.colorEqual(ink, accent)) failed.opaque.push(context)
            if (!Qt.colorEqual(Theme.inkFor(accent), ink) || !Qt.colorEqual(Theme.inkFor(Theme.error), Theme.error)
                    || !Qt.colorEqual(Theme.inkFor(Theme.warning), Theme.warning)
                    || !Qt.colorEqual(Theme.inkFor(Theme.success), Theme.success))
                failed.inkFor.push(context)
            if (!Qt.colorEqual(ink, accent)) liftedRuns++
        }
        root._check(runs === 92 && failed.reads.length === 0,
            "the accent as a word or a glyph holds 3:1 for every accent on glass and opaque: " + failed.reads.join(", "))
        root._check(failed.hue.length === 0, "the accent's ink keeps its hue: " + failed.hue.join(", "))
        root._check(failed.chosen.length === 0, "the chosen accent itself never moves: " + failed.chosen.join(", "))
        root._check(failed.own.length === 0 && failed.opaque.length === 0 && liftedRuns > 0,
            "an accent that already reads is its own ink, so every preset on an opaque menu draws as before: "
                + failed.own.concat(failed.opaque).join(", ") + " (lifted " + liftedRuns + ")")
        root._check(failed.inkFor.length === 0,
            "a control's tint as ink: the accent takes its ink, status colours stay as they are: " + failed.inkFor.join(", "))

        // real controls draw their words and glyphs with the ink and keep the accent for their fills
        ShellSettings.popupMatchBarOpacity = true
        ShellSettings.baseTone = "black"
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = false
        ShellSettings.neutralAccent = "#9babe9"
        // a Text keeps its colour in 8 bits a channel
        const near = (a, b) => Math.abs(a.r - b.r) < 0.003 && Math.abs(a.g - b.g) < 0.003
            && Math.abs(a.b - b.b) < 0.003 && Math.abs(a.a - b.a) < 0.003
        const row = controlRowFactory.createObject(barFixtureHost, { glyph: "󰂯", active: true })
        const glyph = row ? root._findTrayNode(row, item => item.text === "󰂯") : null
        const option = inlineOptionFactory.createObject(barFixtureHost, { selected: true })
        const mark = option ? root._findTrayNode(option, item => item.text === "󰄬") : null
        const card = updateStatusFactory.createObject(barFixtureHost, { status: "Probe status", statusColor: Theme.accent })
        const words = card ? root._findTrayNode(card, item => item.text === "Probe status") : null
        const lifted = !Qt.colorEqual(Theme.accentInk, Theme.accent)
        root._check(lifted && glyph !== null && near(glyph.color, Theme.withAlpha(Theme.accentInk, 0.95)),
            "an active control row draws its glyph with the accent's ink")
        root._check(lifted && mark !== null && near(mark.color, Theme.accentInk),
            "a selected option draws its check mark with the accent's ink")
        root._check(lifted && words !== null && near(words.color, Theme.withAlpha(Theme.accentInk, 0.9)),
            "an update card in the accent draws its status line with the accent's ink")
        if (row) row.destroy()
        if (option) option.destroy()
        if (card) card.destroy()
        MatugenTheme._palette = paletteWas
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    // a warning in Gold, a success in Leaf, an error in Coral, or any of them under an auto accent off a wallpaper
    // of the same hue, drew in the accent's own colour; on the bar an urgent workspace then read as the active one
    function _checkStatusApart(): void {
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "neutralAccent", "highContrast", "baseTone",
            "barOpacity", "matugenAccentBalance", "matugenAccentRole"]
        const saved = keys.map(key => ShellSettings[key])
        const paletteWas = MatugenTheme._palette
        ShellSettings.reduceMotion = true
        ShellSettings.highContrast = false
        ShellSettings.baseTone = "black"
        ShellSettings.barOpacity = 0.58
        ShellSettings.matugenAccentBalance = false
        const chromaGap = (a, b) => { const x = Theme._labOf(a), y = Theme._labOf(b); return Math.hypot(x.a - y.a, x.b - y.b) }
        // matugen 4.2 off an orange and a red source colour; the red one's error sits 1.5 from its primary
        const warm = { background: "#1a110e", surface: "#271d1a", text: "#f1dfd9", subtext: "#d8c2bb", accent: "#ffb59b",
            error: "#ffb4ab", warning: "#d5c68e", success: "#e7beaf" }
        const red = { background: "#1a1110", surface: "#271d1c", text: "#f1dedd", subtext: "#d8c2bf", accent: "#ffb3ad",
            error: "#ffb4ab", warning: "#e1c28c", success: "#e7bdb9" }
        const cases = Theme.neutralAccentPresets.map(p => ({ neutral: true, accent: p.color, name: p.name, palette: warm }))
        for (const palette of [warm, red]) for (const role of ["primary", "secondary"])
            cases.push({ neutral: false, role, palette, name: (palette === red ? "red " : "warm ") + role })
        const close = [], bar = [], moved = [], crowded = []
        for (const c of cases) {
            ShellSettings.neutralTheme = c.neutral
            ShellSettings.neutralAccentAuto = false
            if (c.accent) ShellSettings.neutralAccent = c.accent
            ShellSettings.matugenAccentRole = c.role ?? "primary"
            MatugenTheme._palette = c.palette
            // a turned status colour keeps clear of the other two, or stays at least as far as the palette had them
            const pairGap = list => Math.min(chromaGap(list[0], list[1]), chromaGap(list[0], list[2]), chromaGap(list[1], list[2]))
            const before = pairGap([Theme._errorSource, Theme._warningSource, Theme._successSource])
            const after = pairGap([Theme._tErrorBase, Theme._tWarningBase, Theme._tSuccessBase])
            if (after < Math.min(before, Theme._statusGap) - 0.5)
                crowded.push(c.name + " " + before.toFixed(1) + " -> " + after.toFixed(1))
            const pairs = [[Theme._tErrorBase, Theme.barError, Qt.color("#dd92a2")],
                [Theme._tWarningBase, Theme.barWarning, Theme._warnAnchor],
                [Theme._tSuccessBase, Theme.barSuccess, Theme._okAnchor]]
            for (const [base, mark, anchor] of pairs) {
                if (chromaGap(base, Theme.accent) < Theme._statusGap - 0.5) close.push(c.name + " " + base)
                if (chromaGap(mark, Theme.barAccentMark) < Theme._statusGap * 0.8) bar.push(c.name + " " + mark)
                if (!c.neutral) continue
                // an accent clear of the anchor leaves it exactly as it was; a moved one keeps its lightness, so its contrast
                const clear = chromaGap(anchor, Theme.accent) >= Theme._statusGap
                if (clear ? !Qt.colorEqual(base, anchor) : Math.abs(Theme.lchOf(base).L - Theme.lchOf(anchor).L) > 0.6)
                    moved.push(c.name + " " + anchor + " -> " + base)
            }
        }
        root._check(close.length === 0, "status colours keep clear of the accent on every preset and wallpaper role: "
            + close.join(", "))
        root._check(bar.length === 0, "a see-through bar's status marks keep clear of its accent marks: " + bar.join(", "))
        root._check(crowded.length === 0, "a status colour turned off the accent keeps clear of the other two: "
            + crowded.join(", "))
        root._check(moved.length === 0, "an accent clear of a status colour leaves it as it was, a moved one keeps its "
            + "lightness: " + moved.join(", "))
        MatugenTheme._palette = paletteWas
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    // a wallpaper's palette eases every token, so local fades stand down for it; high contrast and the colour source flip
    // the formulas themselves, which no token eases, and a switch's knob snapped from the accent to grey without them
    function _checkModeSwitchFades(): void {
        const keys = ["reduceMotion", "highContrast", "neutralTheme", "neutralAccentAuto"]
        const saved = keys.map(key => ShellSettings[key])
        const paletteWas = MatugenTheme._palette
        ShellSettings.reduceMotion = false
        // either source takes this palette's accent; switching the source here would itself open a mode switch
        ShellSettings.neutralAccentAuto = true
        MatugenTheme._palette = { background: "#121318", surface: "#1e1f25", text: "#e3e1e9", subtext: "#c6c5d0",
            accent: "#b9c3ff", error: "#ffb4ab", warning: "#e5bad8", success: "#c3c5dd" }
        const wallpaper = Theme.paletteShifting
        ShellSettings.highContrast = !ShellSettings.highContrast
        const contrast = Theme.paletteShifting
        // the outlines' own lines blend between both forms and set off from where they were
        const contrastLines = Math.abs(Theme._hcK - (ShellSettings.highContrast ? 1 : 0)) > 0.5
        ShellSettings.highContrast = !ShellSettings.highContrast
        ShellSettings.neutralTheme = !ShellSettings.neutralTheme
        const source = Theme.paletteShifting
        const sourceLines = Math.abs(Theme._nK - (ShellSettings.neutralTheme ? 1 : 0)) > 0.5
        root._check(wallpaper && !contrast && !source,
            "a wallpaper's palette stands local colour fades down; a high contrast or source switch keeps them: "
                + [wallpaper, contrast, source].join(" "))
        root._check(contrastLines && sourceLines, "a high contrast or source switch eases the outlines' lines")
        // without motion the blend lands on each form exactly
        ShellSettings.reduceMotion = true
        ShellSettings.highContrast = true
        const hcExact = Qt.colorEqual(Theme.menuCardBorder, Theme.withAlpha(Theme.text, Theme.lineAlpha(0.22)))
        ShellSettings.highContrast = false
        ShellSettings.neutralTheme = true
        const neutralExact = Qt.colorEqual(Theme.menuCardBorder, Theme.withAlpha(Theme._lineBase, Theme.lineAlpha(0.105)))
            && Qt.colorEqual(Theme.outline, Theme.withAlpha(Theme._lineBase, Theme.lineAlpha(0.14)))
        root._check(hcExact && neutralExact, "with reduce motion, a mode switch sets the lines at once and exactly: "
            + [hcExact, neutralExact].join(" "))
        MatugenTheme._palette = paletteWas
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    function _checkGlassInks(): void {
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "highContrast", "baseTone", "barOpacity",
            "surfaceBlur", "popupMatchBarOpacity", "matugenAccentBalance", "matugenAccentRole", "matugenDepth"]
        const saved = keys.map(key => ShellSettings[key])
        const paletteWas = MatugenTheme._palette
        ShellSettings.reduceMotion = true
        ShellSettings.surfaceBlur = true
        ShellSettings.popupMatchBarOpacity = true
        ShellSettings.barOpacity = 0.58
        ShellSettings.highContrast = false
        ShellSettings.matugenAccentBalance = false
        ShellSettings.matugenAccentRole = "primary"
        const palettes = [
            // matugen at --contrast 1: pure white text
            { background: "#101410", surface: "#1c211b", text: "#ffffff", subtext: "#d6dcd0", accent: "#e8f4e0",
              error: "#ffece9", warning: "#d0f8ff", success: "#e6f3de" },
            { background: "#1a1110", surface: "#271d1c", text: "#f1dfdc", subtext: "#d8c2be", accent: "#ffb4a8",
              error: "#ffb4ab", warning: "#dec48c", success: "#e7bdb6" },
            { background: "#121318", surface: "#1e1f25", text: "#e3e1e9", subtext: "#c6c5d0", accent: "#b9c3ff",
              error: "#ffb4ab", warning: "#e5bad8", success: "#c3c5dd" },
            { background: "#fbf8ff", surface: "#efedf4", text: "#1b1b21", subtext: "#46464f", accent: "#525a92",
              error: "#ba1a1a", warning: "#77536d", success: "#5b5d72" },
            { background: "#fff8f6", surface: "#fceae6", text: "#231918", subtext: "#534341", accent: "#904a40",
              error: "#ba1a1a", warning: "#725b2e", success: "#775651" }
        ]
        const white = Qt.rgba(1, 1, 1, 1), black = Qt.rgba(0, 0, 0, 1)
        for (const neutral of [false, true]) for (const palette of palettes)
        for (const depth of ["none", "deeper"]) {
            ShellSettings.neutralTheme = neutral
            ShellSettings.neutralAccentAuto = true
            ShellSettings.matugenDepth = depth
            ShellSettings.baseTone = depth === "none" ? "graphite" : "black"
            MatugenTheme._palette = palette
            const context = (neutral ? "neutral/" : "wallpaper/") + palette.accent + "/" + depth
            let lowest = Infinity, lowestInk = ""
            const inks = { subtext: Theme.subtext, detail: Theme.menuTextDetail, dependency: Theme.menuTextWarning,
                quiet: Theme.menuTextQuiet, accent: Theme.accentInk, error: Theme.error, warning: Theme.warning,
                success: Theme.success }
            for (const backdrop of [white, black]) {
                const control = Theme._controlOverBackdrop(Theme.background, Theme.text, Theme.popupOpacity, backdrop)
                for (const name in inks) {
                    const contrast = Theme.contrastRatio(inks[name], control)
                    if (contrast < lowest) { lowest = contrast; lowestInk = name }
                }
            }
            root._check(Theme.glass && lowest >= 2.99,
                "captions and status colours on glass read over a white window and a dark one: " + context
                    + " " + lowestInk + " " + lowest)
            root._check(Theme.contrastRatio(Theme.menuTextQuiet, Theme.background)
                    <= Theme.contrastRatio(Theme.menuTextDetail, Theme.background) + 0.01,
                "a quiet caption is never louder than the descriptions it sits among: " + context)
            // a dark menu's caption is lighter than its base and a light menu's darker, whatever the backdrop
            const lightBase = Theme.luminance(Theme.background) > 0.5
            root._check((Theme.luminance(Theme.subtext) > Theme.luminance(Theme.background)) !== lightBase
                    && (Theme.luminance(Theme.menuTextDetail) > Theme.luminance(Theme.background)) !== lightBase,
                "captions on glass stay on their text's side of the base: " + context)
        }
        // an opaque popup leaves every status colour exactly as the palette gave it
        ShellSettings.popupMatchBarOpacity = false
        ShellSettings.neutralTheme = false
        // dim enough that a glass solve would lift it, under an accent far enough off red to leave it alone
        const dim = Object.assign({}, palettes[2], { error: "#6a3b3d" })
        MatugenTheme._palette = dim
        root._check(!Theme.glass && Qt.colorEqual(Theme.error, dim.error)
                && Qt.colorEqual(Theme.subtext, Theme._tSubtextSolid),
            "an opaque popup keeps the palette's own status colours and caption")
        // matugen --contrast -1: its caption arrives near 4:1, and the hierarchy sink took it under 3:1
        const quiet = { background: "#16121b", surface: "#221e28", text: "#a8a0ae", subtext: "#87808e",
            accent: "#a974ff", error: "#ff5449", warning: "#af82ae", success: "#a188ac" }
        for (const depth of ["none", "deep", "deeper"]) {
            MatugenTheme._palette = quiet
            ShellSettings.matugenDepth = depth
            const caption = Theme.contrastRatio(Theme.subtext, Theme.menuControlSolid)
            root._check(caption >= 2.99 && Theme.contrastRatio(Theme._tSubtextSolid, Theme.menuControlSolid) < 2.999
                    && Theme.contrastRatio(Theme.text, Theme.menuControlSolid)
                        > Theme.contrastRatio(Theme.subtext, Theme.menuControlSolid),
                "a low-contrast palette's caption stops sinking where it still reads, under its label: "
                    + depth + " " + caption)
        }
        MatugenTheme._palette = paletteWas
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    // matugen in light mode. Depth used to sink the base under dark ink, and high contrast forced white onto it
    function _checkLightPalette(): void {
        const keys = ["reduceMotion", "neutralTheme", "neutralAccentAuto", "highContrast", "baseTone", "barOpacity",
            "popupMatchBarOpacity", "matugenAccentBalance", "matugenAccentRole", "matugenDepth"]
        const saved = keys.map(key => ShellSettings[key])
        const paletteWas = MatugenTheme._palette
        ShellSettings.reduceMotion = true
        ShellSettings.popupMatchBarOpacity = false
        ShellSettings.barOpacity = 1
        ShellSettings.neutralTheme = false
        const palettes = [
            { background: "#fbf8ff", surface: "#efedf4", text: "#1b1b21", subtext: "#46464f", accent: "#525a92",
              error: "#ba1a1a", warning: "#77536d", success: "#5b5d72" },
            { background: "#fff8f6", surface: "#fceae6", text: "#231918", subtext: "#534341", accent: "#904a40",
              error: "#ba1a1a", warning: "#725b2e", success: "#775651" },
            { background: "#fdf8f8", surface: "#f1eded", text: "#1c1b1b", subtext: "#444748", accent: "#5f5e5e",
              error: "#ba1a1a", warning: "#5f5e5e", success: "#5f5e5e" }
        ]
        for (const palette of palettes) for (const depth of ["none", "deep", "deeper"]) for (const hc of [false, true])
        for (const balance of [false, true]) {
            MatugenTheme._palette = palette
            ShellSettings.matugenDepth = depth
            ShellSettings.highContrast = hc
            ShellSettings.matugenAccentBalance = balance
            const context = [palette.accent, depth, hc, balance].join("/")
            root._check(Theme.paletteLight && Theme._depthK === 0, "a light palette keeps its own base: " + context)
            let lowest = Infinity
            for (const surface of [Theme.menuCardSolid, Theme.menuControlSolid])
                for (const ink of [Theme.text, Theme.subtext, Theme.menuTextDetail, Theme.accent, Theme.error,
                    Theme.warning, Theme.success, Theme.barText, Theme.barAccent])
                    lowest = Math.min(lowest, Theme.contrastRatio(ink, surface))
            root._check(lowest >= 3.99, "text stays readable on a light palette: " + context + " contrast " + lowest)
        }
        const light = palettes[0]
        MatugenTheme._palette = light
        ShellSettings.highContrast = false
        ShellSettings.matugenAccentBalance = false
        const floor = Theme._solveGlassFloor(light.background, light.text, 4.5)
        root._check(Theme.contrastRatio(light.text,
                Theme._controlOverBackdrop(light.background, light.text, floor, Qt.rgba(0, 0, 0, 1))) >= 4.49,
            "light glass holds its text over a dark window, its worst backdrop")
        // the same palette as the neutral base's accent source: its accent was made for a light base
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = true
        ShellSettings.matugenAccentRole = "tertiary"
        root._check(Qt.colorEqual(Theme.accent, Theme.sourcedAccent(light.warning))
                && !Qt.colorEqual(Theme.accent, Theme.sourcedAccent(light.accent)),
            "Neutral with Auto applies the same Matugen accent role as Wallpaper")
        ShellSettings.matugenAccentRole = "primary"
        for (const palette of palettes) for (const tone of ["black", "charcoal", "graphite"]) {
            MatugenTheme._palette = palette
            ShellSettings.baseTone = tone
            root._check(!Theme.paletteLight && Theme.contrastRatio(Theme.accent, Theme.menuCardSolid) >= 4.5,
                "a light palette's accent stays readable on the neutral base: " + palette.accent + "/" + tone)
        }
        // and a dark palette is left exactly as it was
        const dark = { background: "#1a1110", surface: "#271d1c", text: "#f1dfdc", subtext: "#d8c2be", accent: "#ffb4a8",
            error: "#ffb4ab", warning: "#dec48c", success: "#e7bdb6" }
        MatugenTheme._palette = dark
        ShellSettings.neutralTheme = false
        ShellSettings.matugenDepth = "deeper"
        ShellSettings.matugenAccentBalance = false
        root._check(!Theme.paletteLight && Theme._depthK === 0.80 && Qt.colorEqual(Theme.accent, dark.accent)
                && Theme._accentPresetL === 70.8,
            "a dark palette keeps its depth, accent and balance target")
        MatugenTheme._palette = paletteWas
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    function _checkMenuContrast(): void {
        root._check(Math.abs(Theme.contrastRatio(Qt.color("white"), Qt.color("black")) - 21) < 0.001
                && Math.abs(Theme.contrastRatio(Qt.rgba(1, 1, 1, 0), Qt.color("black")) - 1) < 0.001,
            "menu contrast measurement composites translucent text over its reference surface")
        root._check(Qt.colorEqual(Theme.readableText(Qt.color("white"), Qt.color("black"), 4.5), Qt.color("white")),
            "already legible menu text keeps its exact color")
        for (const surface of [Qt.color("#111111"), Qt.color("#eeeeee")]) {
            const readable = Theme.readableText(surface, surface, 4.5)
            root._check(Theme.contrastRatio(readable, surface) >= 4.5,
                "low-contrast text gains only the contrast it needs on light and dark surfaces")
        }
        const saved = [ShellSettings.neutralTheme, ShellSettings.highContrast,
            ShellSettings.baseTone, ShellSettings.matugenDepth, ShellSettings.reduceMotion]
        ShellSettings.reduceMotion = true
        for (const neutral of [true, false]) {
            ShellSettings.neutralTheme = neutral
            for (const hc of [false, true]) {
                ShellSettings.highContrast = hc
                for (let i = 0; i < 3; i++) {
                    ShellSettings.baseTone = ["black", "charcoal", "graphite"][i]
                    ShellSettings.matugenDepth = ["deeper", "deep", "none"][i]
                    root._check(Theme.contrastRatio(Theme.menuTextDetail, Theme.menuControlSolid) >= 4.5
                            && Theme.contrastRatio(Theme.menuTextDetail, Theme.menuCardSolid) >= 4.5
                            && Theme.contrastRatio(Theme.menuTextWarning, Theme.menuControlSolid) >= 4.5,
                        "menu caption and dependency contrast holds for " + (neutral ? "neutral" : "wallpaper")
                            + " depth " + i + (hc ? " with high contrast" : ""))
                }
            }
        }
        ShellSettings.neutralTheme = saved[0]
        ShellSettings.highContrast = saved[1]
        ShellSettings.baseTone = saved[2]
        ShellSettings.matugenDepth = saved[3]
        ShellSettings.reduceMotion = saved[4]
    }

    function _runSettingsDiagnosticsProbe(): void {
        const toolsWas = SystemTools._tools
        const readyWas = SystemTools.ready
        const errorWas = SystemTools.lastError
        const lockWas = ShellSettings.lockProvider
        const customWas = ShellSettings.lockCommandCustom
        const nightWas = ShellSettings.nightLightProvider
        const overlayWas = ShellSettings.overlayMonitor
        const tabWas = MenuState.activeTab
        const openWas = MenuState.open
        const sectionWas = MenuState.settingsSection
        // No selected provider is installed; availability must reflect the choice,
        // even when another compatible provider would work automatically.
        SystemTools._tools = ({ "notify-send": true, wlsunset: true })
        SystemTools.ready = true
        SystemTools.lastError = ""
        ShellSettings.lockProvider = "custom"
        ShellSettings.lockCommandCustom = ""
        ShellSettings.nightLightProvider = "hyprsunset"
        const diagnosticsComponent = Qt.createComponent("modules/menu/settings/SettingsMaintenanceSection.qml")
        const diagnostics = diagnosticsComponent.status === Component.Ready
            ? diagnosticsComponent.createObject(root, { width: 360 }) : null
        root._check(diagnostics !== null, "diagnostics builds for behavioral checks")
        if (diagnostics) {
            const alertWarningWas = ShellSettings.osdBatteryWarn
            const alertToolsWas = SystemTools._tools
            const reportsAlerts = issues => issues.some(issue => issue.n === "System alerts")
            const notifySendWorks = !reportsAlerts(diagnostics._attentionIssues)
                && !reportsAlerts(diagnostics._optionalIssues)
            SystemTools._tools = ({ busctl: true })
            const busctlWorks = !reportsAlerts(diagnostics._attentionIssues)
                && !reportsAlerts(diagnostics._optionalIssues)
            SystemTools._tools = ({})
            ShellSettings.osdBatteryWarn = true
            root._check(notifySendWorks && busctlWorks && reportsAlerts(diagnostics._attentionIssues),
                "diagnostics accepts either alert transport and warns when neither can deliver")
            ShellSettings.osdBatteryWarn = alertWarningWas
            SystemTools._tools = alertToolsWas
            const deviceRows = diagnostics._deviceChecks
            root._check(deviceRows.some(row => row.id === "audio") && deviceRows.some(row => row.id === "microphone"),
                "diagnostics describes output and microphone readiness without requiring real audio devices")
            const btRow = deviceRows.find(row => row.id === "bluetooth")
            root._check(!btRow || (btRow.action === "devices") === (Bluetooth.adapterCount > 1),
                "the Bluetooth check links to Devices only when there is a controller to choose there")
            const writeErrorsWas = [Brightness.lastError, DisplayBrightness._writeError, KeyboardBrightness._writeError]
            Brightness.lastError = "Could not set brightness"
            DisplayBrightness._writeError = "Display brightness could not be changed."
            KeyboardBrightness._writeError = "Keyboard light could not be changed. Check UPower permissions."
            DeviceDiagnostics.activate("brightness")
            DeviceDiagnostics.activate("displays")
            DeviceDiagnostics.activate("keyboardBrightness")
            root._check(Brightness.lastError === "" && DisplayBrightness._writeError === ""
                    && KeyboardBrightness._writeError === "",
                "a Diagnostics retry clears a write error that a re-read alone keeps")
            Brightness.lastError = writeErrorsWas[0]
            DisplayBrightness._writeError = writeErrorsWas[1]
            KeyboardBrightness._writeError = writeErrorsWas[2]
            const headlineBefore = diagnostics._attentionCount
            KeyboardBrightness._writeError = "Keyboard light could not be changed."
            const headlineAfter = diagnostics._attentionCount
            const headlineText = diagnostics._healthStatus
            KeyboardBrightness._writeError = writeErrorsWas[2]
            root._check(headlineAfter === headlineBefore + 1 && headlineText.startsWith(headlineAfter + " item"),
                "the health headline counts a device that needs attention, not only missing tools (got "
                    + headlineBefore + " -> " + headlineAfter + ", " + headlineText + ")")
            const summary = DeviceDiagnostics.snapshot()
            root._check(summary.schemaVersion === 1 && summary.audio.name === undefined
                    && summary.bluetooth.name === undefined && summary.network.ssid === undefined
                    && summary.screens.every(screen => screen.name === undefined && screen.serial === undefined),
                "shareable diagnostics omit device names, network names and display serials")
            const copiedWas = Quickshell.clipboardText
            const copyStateWas = DeviceDiagnostics.copyState
            const copyErrorWas = DeviceDiagnostics.copyError
            DeviceDiagnostics.acceptReport(0, true, '{"schemaVersion":1,"runtime":{},"availability":{}}')
            root._check(DeviceDiagnostics.copyState === "failed" && Quickshell.clipboardText === copiedWas,
                "a timed-out diagnostic copy cannot replace the clipboard or claim success")
            DeviceDiagnostics.acceptReport(0, false, "malformed")
            root._check(DeviceDiagnostics.copyState === "failed" && Quickshell.clipboardText === copiedWas,
                "malformed diagnostic output preserves the clipboard and offers an error")
            DeviceDiagnostics.acceptReport(0, false, '{"schemaVersion":1,"runtime":{},"availability":{}}')
            const copiedReport = JSON.parse(Quickshell.clipboardText)
            root._check(DeviceDiagnostics.copyState === "done" && copiedReport.devices.schemaVersion === 1
                    && copiedReport.devices.audio.name === undefined,
                "copying diagnostics adds the current allowlisted device state to a valid versioned report")
            const holding = DeviceDiagnostics._copiedHoldTimer.running
            DeviceDiagnostics._copiedHoldTimer.stop()
            DeviceDiagnostics._copiedHoldTimer.triggered()
            root._check(holding && DeviceDiagnostics.copyState === "",
                "a copied diagnostic report returns to Copy after the same hold as the VPN address")
            Quickshell.clipboardText = copiedWas
            DeviceDiagnostics.copyState = copyStateWas
            DeviceDiagnostics.copyError = copyErrorWas
            root._check(diagnostics._attentionIssues.some(issue =>
                    issue.n === "Screen lock unavailable" && issue.a === "devices")
                    && diagnostics._attentionIssues.some(issue =>
                        issue.n === "Night Light unavailable" && issue.a === "devices"),
                "unavailable selected programs link to the page that can fix them")
            ShellSettings.lockProvider = "auto"
            ShellSettings.nightLightProvider = "auto"
            root._check(!diagnostics._attentionIssues.some(issue =>
                    issue.n === "Screen lock unavailable" || issue.n === "Night Light unavailable")
                    && diagnostics._optionalIssues.some(issue => issue.n === "Screen lock")
                    && !diagnostics._optionalIssues.some(issue => issue.n === "Night Light"),
                "automatic providers keep missing add-ons optional and use installed alternatives")
            const lockToolsWas = SystemTools._tools
            SystemTools._tools = Object.assign({}, lockToolsWas, { loginctl: true })
            const loginctlOnly = Settings.autoLockProvider === "loginctl"
                && diagnostics._optionalIssues.some(issue => issue.n === "Screen lock")
            SystemTools._tools = Object.assign({}, lockToolsWas, { loginctl: true, hyprlock: true, swaylock: true })
            root._check(loginctlOnly && !diagnostics._optionalIssues.some(issue => issue.n === "Screen lock"),
                "loginctl alone counts as no screen locker, and an installed locker clears it")
            SystemTools._tools = lockToolsWas
            // a missing wallpaper palette is a fault only where colours read it
            const toolsWas = SystemTools._tools
            const loadWas = MatugenTheme._loadState
            const repairWas = SystemTools.matugenRepairState
            const neutralWas = ShellSettings.neutralTheme
            const autoWas = ShellSettings.neutralAccentAuto
            SystemTools._tools = Object.assign({}, toolsWas, { matugen: true })
            SystemTools.matugenRepairState = ""
            MatugenTheme._loadState = "missing"
            const palette = list => list.some(issue => issue.n === "Wallpaper palette")
            ShellSettings.neutralTheme = true
            ShellSettings.neutralAccentAuto = false
            const neutralQuiet = !palette(diagnostics._attentionIssues) && palette(diagnostics._optionalIssues)
            ShellSettings.neutralAccentAuto = true
            const accentNeeds = palette(diagnostics._attentionIssues) && !palette(diagnostics._optionalIssues)
            ShellSettings.neutralAccentAuto = false
            ShellSettings.neutralTheme = false
            const wallpaperNeeds = palette(diagnostics._attentionIssues)
            ShellSettings.neutralTheme = neutralWas
            ShellSettings.neutralAccentAuto = autoWas
            MatugenTheme._loadState = loadWas
            SystemTools.matugenRepairState = repairWas
            SystemTools._tools = toolsWas
            root._check(neutralQuiet && accentNeeds && wallpaperNeeds,
                "a missing wallpaper palette needs attention only with Wallpaper colours or a wallpaper accent")
            const disclosure = root._findTrayNode(diagnostics, item =>
                item.title === "Optional features" && typeof item._activate === "function")
            root._check(disclosure !== null && !diagnostics._optionalExpanded,
                "optional diagnostics start folded")
            if (disclosure) {
                disclosure._activate()
                root._check(diagnostics._optionalExpanded, "the optional-features row opens its list")
                disclosure._toggleExpanded()
                root._check(!diagnostics._optionalExpanded, "the optional-features chevron folds its list")
            }
            MenuState.setSettingsSection("maintenance")
            MenuState.selectTab(MenuState.settingsTab)
            MenuState.open = true
            const restoreRow = root._findTrayNode(diagnostics, item =>
                item.title === "Restore default settings" && typeof item._activate === "function")
            root._check(restoreRow !== null, "diagnostics exposes the restore-defaults control")
            if (restoreRow) {
                ShellSettings.lockProvider = "custom"
                restoreRow._activate()
                restoreRow._activate()
                root._check(diagnostics._armed && ShellSettings.lockProvider === "custom",
                    "a double-click cannot restore settings")
                diagnostics._armedAtMs = Date.now() - 3001
                restoreRow._activate()
                root._check(diagnostics._armed && ShellSettings.lockProvider === "custom"
                        && Date.now() - diagnostics._armedAtMs < Metrics.confirmGuardMs,
                    "an expired restore prompt rearms before a delayed timer can run")
                diagnostics._armedAtMs = Date.now() + 60000
                restoreRow._activate()
                root._check(diagnostics._armed && diagnostics._armedAtMs <= Date.now()
                        && ShellSettings.lockProvider === "custom",
                    "a backwards clock change restarts the restore prompt")
                diagnostics._disarm()
            }
            diagnostics._armed = true
            MenuState.selectTab(MenuState.homeTab)
            root._check(!diagnostics._armed, "leaving a cached diagnostics page disarms restore defaults")
            diagnostics.destroy()
        }
        diagnosticsComponent.destroy()

        const updatesComponent = Qt.createComponent("modules/menu/settings/SettingsUpdatesSection.qml")
        const updatesPage = updatesComponent.status === Component.Ready
            ? updatesComponent.createObject(root, { width: 360, animationActive: false }) : null
        root._check(updatesPage !== null, "update controls build for confirmation lifecycle checks")
        if (updatesPage) {
            MenuState.selectTab(MenuState.settingsTab)
            MenuState.open = true
            MenuState.setSettingsSection("updates")
            const pendingWas = ShellUpdate.count
            const verifiedWas = ShellUpdate.targetVerified
            const applyErrorWas = ShellUpdate.lastApplyError
            const targetStateWas = {
                targetTag: ShellUpdate.targetTag, targetRevision: ShellUpdate.targetRevision,
                summary: ShellUpdate.summary, pendingCommits: ShellUpdate.pendingCommits
            }
            // keeps the backend unable to apply even if a guard regresses
            ShellUpdate.targetVerified = false
            ShellUpdate.count = 1
            updatesPage._triggerShellAction()
            updatesPage._triggerShellAction()
            root._check(updatesPage._installArmed,
                "a double-click cannot confirm a shell update")
            updatesPage._installArmedAtMs = Date.now() - 10001
            updatesPage._triggerShellAction()
            root._check(updatesPage._installArmed
                    && Date.now() - updatesPage._installArmedAtMs < Metrics.confirmGuardMs,
                "an expired update prompt rearms before a delayed timer can run")
            updatesPage._installArmedAtMs = Date.now() + 60000
            updatesPage._triggerShellAction()
            root._check(updatesPage._installArmed && updatesPage._installArmedAtMs <= Date.now(),
                "a backwards clock change restarts the update prompt")
            updatesPage._disarmInstall()
            ShellUpdate._parse("1\ntarget " + "a".repeat(40) + " v7.8.9 verified\nabc1234 release")
            root._check(ShellUpdate.targetRevision === "a".repeat(40),
                "the update review retains its exact target revision")
            updatesPage._installArmed = true
            ShellUpdate._parse("1\ntarget " + "b".repeat(40) + " v7.8.9 verified\nabc1234 release")
            root._check(!updatesPage._installArmed,
                "changing a reviewed revision cancels confirmation even when its tag and count stay the same")
            updatesPage._disarmInstall()
            for (const key of Object.keys(targetStateWas)) ShellUpdate[key] = targetStateWas[key]
            ShellUpdate.count = pendingWas
            ShellUpdate.targetVerified = verifiedWas
            ShellUpdate.lastApplyError = applyErrorWas
            updatesPage._installArmed = true
            MenuState.setSettingsSection("clock")
            root._check(!updatesPage._installArmed,
                "leaving the system overview cancels an update-install confirmation")
            updatesPage._installArmed = true
            MenuState.selectTab(MenuState.homeTab)
            root._check(!updatesPage._installArmed,
                "leaving cached settings cancels an update-install confirmation")
            updatesPage.destroy()
        }
        updatesComponent.destroy()

        ShellSettings.overlayMonitor = "disconnected-probe-monitor"
        const devicesComponent = Qt.createComponent("modules/menu/settings/SettingsDevicesSection.qml")
        const devicesPage = devicesComponent.status === Component.Ready
            ? devicesComponent.createObject(root, { width: 360 }) : null
        root._check(devicesPage !== null, "devices builds for display recovery checks")
        if (devicesPage) {
            const picker = root._findTrayNode(devicesPage, item => item.key === "overlayMonitor")
            root._check(picker !== null && picker.enabled
                    && picker.model.some(choice => choice.value === ""),
                "a disconnected overlay display stays editable with a Follow focus choice")
            ShellSettings.overlayMonitor = ""
            root._check(devicesPage._hasOverlayChoice === devicesPage._hasMultiScreen,
                "clearing display routing hides the unnecessary single-display picker")
            root._check(root._findTrayNode(devicesPage, item => item.key === "lockProvider") !== null
                    && root._findTrayNode(devicesPage, item => item.key === "nightLightProvider") !== null
                    && root._findTrayNode(devicesPage, item => item.key === "ddcBrightnessEnabled") !== null,
                "system program choices and external brightness live on Devices")
            devicesPage.destroy()
        }
        devicesComponent.destroy()
        const interfaceComponent = Qt.createComponent("modules/menu/settings/SettingsInterfaceSection.qml")
        const interfacePage = interfaceComponent.status === Component.Ready
            ? interfaceComponent.createObject(root, { width: 360 }) : null
        root._check(interfacePage !== null
                && root._findTrayNode(interfacePage, item => item.key === "fontFamily") !== null
                && ["overlayMonitor", "lockProvider", "nightLightProvider", "ddcBrightnessEnabled", "brightnessDevice"]
                    .every(key => root._findTrayNode(interfacePage, item => item.key === key) === null),
            "Interface keeps text and accessibility, and no device or program row")
        if (interfacePage) interfacePage.destroy()
        interfaceComponent.destroy()
        SystemTools._tools = toolsWas
        SystemTools.ready = readyWas
        SystemTools.lastError = errorWas
        ShellSettings.lockProvider = lockWas
        ShellSettings.lockCommandCustom = customWas
        ShellSettings.nightLightProvider = nightWas
        ShellSettings.overlayMonitor = overlayWas
        MenuState.selectTab(tabWas)
        MenuState.open = openWas
        MenuState.setSettingsSection(sectionWas)
    }

    function _checksThemeAndPrimitives(): void {
        const zalgo = "e" + "\u0301".repeat(5000000)
        const started = Date.now()
        const clipped = SafeText.boundedText(zalgo, 512)
        root._check(clipped === "…" && Date.now() - started < 300,
            "a cut walks only to its cap, not through a five-million-mark cluster")
        const england = "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}"
        root._check(SafeText.boundedText("ab" + england + "cd", 6) === "ab…",
            "a cut keeps a subdivision flag's tags with its black flag, or drops the whole flag")
        root._checkFocusHandoff()
        root._checkFocusWalk()
    }

    // a card that takes Down for itself, as the popups' cards do, around a group of controls that can go away
    Component {
        id: focusHandoffFactory
        Window {
            width: 420; height: 300; visible: true
            property alias card: handoffCard
            property alias box: handoffBox
            property alias button: handoffButton
            property alias toggle: handoffToggle
            property alias confirm: handoffConfirm
            property alias other: handoffOther
            property alias scope: handoffScope
            property alias scoped: handoffScoped
            property alias input: handoffInput
            Item {
                id: handoffCard
                anchors.fill: parent
                property int downs: 0
                Keys.onPressed: event => { if (event.key === Qt.Key_Down) { handoffCard.downs++; event.accepted = true } }
                Item {
                    id: handoffBox
                    width: 400; height: 200
                    ActionButton { id: handoffButton; label: "Check" }
                    ToggleRow { id: handoffToggle; y: 40; width: 400; label: "Feature"; checked: true }
                    ConfirmButton { id: handoffConfirm; y: 120; label: "Clear" }
                }
                ActionButton { id: handoffOther; y: 240; label: "Elsewhere" }
                // a list's current row: focus: true inside its scope, with no key pressed and nothing focused
                FocusScope {
                    id: handoffScope
                    y: 270; width: 400; height: 30
                    ActionButton { id: handoffScoped; label: "Row"; focus: true }
                }
            }
            TestCase { id: handoffInput; when: false }
        }
    }

    function _checkFocusHandoff(): void {
        const host = focusHandoffFactory.createObject(root)
        host.requestActivate()
        host.input.wait(20)
        const parks = (control, off, on) => {
            control.forceActiveFocus(Qt.TabFocusReason)
            const had = control.activeFocus
            const downs = host.card.downs
            off()
            host.input.keyClick(Qt.Key_Down)
            const reached = host.card.downs === downs + 1 && host.activeFocusItem === host.box
            on()
            return had && reached && control.activeFocus
        }
        root._check(parks(host.button, () => { host.button.enabled = false }, () => { host.button.enabled = true }),
            "a button disabled under the keyboard, as Check is while it runs, keeps keys reaching its card and gets the focus back")
        root._check(parks(host.toggle, () => { host.toggle.available = false; host.toggle.checked = false },
                () => { host.toggle.available = true }),
            "a toggle switched off as its feature goes away keeps keys reaching its card and gets the focus back")
        root._check(parks(host.confirm, () => { host.confirm.busy = true }, () => { host.confirm.busy = false }),
            "a confirm button gone busy keeps keys reaching its card and gets the focus back")
        host.button.forceActiveFocus(Qt.TabFocusReason)
        host.box.visible = false
        const pastHidden = host.activeFocusItem === host.card
        host.box.visible = true
        root._check(pastHidden && host.button.activeFocus,
            "a control hidden with its group parks the focus on the nearest shown ancestor, never the hidden group")
        host.button.forceActiveFocus(Qt.TabFocusReason)
        host.button.enabled = false
        host.other.forceActiveFocus(Qt.TabFocusReason)
        host.button.enabled = true
        root._check(host.other.activeFocus && !host.button.activeFocus,
            "a control coming back leaves the focus where the user moved it meanwhile")
        // focus taken away by hand, as a mouse user's menu has it: only the window root holds it
        if (host.activeFocusItem) host.activeFocusItem.focus = false
        const nothingFocused = host.activeFocusItem === host.contentItem && host.scoped.focus && !host.scoped.activeFocus
        host.scope.visible = false
        const leftAlone = host.activeFocusItem === host.contentItem
        host.scope.visible = true
        root._check(nothingFocused && leftAlone && host.activeFocusItem === host.contentItem,
            "a list's current row that never had the keyboard leaves the focus alone as it hides and returns")
        // the theme lacking it, Quickshell would draw its magenta "missing" squares; the initial takes over instead
        root._check(IconResolver.trayIconSource("image://icon/silere-no-such-icon-anywhere") === ""
                && IconResolver.trayAppIconSource("image://icon/silere-no-such-icon-anywhere", "no-such-app-anywhere") === ""
                && IconResolver.trayAppIconSource("image://icon/own-tray-icon?path=/opt/app/icons", "no-such-app-anywhere")
                    === "image://icon/own-tray-icon?path=/opt/app/icons",
            "a tray icon named for a theme icon that does not exist falls back instead of drawing a missing pattern")
        host.close()
        host.destroy()
    }

    function _checkFocusWalk(): void {
        const host = focusWalkFactory.createObject(root)
        host.requestActivate()
        host.input.wait(20)
        const stops = []
        const gather = it => { for (const c of it.children) { if (c.activeFocusOnTab) stops.push(c); gather(c) } }
        gather(host.card)
        const focus = () => host.activeFocusItem?.objectName ?? ""
        // keys pressed one after the other from a control, and where each one led
        const walk = (from, ...keys) => {
            stops.find(it => it.objectName === from).forceActiveFocus(Qt.TabFocusReason)
            return keys.map(key => { host.input.keyClick(key); return focus() }).join(" ")
        }
        const down = Qt.Key_Down, up = Qt.Key_Up, left = Qt.Key_Left, right = Qt.Key_Right
        const same = (got, wanted, what) => root._check(got === wanted, what + " (" + got + ")")
        same(walk("wifi", down, down, down, down, down), "mute narrow power player player",
            "Down goes a row at a time down its own column, past what stands beside each control, and stops at the last row")
        same(walk("net-1", down, down, down, down), "net-2 tile-0 net-3 player", "Down in the second column stays in it")
        const lost = [], wrong = []
        for (const it of stops) for (const [there, back] of [[down, up], [up, down]]) {
            const [to, returned] = walk(it.objectName, there, back).split(" ")
            if (to === it.objectName) continue
            const a = it.mapToItem(null, 0, 0).y, b = stops.find(s => s.objectName === to).mapToItem(null, 0, 0).y
            if (there === down ? b <= a : b >= a) wrong.push(it.objectName + ">" + to)
            if (returned !== it.objectName) lost.push(it.objectName + ">" + to + ">" + returned)
        }
        root._check(stops.length === 15 && wrong.length === 0, "Down always lands lower and Up higher (" + wrong.join(", ") + ")")
        root._check(lost.length === 0, "Up undoes Down and Down undoes Up from every control (" + lost.join(", ") + ")")
        same(walk("tile-2", down, down, up, up, up), "net-3 player net-3 tile-2 net-2",
            "a longer way back is the way there, through rows wider than the column")
        same(walk("wifi", right, right, left, left), "wifi-switch net-1 wifi-switch wifi",
            "Right goes along a row, through the control inside it and on into the next column, and Left comes back")
        same(walk("mute", right, left), "level-list mute", "Left and Right pass a slider, which another press would move")
        same(walk("level", right, down), "level narrow", "a slider keeps Right, and Down leaves it")
        same(walk("wifi", Qt.Key_Tab, Qt.Key_Tab, Qt.Key_Tab), "wifi-switch mute level", "Tab still goes through every control")
        host.close()
        host.destroy()
    }

    // the private config home has no matugen directory: make it, touch unrelated files, write a palette, undo it all
    property bool _paletteWatchDone: false

    property var _paletteWait: null

    Timer {
        id: _paletteWaitTick
        interval: 50
        repeat: true
        onTriggered: {
            const wait = root._paletteWait
            if (!wait) { stop(); return }
            const met = wait.until()
            if (!met && Date.now() < wait.deadline) return
            stop()
            root._paletteWait = null
            wait.then(met)
        }
    }

    function _paletteAfter(until: var, ms: int, then: var): void {
        root._paletteWait = { until: until, deadline: Date.now() + ms, then: then }
        _paletteWaitTick.restart()
    }

    function _paletteShell(script: string, then: var): void {
        const run = processFactory.createObject(root, { command: ["bash", "-c", script, "palette",
            MatugenTheme._directory, XdgPaths.configHome, JSON.stringify(MatugenTheme._fallback)] })
        run.exited.connect(code => { run.destroy(); then(code) })
        run.running = true
    }

    function _checkPaletteWatch(): void {
        const view = MatugenTheme._paletteView
        const fresh = !!view && MatugenTheme.loadState === "missing" && MatugenTheme.usingFallback
            && MatugenTheme._directory.length > 0
        root._check(fresh, "the palette watch fixture starts with no palette and finds the palette's file watch")
        if (!fresh) { root._paletteWatchDone = true; root._next(); return }
        const paletteWas = MatugenTheme._palette
        let reads = 0
        const count = () => reads++
        view.loadFailed.connect(count)
        const finish = () => {
            view.loadFailed.disconnect(count)
            MatugenTheme._palette = paletteWas
            MatugenTheme._everLoaded = false
            root._paletteWatchDone = true
            root._next()
        }
        const write = "printf '%s' \"$3\" > \"$1/.probe.json\" && mv -f -- \"$1/.probe.json\" \"$1/silere-shell.json\""
        const remove = then => root._paletteShell(
            "rm -f -- \"$1/silere-shell.json\" \"$1/unrelated.toml\" \"$2/silere-probe-unrelated\"; rmdir -- \"$1\"",
            () => root._paletteAfter(() => MatugenTheme.loadState === "missing", 3000, then))
        const cleanup = () => remove(gone => {
            root._check(gone, "a palette removed with its Matugen directory is reported missing")
            root._paletteShell("mkdir -- \"$1\" && " + write,
                () => root._paletteAfter(() => MatugenTheme.loadState === "ready", 3000, again => {
                    root._check(again, "a Matugen directory removed and made again still delivers its palette")
                    remove(finish)
                }))
        })
        reads = 0
        root._paletteShell("mkdir -- \"$1\"", code => {
            root._check(code === 0, "the palette watch fixture creates the Matugen directory itself")
            if (code !== 0) { finish(); return }
            // noticed, then quiet: a busy machine can take longer than either wait
            root._paletteAfter(() => reads > 0, 5000, noticed => root._paletteAfter(() => false, 800, () => {
                root._check(noticed, "a Matugen directory made after start is noticed and the palette reread")
                reads = 0
                root._paletteShell("touch -- \"$2/silere-probe-unrelated\" \"$1/unrelated.toml\"", () => {
                    root._paletteAfter(() => false, 800, () => {
                        root._check(reads === 0,
                            "touching unrelated files under the config home leaves the missing palette unread")
                        root._paletteShell(write,
                            () => root._paletteAfter(() => MatugenTheme.loadState === "ready", 3000, ready => {
                                root._check(ready && !MatugenTheme.usingFallback,
                                    "a palette written into a Matugen directory made after start loads")
                                cleanup()
                            }))
                    })
                })
            }))
        })
    }

    function _checksWorkspaceHandoffAndSettingsFile(): void {
        const shiftWas = ShellSettings.workspaceShift
        const reduceMotionWas = ShellSettings.reduceMotion
        ShellSettings.workspaceShift = true
        ShellSettings.reduceMotion = false
        const crossingCell = workspaceButtonFactory.createObject(root, {
            wsId: 2, monitorReady: true, active: false, occupied: false,
            urgent: false, apps: [], compact: false, iconSize: 12,
            cellWidth: 26, rowHeight: 24, barActive: true,
            paging: false, markerCovers: true
        })
        crossingCell.playMarkerPass(0)
        root._check(crossingCell && crossingCell.markerPassActive,
            "a crossed workspace starts its fade hand-off")
        crossingCell._markerPassCover = 0.6
        crossingCell.playMarkerPass(20)
        root._check(crossingCell.markerPassActive
                && crossingCell._markerPassCover === 0,
            "a repeated workspace hand-off restarts from full opacity")
        crossingCell.active = true
        root._check(!crossingCell.markerPassActive
                && crossingCell._markerPassCover === 0,
            "an active destination cancels any intermediate fade")
        crossingCell.active = false
        crossingCell.markerCovers = false
        crossingCell.playMarkerPass(0)
        root._check(!crossingCell.markerPassActive,
            "a bar marker leaves the cells it crosses alone")
        crossingCell.markerCovers = true
        crossingCell.playMarkerPass(0)
        crossingCell.scale = 0.7
        crossingCell._dotFade = 0.4
        crossingCell.barActive = false
        root._check(!crossingCell.markerPassActive
                && crossingCell._markerPassCover === 0
                && crossingCell.scale === 1
                && crossingCell._dotFade === 1,
            "a sleeping workspace cell retires transient motion at its bound state")
        let menuRequests = 0
        crossingCell.anchorMenuRequested.connect(() => menuRequests++)
        crossingCell.active = true
        crossingCell.Accessible.pressAction()
        root._check(menuRequests === 0,
            "a sleeping workspace cell rejects its accessible menu action")
        crossingCell.barActive = true
        crossingCell.wsId = -1
        crossingCell.Accessible.pressAction()
        root._check(menuRequests === 0,
            "a fading empty workspace slot cannot open a menu")
        crossingCell.wsId = 2
        crossingCell.Accessible.pressAction()
        root._check(menuRequests === 1,
            "a restored workspace cell accepts its menu action again")
        const urgentTick = workspaceUrgentTickFactory.createObject(barFixtureHost, {
            liveId: 7, rowHeight: 24, barActive: true
        })
        let urgentJumps = 0
        urgentTick.jumpRequested.connect(() => urgentJumps++)
        urgentTick.Accessible.pressAction()
        root._check(urgentJumps === 1 && urgentTick.Accessible.focusable,
            "an awake urgent-workspace indicator accepts its jump action")
        urgentTick.barActive = false
        urgentTick.Accessible.pressAction()
        root._check(urgentJumps === 1 && !urgentTick.Accessible.focusable,
            "a concealed urgent-workspace indicator rejects activation")
        urgentTick.barActive = true
        urgentTick.enabled = false
        urgentTick._jump()
        root._check(urgentJumps === 1, "a disabled urgent-workspace indicator cannot switch workspaces")
        urgentTick.enabled = true
        urgentTick.liveId = 0
        urgentTick._jump()
        root._check(urgentJumps === 1, "a fading urgent-workspace indicator cannot jump to its stale target")
        urgentTick.destroy()
        const namedTick = workspaceUrgentTickFactory.createObject(barFixtureHost, {
            liveId: 0, liveLabel: "scratch", rowHeight: 24, barActive: true
        })
        let namedJump = -1
        namedTick.jumpRequested.connect(id => namedJump = id)
        namedTick.Accessible.pressAction()
        const namedText = root._findTrayNode(namedTick, item => item.text !== undefined)?.text ?? ""
        namedTick.liveLabel = ""
        root._check(namedJump === 0 && namedText === "› scratch" && namedTick.targetLabel === "scratch"
                && namedTick.Accessible.description.indexOf("scratch") >= 0 && !namedTick.shown,
            "a window needing attention off the strip gets the tick by its workspace's name, kept while it fades")
        namedTick.destroy()
        const sideTick = workspaceUrgentTickFactory.createObject(barFixtureHost, {
            liveId: 9, rowHeight: 24, barActive: true, before: false
        })
        const sideLabel = () => root._findTrayNode(sideTick, item => item.text !== undefined)?.text ?? ""
        sideTick.before = true
        sideTick.liveId = 0
        discoveryClock.wait(1)
        const fadingSide = sideLabel()
        sideTick.liveId = 2
        discoveryClock.wait(1)
        root._check(fadingSide === "› 9" && sideLabel() === "‹ 2",
            "a fading urgent-workspace arrow keeps its side while the strip clears it, and the next one takes its own")
        sideTick.destroy()
        crossingCell.destroy()
        ShellSettings.workspaceShift = shiftWas
        ShellSettings.reduceMotion = reduceMotionWas

        // the settings file is untrusted input and the README promises it is type-checked
        // and clamped; a hand-edited or truncated file reaches setValue the same way
        // every key, not just the sampled ones: a schema entry whose declared
        // type disagrees with its property only shows up as a coerced NaN or a
        // silently kept hostile value
        const hostile = [99999, -99999, 9e99, -9e99, 0, "", "  ", "tall", "true",
            "false", null, undefined, NaN, Infinity, -Infinity, [], ({}), "0x10"]
        let fuzzBad = ""
        let fuzzCount = 0
        const fuzzSchema = ShellSettings.schema
        for (let i = 0; i < fuzzSchema.length && fuzzBad.length === 0; i++) {
            const entry = fuzzSchema[i]
            const key = entry.k
            const before = ShellSettings[key]
            for (let j = 0; j < hostile.length; j++) {
                ShellSettings.setValue(key, hostile[j])
                const got = ShellSettings[key]
                fuzzCount++
                let ok = true
                if (entry.t === "bool") ok = typeof got === "boolean"
                else if (entry.t === "int")
                    ok = typeof got === "number" && isFinite(got)
                        && got >= entry.min && got <= entry.max
                        && Math.abs(got - Math.round(got)) < 1e-9
                else if (entry.t === "real")
                    ok = typeof got === "number" && isFinite(got)
                        && got >= entry.min - 1e-9 && got <= entry.max + 1e-9
                else if (entry.t === "enum")
                    ok = entry.vals.indexOf(got) >= 0
                else if (entry.t === "re")
                    ok = typeof got === "string" && entry.re.test(got)
                if (!ok) {
                    fuzzBad = key + " (" + entry.t + ") became " + JSON.stringify(got)
                        + " from " + JSON.stringify(hostile[j])
                    break
                }
            }
            ShellSettings[key] = before
        }
        root._check(fuzzBad.length === 0,
            "every setting survives hostile input: " + (fuzzBad.length === 0
                ? fuzzCount + " coercions held their type and range" : fuzzBad))

        root._checkCoerce("barHeight", 99999, 60, "an over-range int clamps to its maximum")
        root._checkCoerce("barHeight", -5, 24, "an under-range int clamps to its minimum")
        root._checkCoerce("barHeight", "tall", 28, "a non-numeric int is refused")
        root._checkCoerce("barHeight", 30, 32, "a stepped int snaps to its grid")
        root._checkCoerce("barGap", 5, 4, "the edge gap snaps to the 4px grid")
        root._checkCoerce("uiScale", 9e99, 1.5, "an over-range real clamps to its maximum")
        root._checkCoerce("uiScale", null, 1.0, "a null real is refused")
        root._checkCoerce("barPosition", "sideways", "top", "an unknown enum value is refused")
        root._checkCoerce("barPosition", "bottom", "bottom", "a known enum value is accepted")
        root._checkCoerce("osdEnabled", 42, true, "a numeric bool is refused")
        root._checkCoerce("osdEnabled", "false", false, "a stringified bool is accepted")
        root._checkCoerce("brightnessDevice", "../../etc/passwd", "",
            "a path-bearing device name is refused")
        root._checkCoerce("fontFamily", "A\u0007B", "", "a control character in a font name is refused")
        root._checkCoerce("notifHistoryLimit", -1, 5, "a negative history limit clamps up")

        const migratedV1 = ShellSettings._migrateSettingsObject({
            windowTitleCenterGap: true,
            underlineGlow: true,
            barBorderVisible: true,
            barCornerStyle: "flat",
            untouchedFutureShape: "keep until known-key coercion"
        }, 0)
        const everyStep = Array.from({ length: ShellSettings._settingsVersion }, (_, i) => i + 1).join(",")
        root._check(migratedV1.version === ShellSettings._settingsVersion
                && migratedV1.applied.join(",") === everyStep
                && migratedV1.value.__version === ShellSettings._settingsVersion,
            "settings migrations apply each target version in order")
        root._check(migratedV1.value.barCenterInGap === true
                && migratedV1.value.windowTitleCenterGap === undefined
                && migratedV1.value.underlineLastStyle === "glow"
                && migratedV1.value.barBorderVisible === false
                && migratedV1.value.barRadius === 0
                && migratedV1.value.barCornerStyle === undefined,
            "the v0 to v1 fixture produces the explicit compatibility shape")
        root._check(migratedV1.value.untouchedFutureShape
                === "keep until known-key coercion",
            "a migration does not discard unrelated input before schema coercion")

        // the engine is asserted directly so these hold after the schema number moves on:
        // a registry gap must throw, because _applyText turns the throw into a refusal to
        // write, and that is the only thing keeping a half-migrated file off disk
        let migrationGapThrew = false
        let migrationGapValue = null
        try {
            migrationGapValue = SettingsMigrations.migrate({ barHeight: 40 }, 0, 99)
        } catch (e) {
            migrationGapThrew = true
        }
        root._check(migrationGapThrew && migrationGapValue === null,
            "a missing migration step throws instead of returning a half-migrated value")
        const migrationRollback = SettingsMigrations.migrate({ uiScale: 1.5, notifMutedApps: "Slack" }, 1, 2)
        root._check(migrationRollback.version === 2 && migrationRollback.value.uiScale === 1.5
                && migrationRollback.value.notifMutedApps === "Slack",
            "the 1.5 schema step only marks the file, so a rollback to 1.4 keeps what it cannot read")
        const migrationSince16 = SettingsMigrations.migrate({ clockShowWeather: true,
            overlayMonitorIdentity: "BOE|0x0a1b|0x00001234", barMonitorIdentities: { "eDP-1": "BOE|0x0a1b|0x00001234" } },
            2, ShellSettings._settingsVersion)
        root._check(ShellSettings._settingsVersion >= 3 && migrationSince16.version === ShellSettings._settingsVersion
                && migrationSince16.value.clockShowWeather === true
                && migrationSince16.value.overlayMonitorIdentity === "BOE|0x0a1b|0x00001234"
                && migrationSince16.value.barMonitorIdentities["eDP-1"] === "BOE|0x0a1b|0x00001234",
            "the schema moved past 1.6's, so a rollback to 1.6 keeps the settings added since")
        const migrationSince17 = SettingsMigrations.migrate({ mediaPauseOnDisconnect: false }, 3, ShellSettings._settingsVersion)
        root._check(ShellSettings._settingsVersion >= 4 && migrationSince17.version === ShellSettings._settingsVersion
                && migrationSince17.value.mediaPauseOnDisconnect === false,
            "the schema moved past 1.7's, so a rollback to 1.7 keeps the headphone pause setting")
        const migrationSince18 = SettingsMigrations.migrate({ wsShowAppIcons: true }, 4, ShellSettings._settingsVersion)
        root._check(migrationSince18.value.__version >= 5 && migrationSince18.value.wsShowAppIcons === true,
            "the schema upgrade preserves workspace settings")
        const migrationSince115 = SettingsMigrations.migrate({ panelBackdrop: "dots", neutralTint: 2 }, 10, ShellSettings._settingsVersion)
        root._check(migrationSince115.value.__version >= 11 && migrationSince115.value.panelBackdrop === "dots"
                && migrationSince115.value.neutralTint === 2,
            "the schema moved past 1.15's, so a rollback to 1.15 keeps the pattern and the tint")
        const migrationHeld = SettingsMigrations.migrate({ barHeight: 40 }, 1, 1)
        root._check(migrationHeld.applied.length === 0
                && migrationHeld.version === 1
                && migrationHeld.value.__version === undefined
                && migrationHeld.value.barHeight === 40,
            "migrating to the version already held stamps and changes nothing")
        const migrationNewer = SettingsMigrations.migrate({ barHeight: 40 }, 3, 1)
        root._check(migrationNewer.applied.length === 0 && migrationNewer.version === 3,
            "a value newer than the target is carried through untouched")
        // "settings written by a newer version than you run keep their unknown values
        // instead of being stripped" — a downgrade silently losing config is invisible
        // until the user upgrades again, so pin the round trip rather than the wording
        const savedVersion = ShellSettings._loadedVersion
        const savedFuture = ShellSettings._futureSettings
        const savedHeight = ShellSettings.barHeight
        const savedTouched = ShellSettings._futureTouched
        ShellSettings._loadedVersion = 999
        ShellSettings._futureSettings = ({
            __version: 999, unknownFutureKey: "keep", barHeight: 40, osdTimeout: 999999
        })
        ShellSettings.barHeight = 42
        ShellSettings._futureTouched = ({ barHeight: true })
        const future = JSON.parse(ShellSettings._serialize())
        root._check(future.osdTimeout === 999999,
            "a newer file's value this version would clamp is written back as it was")
        root._check(future.unknownFutureKey === "keep",
            "a key from a newer settings file survives a write by this version")
        root._check(future.__version === 999,
            "a newer settings version is not downgraded on write")
        root._check(future.barHeight === 42,
            "a value changed by this version still lands beside the unknown keys")

        ShellSettings._loadedVersion = savedVersion
        ShellSettings._futureSettings = savedFuture
        ShellSettings._futureTouched = savedTouched
        ShellSettings.barHeight = savedHeight
        const clean = JSON.parse(ShellSettings._serialize())
        root._check(Object.keys(clean).length === 1 && clean.__version === ShellSettings._settingsVersion,
            "an unmodified settings file serializes to nothing but its version")
    }

    // looks: what a switch sets, what it leaves, and that trying them never costs a tuned appearance
    function _checkLooks(): void {
        const readyWas = ShellSettings._loaded
        ShellSettings._loaded = true
        const before = Looks.current()
        const accentWas = ShellSettings.neutralAccent, edgeWas = ShellSettings.barPosition
        const kept = () => Looks.previous
        root._check(Looks.keys.every(k => ShellSettings.schemaFor(k) && !ShellSettings.schemaFor(k).scope)
                && Looks.shipped.every(l => Looks._shapeKeys.every(k => {
                    const c = ShellSettings.coerced(k, l.values[k])
                    return c.ok && ShellSettings.sameValue(c.value, l.values[k])
                }) && Object.keys(l.values).length === Looks._shapeKeys.length),
            "every look key is a preference, and each shipped look sets every shape key within its range")
        root._check(Looks.holds(before, Looks.find("silere").values), "a fresh profile is on the Silere look")
        Looks.apply(Looks.find("Glass"))
        Looks.apply(Looks.find("Silere"))
        root._check(Looks.previous === null && Looks.holds(Looks.current(), before),
            "looks tried on an untouched profile leave nothing to go back to")

        ShellSettings.barRadius = 7
        ShellSettings.neutralAccent = "#aabbcc"
        ShellSettings.barPosition = "left"
        const tuned = Looks.current()
        Looks.apply(Looks.find("GLASS"))
        root._check(Looks.holds(Looks.current(), Looks.find("Glass").values) && ShellSettings.neutralAccent === "#aabbcc"
                && ShellSettings.barPosition === "left" && kept()?.barRadius === 7,
            "a shipped look leaves the accent and the edge alone, and what it replaced is kept")
        Looks.apply(Looks.find("Docked"))
        Looks.apply(Looks.find("Sharp"))
        root._check(kept()?.barRadius === 7, "trying one look after another still keeps the tuned one")
        Looks.apply(Looks.find("previous"))
        root._check(Looks.holds(Looks.current(), tuned), "Previous puts the tuned appearance back whole")
        ShellSettings.barRadius = 9
        Looks.apply(Looks.find("Docked"))
        root._check(kept()?.barRadius === 9, "tuning again before a switch is what Previous then holds")

        Looks.apply(Looks.find("previous"))
        const name = Looks.save("")
        root._check(name === "Mine" && Looks.saved.length === 1 && Looks.previous === null,
            "saving names the look, and Previous does not repeat it")
        Looks.apply(Looks.find("Glass"))
        Looks.apply(Looks.find("mine"))
        root._check(Looks.previous === null, "leaving a saved look for a shipped one keeps no second copy of it")
        ShellSettings.neutralAccent = "#112233"
        Looks.apply(Looks.find("mine"))
        root._check(ShellSettings.neutralAccent === "#aabbcc" && kept()?.neutralAccent === "#112233",
            "a saved look brings its colours back")
        root._check(Looks.save("Glass") === "" && Looks.error.length > 0 && Looks.save("Previous") === ""
                && Looks.save("a\u0007b") === "" && Looks.save("x".repeat(25)) === "" && Looks.saved.length === 1,
            "a look cannot take a shipped look's name, Previous, or one that cannot be shown")
        ShellSettings.barRadius = 5
        Looks.remember()
        root._check(Looks.previous?.barRadius === 5, "restoring the defaults leaves the appearance it replaced in Previous")
        ShellSettings.barRadius = 3
        root._check(Looks.save("MINE") === "Mine" && Looks.saved.length === 1 && Looks.saved[0].values.barRadius === 3,
            "saving under a name in use updates that look")
        const rowsFactory = Qt.createComponent("modules/menu/settings/LookActions.qml")
        const rows = rowsFactory.status === Component.Ready ? rowsFactory.createObject(barFixtureHost, { width: 320 }) : null
        const rowNamed = label => root._findTrayNode(rows, item => item.label === label && item.trigger !== undefined)
        rowNamed("Save this look")?.trigger()
        const asked = rows?._naming === true
        if (rows) rows._draft = "Night"
        rows?._save()
        root._check(asked && !rows._naming && Looks.saved.some(l => l.name === "Night"),
            "saving a look asks for its name and keeps it under that")
        if (rows) rows.savedName = "Night"
        rowNamed("Remove Night")?.trigger()
        root._check(rowNamed("Remove Night")?.status === "Press again" && Looks.saved.some(l => l.name === "Night"),
            "removing a saved look takes a second press")
        rows?.destroy()
        Looks.remove("Night")
        for (let i = 0; i < 10; i++) Looks.save("")
        root._check(Looks.saved.length === Looks.maxSaved && Looks.error.indexOf("Remove one") > 0,
            "the looks stop at their limit and say why")

        Looks._read(JSON.stringify({ looks: [
            { name: "Kept", values: { barRadius: 999, barFloating: "maybe", barPosition: "left", nonsense: 1 } },
            { name: "kept", values: { barRadius: 1 } }, { name: "", values: { barRadius: 1 } }, null, 4,
            { name: "Empty", values: {} } ], previous: [1] }))
        root._check(Looks.saved.length === 1 && Looks.saved[0].values.barRadius === 22
                && Object.keys(Looks.saved[0].values).length === 1 && Looks.previous === null,
            "a hand-written looks file is held to the settings' own types, ranges and look keys")
        Looks._read("{ broken")
        root._check(Looks.saved.length === 1 && Looks.error.length > 0 && Looks.save("Lost") === "" && !Looks.remove("Kept"),
            "a looks file that will not parse is never written over")
        Looks._read("{}")
        root._check(Looks.saved.length === 0 && Looks.error === "" && !Looks.remove("Kept"),
            "a repaired looks file is taken up again")

        ShellSettings.applyValues(before)
        ShellSettings.neutralAccent = accentWas
        ShellSettings.barPosition = edgeWas
        ShellSettings._loaded = readyWas
    }

    function _checksSettingsMarksAndVisualizerProfiles(): void {
        const savedLoaded = ShellSettings._loaded
        ShellSettings._loaded = true

        const savedGlow = ShellSettings.underlineGlow
        const savedBorder = ShellSettings.barBorderVisible
        ShellSettings.barBorderVisible = true
        ShellSettings.underlineGlow = false
        root._check(ShellSettings.keyFolded("surface", "underlineBattGlow") === true,
            "a glow row stays hidden while another master on the page is on")
        root._check(ShellSettings.keyFolded("surface", "barLineStrength") === false,
            "the line strength follows the border master, not the glow one")
        ShellSettings.underlineGlow = true
        root._check(ShellSettings.keyFolded("surface", "underlineBattGlow") === false,
            "its own master brings a glow row back")
        ShellSettings.underlineGlow = savedGlow
        ShellSettings.barBorderVisible = savedBorder

        // osd and popups collapse behind their own masters the same way
        const savedOsdEnabled = ShellSettings.osdEnabled
        ShellSettings.osdEnabled = false
        root._check(ShellSettings.keyFolded("warnings", "osdTimeout") === true
                && ShellSettings.keyFolded("warnings", "osdEnabled") === false,
            "the OSD body hides behind its master while the master itself still counts")
        ShellSettings.osdEnabled = savedOsdEnabled
        root._check(ShellSettings.keyFolded("warnings", "osdTimeout") === false,
            "the OSD body counts again once it is back on")

        // osdMatchBar nests a second gate behind osdBarIntegrated, so it needs a negated
        // rule on top of the section's own osdEnabled one
        const savedBarIntegrated = ShellSettings.osdBarIntegrated
        ShellSettings.osdBarIntegrated = true
        root._check(ShellSettings.keyFolded("warnings", "osdMatchBar") === true
                && ShellSettings.keyFolded("warnings", "osdBarIntegrated") === false,
            "match-bar hides behind bar-integrated while that toggle itself still counts")
        ShellSettings.osdBarIntegrated = savedBarIntegrated
        root._check(ShellSettings.keyFolded("warnings", "osdMatchBar") === false,
            "match-bar counts again once bar-integrated is back off")

        const savedDndGate = ShellSettings.dndSchedule
        ShellSettings.dndSchedule = false
        root._check(ShellSettings.keyFolded("popups", "dndFrom") === true
                && ShellSettings.keyFolded("popups", "notifCriticalBypass") === false,
            "quiet hours hides its own times without touching the rest of Popups")
        ShellSettings.dndSchedule = savedDndGate

        const savedFloating = ShellSettings.barFloating
        const savedDots = ShellSettings.dotStyle
        ShellSettings.barFloating = false
        ShellSettings.dotStyle = "none"
        root._check(ShellSettings.keyFolded("surface", "barWidth") === true
                && ShellSettings.keyFolded("surface", "barSeparatorMode") === true
                && ShellSettings.keyFolded("surface", "dotStyle") === false,
            "a docked bar hides its width and dots set to none hide their placement")
        const savedRadius = ShellSettings.barRadius
        ShellSettings.barRadius = 0
        const docked = [Theme.radiusCard, Theme.radiusControl, Theme.radiusInline, Theme.radiusField].join()
        ShellSettings.barFloating = true
        const flat = [Theme.radiusCard, Theme.radiusInline, Theme.radiusField].join()
        ShellSettings.barRadius = 21
        root._check(docked === "12,10,8,6" && flat === "0,0,0"
                && Theme.radiusCard === 18 && Theme.radiusField === 9,
            "inner corners follow a floating bar's roundness and keep the stock steps when docked")
        ShellSettings.barRadius = savedRadius
        ShellSettings.barFloating = savedFloating
        ShellSettings.dotStyle = savedDots

        const savedNeutral = ShellSettings.neutralTheme
        ShellSettings.neutralTheme = true
        const neutralBase = ShellSettings.keyFolded("theme", "matugenDepth") && !ShellSettings.keyFolded("theme", "baseTone")
        ShellSettings.neutralTheme = false
        root._check(neutralBase && ShellSettings.keyFolded("theme", "baseTone")
                && !ShellSettings.keyFolded("theme", "matugenDepth"),
            "the Base row of the other source stays out of the Theme page's dot and Reset")
        ShellSettings.neutralTheme = savedNeutral
        const savedBarOpacity = ShellSettings.barOpacity
        ShellSettings.barOpacity = 1
        const opaqueHides = ShellSettings.keyFolded("theme", "surfaceBlur")
        ShellSettings.barOpacity = 0.9
        root._check(opaqueHides && !ShellSettings.keyFolded("theme", "surfaceBlur"),
            "an opaque bar keeps the folded blur rows out of the Theme page's dot and Reset")
        ShellSettings.barOpacity = savedBarOpacity

        const savedAccentAuto = ShellSettings.neutralAccentAuto
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = false
        const pickedHides = ShellSettings.keyFolded("theme", "matugenAccentBalance")
            && ShellSettings.keyFolded("theme", "matugenAccentRole")
        ShellSettings.neutralAccentAuto = true
        const autoShows = !ShellSettings.keyFolded("theme", "matugenAccentBalance")
            && !ShellSettings.keyFolded("theme", "matugenAccentRole")
        ShellSettings.neutralTheme = false
        ShellSettings.neutralAccentAuto = false
        root._check(pickedHides && autoShows && !ShellSettings.keyFolded("theme", "matugenAccentBalance")
                && !ShellSettings.keyFolded("theme", "matugenAccentRole"),
            "palette accent choices count on the Theme page in Wallpaper and Neutral with Auto")
        ShellSettings.neutralTheme = savedNeutral
        ShellSettings.neutralAccentAuto = savedAccentAuto

        const savedBattWarn = ShellSettings.osdBatteryWarn, savedTempWarn = ShellSettings.osdTempWarn
        ShellSettings.osdBatteryWarn = false
        ShellSettings.osdTempWarn = false
        const bothOffHides = ShellSettings.keyFolded("warnings", "sysAlertTimeout")
        ShellSettings.osdTempWarn = true
        root._check(bothOffHides && !ShellSettings.keyFolded("warnings", "sysAlertTimeout")
                && ShellSettings.keyFolded("warnings", "osdChargedNotify") === !ShellSettings.osdEnabled,
            "Dismiss after leaves the Alerts page's dot and Reset while both desktop alerts are off, and only then")
        ShellSettings.osdBatteryWarn = savedBattWarn
        ShellSettings.osdTempWarn = savedTempWarn

        const opaqueA = Qt.rgba(0.1, 0.2, 0.3, 1), opaqueB = Qt.rgba(0.9, 0.5, 0.1, 1)
        const mixed = Theme.mix(opaqueA, opaqueB, 0.3), blended = Theme.blend(opaqueA, opaqueB, 0.3)
        const tinted = Theme.blend(Qt.rgba(1, 1, 1, 0.04), opaqueB, 0.25)
        root._check(Math.abs(mixed.r - blended.r) < 0.002 && Math.abs(mixed.g - blended.g) < 0.002
                && blended.a === 1 && tinted.a < 0.3 && tinted.r > 0.9,
            "blend matches mix for opaque colours and keeps a tint over glass a tint")
        const savedGlass = [ShellSettings.popupMatchBarOpacity, ShellSettings.barOpacity, ShellSettings.surfaceBlur]
        const reduceGlassWas = ShellSettings.reduceMotion
        ShellSettings.reduceMotion = false
        ShellSettings.barOpacity = 0.62
        ShellSettings.surfaceBlur = false
        ShellSettings.popupMatchBarOpacity = true
        // a string, not the colour: a value-type read stays tied to the property and would follow it
        const solidFill = String(glassFadeProbe.color)
        ShellSettings.surfaceBlur = true
        // a fade between an opaque slab and a see-through tint passes through a half-opaque grey
        root._check(Theme.glass && Qt.colorEqual(glassFadeProbe.color, Theme.menuControl)
                && !Qt.colorEqual(solidFill, Theme.menuControl),
            "turning blur on switches faded control fills to glass at once instead of fading through a light grey")
        root._check(Qt.colorEqual(slowFadeProbe.color, Theme.menuControl) && slowFade.duration === Motion.medium,
            "a colour fade given its own pace still stands down for a palette shift")
        ShellSettings.reduceMotion = reduceGlassWas
        // a machine whose compositor blocks blur never frosts, so only the solid half applies there
        const glassOn = Compositor.blurBlocker.length > 0 || Theme.glass
            && Theme.menuCard.a < 0.2 && Theme.menuPane.a < 0.2
            && Theme.menuControl.a < 0.2 && Theme.menuCardSolid.a === 1
            && Theme.controlKnobFill(Theme.accent, false, false, false).a < 0.5
            && Theme.controlKnobFill(Theme.accent, true, false, false).a === 1
        ShellSettings.surfaceBlur = false
        const unfrostedSolid = !Theme.frosted && !Theme.glass && Theme.popup.a === 1
            && Theme.menuCard.a === 1 && Theme.panel.a < 1
        ShellSettings.surfaceBlur = true
        ShellSettings.barOpacity = 1.0
        const glassOffOpaque = !Theme.glass && Theme.menuCard.a === 1 && Theme.menuControl.a === 1
        ShellSettings.popupMatchBarOpacity = savedGlass[0]
        ShellSettings.barOpacity = savedGlass[1]
        ShellSettings.surfaceBlur = savedGlass[2]
        root._check(glassOn && glassOffOpaque,
            "a translucent bar with matching popups turns the menu and off switch knobs to tints, on knobs and hover labels stay solid, and an opaque bar keeps it solid")
        const floorWas = [ShellSettings.popupMatchBarOpacity, ShellSettings.barOpacity, ShellSettings.surfaceBlur]
        ShellSettings.popupMatchBarOpacity = true
        ShellSettings.surfaceBlur = true
        ShellSettings.barOpacity = 0.4
        const heldAt = Theme.popupOpacity
        const heldWorst = Theme._controlOverWorst(Theme._tBackground, Theme._tText, heldAt)
        const labelHolds = Theme.contrastRatio(Theme._tText, heldWorst) >= 4.5
        const subtextLifted = Theme.contrastRatio(Theme._tSubtext, heldWorst) >= 2.99
            && !Qt.colorEqual(Theme._tSubtext, Theme._tSubtextSolid)
        const detailBelowLabel = Theme.contrastRatio(Theme._tMenuTextDetail, heldWorst)
            < Theme.contrastRatio(Theme._tText, heldWorst)
        ShellSettings.barOpacity = 0.95
        const followsAbove = Math.abs(Theme.popupOpacity - 0.95) < 0.001
            && Qt.colorEqual(Theme._tSubtext, Theme._tSubtextSolid)
        ShellSettings.popupMatchBarOpacity = false
        const opaqueUntouched = Theme.popupOpacity === 1 && Qt.colorEqual(Theme._tSubtext, Theme._tSubtextSolid)
        ShellSettings.popupMatchBarOpacity = floorWas[0]
        ShellSettings.barOpacity = floorWas[1]
        ShellSettings.surfaceBlur = floorWas[2]
        root._check(heldAt === Theme.glassFloor && heldAt > 0.5 && heldAt < 0.8 && labelHolds
                && subtextLifted && detailBelowLabel && followsAbove && opaqueUntouched,
            "popups under a very translucent bar hold at the floor where labels read over white, secondary text lifts only there, and detail stays below labels")
        root._check(unfrostedSolid,
            "with blur off popups and the menu stay solid while the bar keeps its own opacity")

        const savedSide = [ShellSettings.barFloating, ShellSettings.barWidth, ShellSettings.barGap]
        ShellSettings.barFloating = true
        ShellSettings.barWidth = 0.72
        ShellSettings.barGap = 4
        const sideAt72 = Metrics.barSideGap(2048)
        ShellSettings.barWidth = 1.0
        ShellSettings.barGap = 12
        const sideFull = Metrics.barSideGap(2048)
        ShellSettings.barFloating = false
        const sideDocked = Metrics.barSideGap(2048)
        ShellSettings.barFloating = true
        ShellSettings.barWidth = 0.72
        const crowded = { name: "PROBE-1" }
        Metrics.setGrownSideGap(crowded.name, 200)
        const grownOn = Metrics.barSideGapOn(crowded, 2048)
        const otherOn = Metrics.barSideGapOn({ name: "PROBE-2" }, 2048)
        Metrics.setGrownSideGap(crowded.name, -1)
        const releasedOn = Metrics.barSideGapOn(crowded, 2048)
        root._check(grownOn === 200 && otherOn === 288 && releasedOn === 288,
            "popups keep to a crowded bar's grown ends on its own screen only, and to the set width once it fits again (got "
                + grownOn + ", " + otherOn + ", " + releasedOn + ")")
        ShellSettings.barFloating = savedSide[0]
        ShellSettings.barWidth = savedSide[1]
        ShellSettings.barGap = savedSide[2]
        root._check(sideAt72 === 288 && sideFull === 12 && sideDocked === 0,
            "the bar and notifications share one side gap: 288 at 72%, the edge gap at 100%, none docked (got "
                + sideAt72 + ", " + sideFull + ", " + sideDocked + ")")

        const beforeEdit = ShellSettings._serialize()
        const savedTitle = ShellSettings.showWindowTitle
        const savedSeconds = ShellSettings.showSeconds
        ShellSettings.showWindowTitle = !savedTitle
        const edited = JSON.parse(ShellSettings._serialize())
        edited.showSeconds = !savedSeconds
        let titleFires = 0
        let readyDrops = 0
        const onTitle = () => titleFires++
        const onReady = () => { if (!ShellSettings.ready) readyDrops++ }
        ShellSettings.showWindowTitleChanged.connect(onTitle)
        ShellSettings.readyChanged.connect(onReady)
        ShellSettings._applyText(JSON.stringify(edited))
        ShellSettings.showWindowTitleChanged.disconnect(onTitle)
        ShellSettings.readyChanged.disconnect(onReady)
        root._check(titleFires === 0 && readyDrops === 0
                && ShellSettings.showSeconds === !savedSeconds
                && ShellSettings.showWindowTitle === !savedTitle,
            "a hand edit applies only the key it changed and never drops ready")
        ShellSettings._applyText(beforeEdit)
        root._check(ShellSettings.showSeconds === savedSeconds
                && ShellSettings.showWindowTitle === savedTitle,
            "a key removed by hand falls back to its default")
        const emptiedEdit = JSON.parse(beforeEdit)
        emptiedEdit.showSeconds = !ShellSettings._defaults.showSeconds
        ShellSettings._applyText(JSON.stringify(emptiedEdit))
        ShellSettings._applyText("")
        root._check(ShellSettings.showSeconds === !ShellSettings._defaults.showSeconds
                && ShellSettings._readError.length === 0,
            "an emptied settings file mid-session (an editor truncating before it writes) keeps every value")
        ShellSettings._applyText(beforeEdit)
        ShellSettings._applyText("{unfinished settings edit")
        root._check(ShellSettings._readError.length > 0
                && !ShellSettings.flushForUpdate()
                && ShellSettings.showSeconds === savedSeconds,
            "a malformed settings edit keeps current values and pauses saving")
        ShellSettings.setValue("showSeconds", !savedSeconds)
        ShellSettings._applyText(beforeEdit)
        root._check(ShellSettings._readError.length === 0
                && ShellSettings.showSeconds === savedSeconds,
            "restoring the exact previous settings file clears its error and reapplies disk values")
        // a file-watch reload from an earlier write can still be in flight under load, and unsaved text waits for it
        root._check(ShellSettings._persistence.writeAllowed && !ShellSettings._persistence.writePaused
                && (ShellSettings._persistence._reloading || ShellSettings.flushForUpdate()),
            "restoring the exact previous settings file re-enables saving")
        const builtIn = ShellSettings._defaults
        ShellSettings.setValue("osdTimeout", 3000)
        ShellSettings._declareDefaults(JSON.stringify({ showSeconds: !builtIn.showSeconds, osdTimeout: 5000,
            barHeight: "tall", noSuchSetting: 1 }))
        ShellSettings._declareDefaults("[1]")
        const declaredSaved = JSON.parse(ShellSettings._serialize())
        root._check(ShellSettings.showSeconds === !builtIn.showSeconds && !("showSeconds" in declaredSaved)
                && ShellSettings._defaults.osdTimeout === 5000 && ShellSettings.osdTimeout === 3000
                && declaredSaved.osdTimeout === 3000 && ShellSettings._defaults.barHeight === builtIn.barHeight,
            "defaults.json moves an untouched default, keeps the user's own value and leaves out what it cannot use")
        ShellSettings._declareDefaults(JSON.stringify({ barWidgetOrderLeft: "clock" }))
        ShellSettings.resetBarWidgets()
        const declaredOrder = JSON.parse(ShellSettings._serialize())
        root._check(ShellSettings.barWidgetOrderLeftKeys.indexOf("clock") >= 0
                && ShellSettings.barWidgetOrderRightKeys.indexOf("clock") < 0
                && !("barWidgetOrderLeft" in declaredOrder) && !("barWidgetOrderRight" in declaredOrder),
            "a declared widget order that leaves widgets out still reads as the default after a reset")
        ShellSettings._defaults = builtIn
        ShellSettings.resetBarWidgets()
        ShellSettings.setValue("showSeconds", builtIn.showSeconds)
        ShellSettings.setValue("osdTimeout", builtIn.osdTimeout)
        const settingsStore = ShellSettings._persistence
        root._check(settingsStore !== undefined, "the settings store is available for persistence barrier checks")
        if (settingsStore) {
            const pausedWas = settingsStore.writePaused
            const reloadingWas = settingsStore._reloading
            settingsStore.writePaused = true
            root._check(!ShellSettings.flushForUpdate(),
                "a pending migration backup cannot report settings safely saved for an update")
            settingsStore.writePaused = false
            settingsStore._reloading = true
            const savedWas = settingsStore.lastSavedText
            settingsStore.lastSavedText = ""
            root._check(!ShellSettings.flushForUpdate(),
                "unsaved settings wait for an unresolved settings reload before an update")
            settingsStore.lastSavedText = settingsStore.serialize()
            root._check(ShellSettings.flushForUpdate(),
                "a settings reload echoing the last write does not block an update")
            settingsStore.lastSavedText = savedWas
            settingsStore.writePaused = pausedWas
            settingsStore._reloading = reloadingWas
        }
        settingsStore.saveFailed(FileViewError.PermissionDenied)
        root._check(ShellSettings.settingsError.indexOf("defaults.json") > 0,
            "a read-only settings.json (a Home Manager link) names defaults.json instead of a bare save failure")
        ShellSettings._writeError = ""
        const trayWas = ShellSettings.trayWidget
        const readErrorWas = ShellSettings._readError
        ShellSettings.trayWidget = false
        ShellSettings._loaded = false
        settingsStore.loadFailed(FileViewError.PermissionDenied)
        const deniedFirst = ShellSettings.firstRun
        const deniedTray = ShellSettings.trayWidget
        const deniedWrites = settingsStore.writeAllowed
        ShellSettings._loaded = false
        settingsStore.loadFailed(FileViewError.FileNotFound)
        root._check(!deniedFirst && !deniedTray && !deniedWrites
                && ShellSettings.firstRun && settingsStore.writeAllowed,
            "only a first start with no settings file is a new profile, and an unreadable one saves nothing")
        root._check(ShellSettings._defaults.trayWidget === true
                && SettingsMigrations.migrate({ barHeight: 40 }, 5, 6).value.trayWidget === false
                && SettingsMigrations.migrate({ trayWidget: true }, 5, 6).value.trayWidget === true,
            "the tray is on by default, so a new profile shows it unmarked, and a file from before keeps it off")
        root._check(ShellSettings._defaults.barFloating === true && ShellSettings._defaults.barShowSystem === true
                && JSON.stringify(SettingsMigrations.migrate({ barWidth: 0.8, barShowSystem: true }, 6, 7).value)
                    === JSON.stringify({ barWidth: 0.8, barShowSystem: true, barFloating: false, barGap: 4, barHeight: 36,
                        barRadius: 14, barBorderVisible: false, barLineStrength: 1, systemShowTemp: false, systemRings: false,
                        __version: 7 })
                && SettingsMigrations.migrate({}, 5, 7).value.barFloating === false,
            "a new profile starts with the floating bar and the system monitor, and a file from before keeps the bar it had, "
                + "each value it chose untouched")
        ShellSettings._firstRun = false
        ShellSettings._readError = readErrorWas
        ShellSettings.trayWidget = trayWas
        // recover the remaining probe even if the unchanged-file shortcut failed
        ShellSettings._applyText(beforeEdit.slice(0, -1) + "\n}")
        ShellSettings._loaded = savedLoaded

        // the visualizer table drives a live cava config; a wrong cell is a silent cost change
        const vizExpect = ({
            wave:  { eco: [10, 26], balanced: [16, 38], smooth: [22, 50] },
            bars:  { eco: [10, 23], balanced: [14, 35], smooth: [18, 47] },
            pulse: { eco: [8, 20],  balanced: [10, 32], smooth: [14, 44] }
        })
        let vizOk = true
        for (const style in vizExpect)
            for (const preset in vizExpect[style]) {
                const p = Media.vizProfile(style, preset, false)
                if (p.bars !== vizExpect[style][preset][0]
                        || p.fps !== vizExpect[style][preset][1]) vizOk = false
            }
        root._check(vizOk, "every visualizer style and preset keeps its tuned bars and frame rate")
        const vizLow = ({ eco: [6, 18], balanced: [8, 26], smooth: [10, 34] })
        let vizLowOk = true
        for (const preset in vizLow)
            for (const style of ["wave", "bars", "pulse"]) {
                const p = Media.vizProfile(style, preset, true)
                if (p.bars !== vizLow[preset][0] || p.fps !== vizLow[preset][1]) vizLowOk = false
            }
        root._check(vizLowOk, "low power overrides the shape for every style")
        root._check(Media.vizProfile("nonsense", "nonsense", false).bars === 16,
            "an unknown style and preset land on the balanced wave profile")
        // 1024 frames at 48 kHz is about 47 reads a second: fresh audio for nearly every frame of Smooth's 50 fps
        let fastestViz = 0
        for (const style of ["wave", "bars", "pulse"])
            for (const preset of ["eco", "balanced", "smooth"])
                fastestViz = Math.max(fastestViz, Media.vizProfile(style, preset, false).fps)
        root._check(Media.cavaEnvironment.PIPEWIRE_LATENCY === "1024/48000" && 48000 / 1024 >= 0.9 * fastestViz,
            "cava asks PipeWire for its stock quantum, not 512 frames, and that still feeds the fastest preset")
    }

    // Notifications, OSD & alerts, Overview and the click list: what stands where, and what each row changes
    function _checksAlertAndOverviewPages(): void {
        const settings = settingsPageFactory.createObject(root, { width: 704, active: false })
        const build = section => settings._sectionComponents[section].createObject(barFixtureHost, { width: 704 })
        const find = (page, test) => root._findTrayNode(page, test)
        const was = { popups: ShellSettings.notifPopupEnabled, line: ShellSettings.underlineGlow,
            warn: ShellSettings.osdBatteryWarn, glow: ShellSettings.underlineBattGlow }

        const quiet = build("popups")
        ShellSettings.notifPopupEnabled = false
        const held = ["notifFullscreenSilence", "notifScreenShareSilence", "notifCriticalBypass"]
            .map(key => find(quiet, item => item.key === key))
        const folded = find(quiet, item => item.key === "notifPosition")
        let inFold = false
        for (let it = folded; it && it !== quiet; it = it.parent) if (it.isRadiusGroup && !it.expanded) inFold = true
        root._check(inFold && held.every(row => {
            for (let it = row; it && it !== quiet; it = it.parent) if (it.isRadiusGroup && !it.expanded) return false
            return row && !row.available && row._detailText.endsWith("Popups are off")
        }), "with popups off, what holds them back stays under Do Not Disturb and says why it waits")
        ShellSettings.notifPopupEnabled = was.popups
        quiet.destroy()

        const alerts = build("warnings")
        ShellSettings.underlineGlow = true
        ShellSettings.osdBatteryWarn = true
        ShellSettings.underlineBattGlow = true
        const warning = find(alerts, item => item.key === "osdBatteryWarn")
        if (warning) warning.toggled(false)
        root._check(warning && warning.checked === false && !ShellSettings.osdBatteryWarn && ShellSettings.underlineBattGlow,
            "with the reactive line on, the low battery warning is one switch and leaves the line alone")
        ShellSettings.osdBatteryWarn = was.warn
        ShellSettings.underlineBattGlow = was.glow
        ShellSettings.underlineGlow = was.line
        alerts.destroy()

        const page = build("updates")
        const cards = []
        find(page, item => {
            if (item.titleHeight !== undefined && item.title) cards.push(item.title)
            return false
        })
        root._check(cards.join(", ") === "Needs attention, Version, System packages, Health, Reset",
            "Overview starts with what needs attention and ends with the reset: " + cards.join(", "))
        page.destroy()
        settings.destroy()

        const click = (moves, iwd, key) => BarControls.shown(moves, iwd).find(row => row[0] === key)
        root._check(click(true, false, "workspaces")[3].length > 0 && click(false, false, "workspaces")[3] === ""
                && click(false, false, "windowTitle")[1].indexOf("move") < 0
                && BarControls.lines(click(true, true, "network")).indexOf("nm-") < 0
                && BarControls.lines(click(true, false, "network")).indexOf("iwd") < 0,
            "what clicks do leaves out moving windows where the compositor cannot, and names the tool of the Wi-Fi service in use")
    }

    function _checksSettingsSearchAndText(): void {
        const savedSection = MenuState.settingsSection
        root._check(MenuState._settingsSearchEntries.length === MenuState.flatSections.length
                && MenuState._settingsSearchEntries.every(row => MenuState.flatSections.indexOf(row.section) >= 0),
            "settings search indexes each available section once without constructing pages")
        // a renamed setting or section would leave its search words pointing at nothing, silently
        root._check(Object.keys(MenuState._settingsKeyAliases).every(k => ShellSettings._schemaByKey[k] !== undefined)
                && Object.keys(MenuState._settingsSearchAliases).every(s => MenuState.flatSections.indexOf(s) >= 0),
            "every search alias names a real setting or section")
        root._check(MenuState.searchSettings("").length === 0
                && MenuState.searchSettings("   ").length === 0
                && MenuState.searchSettings("!!!").length === 0,
            "empty and punctuation-only settings queries show no results")
        root._check(MenuState.searchSettings("compact")[0]?.key === "barCompact",
            "searching compact lands on Compact widgets, not the Auto tighten row nested under it")
        root._check(MenuState.searchSettings("move widget").length > 0
                && MenuState.searchSettings("move widget")[0].section === "widgets"
                && MenuState.searchSettings("reactive").some(row => row.section === "surface"),
            "settings search finds Widgets by the verbs people use to lay out the bar")
        root._check(MenuState.searchSettings("FONT").some(row => row.section === "interface")
                && MenuState.searchSettings("transparency").some(row => row.section === "theme")
                && MenuState.searchSettings("do not disturb").some(row => row.section === "popups")
                && MenuState.searchSettings("reset defaults").some(row => row.section === "updates"),
            "settings search recognizes common feature names and aliases")
        const topSection = query => (MenuState.searchSettings(query)[0] || {}).section
        root._check(topSection("bigger text") === "interface" && topSection("zoom") === "interface"
                && topSection("margin") === "surface" && topSection("tooltip") === "surface"
                && topSection("caps lock") === "widgets" && topSection("screen lock") === "devices",
            "settings search finds a setting by the everyday word for it, not only by its label")
        // the lines round menus lead; the bar's own line, once called Outline, is still listed
        const outlineHit = MenuState.searchSettings("outline").find(row => row.key === "barBorderVisible") || {}
        root._check(topSection("turn off notifications") === "popups" && topSection("first day of the week") === "clock"
                && topSection("night mode") === "devices" && topSection("blue light filter") === "devices"
                && outlineHit.section === "surface" && outlineHit.key === "barBorderVisible"
                && MenuState.searchSettings("notification sound").length === 0,
            "settings search drops filler words when nothing matches whole, and finds the floating bar's outline")
        root._check(MenuState.searchSettings("history retention").some(row => row.section === "popups")
                && MenuState.searchSettings("brightness display").some(row => row.section === "devices")
                && MenuState.searchSettings("night-light").some(row => row.section === "devices"),
            "settings search matches all words and normalizes punctuation")
        root._check(MenuState.searchSettings("notifHistoryDays").some(row => row.section === "popups")
                && MenuState.searchSettings("calendarWeekStart").some(row => row.section === "clock")
                && MenuState.searchSettings("fontFamily").some(row => row.section === "interface"),
            "settings search accepts exact configuration names as well as plain-language queries")
        const wrongKeys = []
        for (const entry of ShellSettings.schema.filter(setting => setting.sec !== "-")) {
            const sections = entry.sec.split(",")
            for (const query of [entry.k, entry.k.toLowerCase()]) {
                const results = MenuState.searchSettings(query)
                if (results.length !== sections.length || results.some(row => row.key !== entry.k)
                        || sections.some(section => !results.some(row => row.section === section))) {
                    wrongKeys.push(query)
                }
            }
        }
        root._check(wrongKeys.length === 0,
            "exact settings keys return their own rows regardless of case: " + wrongKeys.join(" "))
        root._check(MenuState.searchSettings("font battery").length === 0
                && MenuState.searchSettings("no such feature qzx").length === 0,
            "unrelated terms cannot produce a misleading settings match")
        const lockHits = MenuState.searchSettings("lock")
        root._check(lockHits[0]?.section === "devices" && !lockHits.some(row => row.section === "clock")
                && !MenuState.searchSettings("light").some(row => row.key === "barHoverHighlight")
                && MenuState.searchSettings("wi-fi").some(row => row.section === "widgets")
                && MenuState.searchSettings("12h")[0]?.key === "clock12h"
                && MenuState.searchSettings("sidebar")[0]?.key === "barPosition"
                && MenuState.searchSettings("polkit")[0]?.section === "devices"
                && MenuState.searchSettings("password prompt")[0]?.section === "devices"
                && MenuState.searchSettings("calendar events")[0]?.section === "clock",
            "settings search matches word starts, so lock finds the screen lock rather than the clock")
        root._check(MenuState.searchSettings(" ".repeat(256) + "font").length === 0,
            "settings queries have a bounded input budget")
        const barMatches = MenuState.searchSettings("bar")
        root._check(barMatches.length > 3 && barMatches[0].section === "surface"
                && MenuState.searchSettings("media")[0].section === "media",
            "a page's own name outranks incidental configuration-key matches")
        root._check(MenuState._settingsSearchEntries.map(row => row.section).join(",")
                === MenuState.flatSections.join(","),
            "ranking search results leaves the cached index in navigation order")
        const keyedHit = MenuState.searchSettings("notifHistoryDays").find(row => row.section === "popups")
        const quietHit = MenuState.searchSettings("dnd from").find(row => row.section === "popups")
        const aliasHit = MenuState.searchSettings("reset settings").find(row => row.section === "updates")
        root._check(keyedHit && keyedHit.key === "notifHistoryDays"
                && quietHit && quietHit.key === "dndFrom"
                && aliasHit && aliasHit.key === "row:reset"
                && MenuState._settingsSearchEntries.every(row => row.key === undefined),
            "a settings result names the setting it matched without touching the cached index")
        const labelHit = (query, section) => MenuState.searchSettings(query).find(row => row.section === section)
        const neutralThemeWas = ShellSettings.neutralTheme
        ShellSettings.neutralTheme = false
        root._check(labelHit("accent", "theme")?.key === "matugenAccentRole"
                && labelHit("neutralAccentAuto", "theme")?.key === "neutralAccentAuto",
            "wallpaper accent search finds the role picker while the exact neutral key still finds its setting")
        ShellSettings.neutralTheme = true
        root._check(labelHit("accent", "theme")?.key === "neutralAccentAuto"
                && labelHit("accent role", "theme")?.key === "matugenAccentRole",
            "neutral accent search finds its swatches and an explicit role search keeps its match")
        ShellSettings.neutralTheme = neutralThemeWas
        root._check(labelHit("keep after restart", "popups")?.key === "notifHistoryPersistent"
                && labelHit("shell shadows", "theme")?.key === "barShadow"
                && labelHit("network speed", "widgets")?.key === "networkTrafficStats"
                && labelHit("switch animation", "workspaces")?.key === "workspaceShift",
            "settings search finds a row by the label it shows, not only by its configuration name")
        root._check(labelHit("track package updates", "updates")?.key === "updatesWidget"
                && labelHit("track package updates", "widgets")?.key === "updatesWidget",
            "a setting shared by two sections is searchable from both")
        const top = query => MenuState.searchSettings(query)[0] ?? {}
        root._check(top("format").section === "clock" && top("format").key === "clock12h"
                && top("line style").key === "underlineGlow" && labelHit("line mode", "surface")?.key === "underlineGlow"
                && top("notification mark").section === "workspaces"
                && top("app icon").key === "showWindowTitleIcon"
                && top("low battery warning").key === "osdBatteryWarn"
                && top("pause when headphones disconnect").key === "mediaPauseOnDisconnect"
                && top("source").section === "theme",
            "a row titled exactly like the query outranks pages that only share its words")
        root._check(top("keyboard layout").key === "barShowKeyboard" && labelHit("keyboard", "widgets")?.key === "barShowKeyboard"
                && top("update").section === "updates" && top("reset").section === "updates"
                && top("dark mode").section === "theme" && top("blue light").section === "devices",
            "settings search answers everyday words and the widget names on Widgets")
        root._check(top("24-hour clock").key === "clock12h" && top("time format").key === "clock12h"
                && top("quiet hours").key === "dndSchedule" && top("popup timeout").key === "notifDefaultTimeout"
                && top("disable animations").key === "reduceMotion" && top("turn off blur").key === "surfaceBlur"
                && top("bar bottom").key === "barPosition" && top("font size").key === "uiScale"
                && top("bar height").key === "barHeight" && top("bar width").key === "barWidth"
                && top("screenshot shortcut").section === "keybinds" && top("forecast").key === "weatherEnabled"
                && top("rain").key === "weatherEnabled" && top("disk").section === "warnings"
                && top("ram").key === "systemShowMemory" && top("rounded corners").key === "barRadius"
                && top("second monitor").section === "devices" && top("flatpak").key === "updatesWidget",
            "common settings tasks reveal the control or page that can do them")
        root._check(ShellSettings.schema.every(e => !e.l || e.sec.split(",").every(sec =>
                MenuState.searchSettings(e.l).some(row => row.section === sec
                    && (row.key === e.k || ShellSettings.keyFolded(sec, e.k) || MenuState._keyAbsent(e.k))))),
            "every labelled setting is found on each of its pages by the label it shows, unless this machine has no such row")
        const lineWas = ShellSettings.underlineGlow
        ShellSettings.underlineGlow = false
        root._check(top("temperature").key === "systemShowTemp" && labelHit("temperature", "warnings")?.key === "osdTempWarn"
                && top("low battery").key === "osdBatteryWarn" && top("screenshot").section === "keybinds"
                && labelHit("screenshots", "surface")?.key === "underlineScreenshotGlow",
            "a row folded away behind its switch comes after the ones on show, and is still found")
        ShellSettings.underlineGlow = true
        root._check(top("temperature").key === "systemShowTemp" && labelHit("temperature", "surface")?.key === "underlineTempGlow"
                && labelHit("temperature", "surface").place === "Line lights up for"
                && top("temperature").place === "" && !MenuState.searchNames(labelHit("screenshots", "surface"), "screenshots"),
            "a row named by the heading over it says that heading, and comes after the rows named for what was typed")
        root._check(top("battery low").key === "osdBatteryWarn" && labelHit("battery low", "surface")?.key === "underlineBattGlow"
                && ["battery", "battery low", "low battery"].every(q => labelHit(q, "warnings")?.key === "osdBatteryWarn")
                && labelHit("temperature", "warnings")?.key === "osdTempWarn",
            "with the reactive line on, OSD & alerts answers with its warnings and Bar with what lights the line")
        ShellSettings.underlineGlow = lineWas
        root._check(top("keyboard shortcuts").section === "keybinds" && top("keybindings").section === "keybinds"
                && top("virtual desktops").section === "workspaces" && top("taskbar").section === "surface"
                && top("panel").section === "surface" && top("about").section === "updates"
                && top("display scale").key === "uiScale" && top("transparency").key === "barOpacity"
                && top("accent color").key.length > 0 && top("wifi").key === "barShowNetwork" && top("margin").key === "barGap",
            "the words other desktops use for these settings find them")
        root._check(top("move bar").key === "barPosition" && top("bar on the left").key === "barPosition"
                && top("move widgets").section === "widgets" && top("custom color").key === "neutralAccentAuto"
                && top("line strength").key === (ShellSettings.underlineGlow ? "glowStrength" : "barLineStrength")
                && MenuState.searchSettings("accent").every(row => row.keyLabel !== "Accent" || !row.more.some(k => k.keyLabel === "Accent")),
            "search finds the bar's place and a colour of your own, and names a row that holds two settings once")
        const revealPage = settingsPageFactory.createObject(root, { width: 320, active: false })
        const builtSections = {}
        const sectionFor = sec => builtSections[sec]
            ?? (builtSections[sec] = revealPage._sectionComponents[sec].createObject(barFixtureHost, { width: 320 }))
        const rowsFor = (sec, key) => {
            const out = []
            // as the page does before it looks: an option in Widgets unfolds its widget's row
            if (typeof sectionFor(sec).revealOptions === "function") sectionFor(sec).revealOptions(key)
            root._findTrayNode(sectionFor(sec), it => {
                if ((it.key === key || it.searchKey === key) && it.topRadius !== undefined) out.push(it)
                return false
            })
            return out
        }
        const reachable = (sec, key, hops) => rowsFor(sec, key).length > 0
            || (hops > 0 && revealPage.revealRowFor(sec, key).length > 0
                && reachable(sec, revealPage.revealRowFor(sec, key), hops - 1))
        const unreachable = []
        for (const e of ShellSettings.schema.filter(e => e.l))
            for (const sec of e.sec.split(","))
                if (!reachable(sec, e.k, 3)) unreachable.push(e.k + "@" + sec)
        root._check(unreachable.length === 0,
            "every labelled setting has a row on each of its pages for search to flash: " + unreachable.join(" "))
        const lostRows = MenuState._pageRows.filter(row => rowsFor(row.sec, row.key).length === 0
            || rowsFor(row.sec, row.key).some(it => (it.title ?? it.label) !== row.label && row.key !== "row:apps")
            || !MenuState.searchSettings(row.label).some(hit => hit.key === row.key))
        root._check(lostRows.length === 0,
            "a row without a setting is found by the name it shows, and is there to flash: " + lostRows.map(row => row.key).join(" "))
        const flashless = []
        for (const e of ShellSettings.schema.filter(e => e.l))
            for (const sec of e.sec.split(","))
                for (const row of rowsFor(sec, e.k))
                    if (![row.topRadius, row.bottomRadius, row.cardInset].every(v => isFinite(v))) flashless.push(e.k + "@" + sec)
        root._check(flashless.length === 0,
            "every row search can flash carries the corners and inset its flash copies: " + flashless.join(" "))
        root._checksSettingValues(rowsFor)
        root._check(revealPage._keyRow(sectionFor("media"), "mediaWidgetFormat")?.label === "Artist"
                && revealPage._keyRow(sectionFor("clock"), "clock12h")?.label === "Time format",
            "search reveals a row that writes its setting through its own handler")
        {
            const was = { enabled: ShellSettings.osdEnabled, integrated: ShellSettings.osdBarIntegrated }
            ShellSettings.osdEnabled = true
            ShellSettings.osdBarIntegrated = true
            const behindBar = revealPage.revealRowFor("warnings", "osdMatchBar")
            ShellSettings.osdEnabled = false
            const behindOsd = revealPage.revealRowFor("warnings", "osdMatchBar")
            ShellSettings.osdEnabled = was.enabled
            ShellSettings.osdBarIntegrated = was.integrated
            root._check(behindBar === "osdBarIntegrated" && behindOsd === "osdEnabled",
                "a search for a row behind two switches reveals the one folded now: " + behindBar + " " + behindOsd)
        }
        const widgets = sectionFor("widgets")
        root._check(Object.keys(ShellSettings.barWidgetMeta).every(id => {
            const setting = ShellSettings.barWidgetMeta[id].setting
            return !setting || revealPage._keyRow(widgets, setting)?.key === id
        }), "settings search can reveal every widget toggle directly in Widgets")
        const battRows = rowsFor("warnings", "osdBatteryWarn")
        const lastBatt = battRows[battRows.length - 1]
        if (battRows.length === 2) {
            battRows[0].parent.parent.visible = false
            lastBatt.parent.parent.visible = true
        }
        root._check(battRows.length === 2 && revealPage._keyRow(sectionFor("warnings"), "osdBatteryWarn") === lastBatt,
            "search reveals the shown row when a setting has one per hardware case")
        const savedMuted = ShellSettings.notifMutedApps
        ShellSettings.notifMutedApps = ""
        const history = sectionFor("popups")
        root._check(revealPage._keyRow(history, "notifMutedApps")?.title === "No app rules",
            "search for muted apps reveals the empty state when no apps are muted")
        ShellSettings.setNotifAppRule("Discord", "muted")
        const mutedRow = revealPage._keyRow(history, "notifMutedApps")
        root._check(mutedRow?.Accessible.name === "Mute popups from Discord" && mutedRow.Accessible.checked,
            "a muted app's row says what its check box does")
        ShellSettings.notifMutedApps = savedMuted
        const health = root._findTrayNode(sectionFor("updates"), it => typeof it._toggleDevices === "function")
        const openedWithWarnings = health && health._devicesExpanded === (health._deviceWarnings > 0)
        if (health) health._toggleDevices()
        const foldedByHand = health && health._devicesTouched && health._devicesExpanded === (health._deviceWarnings === 0)
        if (health) health._devicesExpanded = false
        if (health) health._deviceWarningsChanged()
        root._check(openedWithWarnings && foldedByHand && health._devicesExpanded === false,
            "device checks open with the page only when one needs attention, and stay as they were folded by hand")
        root._checksChangedSettings(sectionFor("updates"))
        for (const sec in builtSections) builtSections[sec].destroy()
        revealPage.destroy()
        const sameAs = (typo, word) => MenuState.searchSettings(typo).map(row => row.section).join(",")
            === MenuState.searchSettings(word).map(row => row.section).join(",") && MenuState.searchSettings(word).length > 0
        root._check(sameAs("worksapce", "workspace") && sameAs("brigthness", "brightness")
                && sameAs("notifcations", "notifications") && sameAs("wrok", "work")
                && sameAs("visualiser", "visualizer") && sameAs("bluetoth", "bluetooth")
                && sameAs("nigth ligth", "night light") && sameAs("nighlight", "nightlight"),
            "a mistyped or swapped letter still finds the setting")
        root._check(MenuState.searchSettings("discord").length === 0 && MenuState.searchSettings("bars").length > 0
                && MenuState.searchSettings("qzxv").length === 0 && MenuState._correctedTerm("clok") === "clock"
                && MenuState._correctedTerm("lok") === "lok",
            "typo correction leaves exact matches, short words and unrelated names alone")
        root._check(sameAs("colour", "color") && sameAs("transparncy", "transparency")
                && MenuState.searchSettings("such").length === 0,
            "settings search tolerates a longer prefix with a missing letter and leaves unrelated four-letter terms alone")
        const firstPage = query => (MenuState.searchSettings(query)[0] ?? {}).section
        const pages = [["looks", "theme"], ["glass", "theme"], ["docked", "theme"], ["priority", "popups"],
            ["always shown", "popups"], ["power menu", "keybinds"], ["bypass", "popups"]].filter(q => firstPage(q[0]) !== q[1])
        root._check(pages.length === 0, "a look, an app's rule and the power key are found by the words people use: "
            + pages.map(q => q[0] + " finds " + firstPage(q[0])).join())
        const landsOn = (query, key) => (MenuState.searchSettings(query)[0] ?? {}).key === key
        root._check(landsOn("notification position", "notifPosition") && firstPage("notification center") === "popups"
                && landsOn("progress", "mediaWidgetHelper") && landsOn("clock seconds", "showSeconds")
                && landsOn("playback status", "mediaWidgetHelper") && landsOn("region", "calendarWeekStart")
                && landsOn("number of workspaces", "wsMinVisible")
                && landsOn("ui scale", "uiScale") && landsOn("earbuds", "mediaPauseOnDisconnect"),
            "a page's name beside a row's finds that row, and a renamed row still answers to its old name")
        const placeFor = query => MenuState.searchSettings(query).length === 0 ? (MenuState.searchPlaces(query)[0] ?? {}).go : "a setting"
        root._check(["sleep", "shutdown", "shut down", "power button", "log out"].every(q => placeFor(q) === "power")
                && placeFor("caffeine") === "toggle:keepAwake" && placeFor("control center") === "quick"
                && top("wallpaper").key === "neutralTheme" && top("spotify").section === "media"
                && [["do not disturb", "toggle:dnd"], ["wifi", "home:wifi"], ["pair headphones", "home:bt"], ["brightness", "home"]]
                    .every(q => MenuState.searchPlaces(q[0]).some(place => place.go === q[1]) === MenuState._offered(q[1]))
                && !MenuState.searchSettings("bluetooth").some(row => row.section === "devices")
                && MenuState.searchPlaces("vpn").some(place => place.go === "home:vpn") === (Network.hasVpn || Vpn.profiles.length > 0)
                && MenuState.searchPlaces("notification sound").length === 0 && MenuState.searchPlaces("").length === 0,
            "what is not a setting but is looked for in Settings names the place it is in")
        const profilesWas = Vpn.profiles
        Vpn.profiles = [{ uuid: "u", type: "wireguard", name: "Office", active: false }]
        const saved = MenuState.searchPlaces("vpn")[0]?.go
        Vpn.profiles = []
        root._check(saved === "home:vpn" && (Network.hasVpn || !MenuState.searchPlaces("vpn").some(place => place.go === "home:vpn")),
            "a saved VPN is found while it is down, which is when it is looked for")
        Vpn.profiles = profilesWas
        const placeTools = SystemTools._tools
        const finds = query => MenuState.searchPlaces(query).map(place => place.go).join()
        SystemTools._tools = Object.assign({}, placeTools, { grim: false, slurp: false, "wf-recorder": false })
        const without = finds("screenshot") + finds("record")
        SystemTools._tools = Object.assign({}, placeTools, { grim: true, slurp: true, "wf-recorder": true })
        root._check(without === "" && finds("screenshot") === "capture:screenshot"
                && finds("record") === "capture:toggleRecording,capture:toggleRecordingWithSound",
            "a screenshot and a recording are found by name, and only with the tools they need: " + [without, finds("screenshot"), finds("record")].join(" / "))
        const phrases = [["turn off wifi", MenuState._offered("home:wifi") ? "home:wifi" : ""], ["turn on do not disturb", "toggle:dnd"], ["mute notifications", "toggle:dnd"],
            ["focus mode", "toggle:dnd"], ["turn off computer", "power"], ["take a screenshot", "capture:screenshot"],
            ["mute", "home:volume,toggle:dnd"], ["hide wifi", ""]].filter(q => finds(q[0]) !== q[1])
        const pageOf = query => MenuState.searchSettings(query)[0]?.section ?? ""
        root._check(phrases.length === 0 && pageOf("help") === "updates" && pageOf("turn off the bar") === "surface"
                && pageOf("turn off blur") === "theme",
            "a phrase finds its place without its small words, hide asks for a widget, and help is no media setting: "
            + phrases.map(q => q[0] + " finds " + finds(q[0])).join() + " / " + pageOf("help") + " " + pageOf("turn off the bar"))
        const fileWas = Capture._file
        Capture._file = "/home/u/Videos/running.mp4"
        root._check(finds("record") === "", "a running recording is not offered as a new one, which would stop it: " + finds("record"))
        Capture._file = fileWas
        SystemTools._tools = placeTools
        const menuWas = { open: MenuState.open, tab: MenuState.activeTab, calendar: CalendarState.open }
        CalendarState.open = false
        MenuState.openPlace(MenuState.searchPlaces("missed notifications")[0]?.go ?? "")
        const toHistory = MenuState.recentActive
        MenuState.openPlace(MenuState.searchPlaces("forecast")[0]?.go ?? "")
        root._check(toHistory && CalendarState.open, "a search for missed notifications leads to their history, one for the forecast to the calendar")
        CalendarState.open = menuWas.calendar
        const builtWas = MenuState.settingsBuilt
        MenuState.settingsBuilt = false
        MenuState.showTab(MenuState.homeTab)
        MenuState.typeToSearch("w")
        MenuState.typeToSearch("i")
        const waits = MenuState.homeActive && MenuState.settingsTyped === "wi"
        MenuState.settingsBuilt = true
        const goes = MenuState.settingsActive && MenuState.searchFromMenu && MenuState.settingsTyped === "wi"
        MenuState.settingsBuilt = false
        MenuState.showTab(MenuState.homeTab)
        MenuState.typeToSearch("w")
        MenuState.close()
        root._check(waits && goes && MenuState.settingsTyped === "",
            "Home keeps the keys and what is typed until Settings is built, then hands both over; closed first, it forgets them")
        MenuState.showTab(MenuState.homeTab)
        MenuState.openSearch()
        const holds = MenuState.homeActive && MenuState.searchWanted
        MenuState.settingsBuilt = true
        const leads = MenuState.settingsActive && MenuState.searchFromMenu && MenuState.settingsFieldAsked
        MenuState.settingsBuilt = false
        MenuState.showTab(MenuState.homeTab)
        root._check(holds && leads && !MenuState.searchWanted,
            "the menu's Search waits for Settings too, and asks for its field once")
        MenuState.close()
        MenuState.settingsBuilt = builtWas
        MenuState.selectTab(menuWas.tab)
        MenuState.open = menuWas.open
        root._check(landsOn("wave", "mediaVisualizerStyle") && landsOn("balanced", "mediaVisualizerPreset")
                && landsOn("tall", "barHeight") && landsOn("wide", "barSpacing") && landsOn("warm", "nightLightProvider")
                && landsOn("battery percentage", "valuesOnHover") && landsOn("charging", "batteryAutoHide")
                && landsOn("systray", "trayWidget") && MenuState._correctedTerm("charging") === "charging",
            "a row's chip names and everyday words find that row, not a word spelled near them")
        MenuState.setSettingsSection("popups")
        root._check(MenuState.settingsSection === "popups",
            "a known settings page is selected by name")
        MenuState.setSettingsSection("notifications")
        root._check(MenuState.settingsSection === "theme",
            "a settings page renamed since a keybind was written falls back to theme")
        root._check(SettingsTree.ipcSection("Surface") === "surface"
                && SettingsTree.ipcSection("SHOW & ORDER") === "widgets"
                && SettingsTree.ipcSection("Indicators") === "widgets",
            "a settings page typed over ipc matches without case, and the old Indicators page opens Widgets")
        root._check(SettingsTree.ipcSection("Alerts") === "warnings"
                && SettingsTree.ipcSection("show-order") === "widgets"
                && SettingsTree.ipcSection("layout") === "surface",
            "ipc accepts the page labels the rail shows")
        root._check(SettingsTree.ipcSection("bar") === "surface"
                && SettingsTree.ipcSection("Appearance") === "theme"
                && SettingsTree.ipcSection("feedback") === "popups"
                && ["Underline", "spacing", "separators"].every(name => SettingsTree.ipcSection(name) === "surface")
                && SettingsTree.ipcSection("history") === "popups" && SettingsTree.ipcSection("OSD") === "warnings",
            "a page folded into another still opens by its old name, and a group's name typed over ipc opens its first page, unless a page has that name")
        root._check(SettingsTree.ipcSection("Diagnostics") === "updates"
                && SettingsTree.ipcSection("maintenance") === "updates"
                && SettingsTree.ipcSection("Overview") === "updates"
                && SettingsTree.ipcSection("system") === "updates",
            "the system overview accepts both combined and former page names")
        MenuState.setSettingsSection("maintenance")
        root._check(MenuState.settingsSection === "updates"
                && MenuState.flatSections.indexOf("maintenance") < 0,
            "the former diagnostics id selects the one combined settings page")
        root._check(SettingsTree.ipcSection("nosuchpage") === "nosuchpage",
            "an unknown ipc page name is left alone for the caller's message")
        MenuState.setSettingsSection("Surface")
        root._check(MenuState.settingsSection === "theme",
            "setSettingsSection itself stays case-exact")
        MenuState.setSettingsSection(savedSection)

        const tabWas = MenuState.activeTab
        const tabTarget = tabWas === MenuState.recentTab ? MenuState.homeTab : MenuState.recentTab
        let tabSeenWhileChanging = -1
        const noteTabChanging = function() { tabSeenWhileChanging = MenuState.activeTab }
        MenuState.tabChanging.connect(noteTabChanging)
        MenuState.selectTab(tabTarget)
        MenuState.tabChanging.disconnect(noteTabChanging)
        root._check(tabSeenWhileChanging === tabWas && MenuState.activeTab === tabTarget,
            "a tab change is announced while the old tab is still active")
        MenuState.selectTab(tabWas)

        const historyFloor = Metrics.rowHeightFor(416)
        const historyCap = Metrics.rowHeightFor(640)
        const historyMid = Math.round((historyFloor + historyCap) / 2)
        root._check(Metrics.historyViewportFor(2000, 0) === historyFloor
                && Metrics.historyViewportFor(2000, historyMid) === Metrics.snap4Up(historyMid)
                && Metrics.historyViewportFor(2000, 5000) === historyCap
                && Metrics.historyViewportFor(300, 5000) === 300,
            "the history page fits its content between the floor, the cap and the screen")

        const edgeShift = (size, s, dpr) => (Metrics.pixelScale(size, s, dpr) - 1) * size / 2 * dpr
        const wholePx = v => Math.abs(v - Math.round(v)) < 1e-9
        root._check(Metrics.pixelScale(28, Motion.hoverScale, 1.25) === 1
                && wholePx(edgeShift(28, Motion.pressScale, 1.25))
                && Math.round(edgeShift(28, Motion.pressScale, 1.25)) === -1
                && wholePx(edgeShift(80, Motion.hoverScale, 1.25))
                && wholePx(edgeShift(22, 1.04, 2))
                && Metrics.pixelScale(0, 1.5, 1.25) === 1,
            "a scaled outline moves each edge by whole device pixels")
        root._check(edgeShift(14, 1.18, 1.25) > edgeShift(14, 1.06, 1.25)
                && edgeShift(14, 1.06, 1.25) > 0,
            "a held slider thumb still lifts past its hover size")
        // a 232 px submenu from a row at x 1460 on a 2048 px screen fits either side
        root._check(Metrics.flyoutX(1460, 220, 232, 2048, true) === 1224
                && Metrics.flyoutX(1460, 220, 232, 2048, false) === 1684
                && Metrics.flyoutX(100, 220, 232, 2048, true) === 324
                && Metrics.flyoutX(1900, 220, 232, 2048, false) === 1664,
            "a nested submenu keeps opening the way its parent did and turns only at the screen edge")

        const weekStartWas = ShellSettings.calendarWeekStart
        root._check(CalendarState.weekdayLabelFor(0, Qt.locale("en_US")).toUpperCase() === "S"
                && CalendarState.weekdayLabelFor(0, Qt.locale("fr_FR")).toUpperCase() === "D",
            "calendar weekday captions follow the requested locale instead of fixed English initials")
        root._check(CalendarState.weekendFor(0, [1, 2, 3, 4, 5])
                && CalendarState.weekendFor(6, [1, 2, 3, 4, 5])
                && !CalendarState.weekendFor(5, [1, 2, 3, 4, 5]),
            "calendar weekend shading respects a Monday-to-Friday working week")
        root._check(CalendarState.weekendFor(5, [0, 1, 2, 3, 4])
                && CalendarState.weekendFor(6, [0, 1, 2, 3, 4])
                && !CalendarState.weekendFor(0, [0, 1, 2, 3, 4]),
            "a Sunday-to-Thursday working week shades Friday and Saturday instead of Sunday")
        root._check(CalendarState.weekendFor(5, Qt.locale("he_IL").weekDays)
                && !CalendarState.weekendFor(0, Qt.locale("he_IL").weekDays),
            "a locale's own working days shade its weekend, not the Saturday and Sunday fallback")
        root._check(CalendarState.weekendFor(5, [0, 1, 2, 3, 4, 6])
                && !CalendarState.weekendFor(6, [0, 1, 2, 3, 4, 6])
                && CalendarState.weekendFor(0, null) && CalendarState.weekendFor(6, []),
            "calendar weekends support a single rest day and retain a fallback for unavailable locale data")
        root._check(CalendarState.weekStartFor("monday", 0) === 1
                && CalendarState.weekStartFor("sunday", 1) === 0
                && CalendarState.weekStartFor("locale", 6) === 6
                && CalendarState.weekStartFor("locale", 0) === 0,
            "calendar week start supports explicit days and the system's Sunday or Saturday")
        ShellSettings.calendarWeekStart = "monday"
        root._check(CalendarState.leadingDays(2024, 0) === 0
                && CalendarState.leadingDays(2024, 8) === 6
                && CalendarState.weekdayAt(5) === 6 && CalendarState.weekdayAt(6) === 0,
            "Monday-first calendar aligns month starts and weekend columns")
        root._check(CalendarState.weekForRow(2021, 0, 0) === 53
                && CalendarState.weekForRow(2021, 0, 1) === 1
                && CalendarState.weekForRow(2024, 11, 5) === 1,
            "calendar week numbers cross ISO week years correctly")
        root._check(CalendarState.weekOf(new Date(2026, 10, 29)) === 48 && CalendarState.weekOf(new Date(2026, 10, 30)) === 49,
            "on a Monday-first calendar a date's week is its ISO week")
        ShellSettings.calendarWeekStart = "sunday"
        root._check(CalendarState.leadingDays(2024, 8) === 0
                && CalendarState.leadingDays(2024, 0) === 1
                && CalendarState.weekdayAt(0) === 0 && CalendarState.weekdayAt(6) === 6,
            "Sunday-first calendar rotates both leading days and weekend columns")
        root._check(CalendarState.weekForRow(2021, 0, 0) === 53
                && CalendarState.weekForRow(2021, 0, 1) === 1
                && CalendarState.weekForRow(2024, 11, 4) === 1,
            "Sunday-first week numbers use the row's Thursday across year boundaries")
        root._check(CalendarState.weekOf(new Date(2026, 10, 29)) === 49 && CalendarState.weekOf(new Date(2026, 11, 3)) === 49
                && CalendarState.weekOf(new Date(2026, 10, 28)) === 48,
            "on a Sunday-first calendar a Sunday takes its row's week, so the caption and Home agree with the grid")
        root._check(Math.ceil((CalendarState.leadingDays(2024, 1) + 29) / 7) === 5,
            "a leap-year February keeps the expected number of calendar rows")
        ShellSettings.calendarWeekStart = weekStartWas
        root._checkCoerce("calendarWeekStart", "bad", "monday", "invalid calendar week starts reset")
        root._checkCoerce("calendarWeekNumbers", false, false, "calendar week numbers can be hidden")

        CalendarState.toggleAt(probeAnchor.menuAnchorX, null, probeAnchor)
        root._check(CalendarState.effectiveAnchorX === 42,
            "calendar reads its live popup anchor")
        probeAnchor.menuAnchorX = 73
        root._check(CalendarState.effectiveAnchorX === 73,
            "calendar follows popup anchor movement")
        CalendarState.close()
        probeAnchor.menuAnchorX = 42
        const calendarScreen = Quickshell.screens[0] ?? null
        if (calendarScreen) {
            CalendarState.toggleAt(probeAnchor.menuAnchorX, calendarScreen, probeAnchor)
            // the clock it opened from rebuilt: destruction nulls the anchor with no assignment behind it
            CalendarState.anchorSource = null
            const rebuiltClock = clockFactory.createObject(root, { screen: calendarScreen })
            root._check(CalendarState.open && CalendarState.anchorSource === rebuiltClock,
                "a rebuilt clock takes back the open calendar's anchor instead of letting it close")
            CalendarState.close()
            rebuiltClock.destroy()
        }

        // reordering bar widgets hands the zone a new array, so its Repeater destroys and
        // rebuilds the widget this anchor points at; assigning null here is what that leaves
        MenuState.toggleAt(probeAnchor.menuAnchorX, null, probeAnchor)
        root._check(MenuState.open && MenuState.anchorSource === probeAnchor,
            "menu takes the anchor it was opened from")
        root._check(OverlayCoordinator.anyOpen && ControlSurfaces.anyOpen,
            "an open control surface reports through the popup registry")
        CalendarState.toggleAt(probeAnchor.menuAnchorX, null, probeAnchor)
        root._check(CalendarState.open && !MenuState.open
                && OverlayCoordinator.anyOpen && !ControlSurfaces.anyOpen,
            "opening the calendar closes the menu and leaves the control surfaces")
        CalendarState.close()
        MenuState.toggleAt(probeAnchor.menuAnchorX, null, probeAnchor)
        // a destroyed widget nulls the property with no assignment behind it
        MenuState.anchorSource = null
        root._check(MenuState.open && MenuState.anchorSource !== null,
            "a vacant anchor is claimed by a live widget instead of closing the menu")
        MenuState.adoptAnchor(probeAnchor)
        root._check(MenuState.anchorSource !== probeAnchor,
            "a widget cannot take an anchor another one already holds")
        MenuState._setAnchor(null)
        root._check(MenuState.open && MenuState.anchorSource === null,
            "deliberately clearing the anchor is not reclaimed")
        MenuState.close()

        const popupEdge = Metrics.popupClearance(8)
        const topPopupY = Metrics.popupY(1000, 200, false, popupEdge)
        const bottomPopupY = Metrics.popupY(1000, 200, true, popupEdge)
        root._check(isFinite(topPopupY) && isFinite(bottomPopupY),
            "popup placement stays finite")
        root._check(topPopupY + bottomPopupY + 200 === 1000,
            "top and bottom popup placement is symmetric")
        const anchoredBottom = bottomPopupY + 200
        root._check(Metrics.popupY(1000, 200.25, true, popupEdge) + 200.25 === anchoredBottom
                && Metrics.popupY(1000, 201.75, true, popupEdge) + 201.75 === anchoredBottom,
            "bottom-anchored popups keep their edge fixed through fractional resize frames")
        root._check(Metrics.popupY(1000, 204, true, popupEdge) % 4 === 0,
            "a settled bottom popup still lands on the shared pixel grid")

        root._check(Metrics.centeredSpanStart(500, 200, 100, 900) === 400,
            "a span that fits the free gap centres on its axis")
        root._check(Metrics.centeredSpanStart(500, 200, 450, 900) === 450,
            "a wide left zone pushes the centred span clear of it")
        root._check(Metrics.centeredSpanStart(500, 200, 100, 550) === 350,
            "a wide right zone pulls the centred span back inside the gap")
        root._check(Metrics.centeredSpanStart(500, 400, 400, 600) === 400,
            "a span wider than the free gap still starts at the gap")

        root._check(IconResolver.localSource("https://example.invalid/icon.png") === "",
            "icon resolver rejects remote URLs")
        root._check(IconResolver.localSource("data:image/png;base64,AAAA") === "",
            "icon resolver rejects data URLs")
        root._check(IconResolver.localSource("file://example.invalid/icon.png") === "",
            "icon resolver rejects remote file authorities")
        root._check(IconResolver.localSource("file:relative-icon.png") === "",
            "icon resolver rejects relative file URLs")
        root._check(IconResolver.localSource("file:///tmp/icon.png") === "file:///tmp/icon.png",
            "icon resolver keeps absolute file URLs")
        root._check(IconResolver.localSource("image://icon/test") === "image://icon/test",
            "icon resolver keeps Qt image providers")
        root._check(IconResolver.senderImageSource("/tmp/fifo.png") === ""
                && IconResolver.senderImageSource("file:///tmp/fifo.png") === "",
            "notification images never open sender-provided filesystem nodes")
        root._check(IconResolver.senderImageSource("image://qsimage/1")
                === "image://qsimage/1",
            "notification image providers remain available")
        root._check(IconResolver.senderImageSource("image://icon/x?path=/etc/passwd") === ""
                && IconResolver.senderIconSource("image://icon/x?path=/etc/passwd") === "",
            "notification images and icons cannot reach the filesystem-backed icon provider")
        const mc = IconResolver.appMeta("Minecraft* 1.21.1"), rdns = IconResolver.appMeta("org.silere.ProbeTool")
        const wine = IconResolver.appMeta("ProbeTool.exe")
        root._check(mc.fallback === "M" && rdns.name === "ProbeTool" && wine.name === "ProbeTool",
            "an app without an icon is named by a reverse-DNS id's last part, never by a version or .exe")
        root._check(IconResolver.appMeta("/tmp/silere-probe-fifo").icon === ""
                && IconResolver.appMeta("file:///tmp/silere-probe-fifo").icon === "",
            "a window, stream or tray id that is a path is never loaded as an image (a FIFO stalls the image thread)")
        // the desktop entries load off this thread; before they land an empty lookup finds nothing either way
        for (let i = 0; (DesktopEntries.applications.values || []).length === 0 && i < 300; i++) discoveryClock.wait(10)
        root._check(IconResolver.appEntry("") === null && Notifications.entryIconSource("", "") === ""
                && Notifications.appIconSource("", "", "") === "",
            "a notification that names no app shows no app's icon (an empty name matches any entry without a window class)")
        root._check(IconResolver.steamGameIcon("steam_app_1234560") === "steam_icon_1234560"
                && IconResolver.steamGameIcon("steam") === "" && IconResolver.steamGameIcon("steam_app_") === ""
                && IconResolver.steamGameIcon("steam_app_12x") === "",
            "a game Proton runs takes the icon Steam installs for it, and Steam itself does not")
        root._check(IconResolver.senderIconSource("IMAGE://icon/x?path=/etc/passwd") === ""
                && IconResolver.iconSource("Image://Icon/x?path=/etc/passwd") === "",
            "the icon provider guard holds when the sender varies the scheme's case")
        root._check(IconResolver.trayIconSource(
                "image://icon/spotify-linux-32?path=/usr/share/spotify/icons")
                === "image://icon/spotify-linux-32?path=/usr/share/spotify/icons",
            "a tray item keeps the icon directory its app ships")
        root._check(["image://icon/input-keyboard-symbolic", "image://icon/x-symbolic?path=/opt/x/icons", "file:///opt/x/tray-symbolic.svg",
                "image://icon/go-next-symbolic-rtl"].every(IconResolver.isSymbolic)
                && !["image://icon/input-keyboard", "image://icon/symbolic", "image://icon/x-symbolic-theme", "", undefined].some(IconResolver.isSymbolic),
            "an icon named as symbolic is painted in the shell's ink, and no other is")
        root._check(IconResolver.trayIconSource("image://icon/x?path=/usr/share/../../etc") === ""
                && IconResolver.trayIconSource("image://icon/x?path=relative") === "",
            "a tray icon path cannot climb out of an absolute directory")
        root._check(IconResolver.trayIconSource("image://icon/a/b?path=/tmp") === ""
                && IconResolver.trayIconSource("image://evil/x") === "",
            "only the icon provider itself is reachable from a tray item")
        root._check(IconResolver.iconSource(
                "image://icon/spotify-linux-32?path=/usr/share/spotify/icons") === "",
            "the tray's allowance does not widen the shared icon resolver")
        // measured on Hyprland at 1.25: the screen reports 2, and a theme icon asked for 20 came back as 50
        root._check(IconResolver.decodeSide("image://icon/spotify-linux-32?path=/usr/share/spotify/icons", 16, 1.25, 2) === 8
                && IconResolver.decodeSide("image://icon/x", 16, 1, 2) === 8
                && IconResolver.decodeSide("image://icon/x", 16, 2, 2) === 8
                && IconResolver.decodeSide("image://icon/x", 16, 1.25, 1) === 16,
            "a theme icon asks for its device size divided by both ratios that scale the request")
        root._check(IconResolver.decodeSide("image://qspixmap/7/0", 16, 1.25, 2) === 16
                && IconResolver.decodeSide("file:///usr/share/icons/x.svg", 16, 1.25, 2) === 16
                && IconResolver.decodeSide("file:///usr/share/pixmaps/x.png", 16, 1.25, 2) === 20,
            "a tray pixmap or an SVG is scaled once by the window ratio, and a raster file is decoded as asked")
        root._check(IconResolver.themeScaleMissing("image://icon/x", 8, 16, 1.25, 2)
                && !IconResolver.themeScaleMissing("image://icon/x", 16, 16, 1.25, 2)
                && !IconResolver.themeScaleMissing("image://icon/x", 8, 16, 1.25, 1)
                && !IconResolver.themeScaleMissing("image://qspixmap/7/0", 8, 16, 1.25, 2),
            "an icon notices a theme provider that stopped scaling twice, and nothing else")
        // this probe's screen is 1x, so a theme icon told to expect a factor of 2 meets exactly that provider
        const unscaled = shellIconFactory.createObject(root, { side: 16, iconScale: 2, source: "image://icon/silere-probe-absent" })
        const scaledAsUsual = shellIconFactory.createObject(root, { side: 16, iconScale: 1, source: "image://icon/silere-probe-absent" })
        root._check(unscaled.status === Image.Ready && !unscaled.themeScaled && unscaled.backer.sourceSize.width === 16
                && scaledAsUsual.themeScaled && scaledAsUsual.backer.sourceSize.width === 16
                && unscaled.width === 16,
            "an icon whose theme request comes back unscaled asks once more at its full size")
        unscaled.destroy()
        scaledAsUsual.destroy()
        root._check(IconResolver.isMemoryImage("image://qspixmap/7/0") && IconResolver.isMemoryImage("Image://QsImage/3")
                && !IconResolver.isMemoryImage("image://icon/x") && !IconResolver.isMemoryImage("file:///usr/share/pixmaps/a.png")
                && !IconResolver.isMemoryImage(""),
            "only quickshell's in-memory pixmaps count as in-memory images")
        // iconScale 2 gives the theme icon another decode size, so a swap also loads from its size change; a name nothing else caches
        const swap = shellIconFactory.createObject(root, { side: 16, iconScale: 2, asyncSource: "image://icon/silere-probe-swap" })
        const startedAsync = swap.asynchronous
        const flagAtLoad = []
        const noteLoad = () => flagAtLoad.push(swap.backer.asynchronous)
        swap.backer.sourceChanged.connect(noteLoad)
        swap.backer.sourceSizeChanged.connect(noteLoad)
        swap.asyncSource = "image://qspixmap/999999/0"
        const toMemory = flagAtLoad.splice(0)
        swap.asyncSource = "image://icon/silere-probe-swap"
        const toTheme = flagAtLoad.splice(0)
        root._check(startedAsync && toMemory.length >= 2 && toMemory.every(a => !a)
                && toTheme.length >= 2 && toTheme.every(a => a) && swap.source.toString() === "image://icon/silere-probe-swap",
            "a tray or notification pixmap loads off qt's image thread, a theme icon on it, and every load a swap starts sees its own flag ("
                + JSON.stringify(toMemory) + " " + JSON.stringify(toTheme) + ")")
        swap.backer.sourceChanged.disconnect(noteLoad)
        swap.backer.sourceSizeChanged.disconnect(noteLoad)
        swap.destroy()
        root._check(IconResolver.senderImageSource("image://QsImage/1")
                === "image://QsImage/1",
            "a mixed-case in-memory provider stays available")
        root._check(IconResolver.senderIconSource("image://qspixmap/3/0") === "" && IconResolver.iconSource("image://qsimage/2") === ""
                && IconResolver.senderIconSource("Image://QsImage/1") === ""
                && Notifications.appIconSource("image://qsimage/1", "", "Probe App") === Notifications.appIconSource("", "", "Probe App")
                && IconResolver.senderImageSource("image://qsimage/1") === "image://qsimage/1",
            "an app_icon naming one of quickshell's in-memory images shows nothing of it; Quickshell's own image hint still does")
        root._check(IconResolver.senderIconSource("/tmp/fifo.png") === ""
                && IconResolver.senderIconSource("file:///tmp/fifo.png") === "",
            "notification icons never open sender-provided filesystem nodes")
        root._check(IconResolver.senderIconSource("/usr/share/icons/hicolor/48x48/apps/a b.png")
                    === "file:///usr/share/icons/hicolor/48x48/apps/a%20b.png"
                && IconResolver.senderIconSource("file:///usr/share/pixmaps/app.png")
                    === "file:///usr/share/pixmaps/app.png",
            "a notification icon file inside the system icon directories still shows")
        root._check(IconResolver.senderImageSource("/usr/share/icons/hicolor/64x64/apps/app.png")
                    === "file:///usr/share/icons/hicolor/64x64/apps/app.png"
                && IconResolver.senderImageSource("/home/user/Pictures/shot.png") === ""
                && IconResolver.senderImageSource("/usr/share/icons/../../../dev/zero") === "",
            "notify-send's image-path shows a system icon file and nothing outside those directories")
        root._check(IconResolver.senderImagePath("/tmp/shot.png") === "/tmp/shot.png"
                && IconResolver.senderImagePath("file:///tmp/a%20b.png") === "/tmp/a b.png"
                && IconResolver.senderImagePath("image://icon//home/user/Pictures/shot.png") === "/home/user/Pictures/shot.png"
                && IconResolver.senderImagePath("image://icon/dialog-information") === ""
                && IconResolver.senderImagePath("image://qsimage/1") === ""
                && IconResolver.senderImagePath("/tmp/../etc/passwd") === ""
                && IconResolver.senderImagePath("file:////host/x.png") === "",
            "a notification image naming a file gives its absolute path, and nothing else does")
        {
            const before = IconResolver._copies
            IconResolver._copies = { "/tmp/shot.png\n7": "file:///copies/seven" }
            const own = Notifications.notificationImageSource("image://icon//tmp/shot.png", 7)
            const bare = Notifications.notificationImageSource("image://icon//tmp/shot.png")
            IconResolver._copies = before
            root._check(own === "file:///copies/seven" && bare === "",
                "a sender's image file shows only as that notification's own copy, never from the path itself")
        }
        root._check(IconResolver.senderIconSource("/usr/lib/kitty/logo/kitty.png") === "file:///usr/lib/kitty/logo/kitty.png"
                && IconResolver.senderImageSource("image://icon//usr/share/discord/discord.png")
                    === "file:///usr/share/discord/discord.png"
                && IconResolver.senderIconSource("/usr/libexec/x.png") === ""
                && IconResolver.senderIconSource("/usr/local/bin/x.png") === ""
                && IconResolver.senderIconSource("/usr/lib/../../tmp/fifo.png") === ""
                && IconResolver.senderIconSource("/var/tmp/fifo.png") === ""
                && IconResolver.senderIconSource("/nix/store/0000-user-added/icon.png") === "",
            "an icon a terminal or packaged app passes from its own root-owned folder shows, and nothing a user could plant")
        const alert = SystemAlerts.alertCommand("-x battery low", "10%", "normal", "battery-caution", 10000)
        root._check(alert.indexOf("--app-name=Silere Shell") > 0 && alert.indexOf("--icon=battery-caution") > 0
                && alert.indexOf("--expire-time=10000") > 0
                && alert.indexOf("--") === alert.length - 3 && alert[alert.length - 2] === "-x battery low"
                && SystemAlerts.alertCommand("a", "b", "critical", "", 0).indexOf("--icon=dialog-information") > 0,
            "Silere's own alerts carry one app name and an icon, and a dash-named device still reaches the summary")
        const reloadAlert = SystemAlerts.alertCommand("A Silere panel could not load", "body", "critical", "dialog-error", 10000, "reload")
        root._check(reloadAlert.indexOf("--hint=string:x-silere-click:reload") > 0
                && reloadAlert.indexOf("--") === reloadAlert.length - 3
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "reload" } }) === "reload"
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "menu" } }) === "menu"
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "updates" } }) === "updates"
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "signin" } }) === "signin"
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "power" } }) === "power"
                && ["home:wifi", "home:bt", "home:vpn"].every(click => SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": click } }) === click)
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "home:power" } }) === ""
                && SystemAlerts.clickOf({ appName: "Other", hints: { "x-silere-click": "reload" } }) === ""
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: { "x-silere-click": "run" } }) === ""
                && SystemAlerts.clickOf({ appName: "Silere Shell", hints: {} }) === ""
                && SystemAlerts.clickOf({ appName: "Silere Shell" }) === "" && SystemAlerts.clickOf(null) === "",
            "Silere's own alerts reload the shell or open the menu when clicked, and nothing else or no other app can")
        root._check(SystemAlerts.releaseStep("1.11.2 1.12.0\n").join(" ") === "1.11.2 1.12.0"
                && SystemAlerts.releaseStep("1.9.0 1.10.0").length === 2
                && SystemAlerts.releaseStep("1.11 1.11.1").length === 2
                && SystemAlerts.releaseStep("1.12.0 1.11.2").length === 0
                && SystemAlerts.releaseStep("1.11.2 1.11.2").length === 0
                && SystemAlerts.releaseStep("1.11.2").length === 0 && SystemAlerts.releaseStep("").length === 0
                && SystemAlerts.releaseStep("1.x 1.12.0").length === 0,
            "a newer release is named after an update, never the same one, a rollback or a malformed pair")
        const busAlert = SystemAlerts.busAlertCommand("-x battery low", "10%", "critical", "", 10000, "reload")
        const busPlain = SystemAlerts.busAlertCommand("a", "b", "low", "battery-caution", 0)
        root._check(busAlert.slice(0, 10).join(" ") === "busctl --user --timeout=5 call -- org.freedesktop.Notifications "
                    + "/org/freedesktop/Notifications org.freedesktop.Notifications Notify susssasa{sv}i"
                && busAlert.slice(10, 15).join("|") === "Silere Shell|0|dialog-information|-x battery low|10%"
                && busAlert.slice(15).join(" ") === "0 2 urgency y 2 x-silere-click s reload 10000"
                && busPlain.slice(12).join(" ") === "battery-caution a b 0 1 urgency y 0 0"
                && SystemAlerts.busAlertCommand("a", "b", "normal", "", 5000).slice(-5).join(" ") === "1 urgency y 1 5000"
                && SystemAlerts.busAlertCommand("a", "b", "critical", "", 0, "", "t").slice(15).join(" ")
                    === "0 2 urgency y 2 x-canonical-private-synchronous s t 0"
                && SystemAlerts.alertCommand("a", "b", "critical", "", 0, "", "t")
                    .indexOf("--hint=string:x-canonical-private-synchronous:t") > 0,
            "without notify-send, an alert goes to the notification server over busctl with its urgency, click and timeout")
        root._check(IconResolver.senderImageSource("image://icon//usr/share/pixmaps/app.png")
                    === "file:///usr/share/pixmaps/app.png"
                && IconResolver.senderImageSource("IMAGE://Icon//home/user/app.png") === ""
                && IconResolver.senderImageSource("image://icon/a/../../x") === ""
                && IconResolver.senderImageSource("image://icon/x?path=/etc") === ""
                && IconResolver.senderImageSource("image://icon/") === "",
            "an image-path quickshell passes through the icon provider stays inside the same rules")
        root._check(IconResolver.hintedIconName("image://icon/applets-screenshooter") === "applets-screenshooter"
                && IconResolver.hintedIconName("image://icon//usr/share/pixmaps/app.png") === "/usr/share/pixmaps/app.png"
                && IconResolver.hintedIconName("image://icon/a/../../x") === ""
                && IconResolver.hintedIconName("image://icon/x?path=/etc") === ""
                && IconResolver.hintedIconName("image://qsimage/1") === ""
                && IconResolver.hintedIconName("/usr/share/pixmaps/app.png") === ""
                && IconResolver.senderIconSource(IconResolver.hintedIconName("IMAGE://Icon//home/user/app.png")) === "",
            "the icon notify-send names through image-path is kept by name, and a path still meets the icon folder rules")
        const hintedEntry = n => Notifications._notificationHistoryEntry(Object.assign({ appName: "Screenshot",
            summary: "Saved", body: "", urgency: 1, transient: false, desktopEntry: "" }, n), 1, 0)
        root._check(hintedEntry({ appIcon: "", image: "image://icon/applets-screenshooter" }).appIcon === "applets-screenshooter"
                && hintedEntry({ appIcon: "kitty", image: "image://icon/applets-screenshooter" }).appIcon === "kitty"
                && hintedEntry({ appIcon: "", image: "image://qsimage/7" }).appIcon === "",
            "history keeps the icon notify-send sent as an image when the app named none")
        root._check(IconResolver.senderIconSource("/usr/share/icons/../../../dev/zero") === ""
                && IconResolver.senderIconSource("file:///usr/share/icons/%2e%2e/%2e%2e/%2e%2e/dev/zero") === ""
                && IconResolver.senderIconSource("file://host/usr/share/icons/app.png") === ""
                && IconResolver.senderIconSource("/usr/sharex/app.png") === ""
                && IconResolver.senderIconSource("/tmp/usr/share/icons/app.png") === ""
                && IconResolver.senderIconSource("../../../../../../tmp/fifo") === ""
                && IconResolver.senderImageSource("image://icon/../../../../tmp/fifo") === ""
                && IconResolver.senderImageSource("image://icon/FILE:///tmp/fifo") === ""
                && IconResolver.senderImageSource("image://icon/ file:///tmp/fifo") === ""
                && IconResolver.iconSource("apps/kitty") === "",
            "a notification icon path cannot climb or reach past the root-owned system folders")
        root._check(IconResolver.localSource("/tmp/icon #?.png")
                === "file:///tmp/icon%20%23%3F.png",
            "icon resolver encodes local file paths")
        root._check(SafeText.initial("firefox", "?") === "F",
            "icon resolver reads a plain initial")
        root._check(SafeText.initial("  ", "N") === "N",
            "icon resolver falls back on blank names")
        const emojiInitial = SafeText.initial("🦊 Firefox", "?")
        root._check(emojiInitial.codePointAt(0) === 0x1F98A && emojiInitial.length === 2,
            "icon resolver keeps a surrogate pair whole")

        const bounded = SafeText.boundedText("abcdef", 4)
        root._check(bounded === "abc…" && bounded.length === 4,
            "icon resolver bounds external labels")
        const boundedEmoji = SafeText.boundedText("ab🦊cd", 4)
        root._check(boundedEmoji === "ab…"
                && !(boundedEmoji.charCodeAt(boundedEmoji.length - 2) >= 0xD800
                    && boundedEmoji.charCodeAt(boundedEmoji.length - 2) <= 0xDBFF),
            "text clipping never leaves half a surrogate pair")
        root._check(SafeText.singleLineText("  alpha\nbeta\u202E  ", 32) === "alpha beta",
            "icon resolver flattens controls in external labels")
        root._check(SafeText.singleLineText("pay\u200Bpal\u200F", 32) === "pay pal"
                && SafeText.singleLineText("a\u061C\u206Ab", 32) === "a b",
            "single-line labels flatten invisible direction marks")
        // a message in Hebrew or Arabic sets from the right; a row's label keeps to the start, beside its icon
        root._check(SafeText.startsRightToLeft("שלום") && SafeText.startsRightToLeft("12: مرحبا")
                && SafeText.startsRightToLeft("😀 مرحبا") && !SafeText.startsRightToLeft("AirPods של דני")
                && !SafeText.startsRightToLeft("Ελληνικά") && !SafeText.startsRightToLeft("")
                && !SafeText.startsRightToLeft(undefined),
            "a paragraph's direction comes from its first strong letter")
        const rtlLabel = Qt.createQmlObject('import "modules/common"; ShellText { width: 200; text: "רשת הבית" }', barFixtureHost)
        const rtlCard = notificationCardFactory.createObject(root, { width: 380, notification: ({
            actions: [], hints: ({}), appIcon: "", image: "", appName: "Probe", desktopEntry: "",
            summary: "دانا", body: "هل ستأتي غدا؟", urgency: 1, expireTimeout: 5000, resident: false, transient: false
        }) })
        const rtlSummary = root._findTrayNode(rtlCard, item => item.text === "دانا" && item.effectiveHorizontalAlignment !== undefined)
        const rtlBody = root._findTrayNode(rtlCard, item => item.text === "هل ستأتي غدا؟" && item.effectiveHorizontalAlignment !== undefined)
        root._check(rtlLabel.effectiveHorizontalAlignment === Text.AlignLeft && rtlSummary !== null && rtlBody !== null
                && rtlSummary.effectiveHorizontalAlignment === Text.AlignRight
                && rtlBody.effectiveHorizontalAlignment === Text.AlignRight,
            "a Hebrew label keeps to the start of its row while an Arabic message reads from the right")
        rtlCard.destroy()
        rtlLabel.destroy()
        // a row's chevron rings a circle at its centre, as an icon button does, not the row's whole height
        const ringedSlider = quickSliderFactory.createObject(barFixtureHost, { expandable: true })
        const chevronFocus = root._findTrayNode(ringedSlider, item => item.ringSize !== undefined && item.ringSize > 0)
        const chevronRing = chevronFocus ? Array.prototype.find.call(chevronFocus.children,
            child => child.sourceComponent !== undefined) : null
        root._check(chevronRing !== null && chevronRing.width === chevronFocus.ringSize
                && chevronRing.height === chevronFocus.ringSize && chevronFocus.height > chevronFocus.ringSize
                && Math.abs(chevronRing.y + chevronRing.height / 2 - chevronFocus.height / 2) <= 0.5,
            "a slider's chevron rings a centred circle, not the row's height")
        ringedSlider.destroy()
        // a display is named by what it is: the laptop's panel as built-in, an external one by its model and port
        const panel = { name: "eDP-2", model: "0x9a2b" }
        const dell = { name: "DP-2", model: "DELL U2723QE" }
        const bare = { name: "HDMI-A-1", model: "" }
        root._check(Monitors.label(panel, [panel, dell]) === "Built-in display"
                && Monitors.label(dell, [panel, dell]) === "DELL U2723QE · DP-2"
                && Monitors.label(bare, [bare]) === "HDMI-A-1"
                && Monitors.label({ name: "DP-3", model: "0x0000" }, []) === "DP-3"
                && Monitors.label(panel, [panel, { name: "eDP-1", model: "" }]) === "Built-in display · eDP-2"
                && Monitors.label({ name: "DP-1", model: "LG\u202E\nULTRA" }, []) === "LG ULTRA · DP-1"
                && Monitors.label(null) === "",
            "a display is named built-in or by its model, keeping the port where two could match")
        const cutEmoji = SafeText.singleLineText(" ".repeat(8 * 8 + 63) + "😀", 8)
        root._check(cutEmoji === "",
            "a single-line label cut inside an emoji keeps no half of it (" + cutEmoji.length + " code units left)")
        root._check(SafeText.initial("👩🏽‍💻 developer", "?") === "👩🏽‍💻",
            "icon resolver keeps a joined emoji grapheme whole")
        root._check(SafeText.boundedText("ab👩🏽‍💻cd", 8) === "ab…",
            "text clipping never splits a joined emoji grapheme")
    }

    function _checksKeybindList(): void {
        root._check(KeybindList.chord(64, "Q") === "Super + Q" && KeybindList.chord(69, "q") === "Super + Ctrl + Shift + Q"
                && KeybindList.chord(8, "mouse:272") === "Alt + Left click" && KeybindList.chord(0, "mouse_down") === "Scroll down"
                && KeybindList.chord(0, "XF86AudioRaiseVolume") === "Audio Raise Volume"
                && KeybindList.chord(1, "XF86MonBrightnessUp") === "Shift + Brightness Up"
                && KeybindList.chord(64, "Page_Up") === "Super + Page Up" && KeybindList.chord(64, "Prior") === "Super + Page Up"
                && KeybindList.chord(0, "Caps_Lock") === "Caps Lock" && KeybindList.chord(64, "left") === "Super + Left"
                && KeybindList.chord(64, "period") === "Super + ." && KeybindList.chord(64, "slash") === "Super + /"
                && KeybindList.chord(64, "Backspace") === "Super + Backspace"
                && KeybindList.chord(64, "code:10") === "Super + 1" && KeybindList.chord(64, "code:19") === "Super + 0"
                && KeybindList.chord(0, "code:65") === "Key 65",
            "a keybind's keys read as people say them: modifiers in order, mouse buttons, media keys and keysyms by name")
        root._check(KeybindList.chord(64, "ampersand") === "Super + &" && KeybindList.chord(64, "eacute") === "Super + É"
                && KeybindList.chord(64, "quotedbl") === "Super + \"" && KeybindList.chord(64, "ccedilla") === "Super + Ç"
                && KeybindList.chord(64, "ssharp") === "Super + ß" && KeybindList.chord(64, "udiaeresis") === "Super + Ü"
                && KeybindList.chord(64, "aring") === "Super + Å" && KeybindList.chord(64, "less") === "Super + <",
            "AZERTY, German and Nordic keys read by their face, not their keysym's name")
        const binds = JSON.stringify([
            { modmask: 64, key: "Q", has_description: true, description: "terminal", dispatcher: "HL.Dispatcher(exec_cmd)", arg: "57", submap: "" },
            { modmask: 64, key: "E", has_description: false, description: "", dispatcher: "function: 0x5600", arg: "58", submap: "" },
            { modmask: 0, key: "escape", has_description: false, description: "", dispatcher: "submap", arg: "reset", submap: "resize" },
            { modmask: 0, key: "", catch_all: true, has_description: false, dispatcher: "submap", arg: "reset", submap: "resize" },
            { modmask: 64, key: "", keycode: 11, has_description: false, dispatcher: "workspace", arg: "2", submap: "" }
        ])
        const rows = KeybindList.parse(binds, 500)
        root._check(rows !== null && rows.length === 4 && rows[3].keys === "Super + 2" && rows[3].key === "code:11",
            "a bind made by keycode, which hyprctl reports with an empty key, reads by its key, the number row as digits")
        root._check(rows !== null && rows.length === 4 && rows[0].action === "terminal" && rows[0].keys === "Super + Q"
                && rows[0].own && rows[1].action === "" && !rows[1].exact
                && rows[2].action === "Leave resize" && rows[2].submap === "resize",
            "keybinds keep the config's order and its descriptions; a Lua function says nothing, a hyprlang submap reset leaves it")
        root._check(KeybindList.parse("not json", 500) === null && KeybindList.parse("{}", 500) === null
                && KeybindList.parse(binds, 1).length === 1,
            "unreadable keybind output reads as a failure, and the list is bounded")
        root._check(KeybindList.filter(rows, "TERM").length === 1 && KeybindList.filter(rows, "super q").length === 1
                && KeybindList.filter(rows, "resize").length === 1 && KeybindList.filter(rows, "  ").length === 4
                && KeybindList.filter(rows, "volume").length === 0,
            "the keybind filter matches every word against what a bind does, its keys and its submap")

        // Hyprland 0.57's own config: Lua binds with no description, which hyprctl names by dispatcher alone
        const lua = (mods, key, verb, extra) => Object.assign({ modmask: mods, key: key, has_description: false, description: "",
            dispatcher: verb.indexOf("function") === 0 ? verb : "HL.Dispatcher(" + verb + ")", arg: "6", submap: "" }, extra || {})
        const stock = KeybindList.parse(JSON.stringify([
            lua(64, "Q", "exec_cmd"), lua(64, "C", "close"), lua(64, "left", "focus"), lua(64, "1", "focus"), lua(65, "0", "move"),
            lua(64, "L", "focus"), lua(64, "mouse_down", "focus"), lua(64, "S", "move"), lua(0, "XF86AudioRaiseVolume", "exec_cmd"),
            lua(64, "XF86AudioMute", "exec_cmd"), lua(0, "XF86AudioNext", "function: 0x55"), lua(64, "J", "layout"),
            lua(64, "slash", "global"), lua(64, "mouse:272", "drag", { mouse: true }),
            lua(64, "", "focus", { keycode: 12 }), lua(65, "", "move", { keycode: 19 }), lua(64, "", "focus", { keycode: 38 })
        ]), 500)
        const said = stock.map(r => (r.exact ? "" : "~") + r.action)
        root._check(JSON.stringify(said) === JSON.stringify(["~Run a command", "Close window", "Focus left", "Go to workspace 1",
                "Move window to workspace 10", "Focus right", "Switch workspace", "~Move window", "Volume up", "~Run a command",
                "Next track", "~Layout message", "~Global shortcut", "Drag window",
                "Go to workspace 3", "Move window to workspace 10", "~Focus"]) && stock.every(r => r.lua && !r.own),
            "a Lua bind without a description reads from its dispatcher and key: digits are workspaces, also by the number "
                + "row's keycode (another layout's binds), arrows and h j k l "
                + "directions, a media key what it says unless a modifier is held; a category alone is marked as one")

        // an older Hyprland's hyprlang config names the dispatcher and its argument
        const conf = (mods, key, dispatcher, arg, extra) => Object.assign({ modmask: mods, key: key, has_description: false,
            description: "", dispatcher: dispatcher, arg: arg, submap: "" }, extra || {})
        const old = KeybindList.parse(JSON.stringify([
            conf(64, "Q", "exec", "uwsm app -- kitty --single-instance"), conf(64, "C", "killactive", ""),
            conf(64, "mouse_down", "workspace", "e+1"), conf(72, "S", "movetoworkspacesilent", "special:magic"),
            conf(64, "left", "movefocus", "l"), conf(64, "mouse:272", "movewindow", "", { mouse: true }),
            conf(64, "slash", "global", "silere:menu"), conf(64, "N", "exec", "qs -c silere ipc call quickActions dnd"),
            conf(64, "M", "exec", "silere ipc menu tab 2"), conf(64, "B", "exec", "qs -c other ipc call menu toggle"),
            conf(64, "F", "fullscreen", "1"), conf(64, "Z", "frobnicate", "hard"),
            conf(0, "XF86AudioRaiseVolume", "exec", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"),
            conf(64, "D", "exec", "kitty", { has_description: true, description: "  Open   or close the calendar " })
        ]), 500)
        root._check(JSON.stringify(old.map(r => r.action)) === JSON.stringify(["Run kitty --single-instance", "Close window",
                "Go to the next workspace", "Send window to special workspace magic", "Focus left", "Drag window",
                "Open or close the Silere menu", "Turn Do Not Disturb on or off", "Open the menu on Notifications",
                "Run qs -c other ipc call menu toggle", "Maximize", "frobnicate hard", "Volume up", "Open or close the calendar"])
                && old.every(r => !r.lua) && old[6].silere === "menu toggle" && old[7].silere === "quickActions dnd"
                && old[9].silere === "" && old[13].silere === "calendar toggle" && old[13].own,
            "a hyprlang bind reads from its dispatcher and argument, past a launcher wrapper; a Silere call or global in "
                + "Silere's words, another shell's call as written, and a description carrying Silere's words counts as its call")
        root._check(KeybindList.workspace("-1") === "the previous workspace" && KeybindList.workspace("+2") === "the next workspace"
                && KeybindList.workspace("3") === "workspace 3",
            "hyprlang's bare -1 and +1 are relative workspaces, not ids")

        // Silere's calls worth a key: bound ones say where, the rest offer the first free keys as a line for that config
        const offer = (list, isLua, globals, launcher) => KeybindList.suggest(list, isLua, globals, launcher)
        const fresh = offer(stock, true, true)
        const byCall = (list, call) => list.find(s => s.call === call)
        root._check(fresh.length === 14 && byCall(fresh, "menu toggle").bound === "Super + /"
                && byCall(fresh, "quickActions toggle").bound === "" && byCall(fresh, "quickActions toggle").free
                && byCall(fresh, "quickActions toggle").line
                    === 'hl.bind("SUPER + A", hl.dsp.global("silere:quick"), { description = "Open or close quick actions" })'
                && byCall(fresh, "tray toggle").line
                    === 'hl.bind("SUPER + SHIFT + slash", hl.dsp.global("silere:tray"), { description = "Open the first tray app\'s menu" })',
            "a Lua config is offered Lua lines on free keys; a Lua global on the keys the docs suggest counts as that shortcut")
        const busy = offer(KeybindList.parse(JSON.stringify([conf(64, "A", "exec", "x"), conf(72, "A", "exec", "x"),
            conf(65, "a", "exec", "x"), conf(72, "C", "exec", "x", { submap: "resize" })]), 500), false, false)
        root._check(!byCall(busy, "quickActions toggle").free && byCall(busy, "quickActions toggle").keys === "Super + A"
                && byCall(busy, "calendar toggle").free && byCall(busy, "calendar toggle").keys === "Super + Alt + C"
                && byCall(busy, "calendar toggle").line === "bindd = SUPER ALT, C, Open or close the calendar, exec, silere calendar"
                && byCall(busy, "tray toggle").line === "bindd = SUPER SHIFT, slash, Open the first tray app's menu, exec, silere tray"
                && byCall(old, "menu toggle") === undefined && byCall(offer(old, false, true), "menu toggle").bound === "Super + /"
                && byCall(offer(old, false, true), "calendar toggle").bound === "Super + D",
            "keys taken in the main keymap are skipped (a submap's are not), all taken is said, hyprlang gets bindd lines, "
                + "and a shell that does not own the global shortcuts is reached through the launcher's short words")
        // niri: nothing read, every line in its own language, through sh as the starter writes them, and no globals
        const kdlLines = KeybindList.suggest([], "kdl", true, "silere")
        root._check(kdlLines[0]?.line === 'Mod+Slash hotkey-overlay-title="Open or close the Silere menu" { spawn "sh" "-c" "exec silere menu"; }'
                && kdlLines.every(o => o.free && o.bound === "" && /^[A-Z][A-Za-z+]* hotkey-overlay-title="[^"]+" \{ spawn "sh" "-c" "exec silere [^"]+"; \}$/.test(o.line)),
            "on niri the Keybinds page offers Silere's lines as niri binds, each through sh as the starter writes them")
        root._check(kdlLines.every(o => !/^(Mod\+Escape|Mod\+Shift\+Slash|Print) /.test(o.line)),
            "none of them on a key niri's default config binds, since niri refuses a config that binds one twice")
        const tomlLines = KeybindList.suggest([], "toml", true, "silere")
        root._check(tomlLines[0]?.line === '"Mod+Slash" = { action = "spawn silere menu", repeat = false }'
                && tomlLines.every(o => o.free && /^"[A-Z][A-Za-z+]*" = \{ action = "spawn silere [^"]+", repeat = false \}$/.test(o.line)),
            "on Umbriel the Keybinds page offers Silere's lines as TOML")
        root._check(tomlLines.every(o => !/^"(Mod\+Escape|Print)"/.test(o.line)),
            "none of them on a key Umbriel's default config binds, since TOML refuses a key given twice")
        const shots = can => KeybindList.suggest(KeybindList.parse(JSON.stringify([conf(0, "Print", "exec", "grimblast copy area"),
            conf(64, "Print", "exec", "silere ipc capture record")]), 500), false, false, "silere", can)
        const withTools = shots({ screenshot: true, record: true, pick: false })
        root._check(shots({ screenshot: false, record: false, pick: false }).length === 9 && withTools.length === 12
                && byCall(withTools, "capture pick") === undefined && byCall(withTools, "capture text") === undefined
                && byCall(shots({ text: true }), "capture text").line
                    === "bindd = SUPER SHIFT, T, Copy text from the screen, exec, silere ipc capture text"
                && byCall(withTools, "capture screenshot").keys === "Super + Shift + S"
                && byCall(withTools, "capture screenshot").line
                    === "bindd = SUPER SHIFT, S, Take a screenshot, exec, silere ipc capture screenshot"
                && byCall(withTools, "capture record").bound === "Super + Print"
                && byCall(withTools, "capture recordsound").line
                    === "bindd = SUPER SHIFT, Print, Record the screen with its sound or stop, exec, silere ipc capture recordsound"
                && byCall(fresh, "capture screenshot").line
                    === 'hl.bind("Print", hl.dsp.exec_cmd("silere ipc capture screenshot"), { description = "Take a screenshot" })',
            "a screenshot, a recording, the color picker and copying text are offered a key while their tools are installed: Print when "
                + "it is free, and a bind that already runs one is named as on its keys")

        // the launcher's short words read back as the call it makes, and every short form the page offers names its own call
        const readsAs = c => KeybindList.silereCall(c)
        root._check(readsAs("silere menu") === "menu toggle" && readsAs("silere menu home") === "menu tab 0"
                && readsAs("silere menu Now-Playing") === "menu tab 3" && readsAs("silere menu clock") === "menu settings clock"
                && readsAs("silere menu settings notifications") === "menu settings notifications"
                && readsAs("silere menu notifications") === "menu tab 2" && readsAs("silere quick close") === "quickActions close"
                && readsAs("silere quick-actions") === "quickActions toggle" && readsAs("silere tray x") === ""
                && readsAs("silere toggle Night-Light") === "quickActions nightLight"
                && readsAs("silere toggle reduceMotion") === "settings toggle reduceMotion" && readsAs("silere toggle") === ""
                && readsAs("silere volume 40%") === "audio setVolume 40" && readsAs("silere mic MUTE") === "audio toggleMicMute"
                && readsAs("silere volume -5") === "" && readsAs("silere dismiss all") === "notifications dismissAll"
                && readsAs("~/.local/bin/silere volume up; notify-send x") === "audio volumeUp"
                && readsAs("silere-shell menu") === "" && readsAs("silere menus") === "" && readsAs("silere run") === "",
            "a bind running the launcher's short words reads as the call they make, and only words the launcher takes")
        root._check(Object.keys(KeybindList.shortForms).every(call =>
                    readsAs("silere " + KeybindList.shortForms[call]) === call && KeybindList.silereCalls[call] !== undefined),
            "each short form the Keybinds page offers is read back as its own call, and one the page names")
        // without `silere` on PATH a line names this copy's launcher, quoted for the shell and escaped for Lua
        const odd = KeybindList.launcherWord("/home/a b/it's/scripts/silere")
        const pathed = offer(stock, true, false, KeybindList.launcherWord("/opt/silere-shell/scripts/silere"))
        const quoted = offer(stock, false, false, odd)
        root._check(KeybindList.launcherWord("") === "silere" && odd === "'/home/a b/it'\\''s/scripts/silere'"
                && byCall(pathed, "quickActions toggle").line
                    === 'hl.bind("SUPER + A", hl.dsp.exec_cmd("/opt/silere-shell/scripts/silere quick"), { description = "Open or close quick actions" })'
                && byCall(quoted, "calendar toggle").line.endsWith("exec, " + odd + " calendar")
                && readsAs(odd + " toggle dnd") === "quickActions dnd" && readsAs("'/x y/silere' ipc menu toggle") === "menu toggle"
                && offer(stock, true, false, '"/a\\b"/silere').find(s => s.call === "calendar toggle").line.indexOf('exec_cmd("\\"/a\\\\b\\"/silere calendar")') > 0,
            "a line names the launcher by its quoted path when it is not on PATH, and still reads back as Silere's")
    }

    function _checksAccentBalanceAndAnchors(): void {
        const hues = [0, 30, 90, 150, 210, 270, 330]
        for (let i = 0; i < hues.length; i++) {
            const expected = hues[i]
            const colour = Theme.lchColor(70.8, 38, expected)
            root._check(colour.r >= 0 && colour.r <= 1
                    && colour.g >= 0 && colour.g <= 1
                    && colour.b >= 0 && colour.b <= 1,
                "LCh colour stays in sRGB at hue " + expected)
            const measured = Theme.lchOf(colour)
            root._check(isFinite(measured.L) && isFinite(measured.C) && isFinite(measured.h),
                "LCh round trip stays finite at hue " + expected)
            root._check(root._hueDistance(measured.h, expected) < 1.0,
                "LCh gamut mapping preserves hue " + expected)
        }

        let presetLSum = 0
        for (let i = 0; i < Theme.neutralAccentPresets.length; i++)
            presetLSum += Theme.lchOf(Theme.neutralAccentPresets[i].color).L
        root._check(Math.abs(Theme._accentPresetL
                - presetLSum / Theme.neutralAccentPresets.length) < 0.5,
            "the balance target tracks the lightness the accent presets are solved at")

        const balanceCases = ["#b9c3ff", "#ff5c1a", "#1b2a6b", "#39ff14", "#ffd6e7"]
        for (let i = 0; i < balanceCases.length; i++) {
            const source = Theme.lchOf(balanceCases[i])
            const balanced = Theme.lchOf(Theme.balancedAccent(balanceCases[i]))
            root._check(Math.abs(balanced.L - Theme._accentPresetL) < 0.5,
                "a balanced accent lands on the preset lightness: " + balanceCases[i])
            root._check(root._hueDistance(balanced.h, source.h) < 1.0,
                "balancing an accent keeps its hue: " + balanceCases[i])
            root._check(balanced.C <= 38.5 && balanced.C >= 19.5,
                "a balanced accent carries preset chroma: " + balanceCases[i])
        }

        const balancedOnce = Theme.balancedAccent("#ff5c1a")
        const balancedTwice = Theme.balancedAccent(balancedOnce)
        root._check(Math.abs(Theme.lchOf(balancedOnce).L - Theme.lchOf(balancedTwice).L) < 0.05
                && Math.abs(Theme.lchOf(balancedOnce).C - Theme.lchOf(balancedTwice).C) < 0.05,
            "balancing an already balanced accent changes nothing")

        const greyAccent = Theme.lchOf("#8a8a8a")
        const greyBalanced = Theme.lchOf(Theme.balancedAccent("#8a8a8a"))
        root._check(greyAccent.C < 4 && greyBalanced.C < 4
                && Math.abs(greyBalanced.L - greyAccent.L) < 0.001,
            "a palette with no accent hue is left alone rather than invented")

        const accentBalanceWas = ShellSettings.matugenAccentBalance
        const sampleAccent = Qt.color("#ff5c1a")
        ShellSettings.matugenAccentBalance = false
        const unbalancedSource = Theme.sourcedAccent(sampleAccent)
        root._check(Math.abs(unbalancedSource.r - sampleAccent.r) < 0.000001
                && Math.abs(unbalancedSource.g - sampleAccent.g) < 0.000001
                && Math.abs(unbalancedSource.b - sampleAccent.b) < 0.000001,
            "wallpaper accent swatches keep the source color when balance is off")
        ShellSettings.matugenAccentBalance = true
        const balancedSource = Theme.sourcedAccent(sampleAccent)
        root._check(Math.abs(balancedSource.r - balancedOnce.r) < 0.000001
                && Math.abs(balancedSource.g - balancedOnce.g) < 0.000001
                && Math.abs(balancedSource.b - balancedOnce.b) < 0.000001,
            "wallpaper accent swatches use the applied color when balance is on")
        ShellSettings.matugenAccentBalance = accentBalanceWas

        root._check(Network._linkPriority(true, true) > Network._linkPriority(false, undefined)
                && Network._linkPriority(true, undefined) > Network._linkPriority(false, undefined),
            "a wired link outranks Wi-Fi, and an unreported link counts as up")
        root._check(Network._linkPriority(false, undefined) > Network._linkPriority(true, false),
            "Wi-Fi outranks a wired device with no carrier")

        root._check(Network.connectivityIssueFor(true, Net.NetworkConnectivity.Portal) === "portal"
                && Network.connectivityIssueFor(true, Net.NetworkConnectivity.Limited) === "limited",
            "a captive portal and a dead uplink each surface as a connectivity issue")
        root._check(Network.connectivityIssueFor(true, Net.NetworkConnectivity.Full) === ""
                && Network.connectivityIssueFor(true, Net.NetworkConnectivity.Unknown) === ""
                && Network.connectivityIssueFor(false, Net.NetworkConnectivity.Portal) === "",
            "full, unchecked or unlinked connectivity raises no issue")
        let alertTiers = true
        for (const strength of [10, 40, 60, 90])
            alertTiers = alertTiers && Network.issueGlyph(true, strength).codePointAt(0)
                === Network.signalGlyph(strength).codePointAt(0) + 1
        root._check(alertTiers && Network.issueGlyph(false, 0) === "󰪎",
            "a Wi-Fi issue keeps its signal tier with the alert mark, and wired shows the crossed globe")
        root._check(Network.heldSignalTier(-1, 52) === 2 && Network.heldSignalTier(1, 52) === 1
                && Network.heldSignalTier(1, 56) === 2 && Network.heldSignalTier(2, 46) === 2
                && Network.heldSignalTier(2, 44) === 1 && Network.heldSignalTier(0, 95) === 3
                && Network.heldSignalTier(3, 10) === 0,
            "the bar's Wi-Fi glyph holds its tier until the signal is clear of a step, and follows a big change at once")

        const keptOff = QuickActionsState._airplaneRestore(true, true, false)
        root._check(keptOff.wifi && !keptOff.bt,
            "leaving airplane mode restores only the radios that were on")
        const nothingHeld = QuickActionsState._airplaneRestore(false, false, false)
        root._check(nothingHeld.wifi && nothingHeld.bt,
            "leaving airplane mode with nothing latched restores both radios")
        const awakeNow = QuickActionsState.stateOf("keepAwake")
        root._check(QuickActionsState.setState("keepAwake", awakeNow) === awakeNow
                && QuickActionsState.setState("keepAwake", awakeNow === "on" ? " YES" : "No") === awakeNow
                && QuickActionsState.stateOf("keepAwake") === awakeNow
                && QuickActionsState.setState("keepAwake", "maybe").startsWith("error:")
                && QuickActionsState.stateOf("teleport").indexOf("valid: dnd, presentation") >= 0
                && QuickActionsState.stateOf("presentation") === (Notifications.presentationMode ? "on" : "off"),
            "a quick action set to the state it is in stays put, a bad value or name is refused, and get reads it")

        CalendarState.anchorSource = null
        CalendarState.anchorX = 640
        root._check(CalendarState.effectiveAnchorX === 640,
            "an anchorless calendar open falls back to the published anchor x")
        QuickActionsState.anchorSource = null
        QuickActionsState.anchorX = 512
        root._check(QuickActionsState.effectiveAnchorX === 512,
            "an anchorless quick actions open falls back to the published anchor x")
    }

    // one row holds every accent: the wallpaper's three, and beside the neutral theme the built-in ones and one of your own
    function _checkAccentRow(): void {
        const keys = ["neutralTheme", "neutralAccentAuto", "neutralAccent", "matugenAccentRole", "reduceMotion"]
        const saved = keys.map(key => ShellSettings[key])
        ShellSettings.reduceMotion = true
        ShellSettings.neutralTheme = true
        ShellSettings.neutralAccentAuto = true
        ShellSettings.matugenAccentRole = "primary"
        const component = Qt.createComponent("modules/menu/settings/SettingsThemeSection.qml")
        const section = component.status === Component.Ready ? component.createObject(root, { width: 864 }) : null
        const row = root._findTrayNode(section, item => item._customPinned !== undefined)
        const swatches = root._findTrayNode(section, item => typeof item.colorAt === "function" && item.accessiblePrefix === "Accent")
        const named = label => root._findTrayNode(section, item => item.label === label)
        const hue = named("Hue"), intensity = named("Intensity"), code = named("Color code")
        root._check(row && swatches && hue && intensity && code, "the Theme page has its accent row")
        if (row && swatches && hue && intensity && code) {
            const whole = [864, 474].map(width => {
                section.width = width
                return swatches.width >= row.options.length * 28 && swatches.mapToItem(row, 0, 0).x >= 0
                    && swatches.mapToItem(row, swatches.width, 0).x <= row.width
            })
            const fold = hue.parent.parent
            const closed = row.activeIndex === 0 && !row._customOpen && fold.height === 0 && row._shownName === "Wallpaper 1"
            row.picked(2)
            const role = ShellSettings.neutralAccentAuto && ShellSettings.matugenAccentRole === "tertiary" && row.activeIndex === 2
            row.picked(row._customIndex)
            const opened = row._customOpen && !ShellSettings.neutralAccentAuto && fold.height > hue.height
                && row._shownName === String(ShellSettings.neutralAccent).toUpperCase() && code.value === row._shownName
            row.picked(5)
            root._check(whole.every(fits => fits) && closed && role && opened && !row._customOpen && row.activeIndex === 5
                    && row._shownName === Theme.neutralAccentPresets[2].name && ShellSettings.matugenAccentRole === "tertiary",
                "every accent is in one row, in view at any width: the wallpaper's, a preset by its name, and a custom one that opens its sliders and says its code: "
                    + JSON.stringify([whole, closed, role, opened, row.activeIndex, row._shownName]))

            hue.changed(210)
            intensity.changed(0)
            const grey = Theme.lchOf(ShellSettings.neutralAccent)
            const keptHue = section._hue === 210 && grey.C < 1
            intensity.changed(1)
            const mixed = Theme.lchOf(ShellSettings.neutralAccent)
            root._check(keptHue && Math.abs(mixed.h - 210) < 2 && Math.abs(mixed.C - 38) < 1.5 && row._customOpen,
                "the sliders mix an accent, and a hue comes back from an intensity of zero")

            code.submitted("  52B8E8 ")
            const typed = ShellSettings.neutralAccent === "#52b8e8" && Math.abs(section._hue - Theme.lchOf("#52b8e8").h) < 0.5
            code.submitted("#fa3")
            const brief = ShellSettings.neutralAccent === "#ffaa33"
            for (const wrong of ["", "blue", "#12345", "#12345g", "#11223344"]) code.submitted(wrong)
            root._check(typed && brief && ShellSettings.neutralAccent === "#ffaa33" && code.value === "#FFAA33",
                "a colour code is taken with or without its hash, moves the sliders, and anything else changes nothing")

            ShellSettings.neutralTheme = false
            root._check(row.options.length === 3 && row.activeIndex === 2 && !row._customOpen,
                "a theme from the wallpaper offers the wallpaper's own accents only")
        }
        if (section) section.destroy()
        component.destroy()
        for (let i = keys.length - 1; i >= 0; i--) ShellSettings[keys[i]] = saved[i]
    }

    property var _lockEditorProbe: null

    function _startLockEditorProbe(): void {
        const saved = { provider: ShellSettings.lockProvider, command: ShellSettings.lockCommandCustom,
            tab: MenuState.activeTab, open: MenuState.open, section: MenuState.settingsSection,
            scale: ShellSettings.uiScale, contrast: ShellSettings.highContrast }
        ShellSettings.lockProvider = "custom"
        ShellSettings.lockCommandCustom = "swaylock -f"
        MenuState.selectTab(MenuState.settingsTab)
        MenuState.setSettingsSection("interface")
        MenuState.open = true
        const window = lockEditorWindowFactory.createObject(root)
        root._lockEditorProbe = { window: window, saved: saved }
        _lockEditorSettle.restart()
    }

    Timer {
        id: _lockEditorSettle
        interval: 150
        onTriggered: {
            const s = root._lockEditorProbe
            const f = s.window
            const editor = f.editor
            root._check(editor !== null, "the custom-lock editor builds in a real offscreen window")
            if (editor) {
                const field = root._findTrayNode(editor, item => item.maximumLength !== undefined)
                const save = root._findTrayNode(editor, item => item.label === "Save")
                const revert = root._findTrayNode(editor, item => item.label === "Revert")
                root._check(field && save && revert && field.text === "swaylock -f"
                        && field.Accessible.name === "Lock command" && !editor.dirty && !save.enabled,
                    "the lock editor labels its saved command and starts without pending edits")
                f.requestActivate()
                field.forceActiveFocus()
                field.cursorPosition = field.text.length
                f.input.keyClick(Qt.Key_X)
                root._check(editor.draft === "swaylock -fx" && editor.dirty
                        && ShellSettings.lockCommandCustom === "swaylock -f",
                    "real typing updates the lock draft without changing the saved command")
                f.input.mouseClick(save)
                root._check(ShellSettings.lockCommandCustom === "swaylock -fx"
                        && !editor.dirty && !save.enabled,
                    "clicking Save commits the custom lock command once")
                editor.draft = "swaylock 'unfinished"
                root._check(editor.validationMessage.length > 0 && !save.enabled,
                    "an incomplete quoted lock command displays an error and disables Save")
                editor.save()
                root._check(ShellSettings.lockCommandCustom === "swaylock -fx",
                    "invalid lock input cannot replace the saved command")
                f.input.mouseClick(revert)
                root._check(editor.draft === ShellSettings.lockCommandCustom
                        && editor.validationMessage.length === 0,
                    "Revert restores the previous command and clears its validation error")
                editor.draft = "a".repeat(257)
                root._check(editor.validationMessage.length > 0 && !save.enabled
                        && field.text.length === 257,
                    "an overlong command is visible as invalid rather than silently truncated")
                editor.draft = "gtklock"
                field.forceActiveFocus()
                f.input.keyClick(Qt.Key_Escape)
                root._check(!editor.dirty && field.text === ShellSettings.lockCommandCustom
                        && !field.activeFocus,
                    "Escape discards lock edits and releases the text field's focus")
                editor.draft = "swaylock --image \"/home/me/Lock screen.png\""
                field.forceActiveFocus()
                f.input.keyClick(Qt.Key_Return)
                root._check(!editor.dirty && Settings.customLockCommand.length === 3
                        && Settings.customLockCommand[2] === "/home/me/Lock screen.png",
                    "Enter saves a quoted command without executing it")
                editor.draft = "unsaved"
                MenuState.setSettingsSection("clock")
                root._check(!editor.dirty, "leaving Interface discards its pending command edit")
                MenuState.setSettingsSection("interface")
                editor.draft = "unsaved"
                MenuState.close()
                root._check(!editor.dirty, "closing settings discards its pending command edit")
                editor.draft = "unsaved"
                ShellSettings.lockCommandCustom = "gtklock"
                root._check(!editor.dirty && field.text === "gtklock",
                    "external command changes replace a stale draft and keep the field in sync")
                editor.draft = "unsaved"
                editor.visible = false
                editor.save()
                root._check(!editor.dirty && ShellSettings.lockCommandCustom === "gtklock",
                    "hidden command editors discard their draft and reject saves")
                editor.visible = true
                editor.draft = "unsaved"
                ShellSettings.lockProvider = "auto"
                editor.save()
                root._check(!editor.dirty && ShellSettings.lockCommandCustom === "gtklock",
                    "switching away from a custom provider cannot save an old draft")
                ShellSettings.lockProvider = "custom"
                editor.draft = ""
                editor.save()
                root._check(ShellSettings.lockCommandCustom === "" && Settings.lockCommand.length === 0,
                    "saving an empty custom command deliberately disables the lock action")
                ShellSettings.uiScale = 1.5
                ShellSettings.highContrast = true
                f.width = 232
                f.input.wait(100)
                let fits = true
                for (const item of [field, save, revert]) {
                    const p = item.mapToItem(editor, 0, 0)
                    if (p.x < 0 || p.x + item.width > editor.width + 0.5) fits = false
                }
                root._check(fits && field.height >= field.implicitHeight - 0.5,
                    "lock input and actions fit a narrow pane at the largest interface scale")
            }
            f.close()
            f.destroy()
            ShellSettings.lockProvider = s.saved.provider
            ShellSettings.lockCommandCustom = s.saved.command
            ShellSettings.uiScale = s.saved.scale
            ShellSettings.highContrast = s.saved.contrast
            MenuState.selectTab(s.saved.tab)
            MenuState.setSettingsSection(s.saved.section)
            MenuState.open = s.saved.open
            root._lockEditorProbe = null
            root._next()
        }
    }

    // a search result says what a setting stands at without its page, so its words have to be the row's own
    function _checksSettingValues(rowsFor): void {
        // its row shows a sample of the choice instead: the time, the date
        const sampled = ["clock12h", "compactDate"]
        const stepped = { barHeight: [28, 36, 40, 44], barSpacing: [4, 8, 12], barIconSize: [12, 14, 15, 18],
            barGap: [0, 8], barRadius: [0, 6, 22] }
        const shownBy = row => {
            if (row.displayValue !== undefined) return String(row.displayValue)
            if (row._activeLabel !== undefined) return row._activeLabel
            if (row.model !== undefined && row.currentValue !== undefined) {
                const option = row.model.find(o => o.value === row.currentValue)
                return option ? option.label ?? option.name : null
            }
            return row.checked === undefined ? null : row.checked ? "On" : "Off"
        }
        const wrong = []
        for (const entry of ShellSettings.schema.filter(e => e.l && e.sec !== "-" && sampled.indexOf(e.k) < 0)) {
            const section = entry.sec.split(",")[0]
            const was = ShellSettings[entry.k]
            for (const value of section === "devices" ? [was] : entry.vals ?? stepped[entry.k] ?? [was]) {
                ShellSettings.setValue(entry.k, value)
                const said = SettingValues.text(entry.k)
                // Automatic (hyprlock) and JetBrainsMono (default) say more than fits a result
                const shown = rowsFor(section, entry.k).map(shownBy).filter(text => text !== null)
                if (shown.length > 0 && !shown.some(text => text === said || text.startsWith(said + " (")))
                    wrong.push(entry.k + ": " + said + " for " + shown.join("/"))
            }
            ShellSettings.setValue(entry.k, was)
        }
        root._check(wrong.length === 0, "a search result shows a setting's value in the words of its row: " + wrong.join(", "))
        const nameless = ShellSettings.schema.filter(e => e.l && ["bool", "enum", "int", "real"].indexOf(e.t) >= 0
            && SettingValues.text(e.k).length === 0).map(e => e.k)
        root._check(nameless.length === 0, "every switch, choice and level has a value to show: " + nameless.join(" "))
    }

    function _checksChangedSettings(overview): void {
        const held = {}
        for (const entry of ShellSettings.schema) held[entry.k] = ShellSettings[entry.k]
        ShellSettings.applyValues(SettingValues.defaults(ShellSettings.schema.map(entry => entry.k)))
        root._check(SettingValues.changed().length === 0, "with every setting at its default nothing is listed as changed")
        const layout = ShellSettings.barWidgetOrderLeftKeys
        ShellSettings.applyValues({ barHeight: 44, neutralAccentAuto: true, matugenAccentRole: "tertiary", dndFrom: 20, dnd: true,
            barBorderVisible: false, underlineGlow: true, barShowBluetooth: !ShellSettings.barShowBluetooth, trayHidden: "one,two" })
        ShellSettings.setBarWidgetLayout(layout.slice().reverse(), ShellSettings.barWidgetOrderCenterKeys, ShellSettings.barWidgetOrderRightKeys)
        const list = SettingValues.changed()
        const said = list.map(row => row.page + "/" + row.label + ":" + row.now + "<" + row.usual).join(" ")
        const preset = Theme.neutralAccentPresets.find(p => p.color === ShellSettings.defaultOf("neutralAccent"))?.name
        root._check(said === "Theme/Accent:Wallpaper 3<" + preset + " Bar/Bar line:Reactive<Plain Bar/Thickness:Thick<Slim"
                + " Widgets/Widget order:< Widgets/Hidden tray icons:< Widgets/Bluetooth:On<Off",
            "the changed settings are named as their pages name them, one line for what belongs together, without what is folded away: " + said)
        const fold = root._findTrayNode(overview, it => it.title === "Changed settings" && it.open !== undefined)
        if (fold) fold.open = true
        const row = label => root._findTrayNode(fold, it => it.title === label && it.modelData !== undefined)
        const labels = list.map(entry => entry.label)
        root._check(fold && labels.every(label => row(label)?.valueText === "Reset"), "Overview lists each changed setting with a button that resets it")
        for (const label of labels) row(label)?.activated()
        root._check(SettingValues.changed().length === 0 && labels.every(label => row(label)?.valueText === "Undo")
                && ShellSettings.barBorderVisible && !ShellSettings.underlineGlow && ShellSettings.dnd && ShellSettings.dndFrom === 20,
            "each is put back alone, and its row stays with a way to take that back")
        for (const label of labels) row(label)?.activated()
        root._check(SettingValues.changed().map(entry => entry.label + entry.now).join() === list.map(entry => entry.label + entry.now).join(),
            "undo in the list brings back the values it had")
        if (fold) fold.open = false
        ShellSettings.applyValues({ underlineGlow: true, underlineNotifGlow: !ShellSettings.defaultOf("underlineNotifGlow"),
            valuesOnHover: true, hoverLevelBar: !ShellSettings.defaultOf("hoverLevelBar"), levelRings: true })
        const lit = SettingValues.changed()
        root._check(lit.find(entry => entry.keys[0] === "underlineNotifGlow")?.place === "Line lights up for"
                && lit.every(entry => entry.glyph.length > 0) && !lit.some(entry => entry.keys[0] === "hoverLevelBar"),
            "a changed setting says the heading it is under, and level lines are left out while rings take their place")
        ShellSettings.applyValues(held)
    }

    property var _settingsSearchProbe: null

    function _startSettingsSearchProbe(): void {
        const saved = { tab: MenuState.activeTab, open: MenuState.open,
            section: MenuState.settingsSection, scale: ShellSettings.uiScale,
            reduce: ShellSettings.reduceMotion }
        MenuState.selectTab(MenuState.settingsTab)
        MenuState.open = true
        MenuState.setSettingsSection("theme")
        ShellSettings.reduceMotion = true
        root._settingsSearchProbe = { saved: saved,
            window: settingsSearchWindowFactory.createObject(root) }
        _settingsSearchSettle.restart()
    }

    Timer {
        id: _settingsSearchSettle
        interval: 150
        onTriggered: {
            const state = root._settingsSearchProbe
            const f = state.window
            const search = f.search
            root._check(search !== null, "settings search builds in a real offscreen window")
            if (search) {
                const input = root._findTrayNode(f.nav, item => item.maximumLength !== undefined)
                const clear = root._findTrayNode(f.nav, item => item.accessibleName === "Clear settings query")
                root._check(input && input.Accessible.name === "Search settings"
                        && input.maximumLength === 256 && !search.searching,
                    "settings search exposes a labelled, bounded text field")
                f.requestActivate()
                f.input.mouseClick(input)
                root._check(input.width > 100 && input.activeFocus,
                    "search input has usable geometry and focus on the first opening frame")
                f.input.keyClick(Qt.Key_F)
                root._check(search.query === "f", "typing immediately after opening search preserves the first character")
                search.focusSearch()
                f.input.keyClick(Qt.Key_F)
                f.input.keyClick(Qt.Key_O)
                f.input.keyClick(Qt.Key_N)
                f.input.keyClick(Qt.Key_T)
                f.input.wait(40)
                root._check(search.query === "font" && search.results.some(row => row.section === "interface"),
                    "real typing locates Interface through a font query")
                const result = root._findTrayNode(search, item => item.title === "Font" && item.status === "Interface")
                root._check(result !== null, "a settings match names the setting first and its page under it")
                if (result) f.input.mouseClick(result)
                root._check(MenuState.settingsSection === "interface" && !search.searching
                        && !search.expanded && input.text === "font",
                    "clicking a settings result selects its section and keeps the query")
                search.query = "bar"
                root._check(search.results.length > 4,
                    "a broad settings query retains matches beyond the visible result cap")
                root._check(search.resultSummary.indexOf("Scroll for more") >= 0,
                    "a capped settings result list explicitly announces additional matches")
                search.choose(search.results.length)
                root._check(search.searching && MenuState.settingsSection === "interface",
                    "a row outside the current results cannot be selected through search")
                f.input.wait(Motion.fast + 20)
                if (clear) f.input.mouseClick(clear)
                root._check(clear && !search.expanded && search.query.length === 0
                        && input.activeFocus && search.results.length === 0,
                    "clearing the query leaves the field ready for another query")
                MenuState.settingsTyped = "z"
                root._check(search.expanded && search.query === "z" && input.activeFocus && input.cursorPosition === 1,
                    "a letter typed with no field focused opens settings search with that letter in it")
                f.input.keyClick(Qt.Key_Escape)
                root._check(!search.searching && !search.expanded && !search.dismissInline() && input.activeFocus,
                    "Escape clears the results and keeps focus in the search field")
                const quiet = Notifications.dnd
                MenuState.openSearch()
                const offered = search.results.map(row => row.go)
                f.input.keyClick(Qt.Key_Return)
                const untouched = search.offering && Notifications.dnd === quiet
                f.input.keyClick(Qt.Key_F)
                const narrowed = search.searching && !search.offering && search.query === "f"
                f.input.keyClick(Qt.Key_Backspace)
                const relisted = search.offering && search.searching && MenuState.settingsSearching && input.activeFocus
                f.input.keyClick(Qt.Key_Down)
                const onFirst = root._findTrayNode(search, item => item.activeFocus && item.title === "Do Not Disturb") !== null
                root._check(offered[0] === "toggle:dnd" && offered.indexOf("power") > 0 && offered.every(go => MenuState._offered(go))
                        && untouched && narrowed && relisted && onFirst,
                    "a search asked for lists what it can do until something is typed, and Enter there does nothing ("
                        + [offered.length, untouched, narrowed, relisted, onFirst] + ")")
                MenuState.setSettingsSection("interface")
                MenuState.settingsResultsReturned()
                root._check(!search.searching && !MenuState.settingsSearching && MenuState.settingsSection === "interface",
                    "a page picked from that list's side stays, and the empty field does not bring the list back")
                search.query = "calendarWeekStart"
                search.focusSearch()
                root._check(search.resultSummary === "1 result · Enter to open",
                    "a unique settings match advertises its Enter action")
                f.input.keyClick(Qt.Key_Return)
                root._check(MenuState.settingsSection === "clock" && !search.expanded,
                    "Enter opens a unique settings match and folds search away")
                search.query = "dismiss after"
                search.focusSearch()
                const focusedTitle = () => {
                    const it = input.Window.window ? input.Window.window.activeFocusItem : null
                    return it && it.title !== undefined ? it.title : ""
                }
                f.input.keyClick(Qt.Key_Down)
                f.input.wait(40)
                const downOne = focusedTitle() === search.results[0].keyLabel
                f.input.keyClick(Qt.Key_Down)
                f.input.wait(40)
                const downTwo = focusedTitle() === search.results[1].keyLabel
                f.input.keyClick(Qt.Key_Up)
                f.input.wait(40)
                f.input.keyClick(Qt.Key_Up)
                f.input.wait(40)
                root._check(downOne && downTwo && input.activeFocus && search.expanded,
                    "arrow keys walk from the settings search field through its results and back")
                root._check(search.results.map(row => row.section + ":" + row.keyLabel).join()
                        === "popups:Dismiss after,warnings:Dismiss after,warnings:Dismiss alerts after",
                    "search lists every setting that matches, a page's best first")
                search.choose(2)
                root._check(MenuState.settingsSection === "warnings" && !search.expanded,
                    "a page's second match opens like its first")
                search.query = "bar"
                search.focusSearch()
                const lead = search.results[0]
                root._check(lead && search.resultSummary.indexOf("Enter opens " + (lead.keyLabel || lead.label)) >= 0,
                    "a broad settings query names what Enter will open, as the first result does")
                f.input.keyClick(Qt.Key_Return)
                root._check(MenuState.settingsSection === "surface" && !search.expanded,
                    "Enter opens the top match of a broad settings query")
                MenuState.setSettingsSection("interface")
                search.query = "qzx nonexistent"
                root._check(search.results.length === 0
                        && root._findTrayNode(search, item => item.text === "No matching settings. Try a feature name.") !== null,
                    "an unmatched settings query gives an explicit empty-state hint")
                search.query = "font"
                MenuState.settingsDrawn = true
                search.shown = false
                const fading = search.searching && search.results.length > 0 && input.text === "font"
                search.choose(0)
                search.submit()
                root._check(fading && MenuState.settingsSection === "interface" && search.searching,
                    "a search stays as it is while its window fades, and takes no more clicks")
                MenuState.settingsDrawn = false
                root._check(!search.searching && search.results.length === 0 && input.text === "",
                    "leaving settings clears its query and results")
                search.shown = true
                search.query = "font"
                const beforeHiddenChoice = MenuState.settingsSection
                search.visible = false
                search.choose(0)
                root._check(!search.searching && MenuState.settingsSection === beforeHiddenChoice,
                    "hidden settings search rejects navigation through an old result")
                search.visible = true
                search.query = "font"
                MenuState.setSettingsSection("clock")
                root._check(!search.searching,
                    "a sidebar or IPC section request replaces the search with that section")
                MenuState.settingsResultsReturned()
                MenuState.setSettingsSection("clock")
                root._check(!search.searching,
                    "retapping the selected settings section also clears search")
                ShellSettings.uiScale = 1.5
                f.width = f.nav.width + 232
                search.query = "notifications"
                f.input.wait(60)
                const row = root._findTrayNode(search, item => item.title === "Notifications")
                const title = root._findTrayNode(row, item => item.text === "Notifications")
                root._check(row && title && !title.truncated
                        && row.x + row.width <= search.width + 0.5
                        && input.width > 100,
                    "settings results and their input remain readable in a narrow pane at the largest scale")
                ShellSettings.uiScale = 1
                f.width = f.nav.width + 700
                MenuState.settingsQuery = "font"
                const asked = []
                const listen = typed => asked.push(typed)
                MenuState.settingsFieldRequested.connect(listen)
                const found = search.searching && search.results.length > 0 && input.visible
                MenuState.settingsTyped = "b"
                search.focusSearch()
                MenuState.settingsResultsRequested(false)
                f.input.wait(30)
                const onResult = root._findTrayNode(search, item => item.activeFocus && item.title !== undefined)
                const awakeWas = Idle.keepAwake
                Idle.setKeepAwake(false, 0)
                MenuState.settingsQuery = "caffeine"
                f.input.wait(30)
                const awakeRow = root._findTrayNode(search, item => item.title === "Keep Awake")
                const before = [awakeRow?.status, awakeRow?.valueText, search.resultSummary].join()
                search.choose(0, true)
                const after = [awakeRow?.status, awakeRow?.valueText, search.resultSummary].join()
                root._check(before === "Off,Turn on,Enter turns Keep Awake on" && Idle.keepAwake
                        && after === "On,Turn off,Enter turns Keep Awake off" && search.searching && MenuState.settingsActive,
                    "Enter on a quick action switches it where it stands and says so: " + before + " / " + after)
                Idle.setKeepAwake(awakeWas, 0)
                MenuState.settingsQuery = "volume"
                const inSettings = search.results[0]?.go
                MenuState.searchFromMenu = true
                root._check(inSettings === "" && search.results[0]?.go === "home:volume",
                    "volume finds the bar's widget first in Settings, and the outputs first when the search began in the menu")
                MenuState.settingsQuery = "time"
                root._check(search.results[0]?.go === "" && MenuState.searchPlaces("time").some(place => place.go === "toggle:keepAwake")
                        && MenuState.searchPlaces("lock")[0]?.meant === true,
                    "from the menu too, a setting called what was typed leads what only has a word beginning so ("
                        + search.results.slice(0, 4).map(row => row.go + ":" + (row.keyLabel || row.label)).join() + ")")
                MenuState.searchFromMenu = false
                Idle.setKeepAwake(true, 0)
                MenuState.settingsQuery = "turn on keep awake"
                const already = search.resultSummary
                search.submit()
                const left = Idle.keepAwake
                MenuState.settingsQuery = "disable keep awake"
                search.submit()
                root._check(already === "Keep Awake is on already" && left && !Idle.keepAwake,
                    "Enter does what the words say, never the opposite: " + [already, left, Idle.keepAwake])
                Idle.setKeepAwake(awakeWas, 0)
                // the compositor's own shortcuts, as its config names them
                const bindsWas = [Keybinds.rows, Keybinds._stale]
                const bind = (mask, key, words) => ({ modmask: mask, key: key, dispatcher: "HL.Dispatcher(exec_cmd)", arg: "57", has_description: words.length > 0, description: words })
                Keybinds._stale = false
                Keybinds.rows = KeybindList.parse(JSON.stringify([bind(64, "Q", "Close window"), bind(64, "F", "Fullscreen window"), bind(65, "left", "Move window left"),
                    bind(65, "right", "Move window right"), bind(64, "G", "Group windows"), bind(64, "T", ""), bind(64, "E", "Öffne Dateien")]), 500)
                const keysFor = query => { MenuState.settingsQuery = query; return search.results.filter(row => row.binds).map(row => row.label + "=" + row.keys).join() }
                const closing = keysFor("close") + "|" + search.resultSummary
                const many = keysFor("window")
                root._check(closing === "Close window=Super + Q|On your keyboard already · Enter opens Keybinds"
                        && keysFor("super q") === "Close window=Super + Q" && keysFor("öffne") === "Öffne Dateien=Super + E"
                        && keysFor("q") === "" && keysFor("run") === "",
                    "a shortcut is found by what it does or by its keys, and one that says nothing of itself is not: " + closing)
                root._check(many === "Close window=Super + Q,Fullscreen window=Super + F,Move window left=Super + Shift + Left,More shortcuts="
                        && !(MenuState.searchSettings("window").length === 0),
                    "beside settings three shortcuts show, after them, and a row for the rest: " + many)
                MenuState.settingsQuery = "move window"
                const calledIt = search.results[0]?.label + "," + search.results.some(row => !row.binds)
                MenuState.settingsQuery = "window title"
                root._check(calledIt === "Move window left,true" && !search.results[0]?.binds && MenuState.searchSettings("cheat sheet")[0]?.section === "keybinds",
                    "a shortcut called what was typed comes before a page that only has the words, and not before a setting of that name: " + calledIt)
                MenuState.settingsQuery = "close"
                search.choose(0, true)
                root._check(MenuState.settingsSection === "keybinds" && !search.searching && Keybinds.wanted === "close",
                    "a shortcut's result opens Keybinds with the words typed in its filter: " + MenuState.settingsSection + " " + Keybinds.wanted)
                Keybinds.wanted = ""
                Keybinds.rows = bindsWas[0]
                Keybinds._stale = bindsWas[1]
                MenuState.settingsQuery = ""
                root._check(found && asked.join() === "fontb," && onResult && !search.searching && !search.expanded,
                    "with its field above the page list, search lists the matches for it, hands typing back and takes Down")
                MenuState.settingsQuery = "font"
                MenuState.settingsResultsRequested(true)
                root._check(MenuState.settingsQuery === "font" && MenuState.settingsSection === "interface"
                        && !search.searching && !MenuState.settingsSearching,
                    "Enter in the field above the page list opens the first match and leaves the words in the field")
                MenuState.settingsQuery = "bar"
                search.choose(2, true)
                const away = !search.searching && search.results.length === 0 && MenuState.settingsQuery === "bar"
                MenuState.settingsResultsReturned()
                const back = search.searching && MenuState.settingsSearching && search.results.length > 4
                MenuState.settingsResultsRequested(false)
                f.input.wait(30)
                const third = root._findTrayNode(search, item => item.activeFocus && item.title !== undefined)
                root._check(away && back && third && third.title === search.results[2].keyLabel,
                    "the words typed keep their results: one step brings them back, and the arrows go on from the one opened")
                MenuState.setSettingsSection("clock")
                const paged = !search.searching && MenuState.settingsQuery === "bar"
                search.focusSearch()
                MenuState.settingsResultsReturned()
                search.dismissInline()
                root._check(paged && !search.searching && MenuState.settingsQuery === "",
                    "a page picked from the list keeps the words too, and Escape on the results clears them")
                MenuState.settingsQuery = "output"
                const sound = search.results[0]
                MenuState.settingsQuery = "volume"
                const level = search.results
                root._check(sound && sound.go === "home:volume" && level[0].go === "" && level.some(row => row.go === "home:volume"),
                    "a search for the sound output leads with where it is, and one that names a setting leads with that")
                MenuState.settingsQuery = "bar opacity"
                f.input.wait(30)
                const opacityRow = root._findTrayNode(search, item => item.title === "Bar opacity")
                root._check(opacityRow && opacityRow.status === "Theme"
                        && opacityRow.valueText === SettingValues.text("barOpacity") && opacityRow.valueText.endsWith("%"),
                    "a result shows the page it is on and what the setting stands at now")
                MenuState.settingsQuery = ""
                MenuState.settingsFieldRequested.disconnect(listen)
                ShellSettings.uiScale = 1.5
                f.width = f.nav.width + 232
                search.visible = false
                const page = settingsPageFactory.createObject(f.contentItem, {
                    x: f.nav.width, width: 232, active: true
                })
                const pageSearch = root._findTrayNode(page, item => typeof item.choose === "function")
                const detail = page.children.find(child => child._bodyGap !== undefined)
                root._check(pageSearch && detail, "Settings embeds search above its section body")
                if (pageSearch && detail) {
                    root._check(!pageSearch.expanded && detail.y === 0
                            && page.implicitHeight === detail.height,
                        "collapsed settings search occupies the existing heading without adding a row")
                    const scroller = flickableFactory.createObject(root)
                    scroller.interactive = Qt.binding(() => scroller.height < 150)
                    page.scroller = scroller
                    const pinHeader = detail.children.find(child => child.pinnedToViewport === true)
                    const pinClip = detail.children.find(child => child._bleed !== undefined)
                    scroller.contentY = 120
                    const pinnedNow = pinHeader && pinClip && pinHeader.y === 120 && pageSearch.y >= 120
                        && pinClip.clip && pinClip.y === 120 + page.pinnedHeight
                    scroller.contentY = 0
                    root._check(pinnedNow && pinHeader.y === 0 && !pinClip.clip,
                        "a scrolled settings page holds its header and search in place and cuts the body below them")
                    root._check(page.revealOffset(600, 50) === 200 && page.revealOffset(120, 50) === 50
                            && page.revealOffset(300, -4) === 100,
                        "a search result lands a third of the way down, or below a pinned header taller than that")
                    const insetView = insetScrollFactory.createObject(f.contentItem)
                    insetView.target.forceActiveFocus(Qt.TabFocusReason)
                    f.input.wait(30)
                    const shownBelow = insetView.contentY === 220
                    insetView.contentY = 400
                    insetView.forceActiveFocus()
                    insetView.target.forceActiveFocus(Qt.TabFocusReason)
                    f.input.wait(30)
                    const revealedUnder = insetView.contentY === 260
                    insetView.contentY = 0
                    insetView.pinnedTarget.forceActiveFocus(Qt.TabFocusReason)
                    f.input.wait(30)
                    root._check(shownBelow && revealedUnder && insetView.contentY === 0,
                        "keyboard focus reveals a row below a pinned header and leaves the header's own controls alone")
                    insetView.destroy()
                    scroller.contentY = 200
                    scroller.flick(0, -1000)
                    pageSearch.query = "font"
                    root._check(!detail.visible && !detail.enabled && page.implicitHeight === pageSearch.height,
                        "search results replace the section's controls and leave none of its height to scroll through")
                    root._check(!scroller.interactive && !scroller.flicking && scroller.contentY === scroller.originY,
                        "search results stop outer scroll momentum and keep the field out of blank held-height space")
                    scroller.height = 160
                    const stub = selectStubFactory.createObject(root)
                    MenuState.claimSettingsSelect(stub)
                    root._check(page.dismissInline() && stub.folded && pageSearch.searching,
                        "an open settings dropdown is dismissed before the search query")
                    stub.destroy()
                    root._check(page.dismissInline() && !pageSearch.searching && detail.visible,
                        "dismissing the settings search restores the current section")
                    root._check(!scroller.interactive,
                        "closing search restores the original scroll binding's current value")
                    scroller.height = 100
                    root._check(scroller.interactive,
                        "the restored scroll binding continues responding to viewport changes")
                    scroller.contentY = 300
                    scroller.flick(0, -1000)
                    f.input.keyClick(Qt.Key_F, Qt.ControlModifier)
                    const heldAt = scroller.contentY
                    f.input.wait(30)
                    root._check(input.activeFocus && !scroller.flicking
                            && heldAt > scroller.originY && scroller.contentY === heldAt,
                        "Ctrl+F stops scrolling and focuses the sidebar search where the page stands")
                    const order = [ShellSettings.barWidgetOrderLeft, ShellSettings.barWidgetOrderCenter,
                        ShellSettings.barWidgetOrderRight]
                    const volumeShown = ShellSettings.barShowVolume
                    pageSearch.query = "barShowVolume"
                    f.input.keyClick(Qt.Key_Return)
                    let volumeToggle = null
                    for (let i = 0; i < 20; i++) {
                        f.input.wait(30)
                        volumeToggle = root._findTrayNode(page, item => item.searchKey === "barShowVolume")?.toggleControl
                        if (volumeToggle && page._revealKey.length === 0) break
                    }
                    root._check(MenuState.settingsSection === "widgets" && !!volumeToggle?.activeFocus,
                        "opening a bar widget from settings search focuses its switch")
                    f.input.keyClick(Qt.Key_Space)
                    root._check(ShellSettings.barShowVolume !== volumeShown
                            && order[0] === ShellSettings.barWidgetOrderLeft && order[1] === ShellSettings.barWidgetOrderCenter
                            && order[2] === ShellSettings.barWidgetOrderRight,
                        "Space on a revealed widget switches its visibility without moving it")
                    ShellSettings.barShowVolume = volumeShown
                    ShellSettings.setBarWidgetLayout(order[0], order[1], order[2])
                    // taller content than view, or taking the focus alone puts the page back at its start
                    scroller.height = 6000
                    scroller.contentHeight = 20000
                    scroller.contentY = 300
                    pageSearch.sectionChosen("widgets", "barShowVolume", false)
                    f.input.wait(150)
                    root._check(page._revealKey.length === 0 && scroller.contentY === 0,
                        "a result on the page already open scrolls up to a row near its top")
                    page.scroller = null
                    scroller.destroy()
                    pageSearch.query = "font"
                    page.active = false
                    root._check(!pageSearch.searching && !pageSearch.expanded && input.text === "",
                        "switching away from Settings clears the search state")
                }
                page.destroy()
            }
            f.close()
            f.destroy()
            ShellSettings.uiScale = state.saved.scale
            ShellSettings.reduceMotion = state.saved.reduce
            MenuState.selectTab(state.saved.tab)
            MenuState.setSettingsSection(state.saved.section)
            MenuState.open = state.saved.open
            root._settingsSearchProbe = null
            root._next()
        }
    }

    // A zone's Repeater renders a plain JS array, so writing a new order regenerates it:
    // the replacements are built first and the originals are destroyed on a later turn.
    // That out-of-order teardown is what closed the menu on a reorder and on a reset,
    // so drive the real settings writes through a stand-in for the widget holding the anchor.
    Item {
        id: anchorZone
        Repeater {
            id: anchorSlots
            model: ShellSettings.barWidgetOrderLeftKeys
            delegate: Item {
                required property string modelData
                property bool keepLoaded: false
                Component.onCompleted: keepLoaded = true
                Loader {
                    active: parent.keepLoaded
                    sourceComponent: parent.modelData === "workspaces" ? anchorHolder : null
                }
            }
        }
    }

    // the real widget, not a stand-in: its own reclaim wiring is what the teardown broke
    Component {
        id: anchorHolder
        Workspaces { screen: Quickshell.screens[0] ?? null }
    }

    function _liveAnchorHolder(): var {
        for (let i = 0; i < anchorSlots.count; i++) {
            const slot = anchorSlots.itemAt(i)
            if (slot && slot.modelData === "workspaces")
                return slot.children.length > 0 ? slot.children[0].item : null
        }
        return null
    }

    property bool _savedLoadedForTeardown: false

    function _startAnchorTeardown(): void {
        root._savedLoadedForTeardown = ShellSettings._loaded
        ShellSettings._loaded = true
        {
            // the workspaces' fallback is for opens no widget holds: as the menu opened it took over the network
            // icon's anchor and sent the card to the workspaces at the other end of the bar
            const holder = root._liveAnchorHolder()
            const screen = Quickshell.screens[0] ?? null
            MenuState.openAt(300, screen, probeAnchor)
            if (holder) holder._syncMenuAnchor()
            const keptWidget = MenuState.anchorX === 300
            MenuState.close()
            MenuState.openUnanchored()
            if (holder) holder._syncMenuAnchor()
            const followed = holder !== null && MenuState.anchorX === holder.menuAnchorX
            MenuState.close()
            root._check(holder !== null && holder._anchorFallbackBar && keptWidget && followed,
                "a menu a widget opened keeps that widget's x; one opened without a widget follows the workspaces")
        }
        MenuState.toggleAt(7, Quickshell.screens[0] ?? null, null)
        MenuState._setAnchor(root._liveAnchorHolder())
        root._check(MenuState.open && MenuState.anchorSource !== null,
            "the anchor stand-in stands in for the widget the menu opened from")
        ShellSettings.setBarWidgetLayout(["media", "workspaces"],
            ShellSettings.barWidgetOrderCenterKeys, ShellSettings.barWidgetOrderRightKeys)
        ShellSettings.resetBarWidgets()
        _anchorTeardownSettle.restart()
    }

    Timer {
        id: _anchorTeardownSettle
        interval: 300
        onTriggered: {
            root._check(MenuState.open,
                "reordering and resetting bar widgets leaves the menu open")
            root._check(MenuState.anchorSource === root._liveAnchorHolder(),
                "the surviving widget, not a discarded rebuild, holds the menu anchor")
            MenuState.close()
            ShellSettings.resetBarWidgets()
            ShellSettings._loaded = root._savedLoadedForTeardown
            root._next()
        }
    }

    function _runPersistenceGuardsProbe(): void {
        const externalText = '{"source":"external edit"}'
        const sessionText = '{"source":"session"}'
        persistenceGuardFixture.setText(externalText)
        const store = persistedFileFactory.createObject(root, {
            path: persistenceGuardFixture.path,
            serialize: function() { return sessionText }
        })
        store.writeAllowed = true
        store.writePaused = true
        store.queue()
        store.flush(false)
        store.flush(true)
        persistenceGuardFixture.reload()
        root._check(persistenceGuardFixture.text() === externalText
                && store.lastSavedText.length === 0,
            "a pending migration backup blocks ordinary and forced persistence without claiming a save")
        store.stop()
        root._check(store.writePaused,
            "cancelling a debounce cannot lift a pending backup's persistence barrier")
        store.writePaused = false
        // hold the fileChanged-to-loaded window: a shutdown flush must not beat the owner's read
        store._reloading = true
        store.flush(true)
        persistenceGuardFixture.reload()
        root._check(persistenceGuardFixture.text() === externalText,
            "a forced flush preserves an external edit whose reload is still pending")
        root._check(store.lastSavedText.length === 0,
            "a protected flush does not claim stale in-memory text was saved")
        store._reloading = false
        const saved = store.flush(true)
        persistenceGuardFixture.reload()
        root._check(saved === true && persistenceGuardFixture.text().trim() === sessionText,
            "a forced flush still saves when the file has no unresolved reload")
        const blocked = persistedFileFactory.createObject(root, {
            path: persistenceGuardFixture.path + "/unwritable.json",
            writeAllowed: true,
            serialize: () => sessionText
        })
        const failedSave = blocked.flush(true)
        root._check(failedSave === false && blocked.failureCount === 1 && blocked.lastSavedText.length === 0,
            "a real filesystem write error leaves no confirmed text and returns failure")
        blocked.destroy()
        store._pendingForDir = true
        store.stop()
        root._check(!store.pending,
            "stopping a writer cancels a deferred directory-ready save")
        store.queue()
        root._check(store.pending, "a stopped writer accepts a new save request")
        store.stop()
        root._check(!store.pending, "stopping a writer also cancels its debounce timer")

        let removedReadSeen = false
        store.watchChanges = true
        store.loadFailed.connect(function() { removedReadSeen = true })
        const removal = boundedProcessFactory.createObject(root, {
            command: ["rm", "--", store.path], timeoutMs: 2000
        })
        removal.running = true
        const removalDeadline = Date.now() + 3000
        while ((!removedReadSeen || removal.running) && Date.now() < removalDeadline)
            discoveryClock.wait(10)
        root._check(removedReadSeen && !removal.running,
            "removing a watched settings fixture reports the failed reload")
        root._check(store.lastSavedText.length === 0,
            "a failed reload invalidates the saved-content cache for a removed file")
        store.flush(true)
        persistenceGuardFixture.reload()
        root._check(persistenceGuardFixture.text().trim() === sessionText,
            "flushing unchanged settings recreates a file removed after the previous save")
        removal.destroy()
        store.destroy()
        root._next()
    }
}
