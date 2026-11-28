pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string conflict: ""
    // a first answer has landed (or a notification proved Silere holds the name): the welcome waits for it
    property bool   settled: false
    property bool   _checked: false
    property int    _generation: 0
    // test shells share the desktop bus, where the real notification owner is expected
    property bool _sandboxed: Quickshell.env("SILERE_SANDBOX") === "1"
    readonly property bool armed: SystemTools.hasBusctl

    function _check(): void {
        if (_sandboxed || _checked || !SystemTools.ready || !SystemTools.hasBusctl) return
        _checked = true
        _delay.start()
    }

    function recheck(): void {
        root._generation++
        _delay.stop()
        if (_proc.running) _proc.running = false
        root._checked = false
        root._check()
        // the last answer stands until the next one lands: clearing it raised the alert again on every tool rescan
        if (!root._checked) root.conflict = ""
    }

    // a notification reaching Silere's own server proves it holds the name: clear at once, ignore a check in flight
    function owned(): void {
        root._generation++
        _delay.stop()
        root._checked = true
        root.conflict = ""
        root.settled = true
    }

    Component.onCompleted: _check()
    Connections {
        target: SystemTools
        function onReadyChanged() { root._check() }
        function onScanRevisionChanged() { root.recheck() }
    }

    // settle delay: let our server and any autostarted daemon finish racing before we ask who won
    Timer {
        id: _delay
        interval: 5000
        onTriggered: {
            _proc._generation = root._generation
            _proc.running = true
        }
    }

    BoundedProcess {
        id: _proc
        property int _generation: 0
        timeoutMs: 5000
        // ignore only this process. Another Quickshell instance can own the notification name too, and is still a real conflict worth showing
        command: ["bash", "-c",
            "self=$1; raw=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetNameOwner s org.freedesktop.Notifications 2>/dev/null); " +
            "set -- $raw; o=${2#\\\"}; o=${o%\\\"}; [ -n \"$o\" ] || exit 0; " +
            "raw=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s \"$o\" 2>/dev/null); " +
            "set -- $raw; p=$2; case $p in ''|*[!0-9]*) exit 0;; esac; " +
            "[ \"$p\" = \"$self\" ] && exit 0; " +
            "c=; IFS= read -r c < \"/proc/$p/comm\" 2>/dev/null || exit 0; " +
            "case \"$c\" in qs|quickshell) n=; prev=; " +
            "while IFS= read -r -d '' a; do case $prev in -c|--config|-p|--path) n=$a;; esac; " +
            "case $a in --config=*|--path=*) n=${a#*=};; esac; prev=$a; done < \"/proc/$p/cmdline\"; " +
            "n=${n%/}; case $n in *.qml) n=${n%/*};; esac; n=${n##*/}; c=\"Quickshell${n:+ ($n)}\";; esac; " +
            "case \"$c\" in \"\") exit 0;; *) echo \"$c\";; esac",
            "bash", String(Quickshell.processId)]
        stdout: StdioCollector { id: _out }
        onExited: {
            if (_proc._generation !== root._generation) return
            root.settled = true
            const name = SafeText.singleLineText(_out.text, 64).trim()
            if (name === root.conflict) return
            root.conflict = name
            if (name.length === 0) return
            console.warn("silere-shell: notifications are owned by '" + name +
                "', not Silere — its notification server is inactive. Stop the other daemon to use Silere's notifications.")
        }
    }
}
