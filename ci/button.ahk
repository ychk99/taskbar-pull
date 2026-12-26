; button.ahk <out> <label> <x> <y>: what the app's own check says about the point: an app button of the taskbar or not
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, Off
#Include %A_ScriptDir%\..\src\lib\Touch.ahk
Log(p*) => 0
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
x := Integer(A_Args[3]), y := Integer(A_Args[4])
root := DllCall("GetAncestor", "ptr", DllCall("WindowFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr"), "uint", 2, "ptr")
t0 := A_TickCount
try r := TouchButton(root, x, y)
catch as e
    r := "failed: " e.Message " (" e.What ", line " e.Line ")"
t1 := A_TickCount
uia := ComObject("{FF48DBA4-60EF-4201-AA87-54103EEF594E}", "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}")
c := TouchClassAt(uia, x, y)
t := ""
for h in WinGetControlsHwnd("ahk_id " root) {
    WinGetPos(&a, &b, &w, &g, "ahk_id " h), t .= Format(" {}[{},{},{}x{}]", WinGetClass("ahk_id " h), a, b, w, g)
}
try n := ControlGetHwnd("MSTaskListWClass1", root)
catch as e
    n := "failed: " e.Message
FileAppend(Format("[{}] {},{} on [{}]: app button: {} ({} ms); element there '{}'; task list {}; windows in it:{}`n", A_Args[2], x, y, WinGetClass("ahk_id " root), r, t1 - t0, c, n, t), A_Args[1], "UTF-8")
RectBuf(r) => (b := Buffer(16), NumPut("int", r.l, "int", r.t, "int", r.r, "int", r.b, b), b)
WinRect(h) => (b := Buffer(16, 0), DllCall("GetWindowRect", "ptr", h, "ptr", b), {l: NumGet(b, 0, "int"), t: NumGet(b, 4, "int"), r: NumGet(b, 8, "int"), b: NumGet(b, 12, "int")})
