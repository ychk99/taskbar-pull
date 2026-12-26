; probe.ahk <out> <label> <x,y> [<x,y> ...]: what is at these points, for UI Automation, MSAA and WindowFromPoint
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
Cls(h) {
    b := Buffer(512, 0)
    DllCall("GetClassNameW", "ptr", h, "ptr", b, "int", 256)
    return StrGet(b, "UTF-16")
}
for a in A_Args {
    if (A_Index < 3)
        continue
    c := StrSplit(a, ","), x := Integer(c[1]), y := Integer(c[2]), pt := (y << 32) | (x & 0xFFFFFFFF)
    hw := DllCall("WindowFromPoint", "int64", pt, "ptr"), root := hw ? DllCall("GetAncestor", "ptr", hw, "uint", 2, "ptr") : 0
    Say(Format("({},{}) window [{}] root [{}]", x, y, Cls(hw), Cls(root)))
    t0 := A_TickCount, el := 0
    try {
        ComCall(7, uia, "int64", pt, "ptr*", &el)
        t1 := A_TickCount
        Say("   UIA " t1 - t0 " ms: " (el ? Desc(el) : "nothing"))
        w := 0
        ComCall(14, uia, "ptr*", &w)
        cur := el
        loop 5 {
            p := 0
            ComCall(3, w, "ptr", cur, "ptr*", &p)
            if !p
                break
            Say("      in " Desc(p))
            cur := p
        }
    } catch as e
        Say("   UIA failed after " A_TickCount - t0 " ms: " e.Message " " e.Extra)
    t0 := A_TickCount, acc := 0, v := Buffer(24, 0)
    hr := DllCall("oleacc\AccessibleObjectFromPoint", "int64", pt, "ptr*", &acc, "ptr", v, "int")
    if (hr = 0 && acc) {
        o := ComValue(9, acc), id := NumGet(v, 8, "int")
        nm := "?", role := "?"
        try nm := o.accName[id]
        try role := o.accRole[id]
        Say("   MSAA " A_TickCount - t0 " ms: name '" nm "' role " role " child " id)
    } else
        Say("   MSAA failed " Format("{:#x}", hr & 0xFFFFFFFF))
}
