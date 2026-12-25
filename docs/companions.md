# Companions

[All docs](README.md) · [Installation](install.md) · [Everyday use](usage.md)

Silere draws the bar, notifications, the OSD and its menus. Launching apps, the clipboard, locking, idling and
the wallpaper are other programs' jobs, and none of them is required. This page names some that work well beside
Silere and how to connect them. The examples use Hyprland's Lua config and niri's config; put niri binds inside
your `binds` block.

## Launcher

Silere has no launcher and no command to open one. The example configs already bind one: Hyprland's SUPER + R
runs hyprlauncher and niri's Mod+D runs fuzzel. To use another, such as rofi, walker or Vicinae, change that
bind's command instead of adding a second bind on the same key; niri refuses a key bound twice and starts with
its default config instead.

```lua
hl.bind("SUPER + R", hl.dsp.exec_cmd("vicinae toggle"))
```

```kdl
Mod+D { spawn "vicinae" "toggle"; }
```

If your launcher has a Matugen template, add it to the Matugen config the installer wrote to, and it follows your
wallpaper, as Silere does when Settings › Appearance › Theme › Source is Wallpaper.

## Clipboard

Silere keeps no clipboard history. cliphist with wl-clipboard does, and some launchers, Vicinae among them, have
a clipboard view of their own:

```lua
hl.on("hyprland.start", function() hl.exec_cmd("wl-paste --watch cliphist store") end)
hl.bind("SUPER + CTRL + V", hl.dsp.exec_cmd("cliphist list | fuzzel --dmenu | cliphist decode | wl-copy"))
```

```kdl
spawn-at-startup "wl-paste" "--watch" "cliphist" "store"
Mod+Ctrl+V { spawn "sh" "-c" "cliphist list | fuzzel --dmenu | cliphist decode | wl-copy"; }
```

Both example configs use SUPER + V (Mod+V) for floating windows, so these take Ctrl as well.

## Calendar events

Set up khal to see your events in the clock's calendar. For Google Calendar or CalDAV, use vdirsyncer to
sync your calendars to the folders khal reads.

## Lock screen and idle

Silere draws no lock screen. Its Lock action, in the menu's power list, runs the first locker it finds:
hyprlock, swaylock or gtklock (off Hyprland, swaylock first). With none installed it asks `loginctl lock-session`,
which locks only if an idle daemon answers it. Settings › System › Devices picks a locker or a command of your
own. For a keybind, `silere lock` runs the same locker, and `silere lock sleep` is Lock & sleep.

Silere doesn't dim, lock or suspend when you are idle; an idle daemon does, such as hypridle on Hyprland or
swayidle elsewhere. Keep Awake and Presentation Mode hold the compositor's idle inhibitor while they are on, so
the idle daemon waits. A hypridle setup that locks after ten minutes, and before every sleep pauses
the music and locks:

```ini
# ~/.config/hypr/hypridle.conf
general {
    lock_cmd = pidof hyprlock || hyprlock
    before_sleep_cmd = $HOME/.config/silere-shell/scripts/silere media pause; loginctl lock-session
}

listener {
    timeout = 600
    on-timeout = loginctl lock-session
}
```

On niri, the same with swayidle:

```kdl
spawn-at-startup "swayidle" "-w" "timeout" "600" "swaylock -f" "before-sleep" "swaylock -f"
```

Lock & sleep, in the power list, suspends only once the session confirms the lock: Hyprland reports it itself,
and niri sets logind's lock flag. If no confirmation comes within ten seconds, the sleep is cancelled. Sway, labwc
and other compositors report neither, so there the power list leaves Lock & sleep out. Sleep suspends at once, so
let the idle daemon lock first, as `before_sleep_cmd` and swayidle's `before-sleep` do above.

### The laptop's power button

`silere menu power` can sit on the button itself, once nothing else acts on it first. logind powers off by default: put
this in `/etc/systemd/logind.conf.d/power-button.conf` and reboot.

```ini
[Login]
HandlePowerKey=ignore
```

niri takes the button over to sleep, so it also needs `disable-power-key-handling` in its `input` section. Then bind it:

```lua
hl.bind("XF86PowerOff", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere menu power"))
```

```kdl
XF86PowerOff { spawn "sh" "-c" "exec \"$HOME/.config/silere-shell/scripts/silere\" menu power"; }
```

Holding the button still cuts the power.

## Wallpaper and colours

Silere doesn't set the wallpaper. Any wallpaper tool works, such as awww, swaybg or hyprpaper, and Silere can
take its colours from the same picture in two ways:

- With Matugen, choose Wallpaper under Settings › Appearance › Theme and run Matugen whenever the wallpaper
  changes. The installer adds Silere's template to Matugen's config, so Silere recolours as soon as Matugen
  writes its palette, along with GTK, Qt and anything else you theme through Matugen.
- Without Matugen, `silere theme <image>` takes the accent from the picture and switches to the neutral theme.

A wallpaper script can do either after it sets the picture:

```bash
#!/bin/sh
awww img "$1" && matugen image "$1"    # or: && silere theme "$1"
```

Matugen colours your other apps the same way, through a template for each. Silere's installer adds only its
own. [matugen-themes](https://github.com/InioX/matugen-themes) has ready templates for GTK 3 and 4, kitty, foot,
Ghostty, Alacritty, Hyprland's and niri's window borders, Qt through qt6ct or Kvantum, and many more. Its README
gives the lines each one needs in Matugen's `config.toml`. Add them beside Silere's template, and one `matugen image`
recolours the whole desktop.

## Password prompts

Apps that need an administrator's password, through `pkexec`, a disk utility or a system setting, ask a polkit
agent for it. When nothing else answers, Silere does, in its own dialog, so a fresh Hyprland or niri setup needs no
extra agent. If your session already starts one (hyprpolkitagent, polkit-kde, polkit-gnome), that one keeps the job:
Silere looks once, ten seconds after it starts, and stays out; Settings › System › Devices names the one that answers.
To hand the prompts to Silere instead, stop starting the other agent and run `silere restart`.

## Night light

Install hyprsunset (Hyprland only) or wlsunset. Silere starts and stops it from its Night Light switch in Home
and Quick actions, so it needs no line in your compositor config. Settings › System › Devices picks one when you
have both.

## Screenshots and recording

Install grim and slurp, and Quick actions gets Screenshot: click a screen, or on Hyprland a window, to take all of
it, or drag a region. It is saved to your Pictures' Screenshots folder and copied to the clipboard (with
wl-clipboard), and its notification shows the shot. With Satty installed, the notification offers Edit. Install
wf-recorder, and Record Screen picks the same way; the recording goes to your Videos' Screencasts folder, and a red
mark with its length sits beside the clock until you click it. Record with Sound also takes what is playing (never
the microphone), so a clip of a video or a game keeps its audio. Install hyprpicker with wl-clipboard, and Pick
Color copies the color under the cursor. Install tesseract with a language (`tesseract-data-eng` on Arch) beside
grim, slurp and wl-clipboard, and Copy Text puts the words in a window or a dragged region on the clipboard: an
error in a dialog, a line in a video, text in a picture. It saves nothing, and its notification shows the first line
without keeping it in history. On Hyprland the installer offers Print for a screenshot. For a keybind of your own:

```lua
hl.bind("Print", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere ipc capture screenshot"))
hl.bind("SUPER + Print", hl.dsp.exec_cmd("$HOME/.config/silere-shell/scripts/silere ipc capture record"))
```

```kdl
Mod+Print { spawn "sh" "-c" "exec \"$HOME/.config/silere-shell/scripts/silere\" ipc capture record"; }
```

The full path works where `~/.local/bin` is not on the compositor's `PATH`, as after a display manager login.

To have the bar's line flash when a screenshot is saved, open Settings › Bar › Underline, turn on its first row (Outline
on a floating bar, Underline on a docked one), set Mode to Reactive and turn on Screenshots. niri reports its own screenshots; on Hyprland, Silere watches your Pictures
and Screenshots folders with `inotifywait`. A script can also flash it with `silere ipc screenshot flash`.

## Apps the bar opens

| For | Silere opens |
|---|---|
| Sound settings (middle-click volume or microphone) | pwvucontrol or pavucontrol |
| Network settings (right-click network) | nm-connection-editor, or nmtui in a terminal |
| Bluetooth settings (right-click Bluetooth) | blueman-manager; PIN pairing also needs an agent such as blueman-applet |
| System monitor (right-click the system monitor) | Mission Center, Resources, GNOME System Monitor or Plasma System Monitor, or btop or htop in a terminal |
| A terminal for those | xdg-terminal-exec, or the first of kitty, foot, ghostty, alacritty, wezterm and konsole |
| The audio visualizer | Cava, started only while the visualizer shows |
