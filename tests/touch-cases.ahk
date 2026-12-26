; In-memory native touch tests. No input is sent and no event hooks are installed.
; The runner supplies a visible app button and a non-app point on the same taskbar.
#Requires AutoHotkey v2
#SingleInstance Off
#NoTrayIcon
#Include lib\Version.ahk
#Include lib\Settings.ahk
#Include lib\Log.ahk
#Include lib\Engine.ahk
global S := SettingsDefaults(), passed := 0, failed := 0
S.Logging := false, S.PlainClick := true
EngineInit()
PM()
Critical
try Cases(Integer(A_Args[1]), Integer(A_Args[2]), Integer(A_Args[3]), Integer(A_Args[4]), Integer(A_Args[5]))
catch as e {
    FileAppend(e.Message " line " e.Line " " e.Extra " " e.Stack Chr(10), "*")
    ExitApp(1)
}
FileAppend("Passed " passed ", failed " failed Chr(10), "*")
ExitApp(failed ? 1 : 0)

Check(ok, label) {
    global passed, failed
    if ok
        passed++
    else
        failed++
    FileAppend((ok ? "PASS " : "FAIL ") label Chr(10), "*")
}

Cases(x, y, tx, ty, bar) {
    global TouchOn, EngineOn, TouchLastTap, TouchLastMouse, AppButtonAt
    TouchOn := EngineOn := true
    d := {down: false, tap: 0}, t := A_TickCount
    TouchDevices[1] := d
    target := MonAt(x, y)
    Check(!TouchPoint(d, x, y, 0, false, t), "stray release ignored")
    hw := DllCall("WindowFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr")
    top := WinCls(DllCall("GetAncestor", "ptr", hw, "uint", 2, "ptr"))
    if (top = "LockScreenBackstopFrame" || top = "LockScreenInputOcclusionFrame") {
        ; The lock screen must intercept the point. Exercise the button bounds and request
        ; independently with the taskbar handle from UI Automation, without sending input.
        TouchPoint(d, x, y, 0, true, t)
        Check(!d.tap && !TouchPoint(d, x, y, 0, false, t + 60), "lock screen cannot trigger a pull")
        Check(TouchButton(bar, x, y) && !TouchButton(bar, tx, ty), "app and tray bounds behind lock screen")
        tap := {x: x, y: y, root: bar, cls: WinCls(bar), bar: true, slop: 12, old: ClickOrigin()}
        Check(TouchArm(tap) && Armed.mon.h = target.h, "taskbar selects the correct display")
        Disarm()
        FileAppend("SKIP unlocked gesture and device tests (lock screen covers taskbar)" Chr(10), "*")
        return
    }
    if top != WinCls(bar)
        throw Error("The test button is covered by " top)
    Check(!TouchPoint(d, x, y, 0, true, t) && d.tap, "button press waits for release")
    if !d.tap
        return
    TouchDeviceChange(1, 1)
    Check(TouchDevices.Has(1) && TouchDevices[1].tap, "late device arrival preserves first contact")
    Check(!TouchPoint(d, x, y, 0, true, t + 5), "repeated contact does not trigger")
    Check(TouchAlsoMouse(x, y), "promoted mouse during touch ignored")
    tap := TouchPoint(d, x + 1, y + 1, 0, false, t + 40)
    Check(tap && TouchArm(tap) && Armed.mon.h = target.h && Armed.kind = "touch", "single tap selects the touched display")
    if !tap
        return
    Disarm()
    Check(TouchAlsoMouse(x, y), "promoted mouse after release ignored")
    Check(!TouchAlsoMouse(x + 200, y), "separate mouse click accepted")
    TouchLastTap := TouchLastMouse := 0
    Check(!TouchPoint(d, x, y, 0, false, t + 41), "one release per tap")
    AppButtonAt := (root, x, y) => (Sleep(150), TouchButton(root, x, y))
    Check(TouchArm(tap) && TouchAlsoMouse(x, y), "promoted mouse during a slow lookup of the button ignored")
    AppButtonAt := TouchButton
    Disarm()
    TouchLastTap := TouchLastMouse := 0
    TouchPoint(d, x, y, 1, true, t)
    TouchPoint(d, x + 150, y, 1, true, t + 60)
    Check(!TouchPoint(d, x, y, 1, false, t + 110), "swipe out and back ignored")
    TouchPoint(d, x, y, 1, true, t)
    Check(!TouchPoint(d, x, y, 1, false, t + 800), "long press ignored")
    TouchPoint(d, x, y, 1, true, t)
    Check(!TouchPoint(d, x, y, 2, false, t + 50), "different finger ignored")
    TouchPoint(d, tx, ty, 0, true, t)
    other := TouchPoint(d, tx, ty, 0, false, t + 75)
    Check(!(other && TouchArm(other)) && !Armed, "tray or Start ignored")
    Disarm()
    S.PlainScreens := ["excluded-display"]
    Check(!TouchArm(tap) && !Armed, "screen exclusion respected")
    S.PlainScreens := [target.name]
    Check(TouchArm(tap) && Armed.mon.h = target.h, "selected screen respected")
    Disarm()
    S.PlainClick := false
    Check(!TouchArm(tap), "plain clicks disabled")
    S.PlainClick := true
    TouchOn := false
    Check(!TouchArm(tap), "disabled listener ignores pending tap")
    TouchOn := true
    TouchDeviceChange(2, 1)
    Check(!TouchDevices.Has(1), "removed touchscreen discarded")
    TouchDevices[1] := 0
    TouchDeviceChange(1, 1)
    Check(!TouchDevices.Has(1), "retry a failed device lookup on arrival")
    TouchDevices[1] := d
    TouchArm(tap)
    TouchReset()
    Check(!Armed && !TouchDevices.Count && !TouchLastTap && !TouchLastMouse, "display reset clears old contacts and requests")
    TouchPoint(d, x, y, 1, true, 0xFFFFFFFA)
    Check(!!TouchPoint(d, x, y, 1, false, 15), "tick rollover")
    TestReports(x, y)
}

; Format reports with the connected virtual digitizer's descriptor. Never call SendInput or
; inject touches. These cases are available during a native touchscreen streaming session.
TestReports(x, y) {
    count := 0
    DllCall("GetPointerDevices", "uint*", &count, "ptr", 0)
    if count {
        size := A_PtrSize = 8 ? 1080 : 1064
        info := Buffer(count * size, 0)
        if DllCall("GetPointerDevices", "uint*", &count, "ptr", info)
            loop count {
                dev := NumGet(info, (A_Index - 1) * size + A_PtrSize, "ptr")
                if !(d := TouchOpen(dev))
                    continue
                sr := Buffer(16), ar := Buffer(16)
                if !DllCall("GetPointerDeviceRects", "ptr", dev, "ptr", ar, "ptr", sr)
                    continue
                px := x - NumGet(sr, 0, "int"), py := y - NumGet(sr, 4, "int")
                press := Report(d, px, py, true), lift := Report(d, px, py, false)
                multi := Report(d, px, py, true, 2)
                TouchReport(d, press.Ptr)
                TouchReport(d, press.Ptr)
                tap := TouchReport(d, lift.Ptr)
                Check(tap && tap.x = x && tap.y = y && TouchArm(tap) && Armed.mon.h = MonAt(x, y).h, "HID coordinates and monitor origin")
                Disarm()
                TouchReport(d, press.Ptr)
                TouchReport(d, multi.Ptr)
                TouchReport(d, press.Ptr)
                Check(!TouchReport(d, lift.Ptr) && !d.down, "multitouch cannot turn back into a tap")
                TouchReport(d, press.Ptr)
                Check(!!TouchReport(d, lift.Ptr), "tap following multitouch")
                return
            }
    }
    FileAppend("SKIP HID reports (no active virtual digitizer)" Chr(10), "*")
}

Report(d, x, y, pressed, count := 1) {
    b := Buffer(d.size, 0)
    NumPut("uchar", 1, b)
    for a in [[1, 1, 0x30, x], [1, 1, 0x31, y], [13, 1, 0x51, 0], [13, 0, 0x54, count]] {
        st := DllCall("hid\HidP_SetUsageValue", "int", 0, "ushort", a[1], "ushort", a[2], "ushort", a[3]
            , "uint", a[4], "ptr", d.pp, "ptr", b, "uint", d.size, "uint")
        if st != 0x110000
            throw Error(Format("HID usage error {:x}", st))
    }
    u := Buffer(6), NumPut("ushort", 0x47, "ushort", 0x42, "ushort", 0x32, u), n := pressed ? 3 : 1
    st := DllCall("hid\HidP_SetUsages", "int", 0, "ushort", 13, "ushort", 1, "ptr", u, "uint*", &n
        , "ptr", d.pp, "ptr", b, "uint", d.size, "uint")
    if st != 0x110000
        throw Error(Format("HID tip error {:x}", st))
    return b
}
