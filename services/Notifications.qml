pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../config"
import "NotificationHistory.js" as NotificationHistory
import "NotificationText.js" as NotificationText

Singleton {
    id: root

    property var surfaceScreen: null
    property var list: []
    readonly property bool dnd: ShellSettings.dnd
    // held back and not yet seen; only opening History clears it. A fullscreen game covers the bar for the whole silence,
    // so a count that ended with the silence was never seen at all
    property alias missedCount: _persist.missedCount
    // what the bell and Home claim: a missed one that History's retention has since let go is not there to see
    readonly property int missedShown: Math.min(root.missedCount, root.historyCount)
    // these maps are restored from persisted JSON. Keep their prototype empty so a malformed key cannot change object behaviour between reloads
    property var _seen:  Object.create(null)
    property var _times: Object.create(null)
    property var _updateTimes: Object.create(null)
    property bool _persistentReady: false
    readonly property int _historyCapacity: {
        const schema = ShellSettings.schemaFor("notifHistoryLimit")
        return NotificationHistory.capacityFor(ShellSettings.notifHistoryLimit,
            schema ? schema.max : 0, ShellSettings.ready)
    }
    readonly property int _maxIdentityChars: 512
    readonly property int maxSummaryChars: 2048
    readonly property int maxBodyChars: 16384
    readonly property int _maxSourceChars: IconResolver.maxSourceChars
    readonly property int activeCount: Array.isArray(list) ? list.length : 0

    // reassigning a var array resets the view — every delegate rebuilt, scroll to top, expanded card collapsed
    ListModel { id: _history }
    readonly property alias historyModel: _history
    readonly property int historyCount: _history.count
    readonly property bool hasHistory: _history.count > 0
    // at capacity a new notification inserts and trims in one go, so count alone holds
    // still while the contents move. Anything deriving rows from history must watch this
    property int historyRevision: 0
    onHistoryRevisionChanged: if (ShellSettings.notifHistoryDays > 0)
        Qt.callLater(root._syncHistoryRetention)

    function _entryExpired(time: real, now: real): bool {
        return NotificationHistory.expiredAt(time, ShellSettings.notifHistoryDays, now, ShellSettings.ready)
    }

    function _expireHistory(now: real): int {
        const days = ShellSettings.notifHistoryDays
        if (!ShellSettings.ready || days <= 0 || !isFinite(now)) return 0
        const dropped = []
        // a normally ordered history expires in one trailing run. Handle unsorted
        // restored rows too, keeping retained delegates and active popups intact
        let end = _history.count - 1
        while (end >= 0) {
            if (!NotificationHistory.expiredAt(_history.get(end).time, days, now, true)) {
                end--
                continue
            }
            let start = end
            while (start > 0 && NotificationHistory.expiredAt(_history.get(start - 1).time, days, now, true)) start--
            for (let i = start; i <= end; i++) dropped.push(String(_history.get(i).id))
            _history.remove(start, end - start + 1)
            end = start - 1
        }
        if (dropped.length > 0) {
            root.historyRevision++
            root._forgetTrimmed(dropped)
            root._saveHistory()
        }
        return dropped.length
    }

    function _historyExpiryDelay(now: real): int {
        const days = ShellSettings.notifHistoryDays
        if (!ShellSettings.ready || days <= 0 || !isFinite(now)) return 0
        const times = []
        for (let i = 0; i < _history.count; i++) times.push(_history.get(i).time)
        return NotificationHistory.expiryDelay(times, days, now)
    }

    function _syncHistoryRetention(): void {
        const now = Date.now()
        root._expireHistory(now)
        const delay = root._historyExpiryDelay(now)
        if (delay <= 0) {
            root._historyExpiryTimer.stop()
            return
        }
        root._historyExpiryTimer.interval = delay
        root._historyExpiryTimer.restart()
    }

    readonly property Timer _historyExpiryTimer: Timer {
        onTriggered: root._syncHistoryRetention()
    }

    Connections {
        target: MenuState
        function onRecentActiveChanged() {
            if (!MenuState.recentActive) return
            root._syncHistoryRetention()
            root.missedCount = 0
            root.newRows = root.newRows.concat(root.missedRows)
            root.missedRows = []
        }
        // the expiry timer runs no time in suspend: after a weekend asleep the rail's count held expired rows
        function onOpenChanged() {
            if (MenuState.open) root._syncHistoryRetention()
            else if (root.newRows.length > 0) root.newRows = []
        }
    }
    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (!Idle.isIdle) root._syncHistoryRetention()
            else Qt.callLater(() => root._retireAtIdle(Idle.isIdle))
        }
    }
    // each timed card files itself at the idle edge; one behind the more chip loaded as they went, once the edge had
    // passed it by, and waited out the whole absence over newer ones filed. Whatever timed card is left goes too, and
    // counts as missed if it came after the last input, as a card does at the edge (unseenAtIdle)
    function _retireAtIdle(idle: bool): void {
        if (!idle) return
        root._retireActive(e => {
            const n = e ? e.notification : null
            return !n || (root.urgencyOf(n) === NotificationUrgency.Critical ? !(n.expireTimeout > 0) : n.expireTimeout === 0)
        }, e => Date.now() - (root._times[e.id] ?? e.time ?? 0) < Idle.idleSeconds * 1000)
    }

    // history is newest-first, so first-seen order is recency order: the app that spoke
    // last leads the rail. Rebuilt on revision, not count, for the reason above
    readonly property var historyApps: {
        void root.historyRevision
        const order = []
        const byName = Object.create(null)
        for (let i = 0; i < _history.count; i++) {
            const e = _history.get(i)
            if (!e) continue
            const key = root.appKey(e.appName)
            let row = byName[key]
            if (!row) {
                row = { appName: key, count: 0,
                        appIcon: e.appIcon ?? "", desktopEntry: e.desktopEntry ?? "" }
                byName[key] = row
                order.push(row)
            }
            row.count++
        }
        return order
    }

    // a silenced notification is missed unless its row lands on the History page in front of you;
    // one history does not keep is missed only when it is transient and leaves no trace at all
    // a card that came while you were away and was filed at idle, unread
    function noteMissedAway(id: int): void {
        if (!MenuState.recentActive) root._noteMissedCard(id)
    }
    // a conversation's card stands for each message folded into it since the last input
    function _noteMissedCard(id: int): void {
        const left = Date.now() - (Idle.isIdle ? Idle.idleSeconds : Idle.quietSeconds) * 1000
        for (const row of root.threadFor(id)?.rows ?? []) if (row.time > left) root._noteMissed(row.id)
        root._noteMissed(id)
    }

    // which ones were missed, by id: only this session's rows have one of their own. Opening History makes them the new
    // ones, which keep their dot until the menu closes
    property var missedRows: []
    property var newRows: []
    function isNew(entry): bool { return entry.sessionCurrent === true && root.newRows.indexOf(entry.id) >= 0 }
    function _noteMissed(id: int): void {
        root.missedCount++
        root.missedRows = root.missedRows.filter(row => row !== id).concat([id]).slice(-200)
    }
    function forgetMissed(id: int): bool {
        if (root.missedRows.indexOf(id) < 0) return false
        root.missedRows = root.missedRows.filter(row => row !== id)
        root.missedCount = Math.max(0, root.missedCount - 1)
        return true
    }
    // "Mail 3 · Chat 1", the app that spoke last first
    readonly property string missedApps: {
        void root.historyRevision
        const names = []
        for (let i = 0; i < _history.count && root.missedRows.length > 0; i++) {
            const e = _history.get(i)
            if (e.sessionCurrent && root.missedRows.indexOf(e.id) >= 0) names.push(root.appKey(e.appName))
        }
        return root.countedApps(names)
    }
    function countedApps(names): string {
        const apps = names.filter((name, i) => name.length > 0 && names.indexOf(name) === i)
        const parts = apps.slice(0, 2).map(app => SafeText.singleLineText(root.appLabel(app), 24) + " " + names.filter(n => n === app).length)
        return parts.concat(apps.length > 2 ? ["+" + (apps.length - 2)] : []).join(" · ")
    }

    function missedOnArrival(archived: bool, isTransient: bool, appName): bool {
        if (!archived) return isTransient
        if (!MenuState.recentActive) return true
        const filter = MenuState.recentFilter
        return filter.length > 0 && filter !== root.appKey(appName)
    }

    function appKey(name): string { return NotificationHistory.appKey(root.identityText(name)) }
    // the name a notification goes by: the one it sent, or for one that sent none (a Flatpak app through the desktop
    // portal names only its desktop entry) that entry's name, so it is not filed and muted with every other nameless one
    function senderName(notification): string {
        const sent = root.identityText(notification?.appName ?? "")
        if (sent.length > 0) return sent
        const id = root.identityText(notification?.desktopEntry ?? "")
        const entry = id.length > 0 ? IconResolver.appEntry(id) : null
        return entry ? root.identityText(entry.name) : id
    }
    // Chromium and the browsers built on it write the site into the body, then a blank line, unless the server takes
    // it as this hint; the card shows it after the app's name. KDE Connect gives the phone here, and once the server takes
    // the other hint too, the phone's app there and the chat as the title: without it every chat was titled WhatsApp
    function webOrigin(notification): string {
        return ["x-kde-display-appname", "x-kde-origin-name"].map(hint =>
            root.identityText(root.plainText(notification?.hints?.[hint] ?? "", 256))).filter(part => part.length > 0).join(" · ")
    }
    function urgencyOf(notification): int {
        const urgency = notification?.urgency ?? NotificationUrgency.Normal
        // chromium marks a web reminder critical to keep it on screen; the zero timeout already does that here
        return urgency === NotificationUrgency.Critical && notification.expireTimeout === 0
            && root.webOrigin(notification).length > 0 ? NotificationUrgency.Normal : urgency
    }
    // the Settings button such a browser adds to every web notification, which opens its own settings page
    function isWebSettingsAction(notification, action): bool {
        return action?.identifier === "settings" && root.webOrigin(notification).length > 0
    }
    function identityText(value): string {
        return SafeText.singleLineText(value, root._maxIdentityChars)
    }

    // display only: Electron apps send their package name ("discord"), the launcher shows "Discord";
    // only the case may change, so the rail, filter, search and mutes still key on the name sent
    function caseOnlyLabel(sent: string, entryName: string): string {
        return sent === sent.toLowerCase() && entryName.toLowerCase() === sent ? entryName : sent
    }
    // kitty titles a finished command's alert with its own name, which the caption already says: the message leads
    function shownSummary(summary, body, sender): string {
        const text = String(summary || "").trim()
        const repeats = text.toLowerCase() === String(sender || "").trim().toLowerCase()
        return repeats && String(body || "").trim().length > 0 ? "" : text
    }
    function appLabel(name): string {
        void root.entriesTick
        const sent = root.identityText(name).trim()
        // some apps send their id (io.github.someone.Mail) where their name belongs
        const id = /^[a-z][\w-]*(\.[\w-]+){2,}$/i.test(sent)
        if (sent.length === 0 || (!id && sent !== sent.toLowerCase())) return sent
        const entry = id ? DesktopEntries.byId(sent) : DesktopEntries.heuristicLookup(sent)
        const listed = entry ? root.identityText(entry.name).trim() : ""
        return id ? listed || sent : root.caseOnlyLabel(sent, listed)
    }

    // roles are fixed by the first insert, so every entry (incl. one revived from JSON) needs the full shape
    function _normalizeEntry(e, storedText): var {
        if (!e || typeof e !== "object") return null
        const rawId = Number(e.id ?? -1)
        const rawUrgency = Number(e.urgency ?? 1)
        const rawTime = Number(e.time ?? 0)
        return {
            id:           isFinite(rawId) && rawId >= -1 && rawId <= 2147483647
                ? Math.trunc(rawId) : -1,
            appName:      root.identityText(e.appName),
            appIcon:      SafeText.boundedText(e.appIcon, root._maxSourceChars),
            desktopEntry: root.identityText(e.desktopEntry),
            webOrigin:    root.identityText(e.webOrigin),
            summary:      storedText === true ? root._boundedPlainText(e.summary, root.maxSummaryChars)
                : root.plainText(e.summary, root.maxSummaryChars),
            body:         storedText === true ? root._boundedPlainText(e.body, root.maxBodyChars)
                : root.plainText(e.body, root.maxBodyChars),
            urgency:      isFinite(rawUrgency)
                ? Math.max(0, Math.min(2, Math.round(rawUrgency))) : 1,
            time:         isFinite(rawTime) && rawTime >= 0 && rawTime <= 8.64e15
                ? rawTime : 0,
            // coalesces replaces_id within one server lifetime; never persisted
            sessionCurrent: e.sessionCurrent === true,
            stackTag:     e.sessionCurrent === true ? SafeText.boundedText(e.stackTag ?? "", root._maxIdentityChars) : ""
        }
    }

    function _trimHistory(): void {
        if (_history.count <= root._historyCapacity) return
        // expired rows must give way before per-app balancing considers any retained rows
        root._expireHistory(Date.now())
        if (_history.count <= root._historyCapacity) return
        const apps = []
        for (let i = 0; i < _history.count; i++) apps.push(_history.get(i).appName)
        const drop = NotificationHistory.evictions(apps, root._historyCapacity)
        const dropped = []
        for (const i of drop) {
            const id = _history.get(i).id
            if (id !== undefined) dropped.push(String(id))
        }
        // neighbouring rows go in one edit, so a lowered limit on one app's rows is still one pass for the views
        for (let k = 0; k < drop.length;) {
            let start = drop[k]
            let n = 1
            while (k + n < drop.length && drop[k + n] === start - 1) { start--; n++ }
            _history.remove(start, n)
            k += n
        }
        root.historyRevision++
        root._forgetTrimmed(dropped)
    }

    // clearing or restoring history leaves these maps whole; drop entries that belong to neither history nor a notification still owned by the server
    function _pruneOrphanState(): void {
        // a hot reload hands kept notifications back only once the server is live
        if (!root._serverSettled) return
        const keep = Object.create(null)
        for (let i = 0; i < _history.count; i++) keep[String(_history.get(i).id)] = true
        const stale = Object.create(null)
        const maps = [root._seen, root._times, root._updateTimes]
        for (let m = 0; m < maps.length; m++)
            for (const key in maps[m]) if (keep[key] !== true) stale[key] = true
        root._forgetTrimmed(Object.keys(stale))
    }

    // history is capped but these maps were not: an id that rolled off kept its seen
    // flag and timestamps for the life of the process, and every arrival re-serialized them
    function _forgetTrimmed(keys): void {
        if (keys.length === 0) return
        const live = Object.create(null)
        for (let i = 0; i < root.list.length; i++) live[String(root.list[i].id)] = true
        root._dropState(keys.filter(key => live[key] !== true))
    }

    // each per-id map is replaced, never mutated, and only when it held one of the keys
    function _dropState(keys): void {
        const seen = NotificationHistory.withoutKeys(root._seen, keys)
        if (seen) root._seen = seen
        const times = NotificationHistory.withoutKeys(root._times, keys)
        if (times) root._times = times
        const updates = NotificationHistory.withoutKeys(root._updateTimes, keys)
        if (updates) root._updateTimes = updates
        const threads = NotificationHistory.withoutKeys(root._threads, keys)
        if (threads) root._threads = threads
    }

    // by arrival, not by close: the popup stack shows the newest first, so a burst closes newest first
    function _prependHistory(entry): void {
        const e = root._normalizeEntry(entry)
        const now = Date.now()
        if (!e || root._entryExpired(e.time, now)) return
        // a row dated after now came from a clock that went back; walking past it buries the new arrival
        let at = 0
        while (at < _history.count && _history.get(at).time > e.time && _history.get(at).time <= now) at++
        // repeats take one row; two sites sending the same message still get their own rows
        const same = r => r.appName === e.appName && r.desktopEntry === e.desktopEntry
            && r.webOrigin === e.webOrigin && r.urgency === e.urgency && r.summary === e.summary && r.body === e.body
        if (at > 0 && same(_history.get(at - 1))) return
        if (at < _history.count && same(_history.get(at))) {
            const repeated = String(_history.get(at).id)
            _history.remove(at)
            if (repeated !== String(e.id)) root._forgetTrimmed([repeated])
        }
        _history.insert(at, e)
        // a full history trims in the same turn, and that trim is the insert's one revision: two walked every view twice
        if (_history.count > root._historyCapacity) root._trimHistory()
        else root.historyRevision++
    }

    property int _serializedHistoryRevision: -1

    function _saveHistory(): void {
        if (!root._persistentReady) return
        // with persistence off, history stays in memory and needs no row scan. Invalidate the cache so enabling it later captures the current rows
        if (!ShellSettings.notifHistoryPersistent) {
            root._serializedHistoryRevision = -1
            _persist.historyJson = "[]"
            root._queueDiskSave()
            return
        }
        // a settings change can reach both capacity and limit handlers. Serialize
        // a revision once, but still let disk restore/retry request its write
        if (root._serializedHistoryRevision === root.historyRevision) {
            root._queueDiskSave()
            return
        }
        const out = []
        for (let i = 0; i < _history.count; i++) {
            const h = _history.get(i)
            out.push({
                id: h.id, appName: h.appName, appIcon: h.appIcon, desktopEntry: h.desktopEntry,
                webOrigin: h.webOrigin || undefined, summary: h.summary, body: h.body, urgency: h.urgency, time: h.time
            })
        }
        _persist.historyJson = JSON.stringify(out)
        root._serializedHistoryRevision = root.historyRevision
        root._queueDiskSave()
    }

    // the server drops a notification its sender closes, or one an action closes (a non-resident notification
    // closes inside invoke()), in the same step that closed fires, and its card left the screen with no exit.
    // The stack reads its own list instead, which keeps such a card, retained, through the exit a dismissal plays
    property var _popupValues: []
    readonly property ScriptModel popupModel: ScriptModel { values: root._popupValues }
    // a card on screen answers this by starting its exit and holding the notification until it ends
    signal withdrawn(var notification)
    property var _withdrawals: []

    // live order, with each leaving card kept after the neighbour it followed
    function popupsWithLeaving(previous, live, leaving): var {
        const out = Array.from(live || [])
        const prior = Array.from(previous || [])
        const keep = Array.from(leaving || [])
        let anchor = -1
        for (let i = 0; i < prior.length; i++) {
            const at = out.indexOf(prior[i])
            if (at >= 0) { anchor = at; continue }
            if (keep.indexOf(prior[i]) < 0) continue
            out.splice(++anchor, 0, prior[i])
        }
        return out
    }

    // the pointer on the stack: a new card waits for it to leave, two seconds at most (a pointer parked in the corner),
    // rather than pushing the card about to be clicked out from under it. A critical one never waits
    function heldPopups(live, shown): var {
        return Array.from(live || []).filter(n => (shown || []).indexOf(n) >= 0
            || root.urgencyOf(n) === NotificationUrgency.Critical)
    }
    readonly property Timer _arrivalHoldTimer: Timer {
        id: _arrivalHold
        interval: 2000
        onTriggered: root._syncPopups(true)
    }
    onStackHeldChanged: if (!root.stackHeld) { _arrivalHold.stop(); root._syncPopups() }

    function _syncPopups(release: bool): void {
        let live = notifServer.trackedNotifications.values
        if (root.stackHeld && !release) {
            const kept = root.heldPopups(live, root._popupValues)
            if (kept.length < live.length) {
                if (!_arrivalHold.running) _arrivalHold.start()
                live = kept
            }
        }
        const next = root.popupsWithLeaving(root._popupValues, live, root._withdrawals.map(w => w.notification))
        const current = root._popupValues
        if (next.length === current.length && next.every((n, i) => n === current[i])) return
        root._popupValues = next
    }

    Connections {
        target: notifServer.trackedNotifications
        function onValuesChanged() { root._syncPopups() }
    }

    function _withdrawalOf(notification): var {
        return notification ? root._withdrawals.find(w => w.notification === notification) ?? null : null
    }

    // runs inside closed, while the object is still listed and the card still has its thread
    function _beginWithdrawal(notification): void {
        if (!notification || root._withdrawalOf(notification)
                || root._popupValues.indexOf(notification) < 0) return
        const w = { notification: notification, holders: 0, lock: null, until: Date.now() + 1500 }
        root._withdrawals = root._withdrawals.concat([w])
        root.withdrawn(notification)
        // reduced motion, idle or a hidden stack: every card finished at once or none started
        if (w.holders <= 0) { root._finishWithdrawal(w); return }
        // declared locked before the object is set: RetainableLock refs once on the object and once more on a
        // later locked: true, but releases only one on destruction
        w.lock = _retainLock.createObject(root, { object: notification })
        // started, not restarted: a stream of new withdrawals would keep pushing back a stuck one's deadline
        if (!_withdrawalSafety.running) _withdrawalSafety.start()
    }

    function holdWithdrawn(notification): void {
        const w = root._withdrawalOf(notification)
        if (w) w.holders++
    }

    // true when the notification was leaving: it is already closed and archived, so there is nothing to dismiss
    function releaseWithdrawn(notification): bool {
        const w = root._withdrawalOf(notification)
        if (!w) return false
        w.holders--
        if (w.holders <= 0 && w.lock) root._finishWithdrawal(w)
        return true
    }

    function _finishWithdrawal(w): void {
        root._withdrawals = root._withdrawals.filter(other => other !== w)
        root._syncPopups()
        if (!w.lock) return
        const lock = w.lock
        w.lock = null
        lock.locked = false
        lock.destroy()
    }

    Component {
        id: _retainLock
        RetainableLock { locked: true }
    }

    // a card torn down mid-exit, such as on an unplugged screen, never reports back
    Timer {
        id: _withdrawalSafety
        interval: 1600
        onTriggered: {
            const now = Date.now()
            const due = root._withdrawals.filter(w => w.until <= now)
            for (let i = 0; i < due.length; i++) root._finishWithdrawal(due[i])
            if (root._withdrawals.length > 0) restart()
        }
    }

    function _ensurePersistentState(): void {
        // var properties can be undefined for one frame during hot-reload
        if (!root._seen || typeof root._seen !== "object") root._seen = Object.create(null)
        if (!root._times || typeof root._times !== "object") root._times = Object.create(null)
        if (!root._updateTimes || typeof root._updateTimes !== "object")
            root._updateTimes = Object.create(null)
    }

    // a reload can run a save after this singleton's state is restored but before the store below it exists; typeof keeps that window from throwing
    function _queueDiskSave(): void {
        if (typeof _diskStore !== "undefined") _diskStore.queue()
    }

    // a queued save must land before a reload replaces the engine; SIGTERM skips destruction
    Component.onDestruction: {
        if (typeof _diskStore !== "undefined" && _diskStore.pending) _diskStore.flush(true)
    }

    function _restorePersistentState(): void {
        const savedHistory = ShellSettings.notifHistoryPersistent
            ? NotificationHistory.parseJson(_persist.historyJson, []) : []
        const savedSeen = NotificationHistory.parseJson(_persist.seenJson, null)
        const savedTimes = NotificationHistory.parseJson(_persist.timesJson, null)
        _history.clear()
        if (Array.isArray(savedHistory)) {
            const now = Date.now()
            for (let i = 0; i < savedHistory.length && _history.count < root._historyCapacity; i++) {
                const e = root._normalizeEntry(savedHistory[i], true)
                if (e && !root._entryExpired(e.time, now)) {
                    // ids restart with the server, so a saved one names nothing this session
                    e.sessionCurrent = false
                    _history.append(e)
                }
            }
        }
        root.historyRevision++
        root._seen = NotificationHistory.seenMapFrom(savedSeen)
        root._times = NotificationHistory.timesMapFrom(savedTimes)
        root._ensurePersistentState()
        root._persistentReady = true
        root._saveHistory()
        if (root._pendingDiskText !== null) {
            const raw = root._pendingDiskText
            root._pendingDiskText = null
            root._restoreFromDisk(raw)
        }
    }

    Connections {
        target: ShellSettings
        function onNotifPopupEnabledChanged() {
            if (!ShellSettings.notifPopupEnabled)
                root._retireActiveNotifications()
        }
        function onNotifHistoryLimitChanged() {
            root._trimHistory()
            root._saveHistory()
        }
        function onNotifHistoryDaysChanged() { root._syncHistoryRetention() }
        function onReadyChanged() { root._syncHistoryRetention() }
        function onNotifHistoryPersistentChanged() {
            // keep this session's history in memory when removing text restored from earlier sessions
            if (!ShellSettings.notifHistoryPersistent) {
                let changed = false
                for (let i = _history.count - 1; i >= 0; i--) {
                    if (_history.get(i).sessionCurrent) continue
                    _history.remove(i)
                    changed = true
                }
                if (changed) {
                    root.historyRevision++
                    root._pruneOrphanState()
                }
            }
            root._saveHistory()
        }
    }

    on_HistoryCapacityChanged: if (_persistentReady) { root._trimHistory(); root._saveHistory() }
    on_SeenChanged:   if (_persistentReady) _persist.seenJson = JSON.stringify(_seen)
    on_TimesChanged:  if (_persistentReady) _persist.timesJson = JSON.stringify(_times)

    function _ensureTime(id: int): real {
        root._ensurePersistentState()
        const key = String(id)
        const existing = root._times[key]
        if (existing !== undefined) return existing

        const now = Date.now()
        const next = NotificationHistory.cloneMap(root._times)
        next[key] = now
        root._times = next
        return now
    }

    function updateTimeFor(id: int): real {
        const v = root._updateTimes[String(id)]
        return v !== undefined ? v : root.timeFor(id)
    }

    // update timestamps are read only at explicit card lifecycle points, so changing
    // one does not need a fresh map (and a change signal) for every progress update
    function _recordUpdateTime(id: int, time: real): void {
        root._ensurePersistentState()
        root._updateTimes[String(id)] = time
    }

    // pure read; stamping here loops (createdAt binding reads _times then writes it), so the write lives in the arrival path
    function timeFor(id: int): real {
        const times = root._times
        if (times && typeof times === "object") {
            const v = times[String(id)]
            if (v !== undefined) return v
        }
        return Date.now()
    }

    // track object not just id — replaces_id reuses ids while old closed signal is pending
    property var _closing: ({})
    property bool lastCritical: false

    PersistentProperties {
        id: _persist
        reloadableId: "silereNotifications"
        property int  missedCount: 0
        // PersistentProperties survives an engine replacement; keep JS arrays serialized so values never cross engines
        property string historyJson: "[]"
        property string seenJson:  "{}"
        property string timesJson: "{}"
        // a reload restores these after the singleton completes, so state is read here
        onLoaded: root._restorePersistentState()
    }

    property bool _serverSettled: false
    property var _pendingDiskText: null
    function _settleServer(): void {
        root._serverSettled = true
        root._pruneOrphanState()
    }

    // PersistentProperties survives a config reload but not a restart, so the history "Keep after restart" promises has to reach disk on its own
    // read only once the store has run: that run moves an older history out of the config folder, and a read before it would start empty and save over it
    property bool _storeOpened: false
    Connections {
        target: ConfigStore
        function onReadyChanged() {
            if (ConfigStore.ready) root._storeOpened = true
        }
    }
    PersistedFile {
        id: _diskStore
        path: root._storeOpened ? ConfigStore.notificationsPath : ""
        writeAllowed: false
        serialize: () => root._serializeDisk()
        onLoaded: raw => {
            if (root._persistentReady) root._restoreFromDisk(raw)
            else root._pendingDiskText = raw
        }
        onLoadFailed: error => {
            _diskStore.writeAllowed = error === FileViewError.FileNotFound
            root.storeError = _diskStore.writeAllowed ? "" : root.unreadableHistory
        }
        onSaved: root.storeError = ""
        onSaveFailed: error => {
            root.storeError = "Could not save history; the disk may be full or read-only"
            console.warn("silere-shell: failed to save notifications.json:", error)
        }
    }
    // shown in Maintenance: history stops saving on either, and nothing else says so
    property string storeError: ""
    // the file is kept, not saved over: it may still hold history, so the way out is the person's to take
    readonly property string unreadableHistory: "Unreadable, so history is not saved; move the file aside to start anew"

    // seen and times describe notifications the server still owns, and no server outlives a
    // restart; persisting them only lets a reissued id inherit a dead session's flags
    function _serializeDisk(): string {
        return NotificationHistory.storeText(_persist.historyJson)
    }

    function _restoreFromDisk(raw: string): void {
        const trimmed = String(raw || "").trim()
        // every read must earn write permission again, even one after a valid older file
        _diskStore.writeAllowed = false
        try {
            const store = NotificationHistory.readStore(trimmed)
            const fromFuture = store.fromFuture
            if (fromFuture) {
                root.storeError = "From a newer version; not saving over it"
                console.warn("silere-shell: notifications.json is from a newer version; keeping it as it is")
            }
            // a reload already restored the same rows through _persist, so match on identity
            const present = Object.create(null)
            for (let i = 0; i < _history.count; i++) {
                const h = _history.get(i)
                present[String(h.id) + "\u0001" + String(h.time)] = true
            }
            if (ShellSettings.notifHistoryPersistent) {
                // merge at most another history's worth before balancing the combined rows
                const limit = _history.count + root._historyCapacity
                const now = Date.now()
                for (let i = 0; i < store.rows.length && _history.count < limit; i++) {
                    const e = root._normalizeEntry(store.rows[i], true)
                    if (!e || root._entryExpired(e.time, now)) continue
                    const key = String(e.id) + "\u0001" + String(e.time)
                    if (present[key]) continue
                    present[key] = true
                    // ids restart with the server, so a saved one names nothing this session
                    e.sessionCurrent = false
                    _history.append(e)
                }
            }
            root._ensurePersistentState()
            root._trimHistory()
            root.historyRevision++
            _diskStore.lastSavedText = trimmed
            if (!fromFuture) {
                root.storeError = ""
                _diskStore.writeAllowed = true
                root._pruneOrphanState()
                root._saveHistory()
            }
        } catch (e) {
            // a file we could not read may still hold history; writing this session over it loses it
            _diskStore.writeAllowed = false
            root.storeError = root.unreadableHistory
            console.warn("silere-shell: bad notifications.json, ignoring:", String(e))
        }
    }

    signal contentUpdated(int notifId)
    signal notificationShown(string appName, string summary, bool critical)
    // emitted before the folded cards close, while the stack can still tell them apart
    signal threadFoldedInPlace(var ids)

    readonly property bool fullscreenSilenced: ShellSettings.notifFullscreenSilence
        && FullscreenState.active
    readonly property bool callSilenced: ShellSettings.notifFullscreenSilence && Audio.callActive
    // presentation mode is session-only: restarting never leaves a hidden preference behind
    property bool presentationMode: false
    readonly property bool automaticShareDetection: Compositor.sharingSupported
    readonly property bool screenShareSilenced: root.presentationMode
        || (ShellSettings.notifScreenShareSilence && Compositor.screenSharing)
    function togglePresentation(): void { root.presentationMode = !root.presentationMode }
    onScreenShareSilencedChanged: {
        // retire existing cards as well as incoming ones, including persistent cards and replies
        if (root.screenShareSilenced) root._retireActiveNotifications()
    }
    function allowsPopup(critical: bool, quiet: bool, fullscreen: bool,
                         privateScreen: bool, criticalBypass: bool): bool {
        return !privateScreen && ((!quiet && !fullscreen) || (critical && criticalBypass))
    }
    // the rail's key: a sender with no name takes its rule from the Unknown page
    function _ruleOf(notification): string {
        return notification ? ShellSettings.notifAppRule(root.appKey(root.senderName(notification))) : ""
    }
    // an app set to Always comes through what holds the rest back, as a critical alert does; a shared screen still hides it
    function alwaysShows(notification): bool { return root._ruleOf(notification) === "always" }
    function mutesPopup(notification): bool {
        if (root._ruleOf(notification) !== "muted") return false
        return root.urgencyOf(notification) !== NotificationUrgency.Critical || !ShellSettings.notifCriticalBypass
    }
    function toggleDnd(): void { root.setDnd(!ShellSettings.dnd, 0) }

    function setDnd(on: bool, until: real): void {
        ShellSettings.dndUntil = on ? Math.max(0, until) : 0
        ShellSettings.dnd = on
    }

    readonly property real dndUntil: ShellSettings.dnd ? ShellSettings.dndUntil : 0
    readonly property string dndUntilText: root.dndUntil > 0
        ? "Until " + DateTime.clockText(new Date(root.dndUntil)) : ""

    // whole minutes: the clock that ends it ticks on the minute
    function dndEndFor(nowMs: real, minutes: int): real {
        return Math.ceil((nowMs + minutes * 60000) / 60000) * 60000
    }

    // day and hour built together: setting the hour on a spring-forward day lands in the skipped hour, and moving that
    // on a day kept its shifted time, so 03:00 chosen that afternoon ended the next day at 02:00
    function dndEndAtHour(nowMs: real, hour: int): real {
        const now = new Date(nowMs)
        const at = days => new Date(now.getFullYear(), now.getMonth(), now.getDate() + days, hour).getTime()
        return at(0) > nowMs ? at(0) : at(1)
    }

    readonly property bool _dndElapsed: root.dndUntil > 0
        && DateTime.currentDate.getTime() >= root.dndUntil
    on_DndElapsedChanged: Qt.callLater(root._expireDnd)
    Connections {
        target: ShellSettings
        function onDndChanged() {
            if (!ShellSettings.dnd && ShellSettings.dndUntil !== 0) ShellSettings.dndUntil = 0
        }
        function onDndScheduleChanged() { root._quietPausedUntil = 0 }
        function onDndFromChanged() { root._quietPausedUntil = 0 }
        function onDndToChanged() { root._quietPausedUntil = 0 }
    }
    function _expireDnd(): void {
        if (root.dndUntil > 0 && Date.now() >= root.dndUntil) root.setDnd(false, 0)
    }

    // decide the schedule and its pause from one clock sample, so expiry cannot briefly turn DND back on
    readonly property string _quietHoursState: {
        if (!ShellSettings.dndSchedule) return "off"
        const from = ShellSettings.dndFrom, to = ShellSettings.dndTo
        if (from === to) return "off"
        const now = DateTime.currentDate
        const hour = now.getHours()
        const scheduled = from < to ? hour >= from && hour < to : hour >= from || hour < to
        if (!scheduled) return "off"
        return root._quietPausedUntil > now.getTime() ? "paused" : "active"
    }
    property real _quietPausedUntil: 0
    readonly property bool inQuietHours: root._quietHoursState !== "off"
    readonly property bool quietHoursPaused: root._quietHoursState === "paused"
    function toggleQuietHoursPause(): void {
        if (root.inQuietHours)
            root._quietPausedUntil = root.quietHoursPaused ? 0 : root.dndEndAtHour(Date.now(), ShellSettings.dndTo)
    }
    readonly property bool effectiveDnd: root.dnd || root._quietHoursState === "active"
    readonly property bool silencingActive: effectiveDnd || fullscreenSilenced || callSilenced || screenShareSilenced
    function markSeen(id: int): void {
        root._ensurePersistentState()
        const key = String(id)
        if (root._seen[key] === true) return
        const next = NotificationHistory.cloneMap(root._seen)
        next[key] = true
        root._seen = next
    }
    function isSeen(id: int):   bool { root._ensurePersistentState(); return !!_seen[id] }

    function _historySnapshotKey(entry): string {
        return JSON.stringify([entry.id, entry.time, entry.appName, entry.appIcon,
            entry.desktopEntry, entry.webOrigin ?? "", entry.summary, entry.body, entry.urgency])
    }

    // an earlier session's ids are given out again, so only this one's rows can hold a mark
    function _unmarkRow(entry): void { if (entry.sessionCurrent) NotificationSources.unmark(entry.id) }

    function clearHistoryEntries(entries): void {
        if (!Array.isArray(entries) || entries.length === 0) return
        root._ensurePersistentState()
        const selected = Object.create(null)
        for (let i = 0; i < entries.length; i++)
            selected[root._historySnapshotKey(entries[i])] = true
        const ids = []
        for (let i = _history.count - 1; i >= 0; i--) {
            const entry = _history.get(i)
            if (!selected[root._historySnapshotKey(entry)]) continue
            ids.push(String(entry.id))
            root._unmarkRow(entry)
            _history.remove(i)
        }
        if (ids.length === 0) return
        root.historyRevision++
        root._forgetTrimmed(ids)
        root._saveHistory()
    }

    function clearHistory(): void {
        root._ensurePersistentState()
        if (_history.count === 0) return
        const ids = []
        for (let i = 0; i < _history.count; i++) {
            const id = _history.get(i).id
            if (id !== undefined) ids.push(String(id))
            root._unmarkRow(_history.get(i))
        }
        _history.clear()
        root.historyRevision++
        // one map copy per state kind, not one set of copies per history row
        root._forgetTrimmed(ids)
        root._saveHistory()
    }

    function _notificationHistoryEntry(notification, id: int, time: real): var {
        if (!notification || notification.transient) return null
        return {
            id:      id,
            // _prependHistory bounds and normalizes this snapshot once
            appName: root.senderName(notification),
            // notify-send's -i arrives as an image, so the card showed an icon the history row lost
            appIcon: notification.appIcon || IconResolver.hintedIconName(notification.image),
            desktopEntry: notification.desktopEntry,
            webOrigin: root.webOrigin(notification),
            summary: notification.summary,
            body:    notification.body,
            urgency: root.urgencyOf(notification),
            time:    time,
            sessionCurrent: true,
            stackTag: root.stackTagOf(notification)
        }
    }

    // the dunst, mako and swaync convention: a sender replaces its earlier card by tag instead of by id, which
    // volume and brightness scripts rely on to show one card instead of one per keypress
    function stackTagOf(notification): string {
        const tag = notification?.hints?.["x-canonical-private-synchronous"] ?? notification?.hints?.["x-dunst-stack-tag"]
            ?? notification?.hints?.["synchronous"]
        return tag === undefined || tag === null ? "" : String(tag)
    }

    function _sameStack(a, b, tag: string): bool {
        return tag.length > 0 && a !== b && root.stackTagOf(a) === tag
            && root.senderName(a) === root.senderName(b)
    }

    function _retireStacked(notification): bool {
        const tag = root.stackTagOf(notification)
        if (tag.length === 0) return false
        // a replaces_id update keeps its id and is already handled in place
        const stale = root.list.filter(e => e.notification && e.id !== notification.id
            && root._sameStack(e.notification, notification, tag))
        if (stale.length === 0) return false
        // no entrance: the replacement takes the card's place, as a replaces_id update does
        root.markSeen(notification.id)
        const ids = stale.map(e => String(e.id))
        // replacing the newest card, it turns into the new one in place as a thread does: no gap held under it
        const newest = root.list[root.list.length - 1]
        if (newest && ids.indexOf(String(newest.id)) >= 0) root.threadFoldedInPlace(ids)
        root._dropFromList(ids)
        for (let i = 0; i < stale.length; i++) {
            root._markClosing(stale[i].id, stale[i].notification)
            stale[i].notification.expire()
            // the newer one marks its workspace itself
            NotificationSources.unmark(stale[i].id)
        }
        root._forgetTrimmed(ids)
        return true
    }

    // a conversation takes one card: the same app and sender fold into the newest message,
    // and the card keeps the last few earlier lines. History still keeps every message
    property var _threads: Object.create(null)
    property var _closedThread: null
    readonly property int _threadLineMax: 3
    // a card with an open reply keeps its own card: folding it would discard the draft
    property int replyingId: -1
    // the pointer rests on the popup stack (NotificationPopups): threads do not fold a card out from under it
    property bool stackHeld: false

    // a stack tag already replaces by design, a progress sender's earlier lines are stale
    // percentages, and a critical card is never hidden inside another one
    // Delete on a mail or Browse on a mounted disk acts on the one it came with, and in a shared card only the newest
    // one's worked. A reply goes to the chat whichever message it is under
    function _ownButtons(n): bool {
        return !n.hasInlineReply && Array.from(n.actions || []).some(a => a && a.identifier !== "default" && !root.isWebSettingsAction(n, a))
    }
    function threadKeyOf(notification): string {
        if (!notification || root.urgencyOf(notification) === NotificationUrgency.Critical) return ""
        if (root.stackTagOf(notification).length > 0) return ""
        const progress = notification.hints?.["value"]
        if (progress !== undefined && progress !== null) return ""
        const summary = root.plainText(notification.summary, 256)
        if (summary.length === 0 || root._ownButtons(notification)) return ""
        return root.senderName(notification) + "\n" + root.webOrigin(notification) + "\n" + summary
    }

    function threadFor(id: int): var {
        return root._threads[String(id)] ?? null
    }

    function _foldKey(n): string {
        return n && ShellSettings.notifGroupThreads && !root.stackHeld && n.id !== root.replyingId
            ? root.threadKeyOf(n) : ""
    }

    function _threadLine(n): string {
        return root.plainText(n.body, 512).replace(/\s+/g, " ").trim()
    }

    function _foldThread(notification): bool {
        const closed = root._closedThread
        root._closedThread = null
        const key = root._foldKey(notification)
        if (key.length === 0) return false
        const resume = closed?.key === key && Date.now() - closed.time < 1000
        const folded = root.list.filter(e => e.id !== notification.id && root._foldKey(e.notification) === key)
        if (!resume && folded.length === 0) return false
        folded.sort((a, b) => (root._times[a.id] ?? a.time) - (root._times[b.id] ?? b.time))

        let count = 1
        let lines = []
        let rows = []
        const add = (earlier, body) => {
            count += earlier ? earlier.count : 1
            if (earlier) lines = lines.concat(earlier.lines)
            if (body.length > 0) lines.push(body)
        }
        for (const e of folded) {
            add(root.threadFor(e.id), root._threadLine(e.notification))
            rows = rows.concat(root.threadFor(e.id)?.rows ?? [], [{ id: e.id, time: root._times[e.id] ?? e.time }])
        }
        if (resume) add(closed.thread, closed.body)
        // an alert that repeats ("waiting for your input") says it once: the count says how often
        lines = lines.filter((l, i) => i === 0 || l !== lines[i - 1])
        const latest = root._threadLine(notification)
        while (lines.length > 0 && lines[lines.length - 1] === latest) lines.pop()
        const ids = folded.map(e => String(e.id))
        const threads = NotificationHistory.cloneMap(root._threads)
        for (let i = 0; i < ids.length; i++) delete threads[ids[i]]
        threads[String(notification.id)] = { count: count, lines: lines.slice(-root._threadLineMax), rows: rows.slice(-50) }
        root._threads = threads

        // the newest card already on screen turns into this one in place instead of a second card sliding in
        const newest = root.list[root.list.length - 1]
        const top = root._popupValues[root._popupValues.length - 1]
        const leaving = resume && top?.id === closed.id ? root._withdrawalOf(top) : null
        if (leaving || (newest && ids.indexOf(String(newest.id)) >= 0)) {
            root.markSeen(notification.id)
            root.threadFoldedInPlace(leaving ? ids.concat(String(closed.id)) : ids)
            if (leaving) root._finishWithdrawal(leaving)
        }
        if (folded.length === 0) return true

        // expired, not dismissed: a superseded message was not necessarily read
        let archived = false
        for (let i = 0; i < folded.length; i++) {
            const entry = root._historyEntry(folded[i])
            root._markClosing(folded[i].id, folded[i].notification)
            folded[i].notification.expire()
            NotificationSources.unmark(folded[i].id)
            if (entry) { root._prependHistory(entry); archived = true }
        }
        root._dropFromList(ids)
        root._forgetTrimmed(ids)
        if (archived) root._saveHistory()
        return true
    }

    function _historyEntry(e): var {
        if (!e || !e.notification) return null
        return root._notificationHistoryEntry(e.notification, e.id, root._times[e.id] ?? e.time)
    }

    // one row per app and stack tag this session (a volume or brightness script), as it had one card; with the same
    // id, a replaces_id update. Popups shown or held back alike: shown, each burst had left a row of its own
    function _replaceSessionRow(entry): bool {
        if (!entry) return false
        let replaced = false
        const app = root.identityText(entry.appName)
        const tag = String(entry.stackTag ?? "")
        for (let i = _history.count - 1; i >= 0; i--) {
            const previous = _history.get(i)
            if (previous.sessionCurrent === true && (previous.id === entry.id
                    || (tag.length > 0 && previous.stackTag === tag && previous.appName === app))) {
                // before the row goes: its id goes with it
                if (!root.forgetMissed(previous.id)) replaced = true
                _history.remove(i)
                root.historyRevision++
            }
        }
        return replaced
    }

    function _namesTrack(n): bool { return Media.playerList.some(p => p && p.trackTitle && p.trackTitle === n.summary) }

    // whether it is new to history. One that takes the row of a missed one is, and that one no longer counts
    function _archiveNotification(notification, id: int, time: real,
            saveHistory): bool {
        const entry = root._notificationHistoryEntry(notification, id, time)
        if (!entry) return false
        const replaced = root._replaceSessionRow(entry)
        root._prependHistory(entry)
        if (saveHistory !== false) root._saveHistory()
        return !replaced
    }

    // unloading the popup window destroys every card timer, but it does not
    // untrack the notifications held by the server. If popups are enabled
    // again those timerless cards otherwise return as stale notifications
    function _retireActiveNotifications(): void { root._retireActive(null) }

    // do not disturb from a key, or quiet hours starting, takes the cards already up as well (GNOME and COSMIC do too),
    // but only those that would time out anyway: a critical or resident card, one from an app set to Always, or one with a reply being typed stays
    onEffectiveDndChanged: if (root.effectiveDnd) root._retireActive(e => root._keptThroughDnd(e), e => !root.isSeen(e.id))
    function _keptThroughDnd(e): bool {
        const n = e ? e.notification : null
        return !n || root.urgencyOf(n) === NotificationUrgency.Critical || n.expireTimeout === 0 || e.id === root.replyingId
            || root.alwaysShows(n)
    }

    // with a keep test, only the cards it turns away go; those the missed test picks count as missed, as a silenced
    // arrival would: do not disturb picks the ones never shown (waiting behind an open panel or the more chip)
    function _retireActive(keeps, missed): void {
        const active = Array.isArray(root.list) ? root.list.slice() : []
        const kept = keeps ? active.filter(e => keeps(e)) : []
        if (kept.length === active.length) return

        // clear first: expiring emits closed synchronously, and the close handler must not archive the same object a second time
        root.list = kept
        if (kept.length === 0) root.lastCritical = false
        const retiredIds = []
        for (let i = 0; i < active.length; i++) {
            const e = active[i]
            if (!e || kept.indexOf(e) >= 0) continue
            if (e.notification) {
                const archived = root._archiveNotification(e.notification, e.id,
                    root._times[e.id] ?? e.time ?? Date.now(), false)
                if (missed && missed(e)
                        && root.missedOnArrival(archived, e.notification.transient, root.senderName(e.notification)))
                    root._noteMissedCard(e.id)
                // untracking closes as dismissed by the user, which an app can take as read
                e.notification.expire()
            }
            retiredIds.push(String(e.id))
        }
        root._forgetTrimmed(retiredIds)
        // _archiveNotification normally persists immediately; this synchronous batch reaches the same final history with one serialization
        root._saveHistory()
    }

    function _markClosing(id: int, notification): void {
        if (!notification) return
        const key = String(id)
        const list = root._closing[key] ? [...root._closing[key]] : []
        if (list.indexOf(notification) < 0) list.push(notification)
        root._closing[key] = list
    }

    function _consumeClosing(id: int, notification): bool {
        const key = String(id)
        const list = root._closing[key]
        if (!list) return false
        const idx = list.indexOf(notification)
        if (idx < 0) return false
        list.splice(idx, 1)
        if (list.length === 0) delete root._closing[key]
        else root._closing[key] = list
        return true
    }

    function _forget(id: int): void {
        root._dropState([String(id)])
        root._dropFromList([id])
    }

    function _dropFromList(ids): void {
        const drop = Object.create(null)
        for (let i = 0; i < ids.length; i++) drop[String(ids[i])] = true
        const next = []
        let changed = false
        for (let i = 0; i < list.length; i++) {
            const e = list[i]
            if (drop[String(e.id)] === true) changed = true
            else next.push(e)
        }
        if (changed) list = next
        if (list.length === 0 && lastCritical) lastCritical = false
    }

    function _boundedPlainText(value, limit: int): string {
        return SafeText.boundedText(SafeText.boundedText(value, limit * 2)
            .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F\u061C\u200B\u200E\u200F\u202A-\u202E\u2066-\u206F]/g, ""), limit)
    }

    function plainText(s, maxChars): string {
        if (!s) return ""
        const requested = Number(maxChars)
        const limit = isFinite(requested) && requested > 0
            ? Math.min(root.maxBodyChars, Math.floor(requested)) : root.maxBodyChars
        const source = SafeText.boundedText(s, limit * 2)
        const plain = NotificationText.plainText(source)
        return root._boundedPlainText(plain, limit)
    }

    // any other file a sender names, a browser's site icon in its temp folder or a screenshot tool's shot, shows as
    // Silere's own copy, as a player's local cover does. One copy per notification: a tool may write each new image
    // over the last
    function notificationImageSource(raw, id): string {
        const shown = Capture.shotSource(raw) || IconResolver.senderImageSource(raw)
        if (shown.length > 0 || id === undefined) return shown
        const path = IconResolver.senderImagePath(raw)
        const copy = path.length > 0 ? IconResolver.fileCopy(path, true, path + "\n" + id) : false
        return typeof copy === "string" ? copy : ""
    }

    function resolveIconSource(raw): string {
        return IconResolver.iconSource(raw)
    }

    // DesktopEntries scans on first access and answers null until it lands, so the first
    // notification of a session resolves an empty icon and a plain lookup never re-runs
    property int entriesTick: 0
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root.entriesTick++ }
    }

    // a sender often points at a temp file it deletes as soon as the call returns, and history
    // keeps that path for good; the desktop entry's icon outlives both
    function entryIconSource(desktopEntry, appName): string {
        const entry = IconResolver.appEntry(root.identityText(desktopEntry || appName))
        return entry && entry.icon ? root.resolveIconSource(entry.icon) : ""
    }

    function appIconSource(appIcon, desktopEntry, appName): string {
        const direct = IconResolver.senderIconSource(appIcon)
        if (direct.length > 0) return direct
        return root.entryIconSource(desktopEntry, appName)
    }

    function removeFromHistory(entry): void {
        let idx = -1
        if (typeof entry === "number") {
            idx = entry
        } else if (entry) {
            const key = root._historySnapshotKey(entry)
            for (let i = 0; i < _history.count; i++) {
                const h = _history.get(i)
                if (root._historySnapshotKey(h) === key) {
                    idx = i
                    break
                }
            }
        }
        if (idx < 0 || idx >= _history.count) return
        const id = _history.get(idx).id
        root._unmarkRow(_history.get(idx))
        _history.remove(idx)
        root.historyRevision++
        root._saveHistory()
        // a reused id must not let an old row erase a live card's read/time state
        if (id !== undefined) root._forgetTrimmed([String(id)])
    }

    // _onClosed bails on a notification already marked closing, so the retirement below
    // is the only one that runs and a batch can safely defer it to one pass
    function _dismissObject(notifId: int, notification, expired,
            immediate): bool {
        // a card that finishes its exit inside closed would otherwise close the object a second time
        if (root.releaseWithdrawn(notification)) return false
        const n = list.find(e => e.id === notifId && e.notification === notification)
        if (!n) return false
        const entry = root._historyEntry(n)
        root._markClosing(notifId, n.notification)
        // expire = timed out, dismiss = user closed
        if (expired === true) n.notification.expire()
        else                  n.notification.dismiss()
        if (entry && String(entry.stackTag ?? "").length > 0) root._replaceSessionRow(entry)
        if (entry) root._prependHistory(entry)
        if (immediate !== false) {
            if (entry) root._saveHistory()
            root._forget(notifId)
        }
        return true
    }

    function dismissObject(notifId: int, notification, expired): void {
        root._dismissObject(notifId, notification, expired, true)
    }

    // a card closes its notification as its exit starts, unmarked, so _onClosed archives it and holds the card as a
    // withdrawal: the sender hears at once, and a card whose exit timer never fires (nothing drawing) still closes it
    // A sender's close reaches here too, from inside its closed signal while still tracked: its withdrawal is recorded
    // first
    function closeLeaving(notifId: int, notification, expired): void {
        if (!notification?.tracked || root._withdrawalOf(notification)
                || !root.list.some(e => e.id === notifId && e.notification === notification)) return
        if (expired === true) notification.expire()
        else notification.dismiss()
    }

    function dismissObjects(items, expired): void {
        const pending = Array.isArray(items) ? items : []
        const retired = []
        for (let i = 0; i < pending.length; i++) {
            const item = pending[i]
            if (item && root._dismissObject(
                    item.id, item.notification, expired, false))
                retired.push(String(item.id))
        }
        if (retired.length === 0) return
        // drop first: _forgetTrimmed keeps the state of anything still listed
        root._dropFromList(retired)
        root._forgetTrimmed(retired)
        root._saveHistory()
    }

    // closed by someone else: the sender withdrew it, or it answered our own
    // action.invoke() before the card's exit animation reached dismissObject.
    // Without archiving here the entry is dropped, so acting on a notification
    // loses it from history while dismissing one keeps it
    function _onClosed(id: int, notification, reason): void {
        if (root._consumeClosing(id, notification)) return
        const n = root.list.find(e => e.id === id && e.notification === notification)
        // a late or repeated close belongs to that object, not a newer one that reused its id
        if (!n) return
        const entry = root._historyEntry(n)
        // withdrawal cancels an open reply, so check before it starts
        if (reason === NotificationCloseReason.CloseRequested) {
            const key = root._foldKey(notification)
            root._closedThread = key ? { id: id, key: key, time: Date.now(),
                thread: root.threadFor(id), body: root._threadLine(notification) } : null
        }
        root._beginWithdrawal(notification)
        if (entry && String(entry.stackTag ?? "").length > 0) root._replaceSessionRow(entry)
        if (entry) { root._prependHistory(entry); root._saveHistory() }
        root._forget(id)
    }

    // quickshell mutates a tracked notification in place, so only a replaces_id object needs a new list entry
    function _upsertActiveNotification(notification, arrivalTime: real): bool {
        const existing = root.list.findIndex(e => e.id === notification.id)
        if (existing < 0) {
            root.list = [...root.list, {
                notification: notification, id: notification.id, time: arrivalTime
            }]
            return true
        }

        const old = root.list[existing].notification
        if (old === notification) return false
        if (old) {
            root._markClosing(notification.id, old)
            old.tracked = false
        }
        const next = [...root.list]
        next[existing] = {
            notification: notification,
            id: notification.id,
            time: root.list[existing].time
        }
        root.list = next
        return true
    }

    Component.onCompleted: {
        root._syncPopups()
        if (ConfigStore.ready) root._storeOpened = true
        if (FullscreenState.wanted) Compositor.refreshToplevels()
    }

    // a hot reload hands every kept notification back through onNotification; it already
    // arrived once, so it keeps its age and read state and replays none of the arrival side effects
    function _adoptKept(n): void {
        root._ensurePersistentState()
        const arrivalTime = root._ensureTime(n.id)
        root._recordUpdateTime(n.id, Date.now())
        if (root._upsertActiveNotification(n, arrivalTime))
            root._watchNotification(n)
        n.tracked = true
    }

    // quickshell rewrites a replaced notification in place and never re-emits it
    function _watchNotification(n): void {
        n.closed.connect(reason => {
            // dismissed by hand, or withdrawn by an app that was read elsewhere: nobody has to go and look
            if (reason !== NotificationCloseReason.Expired) NotificationSources.unmark(n.id)
            root._onClosed(n.id, n, reason)
        })
        const touched = () => {
            if (!n.tracked) return
            root._recordUpdateTime(n.id, Date.now())
            root.contentUpdated(n.id)
        }
        n.summaryChanged.connect(touched)
        n.bodyChanged.connect(touched)
        n.hintsChanged.connect(touched)
    }

    // a runaway sender would otherwise hold every object it ever sent
    readonly property int _maxActive: 50
    function _retireOverflow(): void {
        const extra = root.list.length - root._maxActive
        if (extra <= 0) return
        root.dismissObjects(root.list.slice(0, extra)
            .map(e => ({ id: e.id, notification: e.notification })), true)
    }

    NotificationServer {
        id: notifServer
        keepOnReload:        true
        bodySupported:       true
        bodyMarkupSupported: false
        actionsSupported:    true
        imageSupported:       true
        inlineReplySupported: true
        persistenceSupported: true
        extraHints:           ["x-kde-origin-name", "x-kde-display-appname"]

        onTrackedNotificationsChanged: Qt.callLater(root._settleServer)

        onNotification: (n) => {
            if (n.lastGeneration) {
                if (root.screenShareSilenced) {
                    root._archiveNotification(n, n.id, Date.now())
                    n.expire()
                } else root._adoptKept(n)
                return
            }
            // one reaching this server proves Silere owns the name: a daemon shown as blocking it has gone
            if (NotifWatch.conflict.length > 0) NotifWatch.owned()
            root._ensurePersistentState()
            NotificationSources.remember(n)
            // a muted app goes to history without counting as missed
            if (root.mutesPopup(n)) {
                root._archiveNotification(n, n.id, Date.now())
                n.expire()
                return
            }
            const critical = root.urgencyOf(n) === NotificationUrgency.Critical
            const always = root.alwaysShows(n)
            // expired, not dismissed: a sender may read a dismissal as the user having seen it
            if (!root.allowsPopup(critical || always,
                    root.effectiveDnd, root.fullscreenSilenced || root.callSilenced,
                    root.screenShareSilenced, ShellSettings.notifCriticalBypass || always)) {
                if (root.missedOnArrival(root._archiveNotification(n, n.id, Date.now()), n.transient, root.senderName(n))
                        && !root._namesTrack(n)) root._noteMissed(n.id)
                n.expire()
                return
            }
            if (!ShellSettings.notifPopupEnabled) {
                root._archiveNotification(n, n.id, Date.now())
                n.expire()
                return
            }
            const arrivalTime = root._ensureTime(n.id)
            root.lastCritical = critical
            root._recordUpdateTime(n.id, Date.now())
            // an update like replaces_id: no hook run or arrival glow per keypress of a volume script
            const restacked = root._retireStacked(n)
            if (!restacked) root._foldThread(n)
            const isNewObject = root._upsertActiveNotification(n, arrivalTime)
            // connect once per object — stacked handlers fire _onClosed twice
            if (isNewObject) root._watchNotification(n)
            n.tracked = true
            if (!isNewObject || restacked) root.contentUpdated(n.id)
            else root.notificationShown(root.senderName(n), String(n.summary || ""), critical)
            root._retireOverflow()

            // a passing note, or a player naming its next track, is not waiting for anyone
            if (ShellSettings.wsNotifPulse && !n.transient && root.urgencyOf(n) !== NotificationUrgency.Low
                    && !root._namesTrack(n))
                NotificationSources.mark(n.id)
        }
    }
}
