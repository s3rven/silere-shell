pragma Singleton

import QtQuick
import Quickshell
import "../config"
import "TimeZonePlace.js" as TimeZonePlace

// what a setting stands at, in the words its row in Settings uses: a search result shows it without building the page.
// dev/logic/settings.qml holds each one against its row
Singleton {
    id: root

    // the choices whose word is more than their value: "eco" reads Eco without being here
    readonly property var _words: ({
        barHeight: { 28: "Slim", 36: "Normal", 44: "Thick" },
        barGap: { 0: "None" },
        barSpacing: { 4: "Tight", 8: "Normal", 12: "Wide" },
        barIconSize: { 12: "Normal", 15: "Large", 18: "Extra large" },
        barSeparatorMode: { widgets: "All widgets" },
        dotStyle: { "|": "Short line", "·": "Dot", "•": "Bullet", "◦": "Ring" },
        matugenDepth: { none: "Graphite", deep: "Charcoal", deeper: "Black" },
        wsActiveMarker: { bar: "Line" },
        calendarWeekStart: { monday: "Mon", sunday: "Sun", locale: "System" },
        weatherUnit: { c: "°C", f: "°F" },
        mediaVisualizerPosition: Metrics.barVertical ? { media: "Middle", center: "Middle", underline: "Edge" }
            : { media: "Media widget", center: "Middle", underline: "Edge" },
        notifPosition: { "top-left": "Left", "top-center": "Center", "top-right": "Right" },
        notifMaxVisible: { 0: "All" },
        notifHistoryDays: { 0: "Until cleared", 1: "1 day", 7: "1 week", 30: "1 month" },
        sysAlertTimeout: { 0: "Until closed" },
        lockProvider: { auto: "Automatic", custom: "Custom command" },
        nightLightProvider: { auto: "Automatic" },
        overlayMonitor: { "": "The display in use" },
        brightnessDevice: { "": "Automatic" },
        fontFamily: { "": "JetBrainsMono" },
        // switches whose row is a choice of two
        neutralTheme: { "true": "Neutral", "false": "Wallpaper" },
        underlineGlow: { "true": "Reactive", "false": "Plain" },
        systemRings: { "true": "Rings", "false": "Plain" },
        clock12h: { "true": "12-hour", "false": "24-hour" },
        compactDate: { "true": "Without the day", "false": "With the day" }
    })
    readonly property var _units: ({ barHeight: "px", barGap: "px", barIconSize: "px", barRadius: "px",
        batteryLowThreshold: "%", tempHotThreshold: " °C", notifHistoryDays: " days" })

    function text(key: string): string {
        const held = ShellSettings
        // at a large interface size Slim has no room, and the bar takes Normal
        const value = key === "barHeight" && Metrics.barRowHeight + 4 >= 36 ? Math.max(36, held.barHeight) : held[key]
        const word = root._words[key]?.[value]
        if (word !== undefined) return word
        switch (key) {
        case "mediaWidgetFormat": return value === "artist-title" ? "On" : "Off"
        case "barBorderVisible": return value || held.underlineGlow ? "On" : "Off"
        // one row holds both
        case "neutralAccentAuto": case "matugenAccentRole":
            return !held.neutralTheme || held.neutralAccentAuto
                ? "Wallpaper " + (["primary", "secondary", "tertiary"].indexOf(held.matugenAccentRole) + 1)
                : Theme.neutralAccentPresets.find(p => p.color.toLowerCase() === held.neutralAccent.toLowerCase())?.name
                    ?? held.neutralAccent.toUpperCase()
        // its default is the end of its travel
        case "barLineStrength": return Math.round(value / 3 * 100) + "%"
        // high contrast holds it up
        case "barOpacity": return Math.round(Theme.panelOpacity * 100) + "%"
        case "barRadius": {
            const round = (held.barFloating ? Metrics.barHeight : Metrics.barRowHeight) / 2
            return value === 0 ? "Flat" : value >= round ? "Round" : value + "px"
        }
        case "dndFrom": case "dndTo": return DateTime.hourText(value)
        case "notifDefaultTimeout": case "osdTimeout": return value / 1000 + "s"
        case "sysAlertTimeout": return value / 1000 + " seconds"
        case "weatherPlace": return TimeZonePlace.chosen(value)?.label ?? "Your time zone"
        case "fontFamily": return value.replace(/ Nerd Font( Mono)?$/, "")
        }
        const entry = ShellSettings.schemaFor(key)
        if (entry?.t === "bool") return value ? "On" : "Off"
        if (entry?.t === "real") return Math.round(value * 100) + "%"
        if (entry?.t === "int") return value + (root._units[key] ?? "")
        if (entry?.t === "enum") return value.charAt(0).toUpperCase() + value.slice(1)
        // a display goes by its own name; a list of apps has nothing short to say
        return key === "overlayMonitor" || key === "brightnessDevice" ? value : ""
    }
}
