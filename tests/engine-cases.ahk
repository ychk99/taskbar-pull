; Taskbar Pull code-only engine tests: no mouse or keyboard input and no hooks. The engine's own
; functions (MoveWin, ClickAt, OnWinEvent) are called directly with test windows (tpwin.ahk), so
; the tests can run on a locked PC or while someone uses it: the test windows never take the
; focus, are cloaked (never drawn) unless "visible" is passed, and the prompt window is invisible
; and click-through. Started by tests\run-engine.ps1:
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
global Src := 0, Tgt := 0, Pids := [], Passed := 0, Failed := 0, Summary := ""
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
            , ["P5", CasePromptNew, ""]] {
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
    h := WinWait(title " ahk_class AutoHotkeyGUI ahk_pid " pid, , 5)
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
    f := LogPath(), last := ""
    if FileExist(f)
        loop read f, "UTF-8"
            if InStr(A_LoopReadLine, "[" kind "]")
                last := A_LoopReadLine
    return last
}

; an engine log line without its time and, for moves, without the window description (keeps the results short)
Tail(line) => (p := InStr(line, " | before:")) ? SubStr(line, p + 3) : (p := InStr(line, "] ")) ? SubStr(line, p + 2) : line
