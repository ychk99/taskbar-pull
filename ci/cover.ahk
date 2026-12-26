#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
; Windows of "another app" (Cover.exe) that cover every screen up to its taskbar and note each click and tap they get:
;   Cover.exe cover.ahk <file>
out := A_Args[1], wins := Map()
loop MonitorGetCount() {
    MonitorGetWorkArea(A_Index, &l, &t)
    g := Gui("+Resize", "Cover " A_Index)
    g.Show(Format("x{} y{} w400 h300 NoActivate", l + 60, t + 60))
    DllCall("ShowWindow", "ptr", g.Hwnd, "int", 3)
    wins[g.Hwnd] := A_Index
}
for m, n in Map(0x201, "click", 0xA1, "click on the frame", 0x204, "right click", 0x246, "touch", 0x101, "key", 0x105, "key with Alt")
    OnMessage(m, Got.Bind(n))
FileAppend("ready " wins.Count "`n", out, "UTF-8")
Got(name, wp, lp, msg, hwnd) {
    FileAppend(FormatTime(, "HH:mm:ss") " " name (InStr(name, "key") ? Format(" vk{:X}", wp) : "") "`n", out, "UTF-8")
}
