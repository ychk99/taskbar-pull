# Changelog

All notable changes to Taskbar Pull. Versions follow [Semantic Versioning](https://semver.org/).

## 1.1.2 - 2026-12-24

### Fixed
- A window you send to another screen and back returns to the size and place it had. Before, it
  got smaller on each trip between screens of different shapes, for example a wide monitor and a
  tablet.
- A window keeps its shape on a screen of another shape. If it is too big for that screen, it is
  made smaller there without being stretched or squeezed, and a window in a corner or against an
  edge of the screen is in the same place on the new screen.
- A window snapped to a part of the screen, a half for example, takes the same part of the other screen.
  Before, it went back to the size it had before you snapped it, and to the old screen when you
  maximized and restored it.
- Picking the window you are already using from the thumbnails of another screen's taskbar brings it
  to that screen. Before, nothing happened, and you had to minimize the window first.
- After a click on the desktop or on an empty part of a taskbar, the taskbar button of the window you
  used last brings it to that button's screen. Before, the window came to the front on its old screen.
- Closing a window with the X on its thumbnail does not move the window that comes to the front after it.
- Windows 10: a quick Alt+click on the button of an app with several windows (a tap on a touchpad, for
  example) opens its thumbnails. Before, they closed again at once.
- Windows 10: when you connect from a tablet or a phone, the first tap on a taskbar button after Taskbar Pull
  starts brings the window to that screen. Before, the window came to the front on its old screen.
- A busy disk no longer holds up the window you picked: the log is written when nobody uses the mouse or the
  keyboard. Before, each click waited for it.
- A PC that is short of memory can keep Taskbar Pull waiting for several seconds after a click. Your pick now
  still counts after that. Before, it could be given up too early.
- With administrator rights, Taskbar Pull runs like any other app. Before, Windows treated it as background
  work, which gets the processor, the memory and the disk last.

## 1.1.1 - 2026-12-17

### Fixed
- Tapping an app button in a remote Windows session now brings its window to the screen
  you tapped, even if the mouse pointer is on another display. This works with the virtual
  touchscreen used by Artemis and Vibepollo on screens where Plain click is enabled.
- The first tap after connecting works even when Windows announces the touchscreen
  after the finger is already down. Swipes, long presses and multi-finger gestures are ignored.

## 1.1.0 - 2026-12-14

### Changed
- A new look for the welcome window, the settings and the About box, in the style of Windows 11.
  They follow the light or dark mode and the accent colour of Windows, use the Mica material on
  Windows 11, and are sharp at every display scaling, including after a move to a screen with a
  different scaling.
- Settings are grouped in cards under clear headings, with switches for each option and a slider
  for the wait time. Tabs at the top lead to the General, Game guard and Advanced pages (Ctrl+Tab
  works too), and every option can be reached with the keyboard.
- Screens are listed in plain words: their name, where they are (for example "Left of the main
  screen") and their scaling.
- The windows and their taskbar buttons show the Taskbar Pull icon.
- The menu of the notification-area icon follows the dark mode of Windows.
- Clearer wording in English and French. The About box shows the version, a short description,
  the licence and the project link.
- After a change of language, the settings window opens again on the page you were on.

### Fixed
- Maximized windows now open maximized on the screen you picked and come back there after you
  minimize and reopen them or restore them down. Some apps (Claude, Discord, Visual Studio Code and
  others) used to bring them back to the screen they came from.
- When an app asks for a PIN or password before it opens (an app lock, for example), clicking into
  that prompt no longer cancels the move: Taskbar Pull waits while you unlock the app, then brings
  it to the screen you picked.
- A window you pick from the thumbnails of a grouped taskbar button now always comes to the screen
  you clicked. Before, it sometimes did not move.
- The log no longer reports a failed move for maximized windows that reach a few pixels past the
  edges of the screen.

## 1.0.0 - 2026-11-02

First public release (release candidate prepared 1 Nov 2026).

### Added
- Tray app with its own icon and menu: Enabled, Settings…, Open log folder, About, Exit; the
  tooltip shows the current state, the icon turns grey when disabled.
- First-run dialog (English or French, following the Windows display language) explaining what the
  app does, with Alt+click (on), plain click (off; all screens or chosen screens) and start with
  Windows (on). Nothing changes until the user clicks Start.
- Settings window: per-screen plain-click list (by monitor name, refreshed when screens change),
  game guard lists, arm time, logging, start with Windows, language (automatic, English, French),
  and admin mode (installer and portable versions only).
- Settings in `%APPDATA%\Taskbar Pull\settings.ini`; daily logs in `%LOCALAPPDATA%\Taskbar Pull\logs`,
  kept 14 days.
- Start with Windows through the HKCU Run key, the admin-mode scheduled task, or the MSIX startup task.
- Admin mode: a scheduled task, created after a UAC confirmation, starts Taskbar Pull elevated so it
  can move windows of apps running as administrator; switching it off removes the task.
- Game guard defaults for the standard game folders of Steam, Riot, Epic, GOG Galaxy, EA, Ubisoft,
  Xbox app, Amazon Games, Rockstar and itch.
- Packages: portable zip, per-user Inno Setup installer, MSIX for the Microsoft Store, winget
  manifest draft; PowerShell build scripts and a GitHub Actions release workflow.

### Engine (unchanged from the private helper it grew out of)
- Minimized windows, background windows, the already-active toggle, combined-button thumbnails and
  Alt+click directly on a thumbnail; maximized windows are maximized there too, other windows keep a
  proportional size across DPI and end up fully on the screen.
- No key is ever sent into a full-screen window or a listed game.

### Fixed (compared with the private helper)
- Game guard race: the mask key was also sent while the taskbar had the focus, and could then
  reach a full-screen window that Windows activated a few milliseconds later (seen when Alt+clicking
  a full-screen window's own taskbar button). The key is now held back while the taskbar or other
  shell UI has the focus.
