.pragma library

function _copy(input) {
    return JSON.parse(JSON.stringify(input || {}))
}

// every renamed setting, with the schema that moved it. migrate() carries a file's value across at that step, and
// silere get/set/toggle keep answering the old name through 2.x (docs/scripting.md). A key a release drops sits here
// too, or ci-lint fails: without a row a settings file loses that value at its next save. One that went with its
// feature has no key: its value is left behind without a warning
const legacy = [
    { old: "windowTitleCenterGap", key: "barCenterInGap", v: 1 },
    { old: "settingsNavPinned", key: "", v: 10 }
]

// the name a setting goes by now, following renames of renames; "" when it was never renamed. Case-blind, as typed
function currentName(name) {
    let now = ""
    for (let hops = 0; hops < legacy.length; hops++) {
        const fold = String(now || name).toLowerCase()
        const row = legacy.find(r => r.old.toLowerCase() === fold)
        if (!row) break
        now = row.key
    }
    return now
}

function _renamed(input, version) {
    const out = _copy(input)
    for (const row of legacy) {
        if (row.v !== version || out[row.old] === undefined) continue
        if (row.key && out[row.key] === undefined) out[row.key] = out[row.old]
        delete out[row.old]
    }
    return out
}

function _v0ToV1(input) {
    const out = _copy(input)

    // the two legacy booleans now represent one remembered underline mode
    if (out.underlineGlow === true && out.barBorderVisible === true)
        out.barBorderVisible = false
    if (out.underlineGlow === true) out.underlineLastStyle = "glow"
    else if (out.barBorderVisible === true) out.underlineLastStyle = "static"

    // barCornerStyle folded into the numeric radius, where zero is flat
    if (out.barCornerStyle === "flat") out.barRadius = 0
    delete out.barCornerStyle
    return out
}

// nothing to convert. The number is the change: 1.4 keeps what it cannot read only from a
// file marked newer than itself, so without this a rollback drops 1.5's settings and clamps its UI scale
function _v1ToV2(input) {
    return _copy(input)
}

// the same mark for 1.6: its file holds monitor identities and the bar's weather switch, which 1.6 cannot read
function _v2ToV3(input) {
    return _copy(input)
}

// the same mark for 1.7: its file holds the pause on headphone loss and the weather unit, which 1.7 cannot read
function _v3ToV4(input) {
    return _copy(input)
}

// the same mark for 1.8: its file holds the system monitor's rings, which 1.8 cannot read
function _v4ToV5(input) {
    return _copy(input)
}

// the tray is on by default from 1.11: someone coming from waybar has apps closed to it and no other way back.
// A file written before saved no tray key when it was off, so pin that off rather than show a tray nobody chose
function _v5ToV6(input) {
    const out = _copy(input)
    if (out.trayWidget === undefined) out.trayWidget = false
    return out
}

// from 1.11 a new profile starts with the bar the README shows: floating at two thirds of the screen, outlined, with
// the system monitor's rings (its shadow stays a choice: it costs 8 MB). A file written before saved none of these
// while they were at their old defaults, so each is pinned there: nobody's bar moves on an update
const _v6Look = { barFloating: false, barWidth: 0.9, barGap: 4, barHeight: 36, barRadius: 14, barBorderVisible: false,
    barLineStrength: 1.0, barShowSystem: false, systemShowTemp: false, systemRings: false }
function _v6ToV7(input) {
    const out = _copy(input)
    for (const key in _v6Look) if (out[key] === undefined) out[key] = _v6Look[key]
    return out
}

// the same mark for 1.12: its file holds the workspace preview's switch, which 1.12 cannot read
function _v7ToV8(input) {
    return _copy(input)
}

// the same mark for 1.13: its file holds the apps that come through Do Not Disturb, which 1.13 cannot read
function _v8ToV9(input) {
    return _copy(input)
}

// 1.14 knew the settings list's folding groups, which went with settingsNavPinned (the legacy table drops its value)
function _v9ToV10(input) {
    return _copy(input)
}

// the same mark for 1.15, which cannot read the panels' pattern, the greys' tint and the record
function _v10ToV11(input) {
    return _copy(input)
}

const registry = [
    { from: 0, to: 1, apply: _v0ToV1 },
    { from: 1, to: 2, apply: _v1ToV2 },
    { from: 2, to: 3, apply: _v2ToV3 },
    { from: 3, to: 4, apply: _v3ToV4 },
    { from: 4, to: 5, apply: _v4ToV5 },
    { from: 5, to: 6, apply: _v5ToV6 },
    { from: 6, to: 7, apply: _v6ToV7 },
    { from: 7, to: 8, apply: _v7ToV8 },
    { from: 8, to: 9, apply: _v8ToV9 },
    { from: 9, to: 10, apply: _v9ToV10 },
    { from: 10, to: 11, apply: _v10ToV11 }
]

function migrate(input, fromVersion, targetVersion) {
    let value = _copy(input)
    let version = Math.max(0, Math.floor(Number(fromVersion) || 0))
    const target = Math.max(version, Math.floor(Number(targetVersion) || 0))
    const applied = []
    while (version < target) {
        let step = null
        for (let i = 0; i < registry.length; i++) {
            if (registry[i].from === version) {
                step = registry[i]
                break
            }
        }
        if (!step || step.to !== version + 1)
            throw new Error("no settings migration from v" + version)
        value = step.apply(_renamed(value, step.to))
        version = step.to
        value.__version = version
        applied.push(version)
    }
    return { value: value, version: version, applied: applied }
}
