# Coming from HyprPanel

[All docs](README.md) · [Installation](install.md) · [Everyday use](usage.md) · [Scripting](scripting.md)

HyprPanel was [archived in April 2026](https://github.com/Jas-SinghFSU/HyprPanel/issues/1193). Its author now builds
[Wayle](https://github.com/wayle-rs/wayle), a new shell with a config file, and that is the closest thing to a next
version of HyprPanel. Silere is a different shell that does much the same job, on Hyprland and on niri. This page says
where each part of HyprPanel went, and what Silere doesn't have.

Silere can't read HyprPanel's `config.json`, so you set it up again in Settings. Remove `exec-once = hyprpanel` from
your Hyprland config before you log in again; the installer and `silere doctor` name the line.
[Try Silere in a window](install.md#try-it-without-installing) first if you like. With Nix, use
[the flake and its Home Manager module](install.md#with-nix).

## On the bar

Settings › Widgets › Show & order turns widgets on and off and drags them between Left, Center and Right. Click a
widget's row there for its options.

| HyprPanel module | In Silere |
|---|---|
| `dashboard` | The menu. Click the active workspace, or run `silere menu` |
| `workspaces` | Workspaces. Settings › Widgets › Workspaces has app icons, numbers and how many show |
| `windowtitle` | Window title, off to start. A click floats, moves or closes the window |
| `media` | Media. Click to play or pause, right-click for Now Playing |
| `volume`, `microphone` | Volume mutes on a click, and a right-click opens outputs, inputs and each app's volume. The microphone appears while an app listens |
| `network`, `netstat` | Network. Network speed is in its options |
| `bluetooth` | Bluetooth, off to start |
| `battery` | Battery. Its dropdown has the power modes and the last day's charge |
| `systray` | Tray |
| `clock` | Clock. A click opens the calendar |
| `notifications` | Right-click the clock for history. A bell beside the clock changes colour when you miss one |
| `cpu`, `ram`, `cputemp`, `storage` | System monitor. Click it for the disk and the busiest processes |
| `kbinput`, `submap` | Keyboard layout, off to start. A submap's name appears after the workspaces while you are in one |
| `updates` | Package updates, off to start |
| `weather` | Settings › Widgets › Clock, off to start. It uses Open-Meteo and needs no key |
| `hyprsunset`, `hypridle` | Night Light and Keep Awake, in Quick actions (right-click the active workspace) |
| `cava` | The visualizer under Settings › Widgets › Media, with `cava` installed |
| `power` | The power button at the foot of the menu, or `silere menu power` |
| `worldclock` | Not there. A script can show another time zone as [its own mark](scripting.md#a-mark-in-the-bar) |
| Your own, in `modules.json` | Your script calls `silere indicator set` when something changes; [Coming from Waybar](from-waybar.md#your-own-modules) has the pattern |

## In the dashboard

| HyprPanel | In Silere |
|---|---|
| Wi-Fi, Bluetooth, Do Not Disturb and mute buttons | Home, the menu's first page, and Quick actions |
| CPU, memory and disk bars | Home. There is no GPU reading |
| Color picker, screenshot and recording | The last row of Quick actions, once [their tools](companions.md#screenshots-and-recording) are installed |
| App shortcuts and folders | Not there; use [your launcher](companions.md#launcher) |
| Profile picture and name | Not there |

## Commands

| HyprPanel | Silere |
|---|---|
| `hyprpanel toggleWindow dashboardmenu` | `silere menu` |
| `hyprpanel toggleWindow settings-dialog` | `silere menu settings` |
| `hyprpanel toggleWindow calendarmenu` | `silere calendar` |
| `hyprpanel toggleWindow notificationsmenu` | `silere menu notifications` |
| `hyprpanel toggleDnd` | `silere toggle dnd` |
| `hyprpanel adjustVolume +5` | `silere volume up` |
| `hyprpanel playPause`, `playNext`, `playPrev` | `silere media play-pause`, `next`, `previous` |
| `hyprpanel idleInhibit true` | `silere toggle keep-awake` |
| `hyprpanel restart` | `silere restart` |

[Scripting](scripting.md) lists the rest.

## Looks and wallpaper

There are no theme files to import, so a Catppuccin or Nord theme doesn't come along. Settings › Appearance › Theme
takes the colours from your wallpaper through Matugen, or keeps a neutral dark theme with an accent you pick. Silere
doesn't set the wallpaper; [Companions](companions.md#wallpaper-and-colours) shows how to connect the tool that does.

## What you gain and what you lose

Silere can put the bar on the left or right edge, connect a VPN from its network dropdown, set the brightness of
external monitors with `ddcutil`, and search and keep notification history across restarts.

Its bar can't hide while a single window is open, every monitor gets the same widgets, volume stops at 100%, and you
can't choose what a click on a widget runs. If you rely on one of those, Wayle may suit you better.
