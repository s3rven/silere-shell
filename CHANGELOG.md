# Changelog

Only work since the latest release is listed here. Completed notes move to
[`docs/releases`](docs/releases/) and stay linked at the bottom of this file.

Format is [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), with entries
grouped by the part of the shell they touch once a section runs long. Versions follow
[Semantic Versioning](https://semver.org/) loosely while in `0.x`: minor versions
change features, patch versions fix them. The updater follows signed stable tags; the
settings file carries its own `__version` and migrates separately.

## [Unreleased]

- A mistyped option to `silere update`, `status`, `log`, `stop`, `restart`, `use`, `link` or `uninstall` names that
  command's usage in one line, as the control commands do, instead of printing the whole help.
- While a web browser plays video or music, a notification keeps its usual timer however long since your last input,
  instead of waiting over the video for the pointer to move.
- Settings › System › Keybinds reads a hyprlang `workspace, -1` bind as going to the previous workspace, not to
  workspace -1.
- On niri, the workspace arrow points to a window that needs you on a monitor whose bar is off, as it does on
  Hyprland.
- A Hyprland submap entered on a monitor whose bar is off shows its name on the bar that is on.
- Two quick middle clicks on the volume or microphone widget step two outputs or inputs, not one.
- With Hover highlight on, widgets a click does nothing on (one keyboard layout, the indicators) no longer light up
  under the pointer.
- A notification that comes in your first minutes away and is still waiting when the session goes idle counts on the
  bell as missed.
- Notification timeouts wait while the calendar or a tray menu is open too, not only the menu and quick actions.
- A volume or brightness script replacing its notification no longer makes the cards below it dip and slide back.
- Turning on Do Not Disturb counts the notifications it files before they were ever shown on the bell as missed.
- Notifications waiting behind Show more while you are away are filed at idle with the rest, instead of staying up
  while newer ones went to History; those that came after your last input count on the bell as missed.
- A key or wheel step on the Night Light, display brightness or seek slider still applies when Escape or closing the
  menu follows it at once.
- Settings and History open at the height they closed at, instead of growing into place as the page fades in.
- An empty Wi-Fi list says No networks found instead of switching back to Searching every eight seconds.
- Now Playing says Stopped, not Paused, for a player that stopped with its track still loaded.
- A window, tray app or audio stream whose id is a file path no longer gets that file as its icon; a named pipe there
  stopped every icon and cover from loading until a restart.
- A notification icon name with a slash in it shows no icon: one climbing out of the icon theme to a named pipe stopped
  every icon and cover from loading.
- A cover on disk (up to 10 MB, as from the web) shows from Silere's own copy, so a player that swaps a named pipe in for it after the check can no
  longer stop every icon and cover from loading.
- Dismissing a notification closes it as its card starts to slide out, so a card cut off mid-exit (a monitor unplugged,
  nothing drawing) no longer leaves it open or brings it back on another monitor.
- A card dismissed before it finished appearing, by a script for one, no longer slides back in.
- A card folded away behind newer ones and back keeps its countdown instead of starting it over.
- Automatic update checks look at Flatpak apps again after the clock was set back, instead of waiting for it to catch
  up with the last check.
- After a long sleep, the menu's History count drops notifications past Keep history for as the menu opens.
- The clock no longer spins through the repeated hour when summer time ends, writing a warning to the journal every
  millisecond for that hour.
- After the laptop wakes, the battery's time left starts from the current draw instead of reading about 2.5 times off
  for five minutes, and Night Light catches up with the sun even when the laptop wakes offline.
- At a larger interface size, the bar's hover text (the battery estimate, device and network names) has room for as much
  as at 100% instead of a third less.
- Battery and temperature alerts read in sentence case, the same in a notification as on the OSD, and an app that fails
  to start says to run it in a terminal instead of blaming permissions.
- Settings hints point at pages and commands that exist (the screenshot folder, a blocked update, Matugen repair,
  another notification daemon), and Night Light and Do Not Disturb are named in Settings as on Home.
- The urgent arrow cuts a long scratchpad name with an ellipsis instead of mid-emoji, and a wired connection with a
  generic name reads Ethernet on the bar, as on Home.
- After a rollback, the notification names the release it went back to instead of a 40-character commit id.
- Notification history is saved at least every two seconds while notifications keep coming, so a logout in a flood
  no longer loses everything since it began.
- A track you pause from the bar or Now Playing, or one paused as headphones disconnect, stays on the bar until you
  play again or step away, instead of folding after 15 seconds with nothing left to resume it.
- Right-click the clock to open notification history, where its missed-notification bell leads, and again to close
  it; the clock stays marked while History is open, as it does for the calendar.
- On a computer without Wi-Fi, clicking the network widget with the cable unplugged shows Ethernet as Disconnected
  instead of a Home page with no network row.
- On a desktop, hovering the battery pill for a low mouse or keyboard names the device.
- On a laptop without power modes (TLP, auto-cpufreq), clicking the battery opens its details in Home.
- With the OSD off, a low battery sends a notification instead of nothing; only the critical level used to.
- Two browser tabs recording read as one app listening on the microphone widget, not two.
- The microphone widget and the apps listed under Input show muted or live by the microphone each app records from,
  so they no longer read Muted while an app hears an unmuted microphone.
- `silere mic mute` shows the same Microphone · Muted OSD as the mute key, so the OSD keeps its width.
- On Hyprland with `workspace_back_and_forth`, jumping to a window on the current workspace (a notification click,
  Now Playing) no longer flips to the previous workspace and back.
- The `media-changed` hook reports `stopped` for a player that stopped with its track loaded, and runs when a paused
  player stops.
- A hyprsunset started outside Silere (its own unit) takes Night Light's temperature when Silere finds it running,
  instead of keeping its own temperature while the switch reads on.
- Behind a sign-in page or with no internet, the updates widget no longer calls the package check broken, and the
  check waits for the network to clear before trying again.
- A settings file owned by root (after running Silere under sudo) no longer turns notification history and hooks off
  for the session.
- Settings no longer marks Devices as changed for a custom lock command or a display list that is folded out of sight.
- Searching Settings for roundness finds the Roundness row.
- Let critical through is greyed while popup notifications are off, since nothing can pop up past them.
- Switch animation and Notification pulse say they are off while Reduce motion is on.
- Icon size says it sizes the tray and workspace app icons.
- Undoing a settings reset in the menu removes its backup, so `silere reset --undo` no longer puts the older settings
  back over yours later.
- Updates install where an older qmllint is present (Fedora's Qt tools, Qt 6.10), instead of being refused as an
  update that does not load.
- The hints that the updater, the installer, `silere try` and `repair.sh` print quote the checkout's path, so they
  paste into bash, zsh or fish even with spaces or accented letters in it.
- Shell completion offers `--yes` only after `repair --apply` or `--undo`, and `run`'s two flags in either order.
- A notification that times out while you are away with browser music playing counts on the bell as missed.
- The menu opened from its keybind puts the focus on its tab, so the arrow keys move at once, as in Quick Actions
  and tray menus.
- Wi-Fi or Bluetooth blocked by the hardware switch keeps its row readable in Home; only the switch dims.
- With a bar on each monitor, an open tray menu lights its app's icon only on the bar it opened from.
- Greyed tray menu entries follow High contrast like every other disabled row.
- With Reduce motion on, Clear history and the widget reset no longer show a ring that sits full and never drains, as
  the power actions already did.
- Restore default settings asks you to Press again, as the power actions do, not Tap again.
- A bar widget stays marked while the menu it opened is open, as the clock and the tray already were.
- Quick Actions lights Power Mode for Power Saver as well as Performance, as Home does.
- Without JetBrainsMono Nerd Font, opening Settings no longer switches the shell to the first font installed (often a
  serif); another Nerd Font stands in.
- Choosing Mix while the Auto accent is on starts from the wallpaper's accent on screen, not an older custom colour.
- Reload palette shows only while the palette is missing or broken; a working one is followed as it changes.
- On niri, the window title stays while a Silere popup or a launcher holds the keyboard instead of folding away.
- Opening niri's overview no longer resizes every window into the bar's space and back.
- On niri, the `workspace-changed` hook gets a named workspace's name, as documented, not its number.
- A hook that leaves a program running in the background, such as a sound, costs about a tenth of the CPU while
  Silere waits for it to finish.
- A Do Not Disturb, idle, media, network, power or workspace change that comes during a notification flood still runs
  its hook once the flood passes, instead of being dropped.
- On niri, the installer's closing "or bind it" hint prints a niri bind instead of a command that breaks the config
  when pasted.
- With one monitor, the bar's system, network and temperature readers rest while a fullscreen game or film covers the
  bar, as they do in the overview.
- A computer with no CPU sensor Silere can read stops scanning for one every minute after five minutes.
- On a network without internet (a LAN-only one), the bar stops rechecking every 30 seconds after five minutes;
  opening the menu, or keeping Home open, still rechecks.
- On Fedora with tuned-ppd, the installer no longer lists power-profiles-daemon as missing and puts it in its
  install command, where it conflicts with tuned-ppd.
- `silere doctor` warns when a Bluetooth adapter is present but bluetooth.service is not running, which hides
  Bluetooth everywhere, and `silere toggle bluetooth` asks whether it is running.
- On a computer without a keyboard light, the open menu no longer looks for one every 15 seconds.
- After you stop another notification daemon, the warning that it owns notifications clears with the first
  notification Silere receives, instead of at the next tool scan.
- The Wi-Fi list leaves out saved networks that are not in range, which sat above the nearby ones and could only
  time out when clicked.
- A Wi-Fi password too short or too long for WPA says Wrong password at once instead of Failed after 20 seconds,
  and a network that leaves while you type its password says Out of range.
- A failed VPN request's error goes when the list closes, instead of showing every time it opens for the rest of
  the session.
- With the OSD off, the high temperature warning sends a notification at Hot above, as the low battery one does,
  instead of saying nothing until the critical mark 8° higher.
- Settings greys out weather on the bar while the clock is hidden in Show & order, where it cannot show.
- Searching Settings for accent lands on the accent swatches instead of flashing Source above them.
- On Hyprland with two monitors, moving a workspace to the other monitor marks the right workspace on both bars at
  once instead of at the next switch.
- With a custom menu key on Hyprland's Lua config, the installer no longer binds it over a key the config already
  uses (a bind on `mainMod`) or calls a free key taken because its letter appears in another line.
- With a single app in notification history, its page offers Mute too; it needed a second app before the rail
  appeared to pick from.
- Quick actions shows Airplane Mode only with both Wi-Fi and Bluetooth; with one radio it repeated that radio's row
  in the opposite state.
- A volume or brightness key with Home open but scrolled past its sliders shows the OSD instead of nothing.
- In the calendar, Tab skips the two back-to-today targets while today's month is already shown.
- Lock with no hyprlock, swaylock or gtklock installed waits for the screen to lock and sends Screen not locked when
  nothing answers, instead of leaving it unlocked without a word.
- A Wi-Fi password pasted with its line break joins instead of failing as a wrong password.
- The welcome notification waits until Silere receives notifications, so another daemon still running at the
  first login no longer takes it.
- The preview's and installer's hints print commands that work from where you ran them.
- A notification card you hovered stays open while the pointer is still on the stack, so the card below no longer
  slides away as you move to it.
- Do Not Disturb during scheduled quiet hours says until when, and Quick actions says where the schedule is set.
- Enter on a history entry with nothing more to show goes to its app, as on a popup card.
- Switching Wi-Fi off no longer makes the network widget pulse and say Disconnected; it says Wi-Fi off. A cable
  lost while Wi-Fi is off still reads as a lost connection.
- The network widget draws an empty Wi-Fi fan while Wi-Fi is on but not joined, and an unplugged cable on a
  computer without Wi-Fi, instead of the Wi-Fi off glyph for both.
- Off Arch, the package update widget draws a package, not the arrows the Silere update widget uses.
- The Bluetooth widget draws the connected glyph with several devices connected, not only a brighter colour.
- Show & order says Bluetooth service off (an adapter is there but bluetooth.service is stopped) instead of No
  adapter, Needs UPower for the battery without UPower, and that hiding the clock hides its status marks too.
- Notification history names the daemon that receives notifications instead of Silere, rather than promising
  they will appear.
- A settings.json that is not valid JSON at login says Silere started on its defaults and will not save over it.
- At a large interface size, Settings offers no Compact bar height that draws the same bar as Normal; tray icons
  grow with Icon size there, and the Show more chip grows with the type.
- The installer warns before starting Silere when another bar or notification daemon is still running, and names
  a bar its own systemd unit starts at login; so does `silere doctor`.
- History's quiet-hours band says until when, as Home and Quick actions do.
- Now Playing's Players list names each player as the header does, by its app's name rather than what it calls
  itself over MPRIS.
- Home's Disk reads the fuller of the root filesystem and the one your home folder is on, and names it when that is
  not `/`; a separate `/home` filling up shows there as it does in the low-disk alert.
- A bar click on the Wi-Fi or Bluetooth widget with its radio off opens the list once the switch turns the radio on.
- Night Light following the sun says when it starts warming (Sunset 18:30) during the day instead of 6500K, and
  Quick actions says Auto.
- After Enter on the calendar's Today or month title, Escape out of the power list, or Ctrl+Tab, the focus ring
  stays on what you pressed or moves with you, instead of going nowhere.
- A menu page opened from a keybind (`silere menu notifications`, `silere menu settings theme`) takes the keyboard
  on the rail, as Super + / does.
- Enter in Settings search hands the keyboard to the row it found, so the next key acts there.
- A plain Lock waiting to confirm says Locking… on its own row, not on Lock & sleep.
- `silere toggle dnd` during quiet hours says they still hold popups, and until when.
- A hook that exits with an error is named once in `silere log`; before, its failure left no trace.
- `silere doctor --json` lists a bar enabled as a user unit under `conflicts`, as the text report does.
- `silere settings --changed` with nothing changed, and a `silere settings` filter that matches nothing, say so on
  stderr, so a script reading the lines back gets none.
- Settings › System › Keybinds suggests a key for opening the newest notification.
- Ctrl+C on a focused history entry copies its title and text, for a sign-in code or an error to paste elsewhere.
- A fullscreen window over the bar also rests the clock's seconds, the Caps Lock reader and the sign-in page
  recheck, as it does the system monitor.
- On Hyprland, moving the pointer to another monitor, moving a workspace or toggling the scratchpad rebuilds the
  workspace and window lists once instead of twice.
- British, Irish, Indian, Australian and other day-first English locales date things day first (28 November), not
  in the US order.
- Home's week number follows Week numbers being off, and on a Sunday-first calendar a Sunday takes the week its row
  shows, in the caption and on Home as well.
- With a Bluetooth adapter but bluetooth.service stopped, Home shows the Bluetooth row saying so instead of leaving
  it out, and `silere toggle bluetooth` names the service or a missing adapter, whichever it is.
- Settings › System › Keybinds shows AZERTY, German and Nordic keys as their characters (Super + É), not as keysym
  names (Super + Eacute).
- On a computer without a backlight, Silere no longer suggests installing brightnessctl, and without a Bluetooth
  adapter no longer suggests blueman, in Settings, Show & order, `silere doctor` or the installer.
- `silere media play-pause`, `next` and `previous` act on the player the bar shows, for media keys that agree with
  it; a pause from there keeps the track on the bar, where one through `playerctl` folded it after 15 s.
- In the menu, Right on the side rail moves into the page (or its docked section or app list) and Left goes back;
  Home, End, Page Up and Page Down jump through notification history.
- On a touchpad, a two-finger sideways swipe dismisses a notification card, as dragging it does; an upright swipe
  still scrolls a stack that overflows.
- `silere get` and `silere set` take the quick actions by name: `silere set keep-awake on` or `silere set wifi off`
  sets one without flipping it, `silere get power-mode` reads one, and `quickActions get` and `set` do the same.
- A `started` hook runs once Silere is up, after a restart too, so a script can put back the bar marks a restart
  cleared.
- `silere brightness up`, `down` and a level move the backlight and every External brightness monitor together, as
  the bar's wheel does, so a desktop whose monitors answer over DDC/CI gets brightness keys.
- A keyboard light that was swapped while its level was being set says so, instead of blaming UPower permissions.
- The installer warns about another bar, or another Quickshell shell such as Noctalia, still running or holding
  notifications even when it does not offer to start Silere, and says why it did not.
- Rerunning the installer over an install that updates itself keeps it updating, also when you answer no to the
  signed release; it became a development checkout with self-update off.
- With a Quickshell older than the release needs, the installer leaves the signed-release step out and says why,
  instead of failing the whole install and blaming the connection.
- Closing the preview window ends `silere try` cleanly with its goodbye and install hint, instead of an error.
- On niri, the installer suggests wlsunset alone for Night Light, and a `NIRI_CONFIG` exported in a Hyprland session
  no longer sends the autostart line to niri.
- The installer carries settings, notification history and hooks into the new clone when `~/.config/silere-shell` is
  a link, as dotfiles managers make it.
- `silere reset` and `silere repair` take yes as well as y at their prompt.
- `silere install` prints the installer's full path, and says what `silere service install` is for.
- `silere doctor --json` names Silere as the notification owner when its path holds a space.
- `silere doctor` and its `--json` report give a package's own version, as `silere version` does, so an AUR `-git`
  build names its commit instead of the last release.

## Releases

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
