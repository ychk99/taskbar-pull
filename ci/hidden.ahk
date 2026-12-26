#Requires AutoHotkey v2.0
#NoTrayIcon
#Include admin.ahk
; runs one look of uipi.ps1 without a window of its own, with the rights this script was started with
name := A_Args[1], out := A_Args[2], ps := A_Args[3], f := out "\" name ".txt"
try FileAppend("RESULT " name " | admin.ahk: own level " Format("{:#x}", Level(DllCall("GetCurrentProcessId"))) ", more rights in front: " AdminInFront() "`n", f, "UTF-8-RAW")
try RunWait(A_ComSpec ' /c powershell -NoProfile -ExecutionPolicy Bypass -File "' ps '" -OutDir "' out '" -Probe ' name ' >> "' f '" 2>&1', , "Hide")
try FileAppend("done`n", f, "UTF-8-RAW")
