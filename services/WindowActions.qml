pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    FileView {
        id: _pidStatFile
        blockLoading: true
        blockAllReads: true
        printErrors: false
    }

    property var _parentPidCache: ({})
    readonly property int _parentPidCacheTtlMs: 1500
    readonly property int _parentPidCacheLimit: 128

    function _clients(): var {
        if (Compositor.caps.lazyTitles) Compositor.refreshToplevels()
        return Compositor.toplevels || []
    }

    function _hereWorkspace(): var {
        const ws = Compositor.activeWorkspace(Compositor.focusedMonitor)
        return { ref: Compositor.focusedWorkspaceRef, name: ws ? String(ws.name ?? "") : "" }
    }

    // hyprland 0.57 gives every named workspace the same ref, so only the name tells two apart
    function _isHere(c, here): bool {
        return c.wsRef === here.ref && (here.ref > 0 || String(c.wsName ?? "") === here.name)
    }

    function _toPid(value): int {
        const p = Number(value)
        return isFinite(p) && p > 0 ? Math.floor(p) : -1
    }

    function _norm(value): string {
        let text = String(value || "").slice(0, 512).trim().toLowerCase()
        if (text.endsWith(".desktop")) text = text.slice(0, -8)
        return text
    }

    function _compact(value): string {
        return root._norm(value).replace(/[^a-z0-9]/g, "")
    }

    function _chooseSource(pool): var {
        return root._chooseMatchingSource(pool || [], function() { return true })
    }

    function _chooseMatchingSource(clients, matches, here = root._hereWorkspace()): var {
        let bestAny = null
        let bestElsewhere = null

        for (let i = 0; i < clients.length; i++) {
            const c = clients[i]
            if (!c || !c.ref || c.wsId === -1 || !matches(c)) continue

            const rank = c.focusRank ?? 9999
            if (!bestAny || rank < (bestAny.focusRank ?? 9999))
                bestAny = c
            if (!root._isHere(c, here) && (!bestElsewhere || rank < (bestElsewhere.focusRank ?? 9999)))
                bestElsewhere = c
        }

        return bestElsewhere || bestAny
    }

    function _pidMatches(clients, pid): var {
        const out = []
        for (let i = 0; i < clients.length; i++) {
            const c = clients[i]
            if (root._toPid(c.pid) === pid) out.push(c)
        }
        return out
    }

    function _readProcStat(pid): string {
        if (pid <= 1) return ""
        try {
            _pidStatFile.path = "/proc/" + pid + "/stat"
            _pidStatFile.reload()
            if (!_pidStatFile.waitForJob()) return ""
            return _pidStatFile.text()
        } catch (e) {
            return ""
        }
    }

    function _pruneParentPidCache(now): void {
        const cache = root._parentPidCache
        const keys = Object.keys(cache)
        for (let i = 0; i < keys.length; i++) {
            const item = cache[keys[i]]
            const age = item ? now - Number(item.time || 0) : -1
            if (!isFinite(age) || age < 0 || age > root._parentPidCacheTtlMs)
                delete cache[keys[i]]
        }

        const kept = Object.keys(cache)
        if (kept.length > root._parentPidCacheLimit)
            root._parentPidCache = ({})
    }

    function _parentPid(pid): int {
        const p = root._toPid(pid)
        if (p <= 1) return -1

        const now = Date.now()
        const key = String(p)
        const cached = root._parentPidCache[key]
        const age = cached ? now - Number(cached.time || 0) : -1
        if (cached && age >= 0 && age <= root._parentPidCacheTtlMs)
            return root._toPid(cached.value)

        const stat = root._readProcStat(p)
        const end = stat.lastIndexOf(")")
        let parent = -1
        if (end >= 0) {
            const parts = stat.slice(end + 1).trim().split(/\s+/)
            parent = parts.length >= 2 ? root._toPid(parts[1]) : -1
        }

        root._parentPidCache[key] = { value: parent, time: now }
        if (Object.keys(root._parentPidCache).length > root._parentPidCacheLimit)
            root._pruneParentPidCache(now)
        return parent
    }

    function _senderPid(notification): int {
        const keys = ["sender-pid", "sender_pid", "senderPid", "process-id", "process_id", "pid"]
        for (let i = 0; i < keys.length; i++) {
            const pid = root._toPid(notification?.hints?.[keys[i]])
            if (pid > 0) return pid
        }
        return -1
    }

    function _pidPool(clients, pid, followParents: bool): var {
        let p = root._toPid(pid)
        const seen = ({})

        for (let depth = 0; p > 1 && depth < 6 && !seen[p]; depth++) {
            seen[p] = true

            const pool = root._pidMatches(clients, p)
            if (pool.length > 0) return pool

            // arrival-time effects must not wait on /proc; name matching still applies
            if (!followParents) break
            p = root._parentPid(p)
        }

        return []
    }

    function _classMatches(c, hint): bool {
        const h = root._norm(hint)
        if (h.length === 0) return false

        const cls  = root._norm(c.cls)
        const init = root._norm(c.initialClass)
        const hc   = root._compact(h)

        return cls === h || init === h
            || (hc.length > 0 && (root._compact(cls) === hc || root._compact(init) === hc))
    }

    function _appMatches(c, appName): bool {
        const app = root._compact(appName)
        if (app.length === 0) return false

        const cls  = root._compact(c.cls)
        const init = root._compact(c.initialClass)

        // a vendor word in front of the class ("Google Chrome" for chrome) needs a class longer than a common word:
        // "Claude Code", sent from kitty, took VS Code's "code" and turned away kitty raising its own window
        return cls === app || init === app
            || (app.length > 2 && cls.length > 2 && (cls.endsWith(app) || (cls.length > 4 && app.endsWith(cls))))
            || (app.length > 2 && init.length > 2 && (init.endsWith(app) || (init.length > 4 && app.endsWith(init))))
    }

    readonly property var _browserClasses: [
        "firefox", "librewolf", "zen", "waterfox",
        "chrome", "chromium", "brave", "edge", "opera", "vivaldi", "thorium"
    ]

    function _hasBrowserToken(value, browser): bool {
        return root._norm(value).split(/[.\s_-]+/).indexOf(browser) >= 0
    }

    function _resolveByDesktopEntry(clients, name, lookup): var {
        const identity = root._norm(name)
        if (identity.length === 0) return null
        // the optional lookup keeps this matching layer probeable without loading a desktop database; production callers continue to use the shared resolver
        return root._chooseSource(root._entryPool(clients,
            lookup ? lookup(identity) : DesktopEntries.heuristicLookup(identity)))
    }

    function _entryPool(clients, de): var {
        for (const hint of [de?.startupClass, de?.id]) {
            const pool = hint ? clients.filter(c => root._classMatches(c, String(hint))) : []
            if (pool.length > 0) return pool
        }
        return []
    }

    // every window a notification can have come from, by the first rule that names one
    function _sourcePool(notification, followPidParents: bool, clients, lookup): var {
        const pid = root._pidPool(clients, root._senderPid(notification), followPidParents)
        if (pid.length > 0) return pid

        const desktopId = String(notification.desktopEntry || notification.hints?.["desktop-entry"] || "")
            .slice(0, 512).trim().replace(/\.desktop$/i, "")
        if (desktopId.length > 0) {
            const direct = clients.filter(c => root._classMatches(c, desktopId))
            if (direct.length > 0) return direct
            const byLauncher = root._entryPool(clients, lookup ? lookup(desktopId) : DesktopEntries.byId(desktopId))
            if (byLauncher.length > 0) return byLauncher
        }

        const appName = root._norm(notification.appName)
        if (appName.length === 0) return []
        for (const matches of [c => root._classMatches(c, appName), c => root._appMatches(c, appName)]) {
            const pool = clients.filter(matches)
            if (pool.length > 0) return pool
        }
        return root._entryPool(clients, DesktopEntries.heuristicLookup(appName))
    }

    // a chat, a terminal session or a tab names its notification as its window is titled, which tells apart the windows of
    // one app and finds the terminal of a program that sends under its own name. Only when a single title carries it
    function _titledSource(pool, clients, summary): var {
        const name = SafeText.singleLineText(String(summary ?? ""), 200).toLowerCase()
        if (name.length < (pool.length > 0 ? 3 : 8)) return null
        const named = (pool.length > 0 ? pool : clients).filter(c => String(c.title ?? "").toLowerCase().includes(name))
        return named.length === 1 ? named[0] : null
    }

    // sure: the one window it can be, or one of several that share a workspace; null when it could be any of them
    function _matchNotificationClient(notification, followPidParents: bool, clients, lookup, sure = false): var {
        if (!notification) return null
        const usable = (clients ?? root._clients()).filter(c => c && c.ref && c.wsId !== -1)
        if (usable.length === 0) return null
        const pool = root._sourcePool(notification, followPidParents, usable, lookup)
        const titled = pool.length === 1 ? pool[0] : root._titledSource(pool, usable, notification.summary)
        if (titled) return titled
        if (sure && pool.some(c => c.wsRef !== pool[0].wsRef || (c.wsName ?? "") !== (pool[0].wsName ?? ""))) return null
        return root._chooseSource(pool)
    }

    // the window found on arrival, else the likeliest one now
    function _sourceNow(notification): var {
        return (notification ? NotificationSources.windowOf(notification.id ?? -1) : null)
            ?? root._matchNotificationClient(notification, true)
    }

    function focusNotificationSource(notification): void {
        const c = root._sourceNow(notification)
        if (c) Compositor.focusToplevel(c)
    }

    // an app that raises its own window from its default action (kitty requests its own
    // activation token) knows which of its windows spoke; the match only knows the app, so
    // with several windows it can land on the wrong one after the app got it right
    function focusIsSourceApp(c, toplevels): bool {
        if (!c) return false
        const list = toplevels || []
        for (let i = 0; i < list.length; i++) {
            const t = list[i]
            if (!t || !t.focused) continue
            return root.sameApp(c, t)
        }
        return false
    }
    // a pid alone is not one app: on niri every X11 window reports xwayland-satellite's, so two X11 apps matched
    // and a click on one's notification raised nothing while the other had focus
    function sameApp(a, b): bool {
        if (!a || !b) return false
        const classesAgree = !a.cls || !b.cls || a.cls === b.cls
        return (a.pid > 0 && b.pid === a.pid && classesAgree) || (!!a.cls && b.cls === a.cls)
    }

    property var _pendingSource: null
    // only the default action stands for "show me the app": a button's click follows a raise and never guesses a window
    property bool _guessSource: false
    property var _urgentAtClick: []
    property string _focusAtClick: ""

    function _focusKey(): string {
        const here = root._hereWorkspace()
        // an empty workspace has no toplevel, and a named workspace may share another workspace's numeric ref
        return JSON.stringify([Compositor.activeToplevel?.ref ?? null, Compositor.focusedMonitor,
            here.ref, here.ref < 0 ? here.name : ""])
    }

    function _fallbackSource(source, clients, focusBefore: string, focusNow: string): var {
        if (!source || focusBefore !== focusNow || root.focusIsSourceApp(source, clients)) return null
        // resolve the saved handle again so a move or close while the action ran cannot focus stale data
        return (clients || []).find(c => c && c.wsId !== -1 && c.ref === source.ref
            && c.pid === source.pid && c.cls === source.cls) ?? null
    }

    readonly property Timer _sourceFallback: Timer {
        interval: 250
        onTriggered: {
            const source = root._pendingSource
            root._pendingSource = null
            if (!root._guessSource) return
            const c = root._fallbackSource(source, Compositor.toplevels, root._focusAtClick, root._focusKey())
            if (c) Compositor.focusToplevel(c)
        }
    }

    // hyprland marks a window urgent when its app asks to be raised and may not take focus: the exact window, even when nothing matched
    function raisedSource(toplevels, urgentRefs, before, source): var {
        const list = toplevels || []
        for (let i = 0; i < list.length; i++) {
            const t = list[i]
            if (!t || urgentRefs.indexOf(t.ref) < 0 || before.indexOf(t.ref) >= 0) continue
            // with the sender's app known, a window of another app pinging in the same quarter second is not it
            if (source && !root.sameApp(source, t)) continue
            return t
        }
        return null
    }
    Connections {
        target: Compositor
        enabled: root._sourceFallback.running
        function onUrgentRefsChanged() {
            if (root._focusAtClick !== root._focusKey()) return
            const t = root.raisedSource(Compositor.toplevels, Compositor.urgentRefs, root._urgentAtClick, root._pendingSource)
            if (!t) return
            root._sourceFallback.stop()
            root._pendingSource = null
            Compositor.focusToplevel(t)
        }
    }

    function _watchRaise(source, guess: bool): void {
        root._pendingSource = source
        root._guessSource = guess
        root._urgentAtClick = Compositor.urgentRefs
        root._focusAtClick = root._focusKey()
        root._sourceFallback.restart()
    }

    // a button's click too: with the sender known, another app's window turning urgent in the same quarter second took the focus
    function followRaise(notification): void {
        root._watchRaise(root._sourceNow(notification), false)
    }

    function focusNotificationSourceAfterAction(notification): void {
        root._watchRaise(root._sourceNow(notification), true)
    }

    // the window a notification came from, when nothing about it is a guess
    function certainSource(notification): var {
        return root._matchNotificationClient(notification, true, undefined, undefined, true)
    }

    // niri numbers workspaces per output, so a workspace id alone names one on every monitor
    function notificationSource(notification): var {
        const c = root._matchNotificationClient(notification, false)
        return c ? { wsId: c.wsId ?? -1, output: String(c.output ?? "") } : null
    }

    function likelySource(notification): var { return root._matchNotificationClient(notification, false) }

    // a class names the player's own window and a title only mentions it: a browser tab titled "Spotify", used
    // more recently, took the media card's click from the Spotify app. A player that can raise itself skips titles
    function mediaPlayerSource(clients, playerName: string, songTitle: string, here = root._hereWorkspace(), titles = true): var {
        const name   = String(playerName || "").toLowerCase()
        const norm   = (s) => String(s || "").toLowerCase()
        const browserName = root.isBrowser(name)
        const pick = matches => root._chooseMatchingSource(clients, matches, here)

        const own = c => browserName
            ? root._browserClasses.some(b => root._hasBrowserToken(name, b)
                && (root._hasBrowserToken(c.cls, b)
                    || root._hasBrowserToken(c.initialClass, b)))
            : norm(c.cls).includes(name) || norm(c.initialClass).includes(name)
        const track = String(songTitle || "").toLowerCase()

        // of a browser's several windows, the one whose title carries the track is the one playing
        let best = browserName && track.length > 4
            ? pick(c => own(c) && norm(c.title).includes(track)) : null
        if (!best && name.length > 0) best = pick(own)

        if (!best && titles && name.length > 0 && !browserName)
            best = pick(c => norm(c.title).includes(name))

        if (!best && browserName)
            best = pick(c =>
                root._browserClasses.some(b =>
                    root._hasBrowserToken(c.cls, b)
                    || root._hasBrowserToken(c.initialClass, b)))

        if (!best && titles && track.length > 4)
            best = pick(c => norm(c.title).includes(track))
        return best
    }

    function isBrowser(playerName: string): bool {
        const name = String(playerName || "").toLowerCase()
        return root._browserClasses.some(b => root._hasBrowserToken(name, b))
    }

    function focusMediaPlayer(playerName: string, songTitle: string, titles: bool): bool {
        const clients = root._clients()
        if (clients.length === 0) return false
        const best = root.mediaPlayerSource(clients, playerName, songTitle, root._hereWorkspace(), titles)
        if (best) Compositor.focusToplevel(best)
        return !!best
    }

    function focusTrayItem(id: string, title: string, tooltip: string): bool {
        const clients = root._clients()
        if (clients.length === 0) return false

        const hints = [id, title, tooltip].filter(s => s && String(s).length > 0)
        let best = null

        for (let i = 0; i < hints.length && !best; i++)
            best = root._chooseMatchingSource(clients, c =>
                root._classMatches(c, hints[i]) || root._appMatches(c, hints[i]))

        for (let i = 0; i < hints.length && !best; i++)
            best = root._resolveByDesktopEntry(clients, hints[i])

        if (best) {
            Compositor.focusToplevel(best)
            return true
        }
        return false
    }
}
