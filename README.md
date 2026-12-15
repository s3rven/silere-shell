<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-light.svg"/>
    <img src="assets/banner.svg" alt="Silere Shell" width="720"/>
  </picture>
</p>

<p align="center">
  <a href="https://github.com/s3rven/silere-shell/releases"><img src="https://img.shields.io/github/v/release/s3rven/silere-shell?style=flat-square&labelColor=0f1013&color=2a2d33&logo=github&logoColor=9a9ca1" alt="latest release"/></a>
  <a href="https://github.com/s3rven/silere-shell/actions/workflows/validate.yml"><img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fs3rven%2Fsilere-shell%2Fbadges%2Fchecks.json&style=flat-square" alt="checks passed on main"/></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-2a2d33?style=flat-square&labelColor=0f1013" alt="license: MIT"/></a>
</p>

Silere is a desktop shell for Hyprland and niri, built with [Quickshell](https://quickshell.org/). One process
draws the bar, notifications, the on-screen display and a menu with quick settings, in place of Waybar and a
notification daemon such as mako or dunst. You set it up in its own Settings instead of config files, and idle it
uses about 110 MB of memory and well under 1% of one core ([measured each release](docs/performance.md)). I use it
every day on my own laptop.

<p align="center">
  <img src="assets/shot-hero.webp" alt="A desktop with Silere's floating bar along the top, the menu open on its Home page, and a notification card" width="100%"/>
</p>

## What's included

- A bar with workspaces and their app icons, the window title, media with a visualizer, a system monitor, the
  tray, network, Bluetooth, volume, brightness, battery, the keyboard layout, package updates, and a clock with a
  calendar and weather. You pick the widgets and their order.
- On Hyprland, a look at another workspace's windows when you rest the pointer on it in the bar.
- The bar along the top or bottom of the screen, or down either side as a column of icons, on each monitor you
  choose.
- Your events in the calendar when [khal](docs/companions.md#calendar-events) is set up: a dot on each day that has
  one, and the day's events under the month.
- A dropdown for each widget: networks and VPN, Bluetooth devices, outputs and per-app volume, brightness and
  Night Light, battery and power modes, the busiest processes, pending updates.
- Notifications with actions and inline replies, grouped conversations, a searchable history and scheduled Do
  Not Disturb. Popups wait during fullscreen games, calls and while you are away.
- A menu with per-app volume, brightness (external monitors too), Wi-Fi, Bluetooth, VPN, power mode, Night
  Light, battery health and charge limit, and Now Playing.
- Settings for all of it in the menu, with search. Changes apply as you make them.
- An on-screen display for volume, brightness and power mode, and alerts for a low battery, a hot CPU or a
  nearly full disk.
- A microphone widget that appears while an app is listening, and a red mark by the clock while a recording runs
  (a click stops it) or, on Hyprland, while the screen is shared.
- Screenshots, screen recording with or without sound, a colour picker and text copied off the screen, through
  grim, wf-recorder, hyprpicker and tesseract.
- Password prompts from apps and `pkexec` in its own dialog when no other polkit agent runs, so a new setup needs
  none; one your session already starts keeps the job.
- Colours from your wallpaper through Matugen, which can [colour your other apps](docs/companions.md#wallpaper-and-colours)
  to match, or a neutral dark theme with your own accent.
- Commands and hooks for your own scripts: put a mark in the bar, show a message in the on-screen display, run
  on events, change any setting ([scripting guide](docs/scripting.md)).
- Signed updates with rollback, `silere doctor` for setup checks, and a preview that runs in a window.

<p align="center">
  <img src="assets/shot-themes.webp" alt="One desktop on four wallpapers: the neutral theme with each wallpaper's accent, and the whole theme taken from the wallpaper" width="100%"/>
</p>

## Who it's for

Silere fits if you run Hyprland or niri and want the bar, notifications and quick settings from one program
rather than a tool and a config file for each. It runs on Sway, labwc and other Wayland compositors too, with a
little less. You bring the rest of the desktop: a launcher, a lock screen and idle daemon, a wallpaper tool, and
Matugen for colours from the wallpaper. [Companions](docs/companions.md) shows how they connect. I run Silere on
Hyprland; on niri, CI checks its panels and popups.

<p align="center">
  <img src="assets/shot-surfaces.webp" alt="Now Playing, the calendar and notification cards with actions" width="100%"/>
</p>

## Install

You need Hyprland, niri or another Wayland compositor, and Quickshell 0.3.2 or newer, built against at least
Qt 6.10. On Arch Linux:

```bash
sudo pacman -S --needed quickshell git curl ttf-jetbrains-mono-nerd
```

The [requirements](docs/install.md#requirements) name the packages for Fedora, Void and Debian testing; Debian 13 and
the current Ubuntu ship a Quickshell too old for Silere. On NixOS or with Home Manager, use the
[flake](docs/install.md#with-nix); on Fedora you can build [a package](docs/install.md#as-a-fedora-package) for dnf.

To try it first, run the preview. It opens Silere in a window with its own settings and leaves your desktop
alone; its sound, network, Bluetooth, screen brightness and power mode controls are live.

```bash
git clone --depth 1 https://github.com/s3rven/silere-shell
bash silere-shell/scripts/silere try    # Alt + / opens the menu; close the window to end it
```

To install, run `bash silere-shell/scripts/install.sh`, or:

```bash
curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash
```

The installer asks before it changes your compositor config and backs up each file it edits. It offers autostart
and, on Hyprland, Super + / for the menu and Print for a screenshot, and names the lines that still start your old
bar and notification daemon. Stop those, then let it start Silere, or run `silere restart` later. To take it out
again, `silere uninstall` [removes what the installer added](docs/install.md#removing-it), asking before each
step, and keeps your settings. The [installation guide](docs/install.md) has the details, and
[Coming from Waybar](docs/from-waybar.md) says where each module and your own scripts go.

<p align="center">
  <img src="assets/shot-sidebar.webp" alt="The bar down the left edge of the screen with Now Playing open beside it, and down the right edge with the calendar open beside the clock" width="100%"/>
</p>

## First steps

| To open | Do this |
|---|---|
| Menu | Click the active workspace, or press Super + / if the installer bound it |
| Quick actions | Right-click the active workspace |
| Calendar | Click the clock |
| Notification history | Right-click the clock |
| Now Playing | Right-click the media widget |
| Wi-Fi, brightness, battery and the rest | Click its widget on the bar |
| Outputs, the microphone and app volumes | Right-click the volume widget; a click mutes |
| Screenshot, recording, colour picker, copy text off the screen | Quick actions; `silere ipc capture screenshot` for a key |
| Settings | Open the menu and choose Settings; Ctrl+F searches |

Panels work from the keyboard too: Tab moves, Enter activates and Escape steps back, then closes. Settings
apply as you change them and are saved in `~/.config/silere-shell/settings.json`. With several monitors,
Settings › System › Devices picks which ones have a bar.

<p align="center">
  <img src="assets/shot-controls.webp" alt="Quick actions with screenshot, recording and colour picker, the volume dropdown, and the Settings Theme page" width="100%"/>
</p>

`silere doctor` checks your setup without changing anything, `silere update` checks for a signed release, and
`silere help` lists the other commands. The [usage guide](docs/usage.md) covers the rest of the shell, and the
[scripting guide](docs/scripting.md) keybinds, hooks and IPC.

## Questions

### Does it have a launcher, a lock screen or a clipboard manager?

No. Use the ones you like and bind them in your compositor; [Companions](docs/companions.md) has examples, and
Silere's Lock action runs whichever locker you have. [Decisions](docs/decisions.md) explains why these stay out.

### Can I add my own widgets or plugins?

Not as plugins: Silere loads no outside code. A script can put a mark in the bar (`silere indicator`), show a
message in the OSD (`silere osd`), run on events through hooks, and change any setting. The scripting guide's
[example](docs/scripting.md#a-mark-in-the-bar) puts Claude Code and Codex usage limits in the bar, and its
[recipes](docs/scripting.md#recipes) cover a long command ending, a mark while a build runs, a countdown and a
sound for notifications.

### Does it run on Sway, labwc, GNOME or X11?

On Sway (1.12 or newer), labwc, Mango and other compositors that speak the standard workspace protocol, yes,
with a little less than on Hyprland and niri: no app icons on workspaces, no sending a window to one, no Lock &
sleep, and you add its start line to your compositor's startup yourself. Not on GNOME, which has no place for a bar, or on X11.

### What happens if an update breaks something?

`silere update --rollback` puts the previous release back, from a terminal even when the bar won't come up.
Updates are signed and tried in a sandbox before they replace anything. See
[updates and recovery](docs/updates.md).

### What else is left out on purpose?

A dock, a wallpaper picker, notification sounds, calendar accounts, an auto-hiding bar and a widget store.

## Getting help

Run `silere doctor`, then check the [troubleshooting guide](docs/troubleshooting.md). A bug report needs the
output of `silere doctor --json` (or Copy diagnostic report in Settings › System › Overview) and the steps to
reproduce it.

[All docs](docs/README.md) · [Changelog](CHANGELOG.md) · [Ask a question](https://github.com/s3rven/silere-shell/discussions) · [Report a bug](https://github.com/s3rven/silere-shell/issues/new?template=bug_report.yml)

## Contributing

Fixes, ideas and docs are welcome. The [contributing guide](CONTRIBUTING.md) has a five-minute path to a first
change, and the [code guide](docs/forking.md) explains the layout. CI tests every change against the oldest
supported Quickshell and in nested compositor sessions ([what CI runs](docs/testing.md#what-ci-runs)). I test
on Hyprland laptops, so reports from niri, several monitors or NVIDIA help the most.

Using Silere? Tell me how it's going in [this thread](https://github.com/s3rven/silere-shell/discussions/3),
good or bad.

### On AI assistance

I use AI tools while building Silere. I review the changes and use the shell on my own desktop.
AI-assisted contributions are welcome too.

[MIT](LICENSE) © s3rven
