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

- A double-click on the volume pill mutes or unmutes.
- The scripting guide shows how a Claude Code alert brings up its terminal when clicked, through the `sender-pid` hint.
- The Disk row opens a list of mounted local filesystems and their free space in Home and the system dropdown.
- The keyboard layout pill offers a picker when three or more layouts are configured.
- The installer can create a Hyprland or niri starter config before first login. Its terminal key opens the first
  terminal you have installed.
- A Nix flake with a package and a Home Manager module, `programs.silere-shell`, that starts Silere with your session.
- `~/.config/silere-shell/defaults.json` sets Silere's defaults for a configuration manager, and the Home Manager
  module writes it from `programs.silere-shell.settings`. Settings still saves your own changes, and a reset goes
  back to the declared defaults. A read-only `settings.json`, such as a Home Manager link, now says so in Settings
  and points there, instead of "Could not save settings".
- On niri, Settings › System › Keybinds offers Silere's shortcuts as niri binds to copy.
- Quiet hours can be paused from Home's Do Not Disturb options and from the Notifications page, not only Quick actions.
- On a computer without a battery, Home shows a wireless mouse or keyboard's charge, and its fold lists each one.
- Clicking the notice for a new release opens the update page in Settings.
- `silere update` lists the waiting release's notes before the line that installs it.
- Now Playing shows the cover embedded in a music file that mpv plays through mpv-mpris; before, it showed mpv's icon
  unless a cover file sat beside the track.
- After an update, the new release names itself in a notification when it starts, and a click shows its release
  notes; before, a restart by the service said nothing. Settings › System › Overview keeps the installed release's
  notes under Release notes.
- Optional features in Settings › System › Overview names a stopped Bluetooth service and the command that starts it.
- The uninstaller names any notification daemon still masked from setup, with the command that unmasks it.
- The installer names swaybar as another bar, and `silere doctor` finds a Sway or labwc start line.
- The installer's optional tools include grim, slurp, wf-recorder, hyprpicker, tesseract and wl-copy, so the package
  line it prints also covers screenshots, recording, the colour picker and Copy Text.

### Changed

- Now Playing says when a cover is missing only because Cover art from the web is off, with a button to that setting.
- Settings search finds more everyday words, such as internet, upload, language, upgrade, unmute and color picker.
- A notification whose title only repeats the app's name, as kitty's finished-command alerts do, shows its message
  as the title, on its card and in history.
- The docs and the installer start Silere with `silere restart`, which keeps it running after the terminal closes.
- The Notifications badge on the menu rail counts missed notifications, not everything in history.
- Lock & sleep is left out of the power list where the compositor cannot confirm the lock.
- The popup stack's Clear all is now Dismiss all; the cards stay in History.
- On a floating bar, the switch under Settings › Bar › Underline reads Outline, and searching "outline" finds it.
- Settings search understands everyday phrases such as "turn off notifications", "night mode" and "blue light filter".
- The network editor rows read Open editor, and both name it Advanced network settings.
- Low battery alerts read "15% · 1h 20m left", and the battery dropdown marks a throttled Performance mode.
- Confirming an update says Silere restarts to install it.
- The preview lists brightness and power mode among the controls that change your computer.

### Fixed

- With the Nix or AUR package, `silere status`, `run` and `restart` name another running copy's own `silere stop`
  instead of `silere use`, which a package refuses.
- Persistent Chromium web notifications respect Do Not Disturb and muted apps. A reminder still stays up until dismissed when allowed.
- Web notifications from Chrome and the browsers built on it show the site after the browser's name, instead of as
  the first two lines of the message, and leave out the browser's Settings button.
- Notification History keeps the website name with web notifications and can find it in search.
- Notifications show a picture the app saved to a file, such as a web page's icon or a screenshot from hyprshot or
  grimblast, instead of the app's logo. Silere shows its own copy of the file, as it does for a player's cover.
- A Flatpak app's notifications sent through the desktop portal carry its name, so History no longer files them
  under Unknown and muting one no longer mutes them all.
- Running the installer again offers the folder Silere was installed to, instead of cloning a second copy.
- A new notification brings the popups to the screen in use, even while an earlier card stays up on another.
- Escape in a bar widget's dropdown first closes what you unfolded, such as a Wi-Fi password, then the dropdown.
- `silere update --apply` with no release waiting says so instead of reporting a failed update.
- The installer no longer asks for a second menu bind where one is already bound, as in the niri starter config.
- A pinned player that is paused no longer hides Now Playing while another one plays.
- Log out, Sleep and Night Light in the preview say they don't work there instead of doing nothing.
- The crash notice and the recording and Bluetooth failure notices say what to do next.
- Weather in a UTC time zone says it needs a time zone named for a city.
- `silere lock sleep` on Sway and labwc gives the real reason it is unavailable.
- The scripting recipes no longer print "ok" or log their hooks as failing.
- Install, troubleshooting and keyboard docs match what the commands and keys do.

## Releases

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
