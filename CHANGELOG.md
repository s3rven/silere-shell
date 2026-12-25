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

- Looks: Current look, at the top of Settings › Appearance › Theme, changes the bar's shape and surfaces in one choice:
  Silere, Docked, Glass or Sharp. Save this look keeps your own under a name you type, colours included, and Previous
  brings back the last one you had not saved. `silere look <name>` switches from a terminal or a keybind.
- Popups on an app's page in notification history now has three choices: Normal, Muted, and Always, which shows that
  app through Do Not Disturb, quiet hours, fullscreen windows and calls. A shared screen still hides it.
- Default apps, on Settings › System › Devices: which app opens links, email, folders, images, video, music, PDFs, text
  and archives. A row shows once two or more installed apps can do it. Needs `xdg-utils`.
- A right-click on an empty part of the bar opens its settings there.
- Click the window title in the bar for that window's menu: send it to a workspace, float it, show it on every
  workspace, make it fullscreen, copy its app ID for a window rule, or close it.
- `silere indicator set ... --progress <0-100>` fills a ring round a script's mark in the bar. The Claude Code and Codex
  usage example draws one.
- [Coming from HyprPanel](docs/from-hyprpanel.md) says where each HyprPanel module, dashboard part and command went.
- The Disk list in Home and the system dropdown ejects USB drives and cards: click one, and it says when it can be
  unplugged, or that something still has it open. With the menu closed, a notification says so. Needs `udisksctl`.
- The battery dropdown names the busiest app while you run on battery. Click it for the list, and a program there to end
  it.
- A laptop that drains while plugged in, on a charger too weak for it, warns at the low and critical marks, and shows the
  battery in the bar. Nothing said so before the computer turned off.
- Now Playing has the volume of the app that plays, apart from the computer's. Its speaker mutes only that app.
- A click on the cover in Now Playing opens the player.
- Log out, Reboot and Power off say when an update is still being installed.
- A notification with a login code in it has a Copy button for the code.
- Keep Awake in Home names an app that holds the computer awake by itself, such as a video player, when the screen
  will not turn off.
- What you missed: rest on the clock's bell to see which apps wrote while popups were held back or you were away, such as
  `Mail 3 · Chat 1`. History marks each of those with a dot and counts them until you close the menu.
- A Wi-Fi network that wants a sign-in says so in a notification. Click it to open the network's page.
- Do Not Disturb in Quick Actions has the timer Home has: for an hour, or until quiet hours end.
- `silere menu power` opens the menu on its power list with Lock selected, for a key of its own; press it again, or
  Escape, to close. Settings › System › Keybinds offers it as a line to copy.
- Do Not Disturb, Night Light, Keep Awake, Presentation Mode, Airplane Mode, Wi-Fi and Bluetooth say what they did in
  the on-screen display when a keybind flips them, or why they could not. `silere set` stays quiet, for scripts.

### Changed

- A workspace a notification came from takes the accent colour until you go there or dismiss the notification. It
  replaces Notification pulse, which played for a second and was off to start. Notification mark, under Settings ›
  Widgets › Workspaces, turns it off.
- A battery running low, or a Bluetooth device at 20% or less, shows its number in the bar without a hover.
- Log out, Reboot and Power off keep their red icons, but their names are no brighter than Lock until you point at them.
- Sleep hibernates later where closing the lid is set to (`HandleLidSwitch=suspend-then-hibernate`).
- The Wi-Fi and Bluetooth dropdowns name what is connected once, on its own row, and their setup rows sit at the foot
  of the list.
- Rows in the dropdown lists show more clearly which one you point at, and which one you press.
- Weekends in the calendar are as bright as weekdays; they looked like days of the next month.
- The chosen output, input or display has its tick alone, without "Current" beside it.
- Hibernate in the power list locks the screen first, where Silere can confirm the lock.
- The microphone in the bar takes the volume widget's clicks: a right-click opens the inputs, their level and the apps
  listening, and a middle click opens the sound app.
- With under an hour of battery left, the bar shows the time beside the charge without a hover, such as `58% · 31m`.
- The critical battery alert says how long is left, and a last one at 5% says what the computer does when the battery
  runs out: turn off, hibernate or go to sleep.
- Now Playing shows a low tile with the app's icon while a track has no cover, in place of a full empty square.
- With the power list open, the page behind it dims as one piece; only some of its rows did.
- Quick actions put the capture tools on one row (Shot, Record, + Sound, Color and Text) in place of five, so the
  card is about a quarter shorter. Left and Right move between them.

### Fixed

- The media widget left the bar while music played, once a player chosen under Now Playing › Players was paused.
- A video file with no title tag showed as "VLC media player". It goes by its file name now.
- One failed request took the weather off the bar for half an hour. It is asked for again after five minutes.
- App name in the window title, and the title's menu, called a game run through Proton or gamescope "steam_app_0" or
  "gamescope". They go by the window's title now.
- On a docked laptop with the lid closed, brightness read and moved the panel nobody could see. It is the monitor's now,
  with External brightness on.
- Muting the microphone in a call that uses another one than the default said Muted while the call still heard you. The
  bar's microphone and `silere mic mute` now act on the one being recorded.
- Bluetooth's line read "Not connected" while a device was connecting or after it failed, and "2 connected" with two.
  It names them now, with their charge.
- A day with five events or more showed its three earliest in the calendar and no way to the rest. Click "and 3 more".
- Event times in the calendar follow the 12 or 24-hour clock setting, whatever khal's own format is.
- Two mails in Thunderbird, or two disks in udiskie, shared one card whose buttons only worked for the newest. Each has
  its own card now.
- KDE Connect put every chat of a phone app in one card titled with the app, and Reply reached only the last one. Each
  chat has its own card with its name now.
- OBS with audio monitoring on counted as a call, and held notifications back for as long as it was open.
- UPower 1.91.4 and later made a laptop's one keyboard light show as two in Settings › System › Devices.
- `silere doctor` and the installer give the command to type when nothing starts Silere, another program holds the
  notifications, or `silere` is not on your PATH. `silere help` names the screenshot commands.
- Lines copied from Settings › System › Keybinds could do nothing when pressed, as the compositor often starts without
  `~/.local/bin` on its PATH. They name the script in full now, as the binds in the scripting guide do.
- An app that sends its id for its name, such as io.github.someone.Mail, goes by its launcher's name on cards and in
  history.
- Choosing another account in the password dialog said "That password didn't work" before one was typed.
- A Bluetooth mouse low on charge warned again every time it woke up. A device warns once until it is charged.
- Music that played when the computer went to sleep from Silere's menu played on, out loud, at the next wake. It is
  paused first. `silere media pause` does the same for an idle daemon. Unplugging headphones no longer pauses a phone
  playing through KDE Connect.
- The output list and `silere volume next` offered HDMI outputs with no monitor on them, as most Intel laptops list, and
  the key got stuck there. Outputs and microphones with nothing plugged in are left out.
- On battery the bar redraws about half as often at rest: the system monitor looks every five seconds until you hover it
  or open Home, and the clock's digits change without their roll while nobody is at the computer.
- With Home open on a laptop with a keyboard light, a dozen short processes ran every three seconds to follow it.
- With WirePlumber 0.5.18 or newer, an Intel laptop's HDMI outputs were listed by the sound chip's name again, cut before
  the part that tells them apart. A monitor's or TV's output now goes by its own name, such as `DELL U2723QE`.
- A monitor whose brightness control you switched off had it on again once a dock brought it back on another connector.
- At a UI scale of 125% and some others, Quick Actions cut "Off" to "O…".
- Notification cards had a blurred top and bottom line on a screen at 125%.
- Icons stood a little to the right of the row above in the dropdowns, and the processes under CPU and Memory had their
  figures and arrows in other columns than the rows around them.
- A Wi-Fi network saved in another desktop with its password kept for you only, as Plasma does, read "Wrong password" for
  the right one, every time. Silere asks for it once and saves it with the network.
- An enterprise network whose password was refused only tried the same one again; a click now opens the network editor.
- The first press of a brightness key after half a minute of reading or watching showed no OSD.
- The warning at 5% battery was lost when the reading had ticked up a point after the critical one.
- A running virtual machine was shown as a VPN.
- A mistyped password on a new Wi-Fi network left the network saved with it, so the next click joined with the wrong
  password again. The Wi-Fi list also keeps its networks for the next time you open it, and looks for ten seconds
  before it says there are none.
- A volume or brightness key pressed at 100%, or at the bottom, showed no OSD and seemed dead.
- The visualizer went away for a few seconds after a short pause, or between two tracks.
- The visualizer behind the bar's track title was much too faint on a bar with an edge gap, such as the Glass look.
- Now Playing moved its buttons down under the pointer when a cover from the web arrived.
- On Hyprland, opening a notification or the playing track could raise another window of the same app: titles were
  matched as they were when the window opened.
- On niri with two monitors, an open menu closed when the focus came back to its monitor.
- A bar that had tightened itself stayed tight after its widget gap was made smaller.
- Ending a program from the CPU or memory list offered Force quit at once, so a double-click could kill it before it
  saved.
- The arrow keys stopped at most rows of the menu and did nothing in a calendar just opened. Up and Down now go
  through every row, and Left and Right adjust a slider or move along a row of buttons.
- On Home, Escape or the mouse's back button closed the whole Wi-Fi list instead of the password row.
- An alert that replaced the only card on screen, such as a battery warning counting down, vanished while the menu or
  another panel was open.
- A reminder or critical alert still on screen when Silere restarted or the computer shut down was lost. It is now in
  History.
- With the pointer resting on the notifications, a volume or brightness script's card disappeared for two seconds at
  each press.
- The missed count now matches History: an alert repeated word for word counts once and a song change not at all, and
  it also counts what arrives with popups turned off or waits as a screen share starts.
- A scan sent the Wi-Fi list back to the top and moved networks and devices under the pointer. The order holds while
  you point at the list or walk it with the keyboard, and what a scan finds joins at the end.
- The process list opened as one line and grew to full height a second later, and shrank back as it closed. It opens
  full, and its order holds while you point at it.
- A click on a bar icon did nothing when the pointer moved a few pixels before the button came up.
- A click just beside a notification's X opened the app. It closes the notification now, in history too.
- Stepping to another month took today's events off the calendar and resized it under the arrow. A long day now leads
  with what is still to come, what is over goes quiet, and a free day shows the next one with an event.
- Apps listening to the microphone looked switched off in its dropdown.
- Dividers in the sound and brightness lists, and the battery's chart and figures, line up with the text above them.
- Without a cover, the media icon in the menu's rail was a grey note in a box, even on its own page. It stands and
  lights up like the other icons there now.
- The Disk list missed a USB drive plugged in while it was open.
- "Do Not Disturb" broke onto two lines in Quick Actions while a screen was shared.
- Dismiss all and Show more, above and below a stack of notifications, are the same size.
- Reply had a row of its own under a notification's other buttons, and opening it slid one of those under the pointer,
  where a double click pressed it. It shares their row, and the reply field takes their place.
- The first Wi-Fi list after a login or a change of network said "Searching for networks…" for half a second while
  connected.
- The title of notification history sat a few pixels to the left of the titles on Home and Now Playing.
- Dismissing a single notification from a keybind made Dismiss all appear above it and pushed it down on its way out.
- A middle-click in notification history found nothing for a program that sends under its own name from a terminal, and
  picked any window of an app with several. It now goes to the window that sent the notification, and starts an app that
  is closed to the tray.
- A second script mark set in the bar, or one cleared, pushed the widgets beside it across in one jump. Each mark now
  folds in and out as other widgets do.
- After a kernel update and before the restart, Arch has no module left to encrypt Wi-Fi with, and every join failed as
  "Wrong password"; retyping it replaced the right one. The list now says "Restart first" and leaves the password alone.
- A saved Wi-Fi network whose password was refused opens its password field at once; it took another click.
- The CPU and memory lists count Firefox's and its relatives' tab processes as the browser. They were a second row,
  "Isolated Web Co", which hid what the browser holds, and End on it crashed every tab.
- On niri, Settings › System › Keybinds offered three lines on keys niri's own config already holds, and niri refuses
  a config that binds a key twice. It offers free ones, and says where to paste the line.
- The VPN list no longer offers Disconnect on a tunnel another app runs, such as Tailscale's: NetworkManager forgets
  it once disconnected there, so nothing could connect it again. The bar and Home still show it.
- `silere try` without a Nerd Font names the command that downloads one.
- Restarting or updating Silere while recording the screen could leave a video no player opens. The recording now ends
  there and plays.
- Closing the menu while a Bluetooth device was pairing left it paired but not connected. It connects now, and a
  pairing, a connection or a VPN that fails with the menu closed says so in a notification.
- On Hyprland, connecting headphones no longer sets the Keyboard widget to the first layout: their buttons count as a
  keyboard there.
- `silere repair` and `silere reset` took a hand-written `defaults.json` away as a stray file; the installer now
  carries it over too.
- Keep history for says that a shorter time deletes older notifications before you pick one, and Restore default
  settings that it keeps the newest 20.
- On Sway, workspaces show in number order; they followed the order they were opened in. The installer ignores a
  Hyprland or niri config left on disk and gives Sway's start line after a TTY login too, `silere doctor` names a
  mako or Waybar line in the Sway config, and `silere uninstall` names your own start line. Sway and labwc are no
  longer offered hyprsunset, which cannot run there.

## Releases

- [1.13.0](docs/releases/1.13.0.md) — 2026-12-21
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
