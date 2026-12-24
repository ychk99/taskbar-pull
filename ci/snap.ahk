; temporary: snapped windows moved by the engine, with the Win+arrow keys and the mouse
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, Off
#Include lib\Version.ahk
#Include lib\Settings.ahk
#Include lib\Log.ahk
#Include lib\Engine.ahk
global Res := A_Args[1], Dir := A_Args[2], N := 0, Good := 0, Bad := 0
EnvSet("LOCALAPPDATA", Dir "\profile-" A_Now "\Local")
EngineInit(), S := SettingsDefaults(), PM()
SendMode("Event"), SetKeyDelay(30, 30), CoordMode("Mouse", "Screen")
Say(txt) => FileAppend(txt "`n", Res, "UTF-8")
D(r) => Format("{}x{} at {},{}", r.r - r.l, r.b - r.t, r.l, r.t)
Near(a, b, tol) => Abs(a.l - b.l) <= tol && Abs(a.t - b.t) <= tol && Abs(a.r - b.r) <= tol && Abs(a.b - b.b) <= tol
Now(h) => {w: WinRect(h), f: FrameRect(h), m: MonOfWin(h), arr: DllCall("IsWindowArranged", "ptr", h), n: GetWP(h).n}
Show(x) => Format("{} | frame {} | on {} | arranged {} | restore {}", D(x.w), D(x.f), MonInfo(x.m).gdi, x.arr, D(x.n))
Chk(what, ok, detail) {
    global Good, Bad
    ok ? Good++ : Bad++
    Say((ok ? "  ok   " : "  BAD  ") what " | " detail)
}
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
Keys(h, keys) {
    WinActivate(h), Sleep(200)
    for k in keys
        Send(k), Sleep(600)
    Send("{Esc}"), Sleep(500)
    return Now(h)
}
Cmd(h, codes*) {
    for c in codes
        PostMessage(0x112, c, 0, , h), Sleep(600)
    return Now(h)
}
Go(h, m) => (MoveWin(h, {mon: m}, "snap test", false), Sleep(400), Now(h))
Drag(h) {
    WinActivate(h), Sleep(200), f := FrameRect(h), x := f.l + (f.r - f.l) // 2, y := f.t + 14
    MouseMove(x, y, 0), Sleep(100), Click("Down"), Sleep(100), MouseMove(x + 30, y + 30, 5), Sleep(60), MouseMove(x + 60, y + 60, 5), Sleep(150), Click("Up"), Sleep(500)
    return Now(h)
}
; the same part of screen b as frame f is of screen a
Part(f, a, b) {
    kx := (b.work.r - b.work.l) / (a.work.r - a.work.l), ky := (b.work.b - b.work.t) / (a.work.b - a.work.t)
    return {l: b.work.l + Round((f.l - a.work.l) * kx), t: b.work.t + Round((f.t - a.work.t) * ky), r: b.work.l + Round((f.r - a.work.l) * kx), b: b.work.t + Round((f.b - a.work.t) * ky)}
}
Sized(a, b) => Abs((a.r - a.l) - (b.r - b.l)) <= 3 && Abs((a.b - a.t) - (b.b - b.t)) <= 3
global Big := 0, Small := 0
for m in ScreenList()
    if (!Big || (m.work.r - m.work.l) * (m.work.b - m.work.t) > (Big.work.r - Big.work.l) * (Big.work.b - Big.work.t))
        Small := Big ? Big : Small, Big := m
    else
        Small := m
Say("screens: " ScreensDesc())
; the screens as apps without per-monitor scaling see them
for nm, ctx in Map("no scaling", -1, "main screen's scaling", -2)
    for m in [Big, Small] {
        b := Buffer(40, 0), NumPut("uint", 40, b)
        DllCall("SetThreadDpiAwarenessContext", "ptr", ctx, "ptr"), DllCall("GetMonitorInfoW", "ptr", m.h, "ptr", b), DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        r := RectAt(b, 4), Say(Format("  seen with {}: {} {}% [{},{},{},{}] is [{},{},{},{}]", nm, m.gdi, m.scale, m.rect.l, m.rect.t, m.rect.r, m.rect.b, r.l, r.t, r.r, r.b))
    }
tolS := Small.scale > 100 ? 3 : 2, tolB := Big.scale > 100 ? 3 : 2
for kind in ["pm2", "plain", "unaware"] {
    h := New(kind), c := OwnSpace(h)
    Say(Format("--- {} window, own coordinates: {}", kind, c ? DllCall("GetDpiFromDpiAwarenessContext", "ptr", c, "uint") * 100 // 96 "%" : "no"))
    s1 := Keys(h, ["#{Left}"]), a := Go(h, Small), want := Part(s1.f, Big, Small)
    Chk("left half to the small screen", s1.arr && Near(a.f, want, tolS) && a.m = Small.h && Inside(a.f, Grow(Small.work, 1)), "snapped " Show(s1) " | there " Show(a) " | wanted " D(want))
    b := Cmd(h, 0xF030, 0xF120)
    Chk("maximized and restored there", RectEq(b.w, a.w) && b.m = Small.h, Show(b))
    b := Go(h, Big)
    Chk("moved back", RectEq(b.w, s1.w), Show(b)), WinClose(h)
    h := New(kind), s1 := Keys(h, ["#{Right}", "#{Up}"]), a := Go(h, Small), want := Part(s1.f, Big, Small)
    Chk("right quarter to the small screen", s1.arr && Near(a.f, want, tolS) && a.m = Small.h && Inside(a.f, Grow(Small.work, 1)), "snapped " Show(s1) " | there " Show(a) " | wanted " D(want))
    b := Drag(h)
    Chk("dragged there by its title bar", !RectEq(b.w, a.w) && Sized(b.w, a.w), Show(b)), WinClose(h)
    h := New(kind), s1 := Keys(h, ["#{Left}"]), Cmd(h, 0xF020), a := Go(h, Small), b := Cmd(h, 0xF030, 0xF120)
    Chk("left half, minimized, moved", !IsIconic(h) && a.m = Small.h && Inside(a.f, Grow(Small.work, 1)) && RectEq(a.w, b.w), "there " Show(a) " | maximized and restored " Show(b)), WinClose(h)
    h := New(kind), Go(h, Small), s1 := Keys(h, ["#{Left}"]), a := Go(h, Big), want := Part(s1.f, Small, Big)
    Chk("left half to the big screen", s1.arr && s1.m = Small.h && Near(a.f, want, tolB) && a.m = Big.h && Inside(a.f, Grow(Big.work, 1)), "snapped " Show(s1) " | there " Show(a) " | wanted " D(want))
    b := Keys(h, ["#{Right}"])
    Chk("then Win+Right there", b.arr && b.m = Big.h, Show(b))
    b := Go(h, Small)
    Chk("right half back to the small screen", Near(b.f, Part(Now(h).f, Small, Small), 1) && b.m = Small.h && Inside(b.f, Grow(Small.work, 1)), Show(b)), WinClose(h)
}
Say("DONE: " Good " good, " Bad " bad"), ExitApp(0)
