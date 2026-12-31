# Installing Silere

[All docs](README.md) · [Everyday use](usage.md) · [Companions](companions.md) · [Troubleshooting](troubleshooting.md)

## Requirements

You need Hyprland or niri, `git`, and Quickshell 0.3.2 or newer, built against at least Qt 6.10. The one-line
installer also needs `curl`. Other Wayland compositors work with a little less: Silere reads their workspaces
through the standard ext-workspace protocol (Sway 1.12, labwc, Mango and others), shows no app icons on them, and
the installer prints the start line for you to add to the compositor's startup. On Sway, also remove the `bar { }`
block from `~/.config/sway/config`, or swaybar draws beside Silere's bar.

Umbriel 1.1 or newer has the workspace app icons, the overview, submaps and the window actions too. The installer
prints its two lines for `~/.config/umbriel/config.toml`: the start line, under `[general]`, and the menu's key, under
`[keybinds]`.

```bash
sudo pacman -S --needed quickshell git curl ttf-jetbrains-mono-nerd   # Arch and its derivatives
sudo apt install quickshell qml6-module-qtquick-effects git curl      # Debian 14 and unstable, Ubuntu 27.04
sudo dnf copr enable errornointernet/quickshell && sudo dnf install quickshell git curl   # Fedora
sudo xbps-install -S quickshell git curl                               # Void
```

Only the Arch line brings a Nerd Font, which Silere's icons need. Elsewhere the installer offers to download one;
to have it for the preview too, run `bash silere-shell/scripts/install.sh --font` after cloning.

Debian and Ubuntu's `quickshell` package does not pull in `qml6-module-qtquick-effects`, which Silere needs.
Debian 13 backports and Ubuntu 26.10 ship Quickshell 0.3.0, which is too old, and Fedora's own package is older
still, hence the COPR. Elsewhere, follow [Quickshell's install guide](https://quickshell.org/docs/v0.3.2/guide/install-setup/).

Every change runs the full behaviour checks on Arch. Every week, and on any installer change, Debian unstable and
the current Fedora install Quickshell as shown above, then run the installer's plan, `silere doctor` and the QML
type-check; Fedora also builds and installs the package.

## Try it without installing

```bash
git clone --depth 1 https://github.com/s3rven/silere-shell
bash silere-shell/scripts/silere try
```

This opens Hyprland or niri in a window, with Silere inside it on a private session bus and with its own settings,
state, cache and runtime folders. It needs `dbus-run-session`, `setsid`, and Hyprland or niri installed; on another
compositor, `bash silere-shell/scripts/silere run` shows Silere on your own desktop until Ctrl+C. Inside the window,
Alt+1 to Alt+5 change workspace, Alt+Return opens a terminal and Alt+M opens the menu. Sound, network, Bluetooth,
screen brightness and the power mode are your real ones, so their controls work. Apps on your desktop don't reach the
preview: start one from its terminal to see the tray and media. The preview can't lock or suspend your session, and it leaves keyboard
lighting, external monitor brightness and the battery's charge limit alone. Closing the window ends it and deletes
its files. Once Silere is installed, the same preview is `silere try`.

## Install

Run the installer as your normal user, inside your compositor's session, or from a TTY once a Hyprland or niri
config exists:

```bash
curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash
```

Piped like this, it downloads a temporary copy of Silere, runs that copy's installer and deletes it afterwards.
To read the installer first, run it from a clone:

```bash
git clone https://github.com/s3rven/silere-shell
cd silere-shell
bash scripts/install.sh
```

After its checks, the installer asks once whether to use the recommended setup. Yes takes the default answer to
each question that follows and prints it; no asks at every step. It:

- checks every QML module Silere imports and names any that are missing
- offers to download JetBrainsMono Nerd Font when no copy is installed
- puts a checkout in `~/.config/silere-shell` (or `$XDG_CONFIG_HOME/silere-shell`), or a path you choose, and
  offers to leave it on the latest signed release
- offers to link the `silere` command into `~/.local/bin`, with bash and fish completions
- offers to wire Silere's template into Matugen's config, if Matugen is installed
- backs up each file before it edits it
- offers the autostart line: `hl.on("hyprland.start", ...)` in `hyprland.lua` (`exec-once` in a `.conf`), or
  `spawn-at-startup` in niri's config. A Lua edit is checked with `Hyprland --verify-config` and taken back if
  Hyprland rejects it; niri's edit is checked with `niri validate` before it is written. A Lua config ending in
  `return` gets the line to add yourself
- on Hyprland, offers Super + / for the menu unless that key is taken, with Print for a screenshot when grim and
  slurp are installed and nothing holds that key, and offers to turn off Hyprland's fade on
  Silere's popups, which animate themselves, unless your config already sets how Silere's layers animate. On
  niri it prints the menu bind to put inside your `binds` block
- with a Lua config, offers Silere's window motion (default no): `hyprland/silere-motion.lua` sets the window,
  workspace and focus animations to the shell's pace and works around two Hyprland 0.57 animation faults.
  Anything your config sets after that line wins
- names each line of your Hyprland or niri config that still starts another bar or notification daemon
- offers a daily check for new Silere releases (default no; Daily shell update check in Overview turns it on later)
- offers to start Silere, when it runs inside a Wayland session

### Starting from an empty config

Before your first login, the installer can create a starter config for Hyprland 0.57 or later or niri 25.05 or later.
Use `--starter hyprland` for Hyprland or `--starter niri` for niri:

```bash
curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash -s -- --starter hyprland
```

The starter starts Silere at login and binds its menu, quick actions, calendar, notifications, lock and media keys.
Its terminal key opens xdg-terminal-exec, or the first of kitty, foot, ghostty, alacritty, wezterm and konsole you have.
The installer wires those commands to the checkout you choose with `--dir` and refuses to replace an existing config.
For a compositor you already use, run the usual installer to add Silere to your config.

You can also copy the pieces you want from the [Hyprland starter](../examples/hyprland/hyprland.lua) or the
[niri starter](../examples/niri/config.kdl). Both use kitty and expect Silere in `~/.config/silere-shell` when copied by
hand. The launcher is hyprlauncher on Hyprland and fuzzel on niri. Change those commands to the ones you use.

### With Nix

Silere's flake builds it with Quickshell from nixos-unstable; the one in NixOS 25.11 is too old. If Silere's
installer set it up before, run `silere uninstall` first: it takes out the autostart line and the service that would
otherwise start a second copy or stop Home Manager from writing its own. Then, with Home Manager, add the flake to
your inputs and turn the module on:

```nix
# flake.nix
inputs.silere-shell.url = "github:s3rven/silere-shell";

# your Home Manager configuration
imports = [ inputs.silere-shell.homeModules.default ];
programs.silere-shell.enable = true;
```

If your system follows nixos-unstable, also set `inputs.silere-shell.inputs.nixpkgs.follows = "nixpkgs";`, so
Silere's Quickshell uses the same Qt as the rest of your desktop.

This installs `silere` with its completions and JetBrainsMono Nerd Font, and starts Silere with your graphical
session through its user service, which restarts it after a crash. Home Manager's Hyprland module starts that
session by default, and so does `niri-session`. If yours doesn't, set `programs.silere-shell.systemd.enable = false`
and start Silere from your compositor's config with `silere run --startup`. `programs.silere-shell.settings`
sets Silere's defaults, by the keys `silere settings` lists, such as `{ barFloating = false; }`. Changes made in
Settings still win, and a reset goes back to yours ([Settings](usage.md#settings)). Bind the menu as
[Keybinds on Hyprland](scripting.md#keybinds-on-hyprland) shows; on niri, `silere menu`.

Without Home Manager, add `inputs.silere-shell.packages.${pkgs.stdenv.hostPlatform.system}.default` to
`environment.systemPackages`, or run `nix profile add github:s3rven/silere-shell`, and start it from your
compositor's config with `silere run --startup`. The icons need a Nerd Font: add `pkgs.nerd-fonts.jetbrains-mono` to
`fonts.packages`. To look first, `nix run github:s3rven/silere-shell -- try` opens the preview.

For colours from your wallpaper, run the installer's Matugen step once, which copies Silere's template into
`~/.config/matugen/templates` and adds it to Matugen's config:

```bash
bash "$(dirname "$(readlink -f "$(command -v silere)")")/install.sh" --repair-matugen
```

If Home Manager writes your Matugen config, add the entry there instead: `input_path` is
`"${config.programs.silere-shell.package}/share/silere-shell/assets/matugen-theme.json"` and `output_path` is
`~/.config/matugen/silere-shell.json`.

The flake follows `main`; a release tag pins it, such as `github:s3rven/silere-shell/v1.15.1`. Silere's own updater stays off, and
`nix flake update silere-shell` updates it.

### As a Fedora package

There is no Silere repository for dnf yet, so build the package from a checkout. It takes a few seconds and compiles
nothing:

```bash
sudo dnf copr enable errornointernet/quickshell
sudo dnf install make rpm-build git
git clone https://github.com/s3rven/silere-shell && cd silere-shell
make -f .copr/Makefile rpm
sudo dnf install rpmbuild/RPMS/noarch/silere-shell-*.noarch.rpm
```

If you cloned it for the preview, run `git fetch --unshallow --tags` in that folder instead of cloning again: the
package's version comes from the tags.

dnf brings Quickshell and what the widgets read (NetworkManager, BlueZ, UPower, PipeWire's tools). Silere lands in
`/usr/share/silere-shell` with the `silere` command, and its own updater stays off: pull and build again to update.
Fedora packages no Nerd Font, so run `bash /usr/share/silere-shell/scripts/install.sh --font` once. Start it from
your compositor's config with `silere run --startup`, or now as [First start](#first-start) says.

## First start

Stop your old bar and notification daemon (waybar and mako or dunst, for example, or another Quickshell shell),
then run:

```bash
silere restart
```

It starts Silere in the background, so the terminal can close; `silere run` keeps it in the terminal with its log
until Ctrl+C. The installer and `silere doctor` name any other bar still running, the lines in your compositor
config that start one at login, and a notification daemon D-Bus would start on its own, with the command that
keeps it off. [Coming from Waybar](from-waybar.md) says where each of its modules went.

If `silere` is not found, run it by its full path, `~/.config/silere-shell/scripts/silere restart`, or the path the
installer printed. The bar should appear; click the active workspace for the menu, or the clock for the
calendar. [Everyday use](usage.md) covers the rest. `silere stop` stops it and `silere restart` starts it again.
If it does not appear, run `silere doctor` and see [troubleshooting](troubleshooting.md).

## Installer options

| Option | What it does |
|---|---|
| `--dry-run` | Lists every file it would create or edit and every line it would add, then exits without writing anything. It answers as an unattended install does, so it shows the fullest plan. |
| `--dir PATH` | Installs to another directory. Quote a path with spaces. |
| `--yes` or `-y` | Accepts the default answers without a terminal. |
| `--no-start` | Leaves starting Silere for later. |
| `--starter hyprland` or `--starter niri` | Creates the selected compositor's starter config if none exists. Also works from a TTY. |
| `--check` | Runs the read-only diagnostics, as `silere doctor` does. Use it alone. |
| `--font` | Downloads JetBrainsMono Nerd Font if none is installed, and nothing else. Use it alone. |
| `--repair-matugen` | Rewires Matugen without reinstalling, writing only Silere's template and its marked block in `config.toml`. Use it alone. |

For a dotfiles script or another unattended setup:

```bash
bash scripts/install.sh --yes --dir "$HOME/.config/silere-shell" --no-start
curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash -s -- --yes --no-start
```

`--yes` still backs up what it edits. Questions that default to no stay no, including the update timer and
installing with no Wayland session, and an unattended install never starts the shell.
`SILERE_ASSUME_YES=1` works the same as `--yes`. `bash scripts/install.sh --help` lists the environment
variables, such as `SILERE_MENU_BIND_KEY` for another menu key.

## Fonts

Silere draws its glyphs from JetBrainsMono Nerd Font. If it is missing, the installer offers to download a
pinned release, checks it against a known SHA-256 and refuses a mismatch. The font goes to
`~/.local/share/fonts/JetBrainsMono`. Any other Nerd Font you have shows up in the font picker under
Settings › Interface. `bash scripts/install.sh --font` does that download alone; a package install on a
distribution with no Nerd Font package runs it from `/usr/share/silere-shell`.

## Optional tools

These tools enable optional features. Without the tools a feature needs, its widget or control is hidden or
marked unavailable. `silere doctor` names missing tools and suggests packages where it knows their names.
[Companions](companions.md) covers the launcher, lock screen, idle and wallpaper tools.

| Tool | Enables |
|---|---|
| `pipewire` + `wireplumber` | volume, outputs and inputs, per-app volume |
| `upower` | battery details, the charge limit and keyboard lighting where supported; the last two also use `busctl` |
| NetworkManager, or `iwd` with `iwctl` | the network widget and Wi-Fi controls. With iwd alone there is no VPN list and no "Sign in needed", and your user has to be in the `network` or `wheel` group |
| `nmcli` | the VPN indicator, saved VPN connections and hidden Wi-Fi networks |
| `brightnessctl` | brightness |
| `ddcutil` | external monitor brightness over DDC/CI; turn on External brightness under Settings › Devices |
| `hyprsunset` or `wlsunset` | Night Light (`hyprsunset` on Hyprland only) |
| `matugen` | colours from the wallpaper |
| `cava` | the audio visualizer; Silere writes its own temporary profile and leaves `~/.config/cava` alone |
| `curl` | cover art from the web, when that setting is on |
| `wpctl` + `pw-dump` | Listening and Calls modes on Bluetooth headsets |
| `powerprofilesctl` | power modes; a daemon on the same D-Bus API, such as `tuned-ppd`, works without it |
| `inotifywait` | the underline's screenshot flash (niri reports its own screenshots), and restarting a supervised shell onto a restarted Hyprland |
| `grim` + `slurp` | Screenshot in Quick actions; add `wl-copy` (wl-clipboard) to copy the shot |
| `wf-recorder` + `slurp` | Record Screen and Record with Sound in Quick actions |
| `hyprpicker` + `wl-copy` | Pick Color in Quick actions |
| `grim` + `slurp` + `wl-copy` + `tesseract` with a language pack | Copy Text in Quick actions |
| `udisksctl` (udisks2) | Eject on USB drives in the Disk list, and Open and Eject on the card of one you plug in |
| `khal`, set up with your calendars | events in the clock's calendar |
| `checkupdates`, `apt`, `dnf`, `zypper` or `xbps-install` | the package update count; `checkupdates` also needs `fakeroot` |
| `paru` or `yay` | AUR updates in that count |
| `hyprlock`, `swaylock` or `gtklock` | the Lock action; without one, Lock asks `loginctl lock-session`, which locks only if an idle daemon answers it |
| `pwvucontrol` or `pavucontrol` | sound settings, from a middle click on the volume widget or the microphone |
| `nm-connection-editor` or `nmtui` | advanced network settings; `nmtui` opens in a terminal |
| `blueman-manager` and a pairing agent | PIN and passkey pairing; see [Bluetooth pairing](troubleshooting.md#bluetooth-pairing-fails-for-a-passkey-device) |
| `systemctl` or `loginctl` | sleep, hibernate, reboot and power off |
| `hyprshutdown` | Log out on Hyprland closes your apps before the session ends |
| `notify-send` | capture and updater notifications; the shell's own alerts also go through `busctl` |
| `fc-list` (fontconfig) | finding installed Nerd Fonts for the font picker |
| `ssh-keygen` | verifying signed release tags; without it the installer stays on `main` and updates stop |

The installer also checks for `busctl`, `pgrep` and `timeout`. They ship with systemd, procps and coreutils,
and are listed only so a minimal system can see what is missing.

[Screenshots and recording](companions.md#screenshots-and-recording) explains where capture files go, how to
stop a recording and which language pack to install for Copy Text.

## Matugen

When Matugen is installed, the installer copies Silere's template into Matugen's templates folder and adds an
entry to `~/.config/matugen/config.toml` that writes `~/.config/matugen/silere-shell.json`. Silere watches that
file and recolours as it changes. Choose Wallpaper under Settings › Theme, then run Matugen on your
wallpaper as usual. If the file breaks, Silere keeps the last good colours, and Reload palette on the Theme page
reads it again. A package install prints the one command that sets this up, `install.sh --repair-matugen`.

Arch, Void and Nix package Matugen. Fedora, Debian and Ubuntu do not: `cargo install matugen` builds the same
release there. Without it Silere keeps its neutral theme, and `silere theme <image>` takes an accent from a picture.

## The silere command

The installer links `~/.local/bin/silere` to `scripts/silere` in your checkout, with bash and fish completions
down to setting names and values. `~/.local/bin` must be on your `PATH`; if you skipped the link, run
`scripts/silere link` from the checkout. `silere` alone lists every command, and `silere ipc` alone lists every
call the running shell answers. The [scripting guide](scripting.md) covers the commands that control the shell,
and [updates and recovery](updates.md) the ones that update it. `silere doctor`, the same check as
`bash scripts/install.sh --check`, looks over the whole setup and changes nothing.

## Crash recovery

After a crash Quickshell starts Silere again by itself, unless it crashed in its first ten seconds. To have it
restarted then too, install its user service:

```bash
silere service install --dry-run
silere service install
```

Then replace the Silere line in your compositor's startup with `silere run --supervised --startup`, so only one
start line remains; installing the service does not edit your compositor config. The service restarts a failed
run after a short delay, up to three times a minute. `silere service status` shows its state and
`silere service remove` stops and removes it. `silere stop` stops the service too, and it stays stopped until
`silere run --supervised`. To move a shell you started by hand under the service, run `silere stop`, then
`silere run --supervised`.

## Using another checkout

With an installed copy and a development clone side by side, `silere status` shows which one is running. To
switch, run the other copy's command:

```bash
/path/to/other-copy/scripts/silere use --dry-run
/path/to/other-copy/scripts/silere use
```

This moves the command link and its completions to that copy, points an existing service at it through a
drop-in, and restarts the shell. It checks the runtime, the session and the service first and changes nothing
if one fails. Your compositor's start line keeps its own path, so update it as the command reminds you.
`silere use /path/to/copy` switches back. A normal start keeps the loaded QML as it is while files change;
`SILERE_WATCH_FILES=1 silere run` reloads on every save, for development.

## Removing it

Run `silere uninstall`, or `bash scripts/uninstall.sh` from the checkout. It asks before removing each thing
the installer added: the blocks in your compositor config, the Matugen wiring, the update timer and the
`silere` command. Your checkout, settings, notification history, cover cache and the font stay. A package
install has no uninstaller: remove the package, and it prints what is left in your home folder to delete by hand.
