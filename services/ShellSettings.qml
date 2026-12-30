pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"
import "SettingsMigrations.js" as SettingsMigrations
import "SettingsTree.js" as SettingsTree
import "TimeZonePlace.js" as TimeZonePlace

Singleton {
    id: root

    property bool   mediaProgress:       false
    property bool   mediaRemoteArt:      false
    property bool   mediaWidgetHelper:   false
    property bool   mediaWidgetCover:    true
    property bool   mediaPauseOnDisconnect: true
    property string mediaVisualizerPreset: "balanced"
    property string mediaVisualizerStyle:  "wave"
    property string mediaVisualizerPosition: "media"
    property bool   workspaceShift:      true
    property bool   neutralTheme:        true
    property bool   neutralAccentAuto:   false
    property string neutralAccent:       "#9babe9"
    property string matugenAccentRole:   "primary"
    property bool   matugenAccentBalance: false
    property string matugenDepth:        "deeper"
    property string baseTone:            "black"
    property bool   networkTrafficStats: false
    property bool   networkSpeedInline:  false
    property bool   netVpnShowLink:      false
    property string brightnessDevice:    ""
    property bool ddcBrightnessEnabled:   false
    property string ddcDisabledDisplays:  ""
    property string lockProvider:        "auto"
    property string lockCommandCustom:   ""
    property string nightLightProvider:  "auto"
    property bool   showSeconds:         false
    property bool   compactDate:         false
    property bool   clock12h:            false
    property string calendarWeekStart:   "monday"
    property bool   calendarWeekNumbers: true
    property bool   weatherEnabled:      false
    property bool   clockShowWeather:    false
    property string weatherUnit:         "auto"
    // a city picked in place of the time zone's own; it says where this computer is, so an export leaves it out
    property string weatherPlace:        ""
    property bool   showWindowTitle:     false
    property bool   showWindowTitleApp:  false
    property bool   showWindowTitleIcon: false
    property bool   updatesWidget:       false
    property bool   updatesIncludeAur:   false
    property bool   trayWidget:          true
    // the tray draws each app with the icon its windows have on the workspaces, not the one the app sends
    // uri-encoded ids, so a comma inside an id cannot split it
    property string trayHidden:          ""
    property bool   trayCollapsed:       false
    // apps kept on the bar beside a collapsed tray's arrow, keyed as trayHidden
    property string trayPinned:          ""
    property bool   valuesOnHover:       true
    property bool   hoverLevelBar:       false
    property bool   levelRings:          false
    property bool   batteryAutoHide:     true
    property bool   barShowBattery:      true
    property bool   barShowMic:          true
    property bool   notifCriticalBypass: true
    property bool   barShowNetwork:      true
    property bool   barShowBluetooth:   false
    property bool   barShowClock:        true
    property bool   barShowKeyboard:     false
    property bool   barShowSystem:       true
    property bool   systemShowCpu:       true
    property bool   systemShowMemory:    true
    property bool   systemShowTemp:      true
    property bool   systemRings:         true
    property bool   barShowShellUpdate:  true
    property bool   barShowVolume:       true
    property bool   barShowBrightness:   true
    property bool   barShowMedia:        true

    property bool   osdEnabled:     true
    property int    osdTimeout:     2000
    property bool   osdBatteryWarn: true
    property bool   osdTempWarn:    false
    property bool   osdChargedNotify: false
    property bool   osdBarIntegrated: false
    property bool   osdMatchBar:      true
    property bool   reduceMotion:        false
    property bool   highContrast:        false
    property real   outlineStrength:     1.0
    property real   uiScale:             1.0
    property string fontFamily:          ""

    property bool   notifPopupEnabled:   true
    property bool   notifFullscreenSilence: true
    property bool   notifScreenShareSilence: true
    property bool   notifGroupThreads:   true
    property string notifMutedApps:      ""
    property string notifPriorityApps:   ""
    property string notifPosition:       "top-right"
    property int    notifMaxVisible:     3
    property bool   notifHistoryPersistent: true
    property int    notifHistoryLimit:   20
    property int    notifHistoryDays:    0
    property bool   dndSchedule:         false
    property int    dndFrom:             22
    property int    dndTo:               8
    property string mediaWidgetFormat:   "title"
    property int    tempHotThreshold:    90
    property int    batteryLowThreshold: 20
    property int    notifDefaultTimeout: 5000
    property int    sysAlertTimeout:     10000
    property bool   clockShowDate:       false
    property bool   barBorderVisible:    true
    property real   barLineStrength:     3.0

    property bool   underlineGlow:       false
    property string underlineLastStyle:  "static"
    property bool   underlineIdleGlow:   false
    property bool   underlineFullWidth:  false
    property bool   underlineNotifGlow:  false
    property bool   underlineBattGlow:   false
    property bool   underlineNetGlow:        false
    property bool   underlineTempGlow:       false
    property bool   underlineScreenshotGlow: false
    property real   glowStrength:            1.0

    property string dotStyle:            "line"
    readonly property string dotTextGlyph: dotStyle === "|" || dotStyle === "line" ? "│"
                                         : dotStyle === "slash" ? "/"
                                         : dotStyle === "none"  ? "·"
                                         : dotStyle
    property string barSeparatorMode:   "groups"
    property int    barSpacing:          8
    property bool   barAutoCompact:      true
    property bool   barCompact:          false
    property bool   barCenterInGap:      false
    property bool   barHoverHighlight:   false
    property int    barHeight:           28
    property int    barIconSize:         12
    property bool   barFloating:         true
    property bool   barAutoHide:         false
    property int    barGap:              0
    property real   barWidth:            0.66
    property int    barRadius:           10
    property bool   barShadow:           false
    property real   barShadowStrength:   1.0
    property bool   barAccentPills:      false
    property string barPosition:         "top"
    property real   barOpacity:          0.88
    property bool   surfaceBlur:         true
    property bool   popupMatchBarOpacity: false
    property string barDisabledMonitors: ""
    property string overlayMonitor:      ""
    property string overlayMonitorIdentity: ""
    property string barMonitorIdentities: ""

    // network, sound, brightness and battery read as one status cluster, as on every desktop bar;
    // split into groups, a lone Wi-Fi glyph sat between two dividers
    readonly property var barWidgetMeta: ({
        // no setting: the diamond is the only way into the menu, so this one cannot be hidden
        workspaces:  { glyph: "󰕰", label: "Workspaces",      group: "workspaces",  zone: "left",   setting: "" },
        windowTitle: { glyph: "󰖯", label: "Window title",    group: "windowTitle", zone: "center", setting: "showWindowTitle" },
        // no setting either: it is empty until a script sets an indicator. First in a zone that hangs from the right, so
        // a mark that comes or goes moves nothing
        indicators:  { glyph: "󰈽", label: "Script indicators", group: "indicators", zone: "right", setting: "" },
        shellUpdate: { glyph: "󰑐", label: "Shell update",    group: "updates",     zone: "right",  setting: "barShowShellUpdate" },
        tray:        { glyph: "󰇘", label: "System tray",     group: "tray",        zone: "right",  setting: "trayWidget" },
        updates:     { glyph: "󰚰", label: "Package updates", group: "updates",     zone: "right",  setting: "updatesWidget" },
        system:      { glyph: "󰍛", label: "System monitor",  group: "system",      zone: "right",  setting: "barShowSystem" },
        network:     { glyph: "󰛳", label: "Network",         group: "status",      zone: "right",  setting: "barShowNetwork" },
        bluetooth:   { glyph: "󰂯", label: "Bluetooth",       group: "status",      zone: "right",  setting: "barShowBluetooth" },
        keyboard:    { glyph: "󰌌", label: "Keyboard layout", group: "status",      zone: "right",  setting: "barShowKeyboard" },
        volume:      { glyph: "󰕾", label: "Volume",          group: "status",      zone: "right",  setting: "barShowVolume" },
        microphone:  { glyph: "󰍬", label: "Microphone",      group: "status",      zone: "right",  setting: "barShowMic" },
        brightness:  { glyph: "󰃟", label: "Brightness",      group: "status",      zone: "right",  setting: "barShowBrightness" },
        battery:     { glyph: "󰂄", label: "Battery",         group: "status",      zone: "right",  setting: "barShowBattery" },
        media:       { glyph: "󰝚", label: "Media",           group: "media",       zone: "left",   setting: "barShowMedia" },
        clock:       { glyph: "󰅐", label: "Clock",           group: "clock",       zone: "right",  setting: "barShowClock" }
    })

    // catalog order is the default order within each zone
    readonly property var barWidgetKeys: Object.keys(root.barWidgetMeta)

    function _defaultZoneOrder(zone: string): string {
        return root.barWidgetKeys.filter(k => root.barWidgetMeta[k].zone === zone).join(",")
    }

    property string barWidgetOrderLeft:   root._defaultZoneOrder("left")
    property string barWidgetOrderCenter: root._defaultZoneOrder("center")
    property string barWidgetOrderRight:  root._defaultZoneOrder("right")

    function _widgetKeyList(value): var {
        const raw = Array.isArray(value) ? value : String(value || "").split(",")
        return raw.map(function(key) { return String(key).trim() })
            .filter(function(key) { return key.length > 0 })
    }

    function _normaliseBarWidgetLayout(leftValue, centerValue, rightValue): var {
        const all = root.barWidgetKeys
        const valid = {}
        for (let i = 0; i < all.length; i++) valid[all[i]] = true
        const seen = {}
        const left = [], center = [], right = []
        const zones = [left, center, right]
        const values = [leftValue, centerValue, rightValue]
        for (let zone = 0; zone < zones.length; zone++) {
            const keys = root._widgetKeyList(values[zone])
            for (let i = 0; i < keys.length; i++) {
                const key = keys[i]
                if (seen[key] || valid[key] !== true) continue
                seen[key] = true
                zones[zone].push(key)
            }
        }
        const names = ["left", "center", "right"]
        for (let i = 0; i < all.length; i++) {
            const k = all[i]
            if (seen[k]) continue
            const home = names.indexOf(root.barWidgetMeta[k].zone)
            const zone = zones[home < 0 ? 2 : home]
            // a widget an update adds goes before its catalog successor: appended, it landed past a saved layout's clock
            const next = all.slice(i + 1).find(n => zone.indexOf(n) >= 0)
            zone.splice(next === undefined ? zone.length : zone.indexOf(next), 0, k)
        }
        const loc = {}
        for (let zone = 0; zone < zones.length; zone++)
            for (let i = 0; i < zones[zone].length; i++)
                loc[zones[zone][i]] = { zone: names[zone], index: i }
        return { left: left, center: center, right: right, loc: loc }
    }
    readonly property var _zoneKeys: root._normaliseBarWidgetLayout(
        root.barWidgetOrderLeft, root.barWidgetOrderCenter, root.barWidgetOrderRight)
    readonly property var barWidgetOrderLeftKeys:  root._zoneKeys.left
    readonly property var barWidgetOrderCenterKeys: root._zoneKeys.center
    readonly property var barWidgetOrderRightKeys: root._zoneKeys.right
    readonly property var _missingBarWidgetLocation: ({ zone: "", index: -1 })
    readonly property var _barWidgetLocations: root._zoneKeys.loc

    function barWidgetLocate(key: string): var {
        return root._barWidgetLocations[key] || root._missingBarWidgetLocation
    }

    function setBarWidgetLayout(leftKeys, centerKeys, rightKeys): void {
        const layout = root._normaliseBarWidgetLayout(leftKeys, centerKeys, rightKeys)
        const left = layout.left.join(",")
        const center = layout.center.join(",")
        const right = layout.right.join(",")
        if (root.barWidgetOrderLeft !== left) root.barWidgetOrderLeft = left
        if (root.barWidgetOrderCenter !== center) root.barWidgetOrderCenter = center
        if (root.barWidgetOrderRight !== right) root.barWidgetOrderRight = right
    }

    function resetBarWidgets(): void {
        root.batch(() => {
            root.setBarWidgetLayout(_defaults.barWidgetOrderLeft,
                _defaults.barWidgetOrderCenter,
                _defaults.barWidgetOrderRight)
            for (const key in root.barWidgetMeta) {
                const setting = root.barWidgetMeta[key].setting
                if (setting.length > 0) root[setting] = _defaults[setting]
            }
            root.trayHidden = _defaults.trayHidden
        })
    }

    function _barWidgetsModified(): bool {
        if (!root.ready) return false
        const current = root._normaliseBarWidgetLayout(
            root.barWidgetOrderLeft, root.barWidgetOrderCenter,
            root.barWidgetOrderRight)
        const defaults = root._normaliseBarWidgetLayout(
            root._defaults.barWidgetOrderLeft, root._defaults.barWidgetOrderCenter,
            root._defaults.barWidgetOrderRight)
        if (current.left.join(",") !== defaults.left.join(",")
                || current.center.join(",") !== defaults.center.join(",")
                || current.right.join(",") !== defaults.right.join(",")) return true
        for (const key in root.barWidgetMeta) {
            const setting = root.barWidgetMeta[key].setting
            if (setting.length > 0
                    && !root._sameValue(root[setting], root._defaults[setting])) return true
        }
        return root.trayHidden !== root._defaults.trayHidden
    }
    readonly property bool barWidgetsModified: root._barWidgetsModified()

    function _encodedNames(value: string): var {
        return value.split(",").filter(s => s.length > 0).map(s => {
            try { return decodeURIComponent(s) } catch (e) { return s }
        })
    }
    readonly property var trayHiddenIds: root._encodedNames(root.trayHidden)
    readonly property var trayPinnedIds: root._encodedNames(root.trayPinned)
    function trayItemPinned(id: string): bool { return id.length > 0 && root.trayPinnedIds.indexOf(id) >= 0 }
    function setTrayItemPinned(id: string, pinned: bool): void {
        if (id.length === 0 || root.trayItemPinned(id) === pinned) return
        root.trayPinned = root.trayPinnedIds.filter(k => k !== id).concat(pinned ? [id] : [])
            .map(k => encodeURIComponent(k)).join(",")
    }

    // Chromium and Electron number tray items per process, so every such app's first icon is chrome_status_icon_1, and
    // hiding Discord hid Slack too; their tooltip names the app. Any other id is its own key, as stored before
    function trayKey(item): string {
        const id = String(item?.id ?? "")
        if (!/^chrome_status_icon_[0-9]+$/.test(id)) return id
        const name = root.trayAppName(String(item.tooltipTitle || item.title || ""))
        return name.length > 0 ? id + "|" + name : id
    }
    // the app's name out of a tooltip some apps keep rewriting: Element's reads "[3] Element | Room", and a key that
    // followed it brought a hidden icon back with every message
    function trayAppName(tip: string): string {
        return SafeText.singleLineText(tip, 64).replace(/^\s*[[(]\d+[\])]\s*/, "")
            .split(/\s+[|\u2013\u2014-]\s+/)[0].replace(/\s*[[(]\d+[\])]\s*$/, "").trim()
    }
    // what a key reads as for an app that is not running
    function trayKeyLabel(key: string): string {
        const bar = key.indexOf("|")
        return bar > 0 && /^chrome_status_icon_[0-9]+$/.test(key.slice(0, bar)) ? key.slice(bar + 1) : key
    }

    // a bare Chromium id is how 1.9 stored a hidden Electron icon: it still hides every app behind that id, as it did
    function trayItemHidden(id: string): bool {
        if (root.trayHiddenIds.indexOf(id) >= 0) return true
        const bar = id.indexOf("|")
        return bar > 0 && root.trayHiddenIds.indexOf(id.slice(0, bar)) >= 0
    }

    function setTrayItemHidden(id: string, hidden: bool): void {
        if (id.length === 0 || root.trayItemHidden(id) === hidden) return
        // showing one app ends a bare key that hid it; the others behind it show too, and hide one at a time from then
        const bare = id.indexOf("|") > 0 ? id.slice(0, id.indexOf("|")) : ""
        const ids = root.trayHiddenIds.filter(k => k !== id && (hidden || k !== bare))
        if (hidden) ids.push(id)
        root.trayHidden = ids.map(k => encodeURIComponent(k)).join(",")
    }

    // app names as notifications report them; a muted app still reaches history
    readonly property var notifMutedAppNames: root._encodedNames(root.notifMutedApps)
    // apps whose popups come through Do Not Disturb, quiet hours, fullscreen and calls
    readonly property var notifPriorityAppNames: root._encodedNames(root.notifPriorityApps)

    // one rule an app: "muted", "always", or "" for the settings everything else follows
    function notifAppRule(name: string): string {
        if (name.length === 0) return ""
        return root.notifMutedAppNames.indexOf(name) >= 0 ? "muted"
            : root.notifPriorityAppNames.indexOf(name) >= 0 ? "always" : ""
    }
    function setNotifAppRule(name: string, rule: string): void {
        if (name.length === 0 || root.notifAppRule(name) === rule) return
        const without = names => names.filter(k => k !== name)
        const muted = without(root.notifMutedAppNames), always = without(root.notifPriorityAppNames)
        if (rule === "muted") muted.push(name)
        else if (rule === "always") always.push(name)
        root.batch(() => {
            root.notifMutedApps = muted.map(k => encodeURIComponent(k)).join(",")
            root.notifPriorityApps = always.map(k => encodeURIComponent(k)).join(",")
        })
    }

    function barWidgetConfiguredVisible(key: string): bool {
        const meta = root.barWidgetMeta[key]
        if (!meta) return false
        return meta.setting.length === 0 || root[meta.setting] !== false
    }

    function barWidgetSupportsOrientation(key: string, vertical: bool): bool {
        const meta = root.barWidgetMeta[key]
        return !!meta && (!vertical || !meta.horizontalOnly)
    }

    function setBarWidgetConfiguredVisible(key: string, visible: bool): void {
        const meta = root.barWidgetMeta[key]
        if (!meta || meta.setting.length === 0) return
        root[meta.setting] = visible
    }

    property int    nightLightTemp:      3500
    property bool   nightLightAuto:     false
    property bool   powerProfileRemember: true
    property string powerProfileAc:      ""
    property string powerProfileBattery: ""
    // runtime toggles kept across a restart; no page shows them
    property bool   nightLightOn:       false
    property bool   dnd:                false
    property real   dndUntil:           0

    property int    wsMinVisible:        5
    property bool   wsShowNumbers:       false
    property bool   wsScrollSwitch:      false
    property bool   wsShowAppIcons:      false
    property bool   wsPreview:           true
    property bool   wsNotifPulse:        true
    property bool   wsUrgentPulse:       true
    property string wsActiveMarker:      "dot"

    property bool _loaded: false
    property string _readError: ""
    readonly property string readError: _readError
    property string _writeError: ""
    property string _appliedText: ""
    readonly property bool ready: _loaded
    property bool _firstRun: false
    // no settings file on the first read: this profile has never run Silere
    readonly property bool firstRun: _firstRun
    readonly property string settingsError: ConfigStore.error.length > 0
        ? ConfigStore.error : _writeError.length > 0 ? _writeError : _readError
    readonly property int _settingsVersion: 10
    property var _defaults: ({})
    property real _loadedVersion: _settingsVersion
    property var _futureSettings: ({})
    property var _futureTouched: ({})

    // drives load/save/change-tracking. t: bool|int|real|enum|re — int/real use min/max, enum vals, re a pattern.
    // scope: "state" is what the shell remembers rather than a choice (Do Not Disturb, the last profile on AC), "machine"
    // names this computer's displays and devices; neither travels in an export. No scope is a preference
    readonly property var schema: [
        { k: "mediaProgress",       t: "bool", sec: "media", l: "Audio visualizer" },
        { k: "mediaWidgetHelper",   t: "bool", sec: "media", l: "Playback status" },
        { k: "mediaWidgetCover",    t: "bool", sec: "media", l: "Cover on the bar" },
        { k: "mediaRemoteArt",      t: "bool", sec: "media", l: "Cover art from the web" },
        { k: "mediaPauseOnDisconnect", t: "bool", sec: "media", l: "Pause when headphones disconnect" },
        { k: "mediaVisualizerPreset", t: "enum", vals: ["eco", "balanced", "smooth"], sec: "media", l: "Preset" },
        { k: "mediaVisualizerStyle",  t: "enum", vals: ["wave", "bars", "pulse"], sec: "media", l: "Shape" },
        { k: "mediaVisualizerPosition", t: "enum", vals: ["media", "center", "underline"], sec: "media", l: "Position" },
        { k: "workspaceShift",      t: "bool", sec: "workspaces", l: "Switch animation" },
        { k: "neutralTheme",        t: "bool", sec: "theme", l: "Color source" },
        { k: "neutralAccentAuto",   t: "bool", sec: "theme", l: "Accent" },
        { k: "neutralAccent",       t: "re",   re: /^#[0-9a-fA-F]{6}$/, sec: "theme" },
        { k: "matugenAccentRole",   t: "enum", vals: ["primary", "secondary", "tertiary"], sec: "theme", l: "Accent from wallpaper" },
        { k: "matugenAccentBalance", t: "bool", sec: "theme", l: "Adjust accent brightness" },
        { k: "matugenDepth",        t: "enum", vals: ["none", "deep", "deeper"], sec: "theme", l: "Background" },
        { k: "baseTone",            t: "enum", vals: ["black", "charcoal", "graphite"], sec: "theme", l: "Background" },
        { k: "networkTrafficStats", t: "bool", sec: "widgets", l: "Network speed" },
        { k: "networkSpeedInline",  t: "bool", sec: "widgets", l: "Always show speed" },
        { k: "netVpnShowLink",      t: "bool", sec: "widgets", l: "Connection beside VPN" },
        { k: "brightnessDevice",    t: "re",   re: /^[A-Za-z0-9_.:+@-]*$/, sec: "devices", l: "Brightness display", scope: "machine" },
        { k: "ddcBrightnessEnabled", t: "bool", sec: "devices", l: "External brightness" },
        { k: "ddcDisabledDisplays", t: "re", re: /^([A-Za-z0-9:-]+(,[A-Za-z0-9:-]+)*)?$/, sec: "devices", scope: "machine" },
        { k: "lockProvider",        t: "enum", vals: ["auto", "hyprlock", "swaylock", "gtklock", "loginctl", "custom"], sec: "devices", l: "Screen lock" },
        { k: "lockCommandCustom",   t: "re",   re: /^[^\u0000-\u001F\u007F]{0,256}$/, sec: "devices", scope: "machine" },
        { k: "nightLightProvider",  t: "enum", vals: ["auto", "hyprsunset", "wlsunset"], sec: "devices", l: "Night Light" },
        { k: "showSeconds",         t: "bool", sec: "clock", l: "Seconds" },
        { k: "compactDate",         t: "bool", sec: "clock", l: "Style" },
        { k: "clock12h",            t: "bool", sec: "clock", l: "Format" },
        { k: "calendarWeekStart",   t: "enum", vals: ["monday", "sunday", "locale"], sec: "clock", l: "Week starts" },
        { k: "calendarWeekNumbers", t: "bool", sec: "clock", l: "Week numbers" },
        { k: "weatherEnabled",      t: "bool", sec: "clock", l: "Weather" },
        { k: "clockShowWeather",    t: "bool", sec: "clock", l: "Show on bar" },
        { k: "weatherPlace",        t: "re",   re: TimeZonePlace.chosenPattern, sec: "clock", l: "Place", scope: "machine" },
        { k: "weatherUnit",         t: "enum", vals: ["auto", "c", "f"], sec: "clock", l: "Units" },
        { k: "showWindowTitle",     t: "bool", sec: "widgets", l: "Window title" },
        { k: "showWindowTitleApp",  t: "bool", sec: "widgets", l: "App name" },
        { k: "showWindowTitleIcon", t: "bool", sec: "widgets", l: "App icon" },
        { k: "updatesWidget",       t: "bool", sec: "widgets,updates", l: "Track package updates" },
        { k: "updatesIncludeAur",   t: "bool", sec: "updates", l: "Include AUR packages" },
        { k: "trayWidget",          t: "bool", sec: "widgets" },
        { k: "trayHidden",          t: "re",   re: /^[A-Za-z0-9%._~!*'()-]*(,[A-Za-z0-9%._~!*'()-]+)*$/, sec: "widgets" },
        { k: "trayCollapsed",       t: "bool", sec: "widgets", l: "Collapse tray" },
        { k: "trayPinned",          t: "re",   re: /^[A-Za-z0-9%._~!*'()-]*(,[A-Za-z0-9%._~!*'()-]+)*$/, sec: "widgets" },
        { k: "valuesOnHover",       t: "bool", sec: "surface", l: "Show values only on hover" },
        { k: "hoverLevelBar",       t: "bool", sec: "surface", l: "Level lines" },
        { k: "levelRings",          t: "bool", sec: "surface", l: "Level rings" },
        { k: "batteryAutoHide",     t: "bool", sec: "widgets", l: "Hide while plugged in" },
        { k: "barShowBattery",      t: "bool", sec: "widgets" },
        { k: "barShowNetwork",      t: "bool", sec: "widgets" },
        { k: "barShowBluetooth",    t: "bool", sec: "widgets" },
        { k: "barShowClock",        t: "bool", sec: "widgets" },
        { k: "barShowKeyboard",     t: "bool", sec: "widgets" },
        { k: "barShowSystem",       t: "bool", sec: "widgets", l: "System monitor" },
        { k: "systemShowCpu",       t: "bool", sec: "widgets", l: "CPU usage" },
        { k: "systemShowMemory",    t: "bool", sec: "widgets", l: "Memory in use" },
        { k: "systemShowTemp",      t: "bool", sec: "widgets", l: "CPU temperature" },
        { k: "systemRings",         t: "bool", sec: "widgets", l: "Monitor style" },
        { k: "barShowShellUpdate",  t: "bool", sec: "widgets" },
        { k: "barShowVolume",       t: "bool", sec: "widgets" },
        { k: "barShowMic",          t: "bool", sec: "widgets" },
        { k: "barShowBrightness",   t: "bool", sec: "widgets" },
        { k: "barShowMedia",        t: "bool", sec: "widgets" },
        { k: "osdEnabled",          t: "bool", sec: "warnings", l: "On-screen display" },
        { k: "osdTimeout",          t: "int",  min: 500,  max: 10000, sec: "warnings", l: "Dismiss after" },
        { k: "osdBatteryWarn",      t: "bool", sec: "warnings", l: "Low battery warning" },
        { k: "osdTempWarn",         t: "bool", sec: "warnings", l: "High temperature warning" },
        { k: "osdChargedNotify",    t: "bool", sec: "warnings", l: "Fully charged alert" },
        { k: "osdBarIntegrated",    t: "bool", sec: "warnings", l: "Show in bar" },
        { k: "osdMatchBar",         t: "bool", sec: "warnings", l: "Match bar shape" },
        { k: "reduceMotion",        t: "bool", sec: "interface", l: "Reduce motion" },
        { k: "highContrast",        t: "bool", sec: "interface", l: "High contrast" },
        { k: "outlineStrength",     t: "real", min: 0.5, max: 2.4, sec: "theme", l: "Outline strength" },
        { k: "uiScale",             t: "real", min: 0.8, max: 1.5, sec: "interface", l: "UI scale" },
        { k: "fontFamily",          t: "re",   re: /^[^\u0000-\u001F\u007F]{0,128}$/, sec: "interface", l: "Font" },
        { k: "notifPopupEnabled",   t: "bool", sec: "popups", l: "Popup notifications" },
        { k: "notifFullscreenSilence", t: "bool", sec: "popups", l: "Hide in fullscreen and calls" },
        { k: "notifScreenShareSilence", t: "bool", sec: "popups", l: "Hide while sharing screen" },
        { k: "notifGroupThreads",   t: "bool", sec: "popups", l: "Group conversations" },
        { k: "notifMutedApps",      t: "re",   re: /^[A-Za-z0-9%._~!*'()-]*(,[A-Za-z0-9%._~!*'()-]+)*$/, sec: "popups", l: "Muted apps" },
        { k: "notifPriorityApps",   t: "re",   re: /^[A-Za-z0-9%._~!*'()-]*(,[A-Za-z0-9%._~!*'()-]+)*$/, sec: "popups", l: "Apps always shown" },
        { k: "notifPosition",       t: "enum", vals: ["top-right", "top-left", "top-center"], sec: "popups", l: "Position" },
        { k: "notifMaxVisible",     t: "int",  min: 0, max: 20, sec: "popups", l: "Max shown" },
        { k: "notifHistoryPersistent", t: "bool", sec: "popups", l: "Keep after restart" },
        { k: "notifHistoryLimit",   t: "int",  min: 5, max: 100, sec: "popups", l: "History limit" },
        { k: "notifHistoryDays",    t: "int",  min: 0, max: 365, sec: "popups", l: "Keep history for" },
        { k: "notifCriticalBypass", t: "bool", sec: "popups", l: "Let critical through" },
        { k: "dndSchedule",         t: "bool", sec: "popups", l: "Scheduled Do Not Disturb" },
        { k: "dndFrom",             t: "int",  min: 0, max: 23, sec: "popups", l: "From" },
        { k: "dndTo",               t: "int",  min: 0, max: 23, sec: "popups", l: "To" },
        { k: "mediaWidgetFormat",   t: "enum", vals: ["title", "artist-title"], sec: "media", l: "Artist" },
        { k: "tempHotThreshold",    t: "int",  min: 50,   max: 105, sec: "warnings", l: "Hot above" },
        { k: "batteryLowThreshold", t: "int",  min: 5,    max: 50, sec: "warnings", l: "Low below" },
        { k: "notifDefaultTimeout", t: "int",  min: 1000, max: 30000, sec: "popups", l: "Dismiss after" },
        { k: "sysAlertTimeout",     t: "int",  min: 0,    max: 30000, sec: "warnings", l: "Dismiss alerts after" },
        { k: "clockShowDate",       t: "bool", sec: "clock", l: "Date" },
        { k: "barBorderVisible",    t: "bool", sec: "surface", l: "Bar line" },
        { k: "barLineStrength",     t: "real", min: 0.5, max: 3.0, sec: "surface" },
        { k: "underlineGlow",       t: "bool", sec: "surface", l: "Line style" },
        { k: "underlineLastStyle",  t: "enum", vals: ["static", "glow"], sec: "-", scope: "state" },
        { k: "underlineIdleGlow",   t: "bool", sec: "surface", l: "Always glow a little" },
        { k: "underlineFullWidth",  t: "bool", sec: "surface", l: "Light the whole line" },
        { k: "underlineNotifGlow",  t: "bool", sec: "surface", l: "Notifications" },
        { k: "underlineBattGlow",   t: "bool", sec: "surface,warnings", l: "Battery low" },
        { k: "underlineNetGlow",    t: "bool", sec: "surface", l: "Network disconnect" },
        { k: "underlineTempGlow",   t: "bool", sec: "surface,warnings", l: "Temperature" },
        { k: "underlineScreenshotGlow", t: "bool", sec: "surface", l: "Screenshots" },
        { k: "glowStrength",        t: "real", min: 0.5, max: 1.75, sec: "surface" },
        { k: "dotStyle",            t: "enum", vals: ["·", "•", "◦", "|", "slash", "line", "none"], sec: "surface", l: "Dividers" },
        { k: "barSeparatorMode",    t: "enum", vals: ["groups", "widgets"], sec: "surface", l: "Dividers between" },
        { k: "barSpacing",          t: "int",  min: 4, max: 12, step: 4, sec: "surface", l: "Widget gap" },
        { k: "barCompact",          t: "bool", sec: "surface", l: "Compact widgets" },
        { k: "barAutoCompact",      t: "bool", sec: "surface", l: "Compact when full" },
        { k: "barCenterInGap",      t: "bool", sec: "surface", l: "Center in the free space" },
        { k: "barHoverHighlight",   t: "bool", sec: "surface", l: "Hover highlight" },
        // stepped like their controls: the bar edge has to stay on the 4px grid for hairlines to land on whole pixels
        { k: "barHeight",           t: "int",  min: 24,   max: 60, step: 4, sec: "surface", l: "Thickness" },
        { k: "barIconSize",        t: "int",  min: 10,   max: 20, sec: "interface", l: "Icon size" },
        { k: "barFloating",         t: "bool", sec: "surface", l: "Floating bar" },
        { k: "barAutoHide",         t: "bool", sec: "surface", l: "Auto-hide" },
        { k: "barGap",              t: "int",  min: 0,    max: 24, step: 4, sec: "surface", l: "Edge gap" },
        { k: "barWidth",            t: "real", min: 0.5,  max: 1.0, sec: "surface", l: "Length" },
        { k: "barRadius",           t: "int",  min: 0,    max: 22, sec: "surface", l: "Roundness" },
        { k: "barShadow",           t: "bool", sec: "theme", l: "Shadows" },
        { k: "barShadowStrength",   t: "real", min: 0.3,  max: 1.6, sec: "theme", l: "Shadow strength" },
        { k: "barAccentPills",      t: "bool", sec: "theme", l: "Colored bar icons" },
        { k: "barPosition",         t: "enum", vals: ["top", "bottom", "left", "right"], sec: "surface", l: "Position" },
        { k: "barOpacity",          t: "real", min: 0.4,  max: 1.0, sec: "theme", l: "Bar opacity" },
        { k: "surfaceBlur",         t: "bool", sec: "theme", l: "Background blur" },
        { k: "popupMatchBarOpacity", t: "bool", sec: "theme", l: "Popups match bar opacity" },
        { k: "barDisabledMonitors", t: "re",   re: /^[A-Za-z0-9._,-]*$/, sec: "devices", scope: "machine" },
        { k: "overlayMonitor",      t: "re",   re: /^[A-Za-z0-9._-]*$/, sec: "devices", l: "Overlay display", scope: "machine" },
        { k: "overlayMonitorIdentity", t: "re", re: /^[A-Za-z0-9%._~!*'()-]{0,4096}$/, sec: "-", scope: "machine" },
        { k: "barMonitorIdentities", t: "re", re: /^[^\u0000-\u001F\u007F]{0,16384}$/, sec: "-", scope: "machine" },
        { k: "barWidgetOrderLeft",  t: "re",   re: /^[a-zA-Z]*(,[a-zA-Z]+)*$/, sec: "widgets" },
        { k: "barWidgetOrderCenter", t: "re", re: /^[a-zA-Z]*(,[a-zA-Z]+)*$/, sec: "widgets" },
        { k: "barWidgetOrderRight", t: "re",   re: /^[a-zA-Z]*(,[a-zA-Z]+)*$/, sec: "widgets" },

        { k: "nightLightTemp",      t: "int",  min: 1000, max: 6500, sec: "-" },
        { k: "nightLightAuto",     t: "bool", sec: "-" },
        { k: "powerProfileRemember", t: "bool", sec: "-" },
        { k: "powerProfileAc",      t: "enum", vals: ["", "power-saver", "balanced", "performance"], sec: "-", scope: "state" },
        { k: "powerProfileBattery", t: "enum", vals: ["", "power-saver", "balanced", "performance"], sec: "-", scope: "state" },
        { k: "nightLightOn",        t: "bool", sec: "-", scope: "state" },
        { k: "dnd",                 t: "bool", sec: "-", scope: "state" },
        { k: "dndUntil",            t: "real", min: 0, max: 9e15, sec: "-", scope: "state" },
        { k: "wsMinVisible",        t: "int",  min: 1,    max: 10, sec: "workspaces", l: "Workspaces per page" },
        { k: "wsShowNumbers",       t: "bool", sec: "workspaces", l: "Numbers" },
        { k: "wsScrollSwitch",      t: "bool", sec: "workspaces", l: "Scroll to switch" },
        { k: "wsShowAppIcons",      t: "bool", sec: "workspaces", l: "Show app icons" },
        { k: "wsPreview",           t: "bool", sec: "workspaces", l: "Preview on hover" },
        { k: "wsNotifPulse",        t: "bool", sec: "workspaces", l: "Notification mark" },
        { k: "wsUrgentPulse",       t: "bool", sec: "workspaces", l: "Urgent window pulse" },
        { k: "wsActiveMarker",      t: "enum", vals: ["gem", "dot", "bar"], sec: "workspaces", l: "Active marker" }
    ]
    readonly property var _schemaByKey: {
        const m = Object.create(null)
        for (let i = 0; i < schema.length; i++) m[schema[i].k] = schema[i]
        return m
    }

    // a settings row binds by key: the schema already states type and range, so a row that restates them is duplication the two can drift apart on
    function schemaFor(key: string): var {
        return root._schemaByKey[key] ?? null
    }

    function setValue(key: string, value): bool {
        const entry = root.schemaFor(key)
        return entry ? root._coerce(entry, value) : false
    }

    // folds only hand-typed ipc keys, and answers a renamed one; schemaFor stays exact so a row's key: cannot match the wrong setting
    function _ipcKey(key: string): string {
        const trimmed = String(key || "").trim()
        if (root.schemaFor(trimmed)) return trimmed
        const fold = trimmed.toLowerCase()
        for (let i = 0; i < root.schema.length; i++)
            if (root.schema[i].k.toLowerCase() === fold) return root.schema[i].k
        return SettingsMigrations.currentName(trimmed) || trimmed
    }

    function _coerced(s, v): var {
        switch (s.t) {
        case "bool":
            if (typeof v === "boolean") return { ok: true, value: v }
            if (v === "true" || v === "false") return { ok: true, value: v === "true" }
            return { ok: false }
        case "int": {
            const n = (typeof v === "number" || (typeof v === "string" && v.trim().length > 0)) ? Number(v) : NaN
            if (!isFinite(n)) return { ok: false }
            const whole = s.step ? s.step * Math.round(n / s.step) : Math.round(n)
            return { ok: true, value: Math.max(s.min, Math.min(s.max, whole)) }
        }
        case "real": {
            const n = (typeof v === "number" || (typeof v === "string" && v.trim().length > 0)) ? Number(v) : NaN
            if (!isFinite(n)) return { ok: false }
            // older slider steps saved float residue such as 1.9000000000000001
            return { ok: true, value: Math.round(Math.max(s.min, Math.min(s.max, n)) * 1e6) / 1e6 }
        }
        case "enum": return s.vals.indexOf(v) >= 0 ? { ok: true, value: v } : { ok: false }
        case "re":   return typeof v === "string" && s.re.test(v) ? { ok: true, value: v } : { ok: false }
        }
        return { ok: false }
    }

    // for what is kept beside settings.json (saved looks), held to the same types and ranges
    function coerced(key: string, value): var {
        const entry = root.schemaFor(key)
        return entry ? root._coerced(entry, value) : { ok: false }
    }
    function defaultOf(key: string): var { return root._defaults[key] }
    function sameValue(a, b): bool { return root._sameValue(a, b) }
    function applyValues(values): void {
        root.batch(() => { for (const key in values) root.setValue(key, values[key]) })
    }
    // the answer to a command that changed settings: `value`, or an error where it could not be saved
    function saveReply(value: string): string { return root._ipcSaveReply(value) }

    function _coerce(s, v): bool {
        const c = root._coerced(s, v)
        if (c.ok) root[s.k] = c.value
        return c.ok
    }

    function constraintOf(key: string): string {
        const s = root.schemaFor(key)
        if (!s) return ""
        switch (s.t) {
        case "bool": return "true|false"
        case "int":
        case "real": return s.min + ".." + s.max + (s.step ? " in steps of " + s.step : "")
        case "enum": return s.vals.join("|")
        case "re":   return String(s.re)
        }
        return ""
    }

    function _ipcSet(key: string, value): string {
        const k = root._ipcKey(key)
        const s = root.schemaFor(k)
        if (!s) return "error: unknown setting '" + key + "'; try `list`"
        // a terminal says on and off as often as true and false; the file and the pages stay strict
        const word = String(value).trim().toLowerCase()
        const v = s.t !== "bool" ? value
            : (word === "on" || word === "yes" || word === "true") ? "true"
            : (word === "off" || word === "no" || word === "false") ? "false" : value
        if (!root.setValue(k, v))
            return "error: '" + value + "' is not valid for " + k
                + "; expected " + root.constraintOf(k)
        // normalize widget-order writes after all three zones are readable
        if (k === "barWidgetOrderLeft" || k === "barWidgetOrderCenter"
                || k === "barWidgetOrderRight")
            root.setBarWidgetLayout(root.barWidgetOrderLeftKeys,
                root.barWidgetOrderCenterKeys, root.barWidgetOrderRightKeys)
        // one command is human pace, as a toggle is: a slider key's debounce would lose `silere set ... && silere restart`
        return root._ipcSaveReply(String(root[k]))
    }

    // a change that cannot reach disk still applies, as in the pages, but the command says so and exits non-zero
    function _ipcSaveReply(value: string): string {
        if (_store.flush(false)) return value
        if (_store.writeAllowed && root.settingsError.length === 0)
            return "error: " + value + " applied, but not saved yet."
        const why = root.settingsError.length > 0 ? root.settingsError : "settings.json cannot be written."
        return "error: " + value + " for this session only, not saved. " + why
    }

    // silere settings export and import carry preferences only: what the shell remembers and this machine's devices
    // stay. An export holds what differs from the defaults, so a setting absent from the file imports at its default
    function _exportText(): string {
        const out = { __version: root._settingsVersion }
        for (const s of root.schema)
            if (!s.scope && !root._sameValue(root[s.k], root._defaults[s.k])) out[s.k] = root[s.k]
        return JSON.stringify(out, null, 2)
    }

    // the whole file or nothing: a key this release cannot take refuses it, as a half-applied setup would mislead
    function _importPlan(text: string): var {
        let file = null
        try { file = JSON.parse(text) } catch (e) {}
        if (file === null || Array.isArray(file) || typeof file !== "object") return { error: "not a settings file" }
        const version = Math.max(0, Math.floor(Number(file.__version ?? 0) || 0))
        if (version > root._settingsVersion)
            return { error: "the file is from a newer Silere (settings schema " + version + "); update first" }
        file = SettingsMigrations.migrate(file, version, root._settingsVersion).value
        const bad = [], left = [], values = ({})
        for (const key in file) {
            const s = root.schemaFor(key)
            const c = s && !s.scope ? root._coerced(s, file[key]) : null
            if (key === "__version") continue
            else if (!s) bad.push(key + " (not a setting)")
            else if (s.scope) left.push(key)
            else if (c.ok) values[key] = c.value
            else bad.push(key + " = " + JSON.stringify(file[key]).slice(0, 40) + " (" + root.constraintOf(key) + ")")
        }
        if (bad.length > 0) return { error: "nothing imported; " + bad.join("; ") }
        const changes = root.schema.filter(s => !s.scope)
            .map(s => ({ k: s.k, to: s.k in values ? values[s.k] : root._defaults[s.k] }))
            .filter(c => !root._sameValue(root[c.k], c.to))
        return { changes: changes, left: left }
    }

    function _importPreview(json: string): string {
        const plan = root._importPlan(json)
        if (plan.error) return "error: " + plan.error
        const out = plan.changes.map(c => c.k + ": " + String(root[c.k]) + " -> " + String(c.to))
        if (plan.left.length > 0) out.push("kept as they are on this computer: " + plan.left.join(", "))
        return plan.changes.length > 0 ? out.join("\n") : ["nothing would change"].concat(out).join("\n")
    }

    function _importApply(json: string): string {
        if (!root.ready) return "error: settings are still loading; try again"
        const plan = root._importPlan(json)
        if (plan.error) return "error: " + plan.error
        root.batch(() => {
            for (const c of plan.changes) root[c.k] = c.to
            root.setBarWidgetLayout(root.barWidgetOrderLeftKeys, root.barWidgetOrderCenterKeys,
                root.barWidgetOrderRightKeys)
        }, false)
        return root._ipcSaveReply(plan.changes.length + (plan.changes.length === 1 ? " setting" : " settings") + " changed")
    }

    IpcHandler {
        target: "settings"

        function get(key: string): string {
            const k = root._ipcKey(key)
            if (!root.schemaFor(k)) return "error: unknown setting '" + key + "'; try `list`"
            return String(root[k])
        }

        // before the load, a write is overwritten by the file or never saved
        function set(key: string, value: string): string {
            if (!root.ready) return "error: settings are still loading; try again"
            return root._ipcSet(key, value)
        }

        function toggle(key: string): string {
            if (!root.ready) return "error: settings are still loading; try again"
            const k = root._ipcKey(key)
            const s = root.schemaFor(k)
            if (!s) return "error: unknown setting '" + key + "'; try `list`"
            if (s.t !== "bool")
                return "error: " + k + " is not a toggle; expected " + root.constraintOf(k)
            root[k] = !root[k]
            return root._ipcSaveReply(String(root[k]))
        }

        function list(filter: string): string {
            const want = String(filter || "").trim()
            // keys are camelCase, so a typed-out lowercase filter matches nothing without this
            const fold = want.toLowerCase()
            // the rail's labels ("Alerts") name the same pages as the section ids ("warnings")
            const page = SettingsTree.ipcSection(want).toLowerCase()
            const out = []
            for (let i = 0; i < root.schema.length; i++) {
                const s = root.schema[i]
                if (fold.length > 0 && s.sec.toLowerCase().indexOf(fold) < 0
                    && s.k.toLowerCase().indexOf(fold) < 0
                    && s.sec.split(",").indexOf(page) < 0)
                    continue
                out.push(s.k + "=" + String(root[s.k])
                    + "  [" + root.constraintOf(s.k) + "]")
            }
            if (out.length > 0) return out.join("\n")
            return "nothing matches '" + want + "'"
        }

        function modified(): string {
            const keys = Object.keys(root._modifiedKeys).sort()
            if (keys.length === 0) return "every setting is at its default"
            const out = []
            for (let i = 0; i < keys.length; i++)
                out.push(keys[i] + "=" + String(root[keys[i]]))
            return out.join("\n")
        }

        function exportJson(): string {
            return root._exportText()
        }

        function importPreview(json: string): string {
            return root._importPreview(json)
        }

        function importApply(json: string): string {
            return root._importApply(json)
        }
    }

    // the pages' dots count what a page shows; a reset also covers what no page lists, such as Do Not Disturb
    property int _modifiedTotal: 0
    readonly property int modifiedTotal: _modifiedTotal
    property var _modifiedKeys: Object.create(null)
    // Quickshell exits hard on SIGTERM: neither Component.onDestruction nor
    // Qt.application.aboutToQuit runs, so anything still inside PersistedFile's
    // debounce window is lost on logout. Toggles and chips change at human pace,
    // so they write straight through; sliders and the hue strip keep the debounce
    property var _discreteKeys: Object.create(null)
    // reset assigns every key at once; one write at the end, not one per toggle
    property bool _bulkAssign: false
    property bool _applying: false
    readonly property bool applying: _applying

    property var _modifiedSections: Object.create(null)
    readonly property var modifiedSections: _modifiedSections

    readonly property var _sectionOf: {
        const m = Object.create(null)
        for (let i = 0; i < schema.length; i++) m[schema[i].k] = schema[i].sec
        return m
    }

    // a row that collapses behind an off master has nothing on the page to clear it, so a
    // changed value behind one must not dot the nav. Each rule pairs a master with the keys
    // that collapse with it: one page can have several independent masters, and OR-ing them
    // together left every glow key dotting Underline whenever the bar border alone was on.
    // A master, and anything that stays visible beside it, belongs in no rule. `negate` flips
    // a rule to fire while its master is ON, for a key nested behind "expanded: !master";
    // `off` names the enum value that collapses the rule, `on` the only one that keeps it open
    readonly property var sectionGates: ({
        devices: [
            { master: "ddcBrightnessEnabled", hides: ["ddcDisabledDisplays"] },
            { master: "lockProvider", on: "custom", hides: ["lockCommandCustom"] }
        ],
        popups: [
            { master: "notifPopupEnabled", hides: ["notifFullscreenSilence", "notifScreenShareSilence", "notifGroupThreads",
                "notifPosition", "notifMaxVisible", "notifDefaultTimeout", "notifCriticalBypass"] },
            { master: "dndSchedule", hides: ["dndFrom", "dndTo"] }
        ],
        warnings: [
            { master: "osdEnabled", hides: ["osdTimeout", "osdBarIntegrated", "osdMatchBar", "osdChargedNotify"] },
            { master: "osdBarIntegrated", negate: true, hides: ["osdMatchBar"] },
            // without the glow mode the alert chips offer no Glow, so these two choices are not on the page
            { master: "underlineGlow", hides: ["underlineBattGlow", "underlineTempGlow"] },
            { any: [{ master: "osdBatteryWarn" }, { master: "osdTempWarn" }], hides: ["sysAlertTimeout"] }
        ],
        surface: [
            { master: "barFloating", hides: ["barWidth", "barGap"] },
            { master: "valuesOnHover", hides: ["hoverLevelBar"] },
            { master: "barCompact", negate: true, hides: ["barAutoCompact"] },
            { master: "dotStyle", off: "none", hides: ["barSeparatorMode"] },
            { master: "underlineGlow", hides: ["underlineIdleGlow", "underlineFullWidth",
                "underlineNotifGlow", "underlineBattGlow", "underlineNetGlow",
                "underlineTempGlow", "underlineScreenshotGlow",
                "glowStrength"] },
            { master: "barBorderVisible", hides: ["barLineStrength"] }
        ],
        theme: [
            // the Base row edits baseTone under Neutral and matugenDepth under Wallpaper
            { master: "neutralTheme", hides: ["neutralAccent", "neutralAccentAuto", "baseTone"] },
            { master: "neutralTheme", negate: true, hides: ["matugenDepth"] },
            // the wallpaper and auto accent share the palette's role and brightness choices
            { any: [{ master: "neutralTheme", negate: true }, { master: "neutralAccentAuto" }], hides: ["matugenAccentRole", "matugenAccentBalance"] },
            { master: "barShadow", hides: ["barShadowStrength"] },
            // an opaque bar has no glass for these to act on
            { master: "barOpacity", off: 1, hides: ["surfaceBlur", "popupMatchBarOpacity"] }
        ],
        clock: [
            { master: "clockShowDate", hides: ["compactDate"] },
            { master: "weatherEnabled", hides: ["weatherPlace", "clockShowWeather", "weatherUnit"] }
        ],
        widgets: [
            { master: "networkTrafficStats", hides: ["networkSpeedInline"] }
        ],
        media: [
            { master: "mediaProgress", hides: ["mediaVisualizerPosition",
                "mediaVisualizerPreset", "mediaVisualizerStyle"] }
        ],
        // shown regardless where the helper is the only checker, so search finds it there directly
        updates: [
            { master: "updatesWidget", hides: ["updatesIncludeAur"] }
        ]
    })

    // whether a sectionGates rule has its keys folded away now; an any rule folds only while every one of its
    // conditions would
    function gateFolded(rule): bool {
        const folds = r => r.on !== undefined ? root[r.master] !== r.on : r.off !== undefined ? root[r.master] === r.off
            : r.negate ? !!root[r.master] : !root[r.master]
        return rule.any ? rule.any.every(folds) : folds(rule)
    }

    function keyFolded(section: string, key: string): bool {
        const rules = root.sectionGates[section] || []
        return rules.some(rule => rule.hides.indexOf(key) >= 0 && root.gateFolded(rule))
    }

    // reassigned, never mutated: the nav reads this through a binding, and a mutation
    // would leave every dot showing whatever the set held when the page was built
    function _rebuildModifiedSections(): void {
        const secs = Object.create(null)
        for (const key in root._modifiedKeys) {
            // "-" is a key controlled from somewhere other than a settings page
            const sec = root._sectionOf[key]
            if (!sec || sec === "-") continue
            const parts = sec.split(",")
            for (let i = 0; i < parts.length; i++) {
                if (root.keyFolded(parts[i], key)) continue
                secs[parts[i]] = true
            }
        }
        root._modifiedSections = secs
    }

    function _recountModified(): void {
        const keys = Object.create(null)
        for (let i = 0; i < schema.length; i++) {
            const entry = schema[i]
            const key = entry.k
            if (root._sameValue(root[key], root._defaults[key])) continue
            keys[key] = true
        }
        root._modifiedKeys = keys
        root._modifiedTotal = Object.keys(keys).length
        root._rebuildModifiedSections()
    }

    // one user action that moves several keys is still one settings change: without this each discrete key flushes the whole file on its own
    function batch(apply, flushNow): void {
        if (root._bulkAssign) { apply(); return }
        root._bulkAssign = true
        try { apply() } finally { root._bulkAssign = false }
        if (flushNow === false) _store.queue()
        else _store.flush(false)
    }

    // what a reset replaced, for undoReset and for silere reset --undo. Outside the config folder, which a
    // dotfiles repo may hold. A reset with no copy of what it replaces is refused
    readonly property string _resetBackupPath: ConfigStore.stateDirectory.length > 0
        ? ConfigStore.stateDirectory + "/settings.pre-reset.json" : ""
    property string _resetBackupText: ""
    readonly property bool canUndoReset: _resetBackupText.length > 0
    property bool _resetBackupFailed: false

    FileView {
        id: _resetBackup
        path: root._resetBackupPath
        atomicWrites: true
        blockWrites: true
        printErrors: false
        onSaveFailed: root._resetBackupFailed = true
    }

    function resetToDefaults(): bool {
        // a settings file that will not parse is why many people land here: it blocks every save until replaced
        const unreadable = !_store.writeAllowed
        const previous = root._serialize()
        root._resetBackupFailed = root._resetBackupPath.length === 0
        if (!root._resetBackupFailed) _resetBackup.setText(previous)
        if (root._resetBackupFailed) {
            console.warn("silere-shell: could not save a copy of the settings, so they were not reset")
            return false
        }
        root._resetBackupText = previous
        root._undoUnsaved = false
        if (unreadable) {
            _store.writePaused = true
            _store.writeAllowed = true
            root._readError = ""
        }
        root.batch(function() {
            for (let i = 0; i < schema.length; i++) {
                const k = schema[i].k
                if (k !== "barWidgetOrderLeft" && k !== "barWidgetOrderCenter" && k !== "barWidgetOrderRight")
                    root[k] = _defaults[k]
            }
            // the order keys go through the normalising setter, not a raw assignment
            root.resetBarWidgets()
        })
        root._recountModified()
        // the broken file is the only copy of whatever it still holds: saved beside it before the defaults replace it
        if (unreadable) root._backupThenFlush(ConfigStore.settingsPath, root._settingsVersion)
        return true
    }

    // a restore whose save was held back (a reload, a retry) spends its backup when that save lands, or the backup could
    // later put the old settings back over newer ones
    property bool _undoUnsaved: false
    function undoReset(): void {
        const saved = root._resetBackupText
        if (saved.length === 0) return
        root._applyText(saved, false)
        if (_store.flush(false)) root._spendResetBackup()
        else root._undoUnsaved = true
    }
    // only once the restored settings have reached disk
    function _spendResetBackup(): void {
        root._undoUnsaved = false
        root._resetBackupText = ""
        if (root._resetBackupPath.length > 0) Quickshell.execDetached(["rm", "-f", "--", root._resetBackupPath])
    }

    function flushForUpdate(): bool {
        if (!root._loaded || !_store.writeAllowed || _store.writePaused) return false
        // the watcher echoes every write back as a reload: with nothing unsaved there is nothing to lose, and an
        // external edit landing in the same instant is on disk for the restarted shell. Unsaved changes still wait,
        // since writing them now could overwrite that unread edit
        if (_store._reloading) return _store.serialize() === _store.lastSavedText
        root._writeError = ""
        return _store.flush(true)
    }

    function _sameValue(a, b): bool {
        if (typeof a === "number" && typeof b === "number")
            return Math.abs(a - b) < 0.0001
        return a === b
    }

    function _captureDefaults(): var {
        const d = {}
        for (let i = 0; i < schema.length; i++) d[schema[i].k] = root[schema[i].k]
        return d
    }

    // defaults.json (Home Manager's settings option writes it) moves the defaults themselves, so settings.json stays
    // the Settings page's: it keeps only what differs from a declared value, and a reset returns to it
    function _declareDefaults(text: string): void {
        if (text.trim().length === 0) return
        let declared
        try {
            declared = JSON.parse(text)
            if (declared === null || Array.isArray(declared) || typeof declared !== "object")
                throw new Error("its root must be an object")
            const version = Math.max(0, Math.floor(Number(declared.__version ?? root._settingsVersion) || 0))
            if (version < root._settingsVersion) declared = root._migrateSettingsObject(declared, version).value
        } catch (e) {
            console.warn("silere-shell: defaults.json is not usable, so the built-in defaults stand:", String(e))
            return
        }
        const values = {}
        const ignored = []
        for (const key in declared) {
            if (key === "__version") continue
            const s = root.schemaFor(key)
            const c = s ? root._coerced(s, declared[key]) : { ok: false }
            if (c.ok) values[key] = c.value
            else ignored.push(key)
        }
        // an order is kept as the order setter writes it, or a reset would read as a change and save the filled-in one
        if ("barWidgetOrderLeft" in values || "barWidgetOrderCenter" in values || "barWidgetOrderRight" in values) {
            const d = root._defaults
            const order = root._normaliseBarWidgetLayout(values.barWidgetOrderLeft ?? d.barWidgetOrderLeft,
                values.barWidgetOrderCenter ?? d.barWidgetOrderCenter, values.barWidgetOrderRight ?? d.barWidgetOrderRight)
            values.barWidgetOrderLeft = order.left.join(",")
            values.barWidgetOrderCenter = order.center.join(",")
            values.barWidgetOrderRight = order.right.join(",")
        }
        const defaults = Object.assign({}, root._defaults)
        for (const key in values) {
            // a value already moved off its default is the user's, not the old default's
            if (root._sameValue(root[key], defaults[key])) root[key] = values[key]
            defaults[key] = values[key]
        }
        root._defaults = defaults
        if (ignored.length > 0)
            console.warn("silere-shell: defaults.json values left out:", ignored.join(", "))
    }

    // read once, before settings.json: a changed defaults.json applies at the next start
    FileView {
        id: _declaredDefaults
        path: ConfigStore.directory.length > 0 ? ConfigStore.directory + "/defaults.json" : ""
        blockLoading: true
        printErrors: false
    }

    function _onSettingChanged(key: string): void {
        if (!_loaded || _applying) return
        // sliders can emit dozens of changes per second. Track the one key that moved instead of rescanning the entire schema on every tick
        const modified = !root._sameValue(root[key], root._defaults[key])
        const wasModified = root._modifiedKeys[key] === true
        if (modified !== wasModified) {
            if (modified) root._modifiedKeys[key] = true
            else delete root._modifiedKeys[key]
            root._modifiedTotal += modified ? 1 : -1
            // only when a key crosses its default, not on every slider tick
            root._rebuildModifiedSections()
        }
        if (!_store.writeAllowed) return
        if (_loadedVersion > _settingsVersion) _futureTouched[key] = true
        if (!root._bulkAssign && root._discreteKeys[key] === true) _store.flush(false)
        else _store.queue()
    }

    Component.onDestruction: {
        _store.stop()
        // never overwrite the file with defaults never confirmed from disk
        if (!root._loaded || !_store.writeAllowed) return
        if (!ConfigStore.ready)
            console.warn("silere-shell: saving settings before config dir is ready:",
                ConfigStore.directory)
        _store.flush(true)   // blocking write, so the reload-time save actually lands
    }

    Component.onCompleted: {
        _defaults = _captureDefaults()
        root._declareDefaults(_declaredDefaults.text())
        for (let i = 0; i < schema.length; i++) {
            const s = schema[i]
            const key = s.k
            if (s.t === "bool" || s.t === "enum" || key === "notifHistoryDays")
                root._discreteKeys[key] = true
            root[key + "Changed"].connect(function() { root._onSettingChanged(key) })
        }
        ConfigStore.ensureDirectory()
    }

    readonly property PersistedFile _persistence: _store

    PersistedFile {
        id: _store
        path: ConfigStore.settingsPath
        watchChanges: true
        writeAllowed: false
        serialize: () => root._serialize()
        onLoaded: raw => {
            root._applyText(raw)
        }
        onLoadFailed: error => {
            _store.writeAllowed = error === FileViewError.FileNotFound
            // the first read only: a file deleted mid-session is not a new profile
            if (!root._loaded) root._firstRun = _store.writeAllowed
            root._readError = _store.writeAllowed ? ""
                : "Could not read settings.json. Existing data was left untouched."
            root._loaded = true
        }
        onSaved: {
            root._futureTouched = ({})
            root._readError = ""
            root._writeError = ""
            if (root._undoUnsaved) root._spendResetBackup()
        }
        onSaveFailed: error => {
            // a Home Manager link is read-only by design, so name where its values belong instead
            root._writeError = error === FileViewError.PermissionDenied
                ? "settings.json is read-only, so changes last until Silere restarts. A configuration manager's "
                    + "defaults go in defaults.json."
                : "Could not save settings. Changes may be lost."
            console.warn("silere-shell: failed to save settings.json:", error)
        }
    }

    // written now: a session ended by the compositor going away never reaches the save on exit
    function markFirstRunSeen(): void {
        root._firstRun = false
        _store.queue()
    }

    function _migrateSettingsObject(value, fromVersion: int): var {
        return SettingsMigrations.migrate(value, fromVersion, root._settingsVersion)
    }

    property string _migrationBackupSrc: ""
    property string _migrationBackupDst: ""
    property int _migrationFromVersion: 0

    // the migration rewrites the only copy of a legacy file, so keep the raw text it read before the debounced flush can replace it
    function _backupThenFlush(src: string, version: int): void {
        const dir = ConfigStore.directory
        if (dir.length === 0 || src.length === 0) {
            _store.flush(false)
            return
        }
        // a user edit can queue a debounce while cp is still running. Block even forced flushes until the original file's backup is confirmed
        _store.writePaused = true
        _store.stop()
        root._migrationBackupSrc = src
        root._migrationBackupDst = dir + "/settings.pre-v" + version + ".bak.json"
        if (_migrationBackup.running) _migrationBackup.running = false
        _migrationBackup.running = true
    }

    BoundedProcess {
        id: _migrationBackup
        timeoutMs: 10000
        command: ["bash", "-c",
            "[ -e \"$1\" ] || exit 0; cp -- \"$1\" \"$2\"",
            "bash", root._migrationBackupSrc, root._migrationBackupDst]
        onExited: (code) => {
            _store.writePaused = false
            if (_migrationBackup.completedSuccessfully(code)) {
                _store.flush(false)
                return
            }
            // the migration rewrites the only copy, so without a backup it stays in memory
            _store.writeAllowed = false
            root._readError = "Could not back up settings.json before upgrading it. Existing data was left untouched."
            console.warn("silere-shell: could not back up settings before migration")
        }
    }

    function _applyText(t: string, fromDisk = true): void {
        const raw = (t || "").trim()
        let migrationApplied = false
        // our own atomic write echoes back through the watcher; skip it
        if (fromDisk && _store.writeAllowed && raw === _store.lastSavedText) {
            root._appliedText = raw
            _loaded = true
            return
        }
        // an editor that truncates before it writes can be read in between: like a deleted file, an emptied one
        // mid-session keeps every value, and the write that follows brings the real content
        if (_loaded && raw.length === 0) {
            _store.lastSavedText = ""
            return
        }
        // the startup chmod trips the watcher too: re-running the reload path below would bounce
        // every setting through its default and back, rebuilding the bar; a bad read must still re-arm saving
        if (fromDisk && _loaded && _store.writeAllowed && raw === root._appliedText) return
        try {
            let parsed = JSON.parse(raw || "{}")
            if (parsed === null || Array.isArray(parsed) || typeof parsed !== "object")
                throw new Error("settings root must be an object")
            const versionNumber = Number(parsed.__version ?? 0)
            const rawVersion = isFinite(versionNumber) ? versionNumber : 0
            const onDiskVersion = Math.max(0, Math.floor(rawVersion))
            if (onDiskVersion < _settingsVersion && Object.keys(parsed).length > 0) {
                try {
                    const migration = root._migrateSettingsObject(parsed, onDiskVersion)
                    parsed = migration.value
                    migrationApplied = migration.applied.length > 0
                    root._migrationFromVersion = onDiskVersion
                } catch (e) {
                    // a half-migrated object must never reach disk; the old file stays as it is
                    _store.writeAllowed = false
                    root._readError = "settings.json is from an older schema and could not be migrated. Existing data was left untouched."
                    console.warn("silere-shell: settings migration failed:", String(e))
                    _loaded = true
                    root._recountModified()
                    return
                }
            }
            const fromFuture = onDiskVersion > _settingsVersion
            _loadedVersion = fromFuture ? onDiskVersion : _settingsVersion
            _futureSettings = fromFuture ? parsed : ({})
            _futureTouched = ({})
            if (fromFuture)
                console.warn("silere-shell: settings.json is from newer version", onDiskVersion,
                    "— preserving unknown values")
            // assign only what differs, so a hand edit can't bounce every key through its default
            _applying = true
            // a hand edit this release cannot use is dropped at the next save: say what, and what would work
            const ignored = []
            try {
                for (let i = 0; i < schema.length; i++) {
                    const s = schema[i]
                    let value = _defaults[s.k]
                    if (parsed[s.k] !== undefined) {
                        const c = _coerced(s, parsed[s.k])
                        if (c.ok) value = c.value
                        else ignored.push(s.k + " = " + String(JSON.stringify(parsed[s.k])).slice(0, 40)
                            + " (" + root.constraintOf(s.k) + ")")
                    } else if (!_loaded) {
                        continue
                    }
                    if (!_sameValue(root[s.k], value)) root[s.k] = value
                }
            } finally {
                _applying = false
            }
            // a newer release's file keeps keys this one does not know; any other unknown key is a typo or a removed setting
            if (!fromFuture)
                for (const key in parsed)
                    if (key !== "__version" && !root.schemaFor(key)) ignored.push(key + " (not a setting)")
            if (ignored.length > 0)
                console.warn("silere-shell: settings.json values left at their defaults:", ignored.join("; "))
            if (fromDisk) {
                root._appliedText = raw
                _store.lastSavedText = raw
            }
            root._readError = ""
            _store.writeAllowed = true
        } catch(e) {
            _store.writeAllowed = false
            // at start nothing was kept: the defaults run, and saving stays off so the file is not overwritten
            root._readError = _loaded ? "Could not read settings.json. Current settings were kept."
                : "settings.json is not valid JSON, so Silere started on its defaults and will not save over it."
            console.warn("silere-shell: failed to parse settings.json, keeping current settings:", String(e))
        }
        _loaded = true
        root._recountModified()
        if (migrationApplied && _store.writeAllowed)
            root._backupThenFlush(ConfigStore.settingsPath, root._migrationFromVersion)
    }

    function _serialize(): string {
        const preserveFuture = _loadedVersion > _settingsVersion
        const out = preserveFuture
            ? JSON.parse(JSON.stringify(_futureSettings)) : ({})
        out.__version = preserveFuture ? _loadedVersion : _settingsVersion
        const modifiedKeys = Object.create(null)
        for (let i = 0; i < schema.length; i++) {
            const entry = schema[i]
            const key = entry.k
            const modified = !root._sameValue(root[key], root._defaults[key])
            if (modified) modifiedKeys[key] = true
            // a newer release may allow a value this one clamps, so its raw value stands until edited here
            if (preserveFuture && root._futureTouched[key] !== true
                    && Object.prototype.hasOwnProperty.call(out, key)) continue
            if (modified) out[key] = root[key]
            else delete out[key]
        }
        root._modifiedKeys = modifiedKeys
        root._modifiedTotal = Object.keys(modifiedKeys).length
        root._rebuildModifiedSections()
        if (preserveFuture) _futureSettings = out
        return JSON.stringify(out, null, 2)
    }
}
