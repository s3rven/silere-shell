.pragma library

// order by user impact and frequency: global appearance first, the bar next, then feedback; operational and recovery tools stay last.
// A group stands under its caption, or its label where it has none; the label answers search and ipc. The icons are all outlines
var tree = [
    { label: "Appearance", children: [
        { glyph: "󰸌", label: "Theme",       section: "theme",
          description: "Colors, transparency, lines and shadows" },
        { glyph: "󰉿", label: "Interface", section: "interface",
          description: "Text, sizes and easier reading" }
    ]},
    { label: "Widgets", caption: "Bar & widgets", children: [
        { glyph: "󱔓", label: "Bar",       section: "surface",
          description: "Where the bar sits, its size, spacing and line" },
        { glyph: "󱍕", label: "Widgets", section: "widgets",
          description: "What the bar shows; drag rows to reorder, click one for options" },
        { glyph: "󱒆", label: "Workspaces", section: "workspaces",
          description: "How the bar shows your workspaces" },
        { glyph: "󰅐", label: "Clock",      section: "clock",
          description: "The clock, the calendar and the weather" },
        { glyph: "󰽴", label: "Media",      section: "media",
          description: "What the bar and the menu show while something plays" }
    ]},
    { label: "Feedback", caption: "Alerts", children: [
        { glyph: "󰂜", label: "Notifications", section: "popups",
          description: "Popups, quiet times, history and rules for single apps" },
        { glyph: "󰨄", label: "OSD & alerts",    section: "warnings",
          description: "The volume and brightness display, and battery and heat warnings" }
    ]},
    { label: "System", children: [
        { glyph: "󰌢", label: "Devices", section: "devices",
          description: "Displays, screen lock, Night Light and default apps" },
        { glyph: "󰥻", label: "Keybinds", section: "keybinds",
          description: "Your keyboard shortcuts, and new ones for Silere" },
        { glyph: "󰋽", label: "Overview", section: "updates",
          description: "Updates, checks and reset" }
    ]}
]

// names a page had before it was folded into another, so an older keybind or script still lands on the right one
var _formerNames = {
    maintenance: "updates", diagnostics: "updates", system: "updates",
    indicators: "widgets", showorder: "widgets",
    layout: "surface", underline: "surface", separators: "surface", spacing: "surface",
    history: "popups", osd: "warnings", alerts: "warnings"
}

var flatSections = []
for (var g = 0; g < tree.length; g++) {
    if (!tree[g].children) flatSections.push(tree[g].section)
    else for (var c = 0; c < tree[g].children.length; c++) flatSections.push(tree[g].children[c].section)
}

function foldName(name) {
    return String(name || "").toLowerCase().replace(/[^a-z0-9]/g, "")
}

// folds only hand-typed ipc names; setSettingsSection stays exact so no caller lands on a page by accident
function ipcSection(name) {
    var fold = foldName(name)
    if (fold.length === 0) return name
    if (_formerNames[fold]) return _formerNames[fold]
    for (var i = 0; i < flatSections.length; i++)
        if (foldName(flatSections[i]) === fold) return flatSections[i]
    for (var g = 0; g < tree.length; g++) {
        var kids = tree[g].children || []
        for (var c = 0; c < kids.length; c++)
            if (foldName(kids[c].label) === fold) return kids[c].section
    }
    // a group's name, such as feedback, opens its first page
    for (var n = 0; n < tree.length; n++)
        if (foldName(tree[n].label) === fold && tree[n].children) return tree[n].children[0].section
    return name
}
