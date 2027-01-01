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

- Settings › Overview lists the settings you changed beside their defaults, and puts single ones back.
- Settings search leads to what Settings does not hold: Wi-Fi networks, Bluetooth devices and VPN, notification history, the
  calendar and the screen's brightness. A result that is one of Home's lists opens that list.
- Type on Home to search: `wifi` leads to the networks, `shutdown` to the power list, `font` to the setting. In notification
  history the letters search there.
- The menu has a Search button above Power. Ctrl+F on Home and Now Playing does the same, and so does `silere menu search`
  on a key. Until you type, it lists what it can do: switch Do Not Disturb, take a screenshot, open the networks and more.
- The search does things too: Enter on Do Not Disturb, Keep Awake, Night Light, Presentation Mode or Airplane Mode switches it
  where it stands, and Enter on a screenshot, a recording, the color picker or copying text starts it.
- The search knows your keyboard shortcuts on Hyprland: `close window` answers with its keys, and `super q` with what they do.
- The search takes a phrase as you would say it: `turn off wifi` leads to the networks, `mute notifications` and `focus mode`
  to Do Not Disturb, `take a screenshot` to the screenshot and `turn off computer` to the power list. `help` leads to Device
  checks. What is already on or off as you ask stays that way.
- The calendar's forecast gives the chance of rain or snow under the hours and days where it is 20% or more.
- A right-click anywhere on a tile or on the volume bar opens the list behind its arrow.
- Silere takes the icon theme you chose for GTK apps when no Qt platform theme names one. Icons came from whichever installed
  theme had them, so a mail icon could be near-black on a dark card. `silere restart` picks up a change.
- The card of a saved screenshot or recording has a Delete button, which moves the file to the trash.
- A saved screenshot or recording opens from its entry in notification history, as a click on its card does.
- A Wi-Fi network that could not be joined says so in a card when its list is closed by then, with the reason.
- A card about a failed Wi-Fi or Bluetooth connection, or a VPN that went down, opens that list on Home when you click it.
- Quick actions counts the notifications that were held back on its Do Not Disturb row, as Home does. A click on the count
  opens notification history.
- Now Playing and Home show the cover as a sleeve with its record beside it. The record turns while music plays, slides back
  on a pause, and changes with the track. Settings › Media › Spinning record brings the plain cover back.
- A track without a cover gets one made from the player's icon, in the icon's own color.
- Settings › Theme has a Background pattern for the menu, Settings, popups and notifications: Glow, Aurora, Dots, Grid,
  Contours or Plain, with a Pattern strength.
- Settings › Theme has a Background tint that sets how much of the accent color the neutral greys take on, from none to four
  times the usual.
- Dotted, a look with dots and tinted greys.

### Changed

- Settings shows the next page right after the last one: it is built from the moment you press the row, where the pane stood
  empty for up to a sixth of a second.
- The seek line in Now Playing and on Home runs the full width with its times below, and Home's length can be clicked for the
  time left too. Back, play and next are one control with larger buttons, and the player's own volume is a slim line under them.
- A tile on Home ends in its arrow, behind a thin line that lights up under the pointer, and its list grows out of the tile.
- Dividers in menus, lists and popups fade out at both ends and are the same everywhere.
- In notification history, a click on an entry with nothing more to read goes to the window that sent it, as Enter and a
  middle-click do. The pointer turns to a hand where a click leads somewhere. An entry opened to read has a button for it,
  with the title of the window it goes to.
- A click on the weather in Home's header opens the calendar with the forecast, as a click on the date does.
- On a 12-hour clock an event inside one half of the day names that half once, `9:00-10:00 AM`, which leaves its name more
  room in the calendar and on Home.
- Quick actions shows how warm Night Light is and the next sunrise or sunset, as Home does.

### Fixed

- Changing pages in Settings quickly no longer crashes Silere. A page left while it was still being built could take the
  shell down a moment later.
- Folds, switches and icons no longer stop working now and then until their page is opened again. Qt's memory collector
  could empty an object that was still in use ("Cannot find member data" in the log).
- After a crash the shell comes back every time. About one crash in twelve left the desktop without a bar and notifications
  until Silere was started by hand, because Quickshell had lost the path of its config on the way.
- `silere doctor` names the line in a service file that keeps the shell down after a crash, as 1.10 and 1.11 wrote it and a
  hand-written service may still have it, and says when no service is there to restart it.
- The clock on a side bar shows the bell for missed notifications and Do Not Disturb while Keep Awake is on too, on a line
  of its own.
- Center in the free space works on a side bar.
- Weather on the bar shows on a side bar too, under the clock. It only showed while you pointed at the clock.
- Notifications line up with the menu beside a side bar. They stood a few pixels further out.
- Artist, and the window title's App name and App icon, say that they need a top or bottom bar instead of doing nothing on a
  side bar.
- The calendar's next days stand under a line of their own. With large text a day's name sat right under the hours and read
  as a label for them.
- The date on a compact bar keeps clear of the time, and its gap grows with the interface size.
- Settings search says under which heading a setting stands when its name needs it, as in Bar › Line lights up for, and lists
  those after the rest: "temperature" leads with the CPU's temperature, not with what lights the bar's line.
- Settings search takes "wallpaper" to the color source.
- On a 12-hour clock the quiet hours no longer run into their sliders: a whole hour reads 10 PM.
- Settings search finds the rows that hold no setting, such as Release notes, Current look, Default apps and Restore
  default settings, and opens the page at that row.
- Settings search takes "move bar" to the bar's position and "custom color" to the accent, lists Accent once with the
  name its row shows, and says 100% for a line at full strength, not 300%.
- Opening a search result on the page that is already open scrolls to a row near its top.
- The power list opened by its own key keeps Home in two columns beside it. The menu grew to twice its height.
- Release notes and package lists in Settings line up with the rows above them.
- The Accent row names its color in full at large interface sizes.
- Home's Night Light tile says Off when it is off, before the next sunrise or sunset.
- Settings › Widgets says how to use its list in one line, not two, and spaces its groups as every other page does.
- Sliders and status rows in Settings have the same height and text lines as the rows around them.
- The calendar's weather line no longer runs into the day's high and low when it names the city.
- At a large interface size the wallpaper icon no longer touches the first accent color.
- In the notification history, the Apps title stands over its icons and a card's arrow on its last line.
- The dividers in Quick Actions start where its icons do.
- In Settings › Widgets, a tray app has a note beside its switch only when the switch does not say it already.
- When there are no wallpaper colors yet, Settings › Theme says why right under Reload palette.
- At a large interface size the play button in Now Playing no longer touches the seek bar and the edge of the menu.
- A cover that is not there yet when a track starts is tried again in every place that shows it, not only in Now Playing.
- The workspace preview has rounded corners that follow its card.
- A dropdown opened beside notifications grows smoothly to the height of its list. It jumped there when the cards made room.
- A double click on a new Bluetooth device pairs it. The second click called the pairing off. The row says Pairing, and asks
  before it cancels.
- In Settings › Widgets, what a widget does fits its row at large text sizes too.
- Settings closed from a search fades with its results. The page behind them flashed up first.
- The calendar keeps the day you picked as it closes, and Quick actions its open list. The day jumped back to today and the
  list folded up in the fade.
- The search leaves out a charge limit, Wi-Fi networks and Bluetooth devices on a computer that has none.
- On a computer with few switches, such as a desktop without Wi-Fi, Home's tiles fill the menu. A strip stayed empty under them.
- With Reduce motion on, an urgent notification stays above Settings on a small screen, as it does without.
- The player's buttons follow Roundness and are square in the Sharp look. In high contrast their outline follows their shape.
- Settings › Theme says that high contrast keeps every background plain, where Background pattern seemed to do nothing.
- The lists of busy programs show their memory exactly. It read up to a few MB low, and the smallest programs were left out.

## Releases

- [1.15.1](docs/releases/1.15.1.md) — 2026-12-31
- [1.15.0](docs/releases/1.15.0.md) — 2026-12-31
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
