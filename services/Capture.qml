pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

// screenshots, screen recordings, the color picker and text read off the screen, each offered only while its tools are
// installed
Singleton {
    id: root

    // shell.qml reads this at startup so the IPC handler registers before Quick Actions is first opened
    readonly property bool armed: true

    readonly property bool canScreenshot: SystemTools.has("grim") && SystemTools.has("slurp")
    readonly property bool canRecord: SystemTools.has("wf-recorder") && SystemTools.has("slurp")
    readonly property bool canPick: SystemTools.has("hyprpicker") && SystemTools.has("wl-copy")
    readonly property bool canCopyText: root.canScreenshot && SystemTools.has("tesseract") && SystemTools.has("wl-copy")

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

    // what is left out dims and the choice stays as it is, under an accent edge: slurp's own wash greys the choice's
    // surroundings, which on a dark screen makes the other window look chosen
    readonly property string _picker: "slurp -o -w 2 -b 00000080 -B 00000080 -s 00000000 -c " + String(Theme.accent).slice(-6) + "ff"
    // slurp takes ready-made window boxes. Hyprland 0.57 names workspaces by address, and older versions use ids
    readonly property string _region: "g=$({ hyprctl -j monitors; hyprctl -j clients; } 2>/dev/null | awk -F'[][, ]+' '"
        + "/Workspace\":/ { want = 1 } /\"workspace\":/ { want = 2 } "
        + "want && (/\"address\":/ || (!key && /\"id\":/)) { key = $0; sub(/^[^:]*: +/, \"\", key); sub(/,$/, \"\", key) } "
        + "want && /^ *}/ { if (want == 1 && key && key != \"\\\"\\\"\") on[key] = 1; "
        + "if (want == 2 && key in on && !hid) print box; want = 0; key = \"\" } "
        + "/\"hidden\":/ { hid = /true/ } /\"at\":/ { at = $3 \",\" $4 } /\"size\":/ { box = at \" \" $3 \"x\" $4 }' | " + root._picker + ") || exit 0; "

    function screenshot(): string {
        if (!root.canScreenshot) return "error: screenshots need grim and slurp"
        if (_shooter.running) return "error: still choosing a region"
        _shooter.running = true
        return "ok"
    }

    // the shots and recordings this run saved: a card may show one, the only file outside the icon folders a card loads,
    // since Silere wrote it. Every other sender's image path stays held to the icon folders
    property var _saved: []
    // the file Silere's own card named, for its entry in history to open as a click on the card did; "" for any other
    function savedFile(entry): string {
        if (entry.appName !== "Screenshot" && entry.appName !== "Screen recording") return ""
        const name = String(entry.body ?? "").split(" · ")[0]
        return name.length > 0 ? root._saved.find(path => path.endsWith("/" + name)) ?? "" : ""
    }
    // moved to the trash from its card: the entry has nothing left to open
    function forget(entry): void {
        const gone = root.savedFile(entry)
        root._saved = root._saved.filter(path => path !== gone)
    }
    function shotSource(raw): string {
        const value = String(raw ?? "")
        const path = value.startsWith("file:///") ? value.slice(7) : ""
        return path.length > 0 && root._saved.indexOf(path) >= 0 ? IconResolver.localSource(path) : ""
    }

    BoundedProcess {
        id: _shooter
        // the pick waits on the user; one left open past this lets go of the screen
        timeoutMs: 120000
        // grim's own level 6 takes twice as long as 3 over a full screen, for a file 4% smaller
        command: ["sh", "-c", root._dirScript("PICTURES", "${XDG_SCREENSHOTS_DIR:-$d/Screenshots}")
            + root._region + "mkdir -p \"$dir\" || exit 1; "
            + "f=\"$dir/Screenshot_$(date +%Y-%m-%d_%H-%M-%S).png\"; grim -l 3 -g \"$g\" \"$f\" || exit 1; "
            + "printf 'SHOT %s\\n' \"$f\""]
        stderr: StdioCollector { id: _shotError }
        onExited: code => {
            if (code === 0 || _shooter.timedOut) return
            const detail = SafeText.lastNonEmptyLine(_shotError.text, "Check that your screenshots folder is writable.", 200)
            console.warn("Screenshot failed:", detail)
            SystemAlerts.send("Screenshot failed", detail, "normal", "dialog-error")
        }
        stdout: SplitParser {
            onRead: line => {
                if (!line.startsWith("SHOT /")) return
                const f = line.slice(5)
                root._saved = root._saved.concat([f]).slice(-8)
                root._showShot(f)
            }
        }
    }

    // a take that went wrong goes from its card, to the trash so a slip can be undone; without gio there is no button
    readonly property string _offerTrash: "command -v gio >/dev/null && set -- \"$@\" -A trash=Delete; "
    // gio takes nothing from a second drive that has no trash of its own
    readonly property string _toTrash: "trash) gio trash -- \"$f\" || exec notify-send -h string:x-silere-answer:1 -a Silere -i dialog-error "
        + "'Could not move it to the trash' \"It is still in ${f%/*}\";; "

    // the card is Silere's own: click opens the shot, Edit opens satty when it is installed. an older notify-send
    // has no -n for the app's icon, so it gets the card without the shot. Started outside the shell,
    // so the clipboard and the card outlive a restart
    function _showShot(f: string): void {
        Compositor.launch(["sh", "-c", "f=$1; dir=${f%/*}; body=${f##*/}; "
            + "command -v wl-copy >/dev/null && wl-copy -t image/png < \"$f\" "
            + "&& body=\"$body · copied to the clipboard\"; "
            + "command -v notify-send >/dev/null || exit 0; "
            + "set -- -A default=Open; command -v satty >/dev/null && set -- \"$@\" -A edit=Edit; "
            + "set -- \"$@\" -A folder=Folder; " + root._offerTrash
            + "say() { notify-send -h string:x-silere-answer:1 -a Screenshot \"$@\" 'Screenshot saved' \"$body\"; }; "
            + "a=$(say -n applets-screenshooter -i \"file://$f\" \"$@\" 2>/dev/null) || a=$(say -i applets-screenshooter \"$@\"); "
            + "case $a in edit) exec satty --filename \"$f\" --output-filename \"$f\";; "
            + "" + root._toTrash + "folder) exec xdg-open \"$dir\";; default) exec xdg-open \"$f\";; esac", "sh", f])
    }

    // the words in a window, a screen or a dragged region, straight to the clipboard: nothing is saved, and the card
    // naming the first line stays out of history. The capture is doubled: tesseract misread a quarter of 13 px text
    // at its own size and under 1% at twice that. It reads in the languages installed; past three, a whole language
    // group is installed, and English alone keeps it quick
    function copyText(): string {
        if (!root.canCopyText) return "error: copying text needs grim, slurp, tesseract and wl-copy"
        Compositor.launch(["sh", "-c", "say() { command -v notify-send >/dev/null "
            + "&& notify-send -h string:x-silere-answer:1 -e -a 'Copy Text' -i edit-copy-symbolic -- \"$@\"; }; "
            + "l=$(tesseract --list-langs 2>/dev/null | awk 'NR > 1 && !/^(osd|equ)$/ { n++; "
            + "all = all (n > 1 ? \"+\" : \"\") $0; if ($0 == \"eng\") eng = 1; if (n == 1) first = $0 } "
            + "END { print n <= 3 ? all : eng ? \"eng\" : first }'); "
            + "if [ -z \"$l\" ]; then say 'Copy Text needs a language pack' "
            + "'Install Tesseract data for the language you want to copy.'; exit; fi; "
            + root._region
            + "t=$(grim -s 2 -g \"$g\" - | tesseract stdin stdout -l \"$l\" 2>/dev/null) "
            + "|| { say 'Copy Text failed' 'Could not read the selected area.'; exit; }; "
            + "t=$(printf %s \"$t\" | tr -d '\\f' | sed -e 's/[[:space:]]*$//'); "
            + "n=$(printf '%s\\n' \"$t\" | sed -n '/[^[:space:]]/{p;q;}' | cut -c1-120); "
            + "if [ -z \"$n\" ]; then say 'No text found' 'Nothing readable there'; "
            + "elif printf %s \"$t\" | wl-copy; then say 'Text copied' \"$n\"; "
            + "else say 'Copy Text failed' 'Could not write to the clipboard.'; fi"])
        return "ok"
    }

    function toggleRecording(): string { return root._record(false) }
    // the sound that plays goes in, never the microphone, so a clip of a video or a game keeps its audio
    function toggleRecordingWithSound(): string { return root._record(true) }

    property bool _sound: false
    function _record(sound: bool): string {
        if (root.recording) {
            // wf-recorder finishes the file on it. Not an interrupt: sh cannot catch one it was started ignoring, as
            // anything run in the background is
            _recorder.signal(15)
            return "stopped"
        }
        if (_recorder.running) return "error: still choosing a region"
        if (!root.canRecord) return "error: recording needs wf-recorder and slurp"
        root._sound = sound
        _recorder.running = true
        return "choosing a region"
    }

    function pickColor(): string {
        if (!root.canPick) return "error: the color picker needs hyprpicker and wl-copy"
        // shortcut: a fixed wait lets Quick Actions fade out before hyprpicker freezes the screen; tie it to the popup's unmap if a slow machine shows the card
        // its own notice comes under its own name, which Do Not Disturb holds back. The swatch is named by its color, as a
        // path drawn once stays cached
        Compositor.launch(["sh", "-c", "sleep 0.3; c=$(hyprpicker -ab | grep '^#') && command -v notify-send >/dev/null || exit 0; "
            + "f=\"${XDG_RUNTIME_DIR:-/tmp}/silere-color-${c#?}.svg\"; printf '<svg xmlns=\"http://www.w3.org/2000/svg\" "
            + "width=\"64\" height=\"64\"><rect width=\"64\" height=\"64\" rx=\"14\" fill=\"%s\"/></svg>' \"$c\" > \"$f\"; "
            + "exec notify-send -h string:x-silere-answer:1 -e -a 'Pick Color' -i \"$f\" -- \"$c\" 'Copied to the clipboard'"])
        return "ok"
    }

    Process {
        id: _recorder
        // the region is picked first, so the bar turns red only once frames are being written. Without the interrupt a
        // recording has no index and no player opens it, and a restart or a crash kills this process outright: sh takes
        // the kill, and its death interrupts the recorder
        command: ["sh", "-c", root._dirScript("VIDEOS", "$d/Screencasts")
            + root._region + "mkdir -p \"$dir\" || exit 1; "
            + "f=\"$dir/Recording_$(date +%Y-%m-%d_%H-%M-%S).mp4\"; printf 'REC %s\\n' \"$f\"; "
            + "set -- wf-recorder -y" + (root._sound ? " --audio=@DEFAULT_MONITOR@" : "") + " -g \"$g\" -f \"$f\"; "
            + "setpriv --pdeathsig INT true >/dev/null 2>&1 || exec \"$@\" >/dev/null 2>&1; "
            + "trap 'kill -INT $!' TERM; setpriv --pdeathsig INT \"$@\" >/dev/null 2>&1 & wait $!; wait $! 2>/dev/null"]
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
            if (root._file.length > 0) root._saved = root._saved.concat([root._file]).slice(-8)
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
            + "if [ -s \"$f\" ]; then set -- -A default=Open -A folder=Folder; " + root._offerTrash
            + "a=$(notify-send -h string:x-silere-answer:1 -a 'Screen recording' -i media-record \"$@\" 'Recording saved' \"${f##*/}\"); "
            + "case $a in " + root._toTrash + "folder) exec xdg-open \"${f%/*}\";; default) exec xdg-open \"$f\";; esac; "
            + "else rm -f -- \"$f\"; notify-send -h string:x-silere-answer:1 -a 'Screen recording' -i media-record 'Recording failed' "
            + "'wf-recorder stopped before it wrote anything. Run it in a terminal to see why.'; fi", "sh", f])
    }
    Connections {
        target: Compositor
        function onScreenSharingChanged() { root._announce() }
    }

    IpcHandler {
        target: "capture"
        function screenshot(): string { return root.screenshot() }
        function record(): string { return root.toggleRecording() }
        function recordsound(): string { return root.toggleRecordingWithSound() }
        function pick(): string { return root.pickColor() }
        function text(): string { return root.copyText() }
    }
}
