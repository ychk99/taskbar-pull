; scan.ahk <out> <label> row <x1> <x2> <y> <step>   what UI Automation finds along a row of points (each new element once)
; scan.ahk <out> <label> tree <x> <y>               all elements of the window at a point
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
out := A_Args[1], label := A_Args[2]
uia := ComObject("{FF48DBA4-60EF-4201-AA87-54103EEF594E}", "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}")
Say(t) => FileAppend(FormatTime(, "HH:mm:ss") "." Format("{:03}", A_MSec) " [" label "] " t "`n", out, "UTF-8")
Bstr(el, i) {
    p := 0
    try ComCall(i, el, "ptr*", &p)
    catch
        return "?"
    s := p ? StrGet(p, "UTF-16") : ""
    if p
        DllCall("oleaut32\SysFreeString", "ptr", p)
    return s
}
Desc(el) {
    t := 0, r := Buffer(16, 0)
    try ComCall(21, el, "int*", &t)
    try ComCall(43, el, "ptr", r)
    return Format("name '{}' class '{}' id '{}' type {} [{},{},{},{}]", Bstr(el, 23), Bstr(el, 30), Bstr(el, 29), t
        , NumGet(r, 0, "int"), NumGet(r, 4, "int"), NumGet(r, 8, "int"), NumGet(r, 12, "int"))
}
if (A_Args[3] = "row") {
    x := Integer(A_Args[4]), y := Integer(A_Args[6]), last := ""
    while (x <= Integer(A_Args[5])) {
        el := 0, d := "?"
        try {
            ComCall(7, uia, "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr*", &el)
            d := el ? Desc(el) : "nothing"
        } catch as e
            d := "failed " e.Message
        if el
            ObjRelease(el)
        if (d != last)
            Say(x "," y ": " d)
        last := d, x += Integer(A_Args[7])
    }
} else {
    x := Integer(A_Args[4]), y := Integer(A_Args[5])
    hw := DllCall("WindowFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr"), root := DllCall("GetAncestor", "ptr", hw, "uint", 2, "ptr")
    for how in [17, 18] {       ; raw view, control view
        el := 0, cond := 0, list := 0, n := 0
        try {
            ComCall(6, uia, "ptr", root, "ptr*", &el)
            ComCall(how, uia, "ptr*", &cond)
            t0 := A_TickCount
            ComCall(6, el, "int", 4, "ptr", cond, "ptr*", &list)
            ComCall(3, list, "int*", &n)
            Say((how = 17 ? "raw" : "control") " view: " n " elements, " A_TickCount - t0 " ms")
            loop n {
                it := 0
                ComCall(4, list, "int", A_Index - 1, "ptr*", &it)
                Say("      " Desc(it))
            }
        } catch as e
            Say("failed: " e.Message " " e.Extra)
    }
    w := WinGetControlsHwnd("ahk_id " root)
    for c in w
        Say("   child window [" WinGetClass("ahk_id " c) "]")
}
