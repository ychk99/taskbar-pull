; Test window for the Taskbar Pull tests (tests\harness.ps1, tests\run-engine.ps1).
; Run through a renamed copy of AutoHotkey64.exe (TPTestA.exe ...) so each test app has its own
; taskbar button:  TPTestA.exe tpwin.ahk <title> <kind> [<keylog file>] [<options>]
;   kind: plain | menu (classic menu bar) | full (borderless, covers its monitor, logs every key message)
;         pm2 (per-monitor DPI aware)
;         unaware (knows nothing of scaling: Windows draws it at 100 % and enlarges it)
;         keep (per-monitor DPI aware; like some apps, it remembers its restore rectangle when it goes
;               from normal to maximized and puts that one back each time its DPI changes)
;         noframe (per-monitor DPI aware, no DWM frame: maximized, its frame overhangs the screen by its border)
;         prompt (another app's prompt: a small topmost tool window, invisible and click-through)
;   options, comma-separated: noactivate (never takes the focus), bottom (shown at the bottom of the
;         z-order), cloak (never drawn on screen)
; Prints nothing; the harness finds the window by its title and positions it.
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
title := A_Args.Length >= 1 ? A_Args[1] : "Taskbar Pull test"
kind := A_Args.Length >= 2 ? A_Args[2] : "plain"
keylog := A_Args.Length >= 3 ? A_Args[3] : ""
opts := A_Args.Length >= 4 ? A_Args[4] : ""
global Kept := 0, WasMax := false

if (kind = "pm2" || kind = "keep" || kind = "noframe")
    DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
if (kind = "unaware")
    DllCall("SetThreadDpiAwarenessContext", "ptr", -1, "ptr")
ex := !InStr(opts, "noactivate") ? "" : kind = "prompt" ? " +E0x08000000" : " +E0x08040000"   ; WS_EX_NOACTIVATE (+ WS_EX_APPWINDOW)
g := Gui((kind = "full" ? "-Caption -Border" : kind = "prompt" ? "+AlwaysOnTop +ToolWindow -Caption +E0x20" : "+Resize") ex, title)
g.SetFont("s14", "Segoe UI")
if (kind = "menu") {
    mb := MenuBar()
    fm := Menu()
    fm.Add("Nothing", (*) => 0)
    mb.Add("&File", fm)
    mb.Add("&Edit", fm)
    g.MenuBar := mb
}
g.BackColor := kind = "full" ? "202020" : "F4F4F4"
g.AddText("x20 y20 w600 c" (kind = "full" ? "White" : "Black"), title " - Taskbar Pull test window (" kind ")")
g.OnEvent("Close", (*) => ExitApp())
if (kind = "keep") {
    OnMessage(0x0005, KeepSize)     ; WM_SIZE
    OnMessage(0x02E0, KeepDpi)      ; WM_DPICHANGED
}
if (kind = "noframe")
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "uint", 2, "int*", 1, "uint", 4)   ; DWMWA_NCRENDERING_POLICY: disabled
if InStr(opts, "cloak")
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "uint", 13, "int*", 1, "uint", 4)  ; DWMWA_CLOAK
size := kind = "prompt" ? "w160 h90" : "w700 h450"
if (kind = "prompt" || InStr(opts, "bottom")) {
    g.Show("Hide " size)
    if (kind = "prompt")
        WinSetTransparent(1, g.Hwnd)
    ; shown without activation: a prompt on top (HWND_TOPMOST), anything else at the bottom (HWND_BOTTOM)
    DllCall("SetWindowPos", "ptr", g.Hwnd, "ptr", kind = "prompt" ? -1 : 1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x53)
} else
    g.Show(size " NoActivate")

if (kind = "full" && keylog != "") {
    names := Map(0x100, "WM_KEYDOWN", 0x101, "WM_KEYUP", 0x104, "WM_SYSKEYDOWN", 0x105, "WM_SYSKEYUP", 0x1C, "WM_ACTIVATEAPP")
    for msg, nm in names
        OnMessage(msg, LogMsg.Bind(nm))
    LogMsg(nm, wp, lp, msg, hwnd) {
        extra := msg = 0x1C ? (wp ? "activated" : "deactivated") : Format("vk{:X}{}", wp, (lp >> 30) & 1 ? " repeat=1" : "")
        FileAppend(FormatTime(, "HH:mm:ss") "." A_MSec " " nm " " extra "`n", keylog, "UTF-8")
    }
}

KeepSize(wp, lp, msg, hwnd) {
    global Kept, WasMax
    if (hwnd != g.Hwnd)
        return
    if (wp = 2 && !WasMax) {        ; normal -> maximized: remember the restore rectangle
        Kept := Buffer(44, 0), NumPut("uint", 44, Kept)
        DllCall("GetWindowPlacement", "ptr", hwnd, "ptr", Kept)
    }
    if (wp = 0 || wp = 2)
        WasMax := (wp = 2)
}
KeepDpi(wp, lp, msg, hwnd) {
    if (hwnd = g.Hwnd && Kept && DllCall("IsZoomed", "ptr", hwnd)) {
        NumPut("uint", 0, "uint", 3, Kept, 4)       ; put the remembered restore rectangle back (SW_SHOWMAXIMIZED)
        DllCall("SetWindowPlacement", "ptr", hwnd, "ptr", Kept)
        return 0
    }
}
