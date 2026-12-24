; temporary: how Windows rounds the rectangles of apps without per-monitor scaling
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, Off
#Include lib\Version.ahk
#Include lib\Settings.ahk
#Include lib\Log.ahk
#Include lib\Engine.ahk
global Res := A_Args[1], Dir := A_Args[2], N := 0
EnvSet("LOCALAPPDATA", Dir "\profile-" A_Now "\Local")
EngineInit(), S := SettingsDefaults(), PM()
Say(txt) => FileAppend(txt "`n", Res, "UTF-8")
for kind in ["plain", "unaware"] {
    N += 1, title := "probe " N
    Run(Format('"{}\TPTestW.exe" "{}\tpwin.ahk" "{}" {} "" {}', Dir, Dir, title, kind, "bottom"), , , &pid)
    h := WinWait(title " ahk_pid " pid, , 5), c := OwnSpace(h), dpi := DllCall("GetDpiFromDpiAwarenessContext", "ptr", c, "uint")
    for m in ScreenList() {
        k := m.scale / (dpi * 100 / 96)
        if (k = 1)
            continue
        b := Buffer(40, 0), NumPut("uint", 40, b)
        DllCall("SetThreadDpiAwarenessContext", "ptr", c, "ptr"), DllCall("GetMonitorInfoW", "ptr", m.h, "ptr", b), DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        o := RectAt(b, 4)
        Say(Format("PROBE {} {} context {}% screen {}% factor {} own origin {},{} screen origin {},{}", kind, m.gdi, Round(dpi * 100 / 96), m.scale, k, o.l, o.t, m.rect.l, m.rect.t))
        ; 1: placed in its own coordinates, read in both; 2: placed in the screens' coordinates, read in both
        out := ""
        loop 24 {
            x := 100 + A_Index * 5 + Mod(A_Index, 3), y := 60 + A_Index * 3 + Mod(A_Index, 2), w := 500 + A_Index * 7, g := 300 + A_Index
            DllCall("SetThreadDpiAwarenessContext", "ptr", c, "ptr"), DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", o.l + x, "int", o.t + y, "int", w, "int", g, "uint", 0x14), DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
            Sleep(15), p := WinRect(h)
            DllCall("SetThreadDpiAwarenessContext", "ptr", c, "ptr"), q := Buffer(16, 0), DllCall("GetWindowRect", "ptr", h, "ptr", q), DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr"), q := RectAt(q, 0)
            out .= Format("{},{},{},{}>{},{},{},{}>{},{},{},{};", x, y, x + w, y + g, q.l - o.l, q.t - o.t, q.r - o.l, q.b - o.t, p.l - m.rect.l, p.t - m.rect.t, p.r - m.rect.l, p.b - m.rect.t)
        }
        Say("OWN " out), out := ""
        loop 24 {
            x := 200 + A_Index * 5 + Mod(A_Index, 3), y := 90 + A_Index * 3 + Mod(A_Index, 2), w := 900 + A_Index * 7, g := 500 + A_Index
            DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", m.rect.l + x, "int", m.rect.t + y, "int", w, "int", g, "uint", 0x14)
            Sleep(15), p := WinRect(h)
            DllCall("SetThreadDpiAwarenessContext", "ptr", c, "ptr"), q := Buffer(16, 0), DllCall("GetWindowRect", "ptr", h, "ptr", q), DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr"), q := RectAt(q, 0)
            out .= Format("{},{},{},{}>{},{},{},{}>{},{},{},{};", x, y, x + w, y + g, q.l - o.l, q.t - o.t, q.r - o.l, q.b - o.t, p.l - m.rect.l, p.t - m.rect.t, p.r - m.rect.l, p.b - m.rect.t)
        }
        Say("SCR " out)
    }
    WinClose(h)
}
ExitApp(0)
