# Coming from Waybar

[All docs](README.md) · [Installation](install.md) · [Everyday use](usage.md) · [Scripting](scripting.md)

Silere takes the place of Waybar and of the notification daemon beside it (mako, dunst or swaync). There is no
config file to port: the widgets are built in, and you set them up in Settings. This page says where each part
of a Waybar setup went.

Remove the lines that start Waybar and your notification daemon from your compositor config; the installer and
`silere doctor` name them. On Sway (1.12 or newer) and other compositors besides Hyprland, niri and Umbriel, workspaces come
through the standard ext-workspace protocol, without app icons on them.

## Modules

Settings › Widgets turns widgets on and off and drags them between Left, Center and Right, which
is what `modules-left`, `modules-center` and `modules-right` did. Click a widget's row there for its options.

| Waybar module | In Silere |
|---|---|
| `hyprland/workspaces`, `niri/workspaces`, `sway/workspaces` | Workspaces. Five show to start, as `persistent-workspaces` would; Settings › Workspaces has app icons, numbers and how many show |
| `hyprland/window`, `niri/window`, `sway/window` | Window title, off to start. A click floats, moves or closes the window |
| `hyprland/submap` | The submap's name appears after the workspaces while you are in one; click it to leave |
| `hyprland/language`, `niri/language` | Keyboard layout, off to start; a click switches between two layouts, or lists three or more |
| `clock` | Clock. Click it for the calendar, right-click for notification history; the date, seconds and 12-hour time are under Settings › Clock |
| `battery`, `upower` | Battery. Its dropdown has the power modes, the last day's charge and, where UPower supports one, a charge limit |
| `power-profiles-daemon` | Power mode in the battery's dropdown and in Quick actions, or `silere toggle power-mode` |
| `backlight` | Brightness. Scroll on it, or click for sliders; external monitors join in with `ddcutil` |
| `pulseaudio`, `wireplumber` | Volume. Click to mute, scroll to change it, right-click for outputs, the microphone and each app's volume, middle-click for pwvucontrol or pavucontrol |
| `network` | Network, through NetworkManager or iwd: Wi-Fi, Ethernet and VPN in its dropdown |
| `bluetooth` | Bluetooth, off to start; devices, pairing and their batteries in its dropdown |
| `cpu`, `memory`, `temperature`, `disk` | System monitor: one widget for CPU, memory and temperature, with the disk and the busiest processes on a click |
| `tray` | Tray, on to start. Collapse tray folds it behind an arrow, as a `group` drawer does |
| `mpris` | Media: the track, play or pause on a click, Now Playing on a right-click |
| `mpd` | Media too, once a bridge such as mpd-mpris or mpDris2 runs: it shows MPD as a player like any other |
| `cava` | The visualizer under Settings › Media, with `cava` installed |
| `idle_inhibitor` | Keep Awake in Quick actions (right-click a workspace), or `silere toggle keep-awake` on a key |
| `privacy` | The microphone widget appears, in red, while an app listens, and the clock gets a red mark while the screen is shared |
| `custom/notification` for swaync | Built in: right-click the clock for history, and Do Not Disturb is in Home and Quick actions |
| `custom/weather` | Weather in the calendar and beside the clock, off to start, under Settings › Clock. It needs no key |
| `custom/updates` | Package updates, off to start; it counts your distribution's and Flatpak's updates, lists them on a click and can run them in your terminal |
| `custom/power`, wlogout | The power button at the foot of the menu, and `silere lock` for a key |
| `wlr/taskbar` | App icons on the workspaces, on Hyprland, niri and Umbriel, off to start under Settings › Workspaces |
| `sway/mode`, `sway/language`, `keyboard-state` | Not there on Sway; on Hyprland and niri the keyboard layout widget shows Caps Lock too |
| `user`, `load`, `gamemode`, `systemd-failed-units`, `image` | Not there. A script can show any of them as [its own mark](#your-own-modules) |

## Your own modules

Silere runs no command on a timer, so a `custom/*` module's script moves the other way: instead of Waybar asking
it for text every few seconds, the script tells Silere when something changed.

```sh
silere indicator set vpn 󰦝 "office"     # show or update the mark named vpn
silere indicator clear vpn              # take it down
```

| In Waybar | With Silere |
|---|---|
| `"exec"` with `"interval"` | Run the script from a systemd user timer, or from whatever changes the state, and have it call `silere indicator set`, by its full path in a unit: `~/.config/silere-shell/scripts/silere` |
| `"exec"` that keeps printing lines | Pipe each line into `silere indicator set` in a `while read` loop |
| `"signal"` and `pkill -RTMIN+8 waybar` | Call `silere indicator set` at that point; there is nothing to signal |
| `"return-type": "json"` with a `class` | `--warn` draws the glyph in the warning colour; there are no other classes |
| `"return-type": "json"` with a `percentage` | `--progress <0-100>` fills a ring round the glyph |
| `"on-click"` | End `silere indicator set` with `--click <program> [args...]` |
| `"exec-if"`, `"hide-empty-text"` | `silere indicator clear` when there is nothing to show |

A mark is one glyph and up to 32 characters of text, six marks at most, and `--for <seconds>` takes one down by
itself. [Scripting](scripting.md#a-mark-in-the-bar) has a full example, and [hooks](scripting.md#hooks) run your
programs when the battery, network, media, workspace or theme changes.

## Looks

There is no `style.css`. Settings › Theme takes the colours from your wallpaper through Matugen or
from an accent you pick, and holds the bar's opacity, blur and shadow. Settings › Bar has what `position`,
`height`, `margin` and `spacing` did: top, bottom, left or right, its thickness, a floating bar (how it starts) or one
docked to the edge, its length and corners, the line along it, and the gaps between widgets. Auto-hide, there too,
slides the bar away until you point at its edge. Changes apply as you make them, so there is no reload signal. Fonts
and sizes are under Settings › Interface.

Silere draws one bar per screen. Settings › Devices picks which screens get one, as `"output"` did; a
second bar on the same screen is not there. A bar on the left or right shows each widget's icon with a short reading
under it and more on a card beside the bar on hover; the window title is its app's icon there.

`silere toggle bar` hides the bar and shows it again, as `pkill -SIGUSR1 waybar` did. Settings › Keybinds has the line
for a key.

## Notifications

Silere answers notifications itself, so mako, dunst or swaync must not be running. What their config files did
is in Settings › Notifications:

| mako, dunst or swaync | In Silere |
|---|---|
| Timeouts, position, how many show | Settings › Notifications |
| Rules that silence one app, or let it through | Popups, on the app's page in notification history: Muted or Always |
| Do Not Disturb, `makoctl mode` | Do Not Disturb in Home or Quick actions, `silere toggle dnd`, and a daily schedule in Settings › Notifications |
| History, `makoctl restore` | Right-click the clock; history is kept across restarts (Keep after restart, on to start) |
| `makoctl dismiss`, `dunstctl close` | `silere dismiss` and `silere dismiss all` |
| Scripts that update one notification | The same tags work: `x-canonical-private-synchronous` and `x-dunst-stack-tag` |

Notification sounds and per-app styling are not there.
