# Testing Taskbar Pull

Five test scripts in `tests\` check a build. Run them with Windows PowerShell 5.1 on a PC with at
least two screens, each with its own taskbar:

```powershell
powershell -File tests\run-engine.ps1  -AppDir dist\stage\TaskbarPull        # engine cases, code only
powershell -File tests\run-touch.ps1   -AppDir dist\stage\TaskbarPull        # taskbar taps, code only
powershell -File tests\run-windows.ps1 -AppDir dist\stage\TaskbarPull        # windows, code only
powershell -File tests\run-cases.ps1   -AppDir dist\stage\TaskbarPull        # click cases, real input
powershell -File tests\run-ui.ps1      -AppDir dist\stage\TaskbarPull -Steps FirstRun,Settings,Tray,Keys
```

- **Code only** (`run-engine.ps1`, `run-windows.ps1`): no mouse or keyboard input, no hooks, nothing
  activated or shown on screen, and the PC's own Taskbar Pull and settings are left alone, so these
  run on a locked PC or while someone uses it. They do not start while a game or a full-screen app
  is in front.
- **Touch** (`run-touch.ps1`) uses the bounds of visible Windows 11 taskbar buttons. It checks
  tap recognition, swipes, long presses, duplicate mouse events, display changes and screen
  selection without sending input or moving windows. During a native touch stream it also
  uses the virtual touchscreen descriptor to test in-memory single and multiple contacts.
  On a locked desktop it checks that the lock screen cannot trigger a pull, then tests the
  app button bounds and target display separately. It reports the unavailable gesture tests.
- **Real desktop** (`run-cases.ps1`, `run-ui.ps1`): the click cases send real input (SendInput, and
  taps on a virtual touchscreen) and the settings cases open the app's windows on screen, so both only
  run while nobody uses the PC:
  `tests\harness.ps1` waits until the PC has been idle for 2 minutes, is unlocked with no screen saver
  running, and has no game or full-screen app in front, and aborts a burst as soon as real input
  arrives. It also waits while the window in front has more rights than the tests (an app running with
  administrator rights, the tests without them): Windows then drops their clicks without an error. A click or tap goes to a taskbar, its thumbnails, the desktop or a window of the tests, never to
  a window of another app: what is at its place is looked up just before it, and the case fails without a
  click when it is something else. They use their own test windows (renamed
  copies of the AutoHotkey interpreter running `tests\tpwin.ahk`, so each has its own taskbar button,
  found through UI Automation), run the app under test with `APPDATA` and `LOCALAPPDATA` pointed at a
  test profile, ask the PC's own Taskbar Pull to exit first and start it again at the end (through its
  admin-mode task when it has one). A copy running with administrator rights hides its path from
  the tests, so they take it from that task; they never start the app under test while the PC's own
  copy runs, because a second Taskbar Pull hands its start over to the one already running.

## Click cases (`run-cases.ps1`)

| Case | What it checks |
|---|---|
| 1 | Minimized window, Alt+click its button on the other screen's taskbar: restored there |
| 2 | Maximized background window: moved, still maximized |
| 3 | Normal background window on the second screen, Alt+click on the primary taskbar: moved back |
| 4a | Active window, Alt+click its button on another screen: Windows minimizes it, Taskbar Pull restores it there |
| 4b | Active window already on that screen: the normal minimize is left alone |
| 4c, 4d | The desktop (4c) or a taskbar (4d) in front, Alt+click the button of the window used last, on another screen: Windows brings it forward without minimizing it, and it is moved there |
| 5 | Combined button, Alt+click opens the thumbnails, plain click on one: that window is moved |
| 5a | The same with the thumbnail of the active window: it is moved too |
| 5b | The active window is the only one of its app: its thumbnail opens by pointing at the button, Alt+click on it moves the window |
| 5c, 5d | Alt+click on the X of a thumbnail closes that window; the active window (5c), or the one Windows brings forward after the active window was closed (5d), is not moved |
| 5e | Plain click opens the thumbnails, Alt+click directly on one: that window is moved |
| 6 | Plain click with plain click off: normal Windows behaviour |
| 7 | Alt+click inside a window: nothing happens |
| 8 | Window with a classic menu bar: moved, not left in menu mode |
| P | Plain click on all screens |
| P2 | Plain click only on one chosen screen (by name) |
| F1 to F4 | Plain click on, a tap with a finger on a button of another screen's taskbar: a minimized window (F1), the active window (F2), a background window, back to the main screen (F3), the window used last while the desktop is in front (F4). Each is moved to the screen of the tap |
| F5, F6 | A tap on a combined button opens the thumbnails, a tap on one of them: a background window (F5) and the active window (F6) are moved |
| G1 | Full-screen test window in front, Alt+click another button: the full-screen window receives no key |
| G2 | Alt+click the full-screen window's own button: it receives no mask key and no Esc |
| T | Tray menu: Enabled off, Alt+click does nothing; on again, it works |

Each case starts with a click on the desktop where no window covers it, which ends a request that the case
before it may have left open (it waits 9 seconds instead when windows cover the desktop on every screen;
4c and F4 then put the desktop in front without a click).
The clicks are as quick as a tap on a touchpad: the button is released right after it was pressed.
`-SlowDiskMs 2500` tests a copy of the app for which each write of its log takes 2.5 s, as on a PC whose disk is busy.

The taps go to a virtual touchscreen that the harness adds while it runs (CreateSyntheticPointerDevice), the
kind that a streaming app uses for the touches of a tablet. F1 is the first tap after the app starts, on a
touchscreen it has not seen yet. On Windows 10 a tap also moves the mouse pointer and makes a mouse click,
which the app must not take for a second request.

Windows 10 and Windows 11 25H2 close the thumbnails that opened by pointing at a button as soon as Alt or another key is
pressed (Ctrl excepted), with or without Taskbar Pull; Windows Server 2025 does not. The tests look what the PC's
Windows does before the first of 5b, 5c and 5d. Where Alt closes the thumbnails, these cases click without Alt, with
plain click on. The mouse goes to a button in small steps, as a hand moves it: when it jumps there, Windows 11 25H2
often opens no thumbnail.

The tests close Start or Search first when one of them is open: it lies over the windows and gets the tests' keys.

.NET's UI Automation does not see the thumbnails of Windows 11, so the cases with thumbnails (5 to 5e, F5, F6)
click them by their layout (172 px wide items centred on the button, 104 px above it, at 100 % scaling). Windows
does not always report the window that a thumbnail click brings forward (no foreground event, seen
on Windows 11 25H2 in December 2026), so once the thumbnails were in front the engine also checks
the foreground itself while a request is open; the log then shows "came forward from the taskbar
thumbnails without a foreground event". Requests started by the engine cases never do this check.

## Settings cases (`run-ui.ps1`)

The app's own windows are driven with window messages (BM_CLICK, BM_GETCHECK) on their controls.
The app under test is a copy of the build whose start-with-Windows and admin-mode code use stand-ins
(the registry key `HKCU\Software\Taskbar Pull tests\Run` and the task name "Taskbar Pull tests (admin
mode)"), so pressing Start or OK never changes the PC's own Run value or admin-mode task; the test key
is removed at the end.

- **FirstRun**: the welcome window appears; before Start nothing exists (no saved settings, no Run
  value, no hook); after Start the settings file and the Run value exist and the engine is on.
- **Settings**: a second launch opens the running instance's settings; plain click + one screen +
  start with Windows are saved, survive a restart and show again; the three tabs open; start with
  Windows off removes the Run value.
- **Tray**: the tray menu opens in English and French; a picture of it goes to `docs\screenshots`
  (a screen capture of the menu's rectangle, so the PC must not be locked).
- **Keys**: the welcome window (started after a mouse move), and the settings window and the About box
  (their tray menu items clicked with the mouse) open without access-key underlines; while Alt is
  held down they show them, as in other Windows 11 apps. Pictures of both states go to
  `test-ui-keys` next to `-Out`. When the Windows setting "Underline access keys" is on, every
  window shows them and this step fails.

## Window cases (`run-windows.ps1`)

`tests\ui-preview.ahk` opens the welcome window, the General, Game guard and Advanced pages of the
settings and the About box of the build, in English and French, in light and dark mode, cloaked so
they never show on screen, and saves a picture of each with PrintWindow. For each window it checks
that every control is inside the window, that no two controls overlap and that one-line texts (buttons,
tabs, screen names) fit. `-Dpi 120,168,240` lays the windows out for 125 %, 175 % and 250 % scaling as
well; `-Keys` also walks the Tab order and the access keys (Alt+letter) with posted key messages, which
gives the test window the focus inside its own process, so use it only on a PC nobody is using.
`-Shots docs\screenshots` copies the pictures taken at the screen's own scaling there; the pictures in
`docs\screenshots` come from a 1920x1080 screen at 100 %, taken with `-SampleNames`, which shows the
screens as "Monitor 1", "Monitor 2"... from left to right instead of their models. The
pictures show each window as it opens with the mouse: no access-key underlines.

## Engine cases (`run-engine.ps1`)

No mouse or keyboard input and no hooks: `tests\engine-cases.ahk` calls the engine's own functions
(`MoveWin`, `MapRect`, `ClickAt`, `OnWinEvent`) of the build in `-AppDir` with test windows from `tests\tpwin.ahk`,
so these cases also run on a locked PC or while someone uses it. The test windows never take the
focus and are cloaked (`-Visible` draws them); the prompt window is invisible and click-through.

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
| A1 | The active window is picked from the thumbnails of another screen's taskbar: moved there once the thumbnails are gone |
| A2 | It is not moved when it comes back to the front by itself: more than 0.3 s after the mouse button was released, after the button was released away from the thumbnails, after the click closed a window, when another window came forward, or when it was minimized before |
| A3 | Its button clicked while the desktop or a taskbar is in front: moved there; not when the click was on no app button, or while its app was in front |
| A4 | The X on the thumbnail of the active window: the window that Windows brings forward then is not moved, and the next one picked from the thumbnails is |
| A5 | A quick click on a busy PC is over before the engine has finished noting it, so the window event that completes the request (a minimized window is restored) or ends it (Alt+Tab) arrives in the middle of that: the window is moved, or the request is over, without an error |
| A6 | A PC that is out of memory keeps the engine waiting for 2.5 s at the click and for another 2.5 s after it, longer than a request lasts (1.5 s in this case): the window that comes forward after that is moved, and a request for which none comes ends by itself |
| R1 | The placement rule alone, no window: for a tablet (3200x2016 work area) and a 16:9 screen (2560x1368), 3840x2064 and 2560x1368, 3840x2064 and 1920x1032, and a portrait screen (1440x2488) and 2560x1368, windows of five shapes and places go there and back 5 times, starting on either screen: the size comes back to the pixel (within 1 px when the window starts on the screen with more pixels), does not change after the first round trip, and a window against an edge is against the same edge on both screens |
| R2 | A window goes there and back 5 times between the two connected screens whose shapes differ most: exactly the same rectangle on each screen every time; on the other screen, the same shape and the same share of the work area |
| R3 | A window as tall as its whole screen (over the taskbar, like a game in a borderless window) is too tall for the other screen: made smaller there with the same shape, inside the work area; sent back, exactly its old rectangle |
| R4 | A window resized by hand on the other screen goes back with the proportional size of its new rectangle, not with its old one |
| R5 | When the work area of the screen a window came from has changed since (the test changes the record, as if the taskbar of that screen had grown by 40 px), it goes back with the proportional size, not with its old rectangle |
| R6 | A maximized window, 3 round trips: maximized on each screen, with exactly the same restore rectangle there each time |
| R7 | A minimized window sent there and back: restored on each screen, and back exactly at its old rectangle |
| R8 | A window partly beyond the left and the bottom edge of its screen: on the other screen all of it is visible, against the same edges; sent back, it has its old size, inside the work area against the same edges, not behind the taskbar |
| R9 | A window snapped to the full height of its screen (Windows then keeps a second rectangle for it, the one from before): it takes the same part of the other screen, and it is there again after a minimize and restore and after a maximize and restore; sent back, it has exactly the rectangle it had while snapped |
| R10 | Windows against the left and the right edge of each screen, as high as the work area, so that their invisible borders reach onto a screen beside it: placed there exactly, and back at exactly the same rectangle after a trip to the other screen. With a per-monitor DPI aware window, a system DPI aware one and one that is not DPI aware, whose coordinates Windows converts on screens with another scaling |

## Test PCs

- **PC 1**: Windows 11 25H2 (build 26200), a 2560x1440 screen at 150 % (main) and a 3840x2160 screen
  at 200 % to its left.
- **PC 2**: Windows 11 (build 26300), a 3840x2160 screen at 200 % (main) and a 1920x1080 screen at
  100 % to its left.

## Results of 1.1.2 (24 Dec 2026)

### The finished version, on GitHub's machines

GitHub's machines with a second, virtual screen: Windows Server 2025, whose taskbar is the one of Windows 11,
and Windows Server 2022, whose taskbar is the one of Windows 10.

- Engine cases: 27 of 27 pass on each of five pairs of screens: 1024x768 at 100 % twice; 1920x1080 at 100 %
  and 3840x2160 at 200 %; 1920x1080 at 125 % and 3200x2136 at 250 %; the two screens of PC 2;
  3840x2160 at 200 % to the left of a main screen of 1920x1080 at 150 %.
- Windows snapped with Win+arrow keys, maximized, minimized or dragged with the mouse before or after they
  went to the other screen: 27 of 27 checks on each of these pairs.
- Click cases, the taps (F1 to F6) included: 27 of 27 pass on Windows Server 2025 with 1920x1080 at 100 % and
  3840x2160 at 200 %, with the two screens of PC 2, and on a machine kept busy by eight endless loops; 27 of 27
  on Windows Server 2022 with 1920x1080 at 100 % and 2560x1440 at 150 %, and there F1 to F6 also on a machine
  kept busy.
- Touch cases, with a virtual touchscreen present: 25 of 25 on both taskbars with the two screens of PC 2.
- 1.1.1 on the first of these pairs: 4c, 4d, 5a, 5b and 5d fail, 4a, 5 and 5c pass. Of the taps, F4 and F6 fail
  with the two screens of PC 2, and F1, F4 and F6 on Windows Server 2022.
- F1 failed on Windows Server 2022 because the first lookup of an app button took longer than the 0.1 s in which the
  mouse click that Windows makes of a tap was recognized. That time now starts after the lookup; the touch
  case for it ("promoted mouse during a slow lookup of the button ignored") fails without the correction.
- A5 fails on all five pairs with the engine as it was before the correction made for it. That fault was seen once
  in a click case, on a machine that noticed the click 3 s late.
- What a click does there: the window picked from the thumbnails or with its button is in front 3 to 12 ms after
  the mouse button is released, and the thumbnails are gone 4 to 9 ms later. The limits in the engine (PickMs,
  PickHoldMs) come from these.

### The last corrections, on GitHub's machines

The log is written in quiet moments, the time the PC keeps the app waiting does not count towards a request, and the
app runs at normal priority in admin mode.

- Engine cases: 28 of 28 with 3840x2160 at 200 % to the left of a main screen of 1920x1080 at 150 %, and on Windows
  Server 2022 with 1920x1080 at 100 % and 2560x1440 at 150 %. A6 fails on both with the engine as it was before.
- Click cases: 27 of 27 on the machines named above, the busy one included, and F1 to F6 on the busy Windows
  Server 2022. The touch cases pass there again.
- With a slow disk (`-SlowDiskMs 2500`): 27 of 27 with the two screens of PC 2, and the 11 cases run on Windows Server
  2022 (1, 4a, 5, 5a, 5e, 8, P, F1, F5, G1, T). With the log written at once, as before, the first two cases fail: the
  window has not moved in time.
- Ten clicks on a taskbar, 1.2 s apart, while each write of the log takes 2.5 s: the app notices 4 of them when it
  writes each line at once, as before, and 10 now.
- Memory full (1 to 1.5 GB of 16 GB free) and the disk kept busy, admin mode: 240 of 240 clicks on a taskbar noticed,
  the 80 with the version before the change included. The low priority is not shown to lose clicks there. The app ran
  at normal priority whether its old task or its new one started it.
- With windows of another app covering both screens, 27 of 27, and none of the clicks, taps and keys went to them.
- With the two screens of PC 1 and the log of the day before in place (26 Dec 2026): 27 of 27.
- Input sent by a program without administrator rights while a window with these rights is in front: Windows drops it,
  reports no error, and the time of the last input does not change. In the three other combinations of rights it
  arrives. The tests recognize the first one and wait.

### Windows 11 25H2, on GitHub's machines (27 Dec 2026)

The build of Windows that PC 1 has (26200.10251), on machines with an ARM processor and a second, virtual screen: a main
screen of 1920x1080 at 100 % and one of 3840x2160 at 200 % to its left.

- Click cases, the taps included: 27 of 27.
- Thumbnails that opened by pointing at a button are gone 0.20 to 0.24 s after Alt or an unassigned key is pressed,
  with and without Taskbar Pull. Ctrl does not close them.
- They open 0.4 s after the mouse reached the button in small steps, 10 of 10 times. When it jumps to the button, most
  times none opens.
- While Search is open, Windows leaves the main taskbar out of its list of windows (EnumWindows). The tests as they were
  before found no main screen then and stopped, there and on PC 1.
- The seven cases with thumbnails or the desktop in front (4c, 5 to 5e) also pass with the corrected tests on Windows
  Server 2025 with 1920x1080 at 150 % and 3840x2160 at 200 % to its left, and on Windows Server 2022 with 1920x1080 at
  100 % and 2560x1440 at 150 %.

### The finished version, on PC 1

In place since 24 Dec 2026, running with administrator rights, with the settings it had before.

- Its priority there, before the last corrections: processor below normal, disk and memory low. With them, normal for
  all three (25 Dec 2026).
- Click cases before the last corrections, on 24 Dec 2026, while the PC was short of memory and its disk was busy: the
  six taps pass, and 15 of the 21 others. 4c could not be set up (windows covered the desktop on both screens). 5b and
  5c clicked before the thumbnails were open, the test window of 5d did not open in time, and P clicked while the app
  was not running yet: the tests now wait for these. In 5e the app left no line about the second click, as
  with the clicks during a slow write above.
- These six cases again: on 25 Dec 2026 an app with administrator rights was in front and Windows dropped every click
  of the tests, so that run says nothing about Taskbar Pull. On 26 Dec 2026, 4c, 5e and P pass; 5b, 5c and 5d held Alt
  over a thumbnail that had opened by pointing, which Windows 11 25H2 then closes. On 27 Dec 2026, with the corrected
  tests and a third screen connected (3200x2136 at 250 %), 5b, 5c and 5d pass. All 27 click cases have now passed on
  PC 1: 21 of them with the version before the last corrections, these six with the finished one.
- The first window it moved, a maximized one, went from the 2560x1440 screen at 150 % to the 3840x2160 one at
  200 % in 110 ms, fully on it.
- Just before that, the first build had sent a maximized window to the other screen and back: on each screen it
  had exactly the restore rectangle of the time before.
- The log of 1.1.1 on that PC shows the fault behind A5 four times on 24 Dec, while the PC was short of memory.
  Each time the request was already over, so no click was lost.

### The finished version, on PC 2

In place since 28 Dec 2026, running with administrator rights, with the settings it had before. Installed and tested
while the PC was locked.

- Engine cases: 28 of 28.
- Touch cases: 4 of 4 on both taskbars, all that can run behind the lock screen. With a copy of the tests that looks
  behind it, 22 of 22 on both.
- Everyday use with the mouse, 28 Dec 2026, 09:27 to 12:31, from the app's log: 134 clicks on the taskbars, their
  thumbnails and flyouts. Eight windows came over from the other screen, two of them the active window, all fully on the
  clicked one; each move took 63 to 234 ms. 79 windows were on the clicked screen already. 14 requests ended without a
  window, almost all of them clicks on the clock, on notifications or on hidden icons. No error line.
- The click cases have not run there. They pass on GitHub's machines with the same two screens (above).

### A first build, on the test PCs

This build had the same size and place after a round trip, but not yet the corrections for snapped windows, windows
picked from thumbnails and quick clicks.

PC 2, locked: engine cases 19 of 19.

PC 1, with a third screen: a tablet showing a streamed Windows display, 3200x2136 at 250 % (work area
3200x2016), to the right of the main screen. The PC had little free memory during the tests.

- Engine cases: 19 of 19 pass. R2 to R7 used the tablet's screen and the
  2560x1440 screen at 150 %, the two screens whose shapes differ most: in R2 a window of 1760x1108 on
  the tablet is 1297x816 on the other screen and back at 1760x1108, in the same place, after each of
  the 5 round trips.
- R1 with the 1.1.2 engine: 40 runs of 5 round trips; the size comes back to the pixel in 33 and
  within 1 px in the other 7 (all of them starting on the screen with more pixels), and it does not
  change after the first round trip.
- The new cases with the 1.1.1 engine: R1 to R7 fail. In R2 the window is 1493x940 after one round
  trip and 773x488 after five; in R1, windows going between the portrait screen and a 16:9 one are a
  few pixels wide after five round trips.
- A first version of R3 used a test window that does not follow each screen's scaling: it came back
  1 px taller (2137 to 2138 px), because Windows rounds the coordinates of such windows on a screen
  whose scaling differs from the main screen's. R3 now uses a per-monitor aware window, which comes
  back exactly (5 runs).
- One full run on the busy PC missed M3, P3 and R2: a test window did not open or maximize within
  the test's waits. The waits are longer now, and the next full run passed 19 of 19.
- Touch cases: 21 of 21 on each 16:9 screen. On the tablet's screen a game filled the screen and
  covered its taskbar, so that run stopped before its checks.
- Window cases: 16 runs (English and French, light and dark, at the screen's scaling and laid out for
  125 %, 175 % and 250 %), 0 problems.
- Click cases: 14 of 15 in the full run. 5e (Alt+click on a thumbnail) passed in 1 of 3 runs: each
  time it missed, Windows had already made that window the active one before the click, so it was not
  moved. The finished version moves it (A1, 5a, 5b). 5 passed in all 3 runs. With the 1.1.1 build, 5
  and 5e passed in the one run made.
- Settings cases: FirstRun, Tray (English and French) and Keys pass. The Settings step missed twice
  on the busy PC, probably because the second start of the app, which opens the settings of the copy
  already running, came while that copy was still starting. The settings window opened in the Keys step.
- The live cases waited while the PC's screen saver, which asks for the sign-in when it ends, was on;
  the harness now checks for a locked PC and a running screen saver.
- Mica on screen: with the settings window in front (dark mode), its title bar and header show the
  Mica tint, RGB 29,33,35, and not the plain page colour, 32,32,32 (a screen capture of the window).
- The build also passes in a Windows PowerShell that PowerShell 7 started with Start-Process, which
  has no Get-FileHash.
- winget: the templates filled with 1.1.1's version, release date and installer hash give the four
  manifests merged for 1.1.1; `winget validate` passes on the 1.1.2 manifests.

## Results of 1.1.1 (17 Dec 2026)

- Both PCs passed the 12 engine cases and 20 window layout runs. The installer preserved
  their settings and admin startup configuration. The installed files matched the build.
- On PC 1, all three taskbars passed 24 checks each with a virtual touchscreen. These included
  three in-memory report tests per taskbar using its device descriptor.
- The final installed build handled a native Windows touch on the secondary taskbar. The first
  tap on a new virtual touchscreen restored a minimized test window from the 150% display and
  moved it fully onto the 3200 × 2136 display at 250%. The mouse pointer did not move.
- With the test input generated by a standard user process, the normal listener received the
  press, update and release. The elevated listener received only device arrival and removal
  notifications. The cross-monitor test passed with both processes elevated. Both streaming
  hosts ran as Windows services.
- PC 2 was locked. Four checks passed per taskbar, including rejection of touches on the lock
  screen. A live remote touch was not tested on that PC.

## Results of 1.1.0 (14 Dec 2026)

- Engine cases on the final 1.1.0 build: 12 of 12 pass on PC 1 (3840x2160 at 200 % to 2560x1440 at
  150 %) and on PC 2 (1920x1080 at 100 % to 3840x2160 at 200 %).
- Window cases on the final build: 0 problems. PC 1: 16 runs at 150 % and laid out for 125 %, 175 %
  and 250 %. PC 2: 20 runs at 200 % and laid out for 125 %, 150 %, 175 % and 250 %.
- Click cases on PC 1: all 15 pass on the final build. With the first 1.1.0 build, 5 and 5e failed
  in some runs: Windows did not report the window that the thumbnail click brought forward, so it
  was not moved. The engine now also checks the foreground itself once the thumbnails were in front;
  5 and 5e then passed in 3 rounds in a row and in the full run.
- Settings cases on PC 1, with the stand-ins: FirstRun, Settings (saved, shown again after a restart,
  start with Windows on and off), Tray (English and French) and Keys (the welcome window, the
  settings window and the About box opened with the mouse show no access-key underlines; with Alt
  held down they show them) all pass.
- Click cases and settings cases on PC 2: not run, the PC was in use and then locked.
- The access-key walk of a first build found that the access key of a label on a hidden page reached
  the next shown control (the OK button). Access keys now only reach controls that are shown, and the
  walk checks it ("a key of a hidden page" does nothing).
- PrintWindow does not capture Mica: in the pictures the header shows the colour Windows uses when the
  window is not active.

## Results of 1.0.1 (13-14 Dec 2026)

- Engine cases on the 1.0.1 build: 12 of 12 pass on PC 1 (3840x2160 at 200 % to 2560x1440 at 150 %)
  and on PC 2 (1920x1080 at 100 % to 3840x2160 at 200 %, session locked). The 1.0.0 engine fails
  M3, M4, O1 and P1 to P5 on PC 2.
- Click cases and UI cases: not run (they send real input and need an idle PC; PC 2 was locked).

## Results of the 1.0.0 release candidate (PC 1, Windows 11 25H2, 1 Nov 2026)

Screens: 2560x1440 at 150 % (main) and 3840x2160 at 200 %.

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
