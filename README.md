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

**Silere Shell** is a desktop shell for **Hyprland and niri**. One [Quickshell](https://quickshell.org/)
process draws the bar, quick settings, notifications and on-screen display. Click the active workspace to
open the menu, search Settings and see your changes as you make them.

[Try it](#try-it) · [Install](#install) · [First steps](#first-steps) · [Features](#features) · [Get help](#getting-help) · [All docs](docs/README.md)

<p align="center">
  <img src="assets/shot-hero.webp" alt="A desktop with Silere's floating bar along the top, the menu open on its Home page, and a notification card" width="100%"/>
</p>

## Who it's for

Silere can take over from [Waybar and a notification daemon](docs/from-waybar.md) such as mako or dunst.
Keep your own launcher, locker, idle daemon and wallpaper tool. [Companions](docs/companions.md) shows how
to connect them. For Sway, labwc and other compositors, [check compatibility](#questions).

On my laptop, Silere uses about 110 MB of memory (PSS) after it starts, about 130 MB once the menu has been opened,
and less than 1% of one CPU core at idle.
[See how I measure it](docs/performance.md).

## Try it

Silere needs Quickshell 0.3.2 or newer built against at least Qt 6.10. The windowed preview also needs
Hyprland or niri, `dbus-run-session` and `setsid`. On Arch Linux, install the shell dependencies with pacman.

```bash
sudo pacman -S --needed quickshell git curl ttf-jetbrains-mono-nerd
```

See [packages for other distributions](docs/install.md#requirements) or [try it with Nix](docs/install.md#with-nix).
Once the dependencies are installed, start the preview from a clone.

```bash
git clone --depth 1 https://github.com/s3rven/silere-shell
bash silere-shell/scripts/silere try
```

Press **Alt+/** inside the window to open the menu. Try moving the bar under **Settings › Bar › Layout › Position**.
Close the window to discard the preview settings. **Sound, network, Bluetooth, screen brightness and power mode
controls affect your real devices.** [More about the preview](docs/install.md#try-it-without-installing)

## Install

If you tried the preview, run `bash silere-shell/scripts/install.sh` from the same directory.
Add `--dry-run` to see the plan first. To skip the preview, [install the dependencies](docs/install.md#requirements)
and run the installer as your regular user in a Wayland session.

```bash
curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash
```

1. Choose the recommended setup or review each change. The installer backs up the files it edits.
2. Stop your old bar and notification daemon. The installer points out startup lines to remove.
3. Let the installer start Silere, or run `silere restart` later. Click the active workspace to open the menu.

| If you use… | Start here |
|---|---|
| A fresh Hyprland or niri setup | [Create a starter config with keybinds](docs/install.md#starting-from-an-empty-config) |
| Waybar, mako, dunst or swaync | [Find your modules, scripts and notification settings](docs/from-waybar.md) |
| HyprPanel | [Find your modules, dashboard and commands](docs/from-hyprpanel.md) |
| NixOS or Home Manager | [Use the flake](docs/install.md#with-nix) |
| Fedora with dnf | [Build and install the RPM](docs/install.md#as-a-fedora-package) |

## First steps

On Hyprland the installer offers **Super+/** for the menu. On niri it prints the binding to add.
You can also bind any of these commands in your compositor.

| Open | From the bar | Command |
|---|---|---|
| Menu | Click the active workspace | `silere menu` |
| Quick actions | Right-click the active workspace | `silere quick` |
| Calendar | Click the clock | `silere calendar` |
| Notification history | Right-click the clock | `silere menu notifications` |
| Now Playing | Right-click the media widget | `silere menu playing` |
| Settings | Open the menu and choose Settings | `silere menu settings` |

Press **Ctrl+F** to search Settings or notification history. **Tab** moves between controls, **Enter** activates
one and **Escape** steps back, then closes the panel. [All clicks and shortcuts](docs/usage.md#the-bar)

## Features

**The bar.** Place the bar on any edge. Under **Settings › Widgets › Show & order**, choose and arrange
workspace icons, the window title, a media visualizer, system readings, the tray, keyboard layout and package
updates. On Hyprland, hover over another workspace to see its windows.

**Looks and colours.** Switch the bar and menus to Docked, Glass or Sharp in one choice, or
[save your own look](docs/usage.md#looks). Pick an accent for the neutral theme or use
[Matugen](docs/companions.md#wallpaper-and-colours) to colour the shell and your apps from the same wallpaper.

<p align="center">
  <img src="assets/shot-themes.webp" alt="One desktop on four wallpapers: the neutral theme with each wallpaper's accent, and the whole theme taken from the wallpaper" width="100%"/>
</p>

**Quick settings.** Switch Wi-Fi networks, connect a VPN, pair Bluetooth devices and adjust brightness,
Night Light and power mode. Eject a USB drive from the Disk list, and choose your
[default apps](docs/usage.md#default-apps) in Settings. From 1.13 onwards, click volume to mute or
right-click for outputs, inputs and per-app levels. On 1.12, click to open the controls and double-click to mute.
[Optional tools](docs/install.md#optional-tools) enable features such as external monitor brightness.

**Notifications.** Reply inline, search conversations or schedule Do Not Disturb, and let the apps you choose
[through it](docs/usage.md#quieting-notifications). During calls and fullscreen
games, [popups wait in history](docs/usage.md#quieting-notifications). The bell by the clock changes colour
when you miss one.

**Calendar and media.** Check the weather, see your [khal events](docs/companions.md#calendar-events)
under the month or open [Now Playing](docs/usage.md#now-playing) to seek through a track.

**Screen capture and privacy.** [Quick actions](docs/companions.md#screenshots-and-recording) can take screenshots,
record with sound, pick a colour or copy text from the screen. Click the red recording mark to stop.
A microphone appears while an app is listening. Silere can also handle
[password prompts](docs/companions.md#password-prompts) when no other polkit agent runs.

<details>
<summary>More screenshots — side bars, calendar, media and controls</summary>

<p align="center">
  <img src="assets/shot-sidebar.webp" alt="The bar down the left edge of the screen with Now Playing open beside it, and down the right edge with the calendar open beside the clock" width="100%"/>
</p>

<p align="center">
  <img src="assets/shot-surfaces.webp" alt="Now Playing, the calendar and notification cards with actions" width="100%"/>
</p>

<p align="center">
  <img src="assets/shot-controls.webp" alt="Quick actions with screenshot, recording and colour picker, the volume dropdown, and the Settings Theme page" width="100%"/>
</p>

</details>

## Questions

### Which desktops work?

Hyprland and niri have dedicated support. Sway 1.12+, labwc, Mango and other Wayland compositors with the
standard workspace protocol have fewer controls. Workspace app icons, sending a window to another workspace
and Lock & sleep are unavailable there. [Add the startup line yourself](docs/install.md#requirements).
GNOME and X11 are unsupported.

### Where are my settings?

Silere saves changes in `~/.config/silere-shell/settings.json`. Use [defaults.json](docs/usage.md#settings)
to set your own defaults, or [export your changes](docs/scripting.md#moving-your-settings) to another machine.
Choose which monitors show the bar and popups under **Settings › System › Devices**.

### Can I extend Silere?

Use [scripts and hooks](docs/scripting.md) to add a bar indicator, show a message on screen or react to events.
Try [a build indicator or a countdown](docs/scripting.md#recipes). Silere has no plugin loader.
The [design decisions](docs/decisions.md) explain why the launcher, lock screen and clipboard manager stay separate.

### How do I update or remove it?

For installer-managed copies, `silere update` checks for a signed release and `silere update --apply` installs it.
If the bar fails to start after an update, run `silere update --rollback` in a terminal to
[restore the previous version](docs/updates.md#restore-the-previous-version).
[`silere uninstall`](docs/install.md#removing-it) keeps your settings. For package installs, use your package manager.

## Getting help

Run `silere doctor` and check [troubleshooting](docs/troubleshooting.md). When
[reporting a bug](https://github.com/s3rven/silere-shell/issues/new?template=bug_report.yml), include the
steps to reproduce it and a diagnostic report. Get one with `silere doctor --json` or **Copy diagnostic report**
in Settings › System › Overview.

[Ask a question](https://github.com/s3rven/silere-shell/discussions) · [Share your experience](https://github.com/s3rven/silere-shell/discussions/3) · [Changelog](CHANGELOG.md)

## Contributing

Fixes, ideas and docs are welcome. The [contributing guide](CONTRIBUTING.md) walks you through a first change.
See the [code guide](docs/forking.md) and [what CI runs](docs/testing.md#what-ci-runs). I use Silere daily
on Hyprland, so reports from niri, multi-monitor setups and NVIDIA systems are especially helpful.

### On AI assistance

I use AI tools while building Silere. I review the changes and use the shell on my own desktop.
AI-assisted contributions are welcome too.

[MIT](LICENSE) © s3rven
