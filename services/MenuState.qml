pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"
import "SettingsTree.js" as SettingsTree

AnchoredPopupState {
    id: root

    readonly property bool armed: true
    controlSurface: true
    anchorX: 10

    readonly property int homeTab: 0
    readonly property int settingsTab: 1
    readonly property int recentTab: 2
    readonly property int mediaTab: 3
    property int _activeTab: homeTab
    property int _previousTab: homeTab
    readonly property int activeTab: _activeTab
    readonly property int previousTab: _previousTab
    readonly property int tabDirection: {
        const delta = tabPosition(activeTab) - tabPosition(previousTab)
        return delta === 0 ? 0 : (delta > 0 ? 1 : -1)
    }
    readonly property bool homeActive: open && activeTab === homeTab
    // the volume and brightness sliders on Home are in view (the menu window keeps it); scrolled past them, a level key's answer is the OSD
    property bool homeLevelsShown: true
    // Settings is a surface of its own in the middle of the screen, and the panel on the bar shows the other tabs. One
    // state holds both, so a keybind, the rail and a link on a page all ask for it the same way
    readonly property bool settingsActive: open && activeTab === settingsTab
    readonly property bool menuOpen: open && activeTab !== settingsTab
    // the tab the panel shows: it keeps the one it had while Settings is up, and closes on that page
    readonly property int menuTab: _menuTab
    property int _menuTab: homeTab
    anchored: activeTab !== settingsTab
    readonly property bool recentActive: open && activeTab === recentTab
    readonly property bool mediaActive: open && activeTab === mediaTab

    // the height History closed at: the menu's window unloads a moment after it closes, so a
    // reopen builds it again and opens at this instead of growing from the placeholder's while the page fades in
    property real recentClosedHeight: 0

    // empty means every app; the rail owns the value, the page only reads it
    property string recentFilter: ""
    function setRecentFilter(name: string): void {
        root.recentFilter = String(name ?? "")
    }

    // hovering the active workspace is a strong signal that the menu is about
    // to open. Let the shell prepare its LazyLoader between frames, while
    // keeping ownership explicit so a rebuilt or second monitor cannot cancel
    // another bar's request
    property QtObject warmSource: null
    property var warmScreen: null
    property var surfaceScreen: null
    property var settingsScreen: null
    readonly property bool warmRequested: warmSource !== null

    function requestWarm(source, screen): void {
        if (!source || root.open) return
        root.warmSource = source
        root.warmScreen = screen ?? null
        _warmExpiry.restart()
    }

    function cancelWarm(source): void {
        if (root.warmSource !== source) return
        _warmExpiry.stop()
        root.warmSource = null
        root.warmScreen = null
    }

    // a hover is only a speculative open: release the prepared window if no click follows
    Timer {
        id: _warmExpiry
        interval: 2500
        onTriggered: root.cancelWarm(root.warmSource)
    }

    property string settingsSection: "theme"
    // how far down each page was left: a page comes back where it was, after another page and after a close
    readonly property var settingsPlaces: ({})

    // SelectRow dropdowns are inline, so two open at once stack their option
    // lists and retarget the panel height twice. Keep one owner for the whole
    // settings surface and ask the previous row to fold before the next opens
    property var settingsSelectOwner: null
    readonly property bool settingsSelectOpen: settingsSelectOwner !== null
    signal settingsSelectClaimed()
    // a switch flipped by hand: the rows it opens can land under the edge of a capped page
    signal settingsRevealRequested(Item row)
    function claimSettingsSelect(owner): void {
        if (!owner || settingsSelectOwner === owner) return
        const previous = settingsSelectOwner
        if (previous) previous._setOpen(false)
        settingsSelectOwner = owner
        root.settingsSelectClaimed()
    }
    function releaseSettingsSelect(owner): void {
        if (settingsSelectOwner === owner) settingsSelectOwner = null
    }
    function closeSettingsSelect(): void {
        const previous = settingsSelectOwner
        settingsSelectOwner = null
        if (previous) previous._setOpen(false)
    }
    onOpenChanged: {
        // on the way in, so a closing History keeps its rows; a missed-notification badge must not land on last time's app
        if (open) recentFilter = ""
        else {
            keyboardEntry = false
            settingsTyped = ""
            settingsFieldAsked = false
            closeSettingsSelect()
        }
    }

    readonly property var settingsTree: SettingsTree.tree
    readonly property var flatSections: SettingsTree.flatSections

    readonly property var _settingsSearchAliases: ({
        theme: "looks accent custom wallpaper palette colors transparency transparent frosted matugen dark light mode black base border outline",
        interface: "font typeface text size bigger larger smaller zoom icons scale accessibility animations contrast",
        keybinds: "keyboard shortcuts keybindings hotkeys bindings binds cheatsheet cheat sheet hyprland power menu lock key screenshot recording color picker ocr copy text",
        devices: "display monitor screen multi second external primary brightness ddc ddcutil external backlight dim keyboard light lock command hyprlock swaylock gtklock night light blue hyprsunset wlsunset dock overlay",
        surface: "panel taskbar move bar position top bottom left right layout size shape corners rounded floating margin tooltip underline glow screenshot pulse activity spacing gaps padding dividers compact",
        widgets: "widgets show hide arrange reorder move widgets drag add remove position place left center right tray all apps layout caps lock language window title battery wifi wi-fi internet ethernet network vpn bluetooth microphone status ram processes indicators collapse double clicks modules custom module script exec",
        workspaces: "workspaces virtual desktops markers numbers apps icons task view mission control spaces labels pager",
        clock: "clock time date calendar week sunday monday seconds temperature forecast events khal agenda appointments",
        media: "music song spotify now playing playback player tracks artwork album cover art spectrum visualizer cava audio",
        popups: "notifications popup quiet hours do not disturb dnd critical gaming privacy notification history retention saved muted mute unmute apps priority allow always breakthrough through clear limit notification center centre alerts sender",
        warnings: "on screen display volume sound audio speaker brightness feedback popup integrated floating battery cpu temperature hot overheating critical alerts threshold disk storage space full",
        updates: "about help updates upgrade version release changelog install diagnostics health repair tools dependencies recovery reset restore defaults settings maintenance daily shell check doctor fix problems software update pacman paru yay dnf apt packages feature readiness"
    })

    // the words a row shows besides its title (its chips) or answers to, so the row itself is found and flashed.
    // A real word the index lacks is otherwise "corrected" to a near one: wave found History, charging found screen sharing
    readonly property var _settingsKeyAliases: ({
        mediaVisualizerStyle: "wave bars pulse",
        mediaVisualizerPreset: "preset eco balanced smooth fps",
        clock12h: "clock time 12 hour 24 hour twelve twenty four 12h 24h am pm",
        reduceMotion: "disable animations animation speed transitions effects",
        surfaceBlur: "acrylic vibrancy frosted",
        barPosition: "move bar top bottom left right side sidebar vertical edge",
        barBorderVisible: "outline underline border frame edge",
        barHeight: "height compact tall slim thick",
        barWidth: "width",
        barSpacing: "tight wide gaps",
        wsActiveMarker: "gem dot line",
        wsPreview: "thumbnail peek",
        dotStyle: "bullet ring slash none short separators",
        barSeparatorMode: "groups every divider placement",
        dndSchedule: "scheduled do not disturb dnd focus assist",
        dndFrom: "from",
        dndTo: "to until",
        notifPopupEnabled: "banner banners toast",
        notifPosition: "notification position corner",
        notifFullscreenSilence: "focus game games mode meeting",
        notifMaxVisible: "max shown stack",
        notifDefaultTimeout: "notification popup timeout duration",
        calendarWeekStart: "first day region locale",
        weatherEnabled: "forecast rain snow sunny",
        weatherPlace: "location city town weather",
        networkTrafficStats: "upload download traffic bandwidth",
        systemShowMemory: "ram",
        barRadius: "rounded corners radius border highlight osd",
        updatesWidget: "flatpak",
        batteryLowThreshold: "low below threshold",
        tempHotThreshold: "hot above threshold overheating",
        sysAlertTimeout: "disk full",
        overlayMonitor: "overlay display follow focus primary main monitor",
        barDisabledMonitors: "bar output multiple displays monitors",
        lockProvider: "screensaver screen saver lock screen",
        nightLightProvider: "nightlight warm sunset sunrise redshift night mode blue light filter night color shift gamma gammastep",
        // off shows the battery percentage and other readings all the time
        valuesOnHover: "reveal battery percentage percent",
        batteryAutoHide: "charging plugged",
        osdChargedNotify: "charging",
        uiScale: "ui scale interface display scaling dpi hidpi font size bigger text",
        trayWidget: "systray notification area menu bar icons background apps",
        barIconSize: "tray",
        barGap: "margin margins",
        barOpacity: "transparency transparent translucent see through",
        barShowNetwork: "wifi wi fi internet ethernet",
        neutralAccentAuto: "custom color own hue",
        matugenAccentRole: "accent role color",
        underlineGlow: "reactive line mode",
        underlineFullWidth: "full width length",
        systemRings: "style rings circles gauges",
        weatherUnit: "units celsius fahrenheit",
        neutralTheme: "source palette color scheme wallpaper neutral",
        matugenAccentBalance: "balance accent",
        neutralTint: "colored greys gray saturation color",
        panelBackdrop: "dots dotted grid texture glow plain aurora gradient contours topographic lines wallpaper",
        mediaRecord: "vinyl disc disk turntable now playing cover",
        baseTone: "base black oled amoled gray grey dark",
        matugenDepth: "base black oled amoled gray grey dark",
        barAccentPills: "accent widget icons tint",
        barShadow: "shell shadows drop shadow",
        barShadowStrength: "depth",
        barAutoHide: "autohide hide taskbar panel intellihide dodge",
        hoverLevelBar: "level bars",
        barCompact: "density padding small",
        barAutoCompact: "auto tighten",
        barCenterInGap: "center between widgets align alignment",
        underlineIdleGlow: "ambient glow",
        showWindowTitle: "active window",
        trayHidden: "overflow hidden icons",
        barShowKeyboard: "input source language xkb keymap",
        barShowSystem: "load usage resources",
        wsMinVisible: "workspaces shown persistent workspaces number count",
        compactDate: "style",
        clockShowWeather: "show on bar",
        mediaWidgetHelper: "playback status progress position time",
        mediaPauseOnDisconnect: "earbuds headset",
        mediaRemoteArt: "album artwork privacy"
    })

    // rows that hold no setting, found by their own name and flashed through the searchKey they carry
    readonly property var _pageRows: [
        { sec: "theme", key: "row:look", label: "Current look", words: "save looks preset presets saved previous glass docked sharp" },
        { sec: "widgets", key: "row:clicks", label: "What clicks do", words: "mouse button left right middle double click wheel scroll" },
        { sec: "clock", key: "row:events", label: "Events", words: "calendar khal agenda appointments" },
        { sec: "devices", key: "row:passwords", label: "Password prompts", words: "polkit pkexec authentication agent" },
        { sec: "devices", key: "row:apps", label: "Default apps", words: "applications browser email mail file manager folders open with images video music pdf text archives mime file associations" },
        { sec: "keybinds", key: "row:addkey", label: "Add a Silere shortcut", words: "new key bind" },
        { sec: "updates", key: "row:notes", label: "Release notes", words: "changelog whats new" },
        { sec: "updates", key: "row:recent", label: "Recent changes", words: "commits" },
        { sec: "updates", key: "row:daily", label: "Daily shell update check", words: "automatic" },
        { sec: "updates", key: "row:devices", label: "Device checks", words: "diagnostics health fix problems troubleshoot help" },
        { sec: "updates", key: "row:report", label: "Copy diagnostic report", words: "bug issue logs debug" },
        { sec: "updates", key: "row:optional", label: "Optional features", words: "dependencies missing tools" },
        { sec: "updates", key: "row:changed", label: "Changed settings", words: "modified customized different defaults put back" },
        { sec: "updates", key: "row:reset", label: "Restore default settings", words: "reset factory defaults undo" }
    ]

    // what people look for here that is not a setting: the result says where it is, and goes there
    readonly property var _places: [
        { go: "power", glyph: "󰐥", label: "Sleep, restart and shut down", where: "The power button in the menu",
          words: "sleep suspend hibernate shutdown power button turn off poweroff reboot log out logout sign lock computer pc" },
        { go: "home:volume", glyph: "󰕾", label: "Sound output and app volumes", where: "Home, under Volume",
          words: "audio output input device speakers headphones microphone mixer app volume mute" },
        { go: "home:battery", glyph: "󰁹", label: "Charge limit", where: "Home, under Battery", words: "battery charging" },
        { go: "home:wifi", glyph: "󰖩", label: "Wi-Fi networks", where: "Home, under Wi-Fi", words: "wifi wireless network connect internet password" },
        { go: "home:bt", glyph: "󰂯", label: "Bluetooth devices", where: "Home, under Bluetooth", words: "pair connect headphones headset controller adapter" },
        { go: "home:vpn", glyph: "󰖂", label: "VPN connections", where: "Home, under VPN", words: "wireguard openvpn tunnel" },
        { go: "home", glyph: "󰃟", label: "Screen and keyboard brightness", where: "Home, beside the volume", words: "backlight dim" },
        { go: "history", glyph: "󰋚", label: "Notification history", where: "The menu, under Notifications", words: "notifications recent missed messages" },
        { go: "calendar", glyph: "󰃭", label: "Calendar and weather", where: "The calendar", words: "date month week day events agenda forecast rain temperature" },
        { go: "toggle:dnd", glyph: "󰂛", label: "Do Not Disturb", words: "dnd silence silent mute quiet focus assist mode notifications" },
        { go: "toggle:keepAwake", glyph: "󰅶", label: "Keep Awake", words: "caffeine idle inhibitor inhibit screen timeout" },
        { go: "toggle:nightLight", glyph: "󰖔", label: "Night Light", words: "warm blue light evening shift" },
        { go: "toggle:presentation", glyph: "󰐨", label: "Presentation Mode", words: "slides projector" },
        { go: "toggle:airplane", glyph: "󰀝", label: "Airplane Mode", words: "flight radios wireless" },
        { go: "home:power", glyph: "󰾅", label: "Power Mode", where: "Home, under Power Mode", words: "performance balanced battery saver profile" },
        { go: "capture:screenshot", glyph: "󰹑", label: "Screenshot", where: "A window, a screen or a region", act: "Take",
          does: "takes a screenshot", words: "take screenshots capture snip picture" },
        { go: "capture:toggleRecording", glyph: "󰑊", label: "Screen recording", where: "A window, a screen or a region", act: "Record",
          does: "records the screen", words: "record video screencast capture" },
        { go: "capture:toggleRecordingWithSound", glyph: "󰕧", label: "Screen recording with sound", where: "A window, a screen or a region",
          act: "Record", does: "records the screen and its sound", words: "record video screencast capture audio" },
        { go: "capture:pickColor", glyph: "󰈊", label: "Color picker", where: "Copies the color you click", act: "Pick",
          does: "picks a color", words: "colour eyedropper" },
        { go: "capture:copyText", glyph: "󰗧", label: "Copy text from the screen", where: "Reads the words in a region", act: "Copy",
          does: "copies text from the screen", words: "ocr" },
        { go: "quick", glyph: "󰒓", label: "Quick actions", where: "Also a right-click on the workspaces", words: "quick settings control center centre" }
    ]
    // what not every machine has, asked once the words fit. The VPN tile on Home waits for a saved one
    readonly property var _offers: ({
        "home:battery": () => Battery.available,
        "home:wifi": () => QuickActionsState.wifiControllable,
        "home:bt": () => Bluetooth.available || Bluetooth.serviceOff,
        "home:vpn": () => Network.hasVpn || Vpn.profiles.length > 0,
        "home:power": () => PowerProfiles.available,
        "toggle:nightLight": () => NightLight.toolAvailable,
        "toggle:airplane": () => QuickActionsState.wifiControllable && QuickActionsState.btControllable,
        "capture:screenshot": () => Capture.canScreenshot,
        // either would stop the one that runs
        "capture:toggleRecording": () => Capture.canRecord && !Capture.recording,
        "capture:toggleRecordingWithSound": () => Capture.canRecord && !Capture.recording,
        "capture:pickColor": () => Capture.canPick,
        "capture:copyText": () => Capture.canCopyText
    })
    function _offered(go: string): bool {
        const asks = root._offers[go]
        return !asks || asks()
    }
    // all of it that this machine has, for a search with nothing typed yet: first what is done on the spot
    function offeredPlaces(): var {
        const places = root._places.filter(place => root._offered(place.go))
        const acts = place => /^(toggle|capture):/.test(place.go)
        return places.filter(acts).concat(places.filter(place => !acts(place)))
    }
    // named: the words typed are in what it is called, not only in what it answers to. Meant: or they are its words as
    // they stand, where "time" is only how "timeout" begins
    function searchPlaces(query: string): var {
        const typed = root._searchWords(query.slice(0, 256)).split(" ").filter(term => term.length > 0)
        const found = root._placesFor(typed)
        // "turn off wifi" carries words no place has, as a setting's does. Show and hide stay: they ask for a widget
        const kept = typed.filter(term => !root._fillerWords.includes(term) || term === "show" || term === "hide")
        return found.length > 0 || kept.length === typed.length ? found : root._placesFor(kept)
    }
    function _placesFor(terms): var {
        const within = text => terms.every(term => (" " + root._searchWords(text)).indexOf(" " + term) >= 0)
        return terms.length === 0 ? [] : root._places.filter(place => within(place.label + " " + place.words)
                && root._offered(place.go))
            .map(place => Object.assign({ named: within(place.label), meant: within(place.label) || terms.every(term =>
                (" " + root._searchWords(place.label + " " + place.words) + " ").indexOf(" " + term + " ") >= 0) }, place))
    }
    // "turn on do not disturb" with it on already: Enter must not do the opposite
    function asksFor(query: string): string {
        const said = /^(?:turn|switch) (on|off)\b|^(enable|disable)\b/.exec(root._searchWords(query).trim())
        return !said ? "" : said[1] ?? (said[2] === "enable" ? "on" : "off")
    }
    // whether a result is called what was typed, rather than found by another word for it
    function searchNames(row, query: string): bool {
        const name = " " + root._searchWords(row.keyLabel || row.label)
        // "Screenshots" under the line that lights up for them is not what was asked for
        return !row.place && root._searchWords(query).split(" ").every(term => name.indexOf(" " + term) >= 0)
    }
    // the list of Home's that a result leads to; Home opens it once it shows, if this machine has it now
    property string homeList: ""
    function openPlace(go: string): void {
        const [kind, name] = go.split(":")
        if (kind === "toggle") QuickActionsState.setState(name, QuickActionsState.stateOf(name) === "on" ? "off" : "on")
        else if (kind === "capture") {
            // closed first, or Settings is in the picture
            root.close()
            Capture[name]()
        }
        else if (go === "quick") QuickActionsState.openUnanchored()
        else if (go === "power") root.showPower()
        else if (go === "history") root.showTab(root.recentTab)
        else if (go === "calendar") CalendarState.openUnanchored()
        else {
            root.homeList = name ?? ""
            root.showTab(root.homeTab)
        }
    }

    function _searchWords(text: string): string {
        return text.replace(/([a-z0-9])([A-Z])/g, "$1 $2").replace(/([a-z])([0-9])/g, "$1 $2").toLowerCase()
            .replace(/[^a-z0-9]+/g, " ").trim()
    }

    // build once from section metadata and setting names. Searching never creates section components or starts their hardware/tool probes
    readonly property var _settingsSearchEntries: {
        const keys = Object.create(null)
        const labels = Object.create(null)
        const keyWords = Object.create(null)
        const schema = ShellSettings.schema
        // the bar's widget toggles show the widget's own name
        const widgetLabels = Object.create(null)
        for (const id in ShellSettings.barWidgetMeta) {
            const meta = ShellSettings.barWidgetMeta[id]
            if (meta.setting) widgetLabels[meta.setting] = meta.label
        }
        // a leading space lets a term match only where a word starts: "lock" must not find clock
        const spaced = text => " " + root._searchWords(text)
        for (let i = 0; i < schema.length; i++) {
            const entry = schema[i]
            const label = entry.l || widgetLabels[entry.k] || ""
            const alias = root._settingsKeyAliases[entry.k] || ""
            const words = " " + root._searchWords(entry.k + " " + label + " " + alias) + " "
            const sections = String(entry.sec).split(",")
            for (let j = 0; j < sections.length; j++) {
                const sec = sections[j]
                keys[sec] = (keys[sec] || "") + " " + entry.k + " " + alias
                labels[sec] = (labels[sec] || "") + " " + label
                if (!keyWords[sec]) keyWords[sec] = []
                keyWords[sec].push({ key: entry.k, label: label, place: entry.in || "", words: words, labelWords: spaced(label) })
            }
        }
        for (const row of root._pageRows) {
            labels[row.sec] = (labels[row.sec] || "") + " " + row.label
            keys[row.sec] = (keys[row.sec] || "") + " " + row.words
            if (!keyWords[row.sec]) keyWords[row.sec] = []
            keyWords[row.sec].push({ key: row.key, label: row.label, place: "",
                words: " " + root._searchWords(row.label + " " + row.words) + " ", labelWords: spaced(row.label) })
        }
        const rows = []
        for (let g = 0; g < root.settingsTree.length; g++) {
            const group = root.settingsTree[g]
            const children = group.children || [group]
            for (let i = 0; i < children.length; i++) {
                const child = children[i]
                rows.push({ section: child.section, label: child.label,
                    glyph: child.glyph, description: child.description || "",
                    order: rows.length,
                    keys: keyWords[child.section] || [],
                    labelWords: spaced(child.label),
                    groupWords: spaced(group.label),
                    descriptionWords: spaced(child.description || ""),
                    featureWords: spaced((child.description || "") + " "
                        + (labels[child.section] || "") + " "
                        + (root._settingsSearchAliases[child.section] || "")),
                    words: spaced(group.label + " " + child.label + " "
                        + (child.description || "") + " " + (keys[child.section] || "")
                        + " " + (labels[child.section] || "")
                        + " " + (root._settingsSearchAliases[child.section] || "")) })
            }
        }
        return rows
    }

    function searchSettings(query: string): var {
        const text = query.slice(0, 256)
        const identifier = text.trim().toLowerCase()
        // a pasted setting name identifies a row even when its words match another page
        if (/^[a-z][a-z0-9]*$/.test(identifier)) {
            const exact = []
            for (const row of root._settingsSearchEntries) {
                const match = row.keys.find(entry => entry.key.toLowerCase() === identifier)
                if (match) exact.push(Object.assign({}, row, {
                    key: match.key, keyLabel: match.label || match.key
                }))
            }
            if (exact.length > 0) return exact
        }
        const words = root._searchWords(text)
        if (words.length === 0) return []
        // "turn off notifications", "first day of the week": everyday phrasing carries words no row has
        const kept = words.split(" ").filter(term => !root._fillerWords.includes(term)).join(" ")
        const plain = () => kept.length > 0 && kept !== words ? root._searchTerms(kept) : []
        const found = root._searchTerms(words)
        if (found.length > 0) {
            // "bar on the left" is in the Bar page's words, and without the small ones it names a row
            const row = found[0].key === "" ? plain() : []
            return row.length > 0 && row[0].key !== "" ? row : found
        }
        const fixed = words.split(" ").map(term => root._correctedTerm(term)).join(" ")
        const corrected = fixed === words ? [] : root._searchTerms(fixed)
        return corrected.length > 0 ? corrected : plain()
    }
    readonly property var _fillerWords: ["a", "an", "the", "of", "to", "my", "for", "in", "on", "off", "turn", "enable",
        "disable", "change", "set", "how", "do", "i", "make", "show", "hide"]

    // every word the index knows, for typo correction
    readonly property var _searchVocabulary: {
        const seen = Object.create(null)
        for (const row of root._settingsSearchEntries)
            for (const word of row.words.split(" "))
                if (word.length > 2) seen[word] = true
        return Object.keys(seen)
    }

    // a word nothing starts with becomes the closest start of an indexed word: one slip (a swap counts as one), two from 8 letters
    function _correctedTerm(term: string): string {
        const length = term.length
        if (length < 4 || root._searchVocabulary.some(w => w.startsWith(term))) return term
        const most = length >= 8 ? 2 : 1
        // longer terms can match a prefix at a nearby length, as in "colour" and "color" from "colors"
        const reach = length >= 5 ? most : 0
        let best = term, bestCost = most + 1
        for (const word of root._searchVocabulary) {
            // a slip in the first letter and the second at once is rare, and skipping those keeps a keystroke cheap
            if (word.length < length - most || (word[0] !== term[0] && word[1] !== term[1])) continue
            const first = Math.min(word.length, length - reach)
            const last = word.length <= length + most ? word.length : length + reach
            const hit = root._closestPrefix(term, word, first, last)
            if (hit.cost < bestCost || (hit.cost === bestCost && word[0] === term[0] && best[0] !== term[0])) {
                best = word.slice(0, hit.length)
                bestCost = hit.cost
            }
        }
        return best
    }

    // the last row of optimal string alignment holds the distance to every prefix, including transpositions
    function _closestPrefix(a: string, b: string, first: int, last: int): var {
        let prev2 = [], prev = Array.from({ length: last + 1 }, (_, j) => j)
        for (let i = 1; i <= a.length; i++) {
            const row = [i]
            for (let j = 1; j <= last; j++) {
                row[j] = Math.min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1))
                if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1])
                    row[j] = Math.min(row[j], prev2[j - 2] + 1)
            }
            prev2 = prev
            prev = row
        }
        let length = last
        for (let j = last - 1; j >= first; j--) if (prev[j] < prev[length]) length = j
        return { cost: prev[length], length: length }
    }

    function _searchTerms(words: string): var {
        const terms = words.split(" ").map(term => " " + term)
        const phrase = " " + words
        const within = text => terms.every(term => text.indexOf(term) >= 0)
        // a row folded away behind a switch gives way to one that shows, on its page and between pages: Reactive's
        // "Temperature" came before the CPU's own reading and the heat warning
        const here = row => row.keys.filter(k => !root._keyAbsent(k.key))
        const shown = row => here(row).filter(k => !ShellSettings.keyFolded(row.section, k.key))
        // a page, its group, a row titled exactly this ("App icon" is not "App icons"), the page's own summary, any row title
        const rank = row => within(row.labelWords) ? 0
            : within(row.groupWords) ? 1
            : ShellSettings.keyFolded(row.section, row.key) ? 8
            : shown(row).some(k => k.labelWords === phrase && k.place === "") ? 2
            : within(row.descriptionWords) ? 3
            // "notification position": the page's name and one of its rows'
            : shown(row).some(k => k.place === "" && (within(k.labelWords) || within(row.labelWords + k.labelWords))) ? 4
            // named by the heading it stands under: the line's "Temperature" is no reading
            : shown(row).some(k => within(k.labelWords) || within(row.labelWords + k.labelWords)) ? 4.5
            : row.featureWords.indexOf(phrase) >= 0 ? 5 : within(row.featureWords) ? 6 : 7
        return root._settingsSearchEntries.filter(row => terms.every(term => row.words.indexOf(term) >= 0))
            .map(row => {
                const titled = shown(row).filter(k => k.label.length > 0 && within(k.labelWords))
                // a page asked for by its own name leads as the page, with the settings that share the word after it
                const hit = within(row.labelWords) && !titled.some(k => k.labelWords === phrase) ? null
                    : root._matchedKey(shown(row), phrase, terms, row.labelWords)
                        ?? root._matchedKey(here(row), phrase, terms, row.labelWords)
                return Object.assign({}, row, { key: hit ? hit.key : "", keyLabel: hit ? hit.label : "", place: hit ? hit.place : "",
                    // one row can hold two settings, as Accent does
                    more: titled.filter((k, i) => k.label !== hit?.label && titled.findIndex(o => o.label === k.label) === i)
                        .map(k => ({ key: k.key, keyLabel: k.label, place: k.place })) })
            })
            .sort((a, b) => rank(a) - rank(b) || a.order - b.order)
    }

    // a row this machine does not show, which a result must not lead to: one display has no display to choose
    function _keyAbsent(key: string): bool {
        return key === "overlayMonitor" && Quickshell.screens.length < 2 && ShellSettings.overlayMonitor.length === 0
    }

    function _matchedKey(keys, phrase: string, terms, page: string): var {
        return keys.find(k => k.labelWords === phrase) ?? keys.find(k => terms.every(term => k.labelWords.indexOf(term) >= 0))
            ?? keys.find(k => terms.every(term => k.words.indexOf(term) >= 0))
            ?? keys.find(k => terms.every(term => (page + k.labelWords).indexOf(term) >= 0)) ?? null
    }

    signal settingsSectionRequested()
    // the words typed above the page list, and what that field and the results on the page ask of each other. The words
    // stay while a result is open, so the way back to the others is one click on the field, or Ctrl+F
    property string settingsQuery: ""
    // the results are up, in place of a page
    property bool settingsSearching: false
    // letters typed where no field has the keys, on Home as in Settings: the search finds what they name. They wait here
    // until it is there to take them. The menu stays up and has the keys while Settings is still being built, or what is
    // typed meanwhile would go to the app behind
    property string settingsTyped: ""
    property bool settingsBuilt: false
    // on the screen, its fade out included: a search ends with that, or the page behind it flashes up in the fade
    property bool settingsDrawn: false
    onSettingsDrawnChanged: if (!root.settingsDrawn && !root.settingsActive) root.searchOffers = false
    onSettingsBuiltChanged: root._openSearch()
    function typeToSearch(text: string): void {
        root.settingsTyped += text
        root._openSearch()
    }
    // the search asked for by its button or Ctrl+F, with nothing typed yet: its field is to have the keys
    property bool settingsFieldAsked: false
    // either way Settings has to be built first
    readonly property bool searchWanted: root.settingsTyped.length > 0 || root.settingsFieldAsked
    // so until something is typed, or a page is picked, the results are what the search can do
    property bool searchOffers: false
    function openSearch(): string {
        if (root.settingsActive) {
            root.searchOffers = true
            root.settingsFieldRequested("")
            return "ok"
        }
        root.settingsFieldAsked = true
        if (root.menuOpen) root._openSearch()
        else {
            root.showTabUnanchored(root.settingsTab)
            root.searchOffers = root.settingsActive
        }
        if (!root.open) root.settingsFieldAsked = false
        return root.open ? "ok" : root._refusedText
    }
    function _openSearch(): void {
        if (!root.settingsBuilt || !root.menuOpen || !root.searchWanted) return
        root.searchFromMenu = true
        root.showTab(root.settingsTab)
        root.searchOffers = root.settingsActive
    }
    // begun on Home, a search is after something to do: networks before the bar's network widget. Escape goes back there
    property bool searchFromMenu: false
    onSettingsActiveChanged: if (!root.settingsActive) { root.settingsTyped = ""; root.settingsFieldAsked = false; root.searchFromMenu = false; if (!root.settingsDrawn) root.searchOffers = false }
    signal settingsFieldRequested(string typed)
    signal settingsResultsRequested(bool open)
    signal settingsResultsReturned()
    // a row of the page list is held down, or was let go (an empty name)
    signal settingsPagePressed(string section)
    function setSettingsSection(s: string): void {
        // keep callers of the former diagnostics page on the combined overview
        const requested = s === "maintenance" ? "updates" : s
        const next = root.flatSections.indexOf(requested) >= 0 ? requested : "theme"
        root.searchOffers = false
        root.settingsSectionRequested()
        if (next !== settingsSection) {
            root.closeSettingsSelect()
            settingsSection = next
        }
    }

    signal tabRequested(int index)
    // the window's height hold has to capture the old page before activeTab moves it
    signal tabChanging(int index)

    function _validTab(index: int): int {
        return Math.max(homeTab, Math.min(mediaTab, index))
    }

    // match the rail's visual order rather than the internal numeric ids
    function tabPosition(index: int): int {
        if (index === homeTab) return 0
        if (index === recentTab) return 1
        if (index === mediaTab) return 3
        return 2
    }

    // the next tab in the rail's order, around the ends; Now Playing is only there while a player is open. Settings is
    // not among them: it opens a surface of its own, with no way on from there
    function adjacentTab(index: int, mediaShown: bool, step: int): int {
        const order = mediaShown ? [homeTab, recentTab, mediaTab] : [homeTab, recentTab]
        const at = Math.max(0, order.indexOf(index))
        return order[(at + step + order.length) % order.length]
    }

    function selectTab(index: int): int {
        const tab = root._validTab(index)
        if (tab !== settingsTab) root.closeSettingsSelect()
        if (root._activeTab !== tab) {
            root.tabChanging(tab)
            // the panel and Settings change places: one drops its surface from under the pointer as the other opens
            if (root.open && (tab === settingsTab) !== (root._activeTab === settingsTab)) OverlayCoordinator.handOver()
            // coming from Settings the panel is closed, and opens on its tab rather than switching to it
            if (root._activeTab === settingsTab) root._menuTab = tab
            root._previousTab = root._activeTab
            root._activeTab = tab
            if (tab !== settingsTab) root._menuTab = tab
        }
        return tab
    }

    function toggleAt(x: real, screen, source): void {
        if (open) {
            close()
            return
        }
        selectTab(homeTab)
        openAt(x, screen, source)
    }
    function showTab(index: int): void {
        const tab = selectTab(index)
        // set before opening: the lazy surface can't catch a pre-creation signal
        if (!open) open = true
        tabRequested(tab)
    }
    function showTabUnanchored(index: int): void {
        root._unanchor()
        root.showTab(index)
    }

    function showTabAt(tab: int, source, screen): void {
        const along = Metrics.barAnchorOf(source)
        root.selectTab(tab)
        root.openAt(isFinite(along) ? along : 10, screen, source)
        root.tabRequested(tab)
    }

    function showSettingsAt(section: string, source, screen): void {
        root.setSettingsSection(section)
        root.showTabAt(root.settingsTab, source, screen)
    }

    function toggleTabAt(tab: int, source, screen): void {
        if (root.open && root.activeTab === tab) {
            root.close()
            return
        }
        root.showTabAt(tab, source, screen)
    }

    // a page compiled after its files changed can fail against types compiled at start; only a new engine clears them
    PersistentProperties {
        id: _reloadReturn
        reloadableId: "silereMenuReload"
        property int tab: -1
        property string section: ""
        onReloaded: if (_reloadReturn.tab >= 0) Qt.callLater(root._returnAfterReload)
    }
    property bool reloadPending: false
    function reloadShell(): void {
        if (root.reloadPending) return
        _reloadReturn.tab = root.open ? root.activeTab : -1
        _reloadReturn.section = root.settingsSection
        root.reloadPending = true
        root.close()
        _reloadFallback.restart()
    }
    // an open menu torn down by a reload logs a warning per live binding; the shell calls this once it has unloaded
    function reloadNow(): void {
        if (!root.reloadPending) return
        root.reloadPending = false
        _reloadFallback.stop()
        // Quickshell gives up the running shell once shell.qml's own loader is ready, before the rest has compiled. So the
        // rest is tried first, off the GUI thread and by another spelling of its path: by the usual one the engine
        // answers with the types it already holds
        root._reloadTrial = Qt.createComponent(Qt.resolvedUrl("../shell.qml").toString().replace("file://", "file:///"),
            Component.Asynchronous, root)
        root._reloadTrial.statusChanged.connect(root._reloadTried)
        root._reloadTried()
    }
    property Component _reloadTrial: null
    function _reloadTried(): void {
        const trial = root._reloadTrial
        if (!trial || trial.status === Component.Loading) return
        root._reloadTrial = null
        if (trial.status === Component.Ready) {
            Qt.callLater(() => Quickshell.reload(false))
            return
        }
        console.warn("Failed to reload: " + trial.errorString())
        _reloadReturn.tab = -1
        SystemAlerts.send("Silere could not reload",
            "One of its files has an error, so it keeps running as it was. silere log has the details.", "normal", "dialog-error")
    }
    Timer {
        id: _reloadFallback
        interval: 1500
        onTriggered: root.reloadNow()
    }
    function _returnAfterReload(): void {
        const tab = _reloadReturn.tab
        _reloadReturn.tab = -1
        if (tab < 0) return
        root.setSettingsSection(_reloadReturn.section)
        root._unanchor()
        root.showTab(tab)
    }
    Connections {
        target: Quickshell
        function onReloadFailed() {
            _reloadReturn.tab = -1
            root.reloadPending = false
        }
    }

    readonly property string _refusedText: "error: the menu stays closed while the session is idle or the overview is open"

    // opened from a keybind: the rail's tab takes the focus, so the arrows move at once, as Quick Actions and the tray do
    property bool keyboardEntry: false

    // the IPC call and the Hyprland global shortcut open Home the same way
    function keybindToggle(): string {
        if (root.open) { root.close(); return "ok" }
        root.keyboardEntry = true
        root.selectTab(root.homeTab)
        root.openUnanchored()
        return root.open ? "ok" : root._refusedText
    }

    // the power list on its own key: the menu's window takes the request as it opens, or from the signal if it is up
    property bool _powerWanted: false
    property bool powerShown: false
    signal powerRequested()
    function takePowerRequest(): bool {
        const wanted = root._powerWanted
        root._powerWanted = false
        return wanted
    }
    function togglePower(): string {
        if (root.open && root.powerShown) { root.close(); return "ok" }
        root.keyboardEntry = true
        return root.showPower()
    }
    function showPower(): string {
        root._powerWanted = true
        if (root.menuOpen) root.powerRequested()
        // Settings is up: the panel takes its place, with the list open
        else if (root.open) root.selectTab(root.homeTab)
        else {
            root.selectTab(root.homeTab)
            root.openUnanchored()
            if (!root.open) root._powerWanted = false
        }
        return root.open ? "ok" : root._refusedText
    }

    IpcHandler {
        target: "menu"

        function toggle(): string { return root.keybindToggle() }
        function power(): string { return root.togglePower() }
        function search(): string { return root.openSearch() }
        function close(): void { root.close() }
        function tab(index: int): string {
            if (index < root.homeTab || index > root.mediaTab)
                return "error: unknown menu tab " + index + "; valid: 0 (home), 1 (settings), 2 (notifications), 3 (now playing)"
            if (index === root.mediaTab && !Media.available)
                return "error: nothing is playing"
            // a keybind or script, as toggle: keys start on the rail
            root.keyboardEntry = true
            root.showTabUnanchored(index)
            return root.open ? "ok" : root._refusedText
        }
        function settings(name: string): string {
            const resolved = SettingsTree.ipcSection(name)
            const known = root.flatSections.indexOf(resolved) >= 0
            root._unanchor()
            root.keyboardEntry = true
            root.setSettingsSection(resolved)
            root.showTab(root.settingsTab)
            if (!root.open) return root._refusedText
            if (known) return "ok"
            // pages get renamed; a keybind carrying an old name still opens Settings rather than doing nothing, and says why it landed somewhere else
            return "unknown settings page '" + name + "'; opened theme instead. valid: "
                + root.flatSections.join(", ")
        }
    }
}
