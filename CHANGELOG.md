# Changelog

Only work since the latest release is listed here. Completed notes move to
[`docs/releases`](docs/releases/) and stay linked at the bottom of this file.

Format is [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), with entries
grouped by the part of the shell they touch once a section runs long. Versions follow
[Semantic Versioning](https://semver.org/) loosely while in `0.x`: minor versions
change features, patch versions fix them. The updater follows signed stable tags; the
settings file carries its own `__version` and migrates separately.

## [Unreleased]

### Added

- Password prompts from polkit (`pkexec`, disk tools, system settings) open in Silere's own dialog when no other agent
  runs, so a fresh setup needs no hyprpolkitagent. An agent your session already starts keeps the job. The dialog
  names the action it is for, shows the password on request, and takes Escape to cancel. Settings › System › Devices
  says which program answers them.
- On Hyprland, rest the pointer on another workspace in the bar to see its windows. Settings › Widgets › Workspaces ›
  Preview on hover turns it off. With Hyprland's `enforce_permissions` on, it draws each window's outline and app icon
  instead of its contents, so a hover never brings up Hyprland's permission prompt.
- Nix and AUR builds show their installed release notes in Settings › System › Overview.
- The bar can run down the left or right edge (Settings › Bar › Layout › Position). Its widgets show their icons, the
  clock stacks the hour over the minute, with seconds and AM or PM when those are on, and the menu, calendar,
  dropdowns and quick actions open beside it, grown from the widget you clicked. A short reading stands under its
  icon, always or on hover as Reveal values on hover says, a folded tray unfolds on hover as on a top bar, and
  hovering a widget shows a longer reading beside the bar (the system readings, the clock's date and weather, a tray
  app's name, a script indicator's text), its widgets keep the gap and dividers Settings › Bar › Spacing sets, and
  with no edge gap its corners against the screen are square. With the OSD set to show in the bar, it shows as its own
  card. Reactive glow and the Underline visualizer follow the side bar's inner edge, and the Media and Center
  visualizers run down its middle. Settings rows that only a top or bottom bar uses say so.
- A side bar shows the media widget as a play mark: click it to pause or resume, hover for the track's title beside
  the bar, and with Playback status on a ring around it shows how far the track is.
- Click the red recording mark on a side bar to stop recording. Hover over the clock to see the elapsed time.
- With khal set up, the calendar puts a dot under days with events and lists the events for the day you pick.
  Settings › Widgets › Clock says whether khal is there, and searching Settings for "events" finds it.
- A Fedora package: `make -f .copr/Makefile rpm` builds an RPM from a checkout, which dnf installs with Quickshell
  from its COPR. `install.sh --font` downloads the icon font alone, for package installs on distributions that
  package no Nerd Font, and `silere doctor` names that command.

### Changed

- Quick Actions follows the bar when you move it between the top and bottom edges.
- A click on the volume pill mutes or unmutes, and a right-click opens its dropdown, as before the dropdown came;
  the double-click is gone. The sound settings app moves to the middle click.
- Settings › Bar › Layout calls the bar's size Thickness and Length, which fit a bar on any edge; they were Height
  and Width.
- The release notes under Settings › System › Overview, where the "updated" notice leads, open with the release's
  summary, and they and `silere update` list up to 80 notes instead of stopping at 40.
- A notification's reply field shows the prompt KDE apps send with it, so KDE Connect's reads "Reply to Bob…" and a
  card that mixes chats says who the answer goes to.
- On Fedora, Debian and Ubuntu, `silere doctor` and the installer name the packages for screenshots, recording and
  Copy Text, and offer wlsunset and swaylock where the distribution packages no hyprsunset or hyprlock.

### Fixed

- The playing track stays on the bar when the widgets on the other side leave little room for a centred window title.
- The Settings sidebar shows a scroll thumb when its sections do not all fit, as on a 1080p screen at 150% scale.
- On Hyprland with two monitors, a middle-click on an empty workspace sends the focused window to that bar's monitor.
- A conversation in Signal, which takes its last notification down as it sends the next, stays one card with its
  earlier messages; each message used to swap the card for a new one.
- With two windows of one browser open, the media widget's middle-click and Now Playing's Open go to the window
  playing the track, not the one used last, and Firefox brings the playing tab forward.
- On Debian 14 and unstable, the install line `silere doctor` and the installer print failed on
  `network-manager-gnome`, a package Debian dropped; it names `nm-connection-editor`.
- The restart notice also shows on openSUSE after an update that asks for a reboot, and on NixOS after a switch to
  a new kernel.
- Turning Bluetooth on from a soft block works on Debian, where the system kept its switch tool out of reach.
- On Ubuntu and Debian the update count leaves out updates the system is holding back, so it matches what
  Update installs.

## Releases

- [1.12.0](docs/releases/1.12.0.md) — 2026-12-09
- [1.11.2](docs/releases/1.11.2.md) — 2026-12-05
- [1.11.1](docs/releases/1.11.1.md) — 2026-12-05
- [1.11.0](docs/releases/1.11.0.md) — 2026-12-05
- [1.10.0](docs/releases/1.10.0.md) — 2026-11-25
- [1.9.0](docs/releases/1.9.0.md) — 2026-11-24
- [1.8.0](docs/releases/1.8.0.md) — 2026-11-19
- [1.7.0](docs/releases/1.7.0.md) — 2026-11-12
- [1.6.0](docs/releases/1.6.0.md) — 2026-11-07
- [1.5.0](docs/releases/1.5.0.md) — 2026-11-03
- [1.4.4](docs/releases/1.4.4.md) — 2026-10-22
- [1.4.3](docs/releases/1.4.3.md) — 2026-10-18
- [1.4.2](docs/releases/1.4.2.md) — 2026-10-11
- [1.4.1](docs/releases/1.4.1.md) — 2026-10-10
- [1.4.0](docs/releases/1.4.0.md) — 2026-10-09
- [1.3.0](docs/releases/1.3.0.md) — 2026-10-05
- [1.2.0](docs/releases/1.2.0.md) — 2026-09-27
- [1.1.1](docs/releases/1.1.1.md) — 2026-09-17
- [1.1.0](docs/releases/1.1.0.md) — 2026-09-17
- [1.0.0](docs/releases/1.0.0.md) — 2026-09-07
- [0.9.0](docs/releases/0.9.0.md) — 2026-08-30
- [0.8.0](docs/releases/0.8.0.md) — 2026-08-22
- [0.7.0](docs/releases/0.7.0.md) — 2026-08-18
- [0.6.1](docs/releases/0.6.1.md) — 2026-08-16
- [0.6.0](docs/releases/0.6.0.md) — 2026-08-15
- [0.5.1](docs/releases/0.5.1.md) — 2026-08-13
- [0.5.0](docs/releases/0.5.0.md) — 2026-08-13
- [0.4.0](docs/releases/0.4.0.md) — 2026-08-12
- [0.3.0](docs/releases/0.3.0.md) — 2026-08-11
- [0.2.0](docs/releases/0.2.0.md) — 2026-08-10
- [0.1.0](docs/releases/0.1.0.md) — 2026-08-08
