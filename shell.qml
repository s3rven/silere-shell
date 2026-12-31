// regular Qt Quick animations fall back to a ~16 ms GUI timer while Silere's
// bar and a popup are both visible. The elapsed-time driver avoids that
// multi-window fallback; DefaultEnv still lets a user or driver override it
//@ pragma DefaultEnv QSG_USE_SIMPLE_ANIMATION_DRIVER = 1
// Qt's text defaults to RGB subpixel edges, which a fractional scale resamples onto the wrong subpixels:
// measured at 125%, a third of the workspace numerals' ink came out orange or blue, and none in grey
//@ pragma DefaultEnv QSG_DISTANCEFIELD_ANTIALIASING = gray
// mesa's gl and driver threads cost the shell's small frames more than they save: a menu open and close took a quarter less cpu with both off.
// The app-profile switch turns glthread off like mesa_glthread=false, which instead prints a notice to the journal for every window it opens;
// MESA_DEBUG=silent quiets the driconf notice the profile switch prints, and a mesa_glthread or MESA_DEBUG value set for the service still wins
//@ pragma DefaultEnv mesa_glthread_app_profile = 0
//@ pragma DefaultEnv MESA_DEBUG = silent
//@ pragma DefaultEnv GALLIUM_THREAD = 0
// Qt's collector works in slices by default, and one that ran while a page was being built could free the functions and
// properties of objects still in use ("Cannot find member data"): a fold or a switch then stayed broken until its page was
// built again. In one go it takes the same 13 ms or so, and lost none in 7,000 page changes where the slices lost 200
//@ pragma DefaultEnv QV4_GC_TIMELIMIT = 0
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
//@ if env("SILERE_WATCH_FILES") !== "0"
import "modules/bar"
import "modules/osd"
import "modules/notifications" // qmllint disable unused-imports
// popups load from files, not named below; Quickshell only scans a directory it sees imported
import "modules/menu" // qmllint disable unused-imports
import "modules/calendar" // qmllint disable unused-imports
import "modules/traymenu" // qmllint disable unused-imports
import "modules/quickactions" // qmllint disable unused-imports
import "modules/polkit" // qmllint disable unused-imports
import "modules/common"
import "services"
import "config"
//@ endif

ShellRoot {
    id: root

    readonly property bool smokeTest: Quickshell.env("SILERE_SMOKE_TEST") === "1"
    settings.watchFiles: !smokeTest && Quickshell.env("SILERE_WATCH_FILES") !== "0"

    // Quickshell loads a config over qs: URLs, for which Qt never keeps compiled code, so every start compiled the whole
    // shell again. With hot reload off, the `//@ if` lines leave Quickshell only this loader, which opens the same file
    // by its file URL. They are plain comments there, and Qt compiles a file once per change. Everything has to come
    // over the one kind of URL: a singleton reached over both exists twice
    readonly property bool _entry: Quickshell.env("SILERE_WATCH_FILES") === "0"
        && Qt.resolvedUrl("shell.qml").toString().startsWith("qs:")
    function _compiledShell(): Component {
        const shell = Qt.createComponent(Qt.resolvedUrl(".") + "/shell.qml", Component.PreferSynchronous, root)
        if (shell.status === Component.Ready) return shell
        // the wording is what scripts/update.sh rejects a candidate on
        console.error("Failed to load configuration: " + shell.errorString())
        // and Quickshell's own exit: a shell without a bar would pass for a running one, to the unit, the updater and
        // the notice of a failed start
        Qt.callLater(() => Qt.exit(255))
        return null
    }
    LazyLoader {
        active: root._entry
        component: root._entry ? root._compiledShell() : null
    }

    //@ if env("SILERE_WATCH_FILES") !== "0"
    // check.sh's smoke shells share the live display; a mapped bar would reserve its exclusive zone on the user's screen
    readonly property bool unmappedBars: Quickshell.env("SILERE_UNMAPPED_BARS") === "1"
    readonly property ShellScreen activeOverlayScreen: smokeTest ? null : Monitors.overlayScreen
    // bar-anchored popups open with no trigger screen over IPC, and the overlay screen
    // is whichever one has focus — including one the user turned the bar off on
    readonly property ShellScreen anchoredPopupScreen: smokeTest ? null : Monitors.overlayBarScreen
    // only one popup is open at a time; the others' screens get a catcher for the closing click
    readonly property ShellScreen openPopupScreen: MenuState.settingsActive ? _settingsPopup.latchedScreen
        : MenuState.open ? _menuPopup.latchedScreen
        : CalendarState.open ? _calendarPopup.latchedScreen
        : TrayMenuState.open ? _trayPopup.latchedScreen
        : QuickActionsState.open ? _quickActionsPopup.latchedScreen
        : ControlPopupState.open ? _controlPopup.latchedScreen
        : null

    IpcHandler {
        target: "runtime"

        function launchRevision(): string { return Quickshell.env("SILERE_LAUNCH_REVISION") || "" }
    }

    // auto night light tracks the sun, and one left on returns after a restart; otherwise lazy
    function armNightLightIfNeeded(): void {
        if (ShellSettings.nightLightAuto || ShellSettings.nightLightOn)
            void NightLight.armed
    }

    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.inhibitReloadPopup() }
    }

    ClockDemand {}

    // the bar's layer sits under a fullscreen window and only the overlay surfaces named here draw above it: every
    // anchored popup (the tray menu and calendar from a keybind too), the OSD and notification cards
    Binding {
        target: Motion
        property: "barCovered"
        value: root._barUnder || (ShellSettings.barAutoHide && OverlayCoordinator.bars.length > 0
            && OverlayCoordinator.bars.every(bar => bar.autoHidden === true))
    }
    readonly property bool _barUnder: Monitors.barsHidden || (Compositor.activeFullscreen && Quickshell.screens.length === 1)
    Binding {
        target: Motion
        property: "unseen"
        value: root._barUnder && !OverlayCoordinator.anyOpen
            && OsdBarState.activeCount === 0 && Notifications.popupModel.values.length === 0
    }

    // a fade caught in flight as the bar is covered finishes on this pixel's frames
    property bool _framePump: false
    Connections {
        target: Motion
        function onUnseenChanged() {
            if (!Motion.unseen) return
            root._framePump = true
            _framePumpHold.restart()
        }
    }
    Timer { id: _framePumpHold; interval: 700; onTriggered: root._framePump = false }
    Variants {
        model: root._framePump && !root.smokeTest && Quickshell.screens.length > 0 ? [Quickshell.screens[0]] : []
        delegate: FramePump {
            required property ShellScreen modelData
            targetScreen: modelData
        }
    }

    // reading a member instantiates a lazy singleton; every service declaring `armed` is read here or in an arm function above
    Component.onCompleted: {
        if (root.smokeTest) return
        void NotifWatch.armed
        // the profile arrives over D-Bus ~300ms after the first read; armed on first open, the row shows the default
        void PowerProfiles.armed
        // documented as always callable (`ipc call screenshot flash`), so it can't wait on the underline
        void Screenshot.armed
        // `ipc call capture record` is a keybind's, so it can't wait on Quick Actions
        void Capture.armed
        // same trap: nothing else references ShellUpdate until the Updates page builds, after open
        void ShellUpdate.armed
        void OverlayCoordinator.armed
        void ControlSurfaces.armed
        // the anchored popup states own the documented IPC targets and the shared control rows, so they cannot wait on the panel that happens to host them
        void MenuState.armed
        void CalendarState.armed
        void TrayMenuState.armed
        void QuickActionsState.armed
        void ControlPopupState.armed
        // audio shortcuts must work even when every audio widget is hidden
        void Audio.armed
        void DeviceDiagnostics.armed
        // nothing else references Hooks: unarmed it never scans, and no hook ever fires
        void Hooks.armed
        // the notification keybinds answer before the first popup ever builds its window
        void NotificationKeys.armed
        // `silere media` answers a media key before the player card has ever shown, `silere brightness` with no widget
        void MediaKeys.armed
        void BrightnessKeys.armed
        // `silere lock sleep` needs the session's lock state read before the key is pressed
        void Session.armed
        // `silere osd` answers before anything has shown on the OSD
        void OsdBarState.armed
        void Indicators.armed
        // the welcome, the low-disk and crash checks run whatever the battery and temperature switches say
        void SystemAlerts.armed
        void UsbDrives.armed
        root.armNightLightIfNeeded()
    }

    Connections {
        target: ShellSettings
        enabled: !root.smokeTest
        function onNightLightAutoChanged() { root.armNightLightIfNeeded() }
        function onNightLightOnChanged() { root.armNightLightIfNeeded() }
    }

    Variants {
        model: root.smokeTest ? [] : Quickshell.screens
        delegate: Scope {
            id: _barScope
            required property ShellScreen modelData

            // recreate the window on edge change: remapping a live layer-shell surface leaves stale geometry; the first map waits for settings
            LazyLoader {
                id: _barLoader
                active: false
                readonly property bool barOn: ShellSettings.ready && Monitors.barEnabled(_barScope.modelData)
                readonly property string barPos: ShellSettings.barPosition
                onBarOnChanged: active = barOn
                Component.onCompleted: active = barOn
                onBarPosChanged: {
                    if (!active) return
                    active = false
                    Qt.callLater(() => _barLoader.active = _barLoader.barOn)
                }
                component: Metrics.barVertical ? _sideBar : _topBar
            }
            Component { id: _topBar; Bar { targetScreen: _barScope.modelData; visible: !root.unmappedBars } }
            Component { id: _sideBar; SideBar { targetScreen: _barScope.modelData; visible: !root.unmappedBars } }
        }
    }

    component PopupLoader: Scope {
        id: _pl
        required property bool wantOpen
        property Component surface: null
        // a type named in surface compiles with this file, opened or not. A file compiles when first
        // wanted, off the GUI thread, and its type reads the latched screen from its own state
        property string surfaceFile: ""
        property Component _compiling: null
        property bool warm: false
        property ShellScreen requestedScreen: null
        readonly property ShellScreen latchedScreen: _latchedScreen
        property ShellScreen _latchedScreen: null
        property int unloadDelay: Math.max(40,
            Math.max(Motion.popOut, Motion.popOutFade) + 30)
        signal unloaded()
        // built, shown or not: its latched screen is where it is, not where it last was
        readonly property bool loaded: _plLoader.active

        function _surfaceReady(): bool {
            if (_pl.surface) return true
            if (!_pl._compiling) {
                _pl._compiling = Qt.createComponent(_pl.surfaceFile, Component.Asynchronous, _pl)
                _pl._compiling.statusChanged.connect(_pl._onCompiled)
                _pl._onCompiled()
            }
            return _pl.surface !== null
        }

        function _onCompiled(): void {
            const status = _pl._compiling.status
            if (status === Component.Error) {
                // the wording is what scripts/update.sh rejects a candidate on
                console.warn("Failed to load configuration: " + _pl._compiling.errorString())
                // otherwise it just never opens, and the bar is still up to say why
                if (!root.smokeTest) SystemAlerts.send("A Silere panel could not load",
                    "The bar keeps working. Click here to reload Silere, which usually clears it; silere log has the details, and silere update --rollback puts the last version back.", "critical", "dialog-error", "reload")
            } else if (status === Component.Ready && !_pl.surface) {
                _pl.surface = _pl._compiling
                if (_pl.wantOpen) _pl._ensureLoaded()
                else if (_pl.warm) _pl._ensureWarm()
            }
        }

        // Quickshell deletes a LazyLoader's running incubator without clearing it, and Qt can then resume a freed
        // parent once the nested loads under it land (SIGSEGV in QQmlIncubatorPrivate::incubate). A load in flight
        // is finished the way Qt supports instead, then dropped
        function _dropLoad(): void {
            if (_plLoader.loading) _plLoader.active = true
            _plLoader.active = false
        }

        function _ensureLoaded(): void {
            if (!_pl._surfaceReady()) return
            _plUnload.stop()
            // a live layer-shell surface must stay on the screen it was
            // created for. A fast reopen on another output recreates it rather
            // than remapping the still-exiting surface in place
            if ((_plLoader.loading || _plLoader.active) && _pl._latchedScreen
                    && _pl.requestedScreen
                    && _pl._latchedScreen !== _pl.requestedScreen) {
                _pl._dropLoad()
                _pl._latchedScreen = _pl.requestedScreen
                Qt.callLater(function() {
                    if (_pl.wantOpen) {
                        _pl._latchedScreen = _pl.requestedScreen
                        _plLoader.active = true
                    }
                })
                return
            }
            // same-screen close/reopen can safely reverse the existing card
            if (!_plLoader.active) _pl._latchedScreen = _pl.requestedScreen
            _plLoader.active = true
        }

        // an open surface keeps its screen until asked: a new notification moves its stack to where you are now
        function follow(): void {
            if (_pl.wantOpen) _pl._ensureLoaded()
        }

        function _ensureWarm(): void {
            if (!_pl.warm || _pl.wantOpen || !_pl._surfaceReady()) return
            _plUnload.stop()
            // an asynchronously prepared layer surface is still tied to its
            // output. A hover that moves between bars must restart for the new
            // screen instead of finishing a surface that cannot be remapped
            if ((_plLoader.loading || _plLoader.active)
                    && _pl._latchedScreen
                    && _pl.requestedScreen
                    && _pl._latchedScreen !== _pl.requestedScreen) {
                _pl._dropLoad()
            }
            if (!_plLoader.loading && !_plLoader.active) {
                _pl._latchedScreen = _pl.requestedScreen
                _plLoader.loading = true
            }
        }

        onWantOpenChanged: {
            if (wantOpen) _pl._ensureLoaded()
            else if (warm) _pl._ensureWarm()
            else _plUnload.restart()
        }
        onWarmChanged: {
            if (warm) _pl._ensureWarm()
            else if (!wantOpen) _plUnload.restart()
        }
        // the compositor closes a layer surface for good when its output goes
        // away, and the latched screen reads null from then on. A popup that is
        // still wanted, like a persistent notification, reopens on the screen
        // that took over instead of staying unmapped until it is dismissed
        function _recoverLostScreen(): void {
            if (_pl._latchedScreen || !_pl.requestedScreen) return
            if (_plLoader.active) {
                _plUnload.stop()
                _plLoader.active = false
                Qt.callLater(function() {
                    if (_pl.wantOpen) _pl._ensureLoaded()
                    else if (_pl.warm) _pl._ensureWarm()
                })
            } else if (_plLoader.loading) {
                _pl._dropLoad()
                _pl._ensureWarm()
            }
        }
        on_LatchedScreenChanged: _pl._recoverLostScreen()
        onRequestedScreenChanged: {
            _pl._recoverLostScreen()
            if (warm && !wantOpen) _pl._ensureWarm()
        }
        LazyLoader {
            id: _plLoader
            active: false
            Component.onCompleted: {
                // a smoke start judges an update candidate, and opens nothing: it still has to prove the file compiles
                if (root.smokeTest && _pl.surfaceFile.length > 0) _pl._surfaceReady()
                else if (_pl.wantOpen) _pl._ensureLoaded()
                else if (_pl.warm) _pl._ensureWarm()
            }
            component: _pl.surface
        }
        Timer {
            id: _plUnload
            interval: _pl.unloadDelay
            onTriggered: {
                if (_pl.wantOpen || _pl.warm) return
                // a hover that ended mid-load lets it land, which costs no frame, rather than cancel it
                if (_plLoader.loading) { restart(); return }
                _plLoader.active = false
                _pl.unloaded()
            }
        }
    }

    PopupLoader {
        id: _osdPopup
        wantOpen: !root.smokeTest && ShellSettings.osdEnabled && OsdBarState.activeCount > 0
            && (!ShellSettings.osdBarIntegrated || OsdBarState.barConcealed || Metrics.barVertical)
        requestedScreen: root.activeOverlayScreen
        unloadDelay: 50
        surface: Component { OsdWindow { targetScreen: _osdPopup.latchedScreen } }
    }

    PopupLoader {
        id: _notificationPopup
        wantOpen: !root.smokeTest && ShellSettings.notifPopupEnabled
            && !Notifications.screenShareSilenced
            && Notifications.activeCount > 0
        requestedScreen: root.activeOverlayScreen
        onLatchedScreenChanged: Notifications.surfaceScreen = latchedScreen
        surfaceFile: "modules/notifications/NotificationPopups.qml"
        // a card that stays up (a critical one has no timeout) held every later popup on the screen it opened on
        Connections {
            target: Notifications
            function onNotificationShown() { _notificationPopup.follow() }
        }
    }

    PopupLoader {
        id: _menuPopup
        onUnloaded: {
            _collectAfterUnload.restart()
            MenuState.reloadNow()
        }
        warm: !root.smokeTest && MenuState.warmRequested
        wantOpen: !root.smokeTest && MenuState.menuOpen
        // a hover only prepares a monitor: a keybind open inside its release window belongs to the focused one
        requestedScreen: root.smokeTest ? null : MenuState.triggerScreen
            ?? (MenuState.open ? null : MenuState.warmScreen)
            ?? root.anchoredPopupScreen
        onLatchedScreenChanged: MenuState.surfaceScreen = latchedScreen
        surfaceFile: "modules/menu/MenuWindow.qml"
    }

    // Settings stands in the middle of the screen it was asked for on: the bar clicked, the menu it was picked in, or
    // the one in use. Its file compiles when first wanted, as most sessions never open it
    PopupLoader {
        id: _settingsPopup
        onUnloaded: {
            _collectAfterUnload.restart()
            MenuState.reloadNow()
        }
        warm: !root.smokeTest && MenuState.settingsTyped.length > 0
        wantOpen: !root.smokeTest && MenuState.settingsActive
        requestedScreen: root.smokeTest ? null : MenuState.triggerScreen
            ?? (_menuPopup.loaded ? _menuPopup.latchedScreen : null) ?? root.activeOverlayScreen
        onLatchedScreenChanged: MenuState.settingsScreen = latchedScreen
        surfaceFile: "modules/menu/SettingsWindow.qml"
    }

    // a hover prepares the menu for a click, but a keybind gives no warning: compiled off the GUI thread once startup has
    // settled, the first open is as quick as the rest (~160 to ~90 ms) for 1-2 MB nearly every session spends anyway.
    // It also pins the menu's own file to the release this shell started on; the pages it loads by URL still compile from disk on first open
    Timer {
        interval: 3000
        running: !root.smokeTest
        onTriggered: _menuPopup._surfaceReady()
    }

    PopupLoader {
        id: _calendarPopup
        onUnloaded: _collectAfterUnload.restart()
        wantOpen: !root.smokeTest && CalendarState.open
        requestedScreen: root.smokeTest ? null : CalendarState.triggerScreen ?? root.anchoredPopupScreen
        onLatchedScreenChanged: CalendarState.surfaceScreen = latchedScreen
        surfaceFile: "modules/calendar/CalendarPopup.qml"
    }

    PopupLoader {
        id: _trayPopup
        onUnloaded: _collectAfterUnload.restart()
        wantOpen: !root.smokeTest && TrayMenuState.open
        requestedScreen: root.smokeTest ? null : TrayMenuState.triggerScreen ?? root.anchoredPopupScreen
        onLatchedScreenChanged: TrayMenuState.surfaceScreen = latchedScreen
        surfaceFile: "modules/traymenu/TrayMenuPopup.qml"
    }

    PopupLoader {
        id: _quickActionsPopup
        onUnloaded: _collectAfterUnload.restart()
        wantOpen: !root.smokeTest && QuickActionsState.open
        requestedScreen: root.smokeTest ? null : QuickActionsState.triggerScreen ?? root.anchoredPopupScreen
        onLatchedScreenChanged: QuickActionsState.surfaceScreen = latchedScreen
        surfaceFile: "modules/quickactions/QuickActionsPopup.qml"
    }

    PopupLoader {
        id: _workspacePreview
        wantOpen: !root.smokeTest && WorkspacePreview.open
        requestedScreen: root.smokeTest ? null : WorkspacePreview.screen
        onLatchedScreenChanged: WorkspacePreview.surfaceScreen = latchedScreen
        surfaceFile: "modules/bar/WorkspacePreviewCard.qml"
    }

    PopupLoader {
        id: _controlPopup
        onUnloaded: _collectAfterUnload.restart()
        wantOpen: !root.smokeTest && ControlPopupState.open
        requestedScreen: root.smokeTest ? null : ControlPopupState.triggerScreen ?? root.anchoredPopupScreen
        onLatchedScreenChanged: ControlPopupState.surfaceScreen = latchedScreen
        surfaceFile: "modules/menu/ControlPopup.qml"
    }

    // a password prompt from polkit, which Silere answers only where no other agent runs
    PopupLoader {
        id: _polkitPopup
        wantOpen: !root.smokeTest && PolkitPrompt.open
        requestedScreen: root.activeOverlayScreen
        onLatchedScreenChanged: PolkitPrompt.surfaceScreen = latchedScreen
        surfaceFile: "modules/polkit/PolkitDialog.qml"
    }

    // a closed surface frees its objects, but the JS heap keeps their pages until the next
    // collection. One pass after the large popups unload returned ~3 MB of PSS in testing;
    // the OSD and notification popups come and go too often to be worth one each
    Timer {
        id: _collectAfterUnload
        interval: 1500
        onTriggered: {
            if (MenuState.open || CalendarState.open || TrayMenuState.open || QuickActionsState.open
                || ControlPopupState.open) return
            gc()
        }
    }

    // any one screen holds the inhibitor; when that output goes away the surface is rebuilt on the next.
    // Presentation Mode holds it too: a talk can run longer than the lock stage without touching the keyboard
    Variants {
        id: _keepAwakeSurfaces
        model: !root.smokeTest && Quickshell.screens.length > 0
            && (Idle.keepAwake || Notifications.presentationMode || Updates.upgrading)
            ? [Quickshell.screens[0]] : []
        delegate: KeepAwakeSurface {
            required property ShellScreen modelData
            targetScreen: modelData
        }
    }

    // a click on another monitor closes the popup; a compositor with a popup grab already hands it to the popup
    Variants {
        model: root.smokeTest || Compositor.popupGrab !== null ? [] : Quickshell.screens
        delegate: Scope {
            id: _dismissScope
            required property ShellScreen modelData

            LazyLoader {
                active: root.openPopupScreen !== null && _dismissScope.modelData !== root.openPopupScreen
                component: ScreenDismiss { targetScreen: _dismissScope.modelData }
            }
        }
    }
    //@ endif
}
