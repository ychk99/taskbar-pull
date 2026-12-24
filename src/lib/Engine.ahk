; Taskbar Pull - engine: taskbar click detection, window placement and the game guard.
; Same engine as the original helper; settings come from the global S (see Settings.ahk).
;
; Clicking a window's button on a taskbar brings that window to the screen whose taskbar was
; clicked: minimized windows, background windows, the already-active toggle, combined-button
; thumbnails and Alt+click directly on a thumbnail. Maximized windows are maximized on the new
; screen, with their restore position there too; other windows keep their shape and cover the same
; share of the new screen, at the same place in the free space around them, fully on the screen. A
; window sent back to the screen it came from, untouched since, gets the size and place it had there.
; A request is kept while another app's prompt (an unlock prompt, for example) that came forward
; after the click is in use.
; Game guard: no key (mask key or Esc) is ever sent while the foreground window is full-screen
; or belongs to a listed game (exe name or path fragment).

global Armed := 0, Mask := 0, LastFg := 0, FgSeen := 0, EngineOn := false
global ShellClasses := Map(), ShellExes := Map()
global WinEventCb := 0, Hooks := []
; another app's prompt in front during a request (an unlock prompt, for example): the request is kept
; until PromptMs after the last click or key in it; once it closes, its window has PromptGoneMs to come forward
global PromptMs := 30000, PromptGoneMs := 5000
; the window that was active before the click, when it is the one picked, is in front again a few ms after the
; mouse button is released: PickMs is the limit. The thumbnails close by themselves 0.4 s after the mouse leaves
; them. Picked with its button, it must still be in front PickHoldMs later (Windows did not minimize it)
global PickMs := 300, PickHoldMs := 120
global MaskLateMs := 60                 ; after a quick click, see StartMask
global AppButtonAt := TouchButton       ; (root, x, y): is the point on an app button of the taskbar?
; windows moved to another screen (window handle -> where they were and where they were put), so that a
; window sent back gets its old rectangle again; at most MovedMax windows, windows that are gone are dropped
global MovedWins := Map(), MovedMax := 32, MovedSeq := 0
#Include %A_ScriptDir%\lib\Touch.ahk

EngineInit() {
    for c in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd", "TaskListThumbnailWnd", "XamlExplorerHostIslandWindow"
            , "Windows.UI.Core.CoreWindow", "Progman", "WorkerW", "NotifyIconOverflowWindow"
            , "TopLevelWindowForOverflowXamlIsland", "Shell_InputSwitchTopLevelWindow", "ForegroundStaging"
            , "MultitaskingViewFrame", "TaskSwitcherWnd", "#32768", "ApplicationManager_ImmersiveShellWindow"
            , "Windows.Internal.Shell.TabProxyWindow", "Xaml_WindowedPopupClass", "tooltips_class32", "SysShadow"
            , "Shell_LightDismissOverlay", "DV2ControlHost", "ControlCenterWindow", "Shell_Flyout"]
        ShellClasses[c] := 1
    for e in ["startmenuexperiencehost.exe", "shellexperiencehost.exe", "searchhost.exe", "searchapp.exe"
            , "shellhost.exe", "textinputhost.exe", "lockapp.exe", "widgets.exe", "widgetboard.exe"]
        ShellExes[e] := 1
}

; Installs the mouse hotkey and the WinEvent hooks. Nothing is hooked before this is called.
EngineStart() {
    global WinEventCb, Hooks, LastFg, FgSeen, EngineOn
    if EngineOn
        return
    PM()
    if !WinEventCb
        WinEventCb := CallbackCreate(OnWinEvent, , 7)
    for rng in [[3, 3], [0x14, 0x14], [0x16, 0x17]]   ; FOREGROUND, SWITCHSTART, MINIMIZESTART..END
        Hooks.Push(DllCall("SetWinEventHook", "uint", rng[1], "uint", rng[2], "ptr", 0, "ptr", WinEventCb
            , "uint", 0, "uint", 0, "uint", 2, "ptr"))     ; out of context, skip own process
    fg0 := DllCall("GetForegroundWindow", "ptr")
    LastFg := IsRealWin(fg0) ? fg0 : 0, FgSeen := fg0
    Hotkey("~*LButton", (*) => OnClick(), "On")
    EngineOn := true
    if S.PlainClick
        TouchStart()
    Log("start", Format("engine on | Alt+click: {} | plain click: {} | arm time {} s | {}"
        , S.AltClick ? "on" : "off", !S.PlainClick ? "off" : PlainDesc()
        , Round(S.ArmMs / 1000, 1), A_IsAdmin ? "elevated (admin mode)" : "not elevated"))
    Log("start", Format("game guard: no keys while the foreground is full-screen or one of: {} | paths containing: {}"
        , Join(S.GameExes), Join(S.GamePaths)))
    Log("start", "screens: " ScreensDesc())
}

EngineStop(reason := "") {
    global Hooks, EngineOn
    if !EngineOn
        return
    TouchStop()
    try Hotkey("~*LButton", "Off")
    for h in Hooks
        DllCall("UnhookWinEvent", "ptr", h)
    Hooks := []
    Disarm()
    EngineOn := false
    Log("stop", "engine off" (reason != "" ? " (" reason ")" : ""))
}

PlainDesc() {
    for scr in S.PlainScreens
        if (scr = "*")
            return "all screens"
    return S.PlainScreens.Length ? "screens " Join(S.PlainScreens) : "no screen chosen"
}

; Connected screens, in left-to-right order: [{name, hwid, gdi, rect, work, scale, primary}]
ScreenList() {
    list := []
    cb := CallbackCreate((hm, hdc, prc, lp) => (list.Push(MonInfo(hm)), 1), "F", 4)
    DllCall("EnumDisplayMonitors", "ptr", 0, "ptr", 0, "ptr", cb, "ptr", 0)
    CallbackFree(cb)
    ; sort by left edge (simple insertion sort)
    loop list.Length - 1 {
        i := A_Index + 1, m := list[i], j := i - 1
        while (j >= 1 && list[j].rect.l > m.rect.l)
            list[j + 1] := list[j], j--
        list[j + 1] := m
    }
    return list
}

; ---------------------------------------------------------------- click
OnClick() {
    PM()
    pt := Buffer(8, 0)
    DllCall("GetCursorPos", "ptr", pt)
    x := NumGet(pt, 0, "int"), y := NumGet(pt, 4, "int")
    if !TouchAlsoMouse(x, y)
        ClickAt(x, y, RootAt(x, y), AltDown())
}

; a click at (x, y) on the top-level window root (from OnClick; the code-only tests call it directly)
ClickAt(x, y, root, alt) {
    global Armed
    PM()
    cls := WinCls(root)
    zone := ClickZone(root, cls)
    if (zone = "") {
        if alt
            Log("pass", Format("Alt+click at ({},{}) on [{}] outside the taskbar: passed through, nothing done", x, y, cls))
        if (IsObject(Armed) && !KeepForPrompt(root, x, y, cls))
            Disarm(Format("click at ({},{}) on [{}], not the taskbar or its flyout", x, y, cls))
        return
    }
    mon := MonAt(x, y)
    if (alt && S.AltClick) {
        StartMask()
        Arm(zone = "flyout" ? "Alt+flyout" : "Alt", x, y, mon, cls)
    } else if (!alt && S.PlainClick && PlainMatch(mon)) {
        Arm(zone = "flyout" ? "plain+flyout" : "plain", x, y, mon, cls)
    } else if IsObject(a := Armed) {
        a.until := A_TickCount + S.ArmMs
        if (zone = "flyout")
            a.flyout := true
        Log("flyout", Format("plain click at ({},{}) on [{}] while armed: request kept", x, y, cls))
        PickStart(a, x, y, cls, ClickOrigin(cls))
    } else
        Log("plain", Format("plain click at ({},{}) on [{}] on screen {}: normal Windows behaviour, nothing done"
            , x, y, cls, mon ? mon.name : "?"))
}

ClickZone(root, cls) {
    if IsBar(cls)
        return "taskbar"
    if (cls = "NotifyIconOverflowWindow" || cls = "TopLevelWindowForOverflowXamlIsland" || (IsThumbs(cls) && !IsSwitcher(root)))
        return "flyout"
    if (cls = "Windows.UI.Core.CoreWindow" && ShellExes.Has(StrLower(ExeName(PidOf(root)))))
        return "flyout"
    return ""
}

; The state before a click or tap on a window of class cls. A tap is recognized on release: this is captured
; on contact, before Explorer acts.
ClickOrigin(cls := "") {
    global LastFg
    fg := DllCall("GetForegroundWindow", "ptr")
    if IsRealWin(fg)
        LastFg := fg
    before := DllCall("IsWindow", "ptr", LastFg) ? LastFg : 0
    ; Pressing the mouse button on a taskbar while the desktop is in front leaves no window in front until the button
    ; is released. A quick click can be over by now: the last event says what was in front before it
    return {fg: fg, front: WinCls(!fg || fg = before ? FgSeen : fg), before: before, beforeMon: before ? MonOfWin(before) : 0, beforeIconic: before ? IsIconic(before) : 0
        , wins: IsThumbs(cls) ? TaskWindows() : []}
}

Arm(kind, x, y, mon, cls, origin := 0) {
    global Armed
    old := origin ? origin : ClickOrigin(cls)
    before := old.before, fg := old.fg
    a := {kind: kind, x: x, y: y, mon: mon, t0: A_TickCount, until: A_TickCount + S.ArmMs, tick: A_TickCount, before: before
        , beforeMon: old.beforeMon, beforeIconic: old.beforeIconic, done: false, pending: 0
        , prompt: 0, promptInput: 0, promptGone: 0, prompts0: Map()
        , fg: fg, flyout: IsThumbs(cls) || ClickZone(fg, WinCls(fg)) = "flyout", fgWatch: true, pick: 0, wins: old.wins}
    ; On a busy PC a quick click can be over before this function is: a window event can then complete the
    ; request at any line from here on, which sets Armed back to 0. So the functions below work with a, not with Armed.
    Armed := a
    a.prompts0 := PromptWindows()
    Log("trigger", Format("{} at ({},{}) on [{}] -> target screen {} | active window: {}"
        , origin ? "touch tap" : kind " click", x, y, cls, MonDesc(mon), before ? WinDesc(before) " on " MonName(a.beforeMon) : "none"))
    if (Armed != a)
        return
    SetTimer(ArmTick, 100)
    PickStart(a, x, y, cls, old)
}

ArmTick() {
    if !IsObject(a := Armed) {
        SetTimer(ArmTick, 0)
        return
    }
    if a.done
        return
    if ((late := A_TickCount - a.tick) > 1000)      ; the PC kept this app waiting: that time does not count
        a.until += late
    a.tick := A_TickCount
    if a.fgWatch
        WatchFg(a)
    if a.prompt
        PromptTick(a)
    if (Armed = a && A_TickCount > a.until)
        Disarm(a.prompt ? "the other app's prompt was not used for " Round(PromptMs / 1000) " s"
            : a.promptGone ? "no window came forward within " Round(PromptGoneMs / 1000) " s after the other app's prompt closed"
            : "no window came forward within " Round(S.ArmMs / 1000, 1) " s")
}

; Windows does not always report a window that a click on a taskbar thumbnail brings forward (no
; foreground event comes). Once the thumbnails were in front during the request, the foreground is
; also checked here, and an app window that came forward from them is handled as if it had been reported.
WatchFg(a) {
    global FgSeen
    fg := DllCall("GetForegroundWindow", "ptr")
    if (fg = a.fg)
        return
    a.fg := fg
    if fg
        FgSeen := fg
    if (ClickZone(fg, WinCls(fg)) = "flyout")
        a.flyout := true
    else if (a.flyout && fg != a.before && fg != a.pending && IsRealWin(fg)) {
        Log("armed", "came forward from the taskbar thumbnails without a foreground event: " WinDesc(fg))
        a.pending := fg
        SetTimer(DecideFg, -120)
    }
}

; The window that was active before the click can be the one that is picked. A click on its button minimizes it
; (Toggled), but a click on its thumbnail brings it forward again, and so does a click on its button while the
; desktop or a taskbar is in front. No window event tells that from its coming back by itself when the thumbnails
; close, so PickTick looks which window is in front until shortly after the click.
PickStart(a, x, y, cls, old) {
    a.wins := old.wins, a.pick := 0, thumbs := IsThumbs(cls)
    if (!a.before || a.beforeIconic)
        return
    if (thumbs || (IsBar(cls) && (IsBar(old.front) || old.front = "Progman" || old.front = "WorkerW") && AppButtonAt(RootAt(x, y), x, y))) {
        a.pick := {x: x, y: y, at: A_TickCount, back: 0, thumbs: thumbs, cls: cls, mouse: a.kind != "touch", off: false}
        SetTimer(PickTick, 15)
    }
}

PickTick(now := 0) {
    a := Armed
    if !(IsObject(a) && a.pick && !a.done) {
        SetTimer(PickTick, 0)
        return
    }
    p := a.pick, t := A_TickCount
    if !now                 ; the code-only tests say what they want it to see
        now := PickNow(p)
    if now.down {
        p.at := t, p.off := now.off
        return
    }
    if (now.fg != a.before || now.thumbs)
        p.back := 0
    else if (!p.back && t - p.at <= PickMs)
        p.back := t
    if (p.off || (!p.back && t - p.at > PickMs))        ; let go somewhere else, or too late
        a.pick := 0
    else if (p.back && t - p.back >= (p.thumbs ? 0 : PickHoldMs)) {
        a.pick := 0
        if (!ClosedOne(a) && !a.done) {
            a.done := true
            Pull(a, a.before, "active window (" (p.thumbs ? "thumbnail" : "button") ")")
        }
    }
}

; the window in front, whether the thumbnails still cover the point of the click, whether a mouse button is down,
; and whether the mouse has left the clicked window with the button down
PickNow(p) {
    down := MouseDown()
    DllCall("GetCursorPos", "ptr", pt := Buffer(8, 0))
    return {fg: DllCall("GetForegroundWindow", "ptr"), thumbs: p.thumbs && IsThumbs(WinCls(RootAt(p.x, p.y))), down: down
        , off: down && p.mouse && WinCls(RootAt(NumGet(pt, 0, "int"), NumGet(pt, 4, "int"))) != p.cls}
}

MouseDown() => DllCall("GetAsyncKeyState", "int", 1, "short") < 0 || DllCall("GetAsyncKeyState", "int", 2, "short") < 0

; A click on the x of a thumbnail closes that window, and Windows brings another one forward, which was not picked
ClosedOne(a) {
    for w in a.wins
        if !IsRealWin(w) {
            Log("armed", "a window closed (the x on its thumbnail): the window in front now was not picked and is not moved")
            return true
        }
    return false
}

; A click in another app's prompt (an unlock prompt, for example) that came forward after the request
; started (it came to the foreground, or it was not there yet when the taskbar was clicked) keeps the request.
KeepForPrompt(root, x, y, cls) {
    if !IsObject(a := Armed)
        return false
    p := a.prompt
    if !(root && (root = p || (IsUnlockPrompt(root) && ((p && PidOf(root) = PidOf(p)) || !a.prompts0.Has(root)))))
        return false
    a.prompt := root, a.promptInput := LastInputTick(), a.promptGone := 0
    a.until := Max(a.until, A_TickCount + PromptMs)
    Log("armed", Format("click at ({},{}) in another app's prompt [{}] that came forward after the request started: request kept", x, y, cls))
    return true
}

; While another app's prompt is in front (an unlock prompt, for example), each click (ClickAt) or key
; in it keeps the request for PromptMs; once it closes, its app's window has PromptGoneMs to come forward.
PromptTick(a) {
    p := a.prompt
    if !(DllCall("IsWindow", "ptr", p) && DllCall("IsWindowVisible", "ptr", p)) {
        a.prompt := 0, a.promptGone := A_TickCount
        a.until := Min(a.until, A_TickCount + PromptGoneMs)
        Log("armed", "the other app's prompt closed: its window has " Round(PromptGoneMs / 1000) " s to come forward")
        return
    }
    if (DllCall("GetForegroundWindow", "ptr") = p) {
        t := LastInputTick()        ; a key (or a click) since the last check went to the prompt
        if (t != a.promptInput)
            a.promptInput := t, a.until := Max(a.until, A_TickCount + PromptMs)
    }
}

LastInputTick() {
    lii := Buffer(8, 0), NumPut("uint", 8, lii)
    DllCall("GetLastInputInfo", "ptr", lii)
    return NumGet(lii, 4, "uint")
}

Disarm(reason := "") {
    global Armed
    if (reason != "" && IsObject(Armed))
        Log("cancel", "request cancelled: " reason)
    Armed := 0
    SetTimer(ArmTick, 0)
}

; ---------------------------------------------------------------- menu-mode mask
; The mask key goes to whatever window is in the foreground, so every send first checks KeyBlock():
; nothing is sent to a full-screen window or a game process.
; After a quick click (the mouse button is up again by now) thumbnails can be about to open, and Windows 10 closes
; them at any key. The window in front gets its mask key MaskLateMs after the click then, unless another one came forward.
StartMask() {
    global Mask
    fg := DllCall("GetForegroundWindow", "ptr")
    Mask := {t0: A_TickCount, last: A_TickCount, fg: fg, sent: 0, skipped: 0, late: !fg || !MouseDown()}
    if !Mask.late
        SendMask(fg, "at the click")
    SetTimer(MaskTick, 15)
}

MaskTick() {
    global Mask
    if !IsObject(Mask) {
        SetTimer(MaskTick, 0)
        return
    }
    if (AltDown() && A_TickCount - Mask.t0 < 30000) {
        if !(fg := DllCall("GetForegroundWindow", "ptr"))       ; between two windows: no window to send it to
            return
        if (fg != Mask.fg) {
            Mask.fg := fg, Mask.last := A_TickCount, Mask.late := false
            SendMask(fg, "new foreground window")
        } else if (Mask.late && A_TickCount - Mask.t0 >= MaskLateMs) {
            Mask.late := false, Mask.last := A_TickCount
            SendMask(fg, "after a quick click")
        } else if (S.MaskRepeatMs > 0 && A_TickCount - Mask.last >= S.MaskRepeatMs) {
            Mask.last := A_TickCount
            SendMask(fg, "repeat")
        }
        return
    }
    SetTimer(MaskTick, 0)
    m := Mask, Mask := 0
    SetTimer(CheckMenuMode.Bind(m.sent, m.skipped), -80)
}

SendMask(fg, why) {
    global Mask
    ; Not while the taskbar or other shell UI has the focus: it does not need the key, and a key
    ; sent then can reach the window Windows activates a few ms later (a game, too). That window
    ; gets its own, checked, mask key when it comes forward.
    if IsShellUi(fg) {
        Mask.skipped += 1
        Log("menu", Format("held back mask key ({}): foreground is the taskbar or other shell UI [{}]", why, WinCls(fg)))
        return
    }
    if (r := KeyBlock(fg)) {
        Mask.skipped += 1
        Log("menu", Format("skipped mask key ({}): foreground is {}: {}", why, r, WinDesc(fg)))
        return
    }
    SendInput("{Blind}{vkE8}")
    Mask.sent += 1
}

IsShellUi(h) => h && (ShellClasses.Has(WinCls(h)) || ShellExes.Has(StrLower(ExeName(PidOf(h)))))

; "" when a key may be sent to window fg, otherwise why not ("full-screen" / "a game ...")
KeyBlock(fg) {
    if (!fg || !DllCall("IsWindow", "ptr", fg))
        return ""
    path := ExePath(PidOf(fg))
    if (path = "")
        return "a process whose image path cannot be read (treated as a game)"
    SplitPath(path, &name)
    for g in S.GameExes
        if (g != "" && name = g)
            return "a game (" name ")"
    for g in S.GamePaths
        if (g != "" && InStr(path, g))
            return "a game (" path ")"
    if IsFullScreen(fg)
        return "full-screen"
    return ""
}

; window rectangle covers its whole monitor (borderless or exclusive full-screen); shell windows
; (desktop, taskbar flyouts) and maximized windows with a caption bar do not count
IsFullScreen(h) {
    PM()
    cls := WinCls(h)
    if ShellClasses.Has(cls)
        return false
    exe := StrLower(ExeName(PidOf(h)))
    if (ShellExes.Has(exe) || exe = "explorer.exe")
        return false
    st := DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr")
    if (IsZoomed(h) && (st & 0xC00000) = 0xC00000)      ; WS_CAPTION
        return false
    m := MonInfo(MonOfWin(h))
    if !m
        return false
    w := WinRect(h)
    return w.l <= m.rect.l && w.t <= m.rect.t && w.r >= m.rect.r && w.b >= m.rect.b
}

CheckMenuMode(n, skipped) {
    fg := DllCall("GetForegroundWindow", "ptr")
    tid := DllCall("GetWindowThreadProcessId", "ptr", fg, "ptr", 0, "uint")
    gti := Buffer(72, 0), NumPut("uint", 72, gti)
    ok := DllCall("GetGUIThreadInfo", "uint", tid, "ptr", gti)
    fl := ok ? NumGet(gti, 4, "uint") : 0
    inMenu := ok && (fl & 0x1C)     ; GUI_INMENUMODE | GUI_SYSTEMMENUMODE | GUI_POPUPMENUMODE
    msg := Format("Alt released; mask key sent {} time(s), skipped {} time(s); foreground {} menu mode: {}"
        , n, skipped, WinDesc(fg), !ok ? "unknown" : inMenu ? "YES (flags " fl ")" : "no")
    if inMenu {
        if (r := KeyBlock(fg))
            msg .= " -> Esc skipped: foreground is " r
        else {
            SendInput("{Esc}")
            msg .= " -> sent Esc to leave it"
        }
    }
    Log("menu", msg)
}

; ---------------------------------------------------------------- window events
OnWinEvent(hHook, event, hwnd, idObject, idChild, thread, time) {
    global LastFg, FgSeen
    if (idObject != 0)
        return
    PM()
    if (event = 3) {
        FgSeen := hwnd
        real := IsRealWin(hwnd)
        if real
            LastFg := hwnd
        if (!IsObject(a := Armed) || a.done)
            return
        if IsSwitcher(hwnd) {
            Disarm("Alt+Tab, Task View or Snap Assist opened")
            return
        }
        if !real {
            if IsUnlockPrompt(hwnd) {
                if (hwnd != a.prompt)
                    Log("armed", Format("another app's prompt came forward: {} | request kept while it is in use ({} s after the last click or key in it)"
                        , WinDesc(hwnd), Round(PromptMs / 1000)))
                a.prompt := hwnd, a.promptInput := LastInputTick(), a.promptGone := 0
                a.until := Max(a.until, A_TickCount + PromptMs)
                return
            }
            if (ClickZone(hwnd, WinCls(hwnd)) = "flyout")
                a.flyout := true
            Log("armed", Format("foreground went to shell UI [{}] `"{}`"", WinCls(hwnd), WinTitle(hwnd)))
            return
        }
        if (hwnd = a.before)
            return
        a.pending := hwnd
        SetTimer(DecideFg, -120)
    } else if (event = 0x14) {
        if (IsObject(a := Armed) && !a.done)
            Disarm("Alt+Tab switcher started")
    } else if (event = 0x16) {
        if (IsObject(a := Armed) && !a.done && hwnd = a.before && !a.beforeIconic)
            Toggled(a, hwnd)
    } else if (event = 0x17) {
        if (IsObject(a := Armed) && !a.done && IsRealWin(hwnd)) {
            a.done := true
            Pull(a, hwnd, "restored from minimized")
        }
    }
}

DecideFg() {
    if (!IsObject(a := Armed) || a.done || !a.pending)
        return
    if (a.before && !a.beforeIconic && IsIconic(a.before)) {
        Toggled(a, a.before)
        return
    }
    if ClosedOne(a) {
        a.pending := 0
        return
    }
    a.done := true
    Pull(a, a.pending, "brought forward")
}

Toggled(a, w) {
    a.done := true
    Disarm()
    if (a.beforeMon = a.mon.h) {
        Log("decide", "click minimized the active window, which was on the target screen: left minimized | " WinDesc(w))
        return
    }
    Log("decide", "click minimized the active window on another screen: restoring it on the target screen | " WinDesc(w))
    SetTimer(() => MoveWin(w, a, "active window (toggle)", true), -30)
}

Pull(a, h, why) {
    Disarm()
    if !DllCall("IsWindow", "ptr", h)
        return
    own := DllCall("GetAncestor", "ptr", h, "uint", 3, "ptr")
    if (own && own != h && IsRealWin(own) && !IsIconic(own) && MonOfWin(own) = MonOfWin(h))
        MoveWin(own, a, why " (owner)", false)
    MoveWin(h, a, why, false)
}

; ---------------------------------------------------------------- move
MoveWin(h, a, why, activate) {
    PM()
    t0 := A_TickCount
    tgt := MonInfo(a.mon.h)
    if !tgt
        tgt := a.mon
    desc := WinDesc(h)
    srcH := MonOfWin(h)
    before := PlacementDesc(h)
    if (srcH = tgt.h) {
        Log("move", Format("{} | {} | already on target screen {}: not moved | {}", why, desc, tgt.name, before))
        return
    }
    wp := GetWP(h)
    iconic := IsIconic(h), zoomed := IsZoomed(h)
    maxed := zoomed || (iconic && (wp.flags & 2))
    r0 := NormalRect(h), f0 := iconic || zoomed ? 0 : FrameRect(h), snap := f0 && IsSnapped(h)
    src := MonInfo(RectMon(r0))
    if !src
        src := MonInfo(srcH)
    ; back to the screen it came from and untouched since: the rectangle it had there (over the taskbar
    ; too, if it was); snapped to a part of the screen: the same part of the target screen (MapPart);
    ; otherwise the same share of the target screen (MapRect)
    if (nr := Remembered(h, r0, src, tgt))
        area := nr.over ? tgt.rect : tgt.work, errs := "(back to the size and place it had on this screen) "
    else if snap
        nr := MapPart(r0, f0, src, tgt), area := tgt.work, errs := "(snapped: same part of the screen) "
    else
        nr := MapRect(r0, src.work, tgt.work), area := tgt.work, errs := nr.fit < 1 ? "(made smaller to fit, same shape) " : ""
    if maxed {
        errs .= SetWP(h, 0, 3, nr)    ; restore rectangle on the target screen, show maximized
        if (MonOfWin(h) != tgt.h && IsZoomed(h)) {
            ; still maximized on the old screen: move the maximized window straight onto the target work area
            ; (same overhang as now, scaled to the target DPI), without restoring it first
            cur := MonInfo(srcH), w := WinRect(h), k := tgt.scale / cur.scale
            ol := Round((cur.work.l - w.l) * k), ot := Round((cur.work.t - w.t) * k)
            orr := Round((w.r - cur.work.r) * k), ob := Round((w.b - cur.work.b) * k)
            mr := {l: tgt.work.l - ol, t: tgt.work.t - ot, r: tgt.work.r + orr, b: tgt.work.b + ob}
            errs .= SetPos(h, mr)
            Sleep 40
            if !RectEq(WinRect(h), mr)
                errs .= SetPos(h, mr)
            if (MonOfWin(h) = tgt.h && IsZoomed(h))
                errs .= "(moved while maximized) "
        }
        if (MonOfWin(h) != tgt.h || !IsZoomed(h)) {
            DllCall("ShowWindow", "ptr", h, "int", 9)
            errs .= SetPos(h, nr)
            Sleep 30
            errs .= SetPos(h, nr)
            DllCall("ShowWindow", "ptr", h, "int", 3)
            errs .= "(used restore/move/maximize fallback) "
        }
        errs .= FixRestore(h, nr, tgt)
    } else {
        if (iconic || snap) {
            ; a snapped window also has a rectangle from before it was snapped, on the old screen: Windows
            ; would bring it back there when it is maximized and restored. Placed as a normal window (4, not
            ; activated) it has only the new one.
            errs .= SetWP(h, 0, iconic ? 9 : 4, nr)
        } else
            errs .= SetPos(h, nr)
        errs .= Settle(h, nr, area, nr.HasProp("frame") ? nr.frame : 0, nr.HasProp("over") ? Slack(tgt) : 0)
    }
    if activate
        DllCall("SetForegroundWindow", "ptr", h)
    fr := FrameRect(h), onTgt := MonOfWin(h) = tgt.h && !IsIconic(h)
    full := onTgt && Inside(fr, Grow(maxed ? tgt.rect : area, Slack(tgt)))
    ; a maximized window may overhang its screen by up to its border (8 px at 100 %): it is moved all the same
    maxOk := onTgt && maxed && IsZoomed(h) && Inside(fr, Grow(tgt.rect, Round(8 * tgt.scale / 100)))
    if (full || maxOk)
        Remember(h, r0, f0, src, tgt)
    else if MovedWins.Has(h)
        MovedWins.Delete(h)
    Log("move", Format("{} | {} | {} -> {} | before: {} | after: {} | {} ms | result: {}{}"
        , why, desc, src.name, MonDesc(tgt), before, PlacementDesc(h), A_TickCount - t0
        , full ? "OK, fully on target screen" : maxOk ? "OK, maximized on target screen" : "FAILED, not fully on target screen"
        , errs != "" ? " | " errs : ""))
}

; Some apps put back their own restore rectangle while their DPI changes on the way to the new
; screen, which leaves it on the old screen: Windows then brings the window back there when it is
; minimized and restored or un-maximized. Set it again now that the window is maximized on the
; target screen; if the app keeps putting its own back, restore the window there and maximize it again.
FixRestore(h, nr, tgt) {
    if (!IsZoomed(h) || MonOfWin(h) != tgt.h || RestoreMon(h) = tgt.h)
        return ""
    loop 3 {
        SetWP(h, 0, 3, nr)
        Sleep 50
        if (RestoreMon(h) = tgt.h)
            return "(restore rectangle set again on the target screen) "
    }
    SetWP(h, 0, 4, nr)                  ; restored at nr on the target screen, not activated
    Sleep 30
    DllCall("ShowWindow", "ptr", h, "int", 3)
    Sleep 30
    ok := IsZoomed(h) && MonOfWin(h) = tgt.h && RestoreMon(h) = tgt.h
    return ok ? "(restored and maximized again on the target screen) " : "(restore rectangle still on another screen) "
}

RestoreMon(h) => RectMon(GetWP(h).n)

; The rectangle a window is moved with: where it is on the screen, or its restore rectangle while it is
; minimized or maximized. For a window snapped to a part of the screen the restore rectangle is the one
; from before it was snapped, so it is not used while the window can be seen.
NormalRect(h) => (IsIconic(h) || IsZoomed(h)) ? GetWP(h).n : WinRect(h)

; apply the final rectangle after the window crossed to the new DPI, then correct it by the visible frame:
; a snapped window gets the frame want, and every window is whole inside the area (give or take tol pixels)
Settle(h, r, area, want := 0, tol := 0) {
    errs := ""
    if (c := OwnSpace(h))               ; its own coordinates can be coarser: the nearest rectangle it can have
        m := RectMon(r), r := InSpace(InSpace(r, c, m), c, m, true)
    loop 4 {
        Sleep 40
        if RectEq(WinRect(h), r)
            break
        errs .= SetPos(h, r)
    }
    f := FrameRect(h), w := WinRect(h)
    if (want && !RectEq(f, want)) {
        errs .= SetPos(h, Framed(w, f, want))
        n := WinRect(h), f := Framed(f, w, n), w := n     ; an app can refuse a size: read what it took
    }
    n := Fitted(w, f, area, tol)
    if !RectEq(n, w)
        errs .= SetPos(h, n)
    return errs
}

; a window has invisible borders around its visible frame. Framed: the rectangle r, whose visible frame
; is f, for the visible frame want. Fitted: the rectangle r moved, and made smaller if it has to be, so
; that its visible frame f is inside the area; one that is no more than tol pixels beyond it is left alone
Framed(r, f, want) => {l: want.l + r.l - f.l, t: want.t + r.t - f.t, r: want.r + r.r - f.r, b: want.b + r.b - f.b}
Fitted(r, f, area, tol := 0) {
    if Inside(f, Grow(area, tol))
        return r
    wid := Min(f.r - f.l, area.r - area.l), hgt := Min(f.b - f.t, area.b - area.t)
    fl := Max(area.l, Min(f.l, area.r - wid)), ft := Max(area.t, Min(f.t, area.b - hgt))
    return Framed(r, f, {l: fl, t: ft, r: fl + wid, b: ft + hgt})
}

; snapped to a part of the screen: a half, a quarter, the full height... (Windows 10 1903 and later can tell)
IsSnapped(h) {
    try return DllCall("IsWindowArranged", "ptr", h)
    return false
}

; A snapped window takes the same part of the target screen: each edge of its visible frame f is at the same
; share of the work area's side. r is the window with its invisible borders; their width on the target screen
; is estimated from its scaling, and Settle corrects it.
MapPart(r, f, src, tgt) {
    s := src.work, t := tgt.work, kx := (t.r - t.l) / (s.r - s.l), ky := (t.b - t.t) / (s.b - s.t), q := tgt.scale / src.scale
    want := {l: t.l + Round((f.l - s.l) * kx), t: t.t + Round((f.t - s.t) * ky)
        , r: t.l + Round((f.r - s.l) * kx), b: t.t + Round((f.b - s.t) * ky)}
    return {l: want.l - Round((f.l - r.l) * q), t: want.t - Round((f.t - r.t) * q)
        , r: want.r + Round((r.r - f.r) * q), b: want.b + Round((r.b - f.b) * q), frame: want, fit: 1}
}

; The rectangle r on the work area srcWork, placed on the work area tgtWork. Both sides are scaled by
; one factor, the geometric mean of the width and height ratios: the window keeps its shape and covers
; the same share of the screen's area, and the way back uses the exact inverse, so a round trip loses
; nothing. A window that does not fit is made smaller, both sides by the same factor (fit < 1). On each
; axis it keeps its place in the free space beside it: a window against an edge or in a corner is
; against the same edge or in the same corner of the new screen.
; (AutoHotkey names are case-insensitive: keep local names distinct from the parameters)
MapRect(r, srcWork, tgtWork) {
    sWid := srcWork.r - srcWork.l, sHgt := srcWork.b - srcWork.t, tWid := tgtWork.r - tgtWork.l, tHgt := tgtWork.b - tgtWork.t
    wid := r.r - r.l, hgt := r.b - r.t
    k := Sqrt(tWid / sWid * tHgt / sHgt)
    fit := Min(1, tWid / Max(1, wid * k), tHgt / Max(1, hgt * k))
    nw := Min(Round(wid * k * fit), tWid), nh := Min(Round(hgt * k * fit), tHgt)
    nl := tgtWork.l + Round(FreeShare(r.l - srcWork.l, sWid - wid) * (tWid - nw))
    nt := tgtWork.t + Round(FreeShare(r.t - srcWork.t, sHgt - hgt) * (tHgt - nh))
    return {l: nl, t: nt, r: nl + nw, b: nt + nh, fit: fit}
}

; where a window sits in the free space beside it on one axis: 0 against the left (top) edge, 1 against
; the right (bottom) edge; a window as wide (tall) as the work area is centred
FreeShare(gap, free) => free ? Min(1, Max(0, gap / free)) : 0.5

; The rectangle window h had on screen tgt before Taskbar Pull moved it to screen src, when it is sent back
; there untouched: same process, same rectangle as where it was put (within 2 px), and both screens with
; the same work area and scaling as then. Otherwise 0. over: it was over the taskbar there.
Remembered(h, cur, src, tgt) {
    if !MovedWins.Has(h)
        return 0
    m := MovedWins[h]
    if (m.pid != PidOf(h) || m.from != ScreenKey(tgt) || m.to != ScreenKey(src) || !RectNear(cur, m.placed, 2))
        return 0
    return {l: m.rect.l, t: m.rect.t, r: m.rect.r, b: m.rect.b, over: m.over}
}

; after a move of window h from screen src, where its rectangle was r and its visible frame f (0 while it was
; minimized or maximized), to screen tgt. A window that was partly beyond the edge of its screen, or partly
; on another one, comes back inside the work area.
Remember(h, r, f, src, tgt) {
    global MovedSeq
    v := f ? f : r, d := Slack(src), over := Inside(v, Grow(src.rect, d)) && !Inside(v, Grow(src.work, d))
    if f
        r := Fitted(r, f, over ? src.rect : src.work, d)
    gone := []
    for w, m in MovedWins
        if (w = h || !DllCall("IsWindow", "ptr", w) || PidOf(w) != m.pid)
            gone.Push(w)
    for w in gone
        MovedWins.Delete(w)
    while (MovedWins.Count >= MovedMax) {          ; the window moved longest ago goes first
        old := 0
        for w, m in MovedWins
            if (!old || m.seq < MovedWins[old].seq)
                old := w
        MovedWins.Delete(old)
    }
    MovedWins[h] := {pid: PidOf(h), from: ScreenKey(src), rect: {l: r.l, t: r.t, r: r.r, b: r.b}, over: over
        , to: ScreenKey(tgt), placed: NormalRect(h), seq: ++MovedSeq}
}

; how far a window can be beyond an edge of screen m by rounding alone: one pixel of an app that Windows enlarges there
Slack(m) => Ceil(m.scale / 100)

; a screen's work area and scaling: a window goes back to its old rectangle only while both are unchanged
ScreenKey(m) => Format("{},{},{},{} {}%", m.work.l, m.work.t, m.work.r, m.work.b, m.scale)
RectNear(a, b, d) => Abs(a.l - b.l) <= d && Abs(a.t - b.t) <= d && Abs(a.r - b.r) <= d && Abs(a.b - b.b) <= d

; An app without per-monitor scaling has screen coordinates of its own. When this app moves its window,
; Windows converts each part of the rectangle by the screen it is on. That goes wrong at the edge between
; two screens with different scaling: the invisible border of the window reaches onto the other screen, and
; the window comes out larger, over the edge and over the taskbar. The rectangles of such a window are
; therefore set and read in its own coordinates (SetPos, SetWP, GetWP), and InSpace converts them as a
; whole, by the screen the window is on.
; The thread's DPI context is switched and switched back within one expression, so that no timer or event
; of this app runs in between.
SetPos(h, r) {
    c := OwnSpace(h), v := c ? InSpace(r, c, RectMon(r)) : r
    DllCall("SetThreadDpiAwarenessContext", "ptr", c ? c : -4, "ptr")
        , ok := DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", v.l, "int", v.t, "int", v.r - v.l, "int", v.b - v.t, "uint", 0x14)
        , e := A_LastError, DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
    return ok ? "" : "SetWindowPos error " e (e = 5 ? " (access denied: elevated window?)" : "") "; "
}

; the placement of a window: flags, show command and n, its rectangle while it is neither minimized nor maximized
GetWP(h) {
    p := ReadWP(h, 0)
    if (c := OwnSpace(h))
        p.n := InSpace(ReadWP(h, c).n, c, RectMon(p.n), true)
    return p
}

SetWP(h, flags, show, r) {
    c := OwnSpace(h), v := c ? InSpace(r, c, RectMon(r)) : r, p := ReadWP(h, c)
    NumPut("uint", flags, "uint", show, p.wp, 4)
    NumPut("int", v.l - p.x, "int", v.t - p.y, "int", v.r - p.x, "int", v.b - p.y, p.wp, 28)
    DllCall("SetThreadDpiAwarenessContext", "ptr", c ? c : -4, "ptr"), ok := DllCall("SetWindowPlacement", "ptr", h, "ptr", p.wp)
        , e := A_LastError, DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
    return ok ? "" : "SetWindowPlacement error " e "; "
}

; WINDOWPLACEMENT in the window's own coordinates (DPI context c) or in those of the screens (c = 0);
; rcNormalPosition is in workspace coordinates: offset (x, y) by the primary screen's work area
ReadWP(h, c) {
    wp := Buffer(44, 0), mi := Buffer(40, 0), NumPut("uint", 44, wp), NumPut("uint", 40, mi)
    prim := DllCall("MonitorFromPoint", "int64", 0, "uint", 1, "ptr")
    DllCall("SetThreadDpiAwarenessContext", "ptr", c ? c : -4, "ptr"), DllCall("GetWindowPlacement", "ptr", h, "ptr", wp)
        , DllCall("GetMonitorInfoW", "ptr", prim, "ptr", mi), DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
    a := RectAt(mi, 4), w := RectAt(mi, 20), x := w.l - a.l, y := w.t - a.t, n := RectAt(wp, 28)
    return {wp: wp, x: x, y: y, flags: NumGet(wp, 4, "uint"), show: NumGet(wp, 8, "uint")
        , n: {l: n.l + x, t: n.t + y, r: n.r + x, b: n.b + y}}
}

; the DPI context of a window without per-monitor scaling (awareness 0: none, 1: the primary screen's); otherwise 0
OwnSpace(h) {
    c := DllCall("GetWindowDpiAwarenessContext", "ptr", h, "ptr")
    a := c ? DllCall("GetAwarenessFromDpiAwarenessContext", "ptr", c, "int") : 2
    return (a = 0 || a = 1) && DllCall("GetDpiFromDpiAwarenessContext", "ptr", c, "uint") ? c : 0
}

; The rectangle r of a window on screen m in the coordinates of DPI context c, or back from them. As Windows
; does it: the place and the size are rounded each on its own.
InSpace(r, c, m, back := false) {
    a := Buffer(40, 0), b := Buffer(40, 0), NumPut("uint", 40, a), NumPut("uint", 40, b), dx := 96, dy := 96
    DllCall("SetThreadDpiAwarenessContext", "ptr", c, "ptr"), DllCall("GetMonitorInfoW", "ptr", m, "ptr", b)
        , DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr"), DllCall("GetMonitorInfoW", "ptr", m, "ptr", a)
    DllCall("shcore\GetDpiForMonitor", "ptr", m, "int", 0, "uint*", &dx, "uint*", &dy)
    from := RectAt(back ? b : a, 4), to := RectAt(back ? a : b, 4)
    k := dx / DllCall("GetDpiFromDpiAwarenessContext", "ptr", c, "uint"), k := back ? k : 1 / k
    x := to.l + Round((r.l - from.l) * k), y := to.t + Round((r.t - from.t) * k)
    return {l: x, t: y, r: x + Round((r.r - r.l) * k), b: y + Round((r.b - r.t) * k)}
}

; the screen that most of the rectangle r is on
RectMon(r) => DllCall("MonitorFromRect", "ptr", RectBuf(r), "uint", 2, "ptr")

PlacementDesc(h) {
    if !DllCall("IsWindow", "ptr", h)
        return "(window gone)"
    st := IsIconic(h) ? "minimized" : IsZoomed(h) ? "maximized" : "normal"
    w := FrameRect(h), wp := GetWP(h)
    return Format("{} frame[{},{},{},{} {}x{}] restore[{},{},{},{}] on {}", st, w.l, w.t, w.r, w.b, w.r - w.l, w.b - w.t
        , wp.n.l, wp.n.t, wp.n.r, wp.n.b, MonName(MonOfWin(h)))
}

; ---------------------------------------------------------------- monitors
MonAt(x, y) => MonInfo(DllCall("MonitorFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "uint", 2, "ptr"))
MonOfWin(h) => DllCall("MonitorFromWindow", "ptr", h, "uint", 2, "ptr")
MonName(hm) => (m := MonInfo(hm)) ? m.name : "?"

MonInfo(hm) {
    if !hm
        return 0
    mi := Buffer(104, 0), NumPut("uint", 104, mi)
    if !DllCall("GetMonitorInfoW", "ptr", hm, "ptr", mi)
        return 0
    dx := 96, dy := 96
    DllCall("shcore\GetDpiForMonitor", "ptr", hm, "int", 0, "uint*", &dx, "uint*", &dy)
    gdi := StrGet(mi.Ptr + 40, 32, "UTF-16")
    names := DisplayNames()
    n := names.Has(gdi) ? names[gdi] : {name: "", path: ""}
    hwid := RegExMatch(n.path, "i)DISPLAY#([^#]+)#", &mm) ? mm[1] : ""
    return {h: hm, gdi: gdi, name: n.name != "" ? n.name : gdi, path: n.path, hwid: hwid
        , rect: RectAt(mi, 4), work: RectAt(mi, 20), scale: Round(dx * 100 / 96)}
}

; GDI device name -> monitor friendly name and device path (QueryDisplayConfig, read live every time)
DisplayNames() {
    m := Map()
    np := 0, nm := 0
    if DllCall("GetDisplayConfigBufferSizes", "uint", 2, "uint*", &np, "uint*", &nm)
        return m
    paths := Buffer(72 * np, 0), modes := Buffer(64 * nm, 0)
    if DllCall("QueryDisplayConfig", "uint", 2, "uint*", &np, "ptr", paths, "uint*", &nm, "ptr", modes, "ptr", 0)
        return m
    loop np {
        p := (A_Index - 1) * 72
        src := Buffer(84, 0)
        NumPut("int", 1, "uint", 84, "int64", NumGet(paths, p, "int64"), "uint", NumGet(paths, p + 8, "uint"), src, 0)
        if DllCall("DisplayConfigGetDeviceInfo", "ptr", src)
            continue
        tg := Buffer(420, 0)
        NumPut("int", 2, "uint", 420, "int64", NumGet(paths, p + 20, "int64"), "uint", NumGet(paths, p + 28, "uint"), tg, 0)
        if DllCall("DisplayConfigGetDeviceInfo", "ptr", tg)
            continue
        m[StrGet(src.Ptr + 20, 32, "UTF-16")] := {name: StrGet(tg.Ptr + 36, 64, "UTF-16"), path: StrGet(tg.Ptr + 164, 128, "UTF-16")}
    }
    return m
}

PlainMatch(mon) {
    if !mon
        return false
    for scr in S.PlainScreens      ; (AutoHotkey names ignore case: never call a local "s")
        if (scr = "*" || (scr != "" && (mon.name = scr || mon.hwid = scr || InStr(mon.path, scr))))
            return true
    return false
}

MonDesc(m) => m ? Format("`"{}`" ({}, {}) [{},{},{},{}] {}%", m.name, m.hwid, m.gdi, m.rect.l, m.rect.t, m.rect.r, m.rect.b, m.scale) : "?"

ScreensDesc() {
    list := []
    cb := CallbackCreate((hm, hdc, prc, lp) => (list.Push(MonDesc(MonInfo(hm))), 1), "F", 4)
    DllCall("EnumDisplayMonitors", "ptr", 0, "ptr", 0, "ptr", cb, "ptr", 0)
    CallbackFree(cb)
    return Join(list, " | ")
}

; ---------------------------------------------------------------- window helpers
; the top-level window at a point of the screen
RootAt(x, y) {
    h := DllCall("WindowFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr")
    return h ? DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") : 0
}

; window classes: a taskbar; its thumbnails (on Windows 11 a class that a switcher can have too, see IsSwitcher)
IsBar(cls) => cls = "Shell_TrayWnd" || cls = "Shell_SecondaryTrayWnd"
IsThumbs(cls) => cls = "TaskListThumbnailWnd" || cls = "XamlExplorerHostIslandWindow"

IsRealWin(h) {
    if (!h || !DllCall("IsWindow", "ptr", h) || !DllCall("IsWindowVisible", "ptr", h))
        return false
    if (DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") != h)
        return false
    if ShellClasses.Has(WinCls(h))
        return false
    ex := DllCall("GetWindowLongPtrW", "ptr", h, "int", -20, "ptr")
    if ((ex & 0x80) || (ex & 0x08000000)) && !(ex & 0x40000)     ; tool / no-activate window without APPWINDOW
        return false
    if Cloaked(h)
        return false
    return !ShellExes.Has(StrLower(ExeName(PidOf(h))))
}

; the windows that have a button on the taskbar right now, minimized ones included
TaskWindows() {
    list := []
    for w in WinGetList()
        if (IsRealWin(w) && (!DllCall("GetWindow", "ptr", w, "uint", 4, "ptr")                ; no owner, or WS_EX_APPWINDOW
            || DllCall("GetWindowLongPtrW", "ptr", w, "int", -20, "ptr") & 0x40000))
            list.Push(w)
    return list
}

; another app's prompt that floats above everything (an unlock prompt, for example): a visible
; top-level topmost tool window (without WS_EX_APPWINDOW) of a process that is not part of the Windows shell
IsUnlockPrompt(h) {
    if (!h || !DllCall("IsWindow", "ptr", h))
        return false
    ex := DllCall("GetWindowLongPtrW", "ptr", h, "int", -20, "ptr")
    if ((ex & 0x88) != 0x88 || (ex & 0x40000))      ; WS_EX_TOOLWINDOW | WS_EX_TOPMOST, no WS_EX_APPWINDOW
        return false
    if (!DllCall("IsWindowVisible", "ptr", h) || DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") != h
        || ShellClasses.Has(WinCls(h)) || Cloaked(h))
        return false
    exe := StrLower(ExeName(PidOf(h)))
    return exe != "?" && exe != "explorer.exe" && !ShellExes.Has(exe)
}

; the prompts (IsUnlockPrompt) on screen right now, as a Map of window handles
PromptWindows() {
    m := Map()
    for w in WinGetList()
        if IsUnlockPrompt(w)
            m[w] := 1
    return m
}

IsSwitcher(h) {
    c := WinCls(h)
    if (c = "MultitaskingViewFrame" || c = "TaskSwitcherWnd")
        return true
    return c = "XamlExplorerHostIslandWindow" && WinTitle(h) != ""     ; Alt+Tab, Task View and Snap Assist have a title, the thumbnails have none
}

Cloaked(h) {
    v := 0
    DllCall("dwmapi\DwmGetWindowAttribute", "ptr", h, "uint", 14, "uint*", &v, "uint", 4)
    return v
}

WinDesc(h) {
    if (!h || !DllCall("IsWindow", "ptr", h))
        return "(none)"
    pid := PidOf(h)
    return Format("`"{}`" [{}] {} pid {} {}", WinTitle(h), WinCls(h), ExeName(pid), pid, Elevation(pid))
}

WinTitle(h) {
    b := Buffer(1024, 0)
    DllCall("GetWindowTextW", "ptr", h, "ptr", b, "int", 512)
    return StrGet(b, "UTF-16")
}
WinCls(h) {
    if !h
        return ""
    b := Buffer(512, 0)
    DllCall("GetClassNameW", "ptr", h, "ptr", b, "int", 256)
    return StrGet(b, "UTF-16")
}
PidOf(h) {
    pid := 0
    DllCall("GetWindowThreadProcessId", "ptr", h, "uint*", &pid)
    return pid
}
ExeName(pid) {
    if ((p := ExePath(pid)) = "")
        return "?"
    SplitPath(p, &name)
    return name
}
ExePath(pid) {
    hp := DllCall("OpenProcess", "uint", 0x1000, "int", 0, "uint", pid, "ptr")
    if !hp
        return ""
    b := Buffer(2048, 0), n := 1024
    ok := DllCall("QueryFullProcessImageNameW", "ptr", hp, "uint", 0, "ptr", b, "uint*", &n)
    DllCall("CloseHandle", "ptr", hp)
    return ok ? StrGet(b, "UTF-16") : ""
}
Elevation(pid) {
    hp := DllCall("OpenProcess", "uint", 0x1000, "int", 0, "uint", pid, "ptr")
    if !hp
        return "elevation unknown"
    tok := 0, el := 0, ret := 0, res := "elevation unknown"
    if DllCall("advapi32\OpenProcessToken", "ptr", hp, "uint", 8, "ptr*", &tok) {
        if DllCall("advapi32\GetTokenInformation", "ptr", tok, "int", 20, "uint*", &el, "uint", 4, "uint*", &ret)
            res := el ? "elevated" : "not elevated"
        DllCall("CloseHandle", "ptr", tok)
    }
    DllCall("CloseHandle", "ptr", hp)
    return res
}
SessionOf(pid) {
    s := -1
    DllCall("ProcessIdToSessionId", "uint", pid, "uint*", &s)
    return s
}
IsIconic(h) => DllCall("IsIconic", "ptr", h)
IsZoomed(h) => DllCall("IsZoomed", "ptr", h)
AltDown() => DllCall("GetAsyncKeyState", "int", 0x12, "short") < 0
PM() => DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")

WinRect(h) {
    b := Buffer(16, 0)
    DllCall("GetWindowRect", "ptr", h, "ptr", b)
    return RectAt(b, 0)
}
FrameRect(h) {
    b := Buffer(16, 0)
    if DllCall("dwmapi\DwmGetWindowAttribute", "ptr", h, "uint", 9, "ptr", b, "uint", 16)
        return WinRect(h)
    return RectAt(b, 0)
}
RectAt(b, o) => {l: NumGet(b, o, "int"), t: NumGet(b, o + 4, "int"), r: NumGet(b, o + 8, "int"), b: NumGet(b, o + 12, "int")}
RectBuf(r) {
    b := Buffer(16, 0)
    NumPut("int", r.l, "int", r.t, "int", r.r, "int", r.b, b)
    return b
}
RectEq(a, b) => a.l = b.l && a.t = b.t && a.r = b.r && a.b = b.b
Inside(r, a) => r.l >= a.l && r.t >= a.t && r.r <= a.r && r.b <= a.b
Grow(r, n) => {l: r.l - n, t: r.t - n, r: r.r + n, b: r.b + n}

Join(arr, sep := ", ") {
    s := ""
    for v in arr
        s .= (A_Index > 1 ? sep : "") v
    return s
}
