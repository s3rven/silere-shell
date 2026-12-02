pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// screenshots, screen recordings and the color picker, each offered only while its tool is installed
Singleton {
    id: root

    // shell.qml reads this at startup so the IPC handler registers before Quick Actions is first opened
    readonly property bool armed: true

    readonly property bool canScreenshot: SystemTools.has("grim") && SystemTools.has("slurp")
    readonly property bool canRecord: SystemTools.has("wf-recorder") && SystemTools.has("slurp")
    readonly property bool canPick: SystemTools.has("hyprpicker") && SystemTools.has("wl-copy")

    readonly property bool recording: _file.length > 0
    property string _file: ""
    property real _startedAt: 0
    property real _now: 0
    readonly property string elapsedText: root.recording ? root.clockText(root._now - root._startedAt) : ""

    function clockText(ms: real): string {
        const s = Math.max(0, Math.floor(ms / 1000))
        const ss = String(s % 60).padStart(2, "0")
        if (s < 3600) return Math.floor(s / 60) + ":" + ss
        return Math.floor(s / 3600) + ":" + String(Math.floor(s / 60) % 60).padStart(2, "0") + ":" + ss
    }

    // the user's folder for a kind of file, as xdg-user-dirs names it
    function _dirScript(kind: string, sub: string): string {
        return "d=${XDG_" + kind + "_DIR:-}; [ -n \"$d\" ] || d=$(xdg-user-dir " + kind + " 2>/dev/null); "
            + "[ -n \"$d\" ] || d=$HOME/" + kind.charAt(0) + kind.slice(1).toLowerCase() + "; dir=" + sub + "; "
    }

    // slurp takes the windows on the workspaces in view as ready-made boxes: a click takes the window or screen under
    // it, a drag a region
    readonly property string _region: "g=$({ hyprctl -j monitors; hyprctl -j clients; } 2>/dev/null | awk -F'[][, ]+' '"
        + "/Workspace\":/ { want = 1 } /\"workspace\":/ { want = 2 } /}/ { want = 0 } "
        + "/\"id\":/ && want == 1 { on[$3] = 1 } /\"id\":/ && want == 2 && ($3 in on) && !hid { print box } "
        + "/\"hidden\":/ { hid = /true/ } /\"at\":/ { at = $3 \",\" $4 } /\"size\":/ { box = at \" \" $3 \"x\" $4 }' | slurp -o) || exit 0; "

    // the notification is Silere's own card: click opens the shot, Edit opens satty when it is installed
    function screenshot(): string {
        if (!root.canScreenshot) return "error: screenshots need grim and slurp"
        Compositor.launch(["sh", "-c", root._dirScript("PICTURES", "${XDG_SCREENSHOTS_DIR:-$d/Screenshots}")
            + root._region + "mkdir -p \"$dir\" || exit 1; "
            + "f=\"$dir/Screenshot_$(date +%Y-%m-%d_%H-%M-%S).png\"; grim -g \"$g\" \"$f\" || exit 1; "
            + "body=${f##*/}; command -v wl-copy >/dev/null && wl-copy -t image/png < \"$f\" "
            + "&& body=\"$body · copied to the clipboard\"; "
            + "command -v notify-send >/dev/null || exit 0; "
            + "set -- -A default=Open; command -v satty >/dev/null && set -- \"$@\" -A edit=Edit; "
            + "a=$(notify-send -a Screenshot -i applets-screenshooter \"$@\" -A folder='Show in folder' 'Screenshot saved' \"$body\"); "
            + "case $a in edit) exec satty --filename \"$f\" --output-filename \"$f\";; "
            + "folder) exec xdg-open \"$dir\";; default) exec xdg-open \"$f\";; esac"])
        return "ok"
    }

    function toggleRecording(): string {
        if (root.recording) {
            // wf-recorder finishes the file on an interrupt
            _recorder.signal(2)
            return "stopped"
        }
        if (_recorder.running) return "error: still choosing a region"
        if (!root.canRecord) return "error: recording needs wf-recorder and slurp"
        _recorder.running = true
        return "choosing a region"
    }

    function pickColor(): string {
        if (!root.canPick) return "error: the color picker needs hyprpicker and wl-copy"
        // shortcut: a fixed wait lets Quick Actions fade out before hyprpicker freezes the screen; tie it to the popup's unmap if a slow machine shows the card
        Compositor.launch(["sh", "-c", "sleep 0.3; exec hyprpicker -a" + (SystemTools.hasNotifySend ? " -n" : "")])
        return "ok"
    }

    Process {
        id: _recorder
        // the region is picked first, so the bar turns red only once frames are being written; on a shell crash the
        // recorder gets the interrupt that finishes its file
        command: ["sh", "-c", root._dirScript("VIDEOS", "$d/Screencasts")
            + root._region + "mkdir -p \"$dir\" || exit 1; "
            + "f=\"$dir/Recording_$(date +%Y-%m-%d_%H-%M-%S).mp4\"; printf 'REC %s\\n' \"$f\"; "
            + "setpriv --pdeathsig INT true >/dev/null 2>&1 && set -- setpriv --pdeathsig INT || set --; "
            + "exec \"$@\" wf-recorder -y -g \"$g\" -f \"$f\" >/dev/null 2>&1"]
        stdout: SplitParser {
            onRead: line => {
                if (!line.startsWith("REC ")) return
                root._startedAt = Date.now()
                root._now = root._startedAt
                root._file = line.slice(4)
            }
        }
        onExited: {
            root._pending = root._file
            root._file = ""
            root._announce()
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root._now = Date.now()
    }

    // the recording itself counts as a screen share, and a share holds popups back: the card waits for it to end
    property string _pending: ""
    function _announce(): void {
        if (root._pending.length === 0 || Compositor.screenSharing || !SystemTools.hasNotifySend) return
        const f = root._pending
        root._pending = ""
        Compositor.launch(["sh", "-c", "f=$1; "
            + "if [ -s \"$f\" ]; then a=$(notify-send -a 'Screen recording' -i media-record -A default=Open "
            + "-A folder='Show in folder' 'Recording saved' \"${f##*/}\"); "
            + "case $a in folder) exec xdg-open \"${f%/*}\";; default) exec xdg-open \"$f\";; esac; "
            + "else rm -f -- \"$f\"; notify-send -a 'Screen recording' -i media-record 'Recording failed' "
            + "'wf-recorder stopped before it wrote anything'; fi", "sh", f])
    }
    Connections {
        target: Compositor
        function onScreenSharingChanged() { root._announce() }
    }

    IpcHandler {
        target: "capture"
        function screenshot(): string { return root.screenshot() }
        function record(): string { return root.toggleRecording() }
        function pick(): string { return root.pickColor() }
    }
}
