; temporary: how Windows treats a snapped window that was moved to another screen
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
St(h, t) => (Sleep(900), P(Format("  {}: {} | frame {} | on {} | arranged {} | {} | restore {}", t, D(WinRect(h)), D(FrameRect(h)), MonInfo(MonOfWin(h)).name
    , DllCall("IsWindowArranged", "ptr", h), IsZoomed(h) ? "maximized" : IsIconic(h) ? "minimized" : "normal", D(GetWP(h).n))))
New(kind := "pm2") {
    global N += 1
    title := "snap test " N
    Run(Format('"{}\TPTestW.exe" "{}\tpwin.ahk" "{}" {} "" {}', Dir, Dir, title, kind, "bottom"), , , &pid)
    h := WinWait(title " ahk_pid " pid, , 5)
    m := Big, w := m.work.r - m.work.l, g := m.work.b - m.work.t
    loop 3
        DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", m.work.l + Round(0.3 * w), "int", m.work.t + Round(0.2 * g), "int", Round(0.3 * w), "int", Round(0.4 * g), "uint", 0x14), Sleep(100)
    WinActivate(h), Sleep(400)
    return h
}
Keys(h, k) => (WinActivate(h), Sleep(300), Send(k), Sleep(900), Send("{Esc}"), Sleep(300))
Cmd(h, c) => (PostMessage(0x112, c, 0, , h), Sleep(700))
Drag(h) {
    f := FrameRect(h)
    x := f.l + (f.r - f.l) // 2, y := f.t + 14
    MouseMove(x, y, 0), Sleep(100), Click("Down"), Sleep(100), MouseMove(x + 30, y + 30, 5), Sleep(60), MouseMove(x + 60, y + 60, 5), Sleep(150), Click("Up"), Sleep(400)
}
global Big := 0, Small := 0
for m in ScreenList()
    if (!Big || (m.work.r - m.work.l) > (Big.work.r - Big.work.l))
        Small := Big ? Big : Small, Big := m
    else
        Small := m
P("screens: " ScreensDesc())
tasks := Map()
Go(h) => MoveWin(h, {mon: Small}, "snap test", false)
for kind in ["pm2", "plain"] {
    P("--- " kind ": Win+Left, moved by the engine, then Win+Right")
    h := New(kind), Keys(h, "#{Left}"), St(h, "snapped"), Go(h), St(h, "moved"), Keys(h, "#{Right}"), St(h, "Win+Right"), WinClose(h)
    P("--- " kind ": Win+Left, moved by the engine, then maximized and restored")
    h := New(kind), Keys(h, "#{Left}"), Go(h), St(h, "moved"), Cmd(h, 0xF030), St(h, "maximized"), Cmd(h, 0xF120), St(h, "restored"), WinClose(h)
    P("--- " kind ": Win+Left, moved by the engine, then dragged by its title bar")
    h := New(kind), Keys(h, "#{Left}"), Go(h), St(h, "moved"), WinActivate(h), Sleep(200), Drag(h), St(h, "dragged"), WinClose(h)
    P("--- " kind ": Win+Left, then Windows' own Win+Shift+Left, then Win+Right")
    h := New(kind), Keys(h, "#{Left}"), Keys(h, "#+{Left}"), St(h, "Win+Shift+Left"), Keys(h, "#{Right}"), St(h, "Win+Right"), WinClose(h)
    P("--- " kind ": Win+Left, then Windows' own Win+Shift+Left, then maximized and restored")
    h := New(kind), Keys(h, "#{Left}"), Keys(h, "#+{Left}"), Cmd(h, 0xF030), Cmd(h, 0xF120), St(h, "restored"), WinClose(h)
    P("--- " kind ": Win+Left, placement set to a normal rectangle on the other screen, then the half")
    h := New(kind), Keys(h, "#{Left}"), w := Small.work
    SetWP(h, 0, 4, {l: w.l + 300, t: w.t + 200, r: w.l + 900, b: w.t + 600}), St(h, "placement set")
    SetPos(h, {l: w.l - 7, t: w.t, r: w.l + (w.r - w.l) // 2 + 7, b: w.b + 7}), St(h, "half by SetWindowPos")
    Cmd(h, 0xF030), Cmd(h, 0xF120), St(h, "maximized and restored"), WinClose(h)
}
P("done"), ExitApp(0)
