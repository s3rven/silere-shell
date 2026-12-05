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

- Starter configs for a fresh Hyprland (0.57 and later) or niri: `examples/hyprland/hyprland.lua` and
  `examples/niri/config.kdl` start Silere and bind its menu, quick actions, calendar, notifications, lock and the
  media keys beside the usual window keys, with an idle lock one uncommented line away. The installer reads them as
  already set up. See [Starting from an empty config](docs/install.md#starting-from-an-empty-config).
- With weather on, the calendar shows the next four days under the hours: each day's sky, high and low. They
  come in the same request as today's reading.
- Take your setup to another computer: `silere settings export setup.json` writes the settings you changed,
  without this computer's displays and devices, and `silere settings import setup.json` shows what it would
  change before `--apply` makes it.
- The timer beside Keep Awake in Quick actions offers one- and two-hour holds.
- Pause the current quiet period from Quick actions. Resume quiet hours brings the schedule back immediately.
- A screenshot's notification shows the shot. It needs a notify-send with `--app-icon` (a recent libnotify);
  older ones show the card without it, as before.
- Record with Sound in Quick actions records the screen with what is playing, never the microphone, so a clip of a
  video or a game keeps its audio. Keybinds reach it with `silere ipc capture recordsound`.
- A script's bar indicator can respond to a click. End `silere indicator set` with `--click <program> [args...]`
  to attach a command.
- Test the microphone from Volume › Input in the dropdown or Home. The level meter runs until you stop the test
  or leave the input controls.
- The scripting guide ends with recipes: a word on screen when a long command ends (fish and zsh), a mark in the
  bar while a build or a GitHub Actions run goes on, a countdown, music pausing when you walk away, and a sound
  for notifications through the `notification` hook.
- The package update widget opens its own dropdown, as the other status widgets do: the pending packages with
  their new versions, Check and Update. It used to open Settings › System › Overview, which keeps the same card.
- The network widget's dropdown shows this computer's IP address on the network in use, with the interface's name;
  a click copies it. Until now only a VPN's address was shown.
- Copy Text in Quick actions puts the words in a window, a screen or a dragged region on the clipboard: an error in
  a dialog, a line in a video, text in a picture. It appears once tesseract is installed beside grim, slurp and
  wl-clipboard, reads in the languages tesseract has, and saves nothing; its notification shows the first line and
  stays out of history. `silere ipc capture text` runs it from a key, and Settings › System › Keybinds offers one.
- End a process from the system monitor's list: click a row under CPU or Memory (the bar widget's dropdown, or
  Home) and choose End, which asks every process under that name to quit. One still running after that offers
  Force quit. The list holds its order while a row is open, and Silere and the compositor have no End.
- Silere runs on Sway (1.12 or newer), labwc, Mango and other Wayland compositors, not only Hyprland and niri: it
  reads their workspaces and windows through the standard ext-workspace and foreign-toplevel protocols. There it
  shows no app icons on workspaces, cannot send a window to one, and leaves Lock & sleep off (nothing confirms the
  lock there), and the installer prints the start line for you to add to the compositor's startup instead of
  writing it.
- What clicks do, at the foot of Settings › Widgets › Show & order, lists each bar widget's click, right-click,
  middle-click and scroll. The welcome on a first start says where it is.
- Settings › System › Keybinds offers a key for a screenshot (Print), a recording and the color picker, as a line to
  paste, and names a bind that already runs one.
- On Hyprland the installer offers Print for a screenshot along with the menu key, when grim and slurp are
  installed and nothing else is bound to Print.
- docs/from-waybar.md says where each Waybar module, `custom/*` script and mako, dunst or swaync rule goes in Silere.
- Send one app's sound to another output: in the volume dropdown's Apps tab, the arrow beside an app's slider lists
  the outputs. The app stays there next time it plays, and its row names that output; pick the default output and it
  follows the default again.
- `silere indicator set` takes `--warn`, which draws the mark's glyph in the warning colour, and `--for <seconds>`,
  which takes the mark down by itself. docs/scripting.md has a worked example: Claude Code and Codex usage limits
  in the bar.
- Screenshot, Record Screen and Pick Color in Quick actions, each shown once its tool is installed (grim and slurp,
  wf-recorder, hyprpicker). Click a screen, or on Hyprland a window, to take all of it, or drag a region. A recording
  shows its length in red beside the clock; click it to stop. Keybinds reach them with `silere ipc capture
  screenshot`, `record` and `pick`.
- Battery details chart the last 24 hours of charge from UPower's own history, plugged-in time shaded behind the line;
  health, stored energy and power use share one line under it instead of a row each.
- Collapse tray, under the System tray row in Settings › Widgets › Show & order, folds the tray's icons behind an
  arrow that opens them on hover. Pin
  to bar, in an app's tray menu, keeps its icon out beside the arrow; the arrow lights up when a folded app asks for
  attention.
- Update your packages in your terminal from Settings › System › Overview. The bar pill shows progress for pacman,
  paru and yay.
- Right-click the clock to open notification history, where its missed-notification bell leads, and again to close
  it; the clock stays marked while notification history is open, as it does for the calendar.
- Ctrl+C on a focused notification history entry copies its title and text.
- On a touchpad, a two-finger sideways swipe dismisses a notification card, as dragging it does; an upright swipe
  still scrolls a stack that overflows.
- In the menu, Right on the side rail moves into the page, or into Settings' section list or notification history's
  app list, and Left from those lists returns to the rail; Home, End, Page Up and Page Down jump through notification
  history.
- `silere media play-pause`, `next` and `previous` act on the player the bar shows, for media keys that match it; a
  pause from them keeps the track on the bar, as the bar's own button does.
- `silere brightness up`, `down` and a level move the backlight and every External brightness monitor together, as
  the bar's wheel does, so a desktop whose monitors answer over DDC/CI gets brightness keys.
- `silere get` and `silere set` take the quick actions by name: `silere set keep-awake on` or `silere set wifi off`
  sets one without flipping it, `silere get power-mode` reads one, and `quickActions get` and `set` do the same.
- `silere set keep-awake 30m` keeps the screen awake for a set duration. Use whole minutes or hours, such as `2h`.
- A `started` hook runs once Silere is up, after a restart too, so a script can put back the bar marks a restart
  cleared.
- Settings › System › Keybinds suggests a key for opening the newest notification.
- Battery details offer Charge to full once while plugged in: the charge limit turns off and comes back on by itself
  when you unplug, also across a restart or shutdown in between.
- `silere lock` locks with the locker the menu's power list uses, and `silere lock sleep` suspends once the lock is
  confirmed, as Lock & sleep does, so a keybind can do either.

### Changed

- A title that scrolls, the track on the bar and in Now Playing or a window title under the pointer, fades out at
  its edges as it moves, instead of cutting a letter in half.
- Every reading in Home's System card and the system monitor's dropdown keeps its caption beside its name at the
  default text size; Memory moves to two lines only while swap joins it.
- The busiest process under CPU and in the system monitor's hover is named without its process ID.
- Record Screen in Quick actions no longer reads "Off" beside the other capture actions; while a recording runs it
  reads Stop Recording, with the recording's length.
- A new profile starts with the bar the README shows: floating at two thirds of the screen's width, with its
  outline, at the compact height, and with the system monitor's rings. Shell shadows stay off until you turn them on.
  A settings file from an earlier version keeps the bar it had (settings schema 7); Restore default settings in
  Settings › System › Overview moves it to the new look.
- Started by its user service, Silere reaches the screen about 0.14 s sooner: the launcher looks for other bars in
  one pass over the running processes instead of six, and only when someone at a terminal will read the note.
- A Bluetooth device at 20% or less shows its charge in amber in the Bluetooth list and on Home, as the bar's glyph
  does.
- Now Playing and its entry in the menu's rail show the player's own icon when a track has no cover; a player
  without one keeps the music note.
- The menu or quick actions opened from a keybind no longer ring the open tab or the first row before you press a
  key; the tab's selection already marks where the keys start, and the ring appears once they move.
- In Settings › Widgets › Show & order, a click on a widget's row opens its options under it (window title, system
  monitor, network, battery, tray); Workspaces, Clock, Media and Package updates lead to their pages. The
  Indicators page is gone, and `silere settings indicators` opens Show & order.
- The network, Bluetooth, brightness, battery and system monitor bar widgets open a small dropdown with just their own
  controls, not the whole menu; brightness's also holds Night Light, the battery's its power modes and the system
  monitor's the busiest processes.
- A click on the volume widget opens its dropdown: the volume, outputs, input and each app's volume. Middle-click now
  mutes, as in Plasma; pick another output from the dropdown.
- The menu, calendar, quick actions and tray menus grow out of the bar widget you clicked and shrink back into it as
  they close, their content fading in once the card has nearly reached its size. Opened from a key, they still drop
  in from the bar as before.
- A notification that waited while you were away for more than half a minute stays eight seconds once you are back,
  not two, so one that waited behind the lock screen is still there after you type your password.
- A volume boost above 100% set in another mixer, such as pavucontrol, stays on the speakers too; Silere's own
  controls still stop at 100%.
- While a web browser plays video or music, a notification keeps its usual timer however long since your last input,
  instead of waiting over the video for the pointer to move; one that times out while you are away counts on the bell
  as missed.
- More notifications you never saw count on the bell as missed: one that came in your first minutes away and was still
  up when the session went idle, those Do Not Disturb files before they were shown, and those filed from behind Show
  more that came after your last input.
- A notification that arrives while the pointer rests on the popup stack waits until the pointer leaves, two seconds
  at most, instead of pushing the card you were about to click out from under it; a critical one comes in at once.
- Notifications waiting behind Show more while you are away are filed at idle with the rest, instead of staying up
  while newer ones went to notification history.
- A track you pause from the bar or Now Playing, or one paused as headphones disconnect, stays on the bar until you
  play again or step away, instead of folding after 15 seconds with nothing left to resume it.
- During scheduled quiet hours, Do Not Disturb in Home and Quick actions, the band in notification history and
  `silere toggle dnd` say until when popups are held, and Quick actions says where the schedule is set.
- Lock with no hyprlock, swaylock or gtklock installed says Locking… on its row while it waits for the screen to lock,
  and sends Screen not locked when nothing answers, instead of leaving it unlocked without a word.
- Home's Disk reads the fuller of the root filesystem and the one your home folder is on, and names it when that is
  not `/`; a separate `/home` filling up shows there as it does in the low-disk alert.
- A bar click on the Wi-Fi or Bluetooth widget with its radio off opens the list once the switch turns the radio on.
- Night Light following the sun says when it starts warming (Sunset 18:30) during the day instead of 6500K, and Quick
  actions says Auto.
- British, Irish, Indian, Australian and other day-first English locales date things day first (28 November), not in
  the US order.
- With one monitor, a fullscreen game or film over the bar rests the bar's system, network and temperature readers,
  the clock's seconds, the Caps Lock reader and the sign-in page recheck, as the overview does.
- The installer warns before starting Silere when another bar, another Quickshell shell such as Noctalia, or another
  notification daemon is still running, and names a bar its own systemd unit starts at login; when it does not offer
  to start Silere it says why. So does `silere doctor`, its `--json` report's `conflicts` included.
- On a computer without a backlight, Silere no longer suggests installing brightnessctl in Settings, Show & order,
  `silere doctor` or the installer; without a Bluetooth adapter, `silere doctor` and the installer no longer suggest
  blueman.
- Every bar pill fades in and out at the same pace, the keyboard, system monitor, update and keyboard mode pills
  included.
- Home's CPU and Memory rows list the processes using the most of each, instead of opening the system monitor, which
  stays a row below the list; Battery shows a chevron for its details, as Home's other rows do.
- Settings search and notification history's search take the same corners as the cards around them, so Roundness
  reaches them.
- Mix, under Settings › Appearance › Theme › Accent, is one color field, hue across and intensity up: click where the
  color is, or drag. The arrow keys step hue and intensity.
- With Shell shadows on, the bar casts a deeper shadow that falls further below it, instead of one that faded out a
  few pixels from its edge.

### Fixed

- `silere doctor`, the updater and the installer ask which compositor runs in the shell's own order, so with niri
  nested in Hyprland they judge niri, as the bar does. `silere doctor --json` names any other compositor `wayland`.
#### Notifications fixes

- A notification that repeats word for word, such as an agent's "waiting for your input", no longer shows its text
  twice on the card it folds into; the card says how many came.
- A window, tray app or audio stream whose id is a file path no longer gets that file as its icon.
- A notification or player that points its icon or cover at a named pipe or a file that is not a picture no longer
  stops every icon and cover from loading until a restart; a cover on disk over 10 MB is skipped, as a web one is.
- A notification card cut off mid-exit (a monitor unplugged, nothing drawing) or dismissed before it finished
  appearing no longer stays open, slides back in or comes back on another monitor.
- A card that starts folding away behind newer ones and gets its place back before it is gone keeps its countdown
  instead of starting it over.
- Clicking a notification while a reply to it is half typed goes back to the reply, instead of opening the app and
  losing the draft.
- With the bar at the top, a notification stack scrolled down scrolls back up to a new card, as it already followed
  one with the bar at the bottom.
- Notification timeouts wait while the calendar or a tray menu is open too, not only the menu and quick actions.
- A volume or brightness script replacing its notification no longer makes the cards below it dip and slide back.
- A notification card you hovered stays open while the pointer is still on the stack, so the card below no longer
  slides away as you move to it.
- After a long sleep, the count on the menu's Notifications tab leaves out notifications older than Keep history for.
- Notification history is saved at least every two seconds while notifications keep coming, so a logout in a flood
  no longer loses everything since it began.
- With a single app in notification history, its page offers Mute too, instead of only once a second app arrives.
- On a narrow screen, searching one app's notification history puts Clear matches on its own line, so the app's name
  is no longer squeezed out beside Mute.
- Enter on a notification history entry with nothing more to show goes to its app, as on a popup card.
- An empty notification history, while another daemon receives notifications, names it and points to `silere doctor`
  instead of promising notifications will appear.
- The welcome notification waits until Silere receives notifications, so another daemon still running at the first
  login no longer takes it.
- After you stop another notification daemon, the warning that it owns notifications clears with the first
  notification Silere receives, instead of at the next tool scan.
- With the OSD off, a low battery and a CPU past Hot above send a notification, instead of nothing until the critical
  level.
- Battery and temperature alerts read in sentence case, the same in a notification as on the OSD, and an app that
  fails to start says to run it in a terminal instead of blaming permissions.

#### Bar, workspaces and tray fixes

- Down and Up walk a pill's dropdown row by row, as Tab does. From the second press on, each one went back to the
  first row, so the arrows never got past it.
- With a dropdown or the calendar open, a click on another pill opens its own in that one click; the first click
  only closed what was open, so moving from Wi-Fi to the volume took two. A click on the title or an empty stretch
  of the bar still closes it, and a double click on the clock leaves the calendar open.
- With two screens on Hyprland, a bar whose workspaces a rule places there (`workspace = 6, monitor:DP-2`) starts
  at its first one even before it is open: 6-10, where it used to show 7-11 once 6 had emptied. Another
  screen's workspaces stay off its bar.
- The calendar's weather line names the place only when it fits whole: a long condition with a long city read
  "Partly cloudy · Los Ange…", and now reads "Partly cloudy". Settings › Widgets › Clock still names the place.
- Clicking the clock several times in a row opens the calendar again after a click closed it, instead of ignoring
  every click until a pause; a double click still opens it once. History on the clock's right click and Now Playing
  on the media widget's do the same.
- A widget's hover detail, such as the clock's date, no longer folds and reopens as a calendar or menu opened from it
  closes under the pointer.
- On Hyprland, the window title shows the focused window right after Silere starts, restarts or applies an
  update; it used to stay empty until focus moved to another window.
- A double-click opens the bar's Calendar, History, or Now Playing once. Tapping the clock on a touchscreen opens
  Calendar.
- Hovering the battery for a mouse or keyboard running low shows its percent before its name, so a long device name
  no longer cuts the percent off.
- On niri, windowed fullscreen keeps notifications and bar readings active while the window leaves the bar visible.
- On niri, the workspace arrow points to a window that needs you on a monitor whose bar is off, as it does on
  Hyprland.
- A Hyprland submap entered on a monitor whose bar is off shows its name on the bar that is on.
- On Hyprland with two monitors, moving a workspace to the other monitor marks the right workspace on both bars at
  once instead of at the next switch.
- On Hyprland with `workspace_back_and_forth`, jumping to a window on the current workspace (a notification click,
  Now Playing) no longer flips to the previous workspace and back.
- On niri, the window title stays while a Silere popup or a launcher holds the keyboard instead of folding away.
- Opening niri's overview no longer resizes every window into the bar's space and back.
- The urgent arrow cuts a long scratchpad name with an ellipsis instead of mid-emoji.
- Two quick middle clicks on the microphone widget step two inputs, not one.
- With Hover highlight on, widgets a click does nothing on (one keyboard layout, the indicators) no longer light up
  under the pointer.
- A bar widget stays marked while the menu it opened is open, as the clock and the tray already were.
- With a bar on each monitor, an open tray menu lights its app's icon only on the bar it opened from.
- Greyed tray menu entries follow High contrast like every other disabled row.
- At a larger interface size, the bar's hover text (the battery estimate, device and network names) has room for as
  much as at 100% instead of a third less.
- At a large interface size, Settings no longer offers a Compact bar height that draws the same bar as Normal, tray
  icons grow to the Icon size you pick, and the popups' Show more chip grows with the text.
- On a crowded bar, a long window or media title shortens before Auto tighten tightens the widgets.
- On a tightened bar, a widget coming or going (a song, a call, the charger) no longer stretches the whole bar out and
  back.
- A title squeezed off a crowded bar takes its dividers with it instead of leaving two side by side.
- A window title cut short ends in an ellipsis you can see instead of a black one.
- A Hebrew or Arabic window or media title scrolls from its start, at the right, toward its end.
- A floating bar that widens to fit its widgets keeps menus, the calendar and notification cards in line with its
  ends.
- Hovering the keyboard widget with Caps Lock on cuts a long layout name instead of the CAPS after it.
- On a desktop, hovering the battery pill for a low mouse or keyboard names the device.
- On a laptop without power modes (TLP, auto-cpufreq), clicking the battery opens its details in Home.
- Off Arch, the package update widget draws a package, not the arrows the Silere update widget uses.
- The Bluetooth widget draws the connected glyph with several devices connected, not only a brighter colour.
- The clock no longer spins through the repeated hour when summer time ends, writing a warning to the journal every
  millisecond for that hour.

#### Menu, Home and settings fixes

- The arrow keys work in a menu the pointer opened: the first one lands on the open tab, as after the menu key.
  Until then nothing held the keys, so they did nothing.
- Copy Text explains when it needs a Tesseract language pack or cannot write to the clipboard.
- A screenshot that fails after you pick an area reports the reason in a notification and in `silere log`.
- A popup opened again while it is still fading out, by a key pressed or a widget clicked several times in a row,
  stays open on Hyprland instead of closing a moment later, so a run of toggles ends where the last one left it.
- Click-to-capture recognizes windows in named and special workspaces on Hyprland 0.57.
- With the bar at the bottom, the chosen output or display at the top of Home's volume or brightness choices follows
  the card's rounded corner instead of poking square past it.
- Opening the menu from a key no longer covers the date at the top of Home with the side rail's label; the
  focused icon keeps its ring, and the label shows once you move with the keys.
- Settings search finds the underline's strength slider, instead of landing on its Mode.
- Deleting the last notification history entry from the keyboard hands the keys back to the side rail.
- An Undo restore whose save had to wait (an outside edit being read, a write retried) spends its backup once saved, so
  it can no longer put the old settings back over newer ones later.
- On a new install, Settings › Widgets no longer marks the system tray as changed, and resetting the widgets keeps it
  shown; an install that had the tray off keeps it off.
- On a desktop with ddcutil, Settings › Widgets says the Brightness widget waits for External brightness, instead of
  saying there is no backlight.
- The theme, underline and widget settings notice Matugen, inotifywait or brightnessctl installed while Silere runs,
  as the other settings pages already did.
- The menu opened from a keybind, also on a page (`silere menu notifications`, `silere menu settings theme`), puts
  the focus on its tab, so the arrow keys move at once, as in Quick actions and tray menus.
- After Enter on the calendar's Today or month title, Escape out of the power list, or Ctrl+Tab to another page, the
  focus ring stays where you pressed or moves to the new tab, instead of going nowhere.
- Right on a menu tab whose page is still loading no longer pulls the keys into it once you have moved on along the
  rail.
- Settings search finds the Roundness row, finds the accent swatches in Neutral mode or Accent role in Wallpaper
  mode, and hands the keyboard to the matching row on Enter.
- A key or wheel step on the Night Light, display brightness or seek slider still applies when Escape or closing the
  menu follows it at once.
- Settings and notification history open at the height they closed at, instead of growing into place as the page
  fades in.
- A volume or brightness key with Home open but scrolled past its sliders shows the OSD instead of nothing.
- Home shows the week number only while Week numbers is on, and on a Sunday-first calendar a Sunday takes its row's
  week, in the calendar's caption and on Home.
- In the calendar, Tab skips the two back-to-today targets while today's month is already shown.
- Quick actions shows Airplane Mode only with both Wi-Fi and Bluetooth; with one radio it repeated that radio's row
  in the opposite state.
- Quick actions lights Power Mode for Power Saver as well as Performance, as Home does. A failed switch keeps the
  active mode visible in Home, Quick actions and the power list, with an error indication.
- Show & order says Needs UPower for the battery without UPower, and that hiding the clock hides its status marks
  too.
- Settings › System › Keybinds reads a hyprlang `workspace, -1` bind as going to the previous workspace, not to
  workspace -1, and shows AZERTY, German and Nordic keys as their characters (Super + É), not as keysym names
  (Super + Eacute).
- Settings hints point at pages and commands that exist (the screenshot folder, a blocked update, Matugen repair,
  another notification daemon), and Night Light and Do Not Disturb are named in Settings as on Home.
- `silere theme` on a picture Qt cannot read, or one with no colour, says so in `silere log`, and the same picture
  can be tried again once it reads (after installing `qt6-imageformats` for WebP or AVIF) without a restart.
- Now Playing's cover shrinks on a short screen at a large scale (a 1080p laptop at 150%), so the play controls stay in
  view without scrolling the menu.
- With the OSD shown in the bar, the mouse wheel over it keeps changing the volume, microphone or brightness it shows,
  instead of losing every notch after the first while it covers a centred Volume or Brightness widget.
- Settings › System › Overview lists NetworkManager under Optional features when it is not running, the reason the
  network widget and Wi-Fi controls are missing under iwd or systemd-networkd alone.
- Settings › System › Overview says an unreadable notification history file stops history saving until it is moved
  aside, and a failed save names a full or read-only disk.
- A shell whose font is not installed (the default, or one carried over in a settings file) takes another installed
  Nerd Font from the start, instead of drawing boxes until Settings › Appearance › Interface was opened.
- `silere doctor` says when an external monitor's brightness cannot work: no `/dev/i2c` devices (the i2c-dev module is
  not loaded) or none that opens for you, and Settings points there when no external display could be read.
- Settings says the config folder is read-only or another user's (after a `sudo` run) when that is why nothing saves,
  instead of "Could not create" a folder that is there.
- When Hyprland's event socket goes quiet and nothing restarts Silere (it was started outside its service), a
  notification says so and names `silere restart`, instead of the bar silently stopping at the last workspace.
- A failed Matugen repair in Settings › System › Overview says what stopped it (Matugen not installed, a
  `[templates.silere-shell]` entry Silere did not write), instead of naming an installer path to run.
- Settings no longer marks Devices as changed for a custom lock command or a display list that is folded out of sight.
- Let critical through is greyed while popup notifications are off, since nothing can pop up past them.
- Switch animation and Notification pulse say they are off while Reduce motion is on.
- Icon size says it sizes the tray and workspace app icons.
- Settings greys out weather on the bar while the clock is hidden in Show & order, where it cannot show.
- Settings greys out Center between widgets while nothing is in the center, where it changes nothing.
- Settings search for compact lands on Compact widgets, not on the Auto tighten row under it.
- With Reduce motion on, Clear all in notification history and Reset in Show & order no longer show a ring that sits
  full and never drains, as the power actions already did.
- Restore default settings asks you to Press again, as the power actions do, not Tap again.
- Undoing a settings reset in the menu removes its backup, so `silere reset --undo` no longer puts the older settings
  back over yours later.
- A settings.json that is not valid JSON at login says Silere started on its defaults and will not save over it.
- A settings file owned by root (after running Silere under sudo) no longer turns notification history and hooks off
  for the session.
- Without JetBrainsMono Nerd Font, opening Settings no longer switches the shell to the first font installed (often a
  serif); another Nerd Font stands in.
- Choosing Mix while the Auto accent is on starts from the wallpaper's accent on screen, not an older custom colour.
- Reload palette shows only while the palette is missing or broken; a working one is followed as it changes.

#### Sound and media fixes

- The volume and brightness OSD stays away while that pill's dropdown is open, as it does over Home: a volume key or
  a scroll moved the dropdown's slider and popped a second one under the bar.
- With the visualizer under the bar or in its centre, Playback status no longer draws a progress line under the media
  widget as well; the wave already dims past the play position, as it does in the media widget.
- A long media title shows an ellipsis while it waits to scroll, not a letter cut in half.
- On a narrow screen, Now Playing's shuffle and repeat buttons fit beside the transport instead of running off the
  page's edges.
- Now Playing's list of players keeps the keyboard on its row when another player comes or goes.
- Now Playing says Stopped, not Paused, for a player that stopped with its track still loaded.
- Now Playing's Players list names each player as the header does, by its app's name rather than what it calls itself
  over MPRIS.
- Two browser tabs recording read as one app listening on the microphone widget, not two.
- The microphone widget and the apps listed under Input show muted or live by the microphone each app records from,
  so they no longer read Muted while an app hears an unmuted microphone.
- `silere mic mute` shows the same Microphone · Muted OSD as the mute key, so the OSD keeps its width.

#### Network, Bluetooth and power fixes

- Opening the network dropdown rechecks an existing internet or sign-in warning.
- A brightness key on a desktop searches for monitors again when the last search found none, so a monitor that wakes
  up later answers it.
- The open menu reads a keyboard light back only on Home and Settings › System › Devices, where its slider is.
- The bar's Wi-Fi glyph no longer flips between two strengths every few seconds while the signal hovers at a step.
- With Wi-Fi switched off, the network widget says Wi-Fi off instead of pulsing Disconnected; on but not joined it
  draws an empty Wi-Fi fan, and a computer without Wi-Fi draws an unplugged cable. A cable lost while Wi-Fi is off
  still reads as a lost connection.
- A wired connection with a generic name reads Ethernet on the bar, as on Home.
- On a computer without Wi-Fi, clicking the network widget with the cable unplugged shows Ethernet as Disconnected
  instead of a Home page with no network row.
- The Wi-Fi list leaves out saved networks that are out of range, and an empty list says No networks found instead of
  switching back to Searching every eight seconds.
- A Wi-Fi password too short or too long for WPA says Wrong password at once instead of Failed after 20 seconds, one
  pasted with its line break joins, and a network that leaves while you type says Out of range.
- A failed VPN request's error goes when the list closes, instead of showing every time it opens for the rest of the
  session.
- On a network without internet (a LAN-only one), the bar stops rechecking every 30 seconds after five minutes;
  opening the menu, or keeping Home open, still rechecks.
- With a Bluetooth adapter but bluetooth.service stopped, Home and Show & order say Bluetooth service off instead of
  leaving the row out or saying No adapter, `silere doctor` warns about it, and `silere toggle bluetooth` names the
  service or a missing adapter, whichever it is.
- Bluetooth waits for pairing to finish before connecting a newly paired device.
- Wi-Fi or Bluetooth blocked by the hardware switch keeps its row readable in Home; only the switch dims.
- After the laptop wakes, the battery's time left starts from the current draw instead of reading about 2.5 times off
  for five minutes, and Night Light catches up with the sun even when the laptop wakes offline.
- A hyprsunset started outside Silere (its own unit) takes Night Light's temperature when Silere finds it running,
  instead of keeping its own temperature while the switch reads on.
- A keyboard light that was swapped while its level was being set says so, instead of blaming UPower permissions.
- A computer with no CPU sensor Silere can read stops scanning for one every minute after five minutes.
- On a computer without a keyboard light, the open menu no longer looks for one every 15 seconds.
- Lock uses a locker installed while Silere runs from the next time the power list opens, instead of after a restart.
- Power Mode remembers the latest successful choice when you use a laptop's mode key and Silere's picker in quick succession.

#### Hooks, commands, install and updates fixes

- `silere try` on a desktop without Hyprland or niri, such as Sway or labwc, says how to see Silere there with
  `silere run`, instead of calling Hyprland and niri the only compositors it runs on.
- The package card reports an update that stops before its transaction starts, and the terminal says how to close it.
- When only Flatpak updates are pending, the package list's Update button runs Flatpak directly.
- Moving the checkout by hand after an update no longer leaves every later update check failing on its rollback record.
- `silere status` and `silere doctor` no longer call a finished update interrupted while it waits for the next check;
  that check's note says a rollback is there if the shell does not come back, instead of telling you to roll back.
- An interrupted update blocked by local changes gives the repair command, instead of pointing at its journal.
- `silere stat` suggests `silere status`, not `silere stop`.
- `silere menu --help` prints its usage instead of opening Settings.
- `silere set wifi ON` and `silere set wifi yes` work, as they do for a setting.
- `silere indicator set` refuses a glyph of more than one character, which ran over the next widget; words go in the
  text.
- A mistyped option to `silere update`, `status`, `log`, `stop`, `restart`, `use`, `link` or `uninstall` names that
  command's usage in one line, as the control commands do, instead of printing the whole help.
- `silere settings --changed` with nothing changed, and a `silere settings` filter that matches nothing, say so on
  stderr, so a script reading the lines back gets none.
- `silere reset` and `silere repair` take yes as well as y at their prompt.
- `silere install` prints the installer's full path, and says what `silere service install` is for.
- Shell completion offers `--yes` only after `repair --apply` or `--undo`, and `run`'s two flags in either order.
- The commands the installer, the updater, the preview and `silere repair` print as hints paste and run from wherever
  you are, in bash, zsh or fish, even with spaces or accented letters in the path; on niri the installer's closing
  hint prints a niri bind instead of a line that breaks the config.
- On Hyprland, the preview (`silere try`) types with your keyboard layout instead of a US one.
- Closing the preview window ends `silere try` cleanly with its goodbye and install hint, instead of an error.
- `silere doctor` and its `--json` report give a package's own version, as `silere version` does, so an AUR `-git`
  build names its commit instead of the last release.
- `silere doctor --json` names Silere as the notification owner when its path holds a space.
- The `media-changed` hook reports `stopped` for a player that stopped with its track loaded, and runs when a paused
  player stops.
- On niri, the `workspace-changed` hook gets a named workspace's name, as documented, not its number.
- A Do Not Disturb, idle, media, network, power or workspace change that comes during a notification flood still runs
  its hook once the flood passes, instead of being dropped.
- Waiting on a hook that leaves a program running in the background, such as a sound, costs about a tenth of the CPU
  it did.
- A hook that exits with an error is named once in `silere log`.
- After a rollback, the notification names the release it went back to instead of a 40-character commit id.
- Automatic update checks look at Flatpak apps again after the clock was set back, instead of waiting for it to catch
  up with the last check.
- Updates install where an older qmllint is present (Fedora's Qt tools, Qt 6.10), instead of being refused as an
  update that does not load.
- Behind a sign-in page or with no internet, the updates widget no longer calls the package check broken, and the
  check waits for the network to clear before trying again.
- Rerunning the installer over an install that updates itself keeps it updating, also when you answer no to the
  signed release; it became a development checkout with self-update off.
- With a Quickshell older than the release needs, the installer leaves the signed-release step out and says why,
  instead of failing the whole install and blaming the connection.
- On Fedora with tuned-ppd, the installer no longer lists power-profiles-daemon as missing and puts it in its install
  command, where it conflicts with tuned-ppd.
- With a custom menu key on Hyprland's Lua config, the installer no longer binds it over a key the config already
  uses (a bind on `mainMod`) or calls a free key taken because its letter appears in another line.
- On niri, the installer suggests wlsunset alone for Night Light, and a `NIRI_CONFIG` exported in a Hyprland session
  no longer sends the autostart line to niri.
- The installer carries settings, notification history and hooks into the new clone when `~/.config/silere-shell` is
  a link, as dotfiles managers make it.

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
