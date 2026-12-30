.pragma library

// what a click, a right-click, a middle-click and a scroll do on each bar widget, in the words and the order of the
// table in docs/usage.md; ci-lint keeps the two the same
var rows = [
    ["workspaces", "Switch; on the active one, open the menu", "Quick actions, on the marked workspace", "Send the focused window there", "Switch, once Scroll to switch is on"],
    ["clock", "Calendar", "Notification history", "Add seconds, the date, or both", ""],
    ["windowTitle", "Float, fullscreen, move or close the window", "The same menu", "", ""],
    ["system", "CPU, memory and disk, with the busiest processes", "Your system monitor app", "", ""],
    ["media", "Play or pause", "Now Playing", "Jump to the player", "Change track"],
    ["network", "Wi-Fi, Ethernet and VPN", "nm-connection-editor, or nmtui", "", ""],
    ["bluetooth", "The Bluetooth list", "blueman-manager", "", ""],
    ["keyboard", "Switch between two layouts, or pick from the list with three or more", "Next layout when three or more are set", "", ""],
    ["volume", "Mute", "Volume, outputs, input and app volumes", "pwvucontrol or pavucontrol", "Volume"],
    ["microphone", "Mute", "Inputs, their level and the apps listening", "pwvucontrol or pavucontrol", "Input level"],
    ["brightness", "Brightness sliders, the keyboard light, Night Light", "", "", "Every controllable display"],
    ["battery", "Charge, power modes, the last day's charge and the battery details", "", "", ""],
    ["indicators", "Run the script's click action, if set", "", "", ""],
    ["updates", "The pending packages, with Check and Update", "Check again", "", ""],
    ["shellUpdate", "Settings › Overview", "", "", ""],
    ["tray", "The app's menu or window", "Its menu, with Hide from bar", "The app's secondary action", "Passed to the app"]
]
var verbs = ["Click", "Right-click", "Middle-click", "Scroll"]

// one widget's controls, a line each; "" for a widget that takes no clicks
function lines(row) {
    var parts = []
    for (var i = 0; i < verbs.length; i++) if (row[i + 1].length > 0) parts.push(verbs[i] + ": " + row[i + 1])
    return parts.join("\n")
}

// the same as pairs, for the one widget pointed at
function parts(key) {
    var row = rows.find(function (row) { return row[0] === key })
    return !row ? [] : verbs.map(function (verb, i) { return { verb: verb, does: row[i + 1] } })
        .filter(function (part) { return part.does.length > 0 })
}

function shown() {
    return rows.filter(function (row) { return lines(row).length > 0 })
}
