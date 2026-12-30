import QtQuick
import Quickshell
import "../../services"
import "controls"

// the window title's menu: what the title bar a tiling window lacks would hold, for the window the title named. A line
// parts what it is, where it goes, how it shows and the rest
SettingsCard {
    id: root

    readonly property var win: ControlPopupState.window
    readonly property var _app: root.win ? IconResolver.appMeta(root.win.appId) : null
    // in full where the bar cuts it short, but a page-long one would push the actions down
    readonly property string _title: SafeText.singleLineText(root.win?.title ?? "", 200)
    readonly property bool _game: root._title.length > 0 && IconResolver.namelessGame(root._appId)
    readonly property var _state: Compositor.windowState(root.win)
    readonly property string _appId: root.win ? String(root.win.cls || root.win.appId) : ""
    property bool _copied: false

    // the numbers the bar's strip starts with and any opened past them; where each output counts its own, that output's
    function targets(workspaces, perOutput: bool, output: string, least: int): var {
        const ids = workspaces.filter(ws => ws.wsId > 0 && (!perOutput || ws.output === output)).map(ws => ws.wsId)
        if (!perOutput) for (let id = 1; id <= least; id++) if (ids.indexOf(id) < 0) ids.push(id)
        return ids.sort((a, b) => a - b)
    }
    function labelOf(id: int): string {
        return Compositor.workspaces.find(ws => ws.wsId === id && ws.output === root.win?.output)?.label || String(id)
    }
    function run(action: string, wsId = 0): void {
        ControlPopupState.close()
        Compositor.windowAction(root.win, action, wsId)
    }

    Component.onCompleted: Compositor.refreshToplevels()
    Connections {
        target: ControlPopupState
        function onOpenChanged() {
            root._copied = false
            if (ControlPopupState.open) Compositor.refreshToplevels()
        }
    }

    ControlRow {
        glyph: "󰖯"
        glyphSource: root._app?.icon ?? ""
        title: root._game ? root._title : root._app?.name || "Window"
        status: root._game ? "" : root._title
        passive: true
    }
    ChoiceChipRow {
        visible: Compositor.caps.windowMove && model.length > 1
        glyph: "󰁔"
        label: "Move to workspace"
        model: root.targets(Compositor.workspaces, Compositor.perOutputWorkspaceIds, root.win?.output ?? "",
            ShellSettings.wsMinVisible).map(id => ({ value: id, label: root.labelOf(id) }))
        currentValue: root.win?.wsId ?? 0
        onChosen: value => root.run("move", value)
    }
    InlineOptionRow {
        visible: Compositor.caps.windowFloat
        glyph: "󰉈"
        label: "Floating"
        selected: !!root._state.floating
        onTriggered: root.run("float")
    }
    InlineOptionRow {
        // Hyprland pins only a floating window
        visible: Compositor.caps.windowPin && !!root._state.floating
        glyph: "󰐃"
        label: "On every workspace"
        readonly property bool suppressDividerAbove: true
        selected: !!root._state.pinned
        onTriggered: root.run("pin")
    }
    InlineOptionRow {
        glyph: "󰊓"
        label: "Fullscreen"
        readonly property bool suppressDividerAbove: true
        onTriggered: root.run("fullscreen")
    }
    InlineOptionRow {
        visible: root._appId.length > 0
        glyph: "󰆏"
        label: "Copy app ID"
        status: root._copied ? "Copied" : root._appId
        onTriggered: {
            Quickshell.clipboardText = root._appId
            root._copied = true
        }
    }
    InlineOptionRow {
        glyph: "󰅖"
        label: "Close window"
        readonly property bool suppressDividerAbove: true
        onTriggered: root.run("close")
    }
}
