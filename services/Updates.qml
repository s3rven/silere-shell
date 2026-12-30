pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int  count: 0
    property int  repoCount: 0
    property int  aurCount: 0
    // kept between its own checks: flathub's summary is megabytes, so it is fetched every few hours, not every hour
    property int  flatpakCount: 0
    property var  _flatpakRows: []
    property real _flatpakCheckedMs: 0
    readonly property real _flatpakEveryMs: 6 * 3600000
    readonly property string sourcesText: root.aurCount <= 0 && root.flatpakCount <= 0 ? ""
        : [root.repoCount + " from repos"].concat(root.aurCount > 0 ? [root.aurCount + " from the AUR"] : [],
            root.flatpakCount > 0 ? [root.flatpakCount + " from Flatpak"] : []).join(", ")
    // rebuilt only on a completed check, never bound per frame; capped so a long-neglected system can't build a huge model
    property var  packages: []
    readonly property int _maxDetail: 80
    property bool ready: false
    property bool lastFailed: false
    property string lastError: ""
    // retries and timeouts leave the timestamp of the displayed results intact
    property real lastCheckMs: 0
    property bool backgroundDeferred: false
    property bool _automaticCheck: false
    property bool _discardResult: false
    // a check fails for a night offline as readily as for a wedged package database; only a failure that outlives a retry says the checker itself is broken
    property int  _failStreak: 0
    property real _nowMs: 0
    property string _sourceKey: ""

    readonly property bool enabled: ShellSettings.updatesWidget
    readonly property bool _online: !Network.toolAvailable || Network.connected
    readonly property bool aurHelperAvailable: SystemTools.hasParu || SystemTools.hasYay

    readonly property string _repoManager: {
        if (!SystemTools.ready) return ""
        switch (SystemTools.packageFamily) {
        case "pacman": return SystemTools.hasCheckupdates ? "pacman" : ""
        case "apt":    return SystemTools.hasApt ? "apt" : ""
        case "dnf":    return SystemTools.hasDnf ? "dnf" : ""
        case "zypper": return SystemTools.hasZypper ? "zypper" : ""
        case "xbps":   return SystemTools.hasXbps ? "xbps" : ""
        }
        if (SystemTools.hasCheckupdates) return "pacman"
        if (SystemTools.hasApt)          return "apt"
        if (SystemTools.hasDnf)          return "dnf"
        if (SystemTools.hasZypper)       return "zypper"
        if (SystemTools.hasXbps)         return "xbps"
        return ""
    }
    readonly property bool canConfigureAur: SystemTools.ready && root.aurHelperAvailable
        && (SystemTools.packageFamily === "pacman" || (SystemTools.packageFamily.length === 0
            && (root._repoManager === "pacman" || root._repoManager.length === 0)))
    // the helper is the only checker here: including AUR packages is what makes tracking possible at all
    readonly property bool aurOnly: root.canConfigureAur && root._repoManager.length === 0
    readonly property string manager: root._managerFor(ShellSettings.updatesIncludeAur)
    function _managerFor(includeAur: bool): string {
        return root._repoManager || (root.canConfigureAur && includeAur ? "aur" : "")
    }
    readonly property bool   supported:  manager.length > 0
    readonly property bool   available:  enabled && supported && count > 0
    // an update to run: packages wait, or the lists that would name them are too old to say
    readonly property bool   canUpgrade: available || (enabled && supported && listsStale)
    readonly property bool   checkBroken: enabled && supported && lastFailed && _failStreak >= 2
    readonly property bool   isChecking: _proc.running
    // a check someone asked for; the startup and hourly ones run unseen until they find something
    readonly property bool   manualCheck: _proc.running && !root._automaticCheck
    // not the arrows: the Silere update widget draws those, and both could be on the bar at once
    readonly property string icon:      (manager === "pacman" || manager === "aur") ? "󰮯" : "󰏗"
    readonly property string label:     count + (count === 1 ? " update" : " updates")
    readonly property string managerLabel: {
        switch (manager) {
        case "pacman":
            if (ShellSettings.updatesIncludeAur && SystemTools.hasParu) return "pacman + paru"
            if (ShellSettings.updatesIncludeAur && SystemTools.hasYay)  return "pacman + yay"
            return "pacman"
        case "aur":    return SystemTools.hasParu ? "paru" : "yay"
        case "apt":    return "apt"
        case "dnf":    return "dnf"
        case "zypper": return "zypper"
        case "xbps":   return "xbps"
        }
        return SystemTools.ready ? "Unsupported" : "Detecting…"
    }
    readonly property string statusText: upgrading ? upgradeText
        : upgradeError.length > 0 ? upgradeError
        : isChecking ? "Checking"
        : lastFailed ? "Check failed"
        : !enabled ? "Disabled"
        : !SystemTools.ready ? "Detecting"
        : !supported ? "Unsupported"
        : ready ? (count > 0 ? label : root.listsStale ? "Package lists are old" : "Up to date")
        : root.backgroundDeferred ? "Paused on metered connection" : "Waiting"
    readonly property string lastCheckedText: DateTime.agoText(lastCheckMs, _nowMs)
    readonly property string lastCheckLabel: lastCheckedText.length > 0
        ? "Checked " + lastCheckedText : ""

    // "Checked … ago" is as old as the last look: Settings refreshes it below, the pill's dropdown as it opens
    function touchNow(): void { root._nowMs = Date.now() }

    Timer {
        interval: 60000
        repeat: true
        running: MenuState.settingsActive && MenuState.settingsSection === "updates"
        onTriggered: root.touchNow()
    }
    Connections {
        target: MenuState
        function onOpenChanged() { if (MenuState.open) root.touchNow() }
        function onSettingsSectionChanged() { root.touchNow() }
    }

    function _limit(seconds: int, command: string): string {
        // TERM is advisory: a package helper can hold its capture open past it
        // -k, not --kill-after: busybox timeout has no long option
        return SystemTools.hasTimeout
            ? ("timeout -k 2 " + seconds + " " + command) : command
    }

    // paru lists IgnorePkg packages too, tagged " [ignored]" (translated outside the C locale); checkupdates and
    // yay leave them out. yay's own "[3d]" age tag is also bracketed, so only the exact tag is dropped
    function _dropIgnored(variable: string): string {
        return variable + "=$(printf '%s\\n' \"$" + variable + "\" | grep -v ' \\[ignored\\]$'); "
    }

    function _countFrom(text: string): int {
        const first = String(text ?? "").split("\n")[0].trim()
        // the count line is emitted by our own wrapper. Reject partial parses, signs and implausibly large values before they reach geometry or AT
        if (!/^[0-9]{1,6}$/.test(first)) return -1
        const value = Number(first)
        return isFinite(value) && value <= 100000 ? value : -1
    }

    // head bounds the lines, not their width: one runaway line reached the collector whole
    function _head(lines: int): string {
        return "head -n " + lines + " | cut -c1-1024"
    }

    function _safeError(value): string {
        return SafeText.singleLineText(value, 512)
    }

    function sourceIdentity(managerName: string, includeAur: bool,
            hasParu: bool, hasYay: bool): string {
        let helper = ""
        if ((managerName === "pacman" && includeAur) || managerName === "aur")
            helper = hasParu ? "paru" : hasYay ? "yay" : ""
        return managerName + "|" + helper
    }

    function _sourceIdentity(): string {
        const includeAur = ShellSettings.updatesIncludeAur
        return root.sourceIdentity(root._managerFor(includeAur), includeAur,
            SystemTools.hasParu, SystemTools.hasYay)
    }

    function _cmd(): string {
        switch (root.manager) {
        case "pacman": {
            // checkupdates self-syncs to a private db; rc 2 = no updates, and ERR holds the last count so a network blip can't zero the badge
            const aurTool = ShellSettings.updatesIncludeAur && SystemTools.hasParu
                ? "paru" : ShellSettings.updatesIncludeAur && SystemTools.hasYay
                ? "yay" : ""
            // paru/yay use rc 1 with no output for an empty result. Any other
            // non-zero exit (especially timeout's 124) is a failed source, not
            // proof that the previously reported AUR updates disappeared
            const aur = aurTool.length > 0
                ? "aurout=$(LC_ALL=C " + root._limit(60, aurTool + " -Qua") + " 2>/dev/null); aurrc=$?; "
                  + "if [ \"$aurrc\" -ne 0 ] && { [ \"$aurrc\" -ne 1 ] || [ -n \"$aurout\" ]; }; "
                  + "then echo \"ERR " + aurTool + " check failed (exit $aurrc)\"; exit 0; fi; "
                  + root._dropIgnored("aurout")
                : "aurout=''; "
            return "out=$(" + root._limit(90, "checkupdates") + " 2>/dev/null); rc=$?; " +
                   "if [ \"$rc\" -ne 0 ] && [ \"$rc\" -ne 2 ]; then echo \"ERR checkupdates failed (exit $rc)\"; exit 0; fi; " +
                   aur +
                   "repo=$(printf '%s' \"$out\" | grep -c .); " +
                   "aur=$(printf '%s' \"$aurout\" | grep -c .); " +
                   "echo $((repo + aur)); " +
                   "echo \"SPLIT $repo $aur\"; " +
                   "printf '%s\\n' \"$out\" | " + root._head(root._maxDetail) + "; " +
                   "echo \"DETAIL AUR\"; " +
                   "printf '%s\\n' \"$aurout\" | " + root._head(root._maxDetail)
        }
        case "aur": {
            const tool = SystemTools.hasParu ? "paru" : "yay"
            // -Qu lists repository upgrades too: a package no sync database carries (pacman -Qqm) is the AUR's
            const split = (keep) => "$(printf '%s\\n' \"$out\" | awk 'NR == FNR { f[$1] = 1; next } NF && "
                + keep + "($1 in f)' <(printf '%s\\n' \"$foreign\") -)"
            return "out=$(LC_ALL=C " + root._limit(90, tool + " -Qu") + " 2>/dev/null); rc=$?; " +
                   "if [ \"$rc\" -ne 0 ] && { [ \"$rc\" -ne 1 ] || [ -n \"$out\" ]; }; " +
                   "then echo \"ERR " + tool + " check failed (exit $rc)\"; exit 0; fi; " +
                   root._dropIgnored("out") +
                   "foreign=$(pacman -Qqm 2>/dev/null); repoout=" + split("!") + "; aurout=" + split("") + "; " +
                   "repo=$(printf '%s' \"$repoout\" | grep -c .); " +
                   "aur=$(printf '%s' \"$aurout\" | grep -c .); " +
                   "echo $((repo + aur)); " +
                   "echo \"SPLIT $repo $aur\"; " +
                   "printf '%s\\n' \"$repoout\" | " + root._head(root._maxDetail) + "; " +
                   "echo \"DETAIL AUR\"; " +
                   "printf '%s\\n' \"$aurout\" | " + root._head(root._maxDetail)
        }
        case "apt":    return "out=$(LC_ALL=C " + root._limit(120, "apt-get -s -q upgrade --with-new-pkgs") + " 2>/dev/null); rc=$?; " +
                              "if [ \"$rc\" -ne 0 ]; then echo \"ERR apt check failed (exit $rc)\"; exit 0; fi; " +
                              "printf '%s\\n' \"$out\" | awk '/^Inst / { rows[++n] = $0 } " +
                              "END { print n + 0; for (i = 1; i <= n; i++) print rows[i] }' | " + root._head(root._maxDetail + 1) + "; " +
                              "echo \"LISTS $(stat -c %Y /var/lib/apt/lists 2>/dev/null)\""
        case "dnf":    return "out=$(" + root._limit(120, "dnf -q check-update") + " 2>/dev/null); rc=$?; " +
                              "if [ \"$rc\" -ne 0 ] && [ \"$rc\" -ne 100 ]; then echo \"ERR dnf check failed (exit $rc)\"; exit 0; fi; " +
                              "printf '%s\\n' \"$out\" | awk '/^Obsoleting/ { exit } NF == 3 && $1 ~ /\\./ && $3 !~ /^@/ { n++ } END { print n + 0 }'; " +
                              "printf '%s\\n' \"$out\" | " + root._head(root._maxDetail + 8)
        case "zypper": return "out=$(" + root._limit(120, "zypper -q list-updates") + " 2>/dev/null); rc=$?; " +
                              "if [ \"$rc\" -ne 0 ]; then echo \"ERR zypper check failed (exit $rc)\"; exit 0; fi; " +
                              "printf '%s\\n' \"$out\" | grep -c '^v '; " +
                              "printf '%s\\n' \"$out\" | " + root._head(root._maxDetail + 4)
        case "xbps":   return "out=$(" + root._limit(120, "xbps-install -Mun") + " 2>/dev/null); rc=$?; " +
                              "if [ \"$rc\" -ne 0 ]; then echo \"ERR xbps check failed (exit $rc)\"; exit 0; fi; " +
                              "printf '%s\\n' \"$out\" | awk '$2 == \"update\" { n++ } END { print n + 0 }'; " +
                              "printf '%s\\n' \"$out\" | " + root._head(root._maxDetail)
        }
        return "echo 0"
    }

    function _detail(out, name, from, to, aur): void {
        if (out.length >= root._maxDetail) return
        const safeName = SafeText.singleLineText(name, 256)
        const safeFrom = SafeText.singleLineText(from, 128)
        const safeTo = SafeText.singleLineText(to, 128)
        if (safeName.length === 0 || safeTo.length === 0) return
        out.push({ name: safeName, from: safeFrom, to: safeTo, aur: aur === true })
    }

    // apt compares with package lists that only `apt update` fetches, and without unattended-upgrades nothing runs it:
    // "Up to date" came from lists weeks old. The day they were fetched, 0 for a manager that fetches its own
    property real listsFetchedMs: 0
    readonly property bool listsStale: root.listsFetchedMs > 0 && root._nowMs - root.listsFetchedMs >= 7 * 86400000
    function listsFetched(text: string): real {
        const m = /^LISTS ([0-9]{9,11})$/m.exec(text)
        return m ? Number(m[1]) * 1000 : 0
    }

    function _parseDetail(text: string): void {
        const lines = text.split("\n")
        let repo = -1, aur = -1, start = 1
        const split = lines.length > 1 ? lines[1].trim() : ""
        if (split.startsWith("SPLIT ")) {
            const p = split.split(/\s+/)
            const r = parseInt(p[1]), a = parseInt(p[2])
            if (!isNaN(r) && !isNaN(a)) { repo = r; aur = a }
            start = 2
        }
        // repo lines come first, then AUR; budget for the AUR tail so a long repo list cannot crowd it out
        const repoBudget = Math.max(0, root._maxDetail - Math.max(0, aur))
        const out = []
        let seen = 0, repoShown = 0
        // a helper-only check marks its AUR rows too; only an unsplit list is all the helper's
        let aurSection = root.manager === "aur" && start === 1
        for (let i = start; i < lines.length && out.length < root._maxDetail; i++) {
            const line = lines[i].trim()
            if (line.length === 0) continue
            if (line === "DETAIL AUR") {
                aurSection = true
                continue
            }
            const parts = line.split(/\s+/)

            // checkupdates, paru and yay: name old -> new
            if (parts.length >= 4 && parts[2] === "->") {
                const isAur = aurSection || (repo >= 0 ? seen >= repo : root.manager === "aur")
                seen++
                if (!isAur) {
                    if (repoShown >= repoBudget) continue
                    repoShown++
                }
                root._detail(out, parts[0], parts[1], parts[3], isAur)
                continue
            }

            if (root.manager === "apt") {
                const m = line.match(/^Inst (\S+)\s+(?:\[([^\]]+)\]\s+)?\(([^)\s]+)/)
                if (m) root._detail(out, m[1], m[2] ?? "", m[3], false)
                continue
            }
            if (root.manager === "dnf") {
                // name.arch new-version repository; the obsoletes block repeats installed packages
                if (line.startsWith("Obsoleting")) break
                if (parts.length !== 3 || parts[0].indexOf(".") < 1 || parts[2].startsWith("@")) continue
                const name = parts[0].replace(/\.(noarch|x86_64|aarch64|i[3-6]86|ppc64le|s390x|src)$/, "")
                root._detail(out, name, "", parts[1], false)
                continue
            }
            if (root.manager === "zypper") {
                // v | repository | name | installed | available | arch
                const cols = line.split("|").map(p => p.trim())
                if (cols.length >= 6 && cols[0] === "v")
                    root._detail(out, cols[2], cols[3], cols[4], false)
                continue
            }
            if (root.manager === "xbps") {
                // pkgver action arch repository [sizes]
                const m = line.match(/^(.+)-([^-\s]+_[0-9]+)\s+update\s/)
                if (m) root._detail(out, m[1], "", m[2], false)
            }
        }
        // the list's own count, not `count`: that one also holds the Flatpak rows
        const total = Math.max(0, root._countFrom(text))
        root.repoCount = repo >= 0 ? repo : root.manager === "aur" ? 0 : total
        root.aurCount  = aur  >= 0 ? aur  : root.manager === "aur" ? total : 0
        root.packages  = out
    }

    function refresh(): void {
        root._refresh(false)
    }

    function _refresh(automatic: bool): void {
        // read the setting directly — on a manual toggle the `enabled` alias may not have re-evaluated yet
        if (!ShellSettings.updatesWidget || !supported || _proc.running || root.upgrading
                || root._discardResult) return
        // a manual check supersedes startup and recovery work too
        _initDelay.stop()
        _sourceRefresh.stop()
        _retry.stop()
        _reconnect.stop()
        root.upgradeError = ""
        root._automaticCheck = automatic
        _proc.exec(root._checkCommand(automatic))
    }

    // with an app installed, what `flatpak update` would list, runtimes too; a tab marks a result row, so a terminal
    // escape is never counted. The id leads: flatpak drops an empty last column's tab, and with name,version a
    // runtime without a version (GL drivers, codecs, the GNOME platform) went uncounted, 2 of 7 here
    function _flatpakPart(): string {
        return "\nif [ -n \"$(flatpak list --app --columns=application 2>/dev/null | head -n 1)\" ]; then "
            + "fp=$(" + root._limit(90, "flatpak remote-ls --updates --columns=application,name,version") + " </dev/null 2>/dev/null) && "
            + "{ echo \"FLATPAK $(printf '%s\\n' \"$fp\" | grep -c \"$(printf '\\t')\")\"; "
            + "printf '%s\\n' \"$fp\" | grep \"$(printf '\\t')\" | " + root._head(root._maxDetail) + "; }; "
            + "else echo 'FLATPAK 0'; fi"
    }

    function _checkCommand(automatic: bool): var {
        // without flatpak, or without an app from it, the part finds nothing and adds nothing
        // a clock set back below the last check's stamp is due too, as every other cadence here treats it
        const flatpakAge = Date.now() - root._flatpakCheckedMs
        const flatpak = !automatic || flatpakAge < 0 || flatpakAge >= root._flatpakEveryMs ? root._flatpakPart() : ""
        if (!automatic) return ["bash", "-c", root._cmd() + flatpak]
        return ["bash", "-c",
            'if . "$1" && _silere_network_metered; then printf "DEFER metered\\n"; exit 0; fi\n' + root._cmd() + flatpak,
            "silere-package-check", Quickshell.shellDir + "/scripts/lib/network.sh"]
    }

    function _acceptFlatpak(text: string): void {
        const lines = text.split("\n")
        const m = /^FLATPAK ([0-9]{1,5})$/.exec(lines[0].trim())
        if (!m) return
        const rows = []
        for (let i = 1; i < lines.length && rows.length < root._maxDetail; i++) {
            const cols = lines[i].split("\t")
            if (cols.length >= 2)
                root._detail(rows, (cols[1] || cols[0]).trim(), "", (cols[2] || "").trim() || "update", false)
        }
        root.flatpakCount = Number(m[1])
        root._flatpakRows = rows
        root._flatpakCheckedMs = Date.now()
    }

    function _refreshBackground(): void {
        if (Idle.isIdle || !root._online) return
        root._refresh(true)
    }

    function _resetDisabledState(): void {
        _initDelay.stop()
        _sourceRefresh.stop()
        _retry.stop()
        _reconnect.stop()
        if (_proc.running) {
            // it exits asynchronously: mark before stopping or a quick off/on publishes it
            root._discardResult = true
            _proc.running = false
        } else {
            root._discardResult = false
        }
        root._clearResult()
        root.backgroundDeferred = false
    }

    function _clearResult(): void {
        root.count = 0
        root.repoCount = 0
        root.aurCount = 0
        root.packages = []
        root.listsFetchedMs = 0
        root.ready = false
        root.lastCheckMs = 0
        root.lastFailed = false
        root.lastError = ""
        root.upgradeError = ""
        root._failStreak = 0
        root.flatpakCount = 0
        root._flatpakRows = []
        root._flatpakCheckedMs = 0
    }

    function _sourcePreferenceChanged(): void {
        const next = root._sourceIdentity()
        if (next === root._sourceKey) return
        root._sourceKey = next
        // inside the settings signal, its dependent manager binding can still hold the old source
        if (!root._managerFor(ShellSettings.updatesIncludeAur)) {
            root._backendChanged()
            return
        }
        _retry.stop()
        _reconnect.stop()
        const wasRunning = _proc.running
        if (wasRunning) {
            root._discardResult = true
            _proc.running = false
        }
        if (!ShellSettings.updatesIncludeAur) {
            root.count = Math.max(0, root.repoCount) + root.flatpakCount
            root.aurCount = 0
            root.packages = root.packages.filter(p => !p.aur)
        }
        if (!root.enabled) return
        root.ready = false
        if (!wasRunning) _sourceRefresh.restart()
    }

    function _backendChanged(): void {
        _initDelay.stop()
        _retry.stop()
        _reconnect.stop()
        _sourceRefresh.stop()
        const wasRunning = _proc.running
        root._discardResult = wasRunning
        if (wasRunning) _proc.running = false

        root._clearResult()

        if (root.enabled && root.supported && !wasRunning)
            _sourceRefresh.restart()
    }

    function _syncSourceBackend(): void {
        const next = root._sourceIdentity()
        if (next === root._sourceKey) return
        root._sourceKey = next

        // the startup grace stands; a later backend change replaces stale data at once
        if (root.lastCheckMs <= 0 && !root.lastFailed && !_proc.running
                && root.enabled && root.supported) {
            root.ready = false
            _initDelay.restart()
            return
        }
        root._backendChanged()
    }

    function _acceptCheckResult(code: int, text: string): void {
        if (!ShellSettings.updatesWidget) {
            root._resetDisabledState()
            return
        }
        const t = text.trim()
        if (root._automaticCheck) {
            root.backgroundDeferred = code === 0 && t === "DEFER metered"
            if (root.backgroundDeferred) return
        }
        root.touchNow()
        const cut = t.indexOf("\nFLATPAK ")
        const main = cut >= 0 ? t.substring(0, cut) : t
        const n = root._countFrom(main)
        if (code === 0 && !main.startsWith("ERR") && n >= 0) {
            if (cut >= 0) root._acceptFlatpak(t.substring(cut + 1))
            // one assignment: a dip to the repository count and back read as a rise to the update hook
            root._parseDetail(main)
            root.listsFetchedMs = root.listsFetched(main)
            root.count = n + root.flatpakCount
            root.packages = root.packages.concat(root._flatpakRows).slice(0, root._maxDetail)
            root.lastFailed = false
            root.lastError = ""
            root.lastCheckMs = root._nowMs
            root.ready = true
            root._failStreak = 0
            _retry.stop()
            _reconnect.stop()
        } else {
            root.lastFailed = true
            root.lastError = t.startsWith("ERR")
                ? root._safeError(t.substring(3).trim())
                : code !== 0 ? "Package check failed (exit " + code + ")"
                : "Package check returned an invalid count"
            root._noteFailure()
        }
    }

    BoundedProcess {
        id: _proc
        timeoutMs: 255000 // the tools' limits added up
        environment: ({ "LC_ALL": "C" })
        stdout: StdioCollector { id: _out }
        onTimeoutReached: {
            if (root._discardResult || !ShellSettings.updatesWidget) return
            root.touchNow()
            root.lastFailed = true
            root.lastError = "Package check timed out"
            root._noteFailure()
        }
        onExited: code => {
            if (root._discardResult) {
                root._discardResult = false
                _sourceRefresh.restart()
                return
            }
            if (_proc.timedOut) return
            root._acceptCheckResult(code, _out.text || "")
        }
    }

    // a kernel replaced under the running one: a module not loaded yet, a USB stick's filesystem say, fails until a
    // reboot. Arch removes the old modules with the package; Debian and Ubuntu leave a marker of their own, which a
    // libc, dbus or systemd update leaves too, with the packages that asked listed beside it; openSUSE's zypper
    // leaves another, and NixOS keeps the system it booted beside the one it switched to
    property string restartReason: ""
    readonly property bool restartNeeded: root.restartReason.length > 0
    // while the shell runs: one already waiting at its start was there before anyone could be told
    signal kernelReplaced()
    // a run started here went through, sent once it is known whether a restart is due; 0 when nothing had counted it
    signal upgraded(int count)
    property int _upgradedCount: -1
    property bool _restartAsked: false
    readonly property string _restartScript: 'r=$(cat /proc/sys/kernel/osrelease) || exit 0\n'
        + 'if [ -e "$2" ]; then if grep -qs "^linux-image" "$2.pkgs"; then echo kernel; else echo update; fi\n'
        + 'elif [ -e "$3" ]; then echo update\n'
        + 'elif [ -L "$4/booted-system/kernel" ] && [ "$(readlink "$4/booted-system/kernel")" != "$(readlink "$4/current-system/kernel")" ]; then echo kernel\n'
        + 'elif [ -d "$1" ] && [ ! -d "$1/$r" ] && [ -n "$(ls -A "$1")" ]; then echo kernel; fi'
    function restartReasonFrom(text: string): string {
        const word = String(text || "").trim()
        return word === "kernel" || word === "update" ? word : ""
    }
    BoundedProcess {
        id: _restartCheck
        timeoutMs: 5000
        command: ["sh", "-c", root._restartScript, "silere-restart-check", "/usr/lib/modules", "/run/reboot-required",
            "/run/reboot-needed", "/run"]
        stdout: StdioCollector { id: _restartOut }
        onExited: code => root._acceptRestart(_restartCheck.completedSuccessfully(code), _restartOut.text)
    }
    function _acceptRestart(read: bool, text: string): void {
        const was = root._restartAsked ? root.restartReason : "kernel"
        const installed = root._upgradedCount
        root._upgradedCount = -1
        if (read) {
            root._restartAsked = true
            root.restartReason = root.restartReasonFrom(text)
        }
        if (installed >= 0) root.upgraded(installed)
        else if (read && root.restartReason === "kernel" && was !== "kernel") root.kernelReplaced()
    }
    function checkRestart(): void {
        if (!_restartCheck.running) _restartCheck.running = true
    }
    // at start, then hourly in use: coming back from idle restarts the timer, and within the hour that asks nothing new
    property real _restartCheckedAt: 0
    readonly property Timer _restartTick: Timer {
        interval: 3600000
        repeat: true
        triggeredOnStart: true
        running: !Idle.isIdle
        onTriggered: {
            const since = Date.now() - root._restartCheckedAt
            if (since >= 0 && since < interval - 60000) return
            root._restartCheckedAt = Date.now()
            root.checkRestart()
        }
    }
    property int _countBefore: 0
    onCountChanged: {
        if (root.count < root._countBefore) root.checkRestart()
        root._countBefore = root.count
    }

    Timer {
        id: _poll
        interval: 3600000
        repeat:   true
        running:  root.enabled && root.supported && !Idle.isIdle && root._online
        onTriggered: root._refreshBackground()
    }

    // an update run outside Silere (pacman or an AUR helper in a terminal, apt, flatpak update) left the count up to an
    // hour behind, Flatpak's six. The files those runs write are watched, never read (no preload; pacman.log runs to
    // megabytes), and one check follows once the run has gone quiet. Silere's own checks write neither
    readonly property string _pacmanLog: "/var/log/pacman.log"
    readonly property string _localLog: !root.enabled ? ""
        : root.manager === "pacman" || root.manager === "aur" ? root._pacmanLog
        : root.manager === "apt" ? "/var/log/dpkg.log"
        : root.manager === "dnf" ? "/usr/lib/sysimage/rpm/rpmdb.sqlite" : ""
    readonly property string _dataHome: XdgPaths.resolveHome(
        Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HOME"), ".local/share")
    readonly property string _userFlatpakMark: root.enabled && root._dataHome.length > 0
        ? root._dataHome + "/flatpak/.changed" : ""
    function _noteLocalChange(flatpak: bool): void {
        if (flatpak) root._flatpakCheckedMs = 0
        _localChange.restart()
    }
    readonly property Timer _localChangeTimer: Timer {
        id: _localChange
        interval: 30000
        onTriggered: root._refreshBackground()
    }
    FileView {
        path: root._localLog
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: {
            root._noteLocalChange(false)
            if (root._localLog !== root._pacmanLog || _upgradeLog.running) return
            // the append that woke the watcher is already in the file when tail starts
            root._upgradeSince = Math.max(root._upgradeSince, Math.floor(Date.now() / 1000) * 1000 - 1000)
            _upgradeLog.running = true
            if (!root._terminalUpgrade) _upgradeQuiet.restart()
        }
    }
    FileView {
        path: root.enabled ? "/var/lib/flatpak/.changed" : ""
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: root._noteLocalChange(true)
    }
    FileView {
        path: root._userFlatpakMark
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: root._noteLocalChange(true)
    }

    readonly property string _upgradeStatusPath: XdgPaths.runtimeDir.length > 0
        ? XdgPaths.runtimeDir + "/silere/upgrade.status" : ""
    readonly property var upgradeArgv: {
        const helper = root._sourceIdentity().split("|")[1]
        const command = ({
            pacman: helper || "sudo pacman -Syu", aur: helper,
            apt: "sudo apt update && sudo apt upgrade", dnf: "sudo dnf upgrade", xbps: "sudo xbps-install -Su"
        })[root.manager]
        if (!command || !root._upgradeStatusPath) return []
        const updates = []
        if (root.repoCount + root.aurCount > 0 || root.flatpakCount === 0 || root.listsStale) updates.push(command)
        if (root.flatpakCount > 0) updates.push("flatpak update")
        return ["sh", "-c", 'printf running > "$1" || exit; '
            + 'trap \'printf %s "$?" > "$1"\' EXIT; trap "exit 129" HUP; trap "exit 130" INT; trap "exit 143" TERM; '
            + updates.join(" && ")
            + '; s=$?; trap - EXIT; printf %s "$s" > "$1"; printf "\\nPress Enter to close this window.\\n"; read -r _',
            "silere-package-upgrade", root._upgradeStatusPath]
    }

    readonly property var _emptyUpgrade: ({ phase: "", total: 0, done: 0, name: "", transaction: false })
    property var _upgrade: _emptyUpgrade
    property real _upgradeSince: 0
    property var _terminalArgv: []
    readonly property bool _terminalUpgrade: root._terminalArgv.length > 0
    property int _upgradeExitCode: -1
    property string upgradeError: ""
    readonly property bool upgrading: root._terminalUpgrade || root._upgrade.phase.length > 0
    readonly property string upgradeFraction: root._upgrade.transaction && root._upgrade.total > 0
        ? root._upgrade.done + "/" + root._upgrade.total : ""
    readonly property real upgradeProgress: root.upgradeFraction.length > 0
        ? root._upgrade.done / root._upgrade.total : 0
    readonly property string upgradeText: root._upgrade.phase === "Installing"
        ? "Installing" + (root.upgradeFraction.length > 0
            ? " " + root._upgrade.done + " of " + root._upgrade.total : "")
            + (root._upgrade.name.length > 0 ? " · " + root._upgrade.name : "")
        : root._upgrade.phase === "Completed" ? "Finishing" : root._upgrade.phase || "Updating"

    function parseUpgradeLine(line: string, state, total: int): var {
        const event = line.slice(line.indexOf("] ") + 2)
        if (event === "[PACMAN] synchronizing package lists")
            return Object.assign({}, root._emptyUpgrade, { phase: "Syncing" })
        if (event === "[PACMAN] starting full system upgrade")
            return Object.assign({}, root._emptyUpgrade, { phase: "Preparing", total: total })
        if (event === "[ALPM] transaction started")
            return Object.assign({}, state, { phase: "Installing", name: "", transaction: true })
        if (event === "[ALPM] transaction completed")
            return Object.assign({}, state, { phase: "Completed", name: "" })
        if (state.phase !== "Installing") return state
        const pkg = /^\[ALPM\] (?:upgraded|installed|removed|reinstalled|downgraded) (\S+)/.exec(event)
        if (pkg) return Object.assign({}, state, { done: state.done + 1, name: SafeText.singleLineText(pkg[1], 256) })
        if (state.name.length > 0 && event.startsWith("[ALPM] running '"))
            return Object.assign({}, state, { phase: "Finishing", name: "" })
        return state
    }

    function upgradeOutcome(code: int, transaction: bool): var {
        const interrupted = code === 129 || code === 130 || code === 143
        const error = code <= 0 || (interrupted && !transaction) ? ""
            : (transaction ? "Update failed" : "Update stopped") + " (exit " + code + ")"
        // one that stopped partway left packages in place too: 41 of 42 installed is a new count, and maybe a new kernel
        return { refresh: code === 0 || transaction, error: error }
    }

    function startUpgrade(argv): void {
        if (!root.canUpgrade || root.upgrading || root.isChecking || argv.length === 0) return
        root.upgradeError = ""
        root._terminalArgv = argv
        _upgradeQuiet.restart()
        _upgradeStatus.setText("pending")
    }

    function _finishUpgrade(code: int): void {
        // only pacman's log tells whether anything was installed; the others are looked at again after any run, and
        // Flatpak's count is already dropped when it wrote something
        const outcome = root.upgradeOutcome(code, root._upgrade.transaction)
        const recount = outcome.refresh || root._flatpakCheckedMs === 0 || (code > 0 && root._localLog !== root._pacmanLog)
        // pacman ends well with nothing to do too
        if (root._terminalUpgrade && code === 0 && (root._upgrade.transaction || root._flatpakCheckedMs === 0
                || root._localLog !== root._pacmanLog)) root._upgradedCount = root._upgrade.done
        _upgradeQuiet.stop()
        root._upgradeSince = Math.ceil(Date.now() / 1000) * 1000
        root._upgrade = root._emptyUpgrade
        root._terminalArgv = []
        root._upgradeExitCode = -1
        _upgradeStatus.watchChanges = false
        _upgradeLog.running = false
        if (code >= 0 || recount) _localChange.stop()
        if (recount) {
            root.checkRestart()
            if (code < 0) root._refreshBackground()
            else root.refresh()
        }
        // after the recount, which clears it: the failure stays named beside the new count
        if (code >= 0) root.upgradeError = outcome.error
    }

    Timer {
        id: _upgradeQuiet
        // allow quiet ALPM hooks before expiring an external transaction without a completion line
        interval: root._upgradeExitCode >= 0 ? 1500
            : root._terminalUpgrade || root._upgrade.phase === "Syncing" || root._upgrade.phase === "Preparing"
                ? 120000 : root._upgrade.phase === "Completed" ? 15000 : root._upgrade.transaction ? 300000 : 2000
        onTriggered: root._finishUpgrade(root._upgradeExitCode)
    }
    BoundedProcess {
        id: _upgradeLog
        command: ["tail", "-n", "128", "-F", root._pacmanLog]
        timeoutMs: 14400000
        environment: ({ "LC_ALL": "C" })
        stdout: SplitParser {
            onRead: line => {
                const timestamp = Date.parse(line.slice(1, line.indexOf("]")))
                if (!_upgradeLog.running || !isFinite(timestamp) || timestamp < root._upgradeSince) return
                root._upgrade = root.parseUpgradeLine(line, root._upgrade, root.repoCount + root.aurCount)
                if (!root._terminalUpgrade) _upgradeQuiet.restart()
            }
        }
        onExited: if (!root._terminalUpgrade && root.upgrading) root._finishUpgrade(-1)
    }
    FileView {
        id: _upgradeStatus
        path: root._upgradeStatusPath
        preload: false
        watchChanges: false
        printErrors: false
        onSaved: {
            if (!root._terminalUpgrade) return
            // the watcher needs the directory to exist when it is armed
            watchChanges = true
            Compositor.launch(root._terminalArgv)
        }
        onSaveFailed: {
            root._finishUpgrade(-1)
            root.upgradeError = "Could not open the update status file"
        }
        onFileChanged: {
            reload()
            text()
        }
        onLoaded: {
            if (!root._terminalUpgrade) return
            const value = text().trim()
            if (value === "running") {
                _upgradeQuiet.stop()
                return
            }
            if (!/^[0-9]{1,3}$/.test(value)) return
            const code = Number(value)
            if (code === 0 || root._upgrade.transaction || root._localLog !== root._pacmanLog) {
                root._finishUpgrade(code)
            } else {
                // a fast exit can reach the status watcher before the log follower has read the transaction
                root._upgradeExitCode = code
                _upgradeQuiet.restart()
            }
        }
    }

    // behind a sign-in page or with no internet the network pill already says so: the checker is not called broken,
    // and the check waits for the network to clear (onConnectivityIssueChanged) instead of rerunning every 3 minutes
    function _noteFailure(): void {
        if (Network.connectivityIssue.length > 0) return
        root._failStreak++
        _retry.restart()
    }

    Timer {
        id: _retry
        // double the wait per consecutive failure, up to the regular poll cadence
        interval: Math.min(_poll.interval, 180000 * Math.pow(2, Math.max(0, root._failStreak - 1)))
        onTriggered: root._refreshBackground()
    }

    Timer {
        interval: 300000
        repeat: true
        running: root.backgroundDeferred && root.enabled && root.supported && !Idle.isIdle && root._online
        onTriggered: root._refreshBackground()
    }

    function backgroundCheckDue(lastCheck: real, failed: bool, now: real): bool {
        const age = now - lastCheck
        return failed || lastCheck <= 0 || age < 0 || age >= _poll.interval
    }

    // wake can precede the network returning; either edge must catch up an overdue check
    function _resumeBackgroundCheck(): void {
        if (Idle.isIdle || !root.enabled || !root.supported || !root._online
                || (root.ready && !root.backgroundDeferred
                    && !root.backgroundCheckDue(root.lastCheckMs, root.lastFailed, Date.now()))) return
        _initDelay.stop()
        _reconnect.restart()
    }

    Connections {
        target: Idle
        function onIsIdleChanged() { root._resumeBackgroundCheck() }
    }

    readonly property Timer _reconnectTimer: Timer {
        id: _reconnect
        interval: 5000
        onTriggered: root._refreshBackground()
    }
    Timer {
        id: _sourceRefresh
        interval: 0
        onTriggered: {
            root._discardResult = false
            root._refreshBackground()
        }
    }
    Connections {
        target: Network
        function onConnectedChanged() {
            if (Network.connected) root._resumeBackgroundCheck()
        }
        function onDeviceNameChanged() {
            if (root.backgroundDeferred) root._resumeBackgroundCheck()
        }
        function onConnectionNameChanged() {
            if (root.backgroundDeferred) root._resumeBackgroundCheck()
        }
        function onConnectivityIssueChanged() {
            if (Network.connected && Network.connectivityIssue.length === 0)
                root._resumeBackgroundCheck()
        }
    }

    Connections {
        target: SystemTools
        function onScanRevisionChanged() { root._syncSourceBackend() }
    }

    Timer { id: _initDelay; interval: 8000; onTriggered: root._refreshBackground() }

    Component.onCompleted: {
        root._sourceKey = root._sourceIdentity()
        if (root.enabled && root.supported) _initDelay.restart()
    }
    Connections {
        target: ShellSettings
        function onUpdatesWidgetChanged() {
            if (ShellSettings.updatesWidget) root._refreshBackground()
            else root._resetDisabledState()
        }
        function onUpdatesIncludeAurChanged() {
            root._sourcePreferenceChanged()
        }
    }
}
