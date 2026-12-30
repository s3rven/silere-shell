pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool ready: false
    property bool checking: false
    property string lastError: ""
    // `silere try`: a person on their own sound and network, unlike a test, though both run sandboxed
    property bool preview: Quickshell.env("SILERE_PREVIEW") === "1"
    // a test shell shares the real system bus and backlight, so it changes no device; the preview is a person at their own desk
    readonly property bool writesDevices: Quickshell.env("SILERE_SANDBOX") !== "1" || root.preview
    property var _tools: ({})
    property string packageFamily: ""
    // the light under the keys, where a key of its own turns it: its name in /sys/class/leds and its top level
    property var keyboardLight: null
    // ready stays true during a refresh so controls do not disappear; consumers that need to redo work after a coherent scan use this completion edge
    property int _scanRevision: 0
    readonly property int scanRevision: _scanRevision

    readonly property bool probeFailed: ready && lastError.length > 0

    readonly property bool hasBrightnessctl: _tools.brightnessctl ?? false
    readonly property bool hasInotifywait:   _tools.inotifywait ?? false
    readonly property bool hasNmcli:         _tools.nmcli ?? false
    readonly property bool hasCava:          _tools.cava ?? false
    readonly property bool hasMatugen:       _tools.matugen ?? false
    readonly property bool hasHyprsunset:    _tools.hyprsunset ?? false
    readonly property bool hasWlsunset:      _tools.wlsunset ?? false
    readonly property bool hasHyprlock:      _tools.hyprlock ?? false
    readonly property bool hasSwaylock:      _tools.swaylock ?? false
    readonly property bool hasGtklock:       _tools.gtklock ?? false
    readonly property bool hasSystemctl:     _tools.systemctl ?? false
    readonly property bool hasLoginctl:      _tools.loginctl ?? false
    readonly property bool hasHyprctl:       _tools.hyprctl ?? false
    readonly property bool hasPgrep:         _tools.pgrep ?? false
    readonly property bool hasNotifySend:    _tools["notify-send"] ?? false
    readonly property bool hasBusctl:        _tools.busctl ?? false
    readonly property bool hasCheckupdates:  _tools.checkupdates ?? false
    readonly property bool hasParu:          _tools.paru ?? false
    readonly property bool hasYay:           _tools.yay ?? false
    readonly property bool hasTimeout:       _tools.timeout ?? false
    readonly property bool hasApt:           _tools.apt ?? false
    readonly property bool hasDnf:           _tools.dnf ?? false
    readonly property bool hasZypper:        _tools.zypper ?? false
    readonly property bool hasXbps:          _tools["xbps-install"] ?? false
    readonly property bool hasPowerProfilesCtl: _tools.powerprofilesctl ?? false
    readonly property bool hasPowerProfilesService: _tools["@powerprofiles"] ?? false
    // an adapter the kernel sees: with bluetooth.service stopped BlueZ lists none, which is not "no adapter"
    readonly property bool hasBluetoothRadio: _tools["@btradio"] ?? false
    // without a panel the kernel can dim, brightnessctl is no tool to suggest
    readonly property bool hasBacklight: _tools["@backlight"] ?? false
    readonly property bool hasFcList:        _tools["fc-list"] ?? false
    readonly property bool hasPwvucontrol:   _tools.pwvucontrol ?? false
    readonly property bool hasPavucontrol:   _tools.pavucontrol ?? false
    readonly property bool hasWpctl:         _tools.wpctl ?? false
    // the Keybinds page offers lines that run it; without it on PATH they name this copy's own launcher
    readonly property bool hasSilere:        _tools.silere ?? false
    readonly property bool hasPwDump:        _tools["pw-dump"] ?? false
    readonly property bool hasCurl:          _tools.curl ?? false
    readonly property bool hasKhal:          _tools.khal ?? false
    readonly property bool hasXdgOpen:       _tools["xdg-open"] ?? false
    readonly property bool hasBluemanManager: _tools["blueman-manager"] ?? false
    readonly property bool hasNmConnectionEditor: _tools["nm-connection-editor"] ?? false
    readonly property bool hasNmtui: _tools.nmtui ?? false
    readonly property bool hasIwctl: _tools.iwctl ?? false
    readonly property bool hasXdgTerminalExec: _tools["xdg-terminal-exec"] ?? false
    readonly property bool hasDdcutil: _tools.ddcutil ?? false
    function keyboardLightFrom(line: string): var {
        const m = /^([1-9][0-9]{0,5}) ([A-Za-z0-9_.:-]+)$/.exec(line)
        return m ? { name: m[2], max: Number(m[1]) } : null
    }
    // the rest of the scan, for the app handoffs that pick from several candidates
    function has(name: string): bool { return root._tools[name] ?? false }

    // "" | working | done | failed
    property string matugenRepairState: ""
    // the installer's own last error line, so a failed repair says why without a terminal
    property string matugenRepairError: ""

    function _repairOutcome(code: int, timedOut: bool): string {
        return !timedOut && code === 0 ? "done" : "failed"
    }

    function _repairReason(stderr: string): string {
        return SafeText.lastNonEmptyLine(String(stderr ?? "").replace(/^[ \t]*error[ \t]+/gm, ""), "", 160)
    }

    // the repair outlives the settings section that starts it; a page unload must not orphan the process or drop its result
    function repairMatugen(): void {
        if (root.matugenRepairState === "working") return
        root.matugenRepairState = "working"
        root.matugenRepairError = ""
        _matugenRepair.running = true
    }

    BoundedProcess {
        id: _matugenRepair
        timeoutMs: 15000
        command: ["bash", Quickshell.shellDir + "/scripts/install.sh", "--repair-matugen"]
        // a killed process still emits exited, sometimes with a successful-looking status
        stderr: StdioCollector { id: _matugenRepairErr }
        onExited: code => {
            root.matugenRepairState = root._repairOutcome(code, _matugenRepair.timedOut)
            root.matugenRepairError = root.matugenRepairState !== "failed" ? ""
                : _matugenRepair.timedOut ? "timed out" : root._repairReason(_matugenRepairErr.text)
        }
        onTimeoutReached: {
            root.matugenRepairState = "failed"
            root.matugenRepairError = "timed out"
        }
        Component.onDestruction: running = false
    }

    // the power commands are already derived from these flags; this is the guard for a tool that went away between derivation and the click
    function commandAvailable(command): bool {
        if (!command || command.length === 0) return false
        const tool = String(command[0])
        if (tool === "hyprlock")  return root.hasHyprlock
        if (tool === "swaylock")  return root.hasSwaylock
        if (tool === "gtklock")   return root.hasGtklock
        if (tool === "systemctl") return root.hasSystemctl
        if (tool === "loginctl")  return root.hasLoginctl
        if (tool === "hyprctl")   return root.hasHyprctl
        if (tool === "hyprsunset") return root.hasHyprsunset
        if (tool === "wlsunset")   return root.hasWlsunset
        if (tool === "pwvucontrol") return root.hasPwvucontrol
        if (tool === "pavucontrol") return root.hasPavucontrol
        return true
    }

    readonly property int _minRetryDelayMs: 5000
    readonly property int _maxRetryDelayMs: 120000
    property int _retryDelayMs: 0
    property real _lastScanMs: 0

    // the scan itself failing to land says nothing about whether a tool was
    // actually removed; wiping _tools here would tear down NightLight, cava
    // and Updates over a transient hiccup, so keep the last-known set and
    // retry with backoff instead of advertising a false negative
    function _scanFailed(message: string): void {
        root.lastError = message
        root.ready = true
        root.checking = false
        root._lastScanMs = Date.now()
        root._scanRevision++
        root._retryDelayMs = root._retryDelayMs > 0
            ? Math.min(root._retryDelayMs * 2, root._maxRetryDelayMs)
            : root._minRetryDelayMs
        if (!Idle.isIdle) _retryTimer.restart()
    }

    Timer {
        id: _retryTimer
        interval: root._retryDelayMs
        onTriggered: if (!Idle.isIdle) root.refresh()
    }

    Connections {
        target: Idle
        function onIsIdleChanged() {
            if (Idle.isIdle) _retryTimer.stop()
            else if (root.lastError.length > 0) _retryTimer.restart()
        }
    }

    // opening a section re-runs the full probe; only do that when the last answer is stale, while the Refresh control still forces one
    function refreshIfStale(maxAgeMs: int): void {
        const age = Date.now() - root._lastScanMs
        if (root._lastScanMs > 0 && age >= 0 && age < maxAgeMs) return
        root.refresh()
    }

    function refresh(): void {
        if (_checkProc.running) return
        // keep the last confirmed capability set while refreshing. Features no longer disappear briefly when Settings triggers a fresh probe
        checking = true
        lastError = ""
        _checkProc.exec(["bash", "-c",
            "family=; if [ -r /etc/os-release ]; then " +
            "  . /etc/os-release; for id in ${ID:-} ${ID_LIKE:-}; do " +
            "    case $id in " +
            "      arch|manjaro|endeavouros|garuda) family=pacman ;; " +
            "      debian|ubuntu|linuxmint|pop) family=apt ;; " +
            "      fedora|rhel|centos|rocky|almalinux) family=dnf ;; " +
            "      opensuse*|suse|sles) family=zypper ;; " +
            "      void) family=xbps ;; " +
            "    esac; [ -n \"$family\" ] && break; " +
            "  done; " +
            "fi; [ -n \"$family\" ] && echo \"@family=$family\"; " +
            // tuned-ppd serves the same bus API without shipping powerprofilesctl
            "command -v busctl >/dev/null 2>&1 && busctl --system --no-pager --timeout=2 get-property " +
            "net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile " +
            ">/dev/null 2>&1 && echo @powerprofiles; " +
            "for h in /sys/class/bluetooth/hci*; do [ -e \"$h\" ] && echo @btradio; break; done; " +
            "for b in /sys/class/backlight/*; do [ -e \"$b\" ] && echo @backlight; break; done; " +
            "for k in /sys/class/leds/*::kbd_backlight; do [ -e \"$k/brightness_hw_changed\" ] && read -r m < \"$k/max_brightness\" " +
            "&& echo \"@kbdlight=$m ${k##*/}\" && break; done; " +
            "for t in brightnessctl inotifywait nmcli cava matugen hyprsunset wlsunset hyprlock swaylock gtklock systemctl loginctl hyprctl pgrep notify-send " +
            "busctl checkupdates paru yay timeout apt dnf zypper xbps-install powerprofilesctl fc-list pwvucontrol pavucontrol wpctl pw-dump pw-metadata tesseract curl khal xdg-open " +
            "blueman-manager nm-connection-editor nmtui iwctl impala xdg-terminal-exec ddcutil grim slurp wf-recorder hyprpicker satty wl-copy udisksctl " +
            "missioncenter resources gnome-system-monitor plasma-systemmonitor btop htop " +
            "kitty foot alacritty wezterm ghostty konsole; do " +
            "  command -v \"$t\" >/dev/null 2>&1 && echo \"$t\"; " +
            // under the home folder it is on a terminal's PATH and often not on the compositor's, which runs the binds
            "case \"$(command -v silere)\" in ''|\"$HOME\"/*) ;; *) echo silere;; esac; " +
            // the last lookup is optional; do not inherit its `command -v` status and discard every tool found before it
            "done; exit 0"])
    }

    Component.onCompleted: refresh()

    BoundedProcess {
        id: _checkProc
        timeoutMs: 15000
        stdout: StdioCollector { id: _checkOut }
        onTimeoutReached: root._scanFailed("Optional tool scan timed out")
        onExited: (code) => {
            if (_checkProc.timedOut) return
            if (code !== 0) {
                root._scanFailed("Optional tool scan failed (exit " + code + ")")
                return
            }
            root._retryDelayMs = 0
            _retryTimer.stop()
            const found = {}
            let family = "", light = null
            const lines = (_checkOut.text || "").split(/\r?\n/)
            for (let i = 0; i < lines.length; i++) {
                const name = lines[i].trim()
                if (name.startsWith("@family=")) family = name.slice(8)
                else if (name.startsWith("@kbdlight=")) light = root.keyboardLightFrom(name.slice(10))
                else if (name.length > 0) found[name] = true
            }
            root._tools = found
            root.packageFamily = family
            if (JSON.stringify(light) !== JSON.stringify(root.keyboardLight)) root.keyboardLight = light
            root.lastError = ""
            root.ready = true
            root.checking = false
            root._lastScanMs = Date.now()
            root._scanRevision++
        }
    }
}
