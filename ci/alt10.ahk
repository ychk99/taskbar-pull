; alt10.ahk <out> <label> <x> <y> <alt> <altup> <total> [<hold> [<bx> <by> <mode>]]: with <alt> = 1 holds Alt, clicks at (x, y)
; (<hold> ms, 20 without it; 0 = both in one SendInput call), releases Alt
; with <bx> <by>: points at (bx, by) first, a taskbar button, for 1.5 s, then <mode> alt: only presses Alt, go: only goes to (x, y),
; click: goes there and clicks, altclick: goes there, presses Alt and clicks
; <altup> ms after the press. For <total> ms: every change of the foreground window, of the window at (x, y) and of the
; Windows 10 thumbnails' window (shown or hidden, where), with the time since the press
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
ProcessSetPriority("High")
out := A_Args[1], label := A_Args[2], x := Integer(A_Args[3]), y := Integer(A_Args[4]), alt := Integer(A_Args[5]), altup := Integer(A_Args[6]), total := Integer(A_Args[7])
hold := A_Args.Length > 7 ? Integer(A_Args[8]) : 20, mode := A_Args.Length > 10 ? A_Args[11] : ""
lines := "", pt := (y << 32) | (x & 0xFFFFFFFF), freq := 0, t0 := 0
DllCall("QueryPerformanceFrequency", "int64*", &freq)
Ms() {
    now := 0
    DllCall("QueryPerformanceCounter", "int64*", &now)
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
Thumbs() {
    static prev := 0
    t := "", h := 0
    while (h := DllCall("FindWindowExW", "ptr", 0, "ptr", h, "wstr", "TaskListThumbnailWnd", "ptr", 0, "ptr"))
        if DllCall("IsWindowVisible", "ptr", h) {
            r := Buffer(16, 0), DllCall("GetWindowRect", "ptr", h, "ptr", r)
            t .= Format("[{},{},{},{}] ", NumGet(r, 0, "int"), NumGet(r, 4, "int"), NumGet(r, 8, "int"), NumGet(r, 12, "int"))
        }
    return t = "" ? "none shown" : t
}
Nudge() {       ; SetCursorPos alone does not always tell the window under the cursor
    DllCall("mouse_event", "uint", 1, "int", 1, "int", 0, "uint", 0, "ptr", 0), Sleep(10)
    DllCall("mouse_event", "uint", 1, "int", -1, "int", 0, "uint", 0, "ptr", 0)
}
Say(t) {
    global lines
    lines .= Format("{:6} ms  {}`n", Ms(), t)
}
DllCall("winmm\timeBeginPeriod", "uint", 1)
if (mode != "") {
    DllCall("SetCursorPos", "int", Integer(A_Args[9]) - 6, "int", Integer(A_Args[10])), Sleep(40)
    DllCall("SetCursorPos", "int", Integer(A_Args[9]), "int", Integer(A_Args[10])), Nudge(), Sleep(1500)
    DllCall("QueryPerformanceCounter", "int64*", &t0)
    fg := DllCall("GetForegroundWindow", "ptr"), at := Root(pt), th := Thumbs(), down := false, held := 0
    Say("pointed at the button for 1.5 s; in front [" Cls(fg) "] '" Txt(fg) "'; at the point [" Cls(at) "]; thumbnails " th)
    if (mode != "alt")
        DllCall("SetCursorPos", "int", x, "int", y), Nudge(), Say("cursor on the thumbnail")
    if (mode = "alt" || mode = "altclick")
        Sleep(mode = "alt" ? 0 : 150), DllCall("keybd_event", "uchar", 0x12, "uchar", 0x38, "uint", 0, "ptr", 0), held := 1, Say("Alt pressed")
    if (mode = "click" || mode = "altclick") {
        Sleep(60), h := Thumbs(), Say("press; at the point [" Cls(Root(pt)) "]; thumbnails " h)
        DllCall("mouse_event", "uint", 2, "int", 0, "int", 0, "uint", 0, "ptr", 0), down := true, hold += Ms()
    }
} else {
    DllCall("SetCursorPos", "int", x, "int", y)
    if alt
        DllCall("keybd_event", "uchar", 0x12, "uchar", 0x38, "uint", 0, "ptr", 0)
    Sleep 60
    DllCall("QueryPerformanceCounter", "int64*", &t0)
    fg := DllCall("GetForegroundWindow", "ptr"), at := Root(pt), down := true, held := alt, th := Thumbs()
    Say("press; in front [" Cls(fg) "] '" Txt(fg) "'; at the point [" Cls(at) "]; thumbnails " th)
    if hold
        DllCall("mouse_event", "uint", 2, "int", 0, "int", 0, "uint", 0, "ptr", 0)
    else {
        inp := Buffer(80, 0), NumPut("uint", 2, inp, 20), NumPut("uint", 4, inp, 60), down := false
        DllCall("SendInput", "uint", 2, "ptr", inp, "int", 40), Say("release")
    }
}
while (Ms() < total) {
    if (down && Ms() >= hold) {
        DllCall("mouse_event", "uint", 4, "int", 0, "int", 0, "uint", 0, "ptr", 0), down := false
        Say("release")
    }
    if (held && Ms() >= altup) {
        DllCall("keybd_event", "uchar", 0x12, "uchar", 0x38, "uint", 2, "ptr", 0), held := 0
        Say("Alt released")
    }
    h := DllCall("GetForegroundWindow", "ptr")
    if (h != fg)
        fg := h, Say("in front [" Cls(h) "] '" Txt(h) "'")
    h := Root(pt)
    if (h != at)
        at := h, Say("at the point [" Cls(h) "] '" Txt(h) "'")
    h := Thumbs()
    if (h != th)
        th := h, Say("thumbnails " h)
    DllCall("Sleep", "uint", 2)
}
FileAppend("[" label "]`n" lines, out, "UTF-8")
