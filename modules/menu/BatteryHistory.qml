pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell.Io
import "../../config"
import "../../services"
import "../common"

// the last day's charge from UPower's own record: how fast it fell on battery, and when it was plugged in.
// Read once as it is built and once a minute while a menu is open; nothing is kept between opens
Item {
    id: root

    // the kernel's name for the battery (BAT0), which names UPower's object for it
    property string nativePath: ""
    readonly property int span: 86400
    // oldest first, { t, v, plugged }; a null is a boot, where the line breaks
    property var points: []
    readonly property bool _wanted: MenuState.open || ControlPopupState.open

    readonly property int _graphH: 56
    readonly property real _x0: Metrics.wellTrail
    readonly property real _x1: Math.max(_x0 + 1, width - Metrics.wellTrail)
    readonly property real _top: 10
    readonly property real _bottom: _top + _graphH

    visible: root.runs.length > 0
    width: parent ? parent.width : 0
    height: root.runs.length > 0 ? _bottom + 4 + _ago.implicitHeight + 6 : 0

    Accessible.role: Accessible.Graphic
    Accessible.name: "Battery charge over the last 24 hours"
    Accessible.description: root.runs.some(r => r.plugged) ? "Plugged-in time is shaded" : ""

    // not "native": Qt 6.10 still reserves the word and refuses the whole file
    function objectPath(name: string): string {
        return "/org/freedesktop/UPower/devices/battery_" + name.replace(/[^A-Za-z0-9_]/g, "_")
    }

    // UPower answers newest first as [time, percent, state]; state 0 is the empty mark it writes at each boot, in the
    // same second as the first reading after it. The last boot is taken from the uptime below the answer: beside
    // Windows the clock starts hours ahead, and so does that boot's mark
    function parseHistory(text: string, now: real): var {
        let rows = []
        const [answer, uptime] = text.split("\n")
        try { rows = JSON.parse(answer).data[0] } catch (e) { return [] }
        if (!Array.isArray(rows)) return []
        const start = now - root.span
        const boot = now - (parseFloat(uptime) || Infinity)
        const sorted = rows.filter(r => Array.isArray(r) && r.length >= 3 && isFinite(r[0]) && isFinite(r[1])
                && !(r[2] === 0 && r[0] > boot && isFinite(boot)))
            .concat(isFinite(boot) ? [[boot, 0, 0]] : [])
            .sort((a, b) => a[0] - b[0] || (b[2] === 0) - (a[2] === 0))
        const out = []
        for (let i = 0; i < sorted.length; i++) {
            const [t, v, state] = sorted[i]
            // the last reading before the window starts the line at its left edge
            if (t < start && !(i + 1 < sorted.length && sorted[i + 1][0] <= start)) {
                out.push(state === 0 ? null : { t: start, v: v, plugged: state !== 2 && state !== 3 && state !== 6 })
                continue
            }
            if (t < start || t > now) continue
            out.push(state === 0 ? null : { t: t, v: v, plugged: state !== 2 && state !== 3 && state !== 6 })
        }
        return out
    }

    // the record plus the reading now, as runs of one kind: on battery or plugged in, broken at each boot
    function runsFor(points, now: real, pct: real, plugged: bool, x0: real, x1: real, top: real, bottom: real): var {
        const series = points.concat(pct > 0 ? [{ t: now, v: pct, plugged: plugged }] : [])
        const start = now - root.span
        const at = p => Qt.point(x0 + (x1 - x0) * (p.t - start) / root.span, bottom - (bottom - top) * Math.min(100, p.v) / 100)
        const runs = []
        let run = null
        for (let i = 0; i + 1 < series.length; i++) {
            const a = series[i], b = series[i + 1]
            if (!a || !b) { run = null; continue }
            // the state a reading carries holds until the next one
            if (!run || run.plugged !== a.plugged) {
                run = { plugged: a.plugged, pts: [at(a)] }
                runs.push(run)
            }
            run.pts.push(at(b))
        }
        return runs
    }
    // this battery's own charge: beside a second one, Battery.pct is the two together
    readonly property var _device: Battery.detailDevices.find(d => d.nativePath === root.nativePath) ?? null
    readonly property real _pct: root._device ? Battery.normalizedPercent(root._device.percentage) : Battery.pct
    readonly property var runs: root.runsFor(root.points, Date.now() / 1000, root._pct, !Battery.onBattery,
        root._x0, root._x1, root._top, root._bottom)

    // the tool scan can finish after the details are built
    readonly property bool _ready: root._wanted && root.nativePath.length > 0 && SystemTools.hasBusctl
    on_ReadyChanged: root.refresh()
    function refresh(): void {
        if (!root._ready || _read.running) return
        // asked for fewer points than it holds, UPower merges them and marks the newest as a boot
        _read.exec(["sh", "-c", 'busctl --system --json=short --timeout=3 call org.freedesktop.UPower "$1" '
            + 'org.freedesktop.UPower.Device GetHistory suu charge "$2" 5000 && cat /proc/uptime', "sh",
            root.objectPath(root.nativePath), String(root.span + 3600)])
    }
    Component.onCompleted: root.refresh()
    Timer { interval: 60000; repeat: true; running: root._ready; onTriggered: root.refresh() }

    BoundedProcess {
        id: _read
        timeoutMs: 4000
        stdout: StdioCollector { id: _out }
        onExited: code => {
            if (code === 0 && !_read.timedOut) root.points = root.parseHistory(_out.text, Date.now() / 1000)
        }
        Component.onDestruction: running = false
    }

    // plugged-in time as a faint band behind the line, so one line reads the whole day and a rise explains itself
    Repeater {
        model: root.runs.filter(r => r.plugged)
        Rectangle {
            required property var modelData
            x: modelData.pts[0].x
            y: root._top
            width: Math.max(1, modelData.pts[modelData.pts.length - 1].x - x)
            height: root._graphH
            color: Theme.withAlpha(Theme.success, 0.09)
        }
    }
    Hairline {
        x: root._x0; width: root._x1 - root._x0
        y: root._bottom
        color: Theme.menuTrack
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                y1: root._top
                y2: root._bottom
                GradientStop { position: 0; color: Theme.withAlpha(Theme.accent, 0.20) }
                GradientStop { position: 1; color: Theme.withAlpha(Theme.accent, 0.0) }
            }
            PathMultiline {
                paths: root.runs.map(r => r.pts.concat([Qt.point(r.pts[r.pts.length - 1].x, root._bottom),
                    Qt.point(r.pts[0].x, root._bottom)]))
            }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.withAlpha(Theme.accent, 0.9)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.runs.map(r => r.pts) }
        }
    }

    // the reading now; after a boot with none recorded since, no line reaches it
    Rectangle {
        visible: root._pct > 0
        width: 7; height: 7; radius: 3.5
        x: root._x1 - width / 2
        y: root._bottom - root._graphH * Math.min(100, root._pct) / 100 - height / 2
        antialiasing: true
        color: Theme.accent
        border.width: 1.5
        border.color: Theme.menuCardSolid
    }

    ShellText {
        id: _ago
        x: root._x0
        y: root._bottom + 4
        text: "24 h ago"
        color: Theme.menuTextQuiet
        font.pixelSize: Settings.fontAmpleDetail
    }
    ShellText {
        anchors.right: parent.right
        anchors.rightMargin: root.width - root._x1
        y: root._bottom + 4
        text: "Now"
        color: Theme.menuTextQuiet
        font.pixelSize: Settings.fontAmpleDetail
    }
}
