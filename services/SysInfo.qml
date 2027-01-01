pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    property real memTotalKb: 0
    property real memAvailKb: 0
    property real swapTotalKb: 0
    property real swapUsedKb: 0
    // percent of the last 10 s that some task spent stalled on memory, from the kernel's own pressure counter
    property real memPressure: 0
    // enters on a real stall and leaves only once it has eased, so a reading near the line never flickers
    property bool _memStalled: false
    // used swap alone is not news: zram with a high swappiness fills it on a healthy machine, and
    // pages stay there long after a squeeze ends, so the figure needs a stall to be worth showing
    readonly property bool swapActive: _memStalled && swapTotalKb > 0 && swapUsedKb >= 65536
    property real uptimeSecs: 0
    property real diskUsedKb: 0
    property real diskTotalKb: 0
    property real diskAvailKb: 0
    // the fuller of / and the home folder's filesystem
    property string diskMount: "/"
    property real _lastDiskReadMs: 0
    readonly property int _diskRefreshMs: 60000
    property real cpuPct: 0
    property bool cpuReady: false
    property bool cpuHigh: false
    property int _cpuBusySamples: 0
    property real _lastCpuTotal: 0
    property real _lastCpuIdle: 0

    readonly property RequestSet _topRequests: RequestSet {}
    function requestTopProcess(owner, wanted: bool): void {
        root._topRequests.set(owner, wanted)
    }
    readonly property bool _topWanted: root._active && root._topRequests.active
    property string topName: ""
    property int topPid: 0
    property bool topShown: false
    property int _topSamples: 0
    property var _topLast: null
    on_TopWantedChanged: {
        if (root._topWanted) {
            root._topRelease.stop()
            root._startTop()
        } else root._topRelease.restart()
    }
    // the table costs a spawn and a ~100 KB parse (30 ms cold): read only while a name could show
    property int _cpuCount: 1
    readonly property bool _topPossible: root.topPossible(root.cpuReady, root.cpuPct, root._cpuCount)
    on_TopPossibleChanged: {
        if (!root._topWanted) return
        if (root._topPossible) root._startTop()
        else root._clearTop()
    }

    // the processes Home's CPU and Memory folds and the system dropdown list, read every two seconds while one is open
    readonly property RequestSet _listRequests: RequestSet {}
    function requestProcesses(owner, wanted: bool): void {
        root._listRequests.set(owner, wanted)
    }
    readonly property bool _listWanted: root._listRequests.active && !Idle.isIdle
    // grouped by name, busiest first: { key, name, cpu (a share of the whole machine, -1 until a second read), memKb,
    // count, pids, endable }
    property var processesByCpu: []
    property var processesByMemory: []
    // a row unfolded for its End choice keeps every row where it is; the list sorts again once it folds
    readonly property RequestSet _holdRequests: RequestSet {}
    function holdProcessOrder(owner, wanted: bool): void {
        root._holdRequests.set(owner, wanted)
    }
    property var _listLast: null
    property real _pageKb: 4
    on_ListWantedChanged: {
        if (!root._listWanted) {
            root._listRelease.restart()
            return
        }
        root._listRelease.stop()
        root._sampleList()
        root._listPrime.restart()
    }
    // kept past the closing panel's fade: emptied at once, the list collapsed to a line in front of you
    property Timer _listRelease: Timer {
        interval: 400
        onTriggered: {
            root._listLast = null
            root.processesByCpu = []
            root.processesByMemory = []
            root.ending = ""
            root.endAsked = ""
            root.endRefused = ""
        }
    }
    // a second read soon after the first, so the CPU column fills before the steady two-second beat
    property Timer _listPrime: Timer { interval: 300; onTriggered: root._sampleList() }
    property Timer _listPoll: Timer { interval: 2000; repeat: true; running: root._listWanted; onTriggered: root._sampleList() }
    function _sampleList(): void {
        if (_listProc.running || !root._listWanted) return
        // the page size first: 16 KiB on some ARM laptops, so rss pages are not always 4 KiB
        _listProc.exec(["sh", "-c", "getconf PAGESIZE 2>/dev/null || echo 4096; cat /proc/stat /proc/[0-9]*/stat 2>/dev/null; "
            + "grep -s '' /proc/[0-9]*/statm; "
            // the first words of what each interpreter runs, which is the program a person knows
            + "f=$(grep -lsE '" + root._interpreters.source + "' /proc/[0-9]*/comm | sed 's/comm$/cmdline/'); "
            + "[ -z \"$f\" ] || grep -saHzm8 '' $f | tr '\\0\\n' '\\n '"])
    }
    BoundedProcess {
        id: _listProc
        timeoutMs: 3000
        stdout: StdioCollector { id: _listOut }
        onExited: {
            if (_listProc.timedOut || !root._listWanted) return
            const text = _listOut.text
            const cut = text.indexOf("\n")
            const page = Number(text.slice(0, cut))
            if (page > 0) root._pageKb = page / 1024
            const sample = root.processSample(text.slice(cut + 1))
            const groups = root.processGroups(root._listLast, sample, root._pageKb)
            root._listLast = sample
            const listed = key => groups.some(group => group.key === key)
            if (root.ending.length > 0 && Date.now() - root._endSentMs >= Metrics.confirmGuardMs) {
                root.endAsked = root.ending
                root.ending = ""
            }
            if (!listed(root.endAsked)) root.endAsked = ""
            const held = root._holdRequests.active
            root.processesByCpu = root.topGroups(groups, "cpu", 5, sample,
                held ? root.processesByCpu.map(row => row.key) : null)
            root.processesByMemory = root.topGroups(groups, "memKb", 5, sample,
                held ? root.processesByMemory.map(row => row.key) : null)
        }
        Component.onDestruction: running = false
    }

    // the row asked to quit; the one still listed a moment later, which offers a forced stop: at once, a double-click
    // killed a program that was closing; and the one a signal could not reach, another user's
    property string ending: ""
    property real _endSentMs: 0
    property string endAsked: ""
    property string endRefused: ""
    property string _endKey: ""
    // ending the compositor or the session manager would end the session with it
    function keepsSession(name: string): bool {
        return /^(Hyprland|niri|umbriel|sway|labwc|river|wayfire|mango|systemd)$/.test(name)
    }
    function endCommand(pids, force: bool): var {
        // a process that left on its own is no failure; one still there was not ours to signal
        return ["sh", "-c", "s=$1; shift; r=0; for p; do kill -s \"$s\" \"$p\" 2>/dev/null || "
            + "{ [ -d \"/proc/$p\" ] && r=1; }; done; exit $r", "sh", force ? "KILL" : "TERM"].concat(pids.map(String))
    }
    function endProcesses(row, force: bool): void {
        if (!row || !row.endable || _endProc.running) return
        root.endRefused = ""
        root._endKey = row.key
        _endProc.exec(root.endCommand(row.pids, force))
    }
    BoundedProcess {
        id: _endProc
        timeoutMs: 3000
        onExited: code => {
            if (_endProc.completedSuccessfully(code)) {
                root.ending = root._endKey
                root._endSentMs = Date.now()
            } else root.endRefused = root._endKey
            // the next read shows it gone well inside the two-second beat
            if (root._listWanted) root._listPrime.restart()
        }
        Component.onDestruction: running = false
    }
    function sizeText(kb: real): string {
        if (!isFinite(kb) || kb <= 0) return ""
        const units = ["K", "M", "G", "T"]
        let v = kb, i = 0
        while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
        const tenths = Math.round(v * 10) / 10
        return (tenths < 10 ? tenths.toFixed(1) : String(Math.round(v))) + units[i]
    }
    // Firefox and its kin name each tab's process for its job ("Isolated Web Co") and start them from a fork server: the
    // browser that runs them, or the process itself. As rows of their own they hid what the browser really holds, and
    // End on them killed every tab
    readonly property var _geckoJobs: /^(forkserver|Web Content|Isolated (Web Co|Servic)|WebExtensions|Privileged Cont|file:\/\/ Content|WebCOOP\+COEP Co|(RDD|Utility|Socket|GPU) Process)$/
    function programOf(processes, id: string): string {
        let at = id
        for (let depth = 0; depth < 4 && processes[at] && root._geckoJobs.test(processes[at].name); depth++) at = processes[at].ppid
        // left behind by a crash, they belong to the session's systemd, which runs no browser
        return processes[at] && processes[at].name !== "systemd" ? at : id
    }
    // programs that share a runtime share its process name too: one row for all of them wore one's name, and End on it
    // ended every other with it. Each tree is a program of its own
    readonly property var _runtimes: /^(electron[0-9]*|java)$/
    readonly property var _interpreters: /^(node|nodejs|bun|deno|python[0-9.]*|ruby|perl|php)(-MainThread)?$/
    function programTitle(process): string {
        return process?.cmdline ? root.commandName(process.cmdline, process.name) : process?.name ?? ""
    }
    function appRootOf(processes, id: string): string {
        let at = id
        for (let depth = 0; depth < 32 && processes[processes[at].ppid]?.name === processes[id].name; depth++) {
            // a script that starts another is not that other; a worker with no script of its own belongs to its parent
            const runs = root.programTitle(processes[at])
            if (runs !== processes[at].name && runs !== root.programTitle(processes[processes[at].ppid])) break
            at = processes[at].ppid
        }
        return at
    }
    // a program's processes sum into one row under the name they share, a browser's tabs into the browser's
    function processGroups(last, next, pageKb: real): var {
        if (!next) return []
        const span = last && last.cpus === next.cpus ? next.total - last.total : 0
        const groups = Object.create(null)
        // the shell itself under its own name, apart from any other Quickshell running
        const self = String(Quickshell.processId)
        for (const id in next.processes) {
            const p = next.processes[id]
            const before = span > 0 ? last.processes[id] : null
            const cpu = before && before.started === p.started ? Math.max(0, p.ticks - before.ticks) / span : 0
            const memKb = Math.max(0, p.rss) * pageKb
            // kernel threads hold no memory of their own; one shows only while it works
            if (memKb <= 0 && cpu <= 0) continue
            const main = root.programOf(next.processes, id)
            const name = next.processes[main].name
            const app = root._runtimes.test(name) || root._interpreters.test(name) ? root.appRootOf(next.processes, main) : ""
            const key = id === self ? "\u0000self" : name + app
            const g = groups[key] ?? (groups[key] = { key: key, name: id === self ? "Silere" : name, self: id === self,
                pid: Number(app || main), pids: [], cpu: span > 0 ? 0 : -1, memKb: 0, count: 0 })
            if (span > 0) g.cpu += cpu
            g.memKb += memKb
            g.count++
            // only the browser itself is asked to end; its tab processes leave with it
            if (main === id) g.pids.push(Number(id))
        }
        return Object.values(groups)
    }
    // the first few by one measure, named as their launcher names them where they own a window; one started under a
    // window's process (a browser's tabs behind its fork server, a build in a terminal) keeps its own name and says whose
    // `held` names the rows to keep, in their order, ahead of the busiest
    function topGroups(groups, by: string, count: int, sample, held = null): var {
        const processes = sample ? sample.processes : null
        let ownerId = ""
        const owners = Object.create(null)
        for (const w of Compositor.toplevels || []) if (w && w.pid > 0 && w.appId) owners[w.pid] = String(w.appId)
        const ownerOf = pid => {
            let at = processes && processes[pid] ? processes[pid].ppid : ""
            for (let depth = 0; depth < 32 && at && processes[at]; depth++) {
                if (owners[at]) {
                    ownerId = owners[at]
                    return root.appNamed(owners[at], Compositor.toplevels)
                }
                at = processes[at].ppid
            }
            return ""
        }
        // always `count` rows, or the panel changes height under the pointer: with no CPU figures yet the largest lead
        const kept = (held ?? []).map(key => groups.find(g => g.key === key)).filter(g => g)
        const rest = groups.filter(g => kept.indexOf(g) < 0).sort((a, b) => b[by] - a[by] || b.memKb - a.memKb)
        return kept.concat(rest).slice(0, count).map(g => {
            const appId = g.self ? "" : root.windowApp(processes, g.pid, "", Compositor.toplevels)
            const app = root.appNamed(appId, Compositor.toplevels)
            ownerId = ""
            const owner = app.length > 0 || g.self ? "" : ownerOf(g.pid)
            // the icon of the app it is, or runs under
            return { key: g.key, name: app.length > 0 ? app : SafeText.singleLineText(root.programTitle(processes?.[g.pid]) || g.name, 32), owner: owner,
                cpu: g.cpu, memKb: g.memKb, count: g.count, pids: g.pids, endable: !g.self && !root.keepsSession(g.name),
                appId: app.length > 0 ? appId : owner.length > 0 ? ownerId : "" }
        })
    }

    readonly property real memPct:     memTotalKb > 0 ? (memTotalKb - memAvailKb) / memTotalKb : 0
    // as df counts it: blocks reserved for root are neither used nor available to the user
    readonly property real diskPct:    diskUsedKb + diskAvailKb > 0 ? diskUsedKb / (diskUsedKb + diskAvailKb) : 0

    // 0 calm, 1 above 75%, 2 above 90%; each band lets go three points under its line, so a reading
    // that sits on one holds its tint instead of blinking it on every poll. Shared so the bar and Home agree
    function usageLevel(pct: real, was: int): int {
        const enter = pct > 0.9 ? 2 : pct > 0.75 ? 1 : 0
        return Math.max(enter, Math.min(was, pct > 0.87 ? 2 : pct > 0.72 ? 1 : 0))
    }
    property int memLevel: 0
    property int diskLevel: 0
    onMemPctChanged: memLevel = usageLevel(memPct, memLevel)
    // a disk fills for months: amber past 90%, and red only where the low-disk alert speaks. By share alone, 100 GB free
    // on a 1 TB disk read as an emergency
    function diskLevelFor(pct: real, availKb: real, totalKb: real, was: int): int {
        return totalKb > 0 && availKb < Math.min(SystemAlerts.diskLowKb, totalKb * 0.05) ? 2 : pct > (was > 0 ? 0.87 : 0.9) ? 1 : 0
    }
    onDiskPctChanged: diskLevel = diskLevelFor(diskPct, diskAvailKb, diskTotalKb, diskLevel)

    readonly property string uptimeLabel: {
        if (uptimeSecs <= 0) return "—"
        const s = Math.floor(uptimeSecs)
        if (s < 60) return s + "s"
        const d = Math.floor(s / 86400)
        const h = Math.floor((s % 86400) / 3600)
        const m = Math.floor((s % 3600) / 60)
        if (d > 0) return d + "d " + h + "h"
        if (h > 0) return h + "h " + m + "m"
        return m + "m"
    }

    property bool _active: false
    // home's System card, or the same card where another surface shows it (the system monitor's dropdown)
    readonly property RequestSet _cardRequests: RequestSet {}
    function requestReadings(owner, wanted: bool): void {
        root._cardRequests.set(owner, wanted)
    }
    readonly property bool _homeWanted: (MenuState.homeActive || root._cardRequests.active) && !Idle.isIdle
    readonly property bool monitorHasReadings: ShellSettings.systemShowCpu || ShellSettings.systemShowMemory
        || (ShellSettings.systemShowTemp && !CpuTemp.sensorMissing)
    // the bar's monitor reads only /proc; disk and uptime stay with Home, so the bar never spawns df
    // Motion.barCovered: a fullscreen window covers the only bar, and a game's input keeps the session from idling for hours
    readonly property bool _barWanted: ShellSettings.barShowSystem
        && (ShellSettings.systemShowCpu || ShellSettings.systemShowMemory)
        && !Idle.isIdle && !OverviewState.active && !Motion.barCovered
    readonly property bool _wanted: _homeWanted || _barWanted
    readonly property bool _cpuWanted: _homeWanted || (_barWanted && ShellSettings.systemShowCpu)
    readonly property bool _memoryWanted: _homeWanted || (_barWanted && ShellSettings.systemShowMemory)

    on_WantedChanged: {
        if (_wanted) {
            root._releaseHold.stop()
            _startDelay.restart()
        } else {
            _startDelay.stop()
            if (root._active) root._releaseHold.restart()
            else root._deactivate()
        }
    }
    // the moment Home starts fading out, on a close or a tab switch, it stops wanting these: clearing then
    // blanked its tiles (CPU to a dash, its wave, the busiest process) on the first frame of the fade
    property Timer _releaseHold: Timer { interval: 300; onTriggered: if (!root._wanted) root._deactivate() }
    property Timer _topRelease: Timer { interval: 300; onTriggered: if (!root._topWanted) root._clearTop() }
    on_HomeWantedChanged: {
        if (!root._active) return
        if (root._homeWanted) root._refreshSlow()
        else _uptimePoll.stop()
    }
    on_CpuWantedChanged: {
        if (!root._active || !root._cpuWanted) return
        root._clearCpuSample()
        _cpuPrime.restart()
    }
    on_MemoryWantedChanged: if (!root._memoryWanted) root._vmstat = ""

    function _activate(): void {
        if (_active) return
        _active = true
        cpuReady = false
        if (_homeWanted) _refreshSlow()
        // the file loads as soon as it has a reader; prime a second sample so CPU appears quickly
        if (root._cpuWanted) _cpuPrime.restart()
    }

    function _deactivate(): void {
        root._releaseHold.stop()
        _startDelay.stop()
        _cpuPrime.stop()
        _uptimePoll.stop()
        _active = false
        root._clearCpuSample()
        root._clearTop()
        if (_slowProc.running) _slowProc.running = false
    }

    // created lazily on first open, after open already flipped true, catch that missed edge
    Component.onCompleted: if (_wanted) _startDelay.restart()

    Timer { id: _startDelay; interval: 120; onTriggered: root._activate() }
    Timer { id: _cpuPrime; interval: 250; onTriggered: if (root._active && root._cpuWanted) _statFile.reload() }
    property Timer _topPrime: Timer { interval: 1000; onTriggered: if (root._topWanted) root._sampleTop() }
    Timer { id: _uptimePoll; onTriggered: if (root._active && root._homeWanted) _uptimeFile.reload() }

    // on battery the resting rings redraw the bar for every point they move, about half of what the shell costs then:
    // a slower look while nothing but the bar reads them
    readonly property int fastMs: Battery.onBattery && !root._homeWanted && !root._topRequests.active ? 5000 : 2000
    onFastMsChanged: if (root.fastMs === 2000) root._refreshFast()
    Timer {
        interval: root.fastMs
        repeat: true
        running: root._active
        onTriggered: root._refreshFast()
    }

    Timer {
        id: _slowPoll
        interval: root._diskRefreshMs
        repeat: true
        running: root._active && root._homeWanted
        onTriggered: root._refreshSlow()
    }

    FileView {
        id: _meminfoFile
        path: root._active && root._memoryWanted ? "/proc/meminfo" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: if (root._memoryWanted) root._applyMeminfo(_meminfoFile.text())
        onLoadFailed: if (root._active && root._memoryWanted) {
            root.memTotalKb = 0; root.memAvailKb = 0
            root.swapTotalKb = 0; root.swapUsedKb = 0
        }
    }

    // absent before the kernel counted this pool, which leaves the reading as MemAvailable gives it
    FileView {
        id: _vmstatFile
        path: root._active && root._memoryWanted ? "/proc/vmstat" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: if (root._memoryWanted) root._vmstat = _vmstatFile.text()
        onLoadFailed: root._vmstat = ""
    }

    // absent on a kernel built without PSI, which simply leaves swap unreported
    FileView {
        id: _pressureFile
        path: root._active && root._memoryWanted ? "/proc/pressure/memory" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: if (root._memoryWanted) root._applyPressure(_pressureFile.text())
        onLoadFailed: if (root._active && root._memoryWanted) root._applyPressure("")
    }

    FileView {
        id: _uptimeFile
        path: root._active && root._homeWanted ? "/proc/uptime" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: if (root._homeWanted) root._applyUptime(_uptimeFile.text())
        onLoadFailed: {
            if (!root._active || !root._homeWanted) return
            _uptimePoll.interval = 2000
            _uptimePoll.restart()
        }
    }

    FileView {
        id: _statFile
        path: root._active && root._cpuWanted ? "/proc/stat" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: if (root._cpuWanted) root._applyCpuStat(_statFile.text())
        onLoadFailed: if (root._active && root._cpuWanted) root._clearCpuSample()
    }

    function _refreshFast(): void {
        if (!_active) return
        if (root._memoryWanted) {
            _vmstatFile.reload()
            _meminfoFile.reload()
            _pressureFile.reload()
        }
        if (root._cpuWanted) _statFile.reload()
        // the process table on every other tick: a spawn and a ~100 KB parse, for a name that needs no 2 s cadence
        root._topSkip = !root._topSkip
        if (root._topWanted && !root._topSkip) root._sampleTop()
    }
    property bool _topSkip: false

    property string _vmstat: ""

    // freed GPU buffers the driver keeps and hands back under pressure. MemAvailable leaves them out, which
    // read as a third of all memory in use on a desktop with free GB to spare
    function gpuReclaimKb(vmstat: string, mem: string): real {
        const reclaim = vmstat.match(/^nr_gpu_reclaim (\d+)$/m)
        if (!reclaim) return 0
        // vmstat counts pages; page tables are the one figure both files give, so their ratio is the page size
        const tablesKb = mem.match(/^PageTables:\s+(\d+)/m)
        const tablePages = vmstat.match(/^nr_page_table_pages (\d+)$/m)
        const pageKb = tablesKb && tablePages && Number(tablePages[1]) > 0
            ? Math.max(1, Math.round(Number(tablesKb[1]) / Number(tablePages[1]))) : 4
        return Number(reclaim[1]) * pageKb
    }

    function _applyMeminfo(mem: string): void {
        if (!root._active) return
        const total = mem.match(/^MemTotal:\s+(\d+)/m)
        const avail = mem.match(/^MemAvailable:\s+(\d+)/m)
        const totalKb = total ? Number(total[1]) : 0
        const availKb = avail ? Number(avail[1]) : NaN
        const memTotal = isFinite(totalKb) && totalKb > 0 && isFinite(availKb) ? totalKb : 0
        // the total lands last, and goes first when the reading fails: either other way the percentage passed
        // through 100% used, and the bar's monitor grew for it and held the width for its shrink delay
        if (memTotal > 0) {
            root.memAvailKb = Math.max(0, Math.min(memTotal, availKb + root.gpuReclaimKb(root._vmstat, mem)))
            root.memTotalKb = memTotal
        } else {
            root.memTotalKb = 0
            root.memAvailKb = 0
        }
        // SwapFree, not SwapCached: cached pages are still resident, only used = total - free is pressure
        const swapTotal = mem.match(/^SwapTotal:\s+(\d+)/m)
        const swapFree = mem.match(/^SwapFree:\s+(\d+)/m)
        const swapTotalKb = swapTotal ? Number(swapTotal[1]) : 0
        const swapFreeKb = swapFree ? Number(swapFree[1]) : NaN
        root.swapTotalKb = isFinite(swapTotalKb) && swapTotalKb > 0 && isFinite(swapFreeKb) ? swapTotalKb : 0
        root.swapUsedKb = root.swapTotalKb > 0
            ? Math.max(0, Math.min(root.swapTotalKb, root.swapTotalKb - swapFreeKb)) : 0
    }

    function _applyPressure(raw: string): void {
        if (!root._active) return
        const some = raw.match(/^some avg10=([0-9.]+)/m)
        const pressure = some ? Number(some[1]) : 0
        root.memPressure = isFinite(pressure) ? pressure : 0
        root._memStalled = root.memPressure >= 10 || (root._memStalled && root.memPressure >= 5)
    }

    function _applyUptime(raw: string): void {
        if (!root._active) return
        const up = raw.trim().split(/\s+/)
        root.uptimeSecs = parseFloat(up[0]) || 0
        if (!root._homeWanted) return
        _uptimePoll.interval = root.uptimeSecs < 60 ? 2000
            : Math.max(1000, Math.ceil((60 - root.uptimeSecs % 60) * 1000) + 100)
        _uptimePoll.restart()
    }

    function _clearCpuSample(): void {
        root.cpuReady = false
        root.cpuPct = 0
        root.cpuHigh = false
        root._cpuBusySamples = 0
        root._lastCpuTotal = 0
        root._lastCpuIdle = 0
    }

    function _updateCpuLoad(): void {
        // count samples, including identical readings at 100%; property-change
        // handlers miss those, and each monitor must see the same warning
        if (root.cpuReady && root.cpuPct >= 0.90) {
            root._cpuBusySamples = Math.min(2, root._cpuBusySamples + 1)
            if (root._cpuBusySamples >= 2) root.cpuHigh = true
        } else {
            root._cpuBusySamples = 0
            if (!root.cpuReady || root.cpuPct < 0.75) root.cpuHigh = false
        }
    }

    function _cpuCounters(line: string): var {
        const fields = line.trim().split(/\s+/)
        if (fields.length < 9 || fields[0] !== "cpu") return null
        let total = 0
        for (let i = 1; i <= 8; i++) {
            if (!/^[0-9]+$/.test(fields[i])) return null
            total += Number(fields[i])
        }
        // user and nice already include the guest columns
        return isFinite(total) ? { total: total, idle: Number(fields[4]) + Number(fields[5]) } : null
    }

    function _cpuLoad(total: real, idle: real, lastTotal: real, lastIdle: real): real {
        const delta = total - lastTotal
        const idleDelta = idle - lastIdle
        // a changed accounting baseline cannot substantiate a load for this interval
        return lastTotal > 0 && delta > 0 && idleDelta >= 0 && idleDelta <= delta
            ? (delta - idleDelta) / delta : -1
    }

    function _applyCpuStat(raw: string): void {
        if (!root._active) return
        const sample = root._cpuCounters(raw.split("\n", 1)[0])
        if (!sample) {
            root._clearCpuSample()
            return
        }
        const load = root._cpuLoad(sample.total, sample.idle, root._lastCpuTotal, root._lastCpuIdle)
        root.cpuReady = load >= 0
        root.cpuPct = Math.max(0, load)
        root._lastCpuTotal = sample.total
        root._lastCpuIdle = sample.idle
        const cores = raw.match(/^cpu[0-9]+ /gm)
        root._cpuCount = cores ? cores.length : 1
        root._updateCpuLoad()
    }

    // per-process ticks against the aggregate over the same interval
    function processSample(raw: string): var {
        const lines = raw.split("\n")
        const cpu = root._cpuCounters(lines[0])
        if (!cpu) return null
        const processes = Object.create(null)
        let cpus = 0
        for (let i = 1; i < lines.length; i++) {
            const line = lines[i]
            if (line.startsWith("cpu")) {
                if (/^cpu[0-9]+ /.test(line)) cpus++
                continue
            }
            // the shared pages, its libraries and its program's own file: every process counts them as resident, so a
            // browser's thirty summed to twice what the browser holds. Both counts from here: stat's total is a rough one,
            // and less these it left a small program with nothing, as if it were a kernel thread
            const held = /^\/proc\/([0-9]+)\/statm:[0-9]+ ([0-9]+) ([0-9]+) /.exec(line)
            if (held) {
                if (processes[held[1]]) processes[held[1]].rss = held[2] - held[3]
                continue
            }
            const word = /^\/proc\/([0-9]+)\/cmdline:(.*)$/.exec(line)
            if (word) {
                if (processes[word[1]]) processes[word[1]].cmdline = (processes[word[1]].cmdline ?? "") + word[2] + "\u0000"
                continue
            }
            const open = line.indexOf(" (")
            const close = line.lastIndexOf(") ")
            if (open <= 0 || close < open) continue
            const pid = line.slice(0, open)
            // one that has exited and waits for its parent uses nothing, though leaving can cost it a last tick
            if (!/^[0-9]+$/.test(pid) || line.charAt(close + 2) === "Z") continue
            // fields 4, 14, 15, 22 and 24: the parent, user ticks, system ticks, the process start time and its
            // resident pages
            const fields = /^[^ ]+ (\d+) (?:[^ ]+ ){9}(\d+) (\d+) (?:[^ ]+ ){6}(\d+)(?: \d+ (-?\d+))?(?: |$)/
                .exec(line.slice(close + 2))
            if (!fields) continue
            const ticks = Number(fields[2]) + Number(fields[3])
            if (isFinite(ticks)) processes[pid] = { ticks: ticks, started: fields[4], ppid: fields[1],
                rss: Number(fields[5] || 0), name: line.slice(open + 2, close) }
        }
        return { total: cpu.total, idle: cpu.idle, cpus: Math.max(1, cpus), processes: processes }
    }

    function busiestProcess(last, next): var {
        if (!last || !next || last.cpus !== next.cpus) return null
        const load = root._cpuLoad(next.total, next.idle, last.total, last.idle)
        if (load < 0) return null
        let pid = "", most = 0
        for (const id in next.processes) {
            const before = last.processes[id]
            const after = next.processes[id]
            if (!before || before.started !== after.started) continue
            const used = after.ticks - before.ticks
            if (used > most) { most = used; pid = id }
        }
        if (pid.length === 0) return null
        const share = Math.min(1, most / (next.total - last.total))
        const process = next.processes[pid]
        return { pid: Number(pid), started: process.started, name: SafeText.singleLineText(process.name, 32),
            share: share, cores: share * next.cpus, load: load }
    }

    // a busy machine, or one process holding a core, for two samples in a row; it eases out under a lower line
    function topSamplesAfter(busiest, cpuPct: real, samples: int): int {
        if (!busiest) return 0
        if (cpuPct >= 0.5 || busiest.cores >= 0.9) return Math.min(2, samples + 1)
        return samples >= 2 && (cpuPct >= 0.35 || busiest.cores >= 0.6) ? 2 : 0
    }
    // a process uses at most what the whole machine does, so under topSamplesAfter's lower line no name can show or stay
    function topPossible(ready: bool, cpuPct: real, cpus: int): bool {
        return ready && (cpuPct >= 0.35 || cpuPct * Math.max(1, cpus) >= 0.6)
    }

    // comm is cut at 15 and Node and Firefox rename their main threads ("node-MainThread"); a whole comm stays,
    // since Steam's helpers start from a launcher path ending in "exe"
    function commandName(cmdline: string, comm: string): string {
        let argv = String(cmdline || "").split("\u0000").filter(arg => arg.length > 0)
        // Firefox joins its arguments into one string: its path, then flags. A lone path can hold a space
        // ("…/common/Some Game/game"), and a title a program wrote ("sshd: user@pts/0") has no path at all
        if (argv.length === 1 && /^\/\S+\s+-/.test(argv[0])) argv = argv[0].split(/\s+/)
        if (argv.length === 0 || /\s/.test(argv[0])) return comm
        const base = arg => arg.split(/[\\/]/).pop()
        const interpreter = /^(node|nodejs|bun|deno|python[0-9.]*|ruby|perl|php|bash|sh)$/
        // a login shell's argv[0] is its name after a dash: as an interpreter's own, "-bash" was shown as the name
        let name = base(argv[0]).replace(/^-/, "")
        // past its options, to the script or the module it runs; code handed over on the line has no name
        const at = argv.findIndex((arg, i) => i > 0 && !arg.startsWith("-"))
        if (interpreter.test(name) && at > 0 && !/^(-c|-e|-p|--eval|--print)$/.test(argv[at - 1])) name = base(argv[at])
        if (name.length === 0 || name === comm) return comm
        // wine names a Windows program's process after its main thread ("Main"), so the .exe its command line runs wins
        const cut = comm.length >= 15 || name.startsWith(comm) || interpreter.test(comm) || /\.exe$/i.test(name)
        return cut ? SafeText.singleLineText(name, 32) : comm
    }
    // the app a busy process works for: the window it owns, or the nearest window up its parents when that one runs
    // the same program (a browser's content process, an Electron renderer). Another program's window, a terminal's,
    // leaves a build or a script under its own name
    function windowApp(processes, pid: int, program: string, windows): string {
        if (!processes || !processes[pid] || !windows || windows.length === 0) return ""
        const owners = Object.create(null)
        for (const w of windows) if (w && w.pid > 0 && w.appId) owners[w.pid] = String(w.appId)
        const names = [processes[pid].name, String(program || "").slice(0, 15)]
        let at = String(pid)
        for (let depth = 0; depth < 32 && processes[at]; depth++) {
            const appId = owners[at]
            if (appId) return at === String(pid) || names.indexOf(processes[at].name) >= 0 ? appId : ""
            at = processes[at].ppid
        }
        return ""
    }
    // as its launcher names it ("Firefox"); a game under Proton has no launcher entry, so by its window's title. Its
    // process is called after the engine's main thread, which made every Unity game "Unity Main Thre"
    function appNamed(appId: string, windows): string {
        if (appId.length === 0) return ""
        const name = IconResolver.namelessGame(appId) ? (windows || []).find(w => w && w.appId === appId)?.title
            : IconResolver.appEntry(appId)?.name
        return SafeText.singleLineText(name ?? "", 32)
    }
    function _nameFor(pid: int, comm: string, program: string): string {
        const app = root.appNamed(root.windowApp(root._topLast ? root._topLast.processes : null, pid, program,
            Compositor.toplevels), Compositor.toplevels)
        return app.length > 0 ? app : program.length > 0 ? program : comm
    }
    // read for the first busy sample's pick, so the name is there when the second one shows it
    property int _cmdlinePid: 0
    property string _cmdlineStart: ""
    property string _cmdlineComm: ""
    property int _cmdNamePid: 0
    property string _cmdName: ""
    FileView {
        id: _cmdlineFile
        path: root._cmdlinePid > 0 ? "/proc/" + root._cmdlinePid + "/cmdline" : ""
        blockLoading: false
        blockAllReads: false
        printErrors: false
        onLoaded: {
            root._cmdNamePid = root._cmdlinePid
            root._cmdName = root.commandName(_cmdlineFile.text(), root._cmdlineComm)
            if (root.topShown && root.topPid === root._cmdNamePid && root._cmdName.length > 0)
                root.topName = root._nameFor(root._cmdNamePid, root._cmdlineComm, root._cmdName)
        }
        onLoadFailed: root._cmdNamePid = 0
    }

    function _applyTop(sample): void {
        const busiest = root.busiestProcess(root._topLast, sample)
        root._topLast = sample
        root._topSamples = root.topSamplesAfter(busiest, busiest?.load ?? 0, root._topSamples)
        root.topShown = root._topSamples >= 2
        if (busiest && (busiest.pid !== root._cmdlinePid || busiest.started !== root._cmdlineStart
                || busiest.name !== root._cmdlineComm)) {
            root._cmdNamePid = 0
            root._cmdlineStart = busiest.started
            root._cmdlineComm = busiest.name
            if (busiest.pid === root._cmdlinePid) _cmdlineFile.reload()
            else root._cmdlinePid = busiest.pid
        }
        root.topName = !root.topShown ? ""
            : root._nameFor(busiest.pid, busiest.name, root._cmdNamePid === busiest.pid ? root._cmdName : "")
        root.topPid = root.topShown ? busiest.pid : 0
    }

    function _startTop(): void {
        if (!root._topPossible) return
        root._sampleTop()
        root._topPrime.restart()
    }

    function _sampleTop(): bool {
        if (_topProc.running || !root._topPossible) return false
        _topProc.exec(["sh", "-c", "exec cat /proc/stat /proc/[0-9]*/stat 2>/dev/null"])
        return true
    }

    function _clearTop(): void {
        root._topPrime.stop()
        if (_topProc.running) _topProc.running = false
        root._topLast = null
        root._topSamples = 0
        root.topShown = false
        root.topName = ""
        root.topPid = 0
        root._cmdlinePid = 0
        root._cmdlineStart = ""
        root._cmdlineComm = ""
        root._cmdNamePid = 0
    }

    BoundedProcess {
        id: _topProc
        timeoutMs: 3000
        stdout: StdioCollector { id: _topOut }
        onExited: if (!_topProc.timedOut && root._topWanted) root._applyTop(root.processSample(_topOut.text))
        Component.onDestruction: running = false
    }

    function _refreshSlow(): void {
        if (_slowProc.running) return
        const elapsed = Date.now() - root._lastDiskReadMs
        if (root._lastDiskReadMs > 0 && elapsed >= 0 && elapsed < root._diskRefreshMs) {
            _slowPoll.interval = Math.max(1000, root._diskRefreshMs - elapsed)
            _slowPoll.restart()
            return
        }
        _slowPoll.interval = root._diskRefreshMs
        _slowProc.exec(["df", "-Pk", "/", Quickshell.env("HOME") || "/"])
    }

    function _applyDiskStat(raw: string): bool {
        if (!root._active) return false
        const pick = SystemAlerts.dfRows(raw).reduce((a, b) =>
            !a || b.used / Math.max(1, b.used + b.avail) > a.used / Math.max(1, a.used + a.avail) ? b : a, null)
        if (!pick) return false
        root.diskTotalKb = pick.total
        // the free space first: a used figure beside none reads as a full disk for a moment
        root.diskAvailKb = pick.avail
        root.diskUsedKb = pick.used
        root.diskMount = pick.mount
        root._lastDiskReadMs = Date.now()
        _slowPoll.interval = root._diskRefreshMs
        _slowPoll.restart()
        return true
    }

    BoundedProcess {
        id: _slowProc
        timeoutMs: 5000
        environment: ({ "LC_ALL": "C" })
        stdout: StdioCollector { id: _diskOut }
        onExited: code => {
            if (code === 0 && !_slowProc.timedOut) root._applyDiskStat(_diskOut.text)
        }
        Component.onDestruction: running = false
    }
}
