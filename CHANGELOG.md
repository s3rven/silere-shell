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

- On Now Playing the cover casts a soft light of its own colors.
- The neutral theme's greys lean a little toward your accent: warm beside orange, cool beside blue. With a grey accent
  they stay plain. The bar throws a faint light of the accent on the menus that open from it.
- Settings › Theme shows Black, Charcoal and Graphite in their own color, by name, instead of three dark dots.
- One row in Settings › Theme has every accent: your wallpaper's three colors, the built-in ones and one of your own, with a
  check mark on the one in use. Your own is mixed with a hue and an intensity slider, or typed as a color code.
- A slider you drag in Settings catches at its default.
- Changing an option of the on-screen display in Settings shows it once, in its new shape and place.
- A list on Home has its tile's switch at the top, so Wi-Fi, Bluetooth, Night Light, Do Not Disturb and Keep Awake can be
  switched without going back. Keep Awake can run for 30 minutes to 4 hours, there and
  in Quick Actions, and each length of time says when it ends.
- Home's Wi-Fi list shows your IP address, a click copies it, and says so when no other network is near.
- Settings search shows what each setting is set to and keeps your words while you look at a result. Searching for sleep,
  shut down or sound output takes you to where it is.
- On Hyprland, a key can open the calendar or Quick Actions, switch Do Not Disturb or hide the bar at once, without
  starting a process. Settings › Keybinds offers the lines to paste.
- Settings opens as its own large window in the middle of the screen: one column of larger rows under plain headings, with a
  sentence under most settings and no boxes around them. It returns to the page and place you left.
- Volume and brightness are large bars with their number inside, upright on Home and with their name in the dropdowns, also
  for each app and each display. Drag anywhere on one; a click on its icon mutes.
- The level in those bars is water: it leans toward your hand, sloshes when you let go, stirs a little as
  Home opens, and comes to rest within a second or so.
- The on-screen display for volume and brightness is such a bar too, with its name and number in it, instead of a thin line.
- Now Playing has Home's large play button. Home's tiles, the screenshot buttons and the player's buttons give a little under a
  press and spring back.
- Everything in Settings that does something, such as Save, Reload, Repair or Copy, is now a button at the end of its row.
- Sliders glide to where you click, follow the pointer exactly while you drag and give a little when pulled past an end.
  Switches can be dragged and stretch as they flip.
- Click the memory ring of the system monitor for what uses the most memory, and right-click any workspace for Quick
  Actions.
- The calendar's first row opens your notification history, and says how many you missed and from which apps.
- Pick any day in the calendar to see its week and how far away it is; click the header to return to today.
- The bar can hide itself. Auto-hide, under Settings › Bar, slides it away and gives windows its room, on any edge; rest
  the pointer on that edge to bring it back. It comes out by itself when a window wants you, an app
  starts sharing the screen or using the microphone, or you change workspace, and stays while a workspace is empty.
- The media widget shows the track's cover, with what a click does over it while the pointer is there. Settings › Media
  has the switch.
- A bar on the left or right shows more. The system monitor has a ring for each reading, music is the cover inside its
  progress ring, the window title is its app's icon with the same menu, and the clock can show the day.
- Resting the pointer on a widget of a side bar opens a card with its name and details: the track with its cover, each
  system reading on a line, the output that plays, the network you are on.
- Level rings, under Settings › Bar, draws volume, brightness, battery and the microphone as rings round their icons.
- Umbriel has support of its own: workspace app icons, the window title and its menu, sending a window to another
  workspace, submaps, the keyboard layout, and a bar that hides in the overview. The installer prints the lines for its
  config, Settings › Keybinds offers yours, and `silere doctor` knows it. Lock & sleep stays off, as Umbriel 1.1 does not
  say when it is locked.
- On niri and Umbriel, resting the pointer on another workspace lists its windows, as Hyprland shows a picture of them. A
  workspace with a name shows it there, on all three.
- `silere toggle bar` hides the bar and gives windows its room, or brings it back. Settings › Keybinds offers it for a key.
- The Wi-Fi list joins a hidden network: while one is in range, Hidden network asks for its name, then its password, and
  the ones you saved are listed. It needs NetworkManager.
- The installer and `silere doctor` name Noctalia 5 and Dux as another shell that is running or set to start.
- A Bluetooth device that forgot this computer, as headphones do after pairing with another system on it, says "Pair
  again" instead of "Failed". Put it in pairing mode and click it: Silere drops the old key, finds it and pairs. Needs
  `busctl`.
- Now Playing has buttons that skip 10 seconds back and forward for a video or podcast with no shuffle or repeat, as in a
  browser.
- When Bluetooth headphones connect, the OSD names their charge beside the volume: "Headphones · battery 80% · 45%".
- A letter jumps to its row in Quick Actions and the power list, and again to the next one. Only Enter sets it off.
- Quick Actions names the Wi-Fi network and the Bluetooth device you are on, and the arrow beside each opens its list in
  place.
- The calendar says when rain, snow or a storm starts or stops within twelve hours, such as "Rain from 15:00".
- Weather can follow a city you pick, under Settings › Clock, instead of your time zone's main one. Automatic Night Light
  and Home's sunrise and sunset follow it too.
- Wi-Fi works with iwd alone. The network widget, its list, Home and Quick Actions join, leave and forget networks and
  switch the radio without NetworkManager, which they needed before. VPNs and the sign-in notice still need it.
- A USB drive you plug in gets a card with its name and size, Open, and Eject once it is mounted. Mounting needs
  `udisksctl`.
- A saved VPN that goes down by itself says so, and a click on the card opens Home, where you can connect it again.
- USB or Bluetooth headphones that connect while the sound stays on another output offer to switch to them.
- The key that turns the light under a laptop's keyboard shows its level on the OSD, where the laptop reports the key.
- Plugging in the charger shows the charge on the OSD, such as "Charging · 62%", with a bar that fills up to it.
- Notifications make room for an open calendar, dropdown or menu. They showed under it, and a new one waited unseen until it
  closed.
- An update run from Silere says when it is done, with the number of packages.

### Changed

- The arrow on Home's tiles is a button of its own, as far from the edge as the icon.
- The page list in Settings names its groups, has icons of one style and marks the open page with a soft grey, as the menu's
  own rail does. On a low screen it leaves the group names out, so that every page stays in view.
- The scrollbar in menus is grey until you hold it. The window menu has a line between its groups only.
- With see-through menus, Settings lets less through, so what is behind it no longer shows between its words.
- The bar's dropdowns and Quick Actions have Home's larger type, icon squares and switches.
- The player list on Now Playing and an app's Popups choice in notification history have the larger type too.
- In Quick Actions, clicking Wi-Fi, Bluetooth, Do Not Disturb or Keep Awake opens its list or its durations; only the switch
  turns it on or off. Power Mode lists its modes there instead of jumping to the next one.
- In the system dropdown each process is one line; click it for its other figure and, where possible, to end it.
- Night Light's temperature is a tall bar like volume and brightness.
- Up and Down move a row at a time and keep to their column; Left and Right move along the row. In notification history,
  Right goes from the app list to the messages. On Home's upright bars Up and Down change the level.
- Notifications slide in and out whole, and a swiped one keeps the speed of your hand. The ones beside it lean along, and
  spring back once letting go would dismiss it.
- With a side bar, the on-screen display and a widget's hover card no longer cover each other. A click that mutes on the bar
  shows on the bar only.
- With the OSD in the bar, its level line is thicker, and Muted is easier to read.
- The power list has only what locks, pauses or ends the session, and fits without scrolling. The power mode and the
  battery have their own tiles on Home.
- Menu pages no longer overlap or leave an empty panel as they change.
- Home has a new layout, on one screen: the time, the day and the weather on top, a large tile for each switch, two tall bars
  for volume and brightness, a small tile with a ring for each system reading, and a player lit by its cover. A narrow
  screen keeps one column.
- On Home, a click on a tile turns it on or off. The arrow at its end opens its list in the tiles' place, so nothing else
  moves, and the back button or Escape brings them back.
- The menu's cards, open rows and chosen pages are set apart by a lighter fill instead of an outline. High contrast keeps the
  outlines.
- The visualizer uses up to two thirds less processor time, and the playing wave and sliding titles cost less to draw.
- In Settings, Do Not Disturb holds quiet hours, fullscreen, calls and screen sharing together, battery and heat warnings are
  plain switches, Overview starts with what needs attention, and What clicks do lists only what works on your setup.
- Clicking another bar widget moves the open dropdown there, and dropdowns no longer cover the widget you clicked.
- The workspace marker stretches the way you switch, and the System list no longer reorders as it opens.
- Notifications are larger and calmer: the app and the time on top, a bigger icon and buttons, and a fainter countdown
  line, so a critical one stands out.
- The calendar, notification history, power list, Now Playing, tray menus and the updates list have larger text and rows.
- Silere starts in about 0.3 seconds instead of 0.5, uses about 5 MB less memory, and opens Settings and the calendar
  sooner the first time: Qt now keeps its compiled code between starts.
- A bar widget unfolds once the pointer rests on it, not while it passes, so the one you aim at no longer moves away.
- While you choose what to screenshot, the rest of the screen dims and the choice stays clear, under an accent edge.
- The welcome stays until you close it.
- On a bar on the left or right, the OSD shows beside the widget it speaks for. On every edge it goes to the other end of the
  screen while an open card or a notification is in its place, and no longer covers it.
- Nothing on the bar moves from under the pointer. A widget that appears or leaves waits until the pointer has gone, and on a
  side bar widgets glide in and out.
- Script indicators come first of the right-hand widgets, where they push nothing. An order you set stays.
- Resting the pointer on the clock says what its first mark means, such as Sharing screen or Awake until 17:00.
- Notification history opens under the clock. Switching pages keeps the menu where it is while the screen has room.
- The calendar and every dropdown open centred under the widget you click, and end with the bar at either end.
- Settings is one list of 12 pages instead of 16 in folding groups. Bar holds what Layout, Underline and Spacing did;
  Notifications includes History; OSD and Alerts are one page. Keybinds and scripts that name an old page still open
  the right one. Keep groups open is gone with the groups.
- In Quick Actions, the button that records with sound is called With sound and has a sound wave for its icon; the speaker
  looked like a volume control.
- A slider sits on its setting's own line, a row of choices is one joined control, and the icon in front of every setting
  is gone; widgets, shortcuts and system checks keep theirs.
- Settings search is a field above the page list, and typing a letter anywhere in Settings starts a search. It lists every
  setting that matches, with the page it is on, instead of one for each page.
- Settings › Widgets lists what each mouse button and the wheel do on every widget, under What clicks do.
- Overview sits at the foot of the page list with the version under it, or Update ready.
- The power list opens beside the page you are on instead of narrowing it.
- A reading on the bar brightens under the pointer, with Hover highlight off too.
- On a side bar readings have no percent sign, so 100 no longer runs into the edges, and one that waits for a hover no
  longer pushes the widgets under it down.
- Middle-clicking a side bar's clock goes through seconds and the date, as on a top bar.
- Low battery and high temperature warnings are plain switches; the choice of Alert, Glow or Both shows only while the
  bar's line is Reactive.
- In the widget list an arrow marks a widget whose options are on another page; a chevron opens them in place.
- The bar's dropdowns are one surface, as Quick Actions and the calendar are, instead of a card inside a frame.
- Once today's events are over, the calendar lists the next day with something on it. The day is headed Tomorrow, or by
  its weekday and date in your locale's order.
- Settings search knows more of the words other desktops use, such as keyboard shortcuts, virtual desktops, taskbar,
  transparency and wifi, and jumps to the row.
- Home's Disk is amber past 90% used and red only where the low-disk alert would speak. 100 GB free on a 1 TB disk was red.
- One notification says when an update has replaced the running kernel, since a USB stick or a VPN may not work until you
  restart. A VPN that fails then says so instead of blaming its credentials.
- The installer offers to stop Waybar, mako, dunst, swaync and other single-purpose programs in the question that starts
  Silere. It only warned about them, then started beside them.
- `silere wifi`, `silere mute`, `silere screenshot` and other first guesses name the command that does it, and `silere help
  volume` prints that command's lines.
- Alt+M opens the menu in `silere try`. Alt+/ did nothing on keyboards where / needs Shift, such as German and French.
- A screenshot of the whole screen saves in about half the time.
- Pick Color shows the color it copied, on Silere's own card, so Do Not Disturb no longer hides it.
- A game or app that keeps a paused microphone open no longer lights the microphone or holds notifications back as a call.
- Now Playing's time follows a player that seeks or starts a track over without saying so, as Spotify's terminal players
  do. It counted on from the old place.
- A web page with no artwork shows a small browser icon in Now Playing. Chrome, Chromium and Brave send their logo as
  the cover, which filled the page.
- Muted headphones show crossed-out headphones in the bar and the OSD, not a crossed-out speaker.
- The Ethernet row reads "Connected · 1 Gb/s", which shows a cable or port that fell back to 100 Mb/s. It repeated the
  interface's name.

### Fixed

- The power menu key works while Settings is open.
- The Wi-Fi dropdown jumped in height while it opened.
- On a bar on the right, opening Settings from Home cut off the left part of the menu.
- Dismissing a notification leaves an open panel as it is. It closed both.
- The card that asks for a restart after an update opens the power list. It opened Silere's release notes.
- Scrolling on the volume, brightness or microphone in the bar no longer opens the OSD as well.
- The OSD shows for a volume above 100%, which a key without a limit or another mixer can set, and tells the level, such as
  120%. Nothing showed there, and the bar and Home said 100%.
- A brightness key pressed at 100% or at the lowest level shows the OSD when it runs `brightnessctl` too. The key seemed dead.
- With the OSD in the bar, a screen that has no bar shows it by itself while you work there. It showed on the other screen.
- The OSD stays beside the bar over a panel that leaves it room. On a small screen it moved to the bottom, on top of Settings.
- Home makes room for the player smoothly when music starts or stops. It jumped in one step.
- On a touchscreen, a tap on the volume mutes and one on the microphone turns it off, as a click does. The first did nothing
  and the second opened the sound settings. A tap on the empty bar no longer opens Settings, one on a Wi-Fi network or a
  Bluetooth device no longer also asks to forget it, and one on the clock's recording mark stops the recording.
- Single-colour icons that apps name as symbolic, such as Fcitx's keyboard in the tray or a script's volume icon on a
  notification, take the shell's text color. Most icon themes draw them near-black, which was hard to see on a dark bar.
- On Sway a workspace named "10: web" shows 10, as its key does, instead of its place in the row.
- The CPU and memory lists name a game under Proton by its window's title. Every Unity game was "Unity Main Thre".
- Two apps on the same system Electron or Java, such as Obsidian and Signal, are two rows in the process list. They were
  one row under one app's name, and End closed them both.
- The disk list leaves out an AppImage that is running. It stood there as a disk that is full.
- The memory list no longer counts the pages a program's processes share once for each of them. A browser or Steam read
  about twice what it held.
- Settings scrolls to what opens under the lower edge, such as a widget's options. Only the arrow turned.
- A power mode that could not change says why on screen, as the other quick action keys do.
- The bar's brightness dropdown shows the keyboard light, external displays and the next sunrise or sunset as they are.
  It showed what the menu had last read, and no keyboard light until the menu had been opened once.
- In Settings › Widgets the row you drag covers what is under it, whose lines ran through its text.
- The battery chart stops where the laptop was switched off, and its dot sits at Now with the charge of the battery it
  draws. It could run on through the night, or stop hours short after a start.
- Now Playing stays in the menu while a paused player is open. A track paused in its own app left after 15 seconds, with
  nothing to resume it.
- A weather reading that could not be refreshed says how old it is instead of "Update failed".
- An all-day event no longer keeps the morning's finished meetings on the calendar in place of the next ones, and a click
  on a grey day with an event shows its events as the month turns.
- Settings search no longer puts a row that is folded away first: "temperature" and "low battery" opened Bar and its line.
- The keyboard goes on from the page a settings search opened, and from a look just named.
- Thickness shows the bar's size under the Docked and Glass looks, where no choice was lit.
- An update that failed partway counts again at once and says when a restart is due. The old count stayed for up to an hour.
- On Debian and Ubuntu, package lists nobody has fetched for a week are called old, with Update beside them, instead of
  "Up to date".
- On Fedora, the update count follows a `dnf upgrade` run in a terminal, as it does for pacman and apt.
- The high temperature warning is one card until the processor has cooled, not one for each swing across the line.
- A left click on the tray icon of Steam, Spotify and other libayatana apps opens their menu when no window of theirs is
  open, as other trays do. It did nothing. Needs `busctl`.
- A click on the tray icon of the app in front goes to the app, which many use to hide their window. It did nothing.
- The arrow beside the workspaces also points to a window that wants you on a workspace with a name for a number.
- Why a quick action key could not switch something stays on screen for five seconds, as other warnings do.
- "Screenshot saved", "Text copied", a finished or refused eject, and a failed pairing or VPN show during Do Not Disturb,
  calls and fullscreen windows. They were held back as missed notifications, and their Open and Edit buttons were lost.
- "Battery critical. Plug in now." goes once the charger is in, and the sign-in card once you are signed in.
- A headset, mouse or keyboard running low, and a charger too weak for the load, show in the OSD while a call, a
  fullscreen window or Do Not Disturb holds the card back.
- Notifications you have not read come on top of the history limit until you open History. A busy night could drop its own
  first messages while the bell still counted them.
- No popup lands in a recording Silere makes: on Sway they all did, and on Hyprland those in its first moment.
- The installer and `silere doctor` say that GNOME cannot show Silere. Run from GNOME, the installer said it ran there with
  less and offered to start it, and passed over a Hyprland or niri config it found.
- `silere doctor`, `run` and `restart` give the command that installs or updates Quickshell on your distribution.
- The last row of the Wi-Fi list reads "Network settings": Quick Actions, which is narrower, cut its longer name off.
- Node, Python, Ruby and similar programs each have their own row in the process list, named after what they run: "vite",
  not "node-MainThread". They shared one, and End closed them all.
- The installer and `silere doctor` name Omarchy's own shell when it is still running. They called it "shell".

## Releases

- [1.14.0](docs/releases/1.14.0.md) — 2026-12-25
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
