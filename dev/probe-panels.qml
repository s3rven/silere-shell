import QtQuick
import Quickshell

// Builds the layer-shell surfaces, which no other pass reaches. test-surfaces.sh
// filters out every root carrying a required property, and all of these require a
// targetScreen; check.sh's smoke pass loads shell.qml but leaves the popups closed,
// so a bad property inside one only appears when a user opens it.
//
// These cannot run under QT_QPA_PLATFORM=offscreen: a PanelWindow without a Wayland
// layer-shell backend fails construction with "No PanelWindow backend loaded". The
// harness supplies the real display instead, and visible stays false so nothing maps.
ShellRoot {
    id: root

    property string _probeRoot: ""
    property var _paths: []
    property int _index: 0
    property int _failed: 0
    property int _settleTurn: 0
    property var _object: null
    property var _component: null

    Item {
        id: host

        function _retentionPanel(item): var {
            if (!item) return null
            if (typeof item._syncPageRetention === "function") return item
            const children = item.children || []
            for (let i = 0; i < children.length; i++) {
                const found = host._retentionPanel(children[i])
                if (found) return found
            }
            return null
        }

        // the surface's own import resolves by file url, so only a file-url import reaches its singleton
        function _service(name: string): var {
            const bridge = Qt.createQmlObject('import QtQuick\nimport "file://'
                + root._probeRoot + '/services"\nQtObject { readonly property var state: ' + name + ' }',
                host, "panel-service-bridge")
            const state = bridge.state
            bridge.destroy()
            return state
        }

        function _controlViewport(item): var {
            if (!item) return null
            if (typeof item.revealControl === "function") return item
            for (const child of item.children || []) {
                const found = host._controlViewport(child)
                if (found) return found
            }
            return null
        }

        function _checkControlReveal(obj): void {
            const panel = obj.popupCard || obj.contentItem
            const view = host._controlViewport(panel)
            if (!view) {
                console.warn("PROBE-FAIL MenuWindow :: control reveal viewport missing")
                root._failed++
                return
            }
            view.height = 160
            const row = Qt.createQmlObject('import QtQuick\nItem { width: 100; height: 40 }', view.contentItem)
            view.contentHeight = view.height * 3
            view.contentY = 0
            row.y = view.height + 80
            view.revealControl(row)
            const below = row.y >= view.contentY + 8
                && row.y + row.height <= view.contentY + view.height - 8
            view.flick(0, -1000)
            row.y = 12
            view.revealControl(row)
            const above = !view.flicking && view.contentY === 4
            row.y = view.height / 2
            row.height = view.height + 40
            view.revealControl(row)
            const tall = Math.abs(view.contentY - (row.y - 8)) < 0.01
            row.height = 40
            row.y = view.height + 80
            const choices = Qt.createQmlObject('import QtQuick\nItem { width: 100; height: 80 }', view.contentItem)
            choices.y = row.y + row.height
            view.revealControl(row, choices)
            const choicesBelow = row.y >= view.contentY + 8
                && choices.y + choices.height <= view.contentY + view.height - 8
            choices.y = row.y - choices.height
            view.revealControl(row, choices)
            const choicesAbove = choices.y >= view.contentY + 8
                && row.y + row.height <= view.contentY + view.height - 8
            if (!below || !above || !tall || !choicesBelow || !choicesAbove) {
                console.warn("PROBE-FAIL MenuWindow :: requested controls must scroll into view, stop a flick and retain tall rows' headers")
                root._failed++
            }
            choices.destroy()
            row.destroy()
        }

        function _checkSettingsReveal(obj): void {
            const view = host._controlViewport(obj.popupCard || obj.contentItem)
            if (!view) {
                console.warn("PROBE-FAIL SettingsWindow :: control reveal viewport missing")
                root._failed++
                return
            }
            const card = Qt.createQmlObject('import QtQuick\nColumn {}', view.contentItem)
            const toggle = Qt.createQmlObject('import QtQuick\nItem { width: 100; height: 40 }', card)
            const opened = Qt.createQmlObject('import QtQuick\nItem { readonly property bool isRadiusGroup: true; property bool expanded: true; width: 100; height: 80 }', card)
            const sectionFound = view.sectionAfter(toggle) === opened && view.sectionAfter(opened) === null
            opened.expanded = false
            const closedSkipped = view.sectionAfter(toggle) === null
            card.destroy()
            if (!sectionFound || !closedSkipped) {
                console.warn("PROBE-FAIL SettingsWindow :: a switch's reveal must take in the open section right under it, and only that")
                root._failed++
            }

            const row = Qt.createQmlObject('import QtQuick\nItem { width: 100; height: 40 }', view.contentItem)
            const MenuState = host._service("MenuState")
            const oldSection = MenuState.settingsSection
            const oldTab = MenuState.activeTab
            const oldOpen = MenuState.open
            const reveal = view._toggleRevealTimer
            MenuState.open = true
            MenuState.selectTab(MenuState.settingsTab)
            MenuState.setSettingsSection("theme")
            MenuState.settingsRevealRequested(row)
            const queued = reveal?.running && reveal.row === row
            MenuState.setSettingsSection("media")
            const canceledOnSection = reveal && !reveal.running && reveal.row === null
            MenuState.settingsRevealRequested(row)
            MenuState.selectTab(MenuState.homeTab)
            MenuState.selectTab(MenuState.settingsTab)
            const canceledOnReturn = reveal && !reveal.running && reveal.row === null
            MenuState.open = oldOpen
            MenuState.selectTab(oldTab)
            MenuState.setSettingsSection(oldSection)
            if (!queued || !canceledOnSection || !canceledOnReturn) {
                console.warn("PROBE-FAIL SettingsWindow :: a pending scroll reveal survives a section change or a return to Settings")
                root._failed++
            }
            row.destroy()
        }

        function _checkWarmMenuReopen(obj): void {
            const MenuState = host._service("MenuState")
            const settings = host._service("ShellSettings")
            const panel = host._retentionPanel(obj.popupCard || obj.contentItem)
            if (!panel) {
                console.warn("PROBE-FAIL MenuWindow :: retention panel missing")
                root._failed++
                return
            }
            const previousTab = MenuState._activeTab
            const previousOpen = MenuState.open
            const previousReduceMotion = settings.reduceMotion
            const geometryReady = panel._geometryReady
            MenuState.open = false
            MenuState.selectTab(MenuState.recentTab)
            panel._recentRetained = false
            MenuState.open = true
            if (!panel._recentRetained) {
                console.warn("PROBE-FAIL MenuWindow :: warm reopen did not retain the active page")
                root._failed++
            }
            // a History still loading as its panel shows grew by a third while it faded in
            const pageOf = item => {
                if (String(item.source ?? "").endsWith("RecentPage.qml")) return item
                for (const child of item.children) {
                    const found = pageOf(child)
                    if (found) return found
                }
                return null
            }
            const history = pageOf(panel)
            if (panel.fullyShown || history?.status !== Loader.Ready) {
                console.warn("PROBE-FAIL MenuWindow :: History is not built before the panel that opens on it shows (" + history?.status + ")")
                root._failed++
            }
            // Exercise the actual width, rail and padding together, without
            // mapping a test window onto the user's desktop.
            MenuState.open = false
            settings.reduceMotion = false
            MenuState.selectTab(MenuState.homeTab)
            const initialInner = panel.innerW
            panel._geometryReady = true
            MenuState.open = true
            MenuState.selectTab(MenuState.recentTab)
            if (panel.pageLayoutW > initialInner + 12 && panel.pageViewportReady) {
                console.warn("PROBE-FAIL MenuWindow :: incoming page revealed before its viewport widened")
                root._failed++
            }
            const glides = (panel.contentItem ?? panel).data.filter(item => typeof item._advance === "function")
            for (let frame = 0; frame < 12; frame++)
                for (const glide of glides) glide._advance(1 / 240)
            MenuState.selectTab(MenuState.homeTab)
            MenuState.selectTab(MenuState.recentTab)
            for (let frame = 0; frame < 240; frame++)
                for (const glide of glides) glide._advance(1 / 240)
            if (Math.abs(panel.width - panel.panelW) > 0.1
                    || Math.abs(panel.railW - (panel._railExpanded ? panel.railExpandedW : panel.railCollapsedW)) > 0.1
                    || !panel.pageViewportReady) {
                console.warn("PROBE-FAIL MenuWindow :: rapid tab reversals did not settle the viewport")
                root._failed++
            }
            MenuState.open = false
            panel._geometryReady = geometryReady
            settings.reduceMotion = previousReduceMotion
            MenuState.selectTab(previousTab)
            MenuState.open = previousOpen
        }

        // some turns after the page above was built: one destroyed in the turn it was built in still has calls waiting
        function _checkHoverPreload(obj): void {
            const MenuState = host._service("MenuState")
            const panel = host._retentionPanel(obj.popupCard || obj.contentItem)
            const previousOpen = MenuState.open
            panel._recentRetained = false
            MenuState.selectTab(MenuState.homeTab)
            MenuState.open = true
            panel.warmRecent()
            if (!panel._recentRetained) {
                console.warn("PROBE-FAIL MenuWindow :: hovering Notifications did not preload its page and app drawer")
                root._failed++
            }
            MenuState.open = previousOpen
        }

        function _finishCurrent(): void {
            root._object.destroy()
            root._component.destroy()
            root._object = null
            root._component = null
            root._index++
            Qt.callLater(host._buildNext)
        }

        function _settleCurrent(): void {
            root._settleTurn++
            if (root._settleTurn === 2 && root._paths[root._index] === "modules/menu/MenuWindow.qml") host._checkHoverPreload(root._object)
            if (root._settleTurn < 4) Qt.callLater(host._settleCurrent)
            else host._finishCurrent()
        }

        function _buildNext(): void {
            if (root._index >= root._paths.length) {
                console.warn("PROBE-PANELS built "
                    + (root._paths.length - root._failed) + "/" + root._paths.length)
                // The harness validates this log before terminating the process.
                // Qt.exit starts teardown too early on newer Quickshell versions.
                return
            }

            const path = root._paths[root._index]
            const c = Qt.createComponent("file://" + root._probeRoot + "/" + path)
            if (c.status === Component.Error) {
                console.warn("PROBE-FAIL " + path + " :: " + c.errorString().trim())
                c.destroy()
                root._failed++
                root._index++
                Qt.callLater(host._buildNext)
                return
            }
            // assigning visible here replaces the declared binding, so a surface whose state singleton says open still cannot map
            const obj = c.createObject(null, {
                targetScreen: Quickshell.screens[0] ?? null,
                visible: false
            })
            if (obj === null) {
                console.warn("PROBE-FAIL " + path + " :: createObject returned null")
                c.destroy()
                root._failed++
                root._index++
                Qt.callLater(host._buildNext)
                return
            }
            root._component = c
            root._object = obj
            if (path === "modules/menu/MenuWindow.qml") {
                host._checkWarmMenuReopen(obj)
                host._checkControlReveal(obj)
            } else if (path === "modules/menu/SettingsWindow.qml") {
                host._checkSettingsReveal(obj)
            }
            root._settleTurn = 0
            Qt.callLater(host._settleCurrent)
        }

        Component.onCompleted: {
            root._probeRoot = Quickshell.env("SILERE_PROBE_ROOT") || ""
            const raw = Quickshell.env("SILERE_PROBE_LIST") || ""
            root._paths = raw.split("\n").map(p => p.trim()).filter(p => p.length > 0)
            if (root._paths.length === 0) {
                console.warn("PROBE-PANELS: empty list")
                Qt.exit(2)
                return
            }
            if ((Quickshell.screens || []).length === 0) {
                console.warn("PROBE-PANELS: no screen")
                Qt.exit(3)
                return
            }
            Qt.callLater(host._buildNext)
        }
    }
}
