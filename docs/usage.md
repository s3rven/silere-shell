# Using Silere

[All docs](README.md) · [Installation](install.md) · [Companions](companions.md) · [Troubleshooting](troubleshooting.md)

## Open a panel

| Panel | How |
|---|---|
| Menu | Click the active workspace |
| Quick actions | Right-click the workspaces |
| Lock, sleep and power off | The power button in the menu, or `silere menu power` on a key |
| Settings | Open the menu and choose Settings, or `silere menu settings` on a key |
| Search | The magnifier in the menu, or `silere menu search` on a key |
| The bar's own settings | Right-click an empty part of the bar |
| Notification history | Right-click the clock, or open the menu and choose Notifications |
| Calendar | Click the clock |
| Now Playing | Right-click the media widget |
| Wi-Fi or Bluetooth list | Click its bar widget |

Clicking outside a popup closes it. On Hyprland the installer offers Super + / for the menu, bound to the
[`silere:menu`](scripting.md#keybinds-on-hyprland) global shortcut; on niri it prints the bind to add. Any
other keybind can run `silere menu`.

## The bar

| Widget | Click | Right-click | Middle-click | Scroll | Hover |
|---|---|---|---|---|---|
| Workspaces | Switch; on the active one, open the menu | Quick actions | Send the focused window there, on Hyprland, niri and Umbriel | Switch, once Scroll to switch is on | Its number, while numbers are off, and on Hyprland its windows |
| Clock | Calendar | Notification history | Add seconds, the date, or both | | The date, while it is off, what its first mark means, and who you missed |
| Window title | Float, fullscreen, move or close the window | The same menu | | | Scroll a title that is cut short |
| System monitor | CPU, memory and disk, with the busiest processes | Your system monitor app | | | Busiest process, while the CPU is busy |
| Media | Play or pause | Now Playing | Jump to the player | Change track | The end of a cut title, or the title beside a side bar |
| Network | Wi-Fi, Ethernet and VPN | nm-connection-editor, or nmtui; with iwd, impala or iwctl | | | Network, signal, VPN, problems, traffic |
| Bluetooth | The Bluetooth list | blueman-manager | | | Connected devices and their battery |
| Keyboard layout | Switch between two layouts, or pick from the list with three or more | Next layout when three or more are set | | | Full layout name |
| Volume | Mute | Volume, outputs, input and app volumes | pwvucontrol or pavucontrol | Volume | Level, and a low Bluetooth battery |
| Microphone | Mute | Inputs, their level and the apps listening | pwvucontrol or pavucontrol | Input level | Level, and the apps listening |
| Brightness | Brightness sliders, the keyboard light, Night Light | | | Every controllable display | |
| Battery | Charge, power modes, the last day's charge and the battery details | | | | Time left or charging state |
| Script indicators | Run the script's click action, if set | | | | Shown only while a script has set one with `silere indicator set`. First of the right-hand widgets by default |
| Package updates | The pending packages, with Check and Update | Check again | | | Status, or why the last check failed |
| Shell update | Settings › Overview | | | | |
| Tray | The app's menu or window | Its menu, with Hide from bar | The app's secondary action | Passed to the app | App name, unless widgets are compact |

- Settings › Widgets picks the widgets and their order; click a widget's row for its options. What clicks do, at the
  foot of that page, has this table's first four columns. The window title, Bluetooth, keyboard layout and package
  update widgets start off. The microphone appears while an app is listening. On a laptop the battery hides while
  plugged in (Hide while plugged in, under its row); on a desktop it shows only while a wireless mouse or keyboard
  runs low, and names it.
- When only Flatpaks are pending, Update runs Flatpak.
- A tray app you hide with Hide from bar comes back under Settings › Widgets, in the tray's list.
- With Collapse tray on (the System tray row in Settings › Widgets), the tray is an arrow until you rest the pointer on it; its icons
  stay out while the pointer is on that part of the bar or one of their menus is open. Pin to bar, in an app's tray
  menu, keeps that app's icon beside the arrow.
- Hover a widget for the detail in the table's last column. With Show values only on hover (Settings › Bar,
  on by default), plain readings such as the volume and battery percentages also wait for the pointer; turn it
  off to show them all the time, and the clock's date, the tray's app names and the workspace numbers no longer
  peek out on hover. A battery that runs low, or a Bluetooth device at 20% or less, always shows its number, and a
  battery with under an hour left also shows the time, such as `58% · 31m`. A
  detail stays open while the pointer moves along the same part of the bar, so the widgets beside it don't shift.
- The window title's menu acts on the window it names: send it to a workspace, float it, show a floating one on every
  workspace (Hyprland and Umbriel), make it fullscreen, copy its app ID for a window rule, or close it. On Sway and other
  compositors besides Hyprland, niri and Umbriel it has fullscreen, the app ID and close, and a workspace's
  middle-click does nothing.
- A battery on its own power warns when it gets low (Low battery level, under Settings › OSD & alerts), again at half that,
  and once more at 5%. Each says how long is left, and the one at 5% also says whether the computer is about to turn
  off or go to sleep.
- Plugging in the charger shows the charge on the OSD.
- Amber or red marks a problem: a system reading that stays high, or a Bluetooth device at 20% or less.
- Among the workspaces, rings are empty and dots have windows. Settings › Workspaces adds app icons
  and numbers; with icons on, `+N` counts the extra apps and an amber underline marks a window that wants you. An
  arrow points to such a window on another page of workspaces, in the scratchpad, on a named workspace, or on a monitor whose bar is
  off. On Hyprland, a submap you enter shows its name after the workspaces; click it to leave. With two screens,
  each bar shows the workspaces your Hyprland rules give its screen (`workspace = 6, monitor:DP-2`), opened or not.
- A workspace turns the accent colour when a notification comes from a window there, until you go and look or dismiss the
  notification. With app icons on, a dot sits under them instead. Silere marks one only when it knows which window it
  was; of several windows of one app, that is the one whose title the notification repeats. Notification mark, under
  Settings › Workspaces, turns it off.
- Rest the pointer on another workspace to see its windows beside the bar, and move along the strip to look through the
  rest. A workspace with a name shows it there. It stays away in Presentation Mode, and on Hyprland and niri while you
  share your screen. Preview on hover, under Settings › Workspaces, turns it off.
  - niri and Umbriel list the windows' icons and titles, the last used first.
  - Hyprland draws them as a still picture, taken as it opens. A window with its `no_screen_share` rule keeps its content
    hidden. Where `enforce_permissions` is on, you get each window's outline and app icon instead, so it never brings up
    a permission prompt.
- `silere toggle bar`, on a key from Settings › Keybinds, hides the bar on every screen until you press it again or
  Silere restarts. Volume changes and notifications still show.
- A crowded bar shortens window and media titles first. Compact widgets and Compact when full, under
  Settings › Bar, set the density.
- Auto-hide, under Settings › Bar, slides the bar away and gives windows its room. Rest the pointer on the screen edge
  it came from, or tap there, to bring it back; it stays while the pointer is on it or something it opened is on screen,
  and while the workspace has no windows. It comes out by itself for a moment when a window wants you, an app starts
  sharing the screen or using the microphone, or the workspace changes, and as long as a submap is active.
- A widget that appears or leaves while the pointer is on its part of the bar waits until the pointer has gone, so nothing
  moves from under a click. The microphone shows at once.
- Level rings, on the same page, draws volume, brightness, battery and the microphone's level as rings round their
  icons, as the system monitor draws its readings.
- The media widget starts with the track's cover. Settings › Media › Cover on the bar turns that off. Covers from the
  web need Cover art from the web, as everywhere in Silere.
- The bar can also run down the left or right edge (Settings › Bar › Position). The clock stacks hours over
  minutes, with seconds, AM or PM and the day under them when those are on; middle-click goes through them. The system
  monitor shows each reading in a ring of its own, the media widget is the track's cover or a play mark, and the window
  title is its app's icon. Short readings appear under their icons, without a percent sign. Hover over a widget for the
  rest, on a card beside the bar: what plays, the window's title, the output's name, a tray icon's app, or the date with
  what the clock's marks stand for. The widget groups are Top, Center and Bottom, and popups open beside the
  bar. Thickness sets how wide it is. Length sets how much of the screen's height a floating bar covers.
  Dividers lie across the bar between its groups.

## Keyboard

| Keys | What they do |
|---|---|
| Tab, Shift+Tab | Move between controls |
| Enter, Space | Activate |
| Up, Down | Go to the next row in the same column |
| Left, Right | Move along a row; on a slider they change it, and Up, Down or Tab leave it. Home's two tall bars take Up and Down instead |
| Home, End, Page Up, Page Down | Jump further in sliders, open choice lists and notification history; in the calendar, turn the month or return to today, and the arrows walk its days |
| Right, Left on a list at the side | Right moves from the menu's rail, or from Settings' page list, into the page. In notification history it goes to the app list first, and Left from there returns to the rail |
| Ctrl+Tab, Ctrl+Shift+Tab | Next or previous menu page |
| Ctrl+F | Search notification history there, and everything else from any other page |
| Letters on Home or Now Playing | Search for what they name: a list, an action or a setting. In notification history they search there |
| Escape, or the mouse back button | Step back out of a picker or search, then close |
| Delete | Dismiss the focused notification |
| Letters in an open choice list, Quick actions or the power list | Jump to a matching row; repeat the letter to cycle |

The bar never takes the keyboard, so tray menus open from a keybind: `silere tray` opens the first app's menu.
Right or Enter opens a submenu, Left or Escape leaves it, and Left and Right on the top level move between apps.
In Settings › Widgets, Tab to a widget's ⋮ grip and press Up or Down to move it.

## Notifications

| On a popup | Result |
|---|---|
| Click | Run the default action |
| Right-click, drag sideways, or swipe two fingers sideways on a touchpad | Dismiss |
| Middle-click | Jump to the sending app |
| Hover a card | Show the whole message, and the earlier ones in a group |

Messages from the same app and sender share one card, unless each has buttons of its own; Group conversations, under
Settings › Notifications, turns that off. Where the sender takes replies, Reply
opens a field on the card. A message that carries a login code offers to copy it.
Hovering or focusing a card pauses its timeout. Notifications make room for an open calendar, dropdown or menu. With no room
beside it they wait until it closes, and critical ones show over it. A notification that arrives while you are away from the
keyboard and pointer waits for you to come back, unless a video or a web browser is playing.

### History

| Action | Result |
|---|---|
| Type in Search, or press Ctrl+F | Find an app, title or message |
| Click an app in the sidebar | Show only that app, until the menu closes |
| Click an entry | Read it in full, with a button below that goes to its window. One with nothing more to read goes there at once |
| Right-click an entry, or press Delete | Remove it |
| Middle-click an entry | Jump to the window that sent it, or the sending app's; with none open, start the app |
| Ctrl+C on a focused entry | Copy its title and text |
| Click Clear twice | Remove the entries shown |
| Popups, on an app's page | Normal, Always (through Do Not Disturb) or Muted |

What came while popups were held back or you were away has a dot, and the first heading counts it, until you close the
menu. Search ignores case and accents (`cafe` finds `Café`), and Search all apps widens a search that found nothing in
one app. A notification repeated word for word keeps one row. Keep history for, under Settings › Notifications,
drops entries older than a day, a week or a month. When history is full, the app with the most entries loses its
oldest one first.

### Quieting notifications

| To | Use |
|---|---|
| Hold back one app | Popups › Muted on its history page. Its popups go straight to history. Undo it there or under App rules in Settings › Notifications. |
| Let one app through | Popups › Always on its history page. Its popups show through Do Not Disturb, quiet hours, fullscreen windows and calls, but never on a shared screen or in Presentation Mode. |
| Hold back everything | Do Not Disturb in Home or Quick actions, or `silere toggle dnd`. It can end after an hour, after two or when quiet hours end, and Quiet hours in Settings › Notifications sets a time for every day. Let critical through decides whether critical ones still show. The answer to something you just did, such as a saved screenshot, still shows. |
| Let popups through during this quiet period | Pause quiet hours, in Quick actions, Do Not Disturb's options in Home, or the band at the top of notification history. The pause ends with the current quiet period; Resume quiet hours ends it early. |
| Dismiss the popups at once | Dismiss all, shown with two or more popups, or `silere dismiss all`. History keeps them. |
| Hide content while presenting | Presentation Mode, in Quick actions or Do Not Disturb's options. It hides every notification's content, critical ones included, and keeps the screen awake until you turn it off. |
| Keep popups off a shared screen | On by default where the compositor reports screen sharing; a red mark sits beside the clock while you share. Hide while sharing screen turns it off. |
| Not be interrupted in a game or a call | On by default: popups wait in history while a window is fullscreen or an app is in a call. Hide in fullscreen and calls turns it off. |

When a notification arrives while popups are held back, the bell beside the clock takes the accent colour until
you open History. Do Not Disturb in Home and in Quick actions counts them, and a click on the count opens History.
All of these hold back the popup. An app that plays its own message sound, as Telegram, Signal,
Element and Discord do, still plays it: turn that off in the app.

## Home

The time, what is left of today in your calendar and the weather are on top. Under them is a tile for each switch with the
system readings below, and beside the tiles are two tall bars for volume and brightness. Whatever plays is at the foot.

Click a tile to turn it on or off; it is filled while it is on. The arrow at its end opens what is behind it in the tiles'
place: networks, devices, timers, with the tile's switch on top. On the volume bar the speaker mutes and the arrow opens
outputs and app volumes. A right-click anywhere on a tile or on that bar opens the same list as its arrow. A reading
opens the busiest processes, your disks or the battery's day. The back button or Escape brings the tiles back. A narrow
screen shows one column. Screenshots, recording and the color picker are in Quick actions.

Click Disk in Home or the system dropdown to see usage and free space for mounted local filesystems. The list
also offers Open system monitor when one is available. A USB drive or card has Eject on its row: it writes out what
is left, unmounts it and says when you can unplug it, in a notification if you closed the menu meanwhile. A drive
with several volumes open needs each one ejected. A USB drive you plug in gets a card with Open, which mounts it first
where needed, and Eject once it is mounted.

### Connections

| Item | Actions |
|---|---|
| Wi-Fi network | Click a saved or open network to join; a personal one asks for its password |
| Hidden Wi-Fi network | Click Hidden network, type its name and press Enter, then its password. The row shows while one is in range (needs NetworkManager) |
| Connected Wi-Fi | Click twice to disconnect |
| Saved Wi-Fi | Right-click, middle-click or press Delete twice to forget |
| Bluetooth device | Click to pair or connect; click one that is pairing twice to cancel, or a connected one twice to disconnect |
| Paired Bluetooth device | Right-click, middle-click or press Delete twice to forget |
| Wi-Fi or Bluetooth in Quick actions | Click the name for the same list in place, the switch to turn it on or off |
| Active VPN | Open VPN in Home, or the network widget's dropdown, and click the address to copy it |
| IP address, in the network widget's dropdown | This computer's address on the network in use, with the interface's name; click to copy it |

A join or a pairing goes on when you close its list. If it fails by then, a card says why, and a click on it opens the
list on Home. A confirmation expires after three seconds. Disconnect a network or device before you forget it. Expand VPN to
connect a saved NetworkManager profile. Network settings, at the foot of the Wi-Fi list, opens
nm-connection-editor (or nmtui; impala or iwctl with iwd) for enterprise Wi-Fi and IP or DNS settings, and with iwd for
hidden networks; an enterprise network you haven't joined reads Set up and opens it too. Pair with a passkey opens
blueman-manager for devices that need a PIN, and Controller picks one of several Bluetooth adapters. A saved VPN that goes
down by itself sends a card; click it to connect again from Home. USB or Bluetooth headphones that connect while the sound
stays on another output send one too, with a button that switches to them.

### Sound, light and power

| Control | How it works |
|---|---|
| Volume | Its arrow opens Output, Input and Apps, with a level for each app. With two or more outputs, the arrow beside an app's slider sends that app to another one (needs `pw-metadata`, part of PipeWire). A Bluetooth headset gets Listening and Calls modes (needs `wpctl` and `pw-dump`). |
| Test microphone | Under Volume › Input, start the level meter and speak into the selected microphone. It stops when you leave Input, mute the microphone, or select a different one. |
| Brightness | Its arrow opens a level for each external monitor and the keyboard light. With several backlights, pick the one it moves there or with Brightness display under Settings › Devices. |
| External monitors | Turn on External brightness under Settings › Devices; it needs `ddcutil` and DDC/CI switched on in the monitor's menu. The bar's brightness widget then steps every enabled display from its own level, and Home has a slider for each behind the arrow on its brightness bar. |
| Keyboard light | Appears when UPower exposes one. |
| CPU, memory and disk | The CPU row names the busiest process while the CPU is busy. Click CPU or memory to list what uses the most, refreshed every two seconds, with your system monitor a row below; click disk to list your filesystems. Click a process for End, which asks every process under that name to quit; one still listed after that offers Force quit. The list keeps its order while a row is open. Silere and the compositor have no End. |
| Battery | Click it for the last 24 hours of charge (plugged-in time shaded, from UPower's history; needs `busctl`), health, stored energy and power draw, per battery or UPS. In the bar's battery dropdown, on battery, Busiest app names what keeps the processor busy; click it for the list, where a click on a program offers End. |
| Charge limit | In the battery details when UPower supports it; Charge to full once, offered while plugged in, turns it off until you unplug. Needs `busctl`; Lenovo's conservation mode needs UPower 1.90.10 or newer. |
| Keep Awake | Its switch holds the screen awake until you turn it off. For 30 minutes to 4 hours, click its name in Quick actions or its arrow in Home. In Home the tile also names an app that keeps the computer awake by itself, such as a video player (windows on Hyprland, and any program that asks logind). |

None of these ask for administrator rights.

## Screenshots and recording

The last row of Quick actions has a screenshot, a recording (Record, or With sound), the color picker (Color) and Copy
Text (Text), each once its tools are installed. Click a screen, or on Hyprland a window, to take all of it, or drag
a region. Escape cancels the selection. A click on the card that follows opens the file, and so does its entry in
notification history until Silere restarts; Folder on the card shows it in the file manager, and Delete moves it to the
trash. Click the red recording mark by the clock to stop. On a left or right bar, hover over the clock to see the
elapsed time.
Record with Sound keeps the audio playing through your speakers or headphones. [Screenshots and recording](companions.md#screenshots-and-recording)
says which tools to install, where the files go and how to bind keys.

## Now Playing

The cover is a sleeve, and its record comes out beside it and turns while the music plays. Settings › Media › Spinning record
shows the cover alone instead; with Reduce motion on the record stands still. A track without a cover shows the player's icon in its
place. Covers from the web, Spotify's among them, need Settings › Media › Cover art from the web.

Drag the slider to seek, or scroll on it or use the left and right arrow keys for 5 seconds, Shift with an arrow or Page Up
and Page Down for 50 seconds, and Home or End for the start or end. Click the track length to show the time
left instead. A video or podcast with no shuffle or repeat, as in a browser, gets buttons that skip 10 seconds back and
forward in their place. With several players open, choose one under Players to keep it for the session, or Automatic to
follow playback.

The slider under the controls is the playing app's own volume; the computer's stays as it is. It is missing for a player
whose sound Silere cannot find, such as one on your phone.

A track you pause from the bar, Now Playing or `silere media play-pause` stays on the bar until you play again or step away; one paused
elsewhere folds away after 15 seconds. Now Playing stays in the menu for as long as the player is open. When Bluetooth or USB headphones disconnect or run flat, Silere pauses
the player instead of letting it carry on through the speakers, and that track stays on the bar too; switching
outputs yourself never pauses. Pause
when headphones disconnect, under Settings › Media, turns that off. The headphone jack isn't covered.

The Audio visualizer under Settings › Media needs Cava. On a side bar it runs down the bar's middle, or
along its inner edge with Edge under Position.
If it fails, Media settings says so, and Retry
visualizer starts it again once Cava and PipeWire are fixed.

## Calendar and weather

The first row of the calendar opens your notification history. After missed notifications it says how many and from which
apps.

Scroll, or press Page Up or Page Down, to change the month; Shift with a page key jumps a year. Home or a click
on the header returns to today, and a date from the next or previous month takes you there. On a short display,
scrolling moves through the calendar and forecast instead, and the arrow buttons change the month. Week start,
week numbers and weather are under Settings › Clock.

Click any day to see its week and how far away it is. With khal set up, the calendar also marks days with events and
lists those of the day you pick. Until you pick one, it
shows today, or the next day with something on it once nothing is left of today.
Silere reads from khal and never connects to your account.

Weather is off by default. When on, the calendar and Home fetch the forecast from
[Open-Meteo](https://open-meteo.com/) and reuse it for up to 30 minutes. Each request sends the coordinates of your
time zone's main city, rounded to about a kilometre. To follow another one, type it beside Place under Settings › Clock
and pick it from the results; the name you search for goes to Open-Meteo too, and automatic Night Light then follows
that city's sun. The calendar and Home say when rain or snow starts or stops within twelve hours, and the calendar how likely it is, from 20% up. Weather on the bar adds the temperature beside the clock
(under it on a side bar), and the calendar shows the next twelve hours and the next four days under today's
reading, from the same request. After a failed refresh the calendar shows the previous reading, marked as old; click
it to retry.

## Settings

Settings opens as a window of its own, with the page list on the left, and returns to the page and place you left.
Most changes apply at once. Only values that differ from the defaults are saved, in
`~/.config/silere-shell/settings.json`, and `silere settings --changed` lists them. Edits to the file apply
when you save it. A value Silere can't use, or a key it doesn't know, stays at its default and is named in
`silere log`; Silere's next save drops it. A file you write from scratch needs `"__version": 11` in it, or Silere takes it
for one from an old release and keeps that release's bar.

To set the defaults themselves, as a configuration manager does, write them to
`~/.config/silere-shell/defaults.json` in the same form, such as `{ "barFloating": false }`. Silere reads that file
at start and never writes it: `settings.json` then keeps only what differs from it, and a reset goes back to it.
`silere settings export` and `import` [take your settings to another computer](scripting.md#moving-your-settings).

| Page | Covers |
|---|---|
| Theme | Looks, colours, opacity, blur and shadows |
| Interface | Text, scale and accessibility |
| Bar | Position, shape, hover, spacing, dividers and the line along its edge |
| Widgets | Choose and reorder bar widgets, and each one's options |
| Workspaces | Markers, labels and app icons |
| Clock | Date, time, calendar and weather |
| Media | Track details, the spinning record and the visualizer |
| Notifications | Popups, quiet hours, history and app rules |
| OSD & alerts | Volume and brightness feedback, battery and temperature limits |
| Devices | Displays, screen lock, Night Light, default apps, and which keyboard light or Bluetooth adapter to use |
| Keybinds | Hyprland's shortcuts and what each does, and lines for Silere's own on Hyprland, niri and Umbriel |
| Overview | Updates, diagnostics and recovery |

Start typing, press Ctrl+F, or click the search field above the page list. It finds a setting by its name, an everyday word
(`zoom`, `night light`) or its config key (`notifHistoryDays`), and copes with common typos. Typing on Home searches here too,
as do Ctrl+F and the magnifier in the menu's rail, with what you can do first: `wifi` leads to the networks, `shutdown` to
the power list, `missed` to notification history. Enter on a quick action does it: `dnd` and `night` switch in place,
`screenshot` and `record` start. Until you type, all of it is listed, and Down goes into the list. Escape goes back to Home.
On Hyprland it knows your shortcuts too: `close window` shows the keys for it, and `super q` what those keys do.
Every match is listed with the page it is on and what it is set to; Enter opens the top one and puts the keyboard on it.

### Looks

A look is the bar's shape, its surfaces and the menu's corners in one choice: Current look, at the top of Settings ›
Theme. Silere (the defaults), Docked, Glass, Sharp and Dotted leave your accent and its source alone, and it reads
Custom once you have tuned something since. Save this look keeps how Silere looks now, colours included, under a name
you type; with a saved look in use, the same row removes it. Previous is the last look of your own you had not saved,
kept when you switch away from it or restore the defaults.

No look changes the bar's edge, its widgets or the text size. Saved looks live in `looks.json` beside
`settings.json`, up to seven, and restoring the defaults leaves them there. `silere look glass` switches from a
terminal or a keybind.

### Colours

Under Settings › Theme, Color source is Neutral, a dark theme with an accent you pick, or Wallpaper,
the palette Matugen writes from your wallpaper ([setup](install.md#matugen)). The first three dots of the
accent row take the accent alone from that palette, and the last one mixes your own. `silere theme <image>` sets the
neutral accent from a picture instead. Background sets how dark the bar and menus are: Black, Charcoal or Graphite.
With Neutral, Background tint sets how much of the accent the greys take on. Background pattern puts a soft glow, an aurora in
the hues beside the accent, dots, a grid, a map's contour lines or nothing behind the menu, Settings, popups and notifications, and
Pattern strength sets how clear it is.

### Displays

With more than one screen, Settings › Devices chooses which displays have a bar and where popups and
the OSD appear. A laptop's own screen is listed as the built-in display, any other by its model and connector,
as in `<model> · DP-2`. A display Silere can tell apart by model and serial keeps its choices across dock
changes; otherwise they stay with the connector.

### Screen lock

Under Settings › Devices, pick an installed lock program or Custom command, then press Enter or Save.
A custom command runs without a shell: quote arguments with spaces, use absolute paths instead of `~`, and use a
script for pipes or variables. An empty command turns the Lock action off. Lock & sleep suspends only after the
session reports it is locked; for a lid close, set your idle daemon to lock before sleep
([Companions](companions.md#lock-screen-and-idle)).

### Default apps

Under Settings › Devices, choose the app that opens web links, email links, folders, images, video, music,
PDFs, text files and archives. A row shows once two or more installed apps say they can. A pick covers every file type
of that kind the app opens, and goes into `~/.config/mimeapps.list`, the file `xdg-open` and most apps read, so it
holds without Silere and Restore default settings leaves it alone. Needs `xdg-utils`.

### Resetting

Settings › Overview puts settings back to their defaults: Changed settings lists each one that differs, with a button
for that one alone, and Restore default settings does all of them; Undo restore takes that back. Wallpaper colours, your
looks and the newest 20 notifications are kept. When the menu won't open, reset from a terminal:

```bash
silere reset                    # show what would change, change nothing
silere reset --apply            # settings, edited files, leftovers and caches, then restart
silere reset --apply --history  # also clear notification history (can't be undone)
silere reset --undo             # put back what the last reset replaced
```

A settings file that won't parse is saved aside, not discarded. A reset leaves hooks, the Matugen palette,
autostart and the service alone. To reset by hand, stop Silere, back up `settings.json`, replace its contents
with `{ "__version": 11 }` and start Silere again.

## Updates and diagnostics

Settings › Overview checks for releases, shows their notes and installs them; from a terminal,
`silere update` checks and `silere update --apply` installs ([updates and recovery](updates.md)). Device checks
in Overview show audio, lighting and radio state with fixes, and Copy diagnostic report collects versions, tools
and device states without names, addresses or serials. `silere doctor --json` prints the same report in a
terminal.
