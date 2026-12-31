pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    // the letter or digit typed, or "" for a shortcut and any other key
    function typed(event): string {
        return !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && /^[a-z0-9]$/i.test(event.text) ? event.text : ""
    }
    // the next row whose label starts with a letter typed on a list, around the end; the same letter again goes on. null
    // for a shortcut, for anything but one letter, and for a letter no row has
    function rowForLetter(rows, event): var {
        if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) || !/^[a-z]$/i.test(event.text)) return null
        const at = rows.findIndex(row => {
            for (let it = row.Window.activeFocusItem; it; it = it.parent) if (it === row) return true
            return false
        })
        const hits = i => String(rows[i].label ?? "").toLowerCase().startsWith(event.text.toLowerCase())
        for (let step = 1; step <= rows.length; step++) {
            const i = (at + step) % rows.length
            if (hits(i)) return rows[i]
        }
        return null
    }
    readonly property string layout: Compositor.keyboardLayout
    readonly property bool available: root.layout.length > 0 || root._capsPath.length > 0
    property bool capsLock: false
    readonly property bool capsAvailable: root._capsPath.length > 0
    property string _capsPath: ""
    property int _capsFailures: 0
    // Motion.barCovered: a game keeps the session from going quiet
    readonly property bool _wanted: ShellSettings.barShowKeyboard && !Idle.isQuiet && !OverviewState.active
        && !Motion.barCovered
    // compositors report xkb's description ("Ukrainian"); the registry beside the keymaps names its layout ("ua"), and a
    // variant's as layout(variant) ("English (Dvorak)" is "us(dvorak)")
    property var _layoutCodes: ({})
    function layoutCodesFrom(raw: string): var {
        const codes = {}
        let section = ""
        for (const line of String(raw ?? "").split("\n")) {
            if (line.startsWith("! ")) { section = line.slice(2).trim(); continue }
            const m = section === "layout" ? /^\s+(\S+)\s+(.+)$/.exec(line)
                : section === "variant" ? /^\s+(\S+)\s+(\S+):\s+(.+)$/.exec(line) : null
            if (!m) continue
            const name = m[3] ?? m[2]
            if (!Object.prototype.hasOwnProperty.call(codes, name)) codes[name] = m[3] ? m[2] + "(" + m[1] + ")" : m[1]
        }
        return codes
    }
    FileView {
        id: _registry
        path: ShellSettings.barShowKeyboard
            ? (Quickshell.env("XKB_CONFIG_ROOT") || "/usr/share/X11/xkb") + "/rules/evdev.lst" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: root._layoutCodes = root.layoutCodesFrom(_registry.text())
    }
    // two layouts of one language (us and us(dvorak)) share a label, so each takes its place among them: US₁, US₂
    readonly property string shortLayout: root.shortLabel(root.layout)
        + root.duplicateMark(Compositor.keyboardLayouts, root.layout)
    // each configured layout comes as the compositor names it: a description, or Hyprland's layout(variant)
    function _codeOf(layout: string): string {
        return Object.prototype.hasOwnProperty.call(root._layoutCodes, layout) ? String(root._layoutCodes[layout]) : layout
    }
    function layoutName(layout: string): string {
        const name = Object.keys(root._layoutCodes).find(label => root._layoutCodes[label] === layout)
        return SafeText.singleLineText(name ?? layout, 128)
    }
    function matchesLayout(layout: string): bool {
        return root._codeOf(layout) === root._codeOf(root.layout)
    }
    function duplicateMark(configured, active: string): string {
        const base = code => code.replace(/\(.*$/, "")
        const code = root._codeOf(active)
        const same = (configured ?? []).map(l => root._codeOf(String(l))).filter(c => base(c) === base(code))
        const at = same.indexOf(code)
        return same.length > 1 && at >= 0 && at < 9 ? "₁₂₃₄₅₆₇₈₉"[at] : ""
    }
    function shortLabel(layout: string): string {
        if (Object.prototype.hasOwnProperty.call(root._layoutCodes, layout))
            return String(root._layoutCodes[layout]).replace(/\(.*$/, "").toUpperCase()
        const name = layout.toLowerCase()
        const labels = { english: "EN", latvian: "LV", russian: "RU", german: "DE", french: "FR", spanish: "ES" }
        for (const word in labels) if (name.indexOf(word) >= 0) return labels[word]
        return layout.slice(0, 2).toUpperCase()
    }
    function refreshCaps(): void {
        if (!root._wanted) return
        if (root._capsPath.length > 0) _caps.reload()
        else if (!_findCaps.running) _findCaps.running = true
    }
    function _capsReadFailed(): void {
        // clearing FileView's path while hidden is not a lost keyboard
        if (!root._wanted) return
        root._capsPath = ""
        root.capsLock = false
    }
    on_WantedChanged: {
        if (root._wanted) root.refreshCaps()
        else if (_findCaps.running) _findCaps.running = false
    }
    Component.onCompleted: root.refreshCaps()
    Connections {
        target: MenuState
        function onOpenChanged() {
            if (MenuState.open && !root._capsPath.length) root.refreshCaps()
        }
    }
    readonly property BoundedProcess _capsLookup: BoundedProcess {
        id: _findCaps
        timeoutMs: 2000
        command: ["bash", "-c", "for path in /sys/class/leds/*::capslock/brightness; do [ -r \"$path\" ] && { printf '%s\\n' \"$path\"; break; }; done; exit 0"]
        stdout: StdioCollector { id: _capsOut }
        onExited: code => {
            if (!root._wanted) return
            const path = _capsOut.text.trim()
            root._capsPath = _findCaps.completedSuccessfully(code)
                && /^\/sys\/class\/leds\/[^/]+::capslock\/brightness$/.test(path) ? path : ""
            root._capsFailures = root._capsPath.length > 0 ? 0 : Math.min(5, root._capsFailures + 1)
        }
    }
    // a keyboard can appear after login or vanish during a dock change; discovery resumes without opening the menu
    readonly property Timer _capsRetry: Timer {
        interval: Math.min(60000, 5000 * Math.pow(2, Math.max(0, root._capsFailures - 1)))
        running: root._wanted && root._capsPath.length === 0 && !_findCaps.running
        onTriggered: root.refreshCaps()
    }
    FileView {
        id: _caps
        path: root._wanted ? root._capsPath : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: root.capsLock = _caps.text().trim() === "1"
        onLoadFailed: root._capsReadFailed()
    }
    Timer {
        interval: 1000
        repeat: true
        running: root._wanted && root._capsPath.length > 0
        onTriggered: _caps.reload()
    }
}
