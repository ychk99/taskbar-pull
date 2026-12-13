# Testing Taskbar Pull

The tests drive the real Windows desktop with simulated input (SendInput), so they only run while
nobody uses the PC: `tests\harness.ps1` waits until the user has been idle for 2 minutes and no game
or full-screen app is in front, and aborts a burst as soon as real input arrives. They use their own
test windows (renamed copies of the AutoHotkey interpreter running `tests\tpwin.ahk`, so each has its
own taskbar button, found through UI Automation) and run the app under test with `APPDATA` and
`LOCALAPPDATA` pointed at a test profile.

Run with Windows PowerShell 5.1 on a PC with at least two screens, each with its own taskbar:

```powershell
powershell -File tests\run-cases.ps1 -AppDir dist\stage\TaskbarPull            # click cases
powershell -File tests\run-ui.ps1 -AppDir dist\stage\TaskbarPull -Steps FirstRun,Settings,Shots
powershell -File tests\run-engine.ps1 -AppDir dist\stage\TaskbarPull           # engine cases, no input
```

## Click cases (`run-cases.ps1`)

| Case | What it checks |
|---|---|
| 1 | Minimized window, Alt+click its button on the other screen's taskbar: restored there |
| 2 | Maximized background window: moved, still maximized |
| 3 | Normal background window on the second screen, Alt+click on the primary taskbar: moved back |
| 4a | Active window, Alt+click its button on another screen: Windows minimizes it, Taskbar Pull restores it there |
| 4b | Active window already on that screen: the normal minimize is left alone |
| 5 | Combined button, Alt+click opens the thumbnails, plain click on one: that window is moved |
| 5e | Plain click opens the thumbnails, Alt+click directly on one: that window is moved |
| 6 | Plain click with plain click off: normal Windows behaviour |
| 7 | Alt+click inside a window: nothing happens |
| 8 | Window with a classic menu bar: moved, not left in menu mode |
| P | Plain click on all screens |
| P2 | Plain click only on one chosen screen (by name) |
| G1 | Full-screen test window in front, Alt+click another button: the full-screen window receives no key |
| G2 | Alt+click the full-screen window's own button: it receives no mask key and no Esc |
| T | Tray menu: Enabled off, Alt+click does nothing; on again, it works |

The Windows 11 thumbnail flyout is not exposed to UI Automation, so case 5/5e click the thumbnail by
its layout (172 px wide items centred on the button, 104 px above it, at 100 % scaling).

## UI cases (`run-ui.ps1`)

- **FirstRun**: the consent dialog appears; before Start nothing exists (no settings file, no Run
  value, no hook); after Start the settings file and the Run value exist and the engine is on.
- **Settings**: a second launch opens the running instance's settings; plain click + one screen +
  start with Windows are saved, survive a restart and show again; start with Windows off removes the
  Run value.
- **Shots**: screenshots of the app's own windows (first-run, settings tabs, tray menu) in English and
  French, at the screen's scaling and at 100 % (`__COMPAT_LAYER=DPIUNAWARE`), into `docs\screenshots`.

## Engine cases (`run-engine.ps1`)

No mouse or keyboard input and no hooks: `tests\engine-cases.ahk` calls the engine's own functions
(`MoveWin`, `ClickAt`, `OnWinEvent`) of the build in `-AppDir` with test windows from `tests\tpwin.ahk`,
so these cases also run on a locked PC or while someone uses it. The test windows never take the
focus and are cloaked (`-Visible` draws them); the prompt window is invisible and click-through.
The runner does not start while a game or a full-screen app is in front.

| Case | What it checks |
|---|---|
| M1 | Maximized window (system DPI aware) moved to the other screen: maximized there, restore position there, back there after minimize and restore and after un-maximize |
| M2 | The same with a per-monitor DPI aware window, which must also be at the target screen's DPI |
| M3 | The same with a window that puts back its old restore position while its DPI changes, as Electron apps (Claude, Parley, Discord, Visual Studio Code) do |
| M4 | That window minimized while maximized: restored maximized on the other screen, restore position there |
| N1, N2 | Normal and minimized normal windows: normal and fully on the other screen |
| O1 | Maximized window whose frame overhangs the screen by its border: counted as moved |
| P1, P2 | Another app's prompt (a topmost tool window, like an app lock's PIN prompt) comes forward after the click: clicks in it keep the request past the arm time; once it closes, the app's window that comes forward (P1) or is restored (P2) is moved |
| P3 | A click into a prompt that was already there before the click cancels the request, as before |
| P4 | A prompt that came forward but is not used ends the request |
| P5 | A prompt that appears after the click without taking the foreground: a click in it keeps the request |

## Results of 1.0.1 (13-14 Dec 2026)

- Engine cases on the 1.0.1 build: 12 of 12 pass on Home Desktop (DELL S2722QC 200 % to VG27A 150 %)
  and on Work Desktop (VX2719-PC-MHD 100 % to LU28R55 200 %, session locked). The 1.0.0 engine fails
  M3, M4, O1 and P1 to P5 on Work Desktop.
- Click cases and UI cases: not run (they send real input and need an idle PC; Work Desktop was locked).

## Results of the 1.0.0 release candidate (Home Desktop, Windows 11 25H2, 1 Nov 2026)

Screens: VG27A 2560x1440 at 150 % (primary) and DELL S2722QC 3840x2160 at 200 %.

- Click cases: all 15 pass on the final build (run at 17:39–17:41). An earlier run of the same
  build had 4 failures (1, 4a, 5e, T) caused by the test harness failing to bring its own test window
  to the front; the next run passed everything.
- UI cases: FirstRun, Settings, start with Windows on/off pass.
- Installer: silent per-user install with and without the startup task, and uninstall while the app
  runs: files, shortcut, Run value and uninstall key all removed; nothing written under HKLM.
- Admin mode: task created through the app's `/admin-task create` path from an elevated helper,
  hand-over from a normal launch to the elevated instance, `/quit` from a normal process reaching the
  elevated instance, task removed through `/admin-task delete`.
- MSIX: the package layout registered with `Add-AppxPackage -Register` (Developer Mode was already on),
  started with package identity, first-run dialog confirmed, settings written to the package's data
  folder, no Run value written, admin mode hidden, start with Windows switched off and on through the
  WinRT StartupTask API (state 0, then 2), package removed.
