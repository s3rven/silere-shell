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

**Silere** is a desktop shell for Hyprland and niri. One [Quickshell](https://quickshell.org/) process draws the
bar, a menu with your quick settings, notifications, a calendar and the volume and brightness display.

<p align="center">
  <img src="assets/shot-hero.webp" alt="A desktop with Silere's bar along the top, the menu open on Home, and a notification" width="100%"/>
</p>

It takes the place of Waybar and of a notification daemon such as mako or dunst. You keep your own launcher, lock
screen and wallpaper tool, and [Companions](docs/companions.md) shows how to connect them.

- Wi-Fi, Bluetooth, sound, brightness and power mode share one page of the menu.
- You set it up in a Settings window, where each change shows as you make it. There is no config file to write.
- On my laptop, 1.15.0 takes [about 95 MB of memory](docs/performance.md), 110 once the menu has been open, and less
  than 1% of one CPU core at idle.
- You can [try it in a window](#try-it) before you install it, and undo the install with one command.

## Try it

The preview runs in a window with its own settings and leaves your desktop as it is. You need Hyprland or niri
([other desktops](#supported-desktops)), and Quickshell 0.3.2 or newer built against at least Qt 6.10. On Arch Linux:

```bash
sudo pacman -S --needed quickshell git curl ttf-jetbrains-mono-nerd
git clone --depth 1 https://github.com/s3rven/silere-shell
bash silere-shell/scripts/silere try
```

[Other distributions](docs/install.md#requirements) need a different first line, and with Nix
`nix run github:s3rven/silere-shell -- try` is enough.

Click the lit dot at the left end of the bar, or press **Alt+M**, to open the menu. **Sound, network, Bluetooth, screen
brightness and power mode are your real ones, so those controls change your computer.** Close the window and the preview
is gone. [More about it](docs/install.md#try-it-without-installing)

## Install

With the packages from the first line above, run this as your normal user, inside Hyprland or niri:

```bash
curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash
```

From the clone above, `bash silere-shell/scripts/install.sh` does the same, and with `--dry-run` it only lists the files
it would touch.

The installer asks first and backs up each file it edits. It adds Silere to your compositor's startup, offers to stop
Waybar, mako, dunst or swaync, and names the lines that start them at login. Then see [First steps](#first-steps).

Updates are signed releases, installed when you say so, from **Settings › Overview** or with `silere update --apply`;
`silere update --rollback` [goes back](docs/updates.md#restore-the-previous-version).
[`silere uninstall`](docs/install.md#removing-it) takes out what the installer added and keeps your settings.

| If you have | Read |
|---|---|
| Waybar, mako, dunst or swaync | [Where each module went](docs/from-waybar.md) |
| HyprPanel | [Where its modules and commands went](docs/from-hyprpanel.md) |
| No Hyprland or niri config yet | [A starter config](docs/install.md#starting-from-an-empty-config) |
| NixOS or Home Manager | [The flake](docs/install.md#with-nix) |
| Fedora | [Build the RPM](docs/install.md#as-a-fedora-package) |

## Supported desktops

| Desktop | What works |
|---|---|
| Hyprland, niri | Everything on this page |
| Umbriel 1.1 or newer | The same, except Lock & sleep and holding popups back while you share your screen |
| Sway 1.12 or newer, labwc, Mango and others with the standard workspace protocol | The bar, menus and notifications, without app icons on the workspaces, moving windows between them or Lock & sleep |
| GNOME, X11 | Not supported |

Outside Hyprland and niri the installer prints the startup line [for you to add](docs/install.md#requirements).

## Features

### Switch networks, sound and light

Home has a tile each for Wi-Fi, Bluetooth, VPN, Night Light, Do Not Disturb, Keep Awake and power mode. Click one to
switch it; its arrow opens the networks, devices or timers behind it. Volume and brightness are two tall bars, filled
with water that leans as you drag. The volume bar's arrow has your outputs and each app's volume, and a system reading
opens your busiest programs.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="assets/film-home-still.webp"/>
    <img src="assets/film-home.webp" alt="Three notifications arrive and Home opens. The picture moves in on Home while the volume is dragged up and down, and back out; one notification is dragged away and the others close the gap" width="100%"/>
  </picture>
</p>

A USB drive you plug in gets a card with Open and Eject. Some controls need
[a tool of their own](docs/install.md#optional-tools), such as `ddcutil` for an external monitor.

<p align="center">
  <img src="assets/shot-home.webp" alt="Home with the Keep Awake timers open in place of the tiles" width="100%"/>
</p>

### Find anything by typing

Type while Home is open, or click the magnifier in the menu, and press Enter. `dnd` switches Do Not Disturb,
`screenshot` takes one, `wifi` opens the networks and `font` the setting. On Hyprland, `close window` shows the keys you
have for it. Until you type, the search lists [what it can do](docs/usage.md#settings).

### Change how it looks

Settings is a window with its pages listed down the side. Start typing to find a setting.

<p align="center">
  <img src="assets/shot-settings.webp" alt="The Settings window on its Theme page, with the page list and the search field on the left" width="100%"/>
</p>

Switch the bar and menus between five looks, or [save your own](docs/usage.md#looks). Glass is see-through, and
[the compositor blurs](docs/troubleshooting.md#no-blur-behind-the-bar) what lies behind it. The neutral dark theme takes an
accent you pick or mix, and its greys lean a little toward it. With
[Matugen](docs/companions.md#wallpaper-and-colours), the accent or the whole theme comes from your wallpaper, dark or
light.

<p align="center">
  <img src="assets/shot-themes.webp" alt="Glass over a city at dusk, with the picture blurred behind the bar, Home and a notification. Below it Docked, Sharp and a light palette, each with its colours from the wallpaper" width="100%"/>
</p>

### Arrange the bar

Put it on any edge of the screen, floating or full width, or let it hide until you point at the edge. **Settings ›
Widgets** sets what it shows and in which order; the window title, Bluetooth, the keyboard layout and package updates
start off. Rest the pointer on another workspace to see its windows, or on a side bar's widget for its details.

<p align="center">
  <img src="assets/shot-sidebar.webp" alt="The bar down the left edge with the playing track's card, and down the right edge with the calendar open" width="100%"/>
</p>

### Keep up with notifications and the day

Reply on the card where the app allows it, copy a login code, or drag the card sideways to dismiss it. During a call, a
shared screen or a fullscreen window popups wait in a searchable history, and the bell by the clock changes colour when
you missed one. Do Not Disturb can follow a schedule and [let some apps through](docs/usage.md#quieting-notifications).

The calendar shows your [khal events](docs/companions.md#calendar-events) and, once you turn it on, the weather.
[Now Playing](docs/usage.md#now-playing) seeks, skips and sets the player's own volume.

<p align="center">
  <img src="assets/shot-surfaces.webp" alt="Quick actions, the volume dropdown, two notifications and Now Playing" width="100%"/>
</p>

### Capture the screen

Take a screenshot, record with or without sound, pick a colour or copy text off the screen, with
[these tools](docs/companions.md#screenshots-and-recording) installed. The buttons are at the bottom of Quick actions.
A red mark beside the clock shows a recording or a shared screen, and a microphone appears while an app listens.

## First steps

| To open | On the bar | In a terminal or on a key |
|---|---|---|
| The menu | Click the active workspace | `silere menu` |
| Quick actions | Right-click any workspace | `silere quick` |
| The calendar | Click the clock | `silere calendar` |
| Notification history | Right-click the clock | `silere menu notifications` |
| Now Playing | Right-click the media widget | `silere menu playing` |
| Search | The magnifier in the menu | `silere menu search` |
| The bar's settings | Right-click an empty part of the bar | `silere menu bar` |

On Hyprland the installer offers **Super+/** for the menu, and on niri it prints the line to add.
[All clicks and keys](docs/usage.md#the-bar)

## Questions

### Where are my settings?

In `~/.config/silere-shell/settings.json`, which holds only what you changed. You can
[take them to another computer](docs/scripting.md#moving-your-settings).

### Does it work with several monitors?

**Settings › Devices** picks which ones show the bar and the popups.

### Can I extend it?

With scripts, not plugins. A script can put [a mark in the bar](docs/scripting.md#a-mark-in-the-bar), show a message,
change a setting or [run on an event](docs/scripting.md#hooks). There are [recipes](docs/scripting.md#recipes) to copy.

## Getting help

Run `silere doctor` and look through [troubleshooting](docs/troubleshooting.md). To
[report a bug](https://github.com/s3rven/silere-shell/issues/new?template=bug_report.yml), add what you did and the
report from `silere doctor --json`.

[All docs](docs/README.md) · [Ask a question](https://github.com/s3rven/silere-shell/discussions) · [Share your experience](https://github.com/s3rven/silere-shell/discussions/3) · [Changelog](CHANGELOG.md)

## Contributing

Fixes, ideas and docs are welcome, and the [contributing guide](CONTRIBUTING.md) walks you through a first change.
I use Silere daily on Hyprland, so reports from niri, several monitors or an NVIDIA card help most.

### On AI assistance

I use AI tools while building Silere. I review the changes and use the shell on my own desktop.
AI-assisted contributions are welcome too.

[MIT](LICENSE) © s3rven
