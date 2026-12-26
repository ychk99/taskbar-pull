; trace.ahk <out> <label> <x> <y> <hold> <total> [<leave> <x2> <y2>]: presses the left button at (x, y), releases it
; after <hold> ms and, <leave> ms after the press, moves the mouse to (x2, y2). For <total> ms: every change of the
; foreground window and of the window at (x, y), with the time since the press
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
ProcessSetPriority("High")
out := A_Args[1], label := A_Args[2], x := Integer(A_Args[3]), y := Integer(A_Args[4]), hold := Integer(A_Args[5]), total := Integer(A_Args[6])
leave := A_Args.Length > 6 ? Integer(A_Args[7]) : 0, x2 := leave ? Integer(A_Args[8]) : 0, y2 := leave ? Integer(A_Args[9]) : 0
lines := "", pt := (y << 32) | (x & 0xFFFFFFFF), freq := 0, t0 := 0, now := 0
DllCall("QueryPerformanceFrequency", "int64*", &freq)
Ms() {
    DllCall("QueryPerformanceCounter", "int64*", &now := 0)
    return Round((now - t0) * 1000 / freq)
}
Cls(h) {
    b := Buffer(512, 0)
    DllCall("GetClassNameW", "ptr", h, "ptr", b, "int", 256)
    return StrGet(b, "UTF-16")
}
Txt(h) {
    b := Buffer(512, 0)
    DllCall("InternalGetWindowText", "ptr", h, "ptr", b, "int", 256)
    return StrGet(b, "UTF-16")
}
Root(p) => (h := DllCall("WindowFromPoint", "int64", p, "ptr")) ? DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") : 0
Say(t) {
    global lines
    lines .= Format("{:6} ms  {}`n", Ms(), t)
}
DllCall("winmm\timeBeginPeriod", "uint", 1)
DllCall("QueryPerformanceCounter", "int64*", &t0)
fg := DllCall("GetForegroundWindow", "ptr"), at := Root(pt), down := true, gone := false
Say("press; in front [" Cls(fg) "] '" Txt(fg) "'; at the point [" Cls(at) "]")
DllCall("mouse_event", "uint", 2, "int", 0, "int", 0, "uint", 0, "ptr", 0)
while (Ms() < total) {
    if (down && Ms() >= hold) {
        DllCall("mouse_event", "uint", 4, "int", 0, "int", 0, "uint", 0, "ptr", 0), down := false
        Say("release")
    }
    if (leave && !gone && Ms() >= leave) {
        DllCall("SetCursorPos", "int", x2, "int", y2)
        DllCall("mouse_event", "uint", 1, "int", 1, "int", 0, "uint", 0, "ptr", 0), gone := true
        Say("the mouse leaves")
    }
    h := DllCall("GetForegroundWindow", "ptr")
    if (h != fg)
        fg := h, Say("in front [" Cls(h) "] '" Txt(h) "'")
    h := Root(pt)
    if (h != at)
        at := h, Say("at the point [" Cls(h) "] '" Txt(h) "'")
    DllCall("Sleep", "uint", 2)
}
FileAppend("[" label "]`n" lines, out, "UTF-8")
