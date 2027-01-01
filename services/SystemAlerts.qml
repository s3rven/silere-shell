pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // public so the shell root can force-instantiate: Quickshell lazy-loads singletons and nothing else reads SystemAlerts, so its watchers never arm otherwise
    readonly property bool armed: root.canAlert
    // the alerts reach Silere's own server over D-Bus: notify-send when it is installed, else busctl, which systemd ships.
    // Without either, a minimal install never saw its welcome, a panel that failed to load or a cancelled sleep
    readonly property bool canAlert: SystemTools.hasNotifySend || SystemTools.hasBusctl

    property bool _battCritSent: false
    property bool _battLastSent: false
    property bool _battLowSent: false

    // one channel per alert: the OSD carries the low tiers, and a critical one comes here because it stays on screen and
    // in history until dealt with. The OSD stands in only when this popup would not appear
    function criticalPopupFor(canSend: bool, popupsOn: bool, bypass: bool, silenced: bool): bool {
        return canSend && popupsOn && (bypass || !silenced)
    }
    readonly property bool criticalPopsUp: root.criticalPopupFor(
        SystemTools.ready && root.canAlert && Quickshell.env("SILERE_SANDBOX") !== "1",
        ShellSettings.notifPopupEnabled && !Notifications.screenShareSilenced,
        ShellSettings.notifCriticalBypass, Notifications.silencingActive)
    property bool _cpuCritSent:  false
    property bool _cpuHotSent:   false

    // a tag makes a later alert take the place of the earlier one with the same tag
    function alertCommand(summary: string, body: string, urgency: string, icon: string, timeout: int, click = "", tag = "", answer = false): var {
        const argv = ["notify-send", "--urgency=" + urgency, "--expire-time=" + timeout, "--app-name=Silere Shell",
            "--icon=" + (icon || "dialog-information")]
        if (click.length > 0) argv.push("--hint=string:x-silere-click:" + click)
        if (tag.length > 0) argv.push("--hint=string:x-canonical-private-synchronous:" + tag)
        if (answer) argv.push("--hint=string:x-silere-answer:1")
        // a bluetooth device can be named "-x": without the end of options, notify-send refuses the alert
        return argv.concat(["--", summary, body])
    }

    // the same alert as notify-send sends it: Notify(app, replaces, icon, summary, body, actions, hints, timeout), with
    // urgency as a byte and the click as a string hint. Options end before the arguments, as a summary can begin with -
    function busAlertCommand(summary: string, body: string, urgency: string, icon: string, timeout: int, click = "", tag = "", answer = false): var {
        const level = urgency === "critical" ? "2" : urgency === "low" ? "0" : "1"
        const hints = ["urgency", "y", level]
        if (click.length > 0) hints.push("x-silere-click", "s", click)
        if (tag.length > 0) hints.push("x-canonical-private-synchronous", "s", tag)
        if (answer) hints.push("x-silere-answer", "s", "1")
        return ["busctl", "--user", "--timeout=5", "call", "--", "org.freedesktop.Notifications",
            "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify", "susssasa{sv}i",
            "Silere Shell", "0", icon || "dialog-information", summary, body, "0", String(hints.length / 3)]
            .concat(hints, [String(timeout)])
    }

    function notificationCommand(summary: string, body: string, urgency: string, icon: string, timeout: int, click = "", tag = "", answer = false): var {
        return SystemTools.hasNotifySend ? root.alertCommand(summary, body, urgency, icon, timeout, click, tag, answer)
            : root.busAlertCommand(summary, body, urgency, icon, timeout, click, tag, answer)
    }

    // the outcome of something the person just asked for: a screenshot, an eject, a pairing. Held back with everyone
    // else's messages, it left them with no answer and a missed notification
    function isAnswer(notification): bool { return String(notification?.hints?.["x-silere-answer"] ?? "") === "1" }

    // a hint, not an action: an action keeps notify-send waiting as long as a critical alert stays up. A closed set, so a
    // faked one can only reload the shell, open the menu, its update page, its power list or one of Home's lists, or a
    // network's sign-in page
    function clickOf(notification): string {
        const click = !!notification && notification.appName === "Silere Shell"
            ? String(notification.hints?.["x-silere-click"] ?? "") : ""
        return ["reload", "menu", "updates", "signin", "power", "home:wifi", "home:bt", "home:vpn"].indexOf(click) >= 0 ? click : ""
    }

    function _send(summary: string, body: string, urgency: string, icon: string, click = "", tag = "", answer = false,
            timeout = ShellSettings.sysAlertTimeout): bool {
        if (!SystemTools.ready || !root.canAlert || Quickshell.env("SILERE_SANDBOX") === "1") return false
        Quickshell.execDetached(root.notificationCommand(summary, body, urgency, icon, timeout, click, tag, answer))
        return true
    }

    // a card with buttons, each [id, label]; a click on the card itself is the first. notify-send waits for the answer as
    // long as the card is up. Without it the card stands alone
    function offer(summary: string, body: string, icon: string, tag: string, buttons, answered): void {
        if (buttons.length === 0 || !SystemTools.hasNotifySend) {
            root._send(summary, body, "normal", icon, "", tag)
            return
        }
        if (!SystemTools.ready || Quickshell.env("SILERE_SANDBOX") === "1") return
        _offer.createObject(root, { command: root.offerCommand(
            root.alertCommand(summary, body, "normal", icon, 0, "", tag), buttons, ShellSettings.sysAlertTimeout),
            first: buttons[0][0], answered: answered }).running = true
    }
    function offerCommand(alert, buttons, timeout: int): var {
        return alert.slice(0, 1).concat([["default", buttons[0][1]]].concat(buttons).map(b => "--action=" + b[0] + "=" + b[1]),
            "--hint=int:x-silere-timeout:" + timeout, alert.slice(1))
    }
    // notify-send stops listening when its own timeout is up, while a card under the pointer stays: its buttons went dead.
    // So an offer asks for none there and names it here
    function timeoutOf(notification): int {
        const own = notification?.appName === "Silere Shell" ? Number(notification.hints?.["x-silere-timeout"]) : NaN
        return own >= 0 ? own : notification?.expireTimeout ?? -1
    }
    readonly property Component _offerProcess: Component {
        id: _offer
        BoundedProcess {
            id: _asking
            property string first: ""
            property var answered: null
            stdout: StdioCollector { id: _answer }
            onExited: {
                const id = _answer.text.trim()
                if (id.length > 0) _asking.answered(id === "default" ? _asking.first : id)
                _asking.destroy()
            }
        }
    }

    function _shellQuote(s: string): string {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    // session: a power action (sleep, log out, reboot...), whose refusal is policy, not a broken program
    function runOrNotify(command, failTitle: string, session = false): void {
        if (!command || command.length === 0) return
        // a test copy must never lock, suspend or end the real session
        if (Quickshell.env("SILERE_SANDBOX") === "1") {
            console.info("silere-shell: sandboxed power action skipped:", command.join(" "))
            // someone trying Silere: Log out or Sleep closing the menu with nothing after reads as broken
            if (SystemTools.preview) OsdBarState.scriptOsd("󰋼", "Not in the preview", -1)
            return
        }
        Compositor.launch(root.canAlert ? root.launchArgv(command, failTitle, session) : command)
    }

    // only a failure to start is reported: a lock that ran an hour, or a terminal passing on the hangup its
    // monitor got when the window closed, exits nonzero too, and alerting then calls a normal close a failure
    function launchArgv(command, failTitle: string, session = false): var {
        // an app that quits at once is not a refused system command, and its own error never reaches silere log
        const name = String(command[0] ?? "").split("/").pop()
        // log out runs hyprctl through sh, or niri msg, so the caller says it is a session action; "sh quit" named neither
        const alert = root.notificationCommand(failTitle, session || /^(systemctl|loginctl)$/.test(name)
            ? "It may require authorization or be blocked by a running task."
            : name + " quit with an error. Run it in a terminal to see why.", "critical", "dialog-error", -1)
        const note = alert.map(word => root._shellQuote(word)).join(" ")
        const argv = ["bash", "-c", '"$@" || [ "$SECONDS" -ge 5 ] || ' + note + " >/dev/null", "bash"]
        for (let i = 0; i < command.length; i++) argv.push(String(command[i]))
        return argv
    }

    // for a service whose failure happens after the surface that started it has closed
    function send(summary: string, body: string, urgency: string, icon: string, click = ""): bool {
        return root._send(summary, body, urgency, icon, click, "", true)
    }

    // the way into the menu is the active workspace, and otherwise only the installer's terminal output says so: it stays
    // until it is read.
    // The delay keeps it clear of the bar settling in on a first login; with another daemon holding notifications
    // the welcome would land there, be marked seen and never reach Silere, so it waits until Silere holds the name
    Timer {
        interval: 2000
        running: ShellSettings.firstRun && SystemTools.ready
            && (!NotifWatch.armed || (NotifWatch.settled && NotifWatch.conflict.length === 0))
        onTriggered: {
            if (root._send("Welcome to Silere",
                "The lit mark on the bar opens the menu. Right-click it for quick switches.",
                "normal", "dialog-information", "menu", "", false, 0)) ShellSettings.markFirstRunSeen()
        }
    }

    // a network known already joins by itself, and pages then failed with only a small change in the bar to say why. Once
    // per connection: the check can call one network portal, limited and portal again
    property bool _signInSaid: false
    Connections {
        target: Network
        function onConnectedChanged() { if (!Network.connected) root._signInSaid = false }
        function onConnectionNameChanged() { root._signInSaid = false }
        function onSignInNeededChanged() {
            if (!Network.signInNeeded) Notifications.closeOwn("sign-in")
            if (!Network.signInNeeded || !Network.canOpenSignIn || root._signInSaid
                    || ControlSurfaces.showsLevel("network")) return
            root._signInSaid = root._send("Sign in to " + (Network.connectionName || "this network"),
                "It gives no internet until you do. Click to open its page.", "normal", "network-wireless-symbolic", "signin", "sign-in")
        }
    }

    property string _offeredOutput: ""
    // paired or plugged in while another output is the chosen one, headphones stayed silent with nothing to say why
    Connections {
        target: Audio
        function onOutputWaiting(name, label) {
            root._offeredOutput = name
            root.offer(label + " connected", "Sound stays on " + Audio.sinkName + ".", "audio-headphones-symbolic", "silere-output",
                [["use", "Switch to it"]], () => Audio.setSink(Audio.namesake(name, Audio.sinks)))
        }
        function onSinkChanged() { Notifications.closeOwn("silere-output") }
        function onSinksChanged() {
            if (root._offeredOutput.length === 0 || Audio.namesake(root._offeredOutput, Audio.sinks)) return
            root._offeredOutput = ""
            Notifications.closeOwn("silere-output")
        }
    }

    // the click goes to Home, whose row has it back; with Home open that row says it already
    Connections {
        target: Network
        function onVpnDropped(name) {
            if (!MenuState.homeActive) root._send("VPN disconnected", name + " went down. Click to connect it again from Home.",
                "normal", "network-vpn-symbolic", "home:vpn", "silere-vpn")
        }
        function onHasVpnChanged() { if (Network.hasVpn) Notifications.closeOwn("silere-vpn") }
    }

    // the pill leaves the bar with the last update, so a run started here says it is through. A restart it leaves due is
    // the one card then: a USB stick that did not mount was otherwise the first sign
    function updateCard(count: int, reason: string): var {
        return reason.length > 0 ? ["Restart to finish the update", reason === "kernel"
                ? "The running kernel was replaced. Until you restart, a USB stick or a VPN may not work."
                : "Programs already running keep the old version until then.", "system-reboot-symbolic", "power"]
            : ["Updates installed", count <= 0 ? "" : count + (count === 1 ? " package" : " packages"),
                "object-select-symbolic", ""]
    }
    function _sendUpdateCard(count: int): void {
        const [summary, body, icon, click] = root.updateCard(count, Updates.restartReason)
        root._send(summary, body, "normal", icon, click, "silere-update")
    }
    Connections {
        target: Updates
        function onKernelReplaced() { root._sendUpdateCard(0) }
        function onUpgraded(count) { root._sendUpdateCard(count) }
    }

    // Quickshell never reconnects Hyprland's event socket, and a reload keeps the dead one: only a restart recovers
    Connections {
        target: Compositor
        function onEventsLostChanged() {
            if (Compositor.eventsLost) root._send("Silere lost track of Hyprland",
                "Workspaces and window titles stop following until Silere restarts. Run silere restart.",
                "normal", "dialog-warning")
        }
    }

    // what UPower does by itself once the battery runs out, in its own words: PowerOff, Hibernate, HybridSleep, Suspend or
    // Ignore. null until asked. The level it acts at is only in its config file, so the text names none
    property var _emptyAction: null
    BoundedProcess {
        id: _askEmptyAction
        timeoutMs: 3000
        command: ["busctl", "--system", "--timeout=2", "call", "org.freedesktop.UPower", "/org/freedesktop/UPower",
            "org.freedesktop.UPower", "GetCriticalAction"]
        stdout: StdioCollector { id: _emptyActionOut }
        onExited: code => {
            root._emptyAction = _askEmptyAction.completedSuccessfully(code) ? _emptyActionOut.text.replace(/^s\s+|["\s]/g, "") : ""
            root._checkBattCrit()
        }
    }
    function batteryAlertText(pct: real, estimate: string, last: bool, action: string): string {
        const does = !last ? "" : action === "PowerOff" ? "turns off" : action === "Hibernate" ? "hibernates"
            : action === "HybridSleep" || action === "Suspend" ? "goes to sleep" : ""
        return Math.round(pct) + "%" + (estimate.length > 0 ? " · " + estimate : "")
            + (does.length > 0 ? ". The computer " + does + " soon unless you plug it in." : ". Plug in now.")
    }
    function _checkBattCrit(): void {
        if (!Battery.available || !Battery.critical || Battery.alertWarning !== "critical" || !ShellSettings.osdBatteryWarn) return
        const last = Battery.nearlyEmpty
        if (last ? _battLastSent : _battCritSent) return
        if (last && _emptyAction === null && SystemTools.hasBusctl) {
            _askEmptyAction.running = true
            return
        }
        if (_send(last ? "Battery almost empty" : "Battery critical",
                root.batteryAlertText(Battery.pct, Battery.estimateLabel, last, _emptyAction ?? ""),
                "critical", "battery-caution", "", "silere-battery")) {
            _battCritSent = true
            _battLastSent = last
        }
    }
    // once at the low mark and once at the critical one, until it is unplugged or charges past the low mark. A load that
    // comes and goes flips a weak charger between charging and draining, hence the wait
    property int _weakSent: 0
    readonly property int _weakTier: !Battery.weakCharger ? 0 : Battery.pct < Battery.criticalPct ? 2 : 1
    Timer {
        interval: 60000
        running: root._weakTier > root._weakSent && ShellSettings.osdBatteryWarn
        onTriggered: {
            const tier = root._weakTier
            if (tier === 1) root._sayWhileQuiet(Battery.icon, Battery.pct, "Battery low, though plugged in")
            if (root._send(tier > 1 ? "Battery critical, though plugged in" : "Battery low, though plugged in",
                    Math.round(Battery.pct) + "% and falling. The charger gives less power than the computer uses.",
                    tier > 1 ? "critical" : "normal", "battery-caution", "", "silere-battery")) root._weakSent = tier
        }
    }
    // a call or a film holds an ordinary card back, and a headset then ran flat in the middle of it unannounced
    function _sayWhileQuiet(icon: string, pct: real, text: string): void {
        if (Notifications.silencingActive)
            OsdBarState.showAlert("battery", icon, pct / 100, text + " · " + Math.round(pct) + "%", Theme.warning)
    }
    // the OSD carries the low tier; with the OSD off it comes here, or a low battery said nothing at all
    function _checkBattLow(): void {
        if (Battery.available && Battery.low && Battery.alertWarning === "low" && ShellSettings.osdBatteryWarn
                && !ShellSettings.osdEnabled && !_battLowSent) {
            if (_send("Battery low", Math.round(Battery.pct) + "%" + (Battery.estimateLabel ? " · " + Battery.estimateLabel : ""),
                "normal", "battery-low")) _battLowSent = true
        }
    }
    // the hot tier is the OSD's too; with the OSD off only the critical one, 8° higher, said anything
    function _checkCpuHot(): void {
        if (CpuTemp.hot && !CpuTemp.critical && ShellSettings.osdTempWarn && !ShellSettings.osdEnabled && !_cpuHotSent) {
            if (_send("CPU temperature high", Math.round(CpuTemp.temp) + "°C", "normal", "dialog-warning", "", "silere-heat"))
                _cpuHotSent = true
        }
    }
    function _checkCpuCrit(): void {
        if (CpuTemp.critical && ShellSettings.osdTempWarn && !_cpuCritSent) {
            if (_send("CPU temperature critical",
                Math.round(CpuTemp.temp) + "°C — reduce load immediately",
                "critical", "dialog-warning", "", "silere-heat")) { _cpuCritSent = true; _cpuHotSent = true }
        }
    }

    function _checkCurrentWarnings(): void {
        // later: on a login already under 5%, the last tier can settle a step after the critical one
        if (Battery.alertWarning === "critical") Qt.callLater(root._checkBattCrit)
        else if (Battery.alertWarning === "low") _checkBattLow()
        _checkCpuHot()
        _checkCpuCrit()
        _checkBtBatteries()
    }

    Component.onCompleted: Qt.callLater(root._checkCurrentWarnings)

    Connections {
        target: SystemTools
        function onReadyChanged(): void {
            if (SystemTools.ready) root._checkCurrentWarnings()
        }
        function onScanRevisionChanged(): void {
            root._checkCurrentWarnings()
        }
    }

    Connections {
        target: Battery

        function onAlertWarningChanged(): void {
            root._rearmBattery()
            root._checkCurrentWarnings()
        }
        function onNearlyEmptyChanged(): void { Qt.callLater(root._checkBattCrit) }

        function onPctChanged(): void {
            if (Battery.pct >= ShellSettings.batteryLowThreshold + 2) root._weakSent = 0
            Qt.callLater(root._rearmBattery)
        }
        function onOnBatteryChanged(): void {
            root._weakSent = 0
            // "Plug in now" waits for a hand on the keyboard, and a charger going in is not one
            if (!Battery.onBattery) Notifications.closeOwn("silere-battery")
            Qt.callLater(root._rearmBattery)
        }
    }

    // a reading that wobbles across the threshold must not send the warning again
    function batteryRearmState(available: bool, onBattery: bool, pct: real,
            lowThreshold: real, criticalThreshold: real,
            lowSent: bool, criticalSent: bool): var {
        if (!available) return { low: lowSent, critical: criticalSent }
        const plugged = !onBattery
        return {
            low: lowSent && !(plugged || pct >= lowThreshold + 2),
            critical: criticalSent && !(plugged || pct >= criticalThreshold + 2)
        }
    }
    function _rearmBattery(): void {
        const state = root.batteryRearmState(Battery.available, Battery.onBattery,
            Battery.pct, ShellSettings.batteryLowThreshold, Battery.criticalPct,
            root._battLowSent, root._battCritSent)
        root._battLowSent = state.low
        root._battCritSent = state.critical
        if (!state.critical) root._battLastSent = false
    }

    // a headset that reports in 10% steps can read 20 for a charge under it, so the mark itself counts as low: below it,
    // such a headset warned only at 10
    readonly property int btLowPct: 20
    // over one 10% step above the mark, so a reading that flips between 20 and 30 as it drains warns once
    readonly property int btRearmPct: 35
    function btAlertStep(warned, readings, low: int, rearm: int): var {
        // kept while a device is away: a mouse drops its link whenever it rests, and each return warned again
        const next = Object.assign({}, warned)
        const alerts = []
        for (let i = 0; i < readings.length; i++) {
            const r = readings[i]
            if (typeof r.pct !== "number" || !isFinite(r.pct) || r.pct < 0 || r.pct > 100) continue
            if (r.pct >= rearm) delete next[r.address]
            else if (r.pct <= low && next[r.address] !== true) {
                next[r.address] = true
                alerts.push(r)
            }
        }
        return { warned: next, alerts: alerts }
    }

    property var _btWarned: ({})
    readonly property var _deviceReadings: {
        const out = []
        const devs = Bluetooth.allDevices
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i]
            if (!d || !d.connected) continue
            out.push({ address: String(d.address), name: Bluetooth.deviceLabel(d),
                pct: Bluetooth.batteryPercent(d) })
        }
        return root.withWired(out, Battery.peripherals)
    }
    // by name: the kernel numbers a Logitech mouse's battery anew each time it reconnects, and over Bluetooth the same
    // mouse can be in both lists
    function withWired(bluetooth, wired): var {
        return bluetooth.concat(wired.filter(w => !bluetooth.some(b => b.name === w.name && b.pct >= 0))
            .map(w => ({ address: w.name, name: w.name, pct: w.pct })))
    }
    on_DeviceReadingsChanged: Qt.callLater(root._checkBtBatteries)
    function _checkBtBatteries(): void {
        const step = root.btAlertStep(root._btWarned, root._deviceReadings, root.btLowPct, root.btRearmPct)
        for (let i = 0; i < step.alerts.length; i++) {
            const alert = step.alerts[i]
            if (!ShellSettings.osdBatteryWarn
                    || !root._send(alert.name + " battery low", alert.pct + "%", "normal", "battery-caution"))
                delete step.warned[alert.address]
            else root._sayWhileQuiet("󰥉", alert.pct, alert.name + " battery low")
        }
        root._btWarned = step.warned
    }

    // gnome's rule: under 5% and under 2 GB free. A big disk at 5% still has room for an upgrade, a small one at 2 GB does not
    readonly property real diskLowKb: 2 * 1024 * 1024
    // a row per device, read around the capacity column so device and mount names can contain spaces
    // the headline reading and warnings skip tiny filesystems like Fedora Atomic's read-only composefs root. An AppImage
    // that runs mounts itself, always full, and is nobody's disk
    function dfRows(raw: string, minimumKb = 1048576): var {
        const rows = [], seen = {}
        for (const line of String(raw || "").trim().split(/\r?\n/)) {
            const fields = line.trim().split(/\s+/)
            let k = fields.length - 1
            while (k >= 4 && !/^[0-9]+%$/.test(fields[k])) k--
            if (k < 4 || k === fields.length - 1) continue
            const values = fields.slice(k - 3, k)
            const device = fields.slice(0, k - 3).join(" ")
            const mount = fields.slice(k + 1).join(" ")
            if (device in seen || /\/\.mount_[^/]+$/.test(mount)
                    || !values.every(value => /^[0-9]+$/.test(value)) || Number(values[0]) < minimumKb) continue
            seen[device] = true
            rows.push({ device: device, total: Number(values[0]), used: Number(values[1]), avail: Number(values[2]), mount: mount })
        }
        return rows
    }

    function diskAlertStep(warned, dfText: string): var {
        const next = {}
        const alerts = []
        for (const row of root.dfRows(dfText)) {
            const limit = Math.min(root.diskLowKb, row.total * 0.05)
            // a quarter over the mark before it rearms, so a cache filling and emptying around it warns once
            next[row.device] = row.avail < limit || warned[row.device] === true && row.avail < limit * 1.25
            if (next[row.device] && warned[row.device] !== true)
                alerts.push({ disk: row.device, mount: row.mount, availKb: row.avail })
        }
        return { warned: next, alerts: alerts }
    }
    property var _diskWarned: ({})
    BoundedProcess {
        id: _df
        timeoutMs: 5000
        stdout: StdioCollector { id: _dfOut }
        onExited: code => {
            if (!_df.completedSuccessfully(code)) return
            const step = root.diskAlertStep(root._diskWarned, _dfOut.text)
            for (let i = 0; i < step.alerts.length; i++) {
                const alert = step.alerts[i]
                const free = alert.availKb < 1048576 ? Math.round(alert.availKb / 1024) + " MB"
                    : (alert.availKb / 1048576).toFixed(1) + " GB"
                if (!root._send("Disk almost full", free + " left on " + alert.mount
                        + ". Updates and apps can fail until some space is freed.", "normal", "drive-harddisk"))
                    delete step.warned[alert.disk]
            }
            root._diskWarned = step.warned
        }
    }
    // a crash the shell came back from within 15 minutes is named once; the marker keeps an old report from being news
    readonly property string _crashScript: '. "$1/scripts/lib/crash.sh" || exit 1\n'
        + 'line=$(_silere_last_crash "$1/shell.qml") || exit 0\n'
        + 'at=${line%%\t*}; seen="$2/last-crash"\n'
        + '[ "$at" != "$(cat "$seen" 2>/dev/null)" ] || exit 0\n'
        + 'mkdir -p "$2" && printf "%s\\n" "$at" > "$seen" || exit 0\n'
        + '[ "$(( $(date +%s) - at ))" -lt 900 ] && printf "%s\\n" "$line"\nexit 0'
    function crashText(line: string): string {
        const f = String(line || "").trim().split("\t")
        if (f.length < 4 || !/^[0-9]+$/.test(f[0])) return ""
        return ["Quickshell", f[2]].filter(s => s.length > 0).join(" ") + " stopped at "
            + DateTime.clockText(new Date(Number(f[0]) * 1000)) + (f[3].length > 0 ? ": " + f[3] : "")
            + ". silere doctor names the report to attach to a bug report."
    }
    BoundedProcess {
        id: _crash
        timeoutMs: 5000
        stdout: StdioCollector { id: _crashOut }
        onExited: code => {
            const text = _crash.completedSuccessfully(code) ? root.crashText(_crashOut.text) : ""
            if (text.length > 0) root._send("Silere restarted after a crash", text, "normal", "dialog-warning")
        }
    }
    // a newer release than the last start's is named once: silere update restarts the shell without a word, and a
    // package waits for the next login. A first start only records it; a rollback stays quiet, the updater says that
    readonly property string _releaseScript: 're=\'"version"[[:space:]]*:[[:space:]]*"([0-9.]+)"\'\n'
        + '[[ $(cat "$1/release.json" 2>/dev/null) =~ $re ]] || exit 0\n'
        + 'v=${BASH_REMATCH[1]}; seen="$2/last-release"; old=$(cat "$seen" 2>/dev/null)\n'
        + '[ "$v" != "$old" ] || exit 0\n'
        + 'mkdir -p "$2" && printf "%s\\n" "$v" > "$seen" && [ -n "$old" ] && printf "%s %s\\n" "$old" "$v"\nexit 0'
    // "1.11.2 1.12.0" -> both; the same, an older or a malformed pair -> []
    function releaseStep(line: string): var {
        const f = String(line || "").trim().split(" ")
        if (f.length !== 2 || !f.every(s => /^[0-9]+(\.[0-9]+)*$/.test(s))) return []
        const a = f[0].split(".").map(Number), b = f[1].split(".").map(Number)
        for (let i = 0; i < Math.max(a.length, b.length); i++)
            if ((a[i] ?? 0) !== (b[i] ?? 0)) return (b[i] ?? 0) > (a[i] ?? 0) ? f : []
        return []
    }
    BoundedProcess {
        id: _release
        timeoutMs: 5000
        stdout: StdioCollector { id: _releaseOut }
        onExited: code => {
            const step = _release.completedSuccessfully(code) ? root.releaseStep(_releaseOut.text) : []
            if (step.length === 2) root._send("Silere updated to v" + step[1],
                "From v" + step[0] + " — click for what's new", "normal", "system-software-update", "updates")
        }
    }
    Timer {
        interval: 10000
        running: SystemTools.ready && root.canAlert && ConfigStore.stateDirectory.length > 0
        onTriggered: {
            _crash.exec(["bash", "-c", root._crashScript, "silere-crash", Quickshell.shellDir, ConfigStore.stateDirectory])
            _release.exec(["bash", "-c", root._releaseScript, "silere-release", Quickshell.shellDir, ConfigStore.stateDirectory])
        }
    }

    // at login, then every few hours of use: one df, never while the machine sits idle, and not again at each return
    // from idle (the timer restarts there)
    property real _dfAt: 0
    readonly property Timer _diskTick: Timer {
        interval: 4 * 3600 * 1000
        repeat: true
        triggeredOnStart: true
        running: SystemTools.ready && root.canAlert && !Idle.isIdle
        onTriggered: {
            const since = Date.now() - root._dfAt
            if (_df.running || (since >= 0 && since < interval - 60000)) return
            root._dfAt = Date.now()
            _df.exec(["df", "-Pk", "/", Quickshell.env("HOME") || "/"])
        }
    }

    Connections {
        target: CpuTemp

        function onCriticalChanged(): void { root._checkCpuCrit() }
        function onHotChanged(): void {
            // one sample can cross hot and critical: wait for critical to land, so only it is sent
            if (CpuTemp.hot) Qt.callLater(root._checkCpuHot)
            // only once it has cooled: a game swings a laptop across the critical line for hours, a card each time
            else root._cpuCritSent = root._cpuHotSent = false
        }
    }

    Connections {
        target: ShellSettings

        function onOsdBatteryWarnChanged(): void {
            root._checkCurrentWarnings()
        }
        function onOsdEnabledChanged(): void {
            if (Battery.alertWarning === "low") root._checkBattLow()
            root._checkCpuHot()
        }
        function onOsdTempWarnChanged(): void {
            root._checkCpuHot()
            root._checkCpuCrit()
        }
    }
}
