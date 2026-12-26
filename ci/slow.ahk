; slow.ahk <title> <file> [<close>]: a test window that needs 1.5 s to restore, and that is busy for 3 s once <file> exists
; close: slow (takes 1.5 s to close) or ask (asks first, and is left open)
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
g := Gui("+Resize", A_Args[1])
g.AddText("x20 y20 w600", A_Args[1] " - slow test window")
how := A_Args.Length > 2 ? A_Args[3] : ""
g.OnEvent("Close", Closing)
Closing(*) {
    if (how = "slow")
        DllCall("Sleep", "uint", 1500)
    if (how = "ask") {
        MsgBox("Save?", "Taskbar Pull test question", "Owner" g.Hwnd " T3")
        return true
    }
    ExitApp()
}
g.Show("w700 h450 NoActivate")
OnMessage(0x13, (*) => (DllCall("Sleep", "uint", 1500), 1))        ; WM_QUERYOPEN
SetTimer(Busy, 50)
Busy() {
    if FileExist(A_Args[2]) {
        FileDelete(A_Args[2])
        DllCall("Sleep", "uint", 3000)
    }
}
