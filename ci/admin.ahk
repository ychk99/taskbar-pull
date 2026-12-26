; a window with administrator rights is in front: Windows drops the clicks of a test that runs without them
AdminInFront() {
    h := DllCall("GetForegroundWindow", "Ptr"), pid := 0
    DllCall("GetWindowThreadProcessId", "Ptr", h, "UInt*", &pid)
    p := DllCall("OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", pid, "Ptr")
    if !p
        return 1
    ok := DllCall("advapi32\OpenProcessToken", "Ptr", p, "UInt", 8, "Ptr*", &t := 0)
    DllCall("CloseHandle", "Ptr", p)
    if !ok
        return 1
    DllCall("advapi32\GetTokenInformation", "Ptr", t, "Int", 20, "UInt*", &e := 0, "UInt", 4, "UInt*", &n := 0)
    DllCall("CloseHandle", "Ptr", t)
    return e ? 1 : 0
}
