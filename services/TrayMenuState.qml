pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

AnchoredPopupState {
    id: root

    readonly property bool armed: true
    property var surfaceScreen: null
    property QtObject sourceItem: null
    // QtObject (not var) so the reference auto-nulls when the SNI item dies with the menu open
    property QtObject menuHandle: null

    onMenuHandleChanged: if (open && menuHandle === null) close()
    onSourceItemChanged: if (open && sourceItem === null) close()
    // opened from the keyboard: the menu lands on its first entry
    property bool keyboardEntry: false
    // every close path lands here, so the menu-specific handles clear without overriding close()
    onOpenChanged: if (!open) {
        sourceItem = null
        menuHandle = null
        keyboardEntry = false
    }

    // the bar never takes keyboard focus, so a keybind is the way in; the tray on the active monitor answers first
    signal keyboardOpenRequested(string screenName)
    // the IPC call and the Hyprland global shortcut open the first tray menu the same way
    function keybindToggle(): string {
        if (root.open) { root.close(); return "ok" }
        if (!ShellSettings.trayWidget) return "error: the system tray is hidden; show it in Settings › Widgets"
        root.keyboardOpenRequested(Monitors.activeName)
        if (!root.open) root.keyboardOpenRequested("")
        return root.open ? "ok" : "error: no tray app is showing on a bar"
    }

    IpcHandler {
        target: "tray"

        function toggle(): string { return root.keybindToggle() }
        function close(): void { root.close() }
    }

    Connections {
        target: ShellSettings
        function onTrayWidgetChanged() { if (!ShellSettings.trayWidget) root.close() }
        function onTrayHiddenChanged() {
            if (root.sourceItem && ShellSettings.trayItemHidden(ShellSettings.trayKey(root.sourceItem)))
                root.close()
        }
    }

    // an app that autostarts before the tray's watcher exists registers into nothing and never retries; one pass
    // once the watcher is up adopts those items, as KDE's own watcher does. Later apps find it and register themselves
    property bool _orphanScanDone: false
    function recoverOrphanItems(): void {
        if (root._orphanScanDone || Quickshell.env("SILERE_SANDBOX") === "1") return
        root._orphanScanDone = true
        _orphanDelay.restart()
    }
    property Timer _orphanDelay: Timer {
        id: _orphanDelay
        interval: 1500
        onTriggered: _orphanScan.running = true
    }
    property BoundedProcess _orphanScan: BoundedProcess {
        id: _orphanScan
        timeoutMs: 10000
        environment: ({ "LC_ALL": "C" })
        command: ["sh", "-c",
            'command -v busctl >/dev/null 2>&1 || exit 0; w=org.kde.StatusNotifierWatcher; '
            + 'reg=$(busctl --user get-property $w /StatusNotifierWatcher $w RegisteredStatusNotifierItems 2>/dev/null) || exit 0; '
            + 'reg=$(printf "%s\\n" "$reg" | tr " " "\\n" | tr -d "\\042" | sed "s|/.*||"); '
            + 'busctl --user list --no-legend --acquired 2>/dev/null | while read -r name rest; do '
            // the spec's own prefix and KDE's: Electron apps take the first
            + 'case $name in org.kde.StatusNotifierItem-*|org.freedesktop.StatusNotifierItem-*) ;; *) continue ;; esac; '
            + 'printf "%s\\n" "$reg" | grep -qxF "$name" && continue; '
            // an item can register under its unique name while owning a well-known one: the same icon, not an orphan
            + 'owner=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetNameOwner s "$name" '
            + '2>/dev/null | cut -d" " -f2 | tr -d "\\042"); '
            + '[ -n "$owner" ] && printf "%s\\n" "$reg" | grep -qxF "$owner" && continue; '
            + 'busctl --user call $w /StatusNotifierWatcher $w RegisterStatusNotifierItem s "$name" >/dev/null 2>&1; '
            + 'done']
    }

    // libayatana's icons (Steam, Spotify) answer a click with an error, meant to bring up their menu, and quickshell keeps
    // that error to itself. Their address in the watcher's list ends in their id, so those are asked from here
    property bool asksFirst: SystemTools.hasBusctl
    property QtObject _clicked: null
    property var _clickMenu: null
    function activate(item, openMenu): void {
        if (!root.asksFirst) { item.activate(); return }
        if (_click.running) return
        root._clicked = item
        root._clickMenu = openMenu
        _click.exec(["sh", "-c",
            'w=org.kde.StatusNotifierWatcher; a=$(busctl --user get-property $w /StatusNotifierWatcher $w RegisteredStatusNotifierItems '
            + '2>/dev/null | tr " " "\\n" | tr -d "\\042" | grep -m1 "^[^/]*/org/ayatana/NotificationItem/$1\\$") || exit 3; '
            + 'exec busctl --user call "${a%%/*}" "/${a#*/}" org.kde.StatusNotifierItem Activate ii 0 0 >/dev/null 2>&1',
            "silere-tray-click", String(item.id ?? "").replace(/[^A-Za-z0-9]/g, "_")])
    }
    property BoundedProcess _clickProc: BoundedProcess {
        id: _click
        timeoutMs: 2000
        environment: ({ "LC_ALL": "C" })
        onExited: code => {
            const item = root._clicked
            const openMenu = root._clickMenu
            root._clicked = null
            root._clickMenu = null
            if (!item || _click.timedOut || code === 0) return
            if (code === 3) item.activate()
            else openMenu()
        }
    }

    // a diagonal move toward an open submenu crosses its siblings; only a pause there switches branches
    function siblingFlyoutOpen(siblings, self): bool {
        for (let i = 0; i < siblings.length; i++) {
            const c = siblings[i]
            if (c && c !== self && c.flyoutOpen === true) return true
        }
        return false
    }

    // quickshell drops hidden entries but keeps their separators: no rule leads, trails or doubles another
    function strayRule(rows, index: int): bool {
        if (index <= 0 || (rows[index - 1]?.isSeparator ?? false)) return true
        for (let i = index + 1; i < rows.length; i++)
            if (!(rows[i]?.isSeparator ?? false)) return false
        return true
    }

    // a menu takes its widest row's natural width, never under the base and never past the cap, on the 4px grid
    function fitWidth(rows, base: real, cap: real): int {
        let widest = 0
        for (let i = 0; i < (rows?.length ?? 0); i++)
            widest = Math.max(widest, rows[i]?.naturalWidth ?? 0)
        return Math.min(Math.floor(cap), 4 * Math.ceil(Math.max(base, widest) / 4))
    }

    // one label column per menu: an icon or a check mark on one entry indents every label, not just its own
    function menuHasLead(entries): bool {
        for (let i = 0; i < (entries?.length ?? 0); i++) {
            const entry = entries[i]
            if (!entry || entry.isSeparator) continue
            if ((entry.buttonType ?? 0) !== 0 || IconResolver.trayIconSource(entry.icon).length > 0) return true
        }
        return false
    }

    // the next entry a key reaches on one menu level, wrapping at the ends; from none, the first or the last
    function stepStop(rows, current, direction: int): var {
        const stops = []
        for (let i = 0; i < (rows?.length ?? 0); i++)
            if (rows[i] && rows[i].keyboardStop === true) stops.push(rows[i])
        if (stops.length === 0) return null
        const at = current ? stops.indexOf(current) : -1
        if (at < 0) return direction > 0 ? stops[0] : stops[stops.length - 1]
        return stops[(at + (direction > 0 ? 1 : -1) + stops.length) % stops.length]
    }

    // the submenu an item sits in: its nearest ancestor with an opened flag and a parent menu
    function flyoutOf(item): var {
        for (let node = item, depth = 0; node && depth < 64; node = node.parent, depth++)
            if (node.opened !== undefined && node.parentFlyout !== undefined) return node
        return null
    }

    // the focused submenu is this branch or opens from it
    function branchHolds(branch, focused): bool {
        for (let node = focused, depth = 0; branch && node && depth < 9; node = node.parentFlyout, depth++)
            if (node === branch) return true
        return false
    }

    // the arrow keys across a menu's own level walk the tray like a menu bar
    function stepApp(direction: int): bool {
        const tile = root.anchorSource
        if (!root.open || !tile || typeof tile.stepMenu !== "function") return false
        return tile.stepMenu(direction)
    }

    function branchHovered(branch, flyouts): bool {
        for (let i = 0; i < flyouts.length; i++) {
            const child = flyouts[i]
            if (!child || child.opened !== true || !child.hovered) continue
            let current = child
            for (let depth = 0; current && current.opened === true && depth < 9; depth++) {
                if (current === branch) return true
                current = current.parentFlyout
            }
        }
        return false
    }

    function toggleAt(x: real, screen, handle, anchor, source, keyboard): void {
        if (root.open && root.sourceItem === source) {
            root.close()
            return
        }
        // close first: a menu-less item is a valid destination, and the old app's menu must not linger
        OverlayCoordinator.swap(() => {
            if (root.open) root.close()
            sourceItem = source ?? null
            menuHandle = handle
            keyboardEntry = keyboard === true
            openAt(x, screen, anchor, keyboardEntry)
        })
    }
}
