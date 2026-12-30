pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../config"

Singleton {
    id: root

    readonly property bool armed: true
    readonly property real stepPct: 0.05
    property bool profileSwitching: false
    property var _profilePresentation: null

    function beginProfileSwitch(): void {
        root._profilePresentation = { ready: root.ready, volume: root.uiVolume, effectiveVolume: root._out.effectiveVolume, muted: root.muted,
            name: root.sinkName, micReady: root.micReady, micVolume: root.micVolume,
            micEffectiveVolume: root._in.effectiveVolume, micMuted: root.micMuted, sourceName: root.sourceName }
        root.profileSwitching = true
    }

    function endProfileSwitch(): void {
        root.profileSwitching = false
        Qt.callLater(root._releaseProfilePresentation)
    }

    function _releaseProfilePresentation(): void {
        if (!root.profileSwitching) root._profilePresentation = null
    }

    // quickshell#1301: a node that replaces the default under its own name, as a Bluetooth transport
    // reconnecting can, never becomes the default, because the metadata naming it did not change
    readonly property PwNode      sink:  Pipewire.defaultAudioSink || root.namesake(root._lastSinkName, root.sinks)
    readonly property PwNode      source: Pipewire.defaultAudioSource || root.namesake(root._lastSourceName, root.sources)

    property string _lastSinkName: ""
    property string _lastSourceName: ""
    readonly property PwNode _reportedSink: Pipewire.defaultAudioSink
    readonly property PwNode _reportedSource: Pipewire.defaultAudioSource
    on_ReportedSinkChanged: if (_reportedSink) _lastSinkName = _reportedSink.name
    on_ReportedSourceChanged: if (_reportedSource) _lastSourceName = _reportedSource.name

    function namesake(name: string, nodes): var {
        if (name.length === 0) return null
        for (let i = 0; i < nodes.length; i++)
            if (nodes[i] && nodes[i].name === name) return nodes[i]
        return null
    }

    readonly property PwVolumeControl _out: PwVolumeControl {
        node: root.sink
        enabled: Pipewire.ready && !root.profileSwitching
    }
    signal micMutedExternally()

    readonly property PwVolumeControl _in: PwVolumeControl {
        node: root.source
        enabled: Pipewire.ready && !root.profileSwitching
        onMutedExternally: root.micMutedExternally()
    }

    readonly property bool ready: _profilePresentation ? _profilePresentation.ready : _out.ready
    readonly property bool backendReady: Pipewire.ready
    readonly property real targetVolume: _out.targetVolume
    readonly property bool pendingApply: _out.pendingApply
    readonly property bool muted: _profilePresentation ? _profilePresentation.muted : _out.muted
    readonly property real uiVolume: _profilePresentation ? _profilePresentation.volume : _out.uiVolume

    readonly property bool micReady: _profilePresentation ? _profilePresentation.micReady : _in.ready
    readonly property bool micMuted: _profilePresentation ? _profilePresentation.micMuted : _in.muted
    readonly property real micVolume: _profilePresentation ? _profilePresentation.micVolume : _in.uiVolume

    // icon name and form factor live on the device, not the node, and a bluez sink carries
    // neither: the node name and its description are all there is to go on. Any Bluetooth
    // audio sink reads as a headset, since nothing on the node separates one from a speaker
    readonly property var _linkGroups: Pipewire.linkGroups ? (Pipewire.linkGroups.values || []) : []

    function _isVirtual(props): bool {
        const v = props["node.virtual"]
        return v === true || String(v) === "true"
    }

    // a combine sink, loopback or filter chain feeds devices through its own streams, which share its node.group
    function _fedDevices(node, links): var {
        const props = node.properties || ({})
        const group = String(props["node.group"] || props["node.link-group"] || "")
        const out = []
        if (group.length === 0) return out
        for (let i = 0; i < links.length; i++) {
            const src = links[i] ? links[i].source : null
            const dst = links[i] ? links[i].target : null
            if (!src || !dst || src === node || dst === node || dst.isStream) continue
            const p = src.properties || ({})
            if (String(p["node.group"] || p["node.link-group"] || "") === group) out.push(dst)
        }
        return out
    }

    // only routing visible here (a node.group shared with its streams) can be said to reach no device;
    // a sink fed by another process, like an equalizer app, is never flagged
    function feedsNothing(node, links): bool {
        if (!node) return false
        const props = node.properties || ({})
        if (!root._isVirtual(props)) return false
        if (String(props["node.group"] || props["node.link-group"] || "").length === 0) return false
        return root._fedDevices(node, links || root._linkGroups).length === 0
    }

    function deviceClass(node, links, depth): string {
        if (!node) return ""
        const props = node.properties || ({})
        // a virtual sink is named by its config ("Combined Headphones"), not by what is plugged in
        if (root._isVirtual(props)) {
            const level = depth || 0
            if (level > 3) return "speaker"
            const fed = root._fedDevices(node, links || root._linkGroups)
            for (let i = 0; i < fed.length; i++)
                if (root.deviceClass(fed[i], links, level + 1) === "headset") return "headset"
            return "speaker"
        }
        const stated = (String(props["device.form-factor"] || "") + " "
            + String(props["device.icon-name"] || "")).toLowerCase()
        if (stated.indexOf("headset") >= 0 || stated.indexOf("headphone") >= 0) return "headset"
        if (stated.indexOf("speaker") >= 0) return "speaker"
        const name = String(node.name || "")
        // a bluez sink states neither, so the name alone would call every speaker a headset
        if (name.toLowerCase().indexOf("bluez") >= 0) {
            const btIcon = Bluetooth.iconForNodeName(name).toLowerCase()
            if (btIcon.indexOf("speaker") >= 0 || btIcon.indexOf("audio-card") >= 0)
                return "speaker"
            return "headset"
        }
        const hay = (name + " " + String(node.description || "")).toLowerCase()
        if (hay.indexOf("bluetooth") >= 0 || hay.indexOf("headset") >= 0
                || hay.indexOf("headphone") >= 0) return "headset"
        return "speaker"
    }
    readonly property string sinkClass: root.deviceClass(sink)
    function bluetoothAddress(node): string {
        if (!node) return ""
        const address = String((node.properties || {})["api.bluez5.address"] || "")
        if (/^[0-9a-f]{2}([:_][0-9a-f]{2}){5}$/i.test(address)) return address.replace(/_/g, ":").toLowerCase()
        const match = /bluez_output[._]([0-9a-f]{2}(?:[_:][0-9a-f]{2}){5})/i.exec(String(node.name || ""))
        return match ? match[1].replace(/_/g, ":").toLowerCase() : ""
    }
    readonly property string sinkBluetoothAddress: root.bluetoothAddress(sink)

    // headphones that drop out hand what was playing to the speakers; a Bluetooth headset counts only once BlueZ
    // says it went, since a mode change replaces its node too, and a sink the user moved away from is still listed
    function headphonesDropped(wasHeadset: bool, wasName: string, nextName: string, nextHeadset: bool,
            wasListed: bool, switching: bool): bool {
        return wasHeadset && wasName.length > 0 && nextName.length > 0 && nextName !== wasName
            && !nextHeadset && !wasListed && !switching
    }
    property string _heardSink: ""
    property bool _heardHeadset: false
    property string _lostAddress: ""
    onSinkChanged: {
        const next = root.sink
        if (!next) return
        const wasName = root._heardSink
        const wasHeadset = root._heardHeadset
        const nextHeadset = root.deviceClass(next) === "headset"
        root._heardSink = next.name
        root._heardHeadset = nextHeadset
        if (nextHeadset) {
            _lostWait.stop()
            root._lostAddress = ""
        }
        if (!root.headphonesDropped(wasHeadset, wasName, next.name, nextHeadset,
                root.namesake(wasName, root.sinks) !== null, root.profileSwitching)) return
        const address = root.bluetoothAddress({ name: wasName })
        if (address.length > 0 && Bluetooth.connectedDevice(address) !== null) {
            root._lostAddress = address
            _lostWait.restart()
        } else {
            root.pauseForSpeakers()
        }
    }
    // the class can resolve after the node does, once its properties arrive
    onSinkClassChanged: if (root.sink && root.sink.name === root._heardSink) root._heardHeadset = root.sinkClass === "headset"
    // a pipewire restart empties the graph and can name the speakers before the headphones are back
    onSinkCountChanged: if (root.sinkCount === 0) root._heardSink = ""
    readonly property bool _lostStillLinked: root._lostAddress.length > 0
        && Bluetooth.connectedDevice(root._lostAddress) !== null
    on_LostStillLinkedChanged: {
        if (root._lostStillLinked || root._lostAddress.length === 0) return
        _lostWait.stop()
        // cleared once this change settles: writing it here re-enters the binding (a binding-loop warning)
        Qt.callLater(root._forgetLost)
        root.pauseForSpeakers()
    }
    function _forgetLost(): void { root._lostAddress = "" }
    Timer {
        id: _lostWait
        interval: 3000
        onTriggered: root._lostAddress = ""
    }
    signal pausedForSpeakers(int count)
    signal pausedForSleep()
    function pauseForSpeakers(list): int {
        if (!ShellSettings.mediaPauseOnDisconnect) return 0
        const count = root.pausePlayers(list)
        if (count > 0) root.pausedForSpeakers(count)
        return count
    }
    // what plays goes on after the wake, out loud and wherever that is
    function pauseForSleep(): void { if (root.pausePlayers() > 0) root.pausedForSleep() }
    function pausePlayers(list): int {
        const players = list ?? (Mpris.players.values || [])
        let count = 0
        for (let i = 0; i < players.length; i++) {
            const p = players[i]
            // playerctld only mirrors a real player, which pauses itself, and KDE Connect's plays on the phone
            if (!p || /playerctld|kdeconnect\.mpris/.test(p.dbusName || "")) continue
            if (p.isPlaying && p.canPause) {
                p.pause()
                count++
            }
        }
        return count
    }

    // the level glyphs give way only for a headset, which is the routing worth seeing at a
    // glance; the percentage and the hover level bar still carry the level
    readonly property string icon:
        !ready                   ? "󰝟" :
        muted || uiVolume === 0  ? (sinkClass === "headset" ? "󰟎" : "󰖁") :
        sinkClass === "headset"  ? "󰋋" :
        uiVolume < 0.33          ? "󰕿" :
        uiVolume < 0.66          ? "󰖀" : "󰕾"
    // a level past full, from a key without a limit or another mixer: Silere's sliders stand at their end, the number tells
    readonly property real boost: _out.ready && !muted && !pendingApply && _out.audio.volume > 1.005 ? _out.audio.volume : 0
    readonly property string label: ready ? `${Math.round((boost || uiVolume) * 100)}%` : "--%"
    readonly property string sinkName: _profilePresentation ? _profilePresentation.name : root.sinkLabel(sink)

    readonly property string micIcon: !micReady || micMuted ? "󰍭" : "󰍬"
    readonly property string micLabel: micReady ? `${Math.round(micVolume * 100)}%` : "--%"
    readonly property string sourceName: _profilePresentation ? _profilePresentation.sourceName : root.sinkLabel(source)

    readonly property var _nodes: Pipewire.nodes ? (Pipewire.nodes.values || []) : []

    function _isType(node, flag): bool {
        return node !== null && (node.type & flag) === flag
    }

    readonly property var sinks: {
        const out = []
        // PipeWire briefly detaches its node model while reconnecting
        const all = root._nodes
        for (let i = 0; i < all.length; i++) {
            const n = all[i]
            if (n && n.isSink && !n.isStream) out.push(n)
        }
        return out
    }
    readonly property int sinkCount: sinks.length

    readonly property var sources: {
        const out = []
        const all = root._nodes
        for (let i = 0; i < all.length; i++) {
            const n = all[i]
            if (n && !n.isStream && root._isType(n, PwNodeType.AudioSource)) out.push(n)
        }
        return out
    }
    readonly property int sourceCount: sources.length

    // type only, like _inputStreams below: this is what gets tracked, and filtering the tracked set on a property is a binding loop through PwObjectTracker
    readonly property var _outputStreams: {
        const out = []
        const all = root._nodes
        for (let i = 0; i < all.length; i++)
            if (root._isType(all[i], PwNodeType.AudioOutStream)) out.push(all[i])
        return out
    }

    // a stream with no application behind it is PipeWire routing of its own — a loopback, a combine sink — and has no place in a list of apps
    function isAppStream(props): bool {
        const p = props || ({})
        return String(p["application.name"] || "").length > 0
            || String(p["application.process.binary"] || "").length > 0
    }

    readonly property var playbackStreams: {
        const out = []
        const streams = root._outputStreams
        for (let i = 0; i < streams.length; i++) {
            const n = streams[i]
            if (root.isAppStream(n ? n.properties : null)) out.push(n)
        }
        return out
    }
    // an app recording system output is an input stream too, and counting it lights the
    // microphone indicator for the visualiser and every screen recorder. cava flags
    // stream.capture.sink; a monitor named as the target says the same thing on its own
    function capturesOutput(props): bool {
        const p = props || ({})
        const flag = p["stream.capture.sink"]
        if (flag === true || String(flag).toLowerCase() === "true") return true
        const target = String(p["target.object"] || p["node.target"] || "")
        return target.endsWith(".monitor")
    }
    // a mixer's level meter (pavucontrol's peak detect, through pipewire-pulse) reads peaks without waking the source
    function isLevelMeter(props): bool {
        const flag = (props || ({}))["stream.monitor"]
        return flag === true || String(flag).toLowerCase() === "true"
    }

    // tracking is what fills in `properties`, so the tracked set is chosen on node type
    // alone; filtering it on a property here is a binding loop through PwObjectTracker
    readonly property var _inputStreams: {
        const out = []
        const all = root._nodes
        for (let i = 0; i < all.length; i++)
            if (root._isType(all[i], PwNodeType.AudioInStream)) out.push(all[i])
        return out
    }

    // a stream records only while its link runs: a Proton game lists the microphones by opening paused ones, and an app
    // may keep one ready. Settled, since moving to another microphone replaces the link
    readonly property var _inputLinks: root._linkGroups.filter(l => l && root._isType(l.target, PwNodeType.AudioInStream))
    PwObjectTracker { objects: root._inputLinks }
    readonly property var _fedStreams: root._inputLinks.filter(l => l.state === PwLinkState.Active).map(l => l.target)
    on_FedStreamsChanged: if (!_recordSettle.running) _recordSettle.start()
    property var _recording: []
    Timer { id: _recordSettle; interval: 300; onTriggered: root._recording = root._fedStreams }

    readonly property var captureStreams: {
        const out = []
        const streams = root._inputStreams
        for (let i = 0; i < streams.length; i++) {
            const n = streams[i]
            if (root._recording.indexOf(n) < 0) continue
            const props = n ? n.properties : null
            if (root.isAppStream(props) && !root.capturesOutput(props) && !root.isLevelMeter(props)) out.push(n)
        }
        return out
    }
    // a call is two-way: one app recording the microphone and playing at once. A voice note or a screen recorder
    // only records, an effects processor records all day, and OBS plays what it monitors, so none holds notifications back
    function appKey(props): string {
        const p = props || ({})
        return String(p["application.process.binary"] || p["application.name"] || "").toLowerCase()
    }
    function twoWay(captureProps, playbackProps): bool {
        const playing = {}
        for (let i = 0; i < playbackProps.length; i++) playing[root.appKey(playbackProps[i])] = true
        return captureProps.some(p => {
            const key = root.appKey(p)
            return key.length > 0 && playing[key] === true && !/^(easyeffects|pulseeffects|noisetorch|pw-loopback|carla|\.?obs(-wrapped)?)$/.test(key)
        })
    }
    readonly property bool callActive: root.captureStreams.length > 0 && root.twoWay(
        root.captureStreams.map(n => n ? n.properties : null), root.playbackStreams.map(n => n ? n.properties : null))
    readonly property int playbackCount: playbackStreams.length
    readonly property int captureCount: captureStreams.length
    readonly property bool micActive: captureCount > 0
    // not an output's monitor, nor an effects program's own node, which has no mute and is fed by the default
    function isMicrophone(node): bool { return !!node && !node.isStream && root._isType(node, PwNodeType.AudioSource) }
    // an app pinned to another microphone is heard through that one, whatever the default's mute says; before its link
    // shows, the default decides
    function streamHeard(stream, links, defaultMuted: bool): bool {
        let linked = false
        for (let i = 0; i < links.length; i++) {
            const l = links[i]
            if (!l || l.target !== stream || !root.isMicrophone(l.source)) continue
            linked = true
            if (!(l.source.audio && l.source.audio.muted)) return true
        }
        return !linked && !defaultMuted
    }
    function heard(stream): bool { return root.streamHeard(stream, root._linkGroups, root.micMuted) }
    readonly property bool micHeard: root.captureStreams.some(s => root.heard(s))
    // the microphones being recorded now, which an app can pick for itself
    function recordedMics(streams, links): var {
        const out = []
        for (const l of links)
            if (l && root.isMicrophone(l.source) && streams.indexOf(l.target) >= 0 && out.indexOf(l.source) < 0) out.push(l.source)
        return out
    }
    readonly property bool micSilent: root.micActive ? !root.micHeard : root.micMuted
    // the bar's microphone and the mute key act on what is being recorded: with a call on another microphone than the
    // default, muting the default read Muted while the call went on hearing. True when it is muted now
    function toggleRecordedMics(): bool {
        const mute = !root.micSilent
        const mics = root.recordedMics(root.captureStreams, root._linkGroups)
        if (mics.length === 0 || mics.indexOf(root.source) >= 0) {
            if (root.micMuted !== mute) root._in.toggleMute()
        }
        for (const mic of mics) if (mic !== root.source && mic.audio) mic.audio.muted = mute
        return mute
    }
    // muted is what the app hears; with only the default muted, the one it goes on hearing is named
    function showMic(muted: bool): void {
        const other = !muted && root.micActive && root.micMuted
            ? root.recordedMics(root.captureStreams, root._linkGroups).find(m => m !== root.source) : null
        OsdBarState.show("microphone", muted ? "󰍭" : other ? "󰍬" : root.micIcon,
            muted ? 0 : other && other.audio ? Math.min(1, other.audio.volume) : root.micVolume,
            "Microphone · " + (muted ? "Muted" : other ? "On · " + root.sinkLabel(other) : root.micLabel), muted)
    }
    function _answerMic(muted: bool): void { OsdBarState.answerKey("microphone"); root.showMic(muted) }
    readonly property string captureSummary: root.captureSummaryOf(root.captureStreams)
    // by app, not stream: two browser tabs recording are one app listening
    function captureSummaryOf(nodes): string {
        const c = nodes || []
        if (c.length === 0) return ""
        const apps = []
        for (let i = 0; i < c.length; i++) {
            const key = root.appKey(c[i] ? c[i].properties : null) || "#" + i
            if (apps.indexOf(key) < 0) apps.push(key)
        }
        return apps.length === 1 ? root.streamLabel(c[0]) : apps.length + " apps listening"
    }

    function trackedNodes(defaultSink, defaultSource, sinks, sources, playback, capture): var {
        const out = []
        function add(node) {
            if (node && out.indexOf(node) < 0) out.push(node)
        }
        add(defaultSink)
        add(defaultSource)
        for (const group of [sinks, sources, playback, capture])
            for (const node of group) add(node)
        return out
    }

    // both device pickers read node properties before a device becomes the default;
    // streams also need binding so their per-app controls can change audio
    readonly property var _tracked: root.trackedNodes(root.sink, root.source,
        root.sinks, root.sources, root._outputStreams, root._inputStreams)

    PwObjectTracker { objects: root._tracked }

    function setSink(node): void {
        if (node && !root.profileSwitching) Pipewire.preferredDefaultAudioSink = node
    }

    function setSource(node): void {
        if (node && !root.profileSwitching) Pipewire.preferredDefaultAudioSource = node
    }

    // someone just connected it: an HDMI or virtual output, or another profile of the sound card, comes by itself
    function isPluggedIn(node): bool { return /^(bluez_output|alsa_output\.usb-)/.test(node?.name ?? "") }
    // one that came while the shell ran and is still not in use a moment later, when what picks the default has settled
    signal outputWaiting(string name, string label)
    property var _seenSinks: null
    function newOutputs(seen, sinks, current): var {
        return seen ? sinks.filter(n => seen.indexOf(n.name) < 0 && root.isPluggedIn(n) && n !== current) : []
    }
    function _noteSinks(): void {
        const fresh = root.newOutputs(root._seenSinks, root.sinks, root.sink)
        // PipeWire restarting takes them all away: what comes back is the next baseline
        root._seenSinks = root.sinkCount > 0 ? root.sinks.map(n => n.name) : null
        if (fresh.length > 0 && !root.profileSwitching) root.outputWaiting(fresh[0].name, root.sinkLabel(fresh[0]))
    }
    onSinksChanged: _sinkSettle.restart()
    Timer { id: _sinkSettle; interval: 1500; onTriggered: root._noteSinks() }

    // what a list offers and the keys step through: not a port with nothing in it, unless it is the one in use
    readonly property var liveSinks: root.sinks.filter(n => n === root.sink || !AudioPorts.dead[n.name])
    readonly property var liveSources: root.sources.filter(n => n === root.source || !AudioPorts.dead[n.name])

    function cycleSink(): string {
        if (root.profileSwitching) return ""
        const list = root.liveSinks
        if (list.length < 2) return ""
        const i = list.indexOf(root.sink)
        const next = list[(i + 1) % list.length]
        root.setSink(next)
        return root.sinkLabel(next)
    }

    function cycleSource(): string {
        if (root.profileSwitching) return ""
        const list = root.liveSources
        if (list.length < 2) return ""
        const i = list.indexOf(root.source)
        const next = list[(i + 1) % list.length]
        root.setSource(next)
        return root.sinkLabel(next)
    }

    // the output an app plays on: the sink its stream is linked to, the default until that link shows
    function streamSink(stream, links): var {
        const all = links || root._linkGroups
        for (let i = 0; i < all.length; i++) {
            const l = all[i]
            if (l && l.source === stream && l.target && l.target.isSink && !l.target.isStream) return l.target
        }
        return root.sink
    }
    readonly property bool canRoute: root.liveSinks.length > 1 && SystemTools.has("pw-metadata")
    // wireplumber moves the stream and remembers the output for that app, by the sink's serial (a name moves it once);
    // the default output clears the choice, so the app follows the default again
    function routeCommand(streamId: int, sink, defaultSink): var {
        const serial = String((sink ? sink.properties || {} : {})["object.serial"] ?? "")
        if (!sink || streamId < 0) return []
        if (sink === defaultSink || !/^[0-9]+$/.test(serial)) return ["pw-metadata", "-d", String(streamId), "target.object"]
        return ["pw-metadata", String(streamId), "target.object", serial]
    }
    function moveStream(stream, sink): void {
        const argv = stream ? root.routeCommand(stream.id, sink, root.sink) : []
        if (argv.length > 0) Quickshell.execDetached(argv)
    }

    function openSoundSettings(): bool {
        const argv = Settings.soundSettingsCommand
        if (argv.length === 0) return false
        Compositor.launch(argv)
        return true
    }
    readonly property bool hasSoundSettings: Settings.soundSettingsCommand.length > 0
    readonly property string soundSettingsName: root.hasSoundSettings
        ? String(Settings.soundSettingsCommand[0]) : ""

    // a headset an app's microphone moved onto hands-free keeps its name and drops to call quality; the suffix is what makes the osd say so
    function sinkLabel(node, peers): string {
        if (!node) return ""
        const name = SafeText.singleLineText(root._cardLabel(node, peers ?? (node.isSink ? root.sinks : root.sources))
            || node.nickname || node.name || (node.isSink ? "Output" : "Input"), 256)
        const profile = String((node.properties || {})["api.bluez5.profile"] || "")
        return node.isSink && profile.indexOf("headset") === 0 ? name + " · Call mode" : name
    }

    // ALSA names a node card + profile ("… Analog Stereo"), which truncates in the menu; the card
    // alone is enough unless another node of the same card is in the list beside it. Then what sets them apart
    // leads, as GNOME writes it: in card order every row of an Intel laptop's outputs cut to the same
    // "Tiger Lake-LP Smart Sound Technology Audio Con…" before reaching Speaker or HDMI 3
    function _cardLabel(node, peers): string {
        const desc = String(node.description || "")
        const profile = String((node.properties || {})["device.profile.description"] || "")
        // from 0.5.18 WirePlumber writes more behind the profile: "… HDMI / DisplayPort 3 Output [DELL U2723QE] (Stereo)"
        const at = profile.length > 0 ? desc.lastIndexOf(" " + profile) : -1
        const monitor = AudioPorts.monitors[node.name] || (at > 0 ? /^ \[(.+)\]/.exec(desc.slice(at + 1 + profile.length))?.[1] : "")
        if (monitor) return monitor
        if (at <= 0) return desc
        const card = desc.slice(0, at)
        for (const p of peers || [])
            if (p && p !== node && String(p.description || "").startsWith(card)) return profile + " · " + card
        return card
    }

    // a stream is named for the app behind it; its own description is the track or pipeline
    function streamLabel(node): string {
        if (!node) return ""
        const props = node.properties || ({})
        const app = props["application.name"] || props["media.name"] || ""
        return SafeText.singleLineText(
            app || node.description || node.nickname || node.name || "App", 256)
    }

    // the names a player and its sound can share: spotify, vlc, firefox. Browsers and packages dress them up
    // (org.mpris.MediaPlayer2.firefox.instance_1_42, firefox-bin, org.videolan.VLC, .spotify-wrapped)
    function plainNames(values): var {
        return values.map(v => String(v ?? "").toLowerCase().replace(/^org\.mpris\.mediaplayer2\.([^.]+).*$/, "$1")
            .replace(/\.desktop$/, "").replace(/^.*[./](?=[^./]{3,}$)/, "").replace(/^\.|-(bin|wrapped|stable)$/g, "")).filter(v => v.length > 1)
    }
    // every stream of the player's app, a browser's other tabs with it: nothing says which one a tab's player is
    function playerStreams(player, streams): var {
        const names = player ? root.plainNames([player.dbusName, player.desktopEntry, player.identity]) : []
        return names.length === 0 ? [] : streams.filter(n => {
            const p = n && n.properties || {}
            return root.plainNames([p["application.process.binary"], p["application.name"], p["application.id"],
                p["pipewire.access.portal.app_id"]]).some(name => names.indexOf(name) >= 0)
        })
    }

    // DesktopEntries answers null until its first scan lands; reading this reruns a lookup then
    property int _entriesRevision: 0
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { root._entriesRevision++ }
    }

    // the app's own icon: its icon name if it sends one, else the name it plays under, else its binary
    function streamIcon(node): string {
        void root._entriesRevision
        if (!node) return ""
        const props = node.properties || ({})
        for (const key of ["application.icon-name", "application.name", "application.process.binary"]) {
            const id = String(props[key] || "")
            const icon = id.length > 0 ? (IconResolver.appMeta(id)?.icon ?? "") : ""
            if (icon.length > 0) return icon
        }
        return ""
    }

    function bumpBy(delta: real): void { if (!root.profileSwitching) root._out.bumpBy(delta) }
    function setVolume(v: real): void  { if (!root.profileSwitching) root._out.setVolume(v) }
    function toggleMute(): void        { if (!root.profileSwitching) root._out.toggleMute() }

    function micBumpBy(delta: real): void { if (!root.profileSwitching) root._in.bumpBy(delta) }
    function setMicVolume(v: real): void  { if (!root.profileSwitching) root._in.setVolume(v) }
    function toggleMicMute(): void        { if (!root.profileSwitching) root._in.toggleMute() }

    function _ipcSetVolume(percent: int, microphone: bool): string {
        if (percent < 0 || percent > 100) return "error: volume must be between 0 and 100"
        if (root.profileSwitching) return "error: audio device is changing"
        const control = microphone ? root._in : root._out
        if (!control.ready) return microphone ? "error: no audio input available" : "error: no audio output available"
        control.setVolume(percent / 100)
        if (microphone) root._answerMic(root.micMuted)
        else OsdBarState.showVolume()
        return Math.round(control.effectiveVolume * 100) + "%"
    }

    function _ipcStepVolume(direction: int, microphone: bool): string {
        if (root.profileSwitching) return "error: audio device is changing"
        const control = microphone ? root._in : root._out
        if (!control.ready) return microphone ? "error: no audio input available" : "error: no audio output available"
        control.bumpBy(direction * root.stepPct)
        if (microphone) root._answerMic(root.micMuted)
        else OsdBarState.showVolume()
        return Math.round(control.effectiveVolume * 100) + "%"
    }

    function _ipcToggleMute(microphone: bool): string {
        if (root.profileSwitching) return "error: audio device is changing"
        const control = microphone ? root._in : root._out
        if (!control.ready) return microphone ? "error: no audio input available" : "error: no audio output available"
        const muted = microphone ? root.toggleRecordedMics() : !control.muted
        if (microphone) root._answerMic(muted)
        else {
            control.toggleMute()
            OsdBarState.showVolume()
        }
        return muted ? "muted" : "unmuted"
    }

    function _ipcCycleDevice(microphone: bool): string {
        if (root.profileSwitching) return "error: audio device is changing"
        const devices = microphone ? root.liveSources : root.liveSinks
        if (devices.length === 0) return microphone ? "error: no audio input available" : "error: no audio output available"
        if (devices.length < 2) return microphone ? "error: only one audio input available" : "error: only one audio output available"
        // defaults change asynchronously; return the device requested by this call
        return microphone ? root.cycleSource() : root.cycleSink()
    }

    readonly property IpcHandler _ipc: IpcHandler {
        target: "audio"

        function setVolume(percent: int): string { return root._ipcSetVolume(percent, false) }
        function volumeUp(): string { return root._ipcStepVolume(1, false) }
        function volumeDown(): string { return root._ipcStepVolume(-1, false) }
        function toggleMute(): string { return root._ipcToggleMute(false) }
        function cycleOutput(): string { return root._ipcCycleDevice(false) }

        function setMicVolume(percent: int): string { return root._ipcSetVolume(percent, true) }
        function micUp(): string { return root._ipcStepVolume(1, true) }
        function micDown(): string { return root._ipcStepVolume(-1, true) }
        function toggleMicMute(): string { return root._ipcToggleMute(true) }
        function cycleInput(): string { return root._ipcCycleDevice(true) }

        function status(): string {
            return JSON.stringify({
                output: { ready: root.ready, name: root.sinkName,
                    volume: Math.round((root._profilePresentation ? root._profilePresentation.effectiveVolume : root._out.effectiveVolume) * 100), muted: root.muted },
                input: { ready: root.micReady, name: root.sourceName,
                    volume: Math.round((root._profilePresentation ? root._profilePresentation.micEffectiveVolume : root._in.effectiveVolume) * 100), muted: root.micMuted }
            })
        }
    }
}
