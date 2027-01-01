# Scripting

[All docs](README.md) · [Everyday use](usage.md) · [Companions](companions.md)

Control a running shell from a terminal, a compositor keybind or a script:

```bash
silere menu                  # open or close the menu
silere toggle dnd            # Do Not Disturb on or off
silere volume 40             # output volume to 40%
silere set osdTimeout 3000   # change a setting
```

| command | does |
|---|---|
| `silere menu [page]` | opens or closes the menu; `home`, `settings`, `notifications` or `playing` opens it on that tab, `power` on the power list with Lock selected, and any other word on that [Settings page](#settings-page-names) |
| `silere calendar`, `silere quick`, `silere tray` | open or close the calendar, quick actions, or the first tray app's menu |
| `silere toggle <name>` | flips `dnd`, `wifi`, `bluetooth`, `airplane`, `night-light`, `keep-awake`, `presentation`, `power-mode` (to the next profile) or `bar`, or any true/false setting; alone, it lists the names |
| `silere volume [up\|down\|mute\|next\|0-100]` | steps, mutes or sets the output volume, or moves to the next output; alone, it prints the level |
| `silere mic [up\|down\|mute\|next\|0-100]` | the same for the microphone |
| `silere brightness [up\|down\|1-100]` | moves the backlight and every monitor External brightness reaches together, as the bar's wheel does; alone, it prints the level |
| `silere dismiss [all]` | dismisses the newest notification popup, or every one |
| `silere lock [sleep]` | locks with the locker the menu's power list uses, for a keybind; `sleep` suspends only once the session confirms the lock, as Lock & sleep does |
| `silere media <play-pause\|pause\|next\|previous>` | plays or skips on the player the bar and Now Playing show, which a `playerctl` bind may not pick, or pauses every player with `pause`; a pause from here keeps the track on the bar, as its own button does |
| `silere osd <glyph> <text> [0-100]` | shows your own message in the OSD: with a level it draws the bar volume uses, without one it stays up as long as a battery alert. Nothing shows while the OSD is off or the session is idle |
| `silere indicator set <name> <glyph> [text]` | shows your own mark, one character, in the bar until `silere indicator clear <name>` or a restart; a script pushes it, nothing polls. Up to six, named in lowercase letters, digits and dashes. `--warn` draws the glyph in the warning colour, `--for <seconds>` takes the mark down by itself after that long, and `--progress <0-100>` fills a ring round the glyph. [An example](#a-mark-in-the-bar) |
| `silere theme <image>` | takes the accent from a picture and switches to the neutral theme, for a desktop without Matugen; a grey picture changes nothing |
| `silere look [name]` | switches the whole appearance to one of the looks in Settings › Theme; alone, it lists them. `silere look save [name]` keeps how Silere looks now, and `silere look remove <name>` drops a saved one. [An example](#a-look-for-the-battery) |
| `silere get <key>`, `silere set <key> <value>` | reads or writes a setting; `on` and `off` work for true/false. A value that cannot be saved yet, or at all, still applies, and the command fails saying why. A quick action's name (`wifi`, `keep-awake`, `power-mode`...) reads or sets that instead |
| `silere settings [filter]` | lists settings with the values each takes; `--changed` lists only the ones you changed |
| `silere settings export [file]` | writes the settings you changed, without this computer's displays and devices; see [Moving your settings](#moving-your-settings) |
| `silere settings import <file>` | shows what a file of settings would change; `--apply` makes the change |

`close` after `menu`, `calendar`, `quick` or `tray` only closes, for a keybind that dismisses without opening.
Each command is one of the IPC calls below and prints its answer. The shell must be running; when this copy is
not the one running, such as a checkout beside an installed copy, the commands use the one other Silere that is
running and say so on stderr. With none running they exit 1.

From 2.0, no 2.x release removes or renames a command, an IPC call or a hook on this page, or changes what their
arguments mean; new ones can be added.

## Keybinds on Hyprland

Every `silere` command that reaches the shell starts a Quickshell process, about 150 ms on a 2015 laptop. On
Hyprland the shell also answers global shortcuts, which a bind reaches without starting anything: `silere:menu`,
`silere:quick`, `silere:calendar`, `silere:tray`, `silere:dnd` and `silere:bar`.

```lua
hl.bind("SUPER + slash", hl.dsp.global("silere:menu"), { description = "Open or close the Silere menu" })
hl.bind("SUPER + A", hl.dsp.global("silere:quick"), { description = "Open or close quick actions" })
```

In a `.conf` config the first is `bind = SUPER, slash, global, silere:menu`. Hyprland lists a Lua bind without
its arguments, so the description is how Settings › Keybinds tells which shortcut a bind reaches. Only
the shell `silere run` starts answers them, so a preview or a test copy never takes them over.

The other binds on this page use the script's full path, because the compositor often starts without `~/.local/bin` on
its `PATH`; a systemd unit does too.

Settings › Keybinds also copies these and a few other commands (`silere quick`, `silere calendar`,
`silere toggle dnd`, `silere toggle bar`, `silere dismiss`, opening the newest notification, and a screenshot, a recording and the color
picker once their tools are installed) as a line for your config, Lua or `.conf`, on keys none of your binds hold.
Paste it and save; once Hyprland reloads, the page shows the keys it is on. On niri the page copies the same commands
as lines for your `binds` block, and on Umbriel for `[keybinds]`. It cannot read the binds you have, and neither takes a
key bound twice, so check that the key is free.

## IPC calls

`silere ipc` alone lists every call the shell answers, and `silere ipc <target>` one target's calls. To reach a
checkout directly with Quickshell:

```bash
SILERE_DIR="$HOME/.config/silere-shell"
qs ipc -p "$SILERE_DIR/shell.qml" call menu toggle
qs ipc -p "$SILERE_DIR/shell.qml" show
```

A call that fails answers with a line starting `error:`, so a script can test for it. `silere ipc` and the short
commands print that line to stderr and exit 1, as they do when Quickshell finds no such target or function or
cannot use the arguments.

### Surfaces

| call | opens | short form |
|---|---|---|
| `menu toggle` | the menu | `silere menu` |
| `menu tab <n>` | the menu on `0` Home, `1` Settings, `2` Notifications or `3` Now Playing, while the media widget shows a track | `silere menu home` |
| `menu power` | the menu's power list, with Lock selected; again closes it | `silere menu power` |
| `menu search` | the search, with what it can do listed and its field ready to type in | `silere menu search` |
| `menu settings <name>` | Settings on one page, named as below | `silere menu <name>` |
| `calendar toggle` | the calendar | `silere calendar` |
| `quickActions toggle` | quick actions | `silere quick` |
| `tray toggle` | the first tray app's menu, on its first entry; Left and Right move to the other apps' menus | `silere tray` |

`menu`, `calendar`, `quickActions` and `tray` each take `close` as well as `toggle`. `screenshot flash` opens
nothing: it lets a screenshot tool trigger the underline's flash without the folder watcher.

### Quick actions

Everything on the quick actions panel also answers on its own, so a keybind can flip one without the panel. The
on-screen display says what it did, or why it could not; setting one (`silere set wifi off`) or hiding the bar shows
nothing.
`silere toggle <name>` reaches each by its plain name, and `silere get <name>` and `silere set <name> on` read or
set one without flipping it (`silere set keep-awake on`, `silere set power-mode performance`). `dnd` there stays the
Do Not Disturb setting, which takes `on` and `off` too.

Use `silere set keep-awake 30m` or `silere set keep-awake 2h` to keep the screen awake for a set duration.
A new duration replaces the current deadline. `silere set keep-awake on` keeps the screen awake until you
turn it off or restart the shell. `silere set keep-awake off` ends either kind of hold.

| call | does |
|---|---|
| `quickActions dnd` | turns Do Not Disturb on or off |
| `quickActions presentation` | toggles Presentation Mode for this session; it hides popups and keeps the screen awake |
| `quickActions setPresentation <true/false>` | sets Presentation Mode without toggling |
| `quickActions keepAwake` | holds off idle dimming, locking and sleep until called again or the shell restarts |
| `quickActions nightLight` | turns Night Light on or off |
| `quickActions powerMode` | steps to the next power profile |
| `quickActions wifi` | turns Wi-Fi on or off |
| `quickActions bluetooth` | turns Bluetooth on or off |
| `quickActions airplane` | drops both radios, then restores the ones that were on |
| `quickActions bar` | hides the bar on every screen and gives windows its room, or brings it back; a restart does too |
| `quickActions get <name>` | prints `on` or `off` (for `powerMode`, the profile) without changing anything |
| `quickActions set <name> <value>` | sets one to `on` or `off`. `keepAwake` also takes a duration such as `30m`. `powerMode` takes a profile name |

Each prints the state it left behind, or why it could not act: no Bluetooth adapter or a stopped bluetooth.service,
a Wi-Fi radio blocked in hardware, or no night light tool. `powerMode` prints the profile it asked for, since the daemon answers later.

### Capture

| call | does |
|---|---|
| `capture screenshot` | picks with slurp what to shoot (click a screen, or on Hyprland a window, or drag a region), saves it with grim and copies it to the clipboard when `wl-copy` is installed |
| `capture record` | picks the same way and records it with wf-recorder; called again, stops and saves it |
| `capture recordsound` | the same, with the sound that plays (not the microphone) |
| `capture pick` | picks a color on screen with hyprpicker and copies it |
| `capture text` | picks the same way as a screenshot and copies the words there, read by tesseract; nothing is saved |

Each answers `error:` when its tool is missing.

### Audio

These control the default output and microphone, even with their widgets hidden.

```bash
silere volume up      # silere ipc audio volumeUp
silere volume mute    # silere ipc audio toggleMute
silere volume next    # silere ipc audio cycleOutput
silere volume 40      # silere ipc audio setVolume 40
silere mic mute       # silere ipc audio toggleMicMute
silere mic next       # silere ipc audio cycleInput
silere volume         # the output level, such as 40% or 40% (muted)
```

Bind your volume keys to these rather than to `wpctl`. At 0% or 100% `wpctl` changes nothing, so Silere cannot tell that
the key was pressed; `silere volume up` shows the level all the same. In Hyprland:
`hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere volume up"))`.

| call | does |
|---|---|
| `volumeUp` / `volumeDown` | moves output volume to the next 5% step |
| `setVolume <percent>` | requests an output level from 0 to 100 |
| `toggleMute` | mutes or unmutes the output |
| `cycleOutput` | requests the next output device |
| `micUp` / `micDown`, `setMicVolume <percent>`, `toggleMicMute`, `cycleInput` | the same for the microphone |
| `status` | prints JSON with `output` and `input` objects: `ready`, `name`, `volume`, `muted` |

Raising a muted level unmutes it, lowering it keeps it muted, and setting a positive level unmutes. `status`
reports the level before mute as a whole percentage, so a muted device can have a nonzero `volume`. Actions
return the requested percentage, mute state or device name. A missing device or a percentage outside 0 to 100
returns an `error:` reply. During a headset mode change, changes return `error: audio device is changing`
rather than landing on a temporary fallback device.

### Notifications

These act on the popups on screen, as `dunstctl` and `makoctl` do. Each card leaves as its close button or a
click would make it leave, and counts as dismissed by you.

| call | does | short form |
|---|---|---|
| `notifications dismiss` | dismisses the newest popup | `silere dismiss` |
| `notifications dismissAll` | dismisses every popup; history keeps them | `silere dismiss all` |
| `notifications invoke` | acts on the newest popup as a click would: its default action, or the window it came from | |
| `notifications status` | prints JSON with `shown`, `missed`, `dnd`, `silenced` and `newest`, the id of the card `dismiss` and `invoke` act on (0 with none up) | |

With no popup on screen the first three reply `no notification on screen`. In Hyprland:
`hl.bind("SUPER + SHIFT + N", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere dismiss"))`.

### Brightness

The backlight and each monitor under Settings › Devices › External brightness move together, in the bar
wheel's 5% steps, and never below 1%. A desktop whose monitors answer over DDC/CI gets brightness keys this way, which
`brightnessctl` cannot reach.

| call | does | short form |
|---|---|---|
| `brightness up`, `brightness down` | steps every display, then prints the level | `silere brightness up` |
| `brightness set <1-100>` | sets every display to that level | `silere brightness 40` |
| `brightness status` | prints the backlight's level, or the first monitor's on a desktop | `silere brightness` |

With nothing to control they reply `error:` and say why. In Hyprland:
`hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere brightness up"))`.

### Media

These act on the player the bar shows: the one picked under Now Playing › Players, or the one that last started.

| call | does | short form |
|---|---|---|
| `media playPause` | plays or pauses | `silere media play-pause` |
| `media pause` | pauses every player that plays, as Silere's own Sleep does | `silere media pause` |
| `media next` | skips to the next track | `silere media next` |
| `media previous` | goes back a track | `silere media previous` |

They reply `ok`, `no player`, or why the player refused (`no next track`). For the media keys in Hyprland:
`hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere media play-pause"))`, in place of a `playerctl` bind.

### Settings

`settings` reads and writes any setting the Settings pages expose.

```bash
silere get osdTimeout          # silere ipc settings get osdTimeout
silere set osdTimeout 3000     # silere ipc settings set osdTimeout 3000
silere toggle reduceMotion     # silere ipc settings toggle reduceMotion
silere settings clock          # silere ipc settings list clock
silere settings --changed      # silere ipc settings modified
```

| call | does |
|---|---|
| `get <key>` | prints one value |
| `set <key> <value>` | writes it, and echoes the value that landed |
| `toggle <key>` | flips a true/false setting |
| `list <filter>` | prints each key with its range or the values it takes |
| `modified` | prints only what differs from the defaults |

A rejected write names the values the key accepts, and a true/false setting also takes `on`, `off`, `yes` and
`no`. The `list` filter matches a page name as well as a key, so `list clock` reaches `showSeconds`; through
`silere ipc` the filter is required, and `""` lists every key. `silere set dnd on` and `silere set dnd off`
switch Do Not Disturb without toggling it, and `silere get dnd` reads it. A setting a later release renames keeps
answering `get`, `set` and `toggle` by its old name through 2.x.

### Moving your settings

`silere settings export setup.json` writes the settings you changed from the defaults, and leaves out what belongs to
this computer: its displays and devices, the lock command, and what Silere remembers on its own, such as Do Not
Disturb. Without a file name it prints them. `silere settings import setup.json` shows what would change, setting by
setting, and `--apply` after it makes the change: your preferences become the file's, so a setting the file leaves out
goes back to its default. A file from an older Silere is upgraded the way a settings file is; one with a key or value
this version does not take is refused whole. Before it applies, the import saves what you had and names the command
that puts it back.

| call | does |
|---|---|
| `exportJson` | prints the export as JSON |
| `importPreview <json>` | prints each change an import would make, as `key: now -> then` |
| `importApply <json>` | makes them, and prints how many settings changed |

### Looks

`looks` switches the shell's whole appearance, as Current look in Settings › Theme does.

| call | does |
|---|---|
| `list` | prints the looks, one a line, with `(on)` after the one in use |
| `apply <name>` | switches to it; names match without case, and `previous` is what the last switch replaced |
| `save <name>` | keeps how Silere looks now and prints the name; `""` picks one, a saved name takes the new look |
| `remove <name>` | drops a saved look |

### Settings page names

For `silere menu <name>`, `silere settings <name>` and their `menu settings` and `settings list` calls, use a
page's label as Settings shows it, or its id:

`theme`, `interface`, `surface`, `widgets`, `workspaces`, `clock`, `media`, `popups`, `warnings`, `devices`,
`keybinds`, `updates`

Four ids differ from their labels:

| label | id |
|---|---|
| Bar | `surface` |
| Notifications | `popups` |
| OSD & alerts | `warnings` |
| Overview | `updates` |

Names from before the pages were merged still work: `layout`, `underline`, `spacing` and `separators` open Bar,
`history` opens Notifications, `osd` and `alerts` open OSD & alerts, `indicators` and `show-order` open Widgets, and
`maintenance`, `diagnostics` and `system` open Overview. Names match without case, spaces or
punctuation, so `osd-alerts` works. An unknown one falls back to
`theme`, so an out-of-date keybind still opens Settings. `silere menu notifications` opens the menu's Notifications
tab; the Settings page of that name is `silere menu popups`.

### Diagnostics

`silere doctor --json` prints a versioned report with `runtime`, `availability`, `integration` and `devices`. The
first three are collected even while the shell is stopped. `integration` holds what to check first when Silere
does not start, in fixed words: `notifications` (who holds the notification name: `silere`, `quickshell`, a
known daemon such as `mako`, `other`, `none` or `unknown`), `autostart` (`compositor`, `service` or `none`) and
`conflicts` (known bars and notification daemons running, started by your compositor config, or enabled as a user unit). Live device
state needs a running shell, `qs`, `timeout` and Python 3; otherwise `devices` is `null`.

`silere ipc diagnostics status` prints the live `devices` snapshot directly; its schema version is 1. It holds
counts, state flags, screen size and scale, but no names, addresses, network names or screen serials. Neither
command changes anything.

## Notifications from scripts

A script that reports a changing value can update one card instead of stacking a new one on every run. Tag its
notifications the way dunst, mako and swaync expect:

```bash
notify-send -a volume -h string:x-canonical-private-synchronous:volume -h int:value:40 "Volume" "40%"
```

A new notification replaces the card from the same app with the same tag; `x-dunst-stack-tag` works too, and
`int:value:` adds a progress bar. While popups are held back, history keeps only the latest one.

## A mark in the bar

`silere indicator set` is for a state only your own tools know: a build running, a VPN script, a usage limit. The
script sets the mark when the state starts and clears it when it ends. Give it `--for <seconds>` when the end may
come with nothing running to clear it.

End the command with `--click <program> [args...]` to give the mark an action. Put the mark's other options before
`--click`. Silere passes each argument as given and runs the program on click, within the same limits as a
[hook](#limits). Setting the mark again replaces its action, so include `--click` on each update that should keep it.

```sh
silere indicator set build 󰔟 "Build running" --for 600 --click notify-send "Build is still running"
```

Add `--progress <0-100>` when you know how far along it is, and a ring fills round the glyph, as the system
monitor's rings do. Set the mark again to move it:

```sh
silere indicator set build 󰔟 "Build" --progress 40
```

As an example, Claude Code and Codex both stop for hours once a usage window is spent. These scripts put a mark in
the bar once the five-hour window is half used or the week's is at 80%, saying how much is gone and when it starts
over, with a ring that fills to match, turn it to the warning colour near the end, and let it leave when the window resets. They need `jq`.

One script draws the mark for both tools. Save it as `limit-mark` somewhere on your `PATH` and make it executable:

```sh
#!/bin/sh
# limit-mark <Tool> <5 h used %> <its reset, unix seconds> <week's used %> <its reset>
name=$(printf %s "$1" | tr '[:upper:]' '[:lower:]') now=$(date +%s)
seen="${XDG_RUNTIME_DIR:-/tmp}/limit-mark-$name"
[ "$(cat "$seen" 2>/dev/null)" = "$*" ] && exit 0
echo "$*" > "$seen"
show() {  # <text> <seconds left> <used %> <warn from %>
    silere indicator set "$name" 󰚩 "$1" --for "$2" --progress "$3" $([ "$3" -lt "$4" ] || echo --warn)
}
if [ "${4%.*}" -ge 80 ]; then show "$1 week ${4%.*}%" "$(($5 - now))" "${4%.*}" 95
elif [ "${2%.*}" -ge 50 ]; then show "$1 ${2%.*}% until $(date -d "@$3" +%H:%M)" "$(($3 - now))" "${2%.*}" 90
else silere indicator clear "$name"
fi >/dev/null 2>&1
```

Claude Code hands its status line command the session as JSON on stdin, limits included, each time it redraws
the line. Put this at the top of the status line script you have, or use it as one (`statusLine` in
`~/.claude/settings.json`):

```sh
#!/bin/sh
input=$(cat)
limit-mark Claude $(printf %s "$input" | jq -r '.rate_limits | "\(.five_hour.used_percentage // 0)
    \(.five_hour.resets_at // 0) \(.seven_day.used_percentage // 0) \(.seven_day.resets_at // 0)"')
```

Codex writes its limits to the session's log after each turn, and runs the program that `notify` names in
`~/.codex/config.toml`, such as `notify = ["/home/you/.local/bin/codex-limits"]`:

```sh
#!/bin/sh
last=$(ls -t ~/.codex/sessions/*/*/*/rollout-*.jsonl 2>/dev/null | head -n 1)
[ -n "$last" ] || exit 0
limit-mark Codex $(grep '"rate_limits"' "$last" | tail -n 1 | jq -r '.payload.rate_limits | "\(.primary.used_percent // 0)
    \(.primary.resets_at // 0) \(.secondary.used_percent // 0) \(.secondary.resets_at // 0)"')
```

Both run only while you use the tool, so nothing polls, and the mark follows each turn. A restart of Silere drops its
marks, and `limit-mark` skips a reading it has already shown; a [`started` hook](#hooks) that runs
`rm -f "$XDG_RUNTIME_DIR"/limit-mark-*` has the next reading draw them again.

## Hooks

Silere runs a program of your own when something happens. Put an executable file in
`~/.config/silere-shell/hooks/`, named for the event:

| hook | arguments |
| --- | --- |
| `battery-critical` | percentage |
| `dnd-changed` | `on` or `off` |
| `idle-changed` | `idle` after ten minutes without input (an app holding the screen awake pauses it), `active` on return |
| `media-changed` | `playing`, `paused` or `stopped`, then the title and artist |
| `network-changed` | `connected` or `disconnected`, then the connection's name |
| `notification` | app name, summary, `critical` or `normal` |
| `power-source-changed` | `battery` or `ac`, then the percentage |
| `started` | none: Silere has started or restarted, so a script can set its `silere indicator` marks again; a rescan does not run it |
| `theme-changed` | accent colour, passed when the applied palette settles |
| `update-available` | count |
| `workspace-changed` | workspace number, or the name of a named workspace |

The `-changed` hooks run when that state changes, never for the state Silere finds when it starts or rescans.
`media-changed` runs once for a new track's title and artist together, and `network-changed` also runs on a
switch from one network to another. `update-available` runs when the count rises, and only while
Settings › Overview tracks package updates. `notification` runs only for notifications that show a
popup, not for ones held back by Do Not Disturb, a fullscreen window, a call or turned-off popups.

```bash
mkdir -p ~/.config/silere-shell/hooks
cat > ~/.config/silere-shell/hooks/battery-critical <<'EOF'
#!/bin/sh
notify-send "Battery at $1%"
EOF
chmod +x ~/.config/silere-shell/hooks/battery-critical
```

Hooks are found at startup; `silere ipc hooks rescan` picks up a new one without a restart, and
`silere ipc hooks list` shows which are active. An event with no hook file costs nothing. What a hook prints is
discarded; one that exits with an error is named once in `silere log`. Hook arguments can
carry text from any application on the session bus, so quote them (`"$1"`) and never pass them to `eval`.

### Limits

Hooks run at most 20 times a second and 4 at a time, and one still running after 30 seconds is stopped. A
`notification` hook past the rate cap is dropped; any other event waits and runs once the flood passes. While all
four runners are busy, further events wait too, and repeats of the same event collapse to the latest one. A `battery-critical` crossing still runs during a flood, up to twice a
second. The shell exiting does not stop a running hook by itself; with `timeout` installed, the 30-second limit
still ends it.

## Recipes

Short pieces built from the calls above. Each runs when something happens, so none of them polls.

### A word when a long command ends

A command that ran for half a minute or more names itself on screen as it ends, with a cross if it failed. In
fish, in `~/.config/fish/config.fish`:

```fish
function __silere_done --on-event fish_postexec
    set -l code $status
    test "$CMD_DURATION" -ge 30000; or return
    set -l name (string split -m 1 ' ' -- $argv[1])[1]
    if test $code -eq 0
        silere osd 󰄬 "$name finished" >/dev/null
    else
        silere osd 󰅖 "$name failed" >/dev/null
    end
end
```

In zsh, in `~/.zshrc`:

```zsh
__silere_start() { __silere_at=$SECONDS __silere_cmd=${1%% *} }
__silere_done() {
    local code=$?
    [[ -n $__silere_cmd && $((SECONDS - __silere_at)) -ge 30 ]] || { __silere_cmd=; return }
    (( code == 0 )) && silere osd 󰄬 "$__silere_cmd finished" >/dev/null \
        || silere osd 󰅖 "$__silere_cmd failed" >/dev/null
    __silere_cmd=
}
autoload -Uz add-zsh-hook
add-zsh-hook preexec __silere_start
add-zsh-hook precmd __silere_done
```

For a card that waits in history while you are away, call `notify-send "$name finished"` in place of `silere osd`.

### Back to the terminal that asked

A click on a card brings up the window that sent it. A script has exited by then, so name the program that ran it
in `sender-pid`: Silere follows that process up to its terminal. For Claude Code's Notification hook, in
`~/.claude/settings.json`:

```json
{ "hooks": { "Notification": [{ "hooks": [{ "type": "command", "command": "~/.local/bin/agent-alert" }] }] } }
```

and in `~/.local/bin/agent-alert`, made executable:

```sh
#!/bin/sh
# Claude Code runs the hook as its own child, so $PPID is Claude, still in its terminal when you click
notify-send -a "Claude Code" -h "int:sender-pid:$PPID" "Claude Code" "$(jq -r '.message // "Waiting for you"')"
```

A terminal that shows notifications itself, such as kitty, already brings up the right window for Claude Code's own.

### A mark while something runs

Save this as `mark` somewhere on your `PATH` and make it executable:

```sh
#!/bin/sh
# mark <name> <command...>: a mark in the bar while the command runs, and a word on screen when it ends
name=$1; shift
silere indicator set "$name" 󰔟 "$name" >/dev/null
trap 'silere indicator clear "$name" >/dev/null; exit 130' INT TERM
"$@"; code=$?
silere indicator clear "$name" >/dev/null
if [ "$code" -eq 0 ]; then silere osd 󰄬 "$name done"; else silere osd 󰅖 "$name failed"; fi >/dev/null
exit "$code"
```

`mark build make -j8` keeps "build" in the bar until make ends and then says how it went.
`mark ci gh run watch --exit-status` does the same for a GitHub Actions run.

### A countdown

Save this as `countdown` on your `PATH`:

```sh
#!/bin/sh
# countdown <minutes> [what]: a mark that leaves by itself, and a word on screen when the time is up
silere indicator set countdown 󰔛 "${2:-timer} until $(date -d "+$1 min" +%H:%M)" --for "$(($1 * 60))"
nohup sh -c 'sleep "$1"; silere osd 󰔛 "$2: time is up"' sh "$(($1 * 60))" "${2:-timer}" >/dev/null 2>&1 &
```

`countdown 4 tea` puts "tea until 21:31" in the bar for four minutes, then shows "tea: time is up".

### Music stops when you walk away

With playerctl installed, as the `idle-changed` [hook](#hooks):

```sh
#!/bin/sh
[ "$1" = idle ] || exit 0
playerctl -a pause || true   # nothing playing is not a failure
```

### A look for the battery

A solid bar costs the compositor less than a blurred one. Save the look you use on mains first, with
`silere look save mains`. Then, as the `power-source-changed` hook:

```sh
#!/bin/sh
if [ "$1" = battery ]; then silere look docked; else silere look mains; fi
```

### A sound for notifications

Silere plays no sounds of its own. As the `notification` hook:

```sh
#!/bin/sh
# critical ones only; drop the test for a sound on every popup
[ "$3" = critical ] || exit 0
exec pw-play /usr/share/sounds/freedesktop/stereo/dialog-warning.oga
```

`pw-play` comes with PipeWire, and the sound with your distribution's freedesktop sound theme
(`sound-theme-freedesktop` on Arch). The hook runs only for a notification that shows a popup, so Do Not Disturb
keeps it quiet too.
