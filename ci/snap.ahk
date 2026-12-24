; temporary: what SetWindowPos makes of a rectangle across two screens with different scaling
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
P(m) => FileAppend(m "`n", Res, "UTF-8")
D(r) => Format("{},{},{},{} ({}x{})", r.l, r.t, r.r, r.b, r.r - r.l, r.b - r.t)
St(h, t) => P(Format("  {}: window {} | frame {} | on {}", t, D(WinRect(h)), D(FrameRect(h)), MonInfo(MonOfWin(h)).gdi))
New(kind, r) {
    global N += 1
    title := "cross test " N
    Run(Format('"{}\TPTestW.exe" "{}\tpwin.ahk" "{}" {} "" {}', Dir, Dir, title, kind, "bottom"), , , &pid)
    h := WinWait(title " ahk_pid " pid, , 5)
    loop 4
        SetPos(h, r), Sleep(120)
    St(h, "start")
    return h
}
global Big := 0, Small := 0
for m in ScreenList()
    if (!Big || (m.work.r - m.work.l) > (Big.work.r - Big.work.l))
        Small := Big ? Big : Small, Big := m
    else
        Small := m
P("screens: " ScreensDesc())
w := Big.work, k := Big.scale / 100, bw := Round(7 * k)
half := {l: w.l - bw, t: w.t, r: w.l + (w.r - w.l) // 2 + bw, b: w.b + bw}
corner := {l: w.l - bw, t: w.t + 1000, r: w.l + 1500 + bw, b: w.b + bw}
inside := {l: w.l, t: w.t, r: w.l + 1200, b: w.t + 900}
low := {l: w.l + 400, t: w.t + 1000, r: w.l + 1900, b: w.b + bw}
s0 := {l: Small.work.l + 200, t: Small.work.t + 150, r: Small.work.l + 900, b: Small.work.t + 650}
for kind in ["plain", "pm2"] {
    for nm, R in Map("half", half, "corner", corner, "low", low) {
        P("--- " kind " from the small screen to " nm " " D(R))
        h := New(kind, s0)
        loop 5
            SetPos(h, R), St(h, "SetPos " A_Index), Sleep(40), St(h, "40 ms later")
        WinClose(h)
        P("--- " kind " first inside the big screen, then " nm " " D(R))
        h := New(kind, s0)
        SetPos(h, inside), St(h, "inside"), Sleep(40), St(h, "40 ms later")
        loop 3
            SetPos(h, R), St(h, "SetPos " A_Index), Sleep(40), St(h, "40 ms later")
        WinClose(h)
        P("--- " kind " placement to " nm " " D(R))
        h := New(kind, s0)
        loop 3
            SetWP(h, 0, 4, R), St(h, "SetWP " A_Index), Sleep(40), St(h, "40 ms later")
        WinClose(h)
    }
}
P("done"), ExitApp(0)
