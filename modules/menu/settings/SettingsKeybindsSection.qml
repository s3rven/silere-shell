import QtQuick
import Quickshell
import Quickshell.Io
import "../../../config"
import "../../../services"
import "../../common"
import "../controls"
import "../../../services/KeybindList.js" as KeybindList

// the calls of Silere worth a key, each a line to paste into the compositor's config, folded so the list under them shows:
// the compositor's shortcuts and what each does, read from Hyprland when the page opens or the config is saved. Nothing polls
CardColumns {
    id: root

    property var rows: []
    property bool loaded: false
    property string failure: ""
    property string query: ""
    readonly property var shown: KeybindList.filter(root.rows, root.query)
    // the config's language, read off its binds; with none read yet, Lua, as Hyprland 0.55 and later read only that
    readonly property bool lua: root.rows.length === 0 || root.rows.some(r => r.lua)
    readonly property int unnamed: root.rows.filter(r => !r.own).length
    // a line names the launcher as the compositor will find it: on PATH, or this copy's own
    readonly property string launcher: !SystemTools.ready || SystemTools.hasSilere ? "silere"
        : KeybindList.launcherWord(Quickshell.shellDir + "/scripts/silere")
    // niri's and Umbriel's binds cannot be read, but Silere's own lines can still be offered in their language
    readonly property string syntax: Compositor.caps.bindSyntax || ""
    readonly property bool offered: root.syntax.length > 0
    readonly property var suggestions: KeybindList.suggest(root.rows, root.syntax || root.lua,
        !root.offered && Compositor.globalShortcuts, root.launcher,
        { screenshot: Capture.canScreenshot, record: Capture.canRecord, pick: Capture.canPick,
            text: Capture.canCopyText })
    property string copied: ""

    // a save while a read runs reads again once it ends; that read may have started before the change
    property bool _readAgain: false
    function load(): void {
        if (!Compositor.caps.readsBinds) return
        if (_read.running) {
            root._readAgain = true
            return
        }
        _read.running = true
    }
    Component.onCompleted: root.load()
    // a bind added since the page last showed appears when it opens again
    Connections {
        target: MenuState
        function onSettingsSectionChanged() { if (MenuState.settingsSection === "keybinds") root.load() }
    }
    // a line pasted from below shows as bound once the config is saved
    Connections {
        target: Compositor
        function onConfigReloaded() { if (MenuState.settingsSection === "keybinds") root.load() }
    }
    Timer { id: _copiedHold; interval: 1600; onTriggered: root.copied = "" }

    BoundedProcess {
        id: _read
        timeoutMs: 5000
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector { id: _out }
        onExited: code => {
            const parsed = _read.completedSuccessfully(code) ? KeybindList.parse(_out.text, 500) : null
            root.failure = parsed ? "" : "Could not read Hyprland's keybinds"
            if (parsed) root.rows = parsed
            root.loaded = true
            if (root._readAgain) {
                root._readAgain = false
                Qt.callLater(root.load)
            }
        }
    }

    SettingsCard {
        visible: root.offered || Compositor.caps.readsBinds && root.loaded && root.failure.length === 0
        MoreRows {
            id: _calls
            title: "Add a Silere shortcut"
            searchKey: "row:addkey"
            description: "Lines to copy for the menu, quick actions, screenshots and more"
            // the whole page where the compositor's own shortcuts cannot be read
            open: !Compositor.caps.readsBinds
            HintText {
                text: root.syntax === "kdl" ? "Copy a line and paste it inside the binds block of config.kdl. niri refuses a key bound twice, so check it is free first."
                    : root.offered ? "Copy a line and paste it under [keybinds] in config.toml. Umbriel refuses a key bound twice, so check it is free first."
                    : "Copy a line, paste it into " + (root.lua ? "hyprland.lua" : "hyprland.conf")
                        + " and save. Hyprland applies it at once."
            }
            Repeater {
                model: _calls.rowsWanted ? root.suggestions : []
                ControlRow {
                    required property var modelData
                    readonly property bool bound: modelData.bound.length > 0
                    glyph: modelData.glyph
                    title: modelData.label
                    status: bound ? "On " + modelData.bound
                        : modelData.free ? "Copies a line for " + modelData.keys
                        : modelData.keys + " is taken; change the key after you paste"
                    statusColor: !bound && !modelData.free ? Theme.warning : "transparent"
                    valueText: bound ? "" : root.copied === modelData.call ? "Copied" : "Copy"
                    valueIsAction: !bound
                    passive: bound
                    onActivated: {
                        Quickshell.clipboardText = modelData.line
                        root.copied = modelData.call
                        _copiedHold.restart()
                    }
                }
            }
        }
    }

    SettingsCard {
        title: "Your shortcuts"
        summary: !root.loaded || root.rows.length === 0 ? ""
            : root.query.trim().length > 0 ? root.shown.length + " of " + root.rows.length
            : root.rows.length + " in your Hyprland config"

        ControlRow {
            visible: !Compositor.caps.readsBinds
            title: "Not listed here"
            status: Compositor.caps.bindsHint || "Silere can read them from Hyprland only; yours are in your compositor's config."
            passive: true
        }

        Item {
            visible: Compositor.caps.readsBinds
            width: parent.width
            height: Metrics.snap4Up(_field.height + 24)
            Rectangle {
                id: _field
                x: Metrics.amplePad
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - x * 2)
                height: 4 * Math.ceil(Math.max(Metrics.rowHeightFor(36), _input.implicitHeight + 20) / 4)
                radius: Theme.radiusField
                color: Theme.menuControl
                transform: PixelSnap { item: _field; dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1 }
                OutlineBorder {
                    radius: parent.radius
                    outlineWidth: 1
                    outlineColor: _input.activeFocus ? Theme.withAlpha(Theme.accent, Theme.focusRingSoftAlpha)
                        : Theme.menuControlLine
                    ColorFade on outlineColor {}
                }
                ShellTextInput {
                    id: _input
                    anchors.fill: parent
                    anchors.margins: 10
                    font.pixelSize: Settings.fontAmpleControl
                    onTextEdited: root.query = text
                    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape && text.length > 0) event.accepted = true }
                    Keys.onEscapePressed: event => {
                        if (text.length === 0) { event.accepted = false; return }
                        text = ""
                        root.query = ""
                        event.accepted = true
                    }
                    maximumLength: 128
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    Accessible.name: "Filter keybinds"
                    Accessible.description: "Words from what a bind does or its keys"
                    revealTarget: _field
                    placeholder: "Filter, such as volume or Super + Q"
                }
            }
        }

        // one block of rows, not a card row each: the card re-reads every row each time one is added, so 500 binds
        // took a gigabyte and froze the shell 3.5 s. Each row draws the divider above it instead
        Column {
            width: parent.width
            bottomPadding: 8
            Repeater {
                // a count, so typing in the filter rebinds rows instead of rebuilding them
                model: root.shown.length
                delegate: Item {
                    id: _bind
                    required property int index
                    readonly property var bind: root.shown[_bind.index] ?? null
                    readonly property bool described: !!_bind.bind && _bind.bind.action.length > 0
                    // a reading such as "Run a command" names a kind of bind, not this one
                    readonly property bool exact: _bind.described && _bind.bind.exact
                    width: parent ? parent.width : 0
                    height: Math.max(Metrics.rowHeightFor(40), _action.implicitHeight + 16)
                    Accessible.role: Accessible.StaticText
                    Accessible.name: _bind.bind ? (_bind.described ? _bind.bind.action : "No description") + ", " + _bind.bind.keys : ""

                    // as the card's own dividers draw: whole logical pixels, one output pixel thick
                    Rectangle {
                        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
                        visible: _bind.index > 0
                        x: Metrics.amplePad
                        y: Math.round(_bind.y) - _bind.y
                        width: Math.max(0, parent.width - x * 2)
                        height: Math.max(1, Math.ceil(_dpr - 0.5)) / _dpr
                        antialiasing: false
                        color: Theme.menuDivider
                    }

                    ShellText {
                        id: _keys
                        anchors.right: parent.right
                        anchors.rightMargin: Metrics.amplePad
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.round(parent.width * 0.5))
                        horizontalAlignment: Text.AlignRight
                        text: _bind.bind ? (_bind.bind.submap.length > 0 ? _bind.bind.submap + " · " : "") + _bind.bind.keys : ""
                        color: Theme.menuTextDetail
                        font.pixelSize: Settings.fontAmpleControl
                        elide: Text.ElideLeft
                    }
                    ShellText {
                        id: _action
                        x: Metrics.amplePad
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, _keys.x - x - Metrics.ampleGap)
                        text: _bind.described ? _bind.bind.action : "No description"
                        color: _bind.exact ? Theme.text : _bind.described ? Theme.menuTextDetail : Theme.menuTextQuiet
                        font.pixelSize: Settings.fontAmple
                        elide: Text.ElideRight
                    }
                }
            }
        }

        HintText {
            visible: Compositor.caps.readsBinds && root.loaded && (root.failure.length > 0 || root.shown.length === 0)
            text: root.failure.length > 0 ? root.failure
                : root.rows.length === 0 ? "Hyprland reports no keybinds." : "No keybind matches."
            textColor: root.failure.length > 0 ? Theme.menuTextWarning : Theme.menuTextDetail
        }
        HintText {
            visible: Compositor.caps.readsBinds && root.loaded && root.failure.length === 0 && root.unnamed > 0
                && root.query.trim().length === 0
            text: (root.unnamed === root.rows.length ? "No bind has a description, so each is named by what it does."
                    : root.unnamed === 1 ? "One bind has no description, so it is named by what it does."
                    : root.unnamed + " binds have no description, so they are named by what they do.")
                + (root.lua ? " To name one, add { description = \"…\" } to its hl.bind."
                    : " To name one, write it as bindd = SUPER, Q, Terminal, exec, kitty.")
        }
    }
}
