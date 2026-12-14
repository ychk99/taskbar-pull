#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, Off
; Taskbar Pull - code-only test of its windows: no mouse or keyboard input, nothing is activated.
; Opens the first-run window, the three settings pages and the About box in one language and in light
; or dark mode, saves a picture of each (PrintWindow), and checks each layout: every control inside the
; window, no two controls overlapping, text that fits. With "keys" it also walks the Tab order and the
; access keys with posted key messages (this gives the test window the focus inside its own process, so
; use it only on a PC nobody is using). Settings and logs go to a test profile: the PC's own Taskbar Pull
; is not touched. Windows are cloaked (never drawn on screen) unless "show" is given.
;   TaskbarPull.exe ui-preview.ahk <out folder> <en|fr> <light|dark> [mica] [show] [keys] [dpi=N] [mon=N] [views=a,b]
; Views: first, general, guard, advanced, about. The folder of this script holds lib\ and assets\ of the build.
SetWorkingDir(A_ScriptDir)
#Include %A_ScriptDir%\lib\Version.ahk
#Include %A_ScriptDir%\lib\Settings.ahk
#Include %A_ScriptDir%\lib\Log.ahk
#Include %A_ScriptDir%\lib\Lang.ahk
#Include %A_ScriptDir%\lib\Engine.ahk
#Include %A_ScriptDir%\lib\Theme.ahk
#Include %A_ScriptDir%\lib\Ui.ahk

global Out := A_Args.Length >= 1 ? A_Args[1] : A_ScriptDir "\out"
global Lng := A_Args.Length >= 2 ? A_Args[2] : "en"
global Mode := A_Args.Length >= 3 ? A_Args[3] : "light"
global Flags := ""
loop A_Args.Length - 3
    Flags .= " " A_Args[A_Index + 3]
global Rep := Out "\report-" Lng "-" Mode ".txt"
global Fails := 0
DirCreate(Out)
OnError(ReportError)
ReportError(e, mode) {
    Say("ERROR " Type(e) ": " e.Message " | line " e.Line " | " e.What " | " e.Extra)
    ExitApp(3)
}
Say(line) => FileAppend(FormatTime(, "HH:mm:ss") " " line "`n", Rep, "UTF-8")

; stand-ins for lib\Startup.ahk: a test never reads or changes the Run key or the admin-mode task,
; even if a button such as OK or Start were pressed
RunEntryGet() => ""
StartupApply() => ""
StoreStartupState() => -1
HandOverToAdminTask() => false
GuidBuf(s) {
    b := Buffer(16, 0)
    DllCall("ole32\CLSIDFromString", "wstr", s, "ptr", b)
    return b
}

prof := Out "\profile"
DirCreate(prof "\Roaming"), DirCreate(prof "\Local")
EnvSet("APPDATA", prof "\Roaming"), EnvSet("LOCALAPPDATA", prof "\Local")
AssetDir := A_ScriptDir "\assets"
EngineInit()
SettingsLoad()
S.Language := Lng, S.PlainClick := true, S.Logging := false
UiNoMica := !InStr(Flags, "mica")
UiShowHow := "NA", UiTestCloak := !InStr(Flags, "show")
UiTestDpi := RegExMatch(Flags, "dpi=(\d+)", &m1) ? Integer(m1[1]) : 0
if RegExMatch(Flags, "mon=(\d+)", &m2) {
    list := ScreenList()
    UiTestMon := list[Min(Integer(m2[1]), list.Length)].h
}
views := RegExMatch(Flags, "views=([\w,]+)", &m3) ? StrSplit(m3[1], ",") : ["first", "general", "guard", "advanced", "about"]
ThemeLoad(Mode = "dark")
f := UiFaces()
Say(Format("=== {} {} build {} | fonts: text '{}', semibold '{}' ({}), title '{}', icons '{}' | flags:{}"
    , Lng, Mode, WinBuild(), f.text, f.semi, f.semiW, f.disp, f.icons, Flags))

for v in views {
    switch v {
    case "first":
        FirstRunShow((*) => 0, (*) => 0)
        Shoot(FirstGui, "first-run")
        FirstGui.Destroy(), FirstGui := 0
    case "general", "guard", "advanced":
        p := v = "general" ? 1 : v = "guard" ? 2 : 3
        SettingsShow(p)
        Shoot(SetGui, "settings-" v)
        SetGui.Destroy(), SetGui := 0
    case "about":
        AboutShow()
        Shoot(AboutGui, "about")
        AboutGui.Destroy(), AboutGui := 0
    }
}
Say("=== done, " Fails " problem(s)")
ExitApp(Fails ? 1 : 0)

Shoot(w, name) {
    global Fails, UiDrawErr
    ; the pictures show a window as it opens with the mouse: no access-key underlines or focus rectangles
    ; (Windows decides this from the last real input, which may have been a key on a locked PC)
    DllCall("SendMessageW", "ptr", w.g.Hwnd, "uint", 0x127, "ptr", (0x3 << 16) | 1, "ptr", 0)   ; WM_CHANGEUISTATE, UIS_SET
    Sleep 400
    tag := name "-" Lng "-" Mode (UiTestDpi ? "-" Round(UiTestDpi * 100 / 96) : "")
    file := Out "\" tag ".png"
    ok := Capture(w.g.Hwnd, file)
    Say(Format("{}: dpi {} client {}x{} mica {} pages {} | picture {}", tag, w.dpi, w.clientW, w.clientH, w.mica, Join(w.pageH, "/"), ok ? "saved" : "FAILED"))
    st := ""
    for k, v in UiCdStats
        st .= " stage" k "=" v
    Say("  custom draw:" st)
    if (UiDrawErr != "")
        Say("  DRAW ERROR " UiDrawErr), Fails++, UiDrawErr := ""
    for p in CheckLayout(w)
        Say("  PROBLEM " p), Fails++
    if InStr(Flags, "keys")
        KeyWalk(w)
}

; picture of the whole window as Windows draws it (PW_RENDERFULLCONTENT), cropped to its visible frame
Capture(hwnd, file) {
    wr := Buffer(16, 0), fr := Buffer(16, 0)
    DllCall("GetWindowRect", "ptr", hwnd, "ptr", wr)
    if DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "uint", 9, "ptr", fr, "uint", 16)
        fr := wr
    W := NumGet(wr, 8, "int") - NumGet(wr, 0, "int"), H := NumGet(wr, 12, "int") - NumGet(wr, 4, "int")
    ox := NumGet(fr, 0, "int") - NumGet(wr, 0, "int"), oy := NumGet(fr, 4, "int") - NumGet(wr, 4, "int")
    cw := NumGet(fr, 8, "int") - NumGet(fr, 0, "int"), ch := NumGet(fr, 12, "int") - NumGet(fr, 4, "int")
    sdc := DllCall("GetDC", "ptr", 0, "ptr"), mdc := DllCall("CreateCompatibleDC", "ptr", sdc, "ptr")
    hbm := DibSection(W, H, 32), old := DllCall("SelectObject", "ptr", mdc, "ptr", hbm, "ptr")
    ok := DllCall("PrintWindow", "ptr", hwnd, "ptr", mdc, "uint", 2)
    cdc := DllCall("CreateCompatibleDC", "ptr", sdc, "ptr"), hb2 := DibSection(cw, ch, 24)
    o2 := DllCall("SelectObject", "ptr", cdc, "ptr", hb2, "ptr")
    DllCall("BitBlt", "ptr", cdc, "int", 0, "int", 0, "int", cw, "int", ch, "ptr", mdc, "int", ox, "int", oy, "uint", 0xCC0020)
    DllCall("SelectObject", "ptr", cdc, "ptr", o2), DllCall("SelectObject", "ptr", mdc, "ptr", old)
    bmp := 0
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "ptr", hb2, "ptr", 0, "ptr*", &bmp)
    DllCall("gdiplus\GdipSaveImageToFile", "ptr", bmp, "wstr", file, "ptr", GuidBuf("{557CF406-1A04-11D3-9A73-0000F81EF32E}"), "ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
    DllCall("DeleteObject", "ptr", hbm), DllCall("DeleteObject", "ptr", hb2)
    DllCall("DeleteDC", "ptr", mdc), DllCall("DeleteDC", "ptr", cdc), DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
    return ok && FileExist(file)
}

; every visible control inside the window, no two overlapping, and its text not wider than it
CheckLayout(w) {
    out := [], rects := []
    for m in w.members {
        c := m.ctl
        if !c.Visible
            continue
        r := Buffer(16, 0)
        DllCall("GetWindowRect", "ptr", c.Hwnd, "ptr", r)
        DllCall("MapWindowPoints", "ptr", 0, "ptr", w.g.Hwnd, "ptr", r, "uint", 2)
        rc := {l: NumGet(r, 0, "int"), t: NumGet(r, 4, "int"), r: NumGet(r, 8, "int"), b: NumGet(r, 12, "int"), c: c}
        name := Desc(c)
        if (rc.l < 0 || rc.t < 0 || rc.r > w.clientW || rc.b > w.clientH)
            out.Push(Format("{} is outside the window: [{},{},{},{}] in {}x{}", name, rc.l, rc.t, rc.r, rc.b, w.clientW, w.clientH))
        for o in rects
            if (rc.l < o.r && o.l < rc.r && rc.t < o.b && o.t < rc.b)
                out.Push(Format("{} overlaps {}", name, Desc(o.c)))
        rects.Push(rc)
        ; one-line texts must fit: buttons, tabs, option buttons and screen names
        if UiCtl.Has(c.Hwnd) {
            u := UiCtl[c.Hwnd], fB := UiFont(w.dpi, 14), tw := TextBox(NoAmp(c.Text), fB).w
            room := (u.kind = "button" || u.kind = "accent" || u.kind = "nav" || u.kind = "link") ? rc.r - rc.l - Round(8 * w.dpi / 96)
                : (u.kind = "check" && u.desc != "") ? rc.r - rc.l - Round(32 * w.dpi / 96) : 0
            if (room && tw > room)
                out.Push(Format("{} text is {} px wide, room {} px", name, tw, room))
            if (u.kind = "check" && u.desc != "" && TextBox(u.desc, UiFont(w.dpi, 12)).w > room)
                out.Push(Format("{} second line '{}' is cut", name, u.desc))
        }
    }
    return out
}
Desc(c) => Format("[{}] '{}'", WinCls(c.Hwnd), SubStr(NoAmp(c.Text), 1, 40))

; Tab order and access keys, with key messages posted to the window (the dialog manager handles them)
KeyWalk(w) {
    global Fails
    first := DllCall("GetNextDlgTabItem", "ptr", w.g.Hwnd, "ptr", 0, "int", 0, "ptr")
    DllCall("SetFocus", "ptr", first)
    seq := []
    loop 40 {
        f := DllCall("GetFocus", "ptr")
        seq.Push(SubStr(NoAmp(WinTitle(f)), 1, 24))
        DllCall("PostMessageW", "ptr", f, "uint", 0x100, "ptr", 9, "ptr", 0x000F0001)
        DllCall("PostMessageW", "ptr", f, "uint", 0x101, "ptr", 9, "ptr", 0xC00F0001)
        Sleep 100
        if (DllCall("GetFocus", "ptr") = first)
            break
    }
    Say("  tab order: " Join(seq, " > "))
    if !w.navs.Length
        return
    ; each tab's own access key (Alt+letter), ending on the first tab
    keys := []
    for c in w.navs
        if RegExMatch(c.Text, "&(.)", &a)
            keys.Push(a[1])
    keys.Push(keys.RemoveAt(1))
    for key in keys {
        DllCall("PostMessageW", "ptr", DllCall("GetFocus", "ptr"), "uint", 0x106, "ptr", Ord(key), "ptr", 0x20000001)   ; WM_SYSCHAR with Alt
        Sleep 150
        Say("  Alt+" key " -> page " w.page ", focus '" NoAmp(WinTitle(DllCall("GetFocus", "ptr"))) "'")
    }
    ; an access key of a control on a hidden page does nothing (the window is still open on the same page)
    hk := ""
    for m in w.members
        if (m.page > 1 && RegExMatch(m.ctl.Text, "&(.)", &a) && hk = "")
            hk := a[1]
    DllCall("PostMessageW", "ptr", DllCall("GetFocus", "ptr"), "uint", 0x106, "ptr", Ord(hk), "ptr", 0x20000001)
    Sleep 300
    still := false
    for x in UiWin.Open
        still := still || x = w
    Say("  Alt+" hk " (a key of a hidden page) -> window open: " still ", page " w.page)
    if !(still && w.page = 1)
        Say("  PROBLEM a hidden page's access key did something"), Fails++
}
