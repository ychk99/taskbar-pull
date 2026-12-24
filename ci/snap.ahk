; temporary: snapped windows moved by the engine, with the Win+arrow keys and the mouse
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
SendMode("Event"), SetKeyDelay(30, 30), CoordMode("Mouse", "Screen")
P(m) => FileAppend(m "`n", Res, "UTF-8")
D(r) => Format("{}x{} at {},{}", r.r - r.l, r.b - r.t, r.l, r.t)
St(h, t) => (Sleep(700), P(Format("  {}: {} | frame {} | on {} | arranged {} | {} | restore {}", t, D(WinRect(h)), D(FrameRect(h)), MonInfo(MonOfWin(h)).gdi
    , DllCall("IsWindowArranged", "ptr", h), IsZoomed(h) ? "maximized" : IsIconic(h) ? "minimized" : "normal", D(GetWP(h).n))))
New(kind := "pm2") {
    global N += 1
    title := "snap test " N
    Run(Format('"{}\TPTestW.exe" "{}\tpwin.ahk" "{}" {} "" {}', Dir, Dir, title, kind, "bottom"), , , &pid)
    h := WinWait(title " ahk_pid " pid, , 5)
    m := Big, w := m.work.r - m.work.l, g := m.work.b - m.work.t
    loop 3
        DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", m.work.l + Round(0.3 * w), "int", m.work.t + Round(0.2 * g), "int", Round(0.3 * w), "int", Round(0.4 * g), "uint", 0x14), Sleep(100)
    WinActivate(h), Sleep(300)
    return h
}
Keys(h, k) => (WinActivate(h), Sleep(200), Send(k), Sleep(700), Send("{Esc}"), Sleep(200))
Cmd(h, c) => (PostMessage(0x112, c, 0, , h), Sleep(600))
Drag(h) {
    f := FrameRect(h), x := f.l + (f.r - f.l) // 2, y := f.t + 14
    MouseMove(x, y, 0), Sleep(100), Click("Down"), Sleep(100), MouseMove(x + 30, y + 30, 5), Sleep(60), MouseMove(x + 60, y + 60, 5), Sleep(150), Click("Up"), Sleep(300)
}
global Big := 0, Small := 0
for m in ScreenList()
    if (!Big || (m.work.r - m.work.l) > (Big.work.r - Big.work.l))
        Small := Big ? Big : Small, Big := m
    else
        Small := m
P("screens: " ScreensDesc())
Go(h, m) => MoveWin(h, {mon: m}, "snap test", false)
for kind in ["pm2", "plain"] {
    P("--- " kind ": Win+Left, moved, maximized and restored, moved back")
    h := New(kind), Keys(h, "#{Left}"), St(h, "snapped"), Go(h, Small), St(h, "moved"), Cmd(h, 0xF030), Cmd(h, 0xF120), St(h, "max+restore"), Go(h, Big), St(h, "moved back"), WinClose(h)
    P("--- " kind ": Win+Right, Win+Up (a quarter), moved, dragged by its title bar")
    h := New(kind), Keys(h, "#{Right}"), Keys(h, "#{Up}"), St(h, "snapped"), Go(h, Small), St(h, "moved"), WinActivate(h), Sleep(200), Drag(h), St(h, "dragged"), WinClose(h)
    P("--- " kind ": Win+Left, minimized, moved, maximized and restored")
    h := New(kind), Keys(h, "#{Left}"), Cmd(h, 0xF020), St(h, "minimized"), Go(h, Small), St(h, "moved"), Cmd(h, 0xF030), Cmd(h, 0xF120), St(h, "max+restore"), WinClose(h)
    P("--- " kind ": moved to the small screen, Win+Left there, moved to the big one, then Win+Right")
    h := New(kind), Go(h, Small), Keys(h, "#{Left}"), St(h, "snapped"), Go(h, Big), St(h, "moved"), Keys(h, "#{Right}"), St(h, "Win+Right"), WinClose(h)
}
P("done"), ExitApp(0)
