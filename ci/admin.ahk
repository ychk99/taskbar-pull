; a window of a program with more rights than this one is in front: Windows drops the clicks of the tests then
AdminInFront() {
    DllCall("GetWindowThreadProcessId", "Ptr", DllCall("GetForegroundWindow", "Ptr"), "UInt*", &pid := 0)
    return pid && Level(pid) > Level(DllCall("GetCurrentProcessId"))
}
; how many rights a program has (0x2000 without, 0x3000 with administrator rights); one that may not be looked at counts as the highest
Level(pid) {
    l := 0xFFFF
    if (p := DllCall("OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", pid, "Ptr")) {
        if DllCall("advapi32\OpenProcessToken", "Ptr", p, "UInt", 8, "Ptr*", &t := 0) {
            b := Buffer(64, 0)
            if DllCall("advapi32\GetTokenInformation", "Ptr", t, "Int", 25, "Ptr", b, "UInt", 64, "UInt*", &n := 0)
                l := NumGet(NumGet(b, 0, "Ptr"), 8, "UInt")
            DllCall("CloseHandle", "Ptr", t)
        }
        DllCall("CloseHandle", "Ptr", p)
    }
    return l
}
