#!/usr/bin/env bash
# Audio against a real PipeWire and WirePlumber, private and with no hardware: null sinks only, with its own
# runtime dir, state and bus, so the user's audio is never touched. Volume and mute reach the OSD, a default
# device replaced under its own name stays usable, a lost device claims no mute, and the daemons can restart.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/dev/probe-lib.sh"
for tool in qs pipewire wireplumber wpctl pw-cli pw-record dbus-run-session setsid; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        if [ "${SILERE_REQUIRE_TOOLS:-0}" = 1 ]; then
            printf 'FAIL: the audio test needs %s\n' "$tool" >&2
            exit 1
        fi
        printf 'SKIP: the audio test needs %s\n' "$tool"
        exit 0
    fi
done
_probe_private_bus "$@"
_probe_require_qs

scratch="$(mktemp -d "${TMPDIR:-/tmp}/silere-audio.XXXXXX")"
pw_pid=""; wp_pid=""; probe_pid=""
stop_daemons() {
    _probe_stop "$wp_pid"; wp_pid=""
    _probe_stop "$pw_pid"; pw_pid=""
    rm -f "$scratch"/run/pipewire-0*
}
cleanup() {
    _probe_stop "$probe_pid"
    stop_daemons
    rm -rf "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir -p "$scratch"/run "$scratch"/state "$scratch"/data "$scratch"/cache \
    "$scratch"/config/wireplumber/wireplumber.conf.d "$scratch"/config/silere-shell "$scratch"/project
chmod 0700 "$scratch/run"
printf '{"__version":1}\n' > "$scratch/config/silere-shell/settings.json"
cat > "$scratch/pipewire.conf" <<'EOF'
context.properties = { core.daemon = true, core.name = pipewire-0, default.clock.rate = 48000, support.dbus = false }
context.spa-libs = { audiotestsrc = audiotestsrc/libspa-audiotestsrc, audio.convert.* = audioconvert/libspa-audioconvert, support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-metadata }
  { name = libpipewire-module-spa-node-factory }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-client-device }
  { name = libpipewire-module-adapter }
  { name = libpipewire-module-link-factory }
  { name = libpipewire-module-access, args = { } }
]
context.objects = [
  { factory = spa-node-factory, args = { factory.name = support.node.driver, node.name = Dummy-Driver, node.group = pipewire.dummy, priority.driver = 20000 } }
]
EOF
cat > "$scratch/config/wireplumber/wireplumber.conf.d/90-no-hardware.conf" <<'EOF'
wireplumber.profiles = { main = {
  monitor.alsa = disabled, monitor.alsa-midi = disabled, monitor.bluez = disabled, monitor.bluez-midi = disabled,
  monitor.libcamera = disabled, monitor.v4l2 = disabled, support.reserve-device = disabled,
  support.portal-permissionstore = disabled, support.logind = disabled
} }
EOF
export XDG_RUNTIME_DIR="$scratch/run" PIPEWIRE_RUNTIME_DIR="$scratch/run" XDG_CONFIG_HOME="$scratch/config" \
    XDG_STATE_HOME="$scratch/state" XDG_DATA_HOME="$scratch/data" XDG_CACHE_HOME="$scratch/cache" \
    QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen QS_PIPEWIRE_IMMEDIATE_RECONNECT=1
unset PIPEWIRE_REMOTE WAYLAND_DISPLAY

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    [ ! -f "$scratch/probe.log" ] || tail -n 12 "$scratch/probe.log" >&2
    # whether WirePlumber never chose a default or the shell missed the one it chose
    if [ -n "$pw_pid" ]; then
        printf -- '--- the session manager says:\n' >&2
        timeout 2 pw-metadata -n default 2>&1 | grep -F 'default.' >&2 || true
        timeout 2 wpctl status 2>&1 | sed -n '/Sinks:/,/Filters:/{p;/Filters:/q}' >&2 || true
    fi
    exit 1
}
start_daemons() {
    local _ ready=0
    pipewire -c "$scratch/pipewire.conf" > "$scratch/pipewire.log" 2>&1 &
    pw_pid=$!
    # WirePlumber exits if PipeWire cannot accept its connection yet.
    # A client of a daemon still starting can wait forever, hence each deadline.
    for _ in $(seq 1 50); do
        if timeout 2 pw-cli info 0 > /dev/null 2>&1; then
            ready=1
            break
        fi
        kill -0 "$pw_pid" 2>/dev/null || break
        sleep 0.2
    done
    if [ "$ready" != 1 ]; then
        tail -n 5 "$scratch/pipewire.log" >&2
        fail "the private PipeWire did not start"
    fi
    wireplumber > "$scratch/wireplumber.log" 2>&1 &
    wp_pid=$!
    # wpctl status also succeeds without a session manager. Defaults need its metadata.
    for _ in $(seq 1 50); do
        if timeout 2 pw-cli ls Metadata 2>/dev/null | grep -F 'metadata.name = "default"' > /dev/null; then
            return 0
        fi
        kill -0 "$wp_pid" 2>/dev/null || break
        sleep 0.2
    done
    tail -n 5 "$scratch/wireplumber.log" >&2
    fail "the private WirePlumber did not provide default-device metadata"
}
add_node() { # $1 = name, $2 = media class
    local factory=support.null-audio-sink
    # as a microphone the null sink cannot start, and an app recording it records nothing
    [ "$2" != Audio/Source ] || factory=audiotestsrc
    timeout 4 pw-cli create-node adapter "{ factory.name=$factory node.name=$1 node.description=$1 media.class=$2 object.linger=true audio.position=[FL,FR] monitor.channel-volumes=true }" > /dev/null
}
node_ids() { # $1 = name
    timeout 4 pw-cli ls Node 2>/dev/null | awk -v want="node.name = \"$1\"" '/^[[:space:]]*id /{ id = $2 + 0 } index($0, want) { print id }'
}
wait_node() { # $1 = name; ids are the session manager's to see before wpctl can use them
    for _ in $(seq 1 30); do
        id="$(node_ids "$1" | tail -n 1)"
        [ -n "$id" ] && timeout 2 wpctl inspect "$id" > /dev/null 2>&1 && return 0
        sleep 0.1
    done
    fail "node $1 did not appear"
}
# quickshell#1301, as a Bluetooth transport reconnecting does it: the new node is seen while the old one still exists
replace_node() { # $1 = name, $2 = media class
    local old
    old="$(node_ids "$1" | tail -n 1)"
    add_node "$1" "$2"
    timeout 4 pw-cli destroy "$old" > /dev/null 2>&1
    for _ in $(seq 1 30); do
        [ "$(node_ids "$1" | wc -l)" = 1 ] && return 0
        sleep 0.1
    done
    fail "the old $1 did not go away"
}
set_default() { # $1 = name
    # WirePlumber can still refuse a node it has only just started to track, more often under load
    local _ err=""
    for _ in $(seq 1 20); do
        wait_node "$1"
        err="$(timeout 4 wpctl set-default "$id" 2>&1)" && return 0
        sleep 0.2
    done
    tail -n 5 "$scratch/wireplumber.log" >&2
    fail "$1 could not be made the default: ${err:-wpctl timed out}"
}
set_volume() { # $1 = name, $2 = linear volume
    wait_node "$1"
    timeout 4 wpctl set-volume "$id" "$2"
}
start_probe() {
    : > "$scratch/probe.log"
    qs -p "$scratch/project/probe-audio.qml" --no-color > "$scratch/probe.log" 2>&1 &
    probe_pid=$!
    for _ in $(seq 1 100); do
        grep -q 'target probe' < <(timeout 2 qs ipc -p "$scratch/project/probe-audio.qml" show 2>/dev/null) && return 0
        kill -0 "$probe_pid" 2>/dev/null || fail "the shell's services did not start"
        sleep 0.1
    done
    fail "the shell's services did not answer"
}
state() { timeout 5 qs ipc -p "$scratch/project/probe-audio.qml" call probe state 2>/dev/null; }
checks=0
expect() { # $1 = what the step proves, $2 = extended regex the state has to reach
    local seen=""
    for _ in $(seq 1 60); do
        seen="$(state || true)"
        [[ "$seen" =~ $2 ]] && { checks=$((checks + 1)); return 0; }
        sleep 0.1
    done
    fail "$1: wanted '$2', state is '$seen'"
}

# for what must never show, not even briefly: the OSD would time out and pass an expect
stays() { # $1 = what the step proves, $2 = extended regex every reading has to match
    local seen=""
    for _ in $(seq 1 15); do
        seen="$(state || true)"
        [[ "$seen" =~ $2 ]] || fail "$1: wanted '$2', state is '$seen'"
        sleep 0.1
    done
    checks=$((checks + 1))
}

_probe_project "$ROOT" "$ROOT/dev/probe-audio.qml" "$scratch/project"
start_daemons
add_node lab-a Audio/Sink; add_node lab-b Audio/Sink; add_node lab-mic Audio/Source
set_default lab-a; set_default lab-mic; set_volume lab-a 0.5
start_probe
expect "the default devices are found" 'ready=1 sink=lab-a source=lab-mic vol=50 muted=0'
# the OSD arms itself shortly after start, and a change before that shows nothing
sleep 1

set_volume lab-a 0.33
expect "a volume change reaches the OSD" 'vol=33 muted=0 osd=33%'
wait_node lab-a; timeout 4 wpctl set-mute "$id" 1
expect "a mute reaches the OSD" 'vol=0 muted=1 osd=Muted'
timeout 4 wpctl set-mute "$id" 0
expect "an unmute reaches the OSD" 'vol=33 muted=0 osd=33%'
set_volume lab-a 0
expect "volume 0 reads as 0%, not as muted" 'vol=0 muted=0 osd=0%'
set_volume lab-a 0.33
expect "the level comes back from 0%" 'vol=33 muted=0 osd=33%'
taps() { timeout 5 qs ipc -p "$scratch/project/probe-audio.qml" call probe volumeTaps "$1" >/dev/null 2>&1; }
taps 1
expect "a click on the volume pill mutes the output" 'vol=0 muted=1'
taps 1
expect "another click unmutes it" 'vol=33 muted=0'
taps 2
stays "a double click mutes and unmutes, leaving it as it was" 'vol=33 muted=0'
wait_node lab-b; timeout 4 wpctl set-mute "$id" 1
set_default lab-b
expect "a muted new default shows its name and mute state" 'sink=lab-b .*vol=0 muted=1 osd=lab-b · Muted'
timeout 4 wpctl set-mute "$id" 0
expect "unmuting a new default retains its name" 'sink=lab-b .*muted=0 osd=lab-b · [0-9]+%'
set_default lab-a
expect "the old default comes back" 'sink=lab-a .*vol=33 '

replace_node lab-a Audio/Sink
expect "a default output replaced under its name stays the output" 'sink=lab-a '
set_volume lab-a 0.61
expect "the replacement is the live node" 'vol=61 muted=0 osd=.*61%'
replace_node lab-mic Audio/Source
expect "a default input replaced under its name stays the input" 'source=lab-mic '
# an output or a microphone boosted in another mixer keeps its boost; the shell's own controls stop at 100%
level_of() { wait_node "$1"; timeout 4 wpctl get-volume "$id" 2>/dev/null; }
set_volume lab-mic 1.5; set_volume lab-a 1.5
expect "an output boosted elsewhere reads as full, and the display tells by how much" 'sink=lab-a .*vol=100 muted=0 osd=.*150%'
[[ "$(level_of lab-a)" == "Volume: 1.50"* ]] || fail "an output boosted elsewhere was pulled back: $(level_of lab-a)"
[[ "$(level_of lab-mic)" == "Volume: 1.50"* ]] || fail "a microphone boosted elsewhere was pulled back: $(level_of lab-mic)"
checks=$((checks + 2))
set_volume lab-mic 1.0; set_volume lab-a 0.61

# pavucontrol's level meters reach PipeWire as monitor streams; only a recording is an app listening
pw-record --target lab-mic -P '{ node.name = lab-meter stream.monitor = true }' "$scratch/meter.wav" > /dev/null 2>&1 &
meter_pid=$!
wait_node lab-meter
stays "a mixer's level meter on the microphone is not an app listening" 'mic=0$'
pw-record --target lab-mic -P '{ node.name = lab-recorder }' "$scratch/recording.wav" > /dev/null 2>&1 &
recorder_pid=$!
expect "a recording app lights the microphone" 'mic=1$'
_probe_stop "$recorder_pid"; _probe_stop "$meter_pid"
expect "the microphone goes quiet when the recording stops" 'mic=0$'
# a game that lists the microphones opens them paused, as this one never runs the microphone by itself
pw-record --target lab-mic -P '{ node.name = lab-paused node.passive = true }' "$scratch/paused.wav" > /dev/null 2>&1 &
paused_pid=$!
wait_node lab-paused
stays "an app that only looks at the microphone is not listening" 'mic=0$'
_probe_stop "$paused_pid"

# a call on a headset's microphone while another one is the default: the mute has to reach the one the call uses
mic_mute() { timeout 5 qs ipc -p "$scratch/project/probe-audio.qml" call probe micMute | tail -n 1; }
muted_in() { [[ "$(level_of "$1")" == *MUTED* ]]; }
add_node lab-headset Audio/Source
wait_node lab-headset
pw-record --target lab-headset -P '{ node.name = lab-call }' "$scratch/call.wav" > /dev/null 2>&1 &
call_pid=$!
expect "a call on another microphone is an app listening" 'mic=1$'
said="$(mic_mute)"
expect "the mute shows" 'osd=Microphone · Muted'
[[ "$said" = muted ]] && muted_in lab-headset && ! muted_in lab-mic \
    || fail "muting in a call said '$said': headset $(level_of lab-headset), default $(level_of lab-mic)"
said="$(mic_mute)"
[[ "$said" = unmuted ]] && ! muted_in lab-headset || fail "unmuting in a call said '$said': $(level_of lab-headset)"
wait_node lab-mic; timeout 4 wpctl set-mute "$id" 1
expect "the default's own mute names the microphone the call goes on hearing" 'osd=Microphone · On · lab-headset'
timeout 4 wpctl set-mute "$id" 0
_probe_stop "$call_pid"
expect "the call ends" 'mic=0$'
# EasyEffects hands an app its own node, which has no mute Silere can reach; the microphone behind it does
add_node lab-effects Audio/Source/Virtual
wait_node lab-effects
pw-record --target lab-effects -P '{ node.name = lab-call }' "$scratch/call.wav" > /dev/null 2>&1 &
call_pid=$!
expect "a call through an effects program is an app listening" 'mic=1$'
said="$(mic_mute)"
[[ "$said" = muted ]] && muted_in lab-mic || fail "muting a call behind an effects program said '$said': default $(level_of lab-mic)"
said="$(mic_mute)"
[[ "$said" = unmuted ]] && ! muted_in lab-mic || fail "unmuting it said '$said': default $(level_of lab-mic)"
_probe_stop "$call_pid"
expect "that call ends too" 'mic=0$'
checks=$((checks + 4))

expect "the OSD times out" 'osd=none'
set_volume lab-a 1.0
expect "the level goes to full" 'vol=100 muted=0 osd=.*100%'
expect "the OSD times out at full" 'osd=none'
said="$(timeout 5 qs ipc -p "$scratch/project/probe-audio.qml" call probe volumeKey 1 2>&1 | tail -n 1)" || true
[[ "$said" = "100%" ]] || fail "a volume key at full said '$said'"
expect "a volume key at full still shows the level" 'vol=100 muted=0 osd=.*100%'
expect "and that times out too" 'osd=none'
# the spare goes first: losing the default with a spare around is a device change, and rightly named on the OSD
while read -r gone; do timeout 4 pw-cli destroy "$gone" > /dev/null 2>&1; sleep 0.2; done < <(node_ids lab-b; node_ids lab-a)
stays "a lost output claims no mute" 'muted=0 osd=none'
expect "a lost output is gone" 'sink=none source=lab-mic vol=none'
add_node lab-a Audio/Sink
set_default lab-a
expect "an output that returns is picked up" 'sink=lab-a '
stays "an output coming back is not a volume change" 'osd=none'
tab="$(timeout 5 qs ipc -p "$scratch/project/probe-audio.qml" call probe volumeTab | tail -n 1)"
[[ "$tab" = output ]] || fail "the volume dropdown should show the only output before Input, got '$tab'"
checks=$((checks + 1))

_probe_stop "$wp_pid"; wp_pid=""
sleep 0.5
expect "the output stays usable while the session manager is away" 'sink=lab-a .*vol=[0-9]+ '
wireplumber > "$scratch/wireplumber.log" 2>&1 &
wp_pid=$!
expect "the session manager comes back" 'ready=1 sink=lab-a '

expect "the OSD times out" 'osd=none'
stop_daemons
stays "losing PipeWire claims no mute" 'muted=0 osd=none'
expect "PipeWire is gone, and the last output with it" 'ready=0 sink=none source=none vol=none .*heard=none'
start_daemons
add_node lab-a Audio/Sink
set_default lab-a
expect "PipeWire comes back" 'ready=1 sink=lab-a '
stays "PipeWire coming back is not a volume change" 'osd=none'
set_volume lab-a 0.72
expect "volume works after PipeWire comes back" 'vol=72 muted=0 osd=.*72%'

_probe_stop "$probe_pid"; probe_pid=""
stop_daemons
start_probe
expect "no PipeWire at start is not an error" 'ready=0 sink=none'
start_daemons
add_node lab-a Audio/Sink
set_default lab-a
expect "PipeWire arriving after the shell is picked up" 'ready=1 sink=lab-a '
stays "PipeWire arriving after the shell shows no OSD, as at a slow login" 'osd=none'

[ -z "$(ls -A "$XDG_CACHE_HOME/quickshell/crashes" 2>/dev/null)" ] || fail "the shell crashed"
errors="$(_probe_errors "$scratch/probe.log")"
[ -z "$errors" ] || { printf '%s\n' "$errors" >&2; fail "script errors"; }
printf 'audio passed (%s checks)\n' "$checks"
