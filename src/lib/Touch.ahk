; Native Windows virtual touchscreens. Listen to digitizer reports alongside Explorer. Windows
; handles the original tap, drag or gesture. This code never forwards, injects or consumes input.
; In particular, mouse coordinates can point at an entirely different screen during a tap.
global TouchOn := false, TouchDevices := Map(), TouchLastMouse := 0, TouchLastTap := 0

TouchRegister(add) {
    ; Digitizers / Touch Screen only. RIDEV_INPUTSINK | RIDEV_DEVNOTIFY, or RIDEV_REMOVE.
    rid := Buffer(8 + A_PtrSize, 0)
    NumPut("ushort", 0x0D, "ushort", 4, "uint", add ? 0x2100 : 1, "ptr", add ? A_ScriptHwnd : 0, rid)
    return DllCall("RegisterRawInputDevices", "ptr", rid, "uint", 1, "uint", rid.Size)
}

TouchStart() {
    global TouchOn
    if TouchOn
        return
    if !TouchRegister(true) {
        Log("touch", "could not listen for touchscreen taps (Windows error " A_LastError ")")
        return
    }
    TouchOn := true
    OnMessage(0xFF, TouchRaw)                ; WM_INPUT
    OnMessage(0xFE, TouchDeviceChange)       ; WM_INPUT_DEVICE_CHANGE
    OnMessage(0x7E, TouchReset)              ; WM_DISPLAYCHANGE
    Log("touch", "listening for taps on virtual touchscreens")
}

TouchStop() {
    global TouchOn
    if !TouchOn
        return
    TouchOn := false
    TouchRegister(false)
    OnMessage(0xFF, TouchRaw, 0)
    OnMessage(0xFE, TouchDeviceChange, 0)
    OnMessage(0x7E, TouchReset, 0)
    TouchReset()
}

TouchReset(*) {
    global TouchLastTap, TouchLastMouse
    TouchDevices.Clear()
    TouchLastTap := TouchLastMouse := 0
    if IsObject(Armed) && Armed.kind = "touch"
        Disarm("touch input reset")
}

TouchDeviceChange(wp, device, *) {
    ; Windows can announce a new device between the first press and its release.
    ; Keep a working descriptor on arrival. Forget only removals and failed lookups.
    if TouchDevices.Has(device) && (wp = 2 || !TouchDevices[device])
        TouchDevices.Delete(device)
}

; Windows synthetic touch uses device-relative pixels, despite the larger logical range in
; its HID descriptor. Physical digitizers have their own calibration. Do not guess it.
TouchOpen(device) {
    n := 512, name := Buffer(n * 2, 0)
    if (DllCall("GetRawInputDeviceInfoW", "ptr", device, "uint", 0x20000007, "ptr", name, "uint*", &n, "int") < 0
        || !InStr(StrGet(name, "UTF-16"), "\Microsoft HID RID\000D_0004\"))
        return 0
    n := 0
    if (DllCall("GetRawInputDeviceInfoW", "ptr", device, "uint", 0x20000005, "ptr", 0, "uint*", &n, "int") < 0
        || !n || n > 1048576)
        return 0
    pp := Buffer(n), caps := Buffer(64, 0)
    if (DllCall("GetRawInputDeviceInfoW", "ptr", device, "uint", 0x20000005, "ptr", pp, "uint*", &n, "int") < 0
        || DllCall("hid\HidP_GetCaps", "ptr", pp, "ptr", caps, "uint") != 0x110000
        || NumGet(caps, 0, "ushort") != 4 || NumGet(caps, 2, "ushort") != 13)
        return 0
    return {device: device, pp: pp, size: NumGet(caps, 4, "ushort"), down: false, tap: 0}
}

TouchRaw(wp, lp, msg, hwnd) {
    if !TouchOn || hwnd != A_ScriptHwnd
        return
    Critical
    PM()
    static buf := Buffer(4096), hdr := 8 + 2 * A_PtrSize
    n := buf.Size
    got := DllCall("GetRawInputData", "ptr", lp, "uint", 0x10000003, "ptr", buf, "uint*", &n, "uint", hdr, "int")
    if (got < hdr + 8 || NumGet(buf, 0, "uint") != 2)
        return
    device := NumGet(buf, 8, "ptr")
    if !TouchDevices.Has(device)
        TouchDevices[device] := TouchOpen(device)
    d := TouchDevices[device]
    if !d
        return
    size := NumGet(buf, hdr, "uint"), count := NumGet(buf, hdr + 4, "uint")
    if (!size || size != d.size || count > (got - hdr - 8) // size)
        return
    ; A tap can generate many identical reports, especially when streaming.
    loop count {
        tap := TouchReport(d, buf.Ptr + hdr + 8 + (A_Index - 1) * size)
        if tap && TouchArm(tap) {
            TouchReconcile(tap.old)
            if TouchLastTap                  ; this can take a while too, see TouchArm
                TouchLastTap.at := A_TickCount
        }
    }
}

TouchValue(d, p, page, link, usage) {
    val := 0
    status := DllCall("hid\HidP_GetUsageValue", "int", 0, "ushort", page, "ushort", link, "ushort", usage
        , "uint*", &val, "ptr", d.pp, "ptr", p, "uint", d.size, "uint")
    return status = 0x110000 ? val : -1
}

TouchReport(d, p) {
    ; Read the tip switches for all contact collections. Contact Count includes fingers being
    ; lifted, so a last report with count 1 can mean either a press or a release.
    static usages := Buffer(128)
    n := usages.Size // 2, pressed := false
    if (DllCall("hid\HidP_GetUsages", "int", 0, "ushort", 13, "ushort", 0, "ptr", usages, "uint*", &n
        , "ptr", d.pp, "ptr", p, "uint", d.size, "uint") != 0x110000) {
        d.tap := 0
        return
    }
    loop n
        if (NumGet(usages, (A_Index - 1) * 2, "ushort") = 0x42)
            pressed := true
    if (TouchValue(d, p, 13, 0, 0x54) != 1) {
        d.tap := 0, d.down := pressed
        return
    }
    if d.down && !d.tap {                      ; off the taskbar or already rejected
        d.down := pressed
        return
    }
    x := TouchValue(d, p, 1, 1, 0x30), y := TouchValue(d, p, 1, 1, 0x31)
    id := TouchValue(d, p, 13, 1, 0x51)
    if (x < 0 || y < 0 || id < 0) {
        d.tap := 0, d.down := pressed
        return
    }
    if !d.down {
        if !pressed
            return
        physical := Buffer(16), display := Buffer(16)
        if !DllCall("GetPointerDeviceRects", "ptr", d.device, "ptr", physical, "ptr", display)
            return
        d.rect := RectAt(display, 0)
    }
    return TouchPoint(d, x + d.rect.l, y + d.rect.t, id, pressed, A_TickCount)
}

; Track a single tap until release. A swipe that returns to the start is still a swipe.
TouchPoint(d, x, y, id, pressed, now) {
    if !d.down {
        if !pressed
            return
        d.down := true, d.tap := 0
        root := RootAt(x, y), cls := WinCls(root)
        bar := IsBar(cls), thumb := IsThumbs(cls) && !IsSwitcher(root)
        if !(bar || thumb) {
            if (IsObject(Armed) && !KeepForPrompt(root, x, y, cls))
                Disarm("touch outside the taskbar and its thumbnails")
            return
        }
        if (!S.PlainClick || AltDown())
            return
        dpi := DllCall("GetDpiForWindow", "ptr", root, "uint")
        slop := Max(12, Round(12 * dpi / 96))
        if TouchNear(TouchLastMouse, x, y, now, 80)
            return
        d.tap := {id: id, x: x, y: y, root: root, cls: cls, bar: bar, at: now, slop: slop, old: ClickOrigin(cls)}
        return
    }
    d.down := pressed, tap := d.tap
    if (!tap || id != tap.id || !TouchNear(tap, x, y, now, 500)) {
        d.tap := 0
        return
    }
    if pressed
        return
    d.tap := 0
    return tap
}

TouchArm(tap) {
    global TouchLastTap
    if !TouchOn || !EngineOn || !S.PlainClick || WinCls(tap.root) != tap.cls
        return false
    if (tap.bar && !AppButtonAt(tap.root, tap.x, tap.y)) {
        if IsObject(Armed)
            Disarm("touch outside the app buttons")
        return false
    }
    mon := MonAt(tap.x, tap.y)
    if !PlainMatch(mon)
        return false
    Arm("touch", tap.x, tap.y, mon, tap.cls, tap.old)
    ; The mouse press that Windows 10 makes of the same finger can wait until this is done, and the first lookup of
    ; an app button takes a while: the time to tell them apart (TouchAlsoMouse) starts now, not with the tap.
    TouchLastTap := {at: A_TickCount, x: tap.x, y: tap.y, slop: tap.slop}
    return true
}

; A fast shell can finish before the raw release is dispatched. Reconcile with the
; original window once. Later notifications go through the ordinary mouse engine.
TouchReconcile(old) {
    if !IsObject(a := Armed) || a.done || a.kind != "touch"
        return
    fg := DllCall("GetForegroundWindow", "ptr")
    if (old.before && !old.beforeIconic && IsIconic(old.before))
        Toggled(a, old.before)
    else if (fg && fg != old.fg && fg != old.before)
        OnWinEvent(0, 3, fg, 0, 0, 0, 0)
}

TouchNear(a, x, y, now, ms) => a && ((now - a.at) & 0xFFFFFFFF) <= ms
    && (x - a.x) ** 2 + (y - a.y) ** 2 <= a.slop ** 2

; Some Windows components also synthesize a mouse press for the same finger.
TouchAlsoMouse(x, y) {
    global TouchLastMouse
    if !TouchOn
        return false
    now := A_TickCount
    if TouchNear(TouchLastTap, x, y, now, 100)
        return true
    for device, d in TouchDevices
        if (d && d.down && TouchNear(d.tap, x, y, now, 500))
            return true
    TouchLastMouse := {at: now, x: x, y: y, slop: 12}
    return false
}

; A direct hit test avoids waiting for unrelated buttons to finish updating while Explorer
; restores a window. Some taskbar versions expose only a container at the pointer position.
TouchClassAt(uia, x, y) {
    el := 0, name := 0
    try {
        ComCall(7, uia, "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr*", &el) ; ElementFromPoint
        if el {
            ComCall(30, el, "ptr*", &name)                                ; CurrentClassName
            return name ? StrGet(name, "UTF-16") : ""
        }
    } catch {
        ; The element may have been replaced between the hit test and the property read.
    } finally {
        if name
            DllCall("oleaut32\SysFreeString", "ptr", name)
        if el
            ObjRelease(el)
    }
    return ""
}

; When the point is ambiguous, ask Explorer for app button bounds without reading titles.
TouchButton(root, x, y) {
    static uia := 0, filter := 0, cache := 0
    list := 0, bar := 0, n := 0
    try {
        if !uia
            uia := ComObject("{FF48DBA4-60EF-4201-AA87-54103EEF594E}", "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}")
        cls := TouchClassAt(uia, x, y)
        if (cls = "Taskbar.TaskListButtonAutomationPeer")
            return true
        if (cls = "ToggleButton" || InStr(cls, "SystemTray.") = 1)
            return false
        if !filter {
            v := Buffer(24, 0), b := DllCall("oleaut32\SysAllocString", "wstr", "Taskbar.TaskListButtonAutomationPeer", "ptr")
            NumPut("ushort", 8, v), NumPut("ptr", b, v, 8) ; VT_BSTR
            try ComCall(23, uia, "int", 30012, "ptr", v, "ptr*", &filter) ; ClassName
            finally DllCall("oleaut32\SysFreeString", "ptr", b)
            ComCall(20, uia, "ptr*", &cache)
            ComCall(3, cache, "int", 30001)                ; BoundingRectangle
        }
        ComCall(6, uia, "ptr", root, "ptr*", &bar)
        ComCall(8, bar, "int", 4, "ptr", filter, "ptr", cache, "ptr*", &list) ; FindAllBuildCache
        ComCall(3, list, "int*", &n)
        rc := Buffer(16), el := 0
        loop n {
            ComCall(4, list, "int", A_Index - 1, "ptr*", &el)
            try {
                ComCall(75, el, "ptr", rc)
                if DllCall("PtInRect", "ptr", rc, "int64", (y << 32) | (x & 0xFFFFFFFF))
                    return true
            } finally ObjRelease(el)
        }
        if n
            return false
    } catch {
        ; Older versions of Explorer use a native task list.
    } finally {
        if list
            ObjRelease(list)
        if bar
            ObjRelease(bar)
    }
    try {
        child := ControlGetHwnd("MSTaskListWClass1", root)
        return DllCall("PtInRect", "ptr", RectBuf(WinRect(child)), "int64", (y << 32) | (x & 0xFFFFFFFF))
    }
    return false
}
