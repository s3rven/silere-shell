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
    readonly property real _x0: 14
    readonly property real _x1: Math.max(_x0 + 1, width - 12)
    readonly property real _top: 12
    readonly property real _bottom: _top + _graphH

    visible: root.runs.length > 0
    width: parent ? parent.width : 0
    height: root.runs.length > 0 ? _bottom + _labels.height + 10 : 0

    Accessible.role: Accessible.Graphic
    Accessible.name: "Battery charge over the last 24 hours"

    function objectPath(native: string): string {
        return "/org/freedesktop/UPower/devices/battery_" + native.replace(/[^A-Za-z0-9_]/g, "_")
    }

    // UPower answers newest first as [time, percent, state]; state 0 is the empty mark it writes at each boot
    function parseHistory(text: string, now: real): var {
        let rows = []
        try { rows = JSON.parse(text).data[0] } catch (e) { return [] }
        if (!Array.isArray(rows)) return []
        const start = now - root.span
        const sorted = rows.filter(r => Array.isArray(r) && r.length >= 3 && isFinite(r[0]) && isFinite(r[1]))
            .sort((a, b) => a[0] - b[0])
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
    readonly property var runs: root.runsFor(root.points, Date.now() / 1000, Battery.pct, !Battery.onBattery,
        root._x0, root._x1, root._top, root._bottom)
    readonly property bool _anyPlugged: root.runs.some(r => r.plugged)

    // the tool scan can finish after the details are built
    readonly property bool _ready: root._wanted && root.nativePath.length > 0 && SystemTools.hasBusctl
    on_ReadyChanged: root.refresh()
    function refresh(): void {
        if (!root._ready || _read.running) return
        _read.exec(["busctl", "--system", "--json=short", "--timeout=3", "call", "org.freedesktop.UPower",
            root.objectPath(root.nativePath), "org.freedesktop.UPower.Device", "GetHistory", "suu", "charge",
            String(root.span + 3600), "240"])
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

    // half and empty: the scale is always the whole battery, so a slope reads the same on every open
    Hairline {
        x: root._x0; width: root._x1 - root._x0
        y: Math.round((root._top + root._bottom) / 2)
        color: Theme.withAlpha(Theme.text, 0.06)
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
            fillColor: Theme.withAlpha(Theme.accent, 0.10)
            PathMultiline {
                paths: root.runs.map(r => r.pts.concat([Qt.point(r.pts[r.pts.length - 1].x, root._bottom),
                    Qt.point(r.pts[0].x, root._bottom)]))
            }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.withAlpha(Theme.accent, 0.85)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.runs.filter(r => !r.plugged).map(r => r.pts) }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.withAlpha(Theme.success, 0.85)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.runs.filter(r => r.plugged).map(r => r.pts) }
        }
    }

    Item {
        id: _labels
        x: root._x0
        y: root._bottom + 4
        width: root._x1 - root._x0
        height: _ago.implicitHeight

        ShellText {
            id: _ago
            text: "24 h ago"
            color: Theme.menuTextQuiet
            font.pixelSize: Settings.fontCaption
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 5
            visible: root._anyPlugged
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 10; height: 2; radius: 1
                color: Theme.withAlpha(Theme.success, 0.85)
            }
            ShellText {
                text: "Plugged in"
                color: Theme.menuTextQuiet
                font.pixelSize: Settings.fontCaption
            }
        }
        ShellText {
            anchors.right: parent.right
            text: "Now"
            color: Theme.menuTextQuiet
            font.pixelSize: Settings.fontCaption
        }
    }
}
