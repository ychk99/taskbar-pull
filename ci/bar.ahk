; bar.ahk <title> <out>: a test window with three buttons under its taskbar thumbnail, like a media player's
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
g := Gui("+Resize", A_Args[1])
g.AddText("x20 y20 w600", A_Args[1] " - window with thumbnail buttons")
g.OnEvent("Close", (*) => ExitApp())
msg := DllCall("RegisterWindowMessageW", "wstr", "TaskbarButtonCreated", "uint"), done := false
Say(t) => FileAppend(FormatTime(, "HH:mm:ss") "." Format("{:03}", A_MSec) " [buttons] " t "`n", A_Args[2], "UTF-8")
OnMessage(msg, (*) => SetTimer(Add, -200))
OnMessage(0x111, (w, *) => ((w >> 16) = 0x1800 ? Say("button " (w & 0xFFFF) " under the thumbnail clicked") : 0))
for m in [msg, 0x111]
    DllCall("ChangeWindowMessageFilterEx", "ptr", g.Hwnd, "uint", m, "uint", 1, "ptr", 0)
g.Show("w700 h450 NoActivate")
SetTimer(Add, -2500)
Add() {
    global done
    if done
        return
    done := true
    try {
        tb := ComObject("{56FDF344-FD6D-11D0-958A-006097C9A090}", "{EA1AFB91-9E28-4B86-90E9-9E9F8A5EEFAF}")
        ComCall(3, tb)
        n := 3, b := Buffer(552 * n, 0), icon := LoadPicture(A_AhkPath, "Icon1 w32", &t := 1)
        loop n {
            o := (A_Index - 1) * 552
            NumPut("uint", 2 | 4 | 8, "uint", 40 + A_Index, "uint", 0, b, o), NumPut("ptr", icon, b, o + 16)
            StrPut("Button " A_Index, b.Ptr + o + 24, 260, "UTF-16")
        }
        ComCall(15, tb, "ptr", g.Hwnd, "uint", n, "ptr", b)
        Say("buttons added")
    } catch as e
        Say("buttons failed: " e.Message " " e.Extra)
}
