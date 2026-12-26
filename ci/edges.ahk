; edges.ahk <out> <label> <x> <y>: how far the window at (x, y) reaches in each direction, by WindowFromPoint
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
out := A_Args[1], label := A_Args[2], x := Integer(A_Args[3]), y := Integer(A_Args[4])
Cls(h) {
    b := Buffer(512, 0)
    DllCall("GetClassNameW", "ptr", h, "ptr", b, "int", 256)
    return StrGet(b, "UTF-16")
}
Root(px, py) => (h := DllCall("WindowFromPoint", "int64", (py << 32) | (px & 0xFFFFFFFF), "ptr")) ? DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") : 0
r0 := Root(x, y), t0 := A_TickCount, t := "", d := Map()
for name, v in Map("left", [-1, 0], "up", [0, -1], "right", [1, 0], "down", [0, 1]) {
    n := 0
    while (n < 2000 && Root(x + v[1] * (n + 1), y + v[2] * (n + 1)) = r0)
        n++
    d[name] := n, t .= name " " n " (then [" Cls(Root(x + v[1] * (n + 1), y + v[2] * (n + 1))) "]) "
}
FileAppend(Format("[{}] ({},{}) [{}]: covers [{},{},{},{}] | {}| {} ms`n", label, x, y, Cls(r0), x - d["left"], y - d["up"], x + d["right"] + 1, y + d["down"] + 1, t, A_TickCount - t0), out, "UTF-8")
