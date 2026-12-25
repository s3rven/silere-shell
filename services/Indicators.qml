pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "Grapheme.js" as Grapheme

Singleton {
    id: root

    // `silere indicator` answers before the bar has drawn one
    readonly property bool armed: true
    readonly property int maxItems: 6
    // a script's own marks, set and cleared by the script
    property var items: []

    function set(name: string, glyph: string, text: string, warn = false, seconds = 0, click = [], progress = -1): string {
        const key = String(name ?? "")
        if (!/^[a-z0-9][a-z0-9-]{0,31}$/.test(key)) return "error: a name is up to 32 lowercase letters, digits and dashes"
        const mark = SafeText.singleLineText(glyph, 8)
        if (mark.length === 0) return "error: give a glyph to show"
        // the bar keeps one icon cell for it, so a word would run over its neighbours
        if (Grapheme.graphemeEnd(mark, 0) < mark.length) return "error: the glyph is one character; put words in the text"
        const item = { name: key, glyph: mark, label: SafeText.singleLineText(text, 32), warn: warn,
            until: seconds > 0 ? Date.now() + seconds * 1000 : 0, click: click, progress: Math.min(100, progress) }
        const at = root.items.findIndex(i => i.name === key)
        if (at < 0 && root.items.length >= root.maxItems) return "error: " + root.maxItems + " indicators at most; clear one first"
        const next = root.items.slice()
        if (at < 0) next.push(item)
        else next[at] = item
        root.items = next
        root._expire()
        return "ok"
    }

    function setClickable(name: string, glyph: string, text: string, warn: bool, seconds: int, command: string, progress = -1): string {
        const invalid = "error: give an indicator click program and arguments in an argv array of strings"
        let argv
        try { argv = JSON.parse(command)?.argv } catch (_) { return invalid }
        if (!Array.isArray(argv) || !argv[0] || argv.some(arg => typeof arg !== "string" || arg.includes("\u0000")))
            return invalid
        return root.set(name, glyph, text, warn, seconds, argv, progress)
    }

    function activate(name: string): void {
        const mark = root.items.find(i => i.name === name)
        if (mark?.click?.length > 0 && (mark.until === 0 || mark.until > Date.now()))
            Hooks.runAction(mark.click)
    }

    // a mark set for a time leaves by itself, so one whose script never clears it does not stay for good
    // the wait for the nearest mark, a day at most: a timer's interval is a 32-bit int, which 25 days overflow
    function expiryWait(items, now: real): int {
        const next = items.reduce((at, i) => i.until > 0 && (at === 0 || i.until < at) ? i.until : at, 0)
        return next > 0 ? Math.max(1, Math.min(next - now, 86400000)) : 0
    }
    function _expire(): void {
        const now = Date.now()
        const live = root.items.filter(i => !(i.until > 0 && i.until <= now))
        if (live.length < root.items.length) root.items = live
        const wait = root.expiryWait(live, now)
        _expiry.interval = Math.max(1, wait)
        if (wait > 0) _expiry.restart()
        else _expiry.stop()
    }
    Timer { id: _expiry; onTriggered: root._expire() }
    // a timer does not count the time asleep
    Connections { target: DateTime; function onWoke() { root._expire() } }

    function clear(name: string): string {
        const next = root.items.filter(i => i.name !== String(name ?? ""))
        if (next.length === root.items.length) return "error: no indicator named '" + SafeText.singleLineText(name, 32) + "'"
        root.items = next
        return "ok"
    }

    IpcHandler {
        target: "indicators"
        function set(name: string, glyph: string, text: string): string { return root.set(name, glyph, text) }
        function show(name: string, glyph: string, text: string, warn: bool, seconds: int): string {
            return root.set(name, glyph, text, warn, seconds)
        }
        function showClickable(name: string, glyph: string, text: string, warn: bool, seconds: int, command: string): string {
            return root.setClickable(name, glyph, text, warn, seconds, command)
        }
        // an empty command sets a mark with no click
        function showProgress(name: string, glyph: string, text: string, warn: bool, seconds: int, progress: int, command: string): string {
            return command.length > 0 ? root.setClickable(name, glyph, text, warn, seconds, command, progress)
                : root.set(name, glyph, text, warn, seconds, [], progress)
        }
        function clear(name: string): string { return root.clear(name) }
        function list(): string { return root.items.map(i => i.name + "\t" + i.glyph + "\t" + i.label).join("\n") }
    }
}
