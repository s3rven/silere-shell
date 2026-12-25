.pragma library

// changed rows get a new object and list so bindings see them. Unchanged events keep
// the original list, avoiding a rebuild of every workspace and window consumer

// null when the focused workspace was on show already: focus coming back to a monitor switches nothing there
function focusedWorkspaceChangeOutput(previous, next) {
    const now = next.find(w => w && w.is_focused)
    if (!now || previous.some(w => w && w.id === now.id && (w.is_focused || w.is_active))) return null
    return now.output ?? ""
}

function workspacesWithActivated(src, id, focused) {
    let target = null
    for (let i = 0; i < src.length; i++)
        if (src[i] && src[i].id === id) { target = src[i]; break }
    // a late activation can name a workspace removed by the preceding snapshot
    if (!target) return { workspaces: src, output: "", shown: false }
    const output = target.output ?? ""
    let ws = src
    for (let i = 0; i < src.length; i++) {
        const w = src[i]
        if (!w) continue
        const activeChanged = (w.output ?? "") === output && !!w.is_active !== (w.id === id)
        const focusChanged = focused && !!w.is_focused !== (w.id === id)
        if (!activeChanged && !focusChanged) continue
        if (ws === src) ws = src.slice()
        const next = Object.assign({}, w)
        if (activeChanged) next.is_active = w.id === id
        if (focusChanged) next.is_focused = w.id === id
        ws[i] = next
    }
    return { workspaces: ws, output: output, shown: !target.is_active }
}

// a workspace's active window, which it keeps while a layer surface holds the keyboard and no window is focused
function workspacesWithActiveWindow(src, id, windowId) {
    for (let i = 0; i < src.length; i++) {
        if (!src[i] || src[i].id !== id) continue
        if ((src[i].active_window_id ?? null) === windowId) return src
        const ws = src.slice()
        ws[i] = Object.assign({}, src[i], { active_window_id: windowId })
        return ws
    }
    return src
}

// a workspace or a window row, by id: both carry is_urgent
function workspacesWithUrgency(src, id, urgent) {
    for (let i = 0; i < src.length; i++) {
        if (!src[i] || src[i].id !== id) continue
        if (!!src[i].is_urgent === urgent) return src
        const ws = src.slice()
        ws[i] = Object.assign({}, src[i], { is_urgent: urgent })
        return ws
    }
    return src
}

function indexOfWindow(current, id) {
    for (let i = 0; i < current.length; i++)
        if (current[i] && current[i].id === id) return i
    return -1
}

// a newly focused window unfocuses every other one in the same pass, so the model never reports two focused windows between events
function windowsWithUpsert(current, w) {
    const wins = current.slice()
    let found = false
    for (let i = 0; i < wins.length; i++) {
        if (wins[i] && wins[i].id === w.id) { wins[i] = w; found = true }
        else if (wins[i] && w.is_focused && wins[i].is_focused)
            wins[i] = Object.assign({}, wins[i], { is_focused: false })
    }
    if (!found) wins.push(w)
    return wins
}

// keep resize events out of the window list, which feeds workspace and title bindings
function windowTileSizes(current, changes) {
    if (!Array.isArray(changes)) return current
    let sizes = current
    for (const change of changes) {
        if (!Array.isArray(change) || !Number.isFinite(change[0])) continue
        const id = change[0]
        const tile = change[1]?.tile_size
        const previous = sizes[id]
        const valid = Array.isArray(tile) && Number.isFinite(tile[0]) && Number.isFinite(tile[1])
            && tile[0] > 0 && tile[1] > 0
        if (valid ? previous && previous[0] === tile[0] && previous[1] === tile[1] : previous === undefined)
            continue
        if (sizes === current) sizes = Object.assign(Object.create(null), current)
        if (valid) sizes[id] = [tile[0], tile[1]]
        else delete sizes[id]
    }
    return sizes
}

function fullscreenTile(tile, width, height) {
    // older niri snapshots can lack layout and Qt rounds the logical output dimensions to whole pixels
    return !tile || !(width > 0 && height > 0)
        || (Math.abs(tile[0] - width) <= 1 && Math.abs(tile[1] - height) <= 1)
}

function windowsWithout(current, id) {
    if (indexOfWindow(current, id) < 0) return current
    return current.filter(w => w && w.id !== id)
}

function windowsWithFocus(current, id) {
    let wins = current
    for (let i = 0; i < current.length; i++) {
        const w = current[i]
        if (!w || !!w.is_focused === (w.id === id)) continue
        if (wins === current) wins = current.slice()
        wins[i] = Object.assign({}, w, { is_focused: w.id === id })
    }
    return wins
}

function windowsWithFocusStamp(current, id, stamp) {
    const at = indexOfWindow(current, id)
    if (at < 0) return current
    const previous = current[at].focus_timestamp
    if (previous === stamp || (previous && stamp
            && previous.secs === stamp.secs && previous.nanos === stamp.nanos)) return current
    const wins = current.slice()
    wins[at] = Object.assign({}, current[at], { focus_timestamp: stamp })
    return wins
}
