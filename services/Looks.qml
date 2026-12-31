pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

// whole appearances. A shipped look sets the bar's shape and surfaces and leaves the accent alone; a saved one holds
// every key below. They live in looks.json, so a reset or an import of settings.json never takes them along
Singleton {
    id: root

    readonly property int maxSaved: 7
    readonly property var _shapeKeys: ["barFloating", "barWidth", "barGap", "barHeight", "barRadius", "barOpacity",
        "surfaceBlur", "popupMatchBarOpacity", "outlineStrength", "barShadow", "barShadowStrength", "barBorderVisible",
        "barLineStrength", "baseTone", "matugenDepth", "neutralTint", "panelBackdrop",
        "panelStrength"]
    // how the shell looks, never which edge it sits on, what it shows or how large its text is
    readonly property var keys: root._shapeKeys.concat(["neutralTheme", "neutralAccentAuto", "neutralAccent",
        "matugenAccentRole", "matugenAccentBalance", "barAccentPills", "underlineGlow", "underlineIdleGlow",
        "underlineFullWidth", "glowStrength", "dotStyle", "barSeparatorMode", "barSpacing", "barCompact",
        "wsActiveMarker"])

    // each names only what differs from the defaults, so the first is whatever a fresh profile gets
    readonly property var shipped: [
        { name: "Silere", note: "The default", values: {} },
        { name: "Docked", note: "Full width, solid", values: { barFloating: false, barHeight: 32, barOpacity: 1, barLineStrength: 1,
            baseTone: "charcoal", matugenDepth: "deep" } },
        { name: "Glass", note: "Rounded, see-through", values: { barWidth: 0.8, barGap: 8, barHeight: 32, barRadius: 16, barOpacity: 0.58,
            popupMatchBarOpacity: true, barShadow: true, barLineStrength: 1, baseTone: "graphite", matugenDepth: "none" } },
        { name: "Sharp", note: "Square corners", values: { barWidth: 0.72, barRadius: 0, barOpacity: 0.94, outlineStrength: 1.4,
            barLineStrength: 2 } },
        { name: "Dotted", note: "Dots, tinted greys", values: { barOpacity: 1, outlineStrength: 1.2, baseTone: "charcoal", matugenDepth: "deep",
            neutralTint: 2.2, panelBackdrop: "dots" } }
    ].map(look => {
        const values = {}
        for (const k of root._shapeKeys) values[k] = look.values[k] ?? ShellSettings.defaultOf(k)
        return { name: look.name, note: look.note, values: values }
    })

    property var saved: []
    // what was on before the last look, unless it is one of these already: trying looks never costs a tuned one
    property var previous: null
    property string error: ""
    readonly property bool full: root.saved.length >= root.maxSaved

    function current(): var {
        const values = {}
        for (const k of root.keys) values[k] = ShellSettings[k]
        return values
    }

    // whether `values` already hold everything the look sets
    function holds(values, look): bool {
        if (!values || !look) return false
        for (const k in look) if (!ShellSettings.sameValue(values[k], look[k])) return false
        return true
    }

    function find(name: string): var {
        const want = name.trim().toLowerCase()
        return root.saved.find(l => l.name.toLowerCase() === want)
            ?? root.shipped.find(l => l.name.toLowerCase() === want)
            ?? (want === "previous" && root.previous ? { name: "Previous", values: root.previous } : null)
    }

    // the defaults, a look kept already, or a shipped one laid over either is what trying them out leaves behind
    function _worthKeeping(values): bool {
        const plain = {}
        for (const k of root.keys) plain[k] = ShellSettings.defaultOf(k)
        return ![plain, root.previous].concat(root.saved.map(l => l.values)).some(base => base !== null
            && (root.holds(values, base) || root.shipped.some(l => root.holds(values, Object.assign({}, base, l.values)))))
    }

    // before anything replaces the whole appearance: another look, or restoring the defaults
    function remember(): void {
        const now = root.current()
        if (!root._worthKeeping(now)) return
        root.previous = now
        _store.flush(false)
    }

    function apply(look): void {
        if (!look || !ShellSettings.ready || root.holds(root.current(), look.values)) return
        // read first: Previous is itself a look to go back to, and remembering replaces it
        const values = look.values
        root.remember()
        ShellSettings.applyValues(values)
    }

    function freeName(): string {
        for (let i = 1; ; i++) {
            const name = i === 1 ? "Mine" : "Mine " + i
            if (!root.find(name)) return name
        }
    }

    // the name it was saved under, or "" with the reason in error. A name in use takes the new values
    function save(name: string): string {
        const label = name.trim() || root.freeName()
        const at = root.saved.findIndex(l => l.name.toLowerCase() === label.toLowerCase())
        const refused = !ShellSettings.ready ? "Settings are still loading."
            : !_store.writeAllowed ? root.error || "looks.json cannot be written."
            : !/^[^\u0000-\u001F\u007F]{1,24}$/.test(label) ? "A look's name is 1 to 24 characters."
            : at < 0 && (root.find(label) || label.toLowerCase() === "previous") ? label + " is a look Silere keeps itself."
            : at < 0 && root.full ? "Only " + root.maxSaved + " looks can be saved. Remove one first." : ""
        root.error = refused
        if (refused.length > 0) return ""
        const look = { name: at < 0 ? label : root.saved[at].name, values: root.current() }
        root.saved = at < 0 ? root.saved.concat([look]) : root.saved.map((l, i) => i === at ? look : l)
        if (root.holds(root.previous, look.values)) root.previous = null
        _store.flush(false)
        return look.name
    }

    function remove(name: string): bool {
        const left = root.saved.filter(l => l.name.toLowerCase() !== name.trim().toLowerCase())
        if (left.length === root.saved.length || !_store.writeAllowed) return false
        root.saved = left
        root.error = ""
        _store.flush(false)
        return true
    }

    // a hand-edited or older file: only keys a look has, each checked as settings.json's are. A key it lacks stays as it is
    function _cleaned(raw): var {
        if (raw === null || Array.isArray(raw) || typeof raw !== "object") return null
        const values = {}
        for (const k of root.keys) {
            const c = k in raw ? ShellSettings.coerced(k, raw[k]) : { ok: false }
            if (c.ok) values[k] = c.value
        }
        return Object.keys(values).length > 0 ? values : null
    }

    function _read(raw: string): void {
        if (raw.trim() === _store.lastSavedText) return
        let file = null
        try { file = JSON.parse(raw.trim() || "{}") } catch (e) {}
        if (file === null || Array.isArray(file) || typeof file !== "object") {
            _store.writeAllowed = false
            root.error = "looks.json is not valid JSON, so it is left as it is."
            console.warn("silere-shell:", root.error)
            return
        }
        const looks = []
        for (const l of Array.isArray(file.looks) ? file.looks : []) {
            const name = String(l?.name ?? "").trim()
            const values = root._cleaned(l?.values ?? null)
            if (values && /^[^\u0000-\u001F\u007F]{1,24}$/.test(name) && looks.length < root.maxSaved
                    && !looks.some(o => o.name.toLowerCase() === name.toLowerCase())) looks.push({ name: name, values: values })
        }
        root.saved = looks
        root.previous = root._cleaned(file.previous ?? null)
        root.error = ""
        _store.lastSavedText = raw.trim()
        _store.writeAllowed = true
    }

    PersistedFile {
        id: _store
        path: ConfigStore.directory.length > 0 ? ConfigStore.directory + "/looks.json" : ""
        watchChanges: true
        writeAllowed: false
        serialize: () => JSON.stringify(Object.assign({ looks: root.saved },
            root.previous ? { previous: root.previous } : {}), null, 2)
        onLoaded: raw => root._read(raw)
        onLoadFailed: error => {
            _store.writeAllowed = error === FileViewError.FileNotFound
            root.error = _store.writeAllowed ? "" : "Could not read looks.json, so it is left as it is."
            if (_store.writeAllowed) { root.saved = []; root.previous = null }
        }
        onSaveFailed: root.error = "Could not save looks.json. Saved looks last until Silere restarts."
        onSaved: root.error = ""
    }
    // read before the first caller asks: `silere look` can be what builds this
    Component.onCompleted: _store.load()
}
