; watch.ahk <out>: every change of the foreground window, as events and as polled every 10 ms
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
Persistent
out := A_Args[1]
ProcessSetPriority("High")
lines := ""
last := 0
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
Say(t) => FileAppend(FormatTime(, "HH:mm:ss") "." Format("{:03}", A_MSec) " [watch] " t "`n", out, "UTF-8")
cb := CallbackCreate(Ev, "F", 7)
DllCall("SetWinEventHook", "uint", 3, "uint", 3, "ptr", 0, "ptr", cb, "uint", 0, "uint", 0, "uint", 0, "ptr")
DllCall("SetWinEventHook", "uint", 0x16, "uint", 0x17, "ptr", 0, "ptr", cb, "uint", 0, "uint", 0, "uint", 0, "ptr")
Ev(hk, ev, h, idObj, idChild, th, tm) {
    if (idObj = 0)
        Say((ev = 3 ? "event: in front " : ev = 0x16 ? "event: minimized " : "event: restored ") "[" Cls(h) "] '" Txt(h) "'")
}
SetTimer(Poll, 10)
Poll() {
    global last
    h := DllCall("GetForegroundWindow", "ptr")
    if (h != last) {
        last := h
        Say("polled: in front [" Cls(h) "] '" Txt(h) "'")
    }
}
