; Taskbar Pull code-only engine tests: no mouse or keyboard input and no hooks. The engine's own
; functions (MoveWin, ClickAt, OnWinEvent) are called directly with test windows (tpwin.ahk), so
; the tests can run on a locked PC or while someone uses it: the test windows never take the
; focus, are cloaked (never drawn) unless "visible" is passed, and the prompt window is invisible
; and click-through. The R cases send windows back and forth between screens of different shapes;
; R1 needs no window at all. Started by tests\run-engine.ps1:
;   TaskbarPull.exe engine-cases.ahk <results file> <test dir> [<cases, comma-separated>] [visible]
; <test dir> holds lib\ (the engine under test), tpwin.ahk, TPTestW.exe and TPTestP.exe.
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, Off
#Include lib\Version.ahk
#Include lib\Settings.ahk
#Include lib\Log.ahk
#Include lib\Engine.ahk

global ResFile := A_Args[1], TestDir := A_Args[2]
global Only := A_Args.Length >= 3 ? A_Args[3] : "", Opts := "noactivate,bottom" (A_Args.Length >= 4 && A_Args[4] = "visible" ? "" : ",cloak")
global Src := 0, Tgt := 0, Pids := [], Passed := 0, Failed := 0, Summary := "", OnButton := false
AppButtonAt := (*) => OnButton                                   ; case A3 says whether the click was on an app button
EnvSet("LOCALAPPDATA", TestDir "\profile-" A_Now "\Local")       ; a fresh engine log for each run
EngineInit()
S := SettingsDefaults()
S.PlainClick := true, S.PlainScreens := ["*"]      ; requests start with a plain click (no key is ever sent)
PM()
try Main()
catch as e
    H("ERROR " Type(e) ": " e.Message " (line " e.Line ")")
Cleanup()
H("SUMMARY " Summary " | passed " Passed ", failed " Failed)
ExitApp(Failed ? 1 : 0)

Main() {
    global Src, Tgt
    H("Taskbar Pull " AppVersion " engine | screens: " ScreensDesc())
    list := ScreenList()
    if (list.Length < 2) {
        H("SKIP all cases: needs two screens")
        return
    }
    prim := DllCall("MonitorFromPoint", "int64", 0, "uint", 1, "ptr")
    for m in list
        if (m.h = prim)
            Tgt := m
    for m in list                                   ; source: another screen, with another scale if possible
        if (m.h != prim && (!Src || (Src.scale = Tgt.scale && m.scale != Tgt.scale)))
            Src := m
    H(Format("source screen {} ({}%) -> target screen {} ({}%)", Src.name, Src.scale, Tgt.name, Tgt.scale))
    for c in [["M1", CaseMax, "plain"], ["M2", CaseMax, "pm2"], ["M3", CaseMax, "keep"], ["M4", CaseMinMax, "keep"]
            , ["N1", CaseNormal, false], ["N2", CaseNormal, true], ["O1", CaseOverhang, ""]
            , ["P1", CasePrompt, "foreground"], ["P2", CasePrompt, "restored"], ["P3", CasePromptOld, ""], ["P4", CasePromptUnused, ""]
            , ["P5", CasePromptNew, ""], ["A1", CasePicked, ""], ["A2", CaseNotPicked, ""], ["A3", CasePickedBar, ""], ["A4", CaseClosed, ""], ["A5", CaseEarly, ""], ["A6", CaseStalled, ""]
            , ["R1", CaseMapping, ""], ["R2", CaseRoundTrips, ""], ["R3", CaseTooTall, ""]
            , ["R4", CaseResized, ""], ["R5", CaseWorkArea, ""], ["R6", CaseMaxTrips, ""], ["R7", CaseMinTrips, ""]
            , ["R8", CaseBeyondEdge, ""], ["R9", CaseSnapped, ""], ["R10", CaseEdges, ""]] {
        if (Only != "" && !InStr("," Only ",", "," c[1] ","))
            continue
        try c[2].Call(c[1], c[3])
        catch as e
            Result(c[1], false, "error: " e.Message " (line " e.Line ")")
        Disarm()
    }
}

; ---------------------------------------------------------------- cases
; M1-M3: a maximized window moved to the target screen is maximized there, its restore rectangle is
; there, it is drawn at that screen's DPI (per-monitor aware kinds) and it comes back there after a
; minimize and restore and after an un-maximize
CaseMax(c, kind) {
    h := StartWin(c, kind)
    Maximize(h, Src)
    Move(h)
    a := State(h), line := LastLog("move")
    Show(h, 7), Sleep(400), Show(h, 4), Sleep(700)      ; minimized and restored without activation (back maximized)
    b := State(h)
    Maximize(h, Src), Move(h)
    Show(h, 4), Sleep(600)                              ; un-maximized without activation
    u := State(h)
    ok := a.max && a.mon = Tgt.h && a.rmon = Tgt.h && (kind = "plain" || a.dpi = Dpi(Tgt))
        && b.max && b.mon = Tgt.h && !u.max && !u.min && u.mon = Tgt.h
    Result(c, ok, Format("{} window | after the move: {} | after minimize and restore: {} | after un-maximize: {} | engine: {}"
        , kind, a.desc, b.desc, u.desc, Tail(line)))
    Close(h)
}

; M4: a maximized window that is minimized comes back maximized on the target screen, restore rectangle there
CaseMinMax(c, kind) {
    h := StartWin(c, kind)
    Maximize(h, Src)
    Show(h, 7), Sleep(400)
    Move(h)
    a := State(h), line := LastLog("move")
    Show(h, 7), Sleep(400), Show(h, 4), Sleep(700)
    b := State(h)
    ok := a.max && a.mon = Tgt.h && a.rmon = Tgt.h && b.max && b.mon = Tgt.h
    Result(c, ok, Format("{} window minimized after maximized | after the move: {} | after minimize and restore: {} | engine: {}"
        , kind, a.desc, b.desc, Tail(line)))
    Close(h)
}

; N1, N2: normal and minimized normal windows (paths unchanged): normal, fully on the target work area
CaseNormal(c, minimized) {
    h := StartWin(c, "plain")
    PlaceNormal(h, Src)
    if minimized
        Show(h, 7), Sleep(400)
    Move(h)
    a := State(h), line := LastLog("move")
    ok := !a.max && !a.min && a.mon = Tgt.h && Inside(FrameRect(h), Tgt.work) && InStr(line, "result: OK")
    Result(c, ok, Format("{}normal window | after the move: {} | engine: {}", minimized ? "minimized " : "", a.desc, Tail(line)))
    Close(h)
}

; O1: a maximized window whose frame overhangs the target screen by its border counts as moved
CaseOverhang(c, *) {
    h := StartWin(c, "noframe")
    Maximize(h, Src)
    Move(h)
    a := State(h), line := LastLog("move"), fr := FrameRect(h)
    over := !Inside(fr, Tgt.rect)
    ok := a.max && a.mon = Tgt.h && InStr(line, "result: OK")
    Result(c, ok, Format("frame [{},{},{},{}] on screen [{},{},{},{}] ({}) | engine: {}", fr.l, fr.t, fr.r, fr.b
        , Tgt.rect.l, Tgt.rect.t, Tgt.rect.r, Tgt.rect.b, over ? "overhangs" : "does not overhang: case not exercised", Tail(line)))
    Close(h)
}

; P1, P2: another app's prompt comes forward after the click: clicks in it keep the request beyond the
; arm time; once it closes, the app's window that comes forward (P1) or is restored (P2) is moved
CasePrompt(c, how) {
    a := StartWin(c "A", "plain", "noactivate,bottom")  ; not cloaked: the engine only moves windows that can be seen
    PlaceNormal(a, Src)
    if (how = "restored")
        Show(a, 7), Sleep(300)
    p := StartWin(c "P", "prompt", "noactivate")
    PlacePrompt(p)
    StartRequest()
    OnWinEvent(0, 3, p, 0, 0, 0, 0)                     ; the prompt comes forward
    k1 := IsObject(Armed) && Armed.prompt = p
    %"ClickAt"%(PromptPt(p).x, PromptPt(p).y, p, false)   ; a click into the prompt
    k2 := IsObject(Armed)
    Sleep(S.ArmMs + 1500)                               ; in use for longer than the arm time
    %"ClickAt"%(PromptPt(p).x, PromptPt(p).y, p, false)
    k3 := IsObject(Armed)
    Close(p), Sleep(500)                                ; unlocked: the prompt closes
    k4 := IsObject(Armed) && !Armed.prompt
    if (how = "restored") {
        Show(a, 4), Sleep(200)                          ; the app's window is restored
        OnWinEvent(0, 0x17, a, 0, 0, 0, 0)
    } else
        OnWinEvent(0, 3, a, 0, 0, 0, 0)                 ; the app's window comes forward
    Sleep(900)
    st := State(a)
    ok := k1 && k2 && k3 && k4 && st.mon = Tgt.h && !st.min
    Result(c, ok, Format("prompt seen: {}, kept after a click: {}, kept after {} s: {}, prompt closed and still waiting: {} | app window {}: {} | engine: {}"
        , k1, k2, Round((S.ArmMs + 1500) / 1000, 1), k3, k4, how = "restored" ? "restored" : "brought forward", st.desc, Tail(LastLog("move"))))
    Close(a)
}

; P3: a click into a prompt that was already there before the request cancels it, as before
CasePromptOld(c, *) {
    p := StartWin(c "P", "prompt", "noactivate")
    PlacePrompt(p)
    StartRequest()
    %"ClickAt"%(PromptPt(p).x, PromptPt(p).y, p, false)
    ok := !IsObject(Armed) && InStr(LastLog("cancel"), "not the taskbar or its flyout")
    Result(c, ok, "request after the click: " (IsObject(Armed) ? "kept" : "cancelled") " | engine: " Tail(LastLog("cancel")))
    Close(p)
}

; P5: a prompt that appears after the click without taking the foreground: a click in it keeps the request
CasePromptNew(c, *) {
    StartRequest()
    p := StartWin(c "P", "prompt", "noactivate")
    PlacePrompt(p)
    %"ClickAt"%(PromptPt(p).x, PromptPt(p).y, p, false)
    ok := IsObject(Armed) && Armed.prompt = p
    Result(c, ok, "request after the click in the new prompt: " (IsObject(Armed) ? "kept" : "cancelled") " | engine: " Tail(LastLog(IsObject(Armed) ? "armed" : "cancel")))
    Close(p)
}

; P4: a prompt that came forward but is not used ends the request after PromptMs (shortened here, with the arm time)
CasePromptUnused(c, *) {
    global PromptMs
    p := StartWin(c "P", "prompt", "noactivate")
    PlacePrompt(p)
    saved := PromptMs, PromptMs := 2000, savedArm := S.ArmMs, S.ArmMs := 1000
    try {
        StartRequest()
        OnWinEvent(0, 3, p, 0, 0, 0, 0)
        k1 := IsObject(Armed)
        Sleep(2800)
        ok := k1 && !IsObject(Armed) && InStr(LastLog("cancel"), "prompt was not used")
        Result(c, ok, "kept when it came forward: " k1 ", after 2.8 s without use: " (IsObject(Armed) ? "kept" : "ended") " | engine: " Tail(LastLog("cancel")))
    } finally PromptMs := saved, S.ArmMs := savedArm
    Close(p)
}

; A1-A4: the window that was active before the click is the one that is picked. The test tells the engine what
; is in front after the click, so no window is activated.
; A1: picked from the thumbnails of another screen's taskbar: moved there, once the thumbnails are gone
CasePicked(c, *) {
    a := StartWin(c "A", "plain", "noactivate,bottom"), b := StartWin(c "B", "plain", "noactivate,bottom")
    PlaceNormal(a, Src), PlaceNormal(b, Src)
    Pick("TaskListThumbnailWnd", a, a, [a, b])
    See(0, true, true), See(a, true)                    ; mouse button down; released: in front, thumbnails still there
    k := IsObject(Armed) && MonOfWin(a) = Src.h
    See(a), Sleep(300)
    st := State(a), line := LastLog("move")
    Result(c, k && !IsObject(Armed) && st.mon = Tgt.h && InStr(line, "active window (thumbnail)") && InStr(line, "result: OK")
        , Format("waits for the thumbnails to close: {} | after that: {} | engine: {}", k, st.desc, Tail(line)))
    Close(a), Close(b)
}

; A2: not moved when it comes back by itself: later than PickMs after the mouse button was released, after it was
; released away from the thumbnails, or because the click closed a window (the x on its thumbnail); nor when
; another window came forward or it was minimized before
CaseNotPicked(c, *) {
    a := StartWin(c "A", "plain", "noactivate,bottom"), b := StartWin(c "B", "plain", "noactivate,bottom")
    PlaceNormal(a, Src), PlaceNormal(b, Src)
    note := "", bad := 0
    for how in ["too late", "released elsewhere", "a window closed", "another window", "minimized before"] {
        Pick("TaskListThumbnailWnd", a, a, [a, b], how = "minimized before")
        if (how = "too late")
            Armed.pick.at -= PickMs + 100, See(a, true)
        else if (how = "released elsewhere")
            See(0, true, true), See(0, true, true, true)
        else if (how = "a window closed")
            Show(b, 0), Sleep(100)
        else if (how = "another window")
            See(b)
        if (how != "another window")
            See(a)
        ok := IsObject(Armed) && MonOfWin(a) = Src.h && (how = "another window" || !Armed.pick)
        note .= " | " how ": " (ok ? "not moved" : "WRONG, " (MonOfWin(a) = Src.h ? "not moved" : "moved")), bad += !ok
        Disarm()
        if (how = "a window closed")
            Show(b, 4), Sleep(100)
    }
    Result(c, !bad, LTrim(note, " |"))
    Close(a), Close(b)
}

; A3: picked with its button on another screen's taskbar while the desktop or a taskbar is in front, where Windows
; does not minimize it: moved there. Not when the click is on no app button, or when an app is in front.
CasePickedBar(c, *) {
    global OnButton
    a := StartWin(c "A", "plain", "noactivate,bottom"), note := "", bad := 0
    bar := DllCall("FindWindowW", "wstr", "Shell_TrayWnd", "ptr", 0, "ptr"), desk := DllCall("FindWindowW", "wstr", "Progman", "ptr", 0, "ptr")
    for row in [["the desktop in front", desk, true, true], ["a taskbar in front", bar, true, true]
            , ["the desktop in front, no app button", desk, false, false], ["its app in front", a, true, false]] {
        PlaceNormal(a, Src)
        OnButton := row[3], Pick("Shell_SecondaryTrayWnd", row[2], a, [])
        See(row[2]), See(a), Sleep(150), See(a), Sleep(300)
        moved := MonOfWin(a) = Tgt.h, ok := moved = row[4] && IsObject(Armed) != moved
        note .= " | " row[1] ": " (ok ? "" : "WRONG, ") (moved ? "moved" : "not moved"), bad += !ok
        Disarm()
    }
    OnButton := false
    Result(c, !bad, LTrim(note, " |") " | engine: " Tail(LastLog("move")))
    Close(a)
}

; A4: the x on the thumbnail of the active window closes it: the window that Windows brings forward then is not
; moved, and the request goes on for the next click on the thumbnails, which moves the window it picks
CaseClosed(c, *) {
    a := StartWin(c "A", "plain", "noactivate,bottom"), b := StartWin(c "B", "plain", "noactivate,bottom")
    PlaceNormal(a, Src), PlaceNormal(b, Src)
    Pick("TaskListThumbnailWnd", a, a, [a, b])
    Close(a)
    OnWinEvent(0, 3, b, 0, 0, 0, 0), Sleep(300)
    k := IsObject(Armed) && MonOfWin(b) = Src.h
    if k {
        Armed.wins := [b]
        OnWinEvent(0, 3, b, 0, 0, 0, 0), Sleep(600)
    }
    st := State(b)
    Result(c, k && st.mon = Tgt.h, Format("the next window after the x: {} | picked after that: {} | engine: {}"
        , k ? "not moved" : "WRONG, moved", st.desc, Tail(LastLog("move"))))
    Close(b)
}

; A5: on a busy PC a quick click can be over before the engine has written the request down. The window event that
; completes the request (a minimized window is restored) or ends it (Alt+Tab) then arrives in the middle of that,
; here when the name of the target screen is read for the log. The window is moved once, or the request is over.
CaseEarly(c, *) {
    a := StartWin(c, "plain", "noactivate,bottom"), note := "", bad := 0
    for row in [["a window is restored", 0x17, true], ["Alt+Tab", 0x14, false]] {
        PlaceNormal(a, Src)
        ev := row[2], sent := 0, m := Tgt.Clone()
        m.DefineProp("hwid", {get: (*) => (sent++ ? 0 : OnWinEvent(0, ev, a, 0, 0, 0, 0), Tgt.hwid)})
        err := ""
        try %"Arm"%("plain", Tgt.work.l + 9, Tgt.work.t + 9, m, "Shell_SecondaryTrayWnd", {fg: 0, front: "", before: 0, beforeMon: 0, beforeIconic: false, wins: []})
        catch as e
            err := ", error: " e.Message " (line " e.Line ")"
        Sleep(300)
        moved := MonOfWin(a) = Tgt.h, ok := sent && err = "" && !IsObject(Armed) && moved = row[3]
        note .= " | " row[1] ": " (ok ? "" : "WRONG, ") (moved ? "moved" : "not moved") (IsObject(Armed) ? ", request still open" : "") err, bad += !ok
        Disarm()
    }
    Result(c, !bad, LTrim(note, " |") " | engine: " Tail(LastLog("move")))
    Close(a)
}

; A6: a PC that is out of memory can keep the engine waiting for longer than a request lasts, here while the request
; is written down (the name of the target screen is read for the log) and again while it is open. It still gets its whole
; time after that, and ends when that is over.
CaseStalled(c, *) {
    a := StartWin(c, "plain", "noactivate,bottom"), saved := S.ArmMs, S.ArmMs := 1500
    PlaceNormal(a, Src)
    ask() {
        n := 0, m := Tgt.Clone()
        m.DefineProp("hwid", {get: (*) => (n++ ? 0 : DllCall("Sleep", "uint", 2500), Tgt.hwid)})
        %"Arm"%("plain", Tgt.work.l + 9, Tgt.work.t + 9, m, "Shell_SecondaryTrayWnd", {fg: 0, front: "", before: 0, beforeMon: 0, beforeIconic: false, wins: []})
        Armed.fgWatch := false
        Sleep(300)
        return IsObject(Armed)
    }
    try {
        k1 := ask()
        DllCall("Sleep", "uint", 2500), Sleep(300)
        k2 := IsObject(Armed)
        OnWinEvent(0, 3, a, 0, 0, 0, 0), Sleep(600)
        st := State(a), line := LastLog("move")
        k3 := ask(), Sleep(2000)
        k4 := !IsObject(Armed) && InStr(LastLog("cancel"), "no window came forward")
        Result(c, k1 && k2 && st.mon = Tgt.h && k3 && k4, Format("open after a stall of 2.5 s at the click: {}, and after another one: {} | the window that came forward then: {} | a second request: open {}, ended by itself {} | engine: {}"
            , k1, k2, st.desc, k3, k4 ? 1 : 0, Tail(line)))
    } finally S.ArmMs := saved
    Close(a)
}

; ---------------------------------------------------------------- round trips between screens of different shapes
; R1: the mapping alone (MapRect, no window) for pairs of work areas: windows of five shapes and places
; go there and back 5 times, starting on either screen. The size comes back to the pixel, or within
; 1 px when the window starts on the screen with more pixels (the other one cannot tell them all apart);
; it is the same after every round trip, and a window against an edge is against the same edge on both
; screens.
CaseMapping(c, *) {
    pairs := [["3200x2016 and 2560x1368 (a tablet and a 16:9 screen)", {l: 0, t: 0, r: 3200, b: 2016}, {l: -2560, t: 0, r: 0, b: 1368}]
        , ["3840x2064 and 2560x1368", {l: -3840, t: -360, r: 0, b: 1704}, {l: 0, t: 0, r: 2560, b: 1368}]
        , ["3840x2064 and 1920x1032", {l: 0, t: 0, r: 3840, b: 2064}, {l: -1920, t: 0, r: 0, b: 1032}]
        , ["1440x2488 (portrait) and 2560x1368", {l: 2560, t: -600, r: 4000, b: 1888}, {l: 0, t: 0, r: 2560, b: 1368}]]
    shapes := [[0.13, 0.09, 0.55, 0.55], [0.25, 0.25, 0.5, 0.5], [0, 0, 0.33, 0.45], [0.62, 0.5, 0.38, 0.5], [0.4, 0.3, 0.2, 0.15]]
    runs := 0, bad := 0, exact := 0
    for pr in pairs
        for dir in [[pr[2], pr[3]], [pr[3], pr[2]]] {
            one := dir[1], two := dir[2]
            for shp in shapes {
                r0 := TShape(one, shp), cur := r0, first := 0, there1 := 0, sizes := "", ok := true
                atL := shp[1] = 0, atT := shp[2] = 0, atR := shp[1] + shp[3] >= 0.999, atB := shp[2] + shp[4] >= 0.999
                loop 5 {
                    there := MapRect(cur, one, two), cur := MapRect(there, two, one)
                    if (A_Index = 1)
                        first := cur, there1 := there
                    ok := ok && Abs(TWid(cur) - TWid(r0)) <= 1 && Abs(THgt(cur) - THgt(r0)) <= 1
                        && TWid(cur) = TWid(first) && THgt(cur) = THgt(first)
                        && (!atL || there.l = two.l && cur.l = one.l) && (!atT || there.t = two.t && cur.t = one.t)
                        && (!atR || there.r = two.r && cur.r = one.r) && (!atB || there.b = two.b && cur.b = one.b)
                    sizes .= (A_Index > 1 ? ", " : "") TWid(cur) "x" THgt(cur)
                }
                runs++, bad += !ok, exact += TWid(cur) = TWid(r0) && THgt(cur) = THgt(r0)
                H(Format("  {} {}, starting on {}x{}: {} | there {} | back after round trips 1-5: {} | at {},{}"
                    , ok ? "ok " : "BAD", pr[1], TWid(one), THgt(one), TDesc(r0), TDesc(there1), sizes, cur.l, cur.t))
            }
        }
    Result(c, !bad, Format("{} runs of 5 round trips, {} with a problem (lines above); size back to the pixel in {} of {}"
        , runs, bad, exact, runs))
}

; R2: a window goes 5 times to the screen whose shape differs most and back: it gets exactly the
; rectangle it had on each screen, and on the other screen the one worked out by TExpect
CaseRoundTrips(c, *) {
    pr := TPair(), one := pr[1], two := pr[2]
    h := StartWin(c, "plain")
    r0 := TPlace(h, TShape(one.work, [0.13, 0.09, 0.55, 0.55]))
    want := TExpect(r0, one.work, two.work), ok := true, trail := "", first := 0
    loop 5 {
        TMoveTo(h, two), there := WinRect(h), l1 := LastLog("move")
        TMoveTo(h, one), back := WinRect(h), l2 := LastLog("move")
        if (A_Index = 1)
            first := there
        ok := ok && RectEq(back, r0) && RectEq(there, first) && InStr(l1, "result: OK") && InStr(l2, "result: OK")
        trail .= Format(" | round trip {}: {} there, {} back", A_Index, TDesc(there), TDesc(back))
    }
    ok := ok && TNear(first, want, TTol(two))
    Result(c, ok, Format("{} and {} | start {} | expected there {}{}", TScr(one), TScr(two), TDesc(r0), TDesc(want), trail))
    Close(h)
}

; R3: a window as tall as its whole screen (over the taskbar, like a game in a borderless window) is too
; tall for the other screen: there it is made smaller with the same shape, inside the work area; sent
; back, it gets exactly its old rectangle. The window is per-monitor DPI aware: Windows rounds the
; coordinates of a system-aware window on a screen whose scaling differs from the main screen's, so
; such a window can come back 1 px off (seen with this case's first version: 2137 px high, back 2138).
CaseTooTall(c, *) {
    if !(o := TTallPair())
        return Result(c, false, "no two screens where a window as tall as one screen is too tall for the other")
    one := o[1], two := o[2]
    h := StartWin(c, "pm2")
    r0 := TPlace(h, TTall(one))
    want := TExpect(r0, one.work, two.work)
    TMoveTo(h, two), there := WinRect(h), l1 := LastLog("move")
    TMoveTo(h, one), back := WinRect(h), l2 := LastLog("move")
    ok := TNear(there, want, TTol(two)) && Inside(there, Grow(two.work, TTol(two))) && Abs(TWid(there) - THgt(there) * TWid(r0) / THgt(r0)) <= TTol(two)
        && RectEq(back, r0) && InStr(l1, "result: OK") && InStr(l2, "result: OK")
    Result(c, ok, Format("{} -> {} | start {} | there {}, expected {} (same shape: {} wide for {} high) | back {} | engine there: {} | engine back: {}"
        , TScr(one), TScr(two), TDesc(r0), TDesc(there), TDesc(want), Round(THgt(there) * TWid(r0) / THgt(r0), 1), THgt(there)
        , TDesc(back), Tail(l1), Tail(l2)))
    Close(h)
}

; R4: a window resized by hand on the other screen goes back with the proportional size of its new
; rectangle, not with its old one
CaseResized(c, *) {
    pr := TPair(), one := pr[1], two := pr[2]
    h := StartWin(c, "plain")
    r0 := TPlace(h, TShape(one.work, [0.13, 0.09, 0.55, 0.55]))
    TMoveTo(h, two), there := WinRect(h)
    hand := TPlace(h, {l: there.l + 30, t: there.t + 20, r: there.r - 90, b: there.b - 60})     ; as if resized by hand
    want := TExpect(hand, two.work, one.work)
    TMoveTo(h, one), back := WinRect(h), line := LastLog("move")
    ok := TNear(back, want, TTol(one)) && !RectEq(back, r0) && !InStr(line, "back to the size and place") && InStr(line, "result: OK")
    Result(c, ok, Format("{} -> {}: {} | resized there to {} | back: {}, expected {} (the old rectangle was {}) | engine: {}"
        , TScr(one), TScr(two), TDesc(there), TDesc(hand), TDesc(back), TDesc(want), TDesc(r0), Tail(line)))
    Close(h)
}

; R5: when the work area of the screen a window came from has changed since it left (here its record is
; changed, as if the taskbar of that screen had grown by 40 px), the window goes back with the
; proportional size, not with its old rectangle
CaseWorkArea(c, *) {
    global MovedWins
    if !(o := TTallPair())
        return Result(c, false, "no two screens where a window as tall as one screen is too tall for the other")
    one := o[1], two := o[2]
    h := StartWin(c, "plain")
    r0 := TPlace(h, TTall(one))
    TMoveTo(h, two), there := WinRect(h)
    try {
        MovedWins[h].from := %"ScreenKey"%({work: {l: one.work.l, t: one.work.t, r: one.work.r, b: one.work.b - 40}, scale: one.scale})
        note := "work area of " one.name " recorded 40 px shorter"
    } catch as e
        note := "no record of the move to change: " e.Message
    want := TExpect(there, two.work, one.work)
    TMoveTo(h, one), back := WinRect(h), line := LastLog("move")
    ok := TNear(back, want, TTol(one)) && !RectEq(back, r0) && !InStr(line, "back to the size and place") && InStr(line, "result: OK")
    Result(c, ok, Format("{} -> {}: {} | {} | back: {}, expected {} (the old rectangle was {}) | engine: {}"
        , TScr(one), TScr(two), TDesc(there), note, TDesc(back), TDesc(want), TDesc(r0), Tail(line)))
    Close(h)
}

; R6: a maximized window goes there and back 3 times: maximized on each screen, with exactly the restore
; rectangle it had on each one
CaseMaxTrips(c, *) {
    pr := TPair(), one := pr[1], two := pr[2]
    h := StartWin(c, "plain")
    TPlace(h, TShape(one.work, [0.13, 0.09, 0.55, 0.55]))
    Show(h, 3), Sleep(600)
    loop 30                                         ; up to 3 s more on a busy PC
        if !(IsZoomed(h) && MonOfWin(h) = one.h)
            Sleep 100
    if !(IsZoomed(h) && MonOfWin(h) = one.h)
        throw Error("the test window could not be maximized on " one.name)
    r0 := GetWP(h).n, want := TExpect(r0, one.work, two.work), ok := true, trail := "", first := 0
    loop 3 {
        TMoveTo(h, two), sa := State(h), ra := GetWP(h).n
        TMoveTo(h, one), sb := State(h), rb := GetWP(h).n
        if (A_Index = 1)
            first := ra
        ok := ok && sa.max && sa.mon = two.h && sb.max && sb.mon = one.h && RectEq(ra, first) && RectEq(rb, r0)
        trail .= Format(" | round trip {}: restore {} there, {} back", A_Index, TDesc(ra), TDesc(rb))
    }
    ok := ok && TNear(first, want, TTol(two))
    Result(c, ok, Format("maximized window, {} and {} | restore rectangle at the start {}, expected there {}{}"
        , TScr(one), TScr(two), TDesc(r0), TDesc(want), trail))
    Close(h)
}

; R7: a minimized window goes there and back (restored on each screen, minimized again in between): it
; gets exactly its old rectangle back
CaseMinTrips(c, *) {
    pr := TPair(), one := pr[1], two := pr[2]
    h := StartWin(c, "plain")
    r0 := TPlace(h, TShape(one.work, [0.13, 0.09, 0.55, 0.55]))
    Show(h, 7), Sleep(400)
    TMoveTo(h, two), there := WinRect(h), sa := State(h)
    Show(h, 7), Sleep(400)
    TMoveTo(h, one), back := WinRect(h), sb := State(h)
    want := TExpect(r0, one.work, two.work)
    ok := !sa.min && sa.mon = two.h && TNear(there, want, TTol(two)) && !sb.min && sb.mon = one.h && RectEq(back, r0)
    Result(c, ok, Format("minimized window, {} and {} | start {} | there {}, expected {} | back {}"
        , TScr(one), TScr(two), TDesc(r0), TDesc(there), TDesc(want), TDesc(back)))
    Close(h)
}

; R8: a window partly beyond the left and the bottom edge of its screen: on the other screen all of it is
; visible, against the same edges; sent back, it has its old size and all of it is inside the work area,
; against the same edges (not behind the taskbar)
CaseBeyondEdge(c, *) {
    pr := TPair(), one := pr[1], two := pr[2]
    h := StartWin(c, "plain")
    wid := Round(0.4 * TWid(one.work)), hgt := Round(0.5 * THgt(one.work))
    l := one.work.l - Round(0.3 * wid), t := one.rect.b - Round(0.7 * hgt)
    r0 := TPlace(h, {l: l, t: t, r: l + wid, b: t + hgt})
    want := TExpect(r0, one.work, two.work)
    TMoveTo(h, two), there := WinRect(h), l1 := LastLog("move")
    TMoveTo(h, one), back := WinRect(h), fr := FrameRect(h), l2 := LastLog("move")
    ok := TNear(there, want, TTol(two)) && TWid(back) = TWid(r0) && THgt(back) = THgt(r0) && Inside(fr, Grow(one.work, TTol(one)))
        && Abs(fr.l - one.work.l) <= TTol(one) && Abs(fr.b - one.work.b) <= TTol(one) && InStr(l1, "result: OK") && InStr(l2, "result: OK")
    Result(c, ok, Format("{} and {} | start {} | there {}, expected {} | back {}, visible frame {} | engine back: {}"
        , TScr(one), TScr(two), TDesc(r0), TDesc(there), TDesc(want), TDesc(back), TDesc(fr), Tail(l2)))
    Close(h)
}

; R9: a window snapped to a part of the screen (to its full height, with the message that a double click on
; its top border sends: no mouse) takes the same part of the other screen. It is there again after a minimize
; and restore and after a maximize and restore, and the way back gives it its old rectangle.
CaseSnapped(c, *) {
    pr := TPair(), one := pr[1], two := pr[2]
    h := StartWin(c, "plain")
    r0 := TPlace(h, TShape(one.work, [0.3, 0.2, 0.3, 0.4]))
    x := (r0.l + r0.r) // 2, y := r0.t + 1, res := 0
    ; WM_NCLBUTTONDBLCLK on the top border (HTTOP)
    DllCall("SendMessageTimeoutW", "ptr", h, "uint", 0xA3, "ptr", 12, "ptr", (y & 0xFFFF) << 16 | (x & 0xFFFF)
        , "uint", 2, "uint", 3000, "ptr*", &res)
    Bottom(h), Sleep(600)
    snap := WinRect(h), f := FrameRect(h)
    if !DllCall("IsWindowArranged", "ptr", h) {
        Close(h)
        return Result(c, false, "case not exercised: the message did not snap the test window (" TDesc(snap) ")")
    }
    kx := TWid(two.work) / TWid(one.work), ky := THgt(two.work) / THgt(one.work)
    want := {l: two.work.l + Round((f.l - one.work.l) * kx), t: two.work.t + Round((f.t - one.work.t) * ky)
        , r: two.work.l + Round((f.r - one.work.l) * kx), b: two.work.t + Round((f.b - one.work.t) * ky)}
    TMoveTo(h, two), there := WinRect(h), fr := FrameRect(h), l1 := LastLog("move")
    Show(h, 7), Sleep(400), Show(h, 4), Sleep(700), a := WinRect(h)       ; minimized and restored
    Show(h, 3), Sleep(600), Show(h, 4), Sleep(700), b := WinRect(h)       ; maximized and restored
    TMoveTo(h, one), back := WinRect(h), l2 := LastLog("move")
    ok := TNear(fr, want, TTol(two) + 1) && Inside(fr, Grow(two.work, TTol(two))) && RectEq(a, there) && RectEq(b, there) && RectEq(back, snap)
        && InStr(l1, "result: OK") && InStr(l2, "result: OK")
    Result(c, ok, Format("{} and {} | before {} | snapped {}, visible frame {} | visible frame there {}, expected {} | there {}, after minimize and restore {}, after maximize and restore {} | back {} | engine there: {} | engine back: {}"
        , TScr(one), TScr(two), TDesc(r0), TDesc(snap), TDesc(f), TDesc(fr), TDesc(want), TDesc(there), TDesc(a), TDesc(b), TDesc(back), Tail(l1), Tail(l2)))
    Close(h)
}

; R10: windows against the left and the right edge of each screen, as high as the work area, so that their
; invisible borders reach onto a screen beside it: placed there exactly, and back at exactly the same place
; after a trip to the other screen. For an app of today (pm2) and for older ones (plain, unaware), whose
; coordinates Windows converts wherever the scaling is not theirs.
CaseEdges(c, *) {
    pr := TPair(), bad := 0, runs := 0
    for kind in ["pm2", "plain", "unaware"] {
        win := StartWin(c, kind)
        for i in [1, 2]
            for side in ["left", "right"] {
                one := pr[i], two := pr[3 - i], wk := one.work
                mid := TPlace(win, TShape(wk, [0.3, 0.2, 0.4, 0.4])), f := FrameRect(win)    ; the width of its borders here
                wid := Round(0.5 * TWid(wk)), l := side = "left" ? wk.l : wk.r - wid
                want := {l: l, t: wk.t, r: l + wid, b: wk.b}
                r0 := TPlace(win, {l: l + mid.l - f.l, t: wk.t + mid.t - f.t, r: want.r + mid.r - f.r, b: wk.b + mid.b - f.b}), fr := FrameRect(win)
                TMoveTo(win, two), there := WinRect(win), whole := Inside(FrameRect(win), Grow(two.work, TTol(two))), l1 := LastLog("move")
                TMoveTo(win, one), back := WinRect(win), l2 := LastLog("move")
                ok := TNear(fr, want, TTol(one)) && whole && RectEq(back, r0) && InStr(l1, "result: OK") && InStr(l2, "result: OK")
                runs++, bad += !ok
                H(Format("  {} {} window, {} edge of {}: visible frame {}, wanted {} | there {} | from {}, back {}{}", ok ? "ok " : "BAD", kind, side, TScr(one)
                    , TDesc(fr), TDesc(want), TDesc(there), TDesc(r0), TDesc(back), ok ? "" : " | engine there: " Tail(l1) " | engine back: " Tail(l2)))
            }
        Close(win)
    }
    Result(c, !bad, Format("{} windows against an edge, {} with a problem (lines above)", runs, bad))
}

; ---------------------------------------------------------------- helpers
H(msg) => FileAppend(FormatTime(, "HH:mm:ss") "." A_MSec " " msg "`n", ResFile, "UTF-8")

Result(c, ok, detail) {
    global Passed, Failed, Summary
    if ok
        Passed++
    else
        Failed++
    Summary .= c "=" (ok ? "PASS" : "FAIL") " "
    H("RESULT " c " " (ok ? "PASS" : "FAIL") " " detail)
}

; a test window in its own process (TPTestW.exe, prompts: TPTestP.exe), found by its title
StartWin(name, kind, opts := "") {
    title := "Taskbar Pull engine test " name
    Run(Format('"{}\TPTest{}.exe" "{}\tpwin.ahk" "{}" {} "" {}', TestDir, kind = "prompt" ? "P" : "W", TestDir, title, kind, opts != "" ? opts : Opts), , , &pid)
    Pids.Push(pid)
    dhw := A_DetectHiddenWindows
    DetectHiddenWindows(true)                       ; cloaked windows count as hidden for WinWait
    h := WinWait(title " ahk_class AutoHotkeyGUI ahk_pid " pid, , 15)     ; a busy PC can take several seconds to start it
    DetectHiddenWindows(dhw)
    if !h
        throw Error("test window " name " did not appear")
    return h
}

Close(h) {
    if DllCall("IsWindow", "ptr", h)
        DllCall("PostMessage", "ptr", h, "uint", 0x10, "ptr", 0, "ptr", 0)
    loop 20 {
        if !DllCall("IsWindow", "ptr", h)
            break
        Sleep 50
    }
}

Cleanup() {
    for pid in Pids
        try ProcessClose(pid)
}

Bottom(h) => DllCall("SetWindowPos", "ptr", h, "ptr", 1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
Show(h, cmd) => (DllCall("ShowWindow", "ptr", h, "int", cmd), Bottom(h))

PlaceNormal(h, m) {
    if (IsIconic(h) || IsZoomed(h))
        Show(h, 4), Sleep(300)
    k := m.scale / 100
    DllCall("SetWindowPos", "ptr", h, "ptr", 1, "int", m.work.l + Round(100 * k), "int", m.work.t + Round(80 * k)
        , "int", Round(800 * k), "int", Round(500 * k), "uint", 0x10)
    Sleep 300
}

Maximize(h, m) {
    PlaceNormal(h, m)
    Show(h, 3), Sleep(600)
    loop 30                                         ; up to 3 s more on a busy PC
        if !(IsZoomed(h) && MonOfWin(h) = m.h)
            Sleep 100
    if !(IsZoomed(h) && MonOfWin(h) = m.h)
        throw Error("the test window could not be maximized on " m.name)
}

Move(h) {
    MoveWin(h, {mon: Tgt}, "engine test", false)
    Bottom(h)
    Sleep 300
}

; the request a plain click on the target screen's taskbar starts (no window of the user's is ever involved)
StartRequest() {
    global Armed
    tb := 0
    for cls in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd"]
        for w in WinGetList("ahk_class " cls)
            if (MonOfWin(w) = Tgt.h)
                tb := w
    r := WinRect(tb)
    %"ClickAt"%((r.l + r.r) // 2, (r.t + r.b) // 2, tb, false)
    if !IsObject(Armed)
        throw Error("no request after the click on the taskbar")
    Armed.before := 0, Armed.beforeMon := 0, Armed.beforeIconic := 0
    Armed.fgWatch := false      ; the foreground belongs to the PC's user: a test request never watches it
}

; a request for the target screen, from a click on a window of class cls while front was in front, a was the active
; window and wins had taskbar buttons; what the engine sees after it: the window in front, whether the thumbnails
; are there, whether a mouse button is down, and with the mouse somewhere else
Pick(cls, front, a, wins, iconic := false) {
    %"Arm"%("plain", Tgt.work.l + 9, Tgt.work.t + 9, Tgt, cls, {fg: front, front: WinCls(front), before: a, beforeMon: Src.h, beforeIconic: iconic, wins: wins})
    Armed.fgWatch := false, SetTimer(%"PickTick"%, 0)   ; See calls it instead of the timer
}
See(front, thumbs := false, down := false, off := false) => %"PickTick"%({fg: front, thumbs: thumbs, down: down, off: off})

PlacePrompt(p) => DllCall("SetWindowPos", "ptr", p, "ptr", 0, "int", Src.work.l + 40, "int", Src.work.t + 40, "int", 0, "int", 0, "uint", 0x15)
PromptPt(p) => (r := WinRect(p), {x: (r.l + r.r) // 2, y: (r.t + r.b) // 2})

State(h) {
    wp := GetWP(h), dpi := DllCall("GetDpiForWindow", "ptr", h, "uint")
    rmon := DllCall("MonitorFromRect", "ptr", RectBuf(wp.n), "uint", 2, "ptr")
    return {max: IsZoomed(h), min: IsIconic(h), mon: MonOfWin(h), rmon: rmon, dpi: dpi
        , desc: PlacementDesc(h) " (restore on " MonName(rmon) ", " dpi " dpi)"}
}

Dpi(m) => Round(m.scale * 96 / 100)

LastLog(kind) {
    try %"LogWrite"%()          ; the engine writes its log in quiet moments: now (1.1.1 writes each line at once)
    f := LogPath(), last := ""
    if FileExist(f)
        loop read f, "UTF-8"
            if InStr(A_LoopReadLine, "[" kind "]")
                last := A_LoopReadLine
    return last
}

; an engine log line without its time and, for moves, without the window description (keeps the results short)
Tail(line) => (p := InStr(line, " | before:")) ? SubStr(line, p + 3) : (p := InStr(line, "] ")) ? SubStr(line, p + 2) : line

; ---------------------------------------------------------------- helpers of the R cases
; The rule, worked out here on its own: both sides scaled by the geometric mean of the work-area ratios,
; made smaller with the same shape when that does not fit, at the same share of the free space beside
; the window on each axis
TExpect(r, fromWork, toWork) {
    fromW := TWid(fromWork), fromH := THgt(fromWork), toW := TWid(toWork), toH := THgt(toWork)
    wid := TWid(r), hgt := THgt(r), k := Sqrt(toW / fromW * toH / fromH)
    f := Min(1, toW / (wid * k), toH / (hgt * k))
    nw := Min(Round(wid * k * f), toW), nh := Min(Round(hgt * k * f), toH)
    nl := toWork.l + Round(TShare(r.l - fromWork.l, fromW - wid) * (toW - nw))
    nt := toWork.t + Round(TShare(r.t - fromWork.t, fromH - hgt) * (toH - nh))
    return {l: nl, t: nt, r: nl + nw, b: nt + nh}
}
TShare(gap, free) => free ? Min(1, Max(0, gap / free)) : 0.5

; the two connected screens whose work areas differ most in shape, the larger one first
TPair() {
    list := ScreenList(), best := -1, pr := 0
    for i, x in list
        for j, y in list
            if (j > i && (d := Abs(Ln(TWid(x.work) / THgt(x.work) * THgt(y.work) / TWid(y.work)))) > best)
                best := d, pr := [x, y]
    if !pr
        throw Error("needs two screens")
    return TWid(pr[1].work) * THgt(pr[1].work) >= TWid(pr[2].work) * THgt(pr[2].work) ? pr : [pr[2], pr[1]]
}

; those two screens in the order in which a window as tall as the first screen is too tall for the
; second one's work area at the same share of the area (0 when neither order is)
TTallPair() {
    pr := TPair()
    for o in [pr, [pr[2], pr[1]]]
        if (TScale(o[1], o[2]) * THgt(o[1].rect) > THgt(o[2].work) + 2)
            return o
    return 0
}
TScale(one, two) => Sqrt(TWid(two.work) / TWid(one.work) * THgt(two.work) / THgt(one.work))

; a window as tall as screen m (from its top to its bottom, over the taskbar) and 40 % as wide
TTall(m) {
    wd := Round(0.4 * TWid(m.work)), l := m.work.l + Round(0.3 * TWid(m.work))
    return {l: l, t: m.rect.t, r: l + wd, b: m.rect.b}
}

; a rectangle at a share of work area wk: [left, top, width, height]; a side whose share reaches 1 is against that edge
TShape(wk, shp) {
    wid := Round(shp[3] * TWid(wk)), hgt := Round(shp[4] * THgt(wk))
    l := shp[1] + shp[3] >= 0.999 ? wk.r - wid : wk.l + Round(shp[1] * TWid(wk))
    t := shp[2] + shp[4] >= 0.999 ? wk.b - hgt : wk.t + Round(shp[2] * THgt(wk))
    return {l: l, t: t, r: l + wid, b: t + hgt}
}

; test window h at window rectangle r, at the bottom of the z-order, not activated; returns where it is then
TPlace(h, r) {
    if (IsIconic(h) || IsZoomed(h))
        Show(h, 4), Sleep(300)
    loop 2                                          ; again once it has the other screen's scaling
        SetPos(h, r), Sleep(150)
    Bottom(h)
    return WinRect(h)
}

TMoveTo(h, m) {
    MoveWin(h, {mon: m}, "engine test", false)
    Bottom(h)
    Sleep 300
}

TWid(r) => r.r - r.l
THgt(r) => r.b - r.t
TDesc(r) => Format("{}x{} at {},{}", TWid(r), THgt(r), r.l, r.t)
; how far off a window of an older app can be on screen m: Windows gives it only places and sizes in whole
; pixels of that app, which are larger than the screen's where the scaling is higher
TTol(m) => Ceil(m.scale / 100)
TNear(a, b, d) => Abs(a.l - b.l) <= d && Abs(a.t - b.t) <= d && Abs(a.r - b.r) <= d && Abs(a.b - b.b) <= d
TScr(m) => Format("{} ({}x{} work area, {}%)", m.name, TWid(m.work), THgt(m.work), m.scale)
