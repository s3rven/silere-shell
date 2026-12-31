pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../config"

Singleton {
    id: root

    readonly property int maxIdentityChars: 512
    readonly property int maxMetadataChars: 2048
    readonly property int maxArtSourceChars: 4096
    readonly property int maxInlineArtChars: 8 * 1024 * 1024

    function finiteNonnegative(value): real {
        const number = Number(value)
        return isFinite(number) && number > 0 ? number : 0
    }

    // the player offers its cover only from the web (Spotify does), which the setting keeps off: Now Playing says so
    readonly property bool remoteArtOff: !ShellSettings.mediaRemoteArt && root.player !== null
        && /^https:\/\//i.test(String(root.player.trackArtUrl ?? "").trim())

    // any process on the bus can set artUrl, and a remote one loaded by Qt goes through the pixmap
    // thread, where a QNetworkAccessManager first use has crashed the shell in OpenSSL; curl fetches it instead
    function artSource(raw): string {
        const value = String(raw ?? "").trim()
        // mpv-mpris sends a track's embedded cover inline: Qt decodes it like a file, and nothing is fetched or opened
        if (/^data:/i.test(value))
            return value.length <= root.maxInlineArtChars
                && /^data:image\/(?:png|jpeg|gif|webp|bmp);base64,/.test(value) ? value : ""
        if (value.length === 0 || value.length > root.maxArtSourceChars) return ""
        if (/[\u0000-\u001F\u007F]/.test(value)) return ""
        if (/^https:\/\//i.test(value))
            return ShellSettings.mediaRemoteArt ? value : ""
        if (/^http:\/\//i.test(value)) return ""
        // a player's text naming one of quickshell's in-memory images shows another app's, loaded on qt's image thread
        if (IconResolver.isMemoryImage(value)) return ""
        return IconResolver.safeLocalSource(value)
    }

    // ephemeral by design: players come and go, so a pinned choice is dropped the moment its player leaves the bus
    property string preferredPlayer: ""

    function playablePlayers(values): var {
        const out = []
        const players = values ?? []
        for (let i = 0; i < players.length; i++)
            if (players[i]) out.push(players[i])
        // playerctld only mirrors the real players; keep it solely when nothing else is on the bus
        const real = out.filter(p => (p.dbusName || "").indexOf("playerctld") < 0)
        const pool = real.length > 0 ? real : out
        // browsers leave the MPRIS service registered after the tab goes, stopped and with no
        // metadata: counting those offers a switcher that cycles onto an empty card; a stopped
        // player that still holds a track stays, since it can resume
        const live = pool.filter(p => p.playbackState !== MprisPlaybackState.Stopped
            || SafeText.singleLineText(p.trackTitle, root.maxMetadataChars).trim().length > 0)
        return live.length > 0 ? live : pool
    }
    readonly property StableObjectList _players: StableObjectList {
        source: root.playablePlayers(Mpris.players.values)
    }
    readonly property var playerList: root._players.values
    readonly property int playerCount: playerList.length

    // a web browser takes its video wake lock through the D-Bus screensaver, which an idle daemon such as hypridle owns,
    // so the compositor never hears of it and neither do Silere's idle monitors. A browser's playing player stands in
    readonly property bool browserPlaying: root.playerList.some(p => p && p.isPlaying
        && root.isBrowserEntry(String(p.desktopEntry ?? "").trim().length > 0
            ? DesktopEntries.byId(String(p.desktopEntry).trim()) : null))
    function isBrowserEntry(entry): bool {
        return !!entry && Array.from(entry.categories ?? []).indexOf("WebBrowser") >= 0
    }

    onPlayerListChanged: {
        if (root.preferredPlayer.length === 0) return
        for (let i = 0; i < root.playerList.length; i++)
            if (root.playerList[i].dbusName === root.preferredPlayer) return
        root.preferredPlayer = ""
    }

    // the media keys go to playerctld's most recently active player, so among equals the card follows the last one to start or stop
    property var _lastActive: ({})
    property var _wasPlaying: ({})
    property int _activeSeq: 0
    readonly property var _playingNames: root.playerList.filter(p => p && p.isPlaying).map(p => p.dbusName)
    on_PlayingNamesChanged: { root._trackActivity(); root._syncShown() }
    function _trackActivity(): void {
        const now = {}
        for (const name of root._playingNames) now[name] = true
        const changed = []
        for (const name in now) if (!root._wasPlaying[name]) changed.push(name)
        for (const name in root._wasPlaying) if (!now[name]) changed.push(name)
        root._wasPlaying = now
        const previous = root._lastActive
        const next = {}
        const listed = {}
        for (const p of root.playerList) {
            if (!p) continue
            listed[p.dbusName] = true
            if (previous[p.dbusName] !== undefined) next[p.dbusName] = previous[p.dbusName]
        }
        // a paused player can leave without a playback change
        if (changed.length === 0 && Object.keys(next).length === Object.keys(previous).length) return
        for (const name of changed) if (listed[name]) next[name] = ++root._activeSeq
        root._lastActive = next
    }

    function pickPlayer(players, preferred: string, lastActive): var {
        if (preferred.length > 0)
            for (let i = 0; i < players.length; i++)
                if (players[i] && players[i].dbusName === preferred) return players[i]
        let best = null, bestRank = -1, bestSeq = -1
        for (let i = 0; i < players.length; i++) {
            const p = players[i]
            if (!p) continue
            const rank = p.isPlaying ? 2 : p.playbackState !== MprisPlaybackState.Stopped ? 1 : 0
            const seq = lastActive[p.dbusName] ?? 0
            if (rank > bestRank || (rank === bestRank && seq > bestSeq)) {
                best = p; bestRank = rank; bestSeq = seq
            }
        }
        return best
    }

    readonly property var player: root.pickPlayer(root.playerList, root.preferredPlayer, root._lastActive)

    readonly property bool available: player !== null
        && (player.playbackState !== MprisPlaybackState.Stopped || title.length > 0)
    readonly property bool playing: player ? player.isPlaying : false
    // a stopped player can keep its track loaded, and still reads as stopped, not paused
    readonly property bool stopped: !player || player.playbackState === MprisPlaybackState.Stopped

    readonly property bool canTogglePlaying: player ? player.canTogglePlaying : false
    readonly property bool canGoNext:        player ? player.canGoNext : false
    readonly property bool canGoPrevious:    player ? player.canGoPrevious : false

    property bool shown: false

    function _syncShown(): void {
        if (!available)  { _hideTimer.stop(); if (shown) shown = false; return }
        // a chosen player that is paused stays up while another one plays: the way back to that one is through here
        if (playing || root._playingNames.length > 0) {
            _hideTimer.stop(); if (!shown) shown = true
            return
        }
        if (shown && !_pauseHeld && !_hideTimer.running) _hideTimer.start()
    }

    // a pause Silere made (the bar, Now Playing, headphones leaving) keeps the track up, and with
    // it the button that resumes it. Playing again, another track or player, or idle lets it go
    property bool _pauseHeld: false
    function _holdPause(): void {
        root._pauseHeld = true
        _hideTimer.stop()
    }
    function _releasePause(): void {
        if (!root._pauseHeld) return
        root._pauseHeld = false
        root._syncShown()
    }
    Connections {
        target: Audio
        function onPausedForSpeakers() { if (root.shown) root._holdPause() }
        function onPausedForSleep() { if (root.shown) root._holdPause() }
    }
    Connections {
        target: Idle
        function onIsIdleChanged() { if (Idle.isIdle) root._releasePause() }
    }

    onAvailableChanged: { _syncShown(); _syncStableArt() }
    onPlayingChanged:   {
        if (playing) _pauseHeld = false
        _syncShown()
        _reanchor()
        // the pause's hold runs on: the visualizers come back a moment after this, and cava stopped in between
        if (playing) _cavaPlaying = true
        else if (_cavaProc.running) _cavaPauseHold.restart()
        else _cavaPlaying = false
    }
    // players already playing at start raise no change, so a later start would outrank them as new
    Component.onCompleted: { _trackActivity(); _syncShown(); _reanchor(); if (artUrl.length > 0) stableArtUrl = artUrl }

    Timer { id: _hideTimer; interval: 15000; onTriggered: root.shown = false }

    // MPRIS reports 2^63-1 microseconds for anything with no end, which every live
    // stream is; a real track is never a day long, so past the cap it means unknown
    readonly property real _rawLength:  (player && player.lengthSupported)
        ? root.finiteNonnegative(player.length) : 0
    readonly property bool lengthKnown: _rawLength > 0 && _rawLength <= 86400
    // only the sentinel means endless; a browser reports 0 between videos and through an
    // ad break, and calling that live claims something about the track instead of admitting
    // the length is not known yet
    readonly property bool endless:     _rawLength > 86400
    readonly property real length:      lengthKnown ? _rawLength : 0
    readonly property bool canSeek:     player ? player.canSeek : false
    // position still ticks without a length; only the ratio and the seek bar need one
    readonly property bool hasPosition: player !== null && player.positionSupported

    property real  _anchorPos:  0
    property real  _anchorMs:   0
    property real  positionNow: 0
    property int trackRevision: 0
    readonly property real positionRatio: length > 0 ? Math.max(0, Math.min(1, positionNow / length)) : 0
    function positionDemand(pageShown: bool, barVisible: bool, overview: bool): bool {
        return pageShown || (barVisible && !overview)
    }
    readonly property bool positionVisible: root.positionDemand(
        MenuState.mediaActive,
        !Motion.barCovered && root.shown && ShellSettings.mediaWidgetHelper && (ShellSettings.barShowMedia || root._visualizerClients > 0),
        OverviewState.active)

    // Quickshell counts on from the last place a player announced, and Spotify's terminal players announce neither a seek
    // nor a track that starts over: while the page shows the time, the player is asked, as Plasma does
    property real _drift: 0
    property real _lastPlace: -1
    function placeFrom(raw: string): real {
        const said = /^x (\d+)\s*$/.exec(raw)
        return said ? Number(said[1]) / 1e6 : -1
    }
    // a player whose answer stands still while it plays does not know: the count is the better guess
    function driftFor(place: real, last: real, counted: real, drift: real): real {
        return last < 0 || place === last || Math.abs(place - counted - drift) < 1 ? drift : place - counted
    }
    function _hearPlace(place: real): void {
        const drift = root.driftFor(place, root._lastPlace, player.position, root._drift)
        root._lastPlace = place
        if (drift === root._drift) return
        root._drift = drift
        root._reanchor()
    }
    function _placeAnnounced(): void {
        root._drift = 0
        root._reanchor()
    }
    BoundedProcess {
        id: _placeAsk
        property string bus: ""
        timeoutMs: 2000
        command: ["busctl", "--user", "get-property", bus, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", "Position"]
        stdout: StdioCollector { id: _place }
        onExited: code => {
            const place = completedSuccessfully(code) ? root.placeFrom(_place.text) : -1
            if (place >= 0 && root.playing && bus === root.player?.dbusName) root._hearPlace(place)
        }
    }
    Timer {
        interval: 1000; repeat: true
        running: root.playing && root.hasPosition && MenuState.mediaActive && !Idle.isQuiet && SystemTools.hasBusctl
        onRunningChanged: root._lastPlace = -1
        onTriggered: {
            if (_placeAsk.running) return
            _placeAsk.bus = root.player.dbusName
            _placeAsk.running = true
        }
    }

    function _reanchor(): void {
        root._anchorPos = (player && player.positionSupported)
            ? root.finiteNonnegative(player.position + root._drift) : 0
        root._anchorMs  = Date.now()
        _recompute()
    }
    function extrapolatedPosition(start: real, elapsedMs: real, isPlaying: bool,
            rate: real, duration: real): real {
        const speed = isFinite(rate) ? rate : 1
        const progress = root.finiteNonnegative(start)
            + (isPlaying ? root.finiteNonnegative(elapsedMs) * speed / 1000 : 0)
        return duration > 0 ? Math.max(0, Math.min(duration, progress)) : Math.max(0, progress)
    }

    function _recompute(): void {
        if (!player) { positionNow = 0; return }
        positionNow = root.extrapolatedPosition(root._anchorPos,
            Date.now() - root._anchorMs, root.playing, player.rate, root.length)
    }
    function seekToPosition(seconds: real): void {
        if (!player || !canSeek || length <= 0 || !isFinite(seconds)) return
        const target = Math.max(0, Math.min(length, seconds))
        player.position = target
        root._anchorPos = target
        root._anchorMs  = Date.now()
        _recompute()
    }
    function formatTime(secs: real): string {
        const s  = (isFinite(secs) && secs > 0) ? Math.floor(secs) : 0
        const h  = Math.floor(s / 3600)
        const m  = Math.floor((s % 3600) / 60)
        const ss = String(s % 60).padStart(2, "0")
        return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${m}:${ss}`
    }
    function formatElapsed(secs: real, total: real): string {
        const t = root.formatTime(secs)
        return total >= 3600 && t.split(":").length < 3 ? "0:" + t.padStart(5, "0") : t
    }
    // the seek bar's right-hand label: the track's length, or the time left once clicked
    property bool showRemaining: false
    function formatRemaining(secs: real, total: real): string {
        return "\u2212" + root.formatElapsed(Math.max(0, Math.floor(total) - Math.floor(Math.max(0, secs))), total)
    }

    Connections {
        target: root.player
        enabled: root.player !== null
        function onPositionChanged() { root._placeAnnounced() }
        function onRateChanged() { root._reanchor() }
        function onTrackChanged() { root.trackRevision++; root._placeAnnounced() }
    }
    onPositionVisibleChanged: if (positionVisible) root._reanchor()
    Timer {
        interval: 500; repeat: true
        running: root.playing && root.hasPosition && !Idle.isQuiet
            && root.positionVisible
        onTriggered: root._recompute()
    }

    onPlayerChanged: { root.trackRevision++; root._lastPlace = -1; root._placeAnnounced(); root._releasePause() }
    readonly property string artist: SafeText.singleLineText(
        player ? player.trackArtist : "", root.maxMetadataChars)
    readonly property string title: SafeText.singleLineText(
        player ? player.trackTitle || root.fileTitle(root.trackUrl) : "", root.maxMetadataChars)
    // most video files have no title tag, and VLC then sends none: the file's name says what plays
    function fileTitle(url: string): string {
        const file = /^file:\/\/.*\/([^\/]+)$/i.exec(url)
        if (!file) return ""
        let name = file[1]
        try { name = decodeURIComponent(name) } catch (e) {}
        return name.replace(/\.[a-z0-9]{2,4}$/i, "")
    }
    readonly property string identity: SafeText.singleLineText(
        player ? player.identity : "", root.maxIdentityChars)
    readonly property string desktopEntry: SafeText.singleLineText(
        player ? player.desktopEntry : "", root.maxIdentityChars)

    function privacyPlaceholderSource(value): string {
        const clean = SafeText.singleLineText(value, root.maxMetadataChars)
        const match = clean.match(/^(.+?)\s+is playing media$/i)
        return match ? match[1].trim() : ""
    }

    function metadataIsPrivacyProtected(titleValue, artistValue, urlValue,
            identityValue, desktopEntryValue, dbusNameValue): bool {
        const placeholderSource = root.privacyPlaceholderSource(titleValue)
        if (placeholderSource.length === 0
                || String(artistValue || "").trim().length > 0
                || String(urlValue || "").trim().length > 0)
            return false

        const source = [placeholderSource, identityValue, desktopEntryValue, dbusNameValue]
            .join(" ").toLowerCase()
        return /(firefox|zen|librewolf|floorp|waterfox|chrome|chromium|brave|edge|opera|vivaldi|thorium)/.test(source)
    }

    // one expression: a metadata map kept in a variable makes Qt watch the player, and Qt can free that watch mid-update
    readonly property string trackUrl: SafeText.singleLineText(player?.metadata?.["xesam:url"] ?? "",
        root.maxArtSourceChars)
    readonly property bool metadataPrivacyProtected: root.metadataIsPrivacyProtected(
        title, artist, trackUrl, identity, desktopEntry, player ? player.dbusName : "")
    // a browser calls itself "Mozilla zen" over MPRIS; its desktop entry has the name its launcher shows
    property int _entriesRevision: 0
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root._entriesRevision++ }
    }
    // the header and the Players card name a player the same way
    function nameOf(p): string {
        void root._entriesRevision
        const id = SafeText.singleLineText(p ? p.desktopEntry : "", root.maxIdentityChars)
        const entry = id.length > 0 ? DesktopEntries.byId(id) : null
        // "Spotify (Launcher)": a packaging note, not part of the app's name
        const name = entry ? SafeText.singleLineText(entry.name || "", root.maxIdentityChars)
            .replace(/\s*\([^()]*\)$/, "") : ""
        return name || SafeText.singleLineText(p ? p.identity : "", root.maxIdentityChars) || id
    }
    readonly property string sourceLabel: {
        const placeholder = root.metadataPrivacyProtected
            ? root.privacyPlaceholderSource(title) : ""
        return placeholder.length > 0 ? placeholder : root.nameOf(player)
    }
    readonly property string displayTitle: root.metadataPrivacyProtected
        ? "Media details hidden" : title
    readonly property string displayArtist: root.metadataPrivacyProtected
        ? (sourceLabel.length > 0 ? "Private tab in " + sourceLabel : "Private tab")
        : artist

    // Spotify's Linux client reports an open.spotify.com/image link that 404s
    function normalizedArtUrl(raw): string {
        return String(raw ?? "")
            .replace("https://open.spotify.com/image/", "https://i.scdn.co/image/")
    }

    // the id prefix spells the edge, and every cover exists at 64, 300 and 640: 64 blurs the 56px tile at fractional scale, 640 only costs download
    function sizedArtUrl(raw): string {
        const match = String(raw ?? "").match(
            /^(https:\/\/i\.scdn\.co\/image\/)ab67616d(?:00004851|0000b273)([0-9a-f]{8,})$/i)
        return match ? match[1] + "ab67616d00001e02" + match[2] : ""
    }

    // the directory holding a locally played track, for the covers that sit beside it
    function trackDirectory(raw): string {
        const value = String(raw ?? "")
        if (value.slice(0, 8) !== "file:///") return ""
        let path = ""
        try { path = decodeURIComponent(value.slice(7)) } catch (error) { return "" }
        const cut = path.lastIndexOf("/")
        return cut > 0 && path.indexOf("/../") < 0 ? path.slice(0, cut) : ""
    }

    readonly property var sidecarArtNames: [
        "cover.jpg", "cover.png", "Cover.jpg",
        "folder.jpg", "folder.png", "Folder.jpg",
        "front.jpg", "AlbumArt.jpg"
    ]

    // remote art is allowed on purpose where notification icons are denied: mpris art genuinely is a url,
    // but it reaches the view only as a file curl already saved, never as a url for Qt to fetch in-process
    readonly property var _artOffers: {
        const out = []
        function offer(value) {
            let source = root.artSource(value)
            // a saved download is this shell's own file; any other local path is the player's word
            const check = /^file:/i.test(source)
            if (/^https:\/\//i.test(source)) source = root._artFiles[source] ?? ""
            if (source.length > 0 && !out.some(o => o.source === source)) out.push({ source: source, check: check })
        }
        const reported = root.normalizedArtUrl(root.player ? root.player.trackArtUrl : "")
        offer(root.sizedArtUrl(reported))
        offer(reported)
        const directory = root.trackDirectory(root.trackUrl)
        if (directory.length > 0)
            for (let i = 0; i < root.sidecarArtNames.length; i++)
                offer(directory + "/" + root.sidecarArtNames[i])
        return out
    }
    // a player's local cover reaches an Image only as Silere's own copy (IconResolver.fileCopy), made while art is wanted
    function shownArt(offers, copyOf): var {
        return offers.map(o => {
            if (!o.check) return o.source
            const copy = copyOf(o.source)
            return typeof copy === "string" ? copy : ""
        }).filter(source => source.length > 0)
    }
    readonly property var artCandidates: root.shownArt(root._artOffers,
        source => IconResolver.fileCopy(root.localArtPath(source), root._artWanted))
    function localArtPath(source): string {
        const match = /^file:(?:\/\/)?(\/.*)$/i.exec(String(source ?? ""))
        if (!match) return ""
        try { return decodeURIComponent(match[1]) } catch (error) { return "" }
    }

    readonly property bool remoteArtAvailable: SystemTools.hasCurl && root._artCacheDir.length > 0
    function artDemand(available: bool, railVisible: bool, pageShown: bool,
            menuOpen: bool, quiet: bool): bool {
        return available && !quiet && menuOpen && (railVisible || pageShown)
    }
    readonly property bool _onBar: ShellSettings.mediaWidgetCover && ShellSettings.barShowMedia && root.shown
    readonly property bool _artWanted: root.artDemand(root.available,
        root.shown, MenuState.mediaActive,
        MenuState.open || root._onBar, Idle.isQuiet)
    on_ArtWantedChanged: if (root._artWanted) {
        root._fetchNextArt()
        // a cover a player wrote after naming it, or a mount that came back, gets another look at each opening
        IconResolver.recheckMissingCopies()
    }
    readonly property string _artCacheDir: XdgPaths.cacheHome.length > 0
        ? XdgPaths.cacheHome + "/silere-shell/art" : ""
    // url -> file url of the saved cover; misses wait for a reconnect or retryArt()
    property var _artFiles: ({})
    property var _artMisses: ({})
    property string _artFetching: ""
    property bool _artRetryPending: false

    function _clearArtMisses(wanted): bool {
        const misses = Object.assign({}, root._artMisses)
        let changed = false
        for (const url of wanted) {
            if (misses[url] !== true) continue
            delete misses[url]
            changed = true
        }
        if (changed) root._artMisses = misses
        return changed
    }

    function _retryRemoteArt(): void {
        if (!ShellSettings.mediaRemoteArt) return
        if (_artFetch.running) {
            root._artRetryPending = true
            return
        }
        if (root._clearArtMisses(root._remoteArtWanted)) root._fetchNextArt()
    }

    function _finishArtRetry(wanted): void {
        if (!root._artRetryPending) return
        root._artRetryPending = false
        root._clearArtMisses(wanted)
    }

    Connections {
        target: Network
        function onConnectedChanged() {
            if (Network.connected) root._retryRemoteArt()
        }
        // signing in restores internet access without reconnecting the link
        function onConnectivityIssueChanged() {
            if (Network.connected && Network.connectivityIssue.length === 0)
                root._retryRemoteArt()
        }
    }

    function remoteArtName(url: string): string {
        return Qt.md5(url) + ".img"
    }

    readonly property var _remoteArtWanted: {
        if (!ShellSettings.mediaRemoteArt || !root.remoteArtAvailable) return []
        const out = []
        const reported = root.normalizedArtUrl(root.player ? root.player.trackArtUrl : "")
        const urls = [root.sizedArtUrl(reported), reported]
        for (let i = 0; i < urls.length; i++) {
            const source = root.artSource(urls[i])
            if (/^https:\/\//i.test(source) && out.indexOf(source) < 0) out.push(source)
        }
        return out
    }
    on_RemoteArtWantedChanged: root._fetchNextArt()
    readonly property bool artPending: root._remoteArtWanted.indexOf(root._artFetching) >= 0

    function nextArtFetch(wanted, files, misses): string {
        for (let i = 0; i < wanted.length; i++) {
            const url = wanted[i]
            // a later url is only the fallback for one that failed to download
            if (files[url] !== undefined) return ""
            if (misses[url] !== true) return url
        }
        return ""
    }

    function _fetchNextArt(): void {
        if (!root._artWanted || _artFetch.running) return
        const url = root.nextArtFetch(root._remoteArtWanted, root._artFiles, root._artMisses)
        if (url.length === 0) return
        root._artFetching = url
        _artFetch.exec(["sh", "-c", root._artFetchScript, "silere-art",
            root._artCacheDir, root.remoteArtName(url), url])
    }

    function _artFetched(url: string, ok: bool, removed): void {
        const files = Object.assign({}, root._artFiles)
        const pruned = removed ?? []
        for (const cachedUrl of Object.keys(files))
            if (pruned.indexOf(root.remoteArtName(cachedUrl)) >= 0) delete files[cachedUrl]
        if (ok) {
            files[url] = IconResolver.safeLocalSource(root._artCacheDir + "/" + root.remoteArtName(url))
        } else {
            const misses = Object.keys(root._artMisses).length > 200 ? ({}) : Object.assign({}, root._artMisses)
            misses[url] = true
            root._artMisses = misses
        }
        root._artFiles = files
    }

    // -q skips ~/.curlrc; https-only redirects and size and time caps keep a hostile player from filling the disk or holding the fetch
    readonly property string _artFetchScript:
        'd=$1; f=$2; u=$3; mkdir -p -m 700 -- "$d" || exit 1; ' +
        'if [ -s "$d/$f" ]; then touch -- "$d/$f"; exit 0; fi; ' +
        'curl -q -fsS --proto =https --proto-redir =https -L --max-redirs 3 ' +
        '--connect-timeout 5 --max-time 10 --max-filesize 10485760 -o "$d/.$f.part" -- "$u" ' +
        '&& mv -f -- "$d/.$f.part" "$d/$f"; rc=$?; rm -f -- "$d/.$f.part"; ' +
        'ls -1t -- "$d" | tail -n +97 | while IFS= read -r old; do ' +
        'rm -f -- "$d/$old" && printf "%s\\n" "$old"; done; exit $rc'

    readonly property BoundedProcess _artDownload: BoundedProcess {
        id: _artFetch
        timeoutMs: 15000
        stdout: StdioCollector { id: _artFetchOut }
        onExited: code => {
            const url = root._artFetching
            root._artFetching = ""
            if (!ShellSettings.mediaRemoteArt) {
                root._artRetryPending = false
                Quickshell.execDetached(["rm", "-rf", "--", root._artCacheDir])
                return
            }
            if (url.length > 0) root._artFetched(url, code === 0 && !_artFetch.timedOut,
                _artFetchOut.text.trim().split(/\s+/))
            root._finishArtRetry(root._remoteArtWanted)
            Qt.callLater(root._fetchNextArt)
        }
    }

    // off drops the covers already saved, the same way history off drops saved text
    Connections {
        target: ShellSettings
        function onMediaRemoteArtChanged() {
            if (ShellSettings.mediaRemoteArt || root._artCacheDir.length === 0) return
            root._artFiles = ({})
            root._artMisses = ({})
            root._artRetryPending = false
            Quickshell.execDetached(["rm", "-rf", "--", root._artCacheDir])
        }
    }

    readonly property string artKey: root.artCandidates.join("\u0000")
    property int _artCandidate: 0
    property int _artRetries: 0
    onArtKeyChanged: { root._artCandidate = 0; root._artRetries = 0; _artRetry.stop() }

    readonly property string artUrl: {
        const candidates = root.artCandidates
        if (candidates.length === 0) return ""
        return candidates[Math.min(root._artCandidate, candidates.length - 1)]
    }

    // a view reports the load it could not finish; without this a cover url that 404s
    // retries itself forever while a readable cover sits unopened beside the track
    function artFailed(url: string): void {
        if (url !== root.artUrl) return
        if (root._artCandidate + 1 < root.artCandidates.length) root._artCandidate++
        else if (root._artRetries < 3) _artRetry.restart()
    }
    // none of them loaded: from the first again, a few times over, for a player that names its file before writing it
    signal artRetried()
    Timer {
        id: _artRetry
        interval: 2500
        onTriggered: {
            root._artRetries++
            root._artCandidate = 0
            root._retryRemoteArt()
            root.artRetried()
        }
    }

    property string stableArtUrl: ""
    function _syncStableArt(): void {
        if (root.artUrl.length > 0) {
            _staleArtClear.stop()
            root.stableArtUrl = root.artUrl
        } else if (!root.available) {
            _staleArtClear.stop()
            root.stableArtUrl = ""
        } else if (root.stableArtUrl.length > 0) {
            // MPRIS properties often arrive in separate D-Bus updates; keep the old cover briefly, but do not show it forever for a track with no art
            _staleArtClear.restart()
        }
    }
    Timer {
        id: _staleArtClear
        interval: 750
        onTriggered: if (root.artUrl.length === 0) root.stableArtUrl = ""
    }
    onArtUrlChanged: _syncStableArt()
    onTitleChanged: { _reanchor(); _syncStableArt(); _releasePause() }

    readonly property string playerName:
        !player              ? "" :
        desktopEntry.length > 0 ? desktopEntry :
        identity.length > 0     ? identity :
        SafeText.singleLineText(player.dbusName, root.maxIdentityChars)

    readonly property string label: {
        if (root.metadataPrivacyProtected)
            return sourceLabel.length > 0 ? sourceLabel + " · private media" : "Private media"
        if (ShellSettings.mediaWidgetFormat === "artist-title" && artist.length > 0 && title.length > 0)
            return SafeText.singleLineText(artist + " - " + title, root.maxMetadataChars)
        if (title.length > 0) return title
        if (artist.length > 0) return artist
        if (identity.length > 0) return identity
        if (desktopEntry.length > 0) return desktopEntry
        return player ? "Media" : ""
    }

    property var barHeights: []
    readonly property bool cavaAvailable: SystemTools.hasCava && _cavaConfigPath.length > 0
    readonly property bool cavaReady: cavaAvailable && ShellSettings.mediaProgress
    readonly property bool cavaHasFrame: _cavaProc.running && _cavaHasFrame
    property bool _cavaHasFrame: false
    // cava 1.0 exits 1 both when it cannot start and when PipeWire restarts under it; one frame rules out the first
    property bool _cavaWorked: false
    readonly property var _cavaGiveUpCodes: _cavaWorked ? [] : [1]
    readonly property string visualizerError: !root.cavaReady ? ""
        : root._cavaConfigFailed ? "Could not save the Cava profile"
        : _cavaProc.gaveUp ? "Cava failed. Check PipeWire."
        : ""
    property int _visualizerClients: 0
    // a visualizer only registers while it paints
    readonly property bool visualizerDrawn: _visualizerClients > 0 && cavaHasFrame
    property int _visualizerDemand: 0
    readonly property bool _visualizerLowPowerOnly: _visualizerClients > 0 && _visualizerDemand <= _visualizerClients
    readonly property string _cavaProfileKey: [
        _cavaBars,
        _cavaFps,
        _cavaNoiseReduction
    ].join(":")

    function registerVisualizer(lowPower: bool): void {
        const warmHandoff = _visualizerStopGrace.running || _cavaProc.running
        if (_visualizerClients === 0 && !warmHandoff) _cavaConfigReady = false
        _visualizerDemand += lowPower ? 1 : 2
        _visualizerClients++
        if (!_cavaConfigReady || _writtenCavaProfileKey !== _cavaProfileKey)
            _writeCavaConfig()
        _visualizerStopGrace.stop()
    }
    function unregisterVisualizer(lowPower: bool): void {
        if (_visualizerClients <= 0) return
        if (_visualizerClients === 1) _visualizerStopGrace.restart()
        _visualizerClients = Math.max(0, _visualizerClients - 1)
        _visualizerDemand = Math.max(0, _visualizerDemand - (lowPower ? 1 : 2))
    }
    function updateVisualizerPower(previousLowPower: bool, nextLowPower: bool): void {
        if (previousLowPower === nextLowPower || _visualizerClients <= 0) return
        _visualizerDemand = Math.max(0, _visualizerDemand
            - (previousLowPower ? 1 : 2) + (nextLowPower ? 1 : 2))
    }

    Timer { id: _visualizerStopGrace; interval: 150 }
    // a fresh cava relearns its gain from silence for about two seconds, so a short pause keeps it asleep instead
    property bool _cavaPlaying: playing
    Timer {
        id: _cavaPauseHold
        interval: 8000
        onTriggered: if (!root.playing) root._cavaPlaying = false
    }

    // denser shapes get fewer bars and a lower frame rate; the derived form never once clamped
    readonly property var _vizProfiles: ({
        wave:     { eco: { bars: 10, fps: 26 }, balanced: { bars: 16, fps: 38 }, smooth: { bars: 22, fps: 50 } },
        bars:     { eco: { bars: 10, fps: 23 }, balanced: { bars: 14, fps: 35 }, smooth: { bars: 18, fps: 47 } },
        pulse:    { eco: { bars:  8, fps: 20 }, balanced: { bars: 10, fps: 32 }, smooth: { bars: 14, fps: 44 } },
        lowPower: { eco: { bars:  6, fps: 18 }, balanced: { bars:  8, fps: 26 }, smooth: { bars: 10, fps: 34 } }
    })

    function vizProfile(style: string, preset: string, lowPower: bool): var {
        const row = root._vizProfiles[lowPower ? "lowPower" : style] ?? root._vizProfiles.wave
        return row[preset] ?? row.balanced
    }

    // the bar's row band caps the underline's height, so density is the only lever on the wave's slope;
    // the centre span is two to three media pills wide and leaves the base count as sparse posts
    function vizDensity(position: string): int {
        return position === "underline" ? 4 : position === "center" ? 2 : 1
    }
    function vizBarCount(base: int, lowPower: bool): int {
        return Math.min(96, Math.round(base
            * (lowPower ? 1 : root.vizDensity(ShellSettings.mediaVisualizerPosition))))
    }

    // autosens holds the loudest band near the top, so the rest idle near a sixth of full
    // scale; a curve under 1 lifts them into view, and 64 steps keep it from opening with a jump
    readonly property int _cavaRange: 64
    function vizLevel(raw: real, range: int): real {
        if (!(range > 0) || !isFinite(raw)) return 0
        return Math.pow(Math.max(0, Math.min(1, raw / range)), 0.6)
    }

    readonly property string visualizerStatus: {
        if (!root.cavaReady) return ""
        if (root.visualizerError.length > 0) return root.visualizerError
        if (ShellSettings.reduceMotion) return "Paused by Reduce motion"
        // a side bar draws Media and Center down its middle, with or without the media mark
        if (ShellSettings.mediaVisualizerPosition === "media" && !ShellSettings.barShowMedia && !Metrics.barVertical)
            return "Needs the media widget on the bar"
        if (root._fsBlocked) return "Paused while a window is fullscreen"
        // the page still shows the choice, which returns with the charger
        if (root._vizPreset !== ShellSettings.mediaVisualizerPreset) return "Eco quality while on battery"
        return ""
    }

    // battery time is worth more than frame rate; the chosen preset returns with the charger
    function vizPresetFor(preset: string, onBattery: bool): string {
        return onBattery ? "eco" : preset
    }
    readonly property string _vizPreset: root.vizPresetFor(
        ShellSettings.mediaVisualizerPreset, Battery.onBattery)

    readonly property var _vizActive: root.vizProfile(
        ShellSettings.mediaVisualizerStyle, root._vizPreset,
        root._visualizerLowPowerOnly)
    readonly property int _cavaBars: root.vizBarCount(root._vizActive.bars,
        root._visualizerLowPowerOnly)
    readonly property int _cavaFps:  root._vizActive.fps
    // cava reads 0 (fast, noisy) to 100 (slow, smooth) and divides by 100; at 10 or under it also skips its falloff
    function vizNoiseReduction(preset: string): int {
        switch (preset) {
        case "eco":    return 72
        case "smooth": return 46
        default:       return 58
        }
    }
    readonly property int _cavaNoiseReduction: root.vizNoiseReduction(root._vizPreset)
    readonly property string _cavaConfigText:
        "[general]\n" +
        "bars = " + _cavaBars + "\n" +
        "sleep_timer = 2\n" +
        "framerate = " + _cavaFps + "\n" +
        "autosens = 1\n" +
        "lower_cutoff_freq = 45\n" +
        "higher_cutoff_freq = 10000\n" +
        "\n[input]\n" +
        "method = pipewire\n" +
        "source = auto\n" +
        "\n[output]\n" +
        "method = raw\n" +
        "raw_target = /dev/stdout\n" +
        "data_format = ascii\n" +
        "ascii_max_range = " + _cavaRange + "\n" +
        "bar_delimiter = 59\n" +
        "frame_delimiter = 10\n" +
        "channels = mono\n" +
        "\n[smoothing]\n" +
        "noise_reduction = " + _cavaNoiseReduction + "\n"
    // cava asks PipeWire for 512 frames and the graph runs at its smallest request, so the visualizer halved a
    // stock 1024 or a browser's 900 quantum while it ran and switched it as cava came and went, a click on some
    // outputs. The stock quantum's ~47 reads a second still feed nearly every frame of Smooth's 50 fps
    readonly property var cavaEnvironment: ({ "PIPEWIRE_LATENCY": "1024/48000" })
    // runtime-owned path avoids symlink attacks through /tmp
    readonly property string _cavaConfigPath: XdgPaths.runtimeDir.length > 0
        ? XdgPaths.runtimeDir + "/silere-shell-cava-" + Quickshell.processId + ".conf"
        : ""
    property bool _cavaConfigReady: false
    property bool _cavaConfigFailed: false
    property string _writtenCavaProfileKey: ""
    readonly property int _cavaReloadSignal: 10
    property bool _sweptStaleProfiles: false

    // quickshell exits hard on SIGTERM, so the profile outlives the process that wrote it
    function _sweepStaleCavaProfiles(): void {
        const runtime = XdgPaths.runtimeDir
        if (root._sweptStaleProfiles || runtime.length === 0) return
        root._sweptStaleProfiles = true
        Quickshell.execDetached(["bash", "-c",
            'for f in "$1"/silere-shell-cava-*.conf; do ' +
            '[ -e "$f" ] || continue; p=${f##*-}; p=${p%.conf}; ' +
            'case $p in ""|*[!0-9]*) continue;; esac; ' +
            '[ "$p" = "$2" ] && continue; ' +
            'kill -0 "$p" 2>/dev/null || rm -f -- "$f"; done',
            "bash", runtime, String(Quickshell.processId)])
    }

    // blocking writes let save failure veto readiness before cava starts
    function _writeCavaConfig(): void {
        if (root._cavaConfigPath.length === 0) {
            root._cavaConfigReady = false
            return
        }
        root._sweepStaleCavaProfiles()
        _cavaConfigSync.stop()
        const nextProfile = root._cavaProfileKey
        const reloadRunning = _cavaProc.running
            && root._writtenCavaProfileKey.length > 0
            && root._writtenCavaProfileKey !== nextProfile
        root._cavaConfigFailed = false
        _cavaConfig.setText(root._cavaConfigText)
        if (root._cavaConfigFailed) {
            // reload after the failed write so FileView accepts the same text on retry
            _cavaConfig.reload()
            return
        }
        root._writtenCavaProfileKey = nextProfile
        root._cavaConfigReady = true
        if (reloadRunning) _cavaProc.signal(root._cavaReloadSignal)
    }

    function retryVisualizer(): void {
        if (root.visualizerError.length === 0) return
        if (root._cavaConfigFailed) root._writeCavaConfig()
        else _cavaProc.retry()
    }

    on_CavaProfileKeyChanged: if (root._visualizerClients > 0) _cavaConfigSync.restart()

    Timer {
        id: _cavaConfigSync
        interval: 0
        onTriggered: root._writeCavaConfig()
    }

    FileView {
        id: _cavaConfig
        path: root._cavaConfigPath
        atomicWrites: true
        blockWrites: true
        printErrors: false
        onSaveFailed: {
            root._cavaConfigFailed = true
            root._cavaConfigReady = false
            root._writtenCavaProfileKey = ""
        }
    }

    function _consumeCavaFrame(line: string): void {
        const parts = line.split(";")
        if (parts[parts.length - 1] === "") parts.pop()
        if (parts.length !== root._cavaBars) return
        const result = []
        for (const part of parts) {
            const value = Number(part)
            if (part.trim().length === 0 || !isFinite(value)) return
            result.push(root.vizLevel(value, root._cavaRange))
        }
        const prev = root.barHeights
        let changed = prev.length !== result.length
        for (let i = 0; !changed && i < result.length; i++)
            if (Math.abs(result[i] - prev[i]) > 0.02) changed = true
        if (changed) root.barHeights = result
        if (!root._cavaHasFrame) {
            root._cavaHasFrame = true
            root._cavaWorked = true
        }
    }

    property bool _fsBlocked: false
    readonly property bool _fullscreenPauseWanted: ShellSettings.mediaProgress
    Connections {
        target: FullscreenState
        enabled: root._fullscreenPauseWanted
        function onActiveChanged() {
            if (FullscreenState.active) _fsBlockTimer.restart()
            else { _fsBlockTimer.stop(); root._fsBlocked = false }
        }
    }
    // only the bar a fullscreen window covers: with the visualizer on another monitor's bar (one without a bar of its own
    // focused, as an external display often is) it kept drawing in sight and froze
    Timer {
        id: _fsBlockTimer
        interval: 2000
        onTriggered: root._fsBlocked = Quickshell.screens.length <= 1
            || String(Compositor.activeToplevel?.output ?? "") === Monitors.overlayBarName
    }
    on_FullscreenPauseWantedChanged: {
        if (!root._fullscreenPauseWanted) {
            _fsBlockTimer.stop()
            root._fsBlocked = false
        } else if (FullscreenState.active) {
            _fsBlockTimer.restart()
        }
    }

    SupervisedProcess {
        id: _cavaProc
        command: ["cava", "-p", root._cavaConfigPath]
        environment: root.cavaEnvironment
        superviseWhen: root._cavaConfigReady && root.cavaReady
            && !ShellSettings.reduceMotion
            && (root._visualizerClients > 0 || _visualizerStopGrace.running || _cavaPauseHold.running)
            && root._cavaPlaying && root.available && !Idle.isQuiet && !root._fsBlocked
        restartDelay: 1000
        maxRestartDelay: 30000
        stableAfter: 20000
        // a clean exit 1 before any frame is cava refusing to start - an input method this build lacks,
        // which respawning cannot fix; the playback gate retries when it next cycles
        giveUpCodes: root._cavaGiveUpCodes
        stdout: SplitParser {
            onRead: line => root._consumeCavaFrame(line)
        }
        onRunningChanged: {
            root._cavaHasFrame = false
            root.barHeights = []
        }
    }

    // pulled at the reader's own pace, since a binding would re-evaluate at cava's frame rate; under 0 while cava is not running
    function loudness(): real {
        const h = root.barHeights
        if (!_cavaProc.running || h.length === 0) return -1
        let sum = 0
        for (let i = 0; i < h.length; i++) sum += h[i]
        return sum / h.length
    }

    // a player closed to its tray (Spotify) has no window to find; MPRIS can still bring one back, so a window
    // that only names it in a title is a guess for players that cannot raise themselves
    function focusPlayer(): void {
        const raisable = !!(player && player.canRaise)
        const found = WindowActions.focusMediaPlayer(root.playerName, root.title, !raisable)
        // a browser's window is found by class; only the browser can bring the playing tab forward in it
        if (raisable && (!found || WindowActions.isBrowser(root.playerName))) player.raise()
    }

    function togglePlay(): void {
        if (!canTogglePlaying) return
        if (root.playing && root.shown) root._holdPause()
        player.togglePlaying()
    }

    readonly property string displayAlbum: root.metadataPrivacyProtected ? ""
        : SafeText.singleLineText(player ? player.trackAlbum : "", root.maxMetadataChars)
    readonly property bool canShuffle: player !== null && player.canControl && player.shuffleSupported
    readonly property bool shuffle: player !== null && player.shuffle
    readonly property bool canLoop: player !== null && player.canControl && player.loopSupported
    readonly property int loopState: player ? player.loopState : MprisLoopState.None

    function toggleShuffle(): void {
        if (!canShuffle) return
        player.shuffle = !player.shuffle
    }

    // off, then the whole list, then the one track, like most players' own button
    function nextLoopState(current: int): int {
        if (current === MprisLoopState.None) return MprisLoopState.Playlist
        if (current === MprisLoopState.Playlist) return MprisLoopState.Track
        return MprisLoopState.None
    }

    function cycleLoop(): void {
        if (!canLoop) return
        player.loopState = root.nextLoopState(player.loopState)
    }

    function next(): void {
        if (!canGoNext) return
        player.next()
    }

    function previous(): void {
        if (!canGoPrevious) return
        player.previous()
    }
}
