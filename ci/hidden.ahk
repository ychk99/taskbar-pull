#Requires AutoHotkey v2.0
#NoTrayIcon
#Include admin.ahk
; runs one look of uipi.ps1 without a window of its own, with the rights this script was started with
name := A_Args[1], out := A_Args[2], ps := A_Args[3], f := out "\" name ".txt"
try FileAppend("RESULT " name " | admin.ahk: own level " Format("{:#x}", Level(DllCall("GetCurrentProcessId"))) ", more rights in front: " AdminInFront() "`n", f, "UTF-8-RAW")
; a movement by 0 pixels: Windows counts it as input unless it drops it
Sleep(1500), i := Buffer(40, 0), NumPut("UInt", 1, i, 20), before := A_TimeIdle, sent := DllCall("SendInput", "UInt", 1, "Ptr", i, "Int", 40, "UInt"), Sleep(100)
try FileAppend("RESULT " name " | SendInput answers " sent "; last input " before " ms ago before it, " A_TimeIdle " ms ago 100 ms after it`n", f, "UTF-8-RAW")
code := "?"
try code := try RunWait(A_ComSpec ' /c powershell -NoProfile -ExecutionPolicy Bypass -File "' ps '" -OutDir "' out '" -Probe ' name ' >> "' f '" 2>&1', , "Hide")
try FileAppend("PowerShell ended with code " code "`ndone`n", f, "UTF-8-RAW")
