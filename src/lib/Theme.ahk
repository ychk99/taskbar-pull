; Taskbar Pull - the look of its windows and the parts they are built from.
; Windows 11 style: light or dark like the Windows app mode, the Windows accent colour, Mica behind the
; title bar and the header (Windows 11), sharp text and shapes at any scaling (each window follows the
; DPI of its screen). Buttons, switches, check boxes, option buttons, tabs and the slider are standard
; Windows controls drawn here (NM_CUSTOMDRAW), so the keyboard, access keys and screen readers work as
; in any Windows dialog. Drawing uses GDI and GDI+ only.

global Th := 0                     ; current palette (ThemeLoad)
global UiCtl := Map()              ; hwnd -> description of each custom-drawn control
global UiFontCache := Map()        ; "dpi|px|kind" -> HFONT
global UiFace := 0                 ; font faces of this PC (UiFaces)
global GdipToken := 0
global UiNoMica := false           ; tests: solid header, because PrintWindow does not capture Mica
global UiMeasureDC := 0
; tests only (tests\ui-preview.ahk): how windows open, on which screen, at which DPI, and hidden from view
global UiShowHow := "", UiTestMon := 0, UiTestDpi := 0, UiTestCloak := false, UiDrawErr := "", UiCdStats := Map()

; ---------------------------------------------------------------- colours
IsDarkMode() {
    try return RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme") = 0
    return false
}
WinBuild() => Integer(StrSplit(A_OSVersion, ".")[3])
Mix(fg, bg, a) {
    out := 0
    for sh in [16, 8, 0]
        out |= Round(((fg >> sh) & 0xFF) * a + ((bg >> sh) & 0xFF) * (1 - a)) << sh
    return out
}
BGR(c) => ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF)
Hex6(c) => Format("{:06X}", c)

; Windows' palette for the accent colour: [Light3, Light2, Light1, Accent, Dark1, Dark2, Dark3]
AccentPalette() {
    pal := []
    try {
        hex := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent", "AccentPalette")
        loop 7
            pal.Push(Integer("0x" SubStr(hex, (A_Index - 1) * 8 + 1, 6)))
    }
    return pal.Length = 7 ? pal : [0x99EBFF, 0x60CDFF, 0x0093F9, 0x0078D4, 0x005FB8, 0x003D92, 0x001968]
}

; Colours of the Windows 11 light and dark themes, worked out over the two surfaces used here:
; "base" (the window) and "card" (the setting cards).
ThemeLoad(dark := "") {
    global Th
    if (dark = "")
        dark := IsDarkMode()
    p := AccentPalette()
    if dark
        Th := {dark: true, back: 0x202020, card: 0x2B2B2B, stroke: 0x1D1D1D, text: 0xFFFFFF, text2: 0xCFCFCF
            , accent: p[2], onAccent: 0x000000, link: p[1], focusOut: 0xFFFFFF, focusIn: 0x000000}
    else
        Th := {dark: false, back: 0xF3F3F3, card: 0xFBFBFB, stroke: 0xE5E5E5, text: 0x1A1A1A, text2: 0x5F5F5F
            , accent: p[5], onAccent: 0xFFFFFF, link: p[6], focusOut: 0x1A1A1A, focusIn: 0xFFFFFF}
    Th.text3 := dark ? Mix(0xFFFFFF, Th.card, 0.3628) : 0xA0A0A0
    Th.divider := dark ? Mix(0xFFFFFF, Th.card, 0.0837) : 0xEAEAEA
    Th.accentOff := dark ? Mix(0xFFFFFF, Th.back, 0.1581) : Mix(0, Th.back, 0.2169)
    return Th
}
SurfColor(surf) => surf = "card" ? Th.card : Th.back
; state: 0 rest, 1 pointer over, 2 pressed, 3 disabled
CtlFill(surf, state := 0) {
    bg := SurfColor(surf)
    if Th.dark
        return Mix(0xFFFFFF, bg, [0.0605, 0.0837, 0.0326, 0.0419][state + 1])
    return state = 0 ? Mix(0xFFFFFF, bg, 0.7) : Mix(0xF9F9F9, bg, state = 1 ? 0.5 : 0.3)
}
EdgeTop(surf) => Th.dark ? Mix(0xFFFFFF, SurfColor(surf), 0.093) : Mix(0, SurfColor(surf), 0.0578)
EdgeBottom(surf) => Th.dark ? Mix(0xFFFFFF, SurfColor(surf), 0.0698) : Mix(0, SurfColor(surf), 0.1628)
StrongColor(surf) => Th.dark ? Mix(0xFFFFFF, SurfColor(surf), 0.5442) : Mix(0, SurfColor(surf), 0.4458)
BoxFill(surf, state := 0) {
    bg := SurfColor(surf)
    if Th.dark
        return (state = 0 || state = 3) ? Mix(0, bg, 0.098) : Mix(0xFFFFFF, bg, state = 1 ? 0.0419 : 0.0698)
    return Mix(0, bg, [0.0241, 0.0578, 0.0927, 0.0241][state + 1])
}
AccentFill(surf, state := 0) => state = 3 ? Th.accentOff : state = 0 ? Th.accent : Mix(Th.accent, SurfColor(surf), state = 1 ? 0.9 : 0.8)
SubtleFill(surf, state) => state = 1 ? Mix(Th.dark ? 0xFFFFFF : 0, SurfColor(surf), Th.dark ? 0.0605 : 0.0373)
    : state = 2 ? Mix(Th.dark ? 0xFFFFFF : 0, SurfColor(surf), Th.dark ? 0.0419 : 0.0241) : SurfColor(surf)

; ---------------------------------------------------------------- fonts and text
; Segoe UI Variable on Windows 11, Segoe UI on Windows 10; icons from Segoe Fluent Icons / MDL2 Assets
UiFaces() {
    global UiFace
    if UiFace
        return UiFace
    var := FontExists("Segoe UI Variable Text")
    f := {text: var ? "Segoe UI Variable Text" : "Segoe UI", semi: "Segoe UI", semiW: 700, disp: "", icons: "Segoe MDL2 Assets"}
    for name in (var ? ["Segoe UI Variable Text Semibold", "Segoe UI Semibold"] : ["Segoe UI Semibold"])
        if FontExists(name) {
            f.semi := name, f.semiW := 600
            break
        }
    f.disp := f.semi
    if var
        for name in ["Segoe UI Variable Display Semib", "Segoe UI Variable Display Semibold"]
            if FontExists(name) {
                f.disp := name
                break
            }
    if FontExists("Segoe Fluent Icons")
        f.icons := "Segoe Fluent Icons"
    return UiFace := f
}
FontExists(name) {
    f := DllCall("CreateFontW", "int", -14, "int", 0, "int", 0, "int", 0, "int", 400, "uint", 0, "uint", 0, "uint", 0
        , "uint", 1, "uint", 0, "uint", 0, "uint", 0, "uint", 0, "str", name, "ptr")
    dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    old := DllCall("SelectObject", "ptr", dc, "ptr", f, "ptr")
    b := Buffer(160, 0)
    DllCall("GetTextFaceW", "ptr", dc, "int", 80, "ptr", b)
    DllCall("SelectObject", "ptr", dc, "ptr", old)
    DllCall("DeleteDC", "ptr", dc), DllCall("DeleteObject", "ptr", f)
    return StrGet(b, "UTF-16") = name
}
; kind: text, semi (semibold), disp (semibold display size), icons
UiFont(dpi, px, kind := "text") {
    key := dpi "|" px "|" kind
    if UiFontCache.Has(key)
        return UiFontCache[key]
    f := UiFaces()
    face := kind = "semi" ? f.semi : kind = "disp" ? f.disp : kind = "icons" ? f.icons : f.text
    wt := (kind = "semi" || kind = "disp") ? f.semiW : 400
    h := DllCall("CreateFontW", "int", -Round(px * dpi / 96), "int", 0, "int", 0, "int", 0, "int", wt, "uint", 0
        , "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", face, "ptr")
    return UiFontCache[key] := h
}
SetFontTo(ctl, font) => DllCall("SendMessageW", "ptr", ctl.Hwnd, "uint", 0x30, "ptr", font, "ptr", 1, "ptr")

; size {w, h} of text in a font: on one line (w = 0) or wrapped at width w
TextBox(text, font, w := 0, flags := 0) {
    global UiMeasureDC
    if !UiMeasureDC
        UiMeasureDC := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    if (text = "")
        text := " "
    rc := Buffer(16, 0)
    NumPut("int", w ? w : 0x7FFF, rc, 8)
    old := DllCall("SelectObject", "ptr", UiMeasureDC, "ptr", font, "ptr")
    DllCall("DrawTextW", "ptr", UiMeasureDC, "str", text, "int", -1, "ptr", rc, "uint", flags | 0x400 | (w ? 0x10 : 0x20))
    DllCall("SelectObject", "ptr", UiMeasureDC, "ptr", old)
    return {w: NumGet(rc, 8, "int"), h: NumGet(rc, 12, "int")}
}
DrawTxt(dc, text, font, color, l, t, r, b, flags := 0) {
    rc := Buffer(16)
    NumPut("int", l, "int", t, "int", r, "int", b, rc)
    old := DllCall("SelectObject", "ptr", dc, "ptr", font, "ptr")
    DllCall("SetBkMode", "ptr", dc, "int", 1)
    DllCall("SetTextColor", "ptr", dc, "uint", BGR(color))
    DllCall("DrawTextW", "ptr", dc, "str", text, "int", -1, "ptr", rc, "uint", flags)
    DllCall("SelectObject", "ptr", dc, "ptr", old)
}
NoAmp(text) => StrReplace(text, "&")

; ---------------------------------------------------------------- GDI+ shapes
GdipInit() {
    global GdipToken
    if GdipToken
        return
    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(24, 0), NumPut("uint", 1, si), tok := 0
    DllCall("gdiplus\GdiplusStartup", "ptr*", &tok, "ptr", si, "ptr", 0)
    GdipToken := tok
}
GBegin(dc) {
    g := 0
    DllCall("gdiplus\GdipCreateFromHDC", "ptr", dc, "ptr*", &g)
    GQuality(g)
    return g
}
GQuality(g) {
    DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)        ; anti-aliased
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 2)      ; pixel edges on whole coordinates
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7)    ; high-quality bicubic
}
GEnd(g) => DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
GBrush(color, a := 255) {
    br := 0
    DllCall("gdiplus\GdipCreateSolidFill", "uint", (a << 24) | color, "ptr*", &br)
    return br
}
GRect(g, color, x, y, w, h, a := 255) {
    if (w <= 0 || h <= 0)
        return
    br := GBrush(color, a)
    DllCall("gdiplus\GdipFillRectangle", "ptr", g, "ptr", br, "float", x, "float", y, "float", w, "float", h)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
}
GPathRR(p, x, y, w, h, r) {
    if (r < 0.5) {
        DllCall("gdiplus\GdipAddPathRectangle", "ptr", p, "float", x, "float", y, "float", w, "float", h)
        return
    }
    r := Min(r, w / 2, h / 2), d := r * 2
    DllCall("gdiplus\GdipStartPathFigure", "ptr", p)
    DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x, "float", y, "float", d, "float", d, "float", 180, "float", 90)
    DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x + w - d, "float", y, "float", d, "float", d, "float", 270, "float", 90)
    DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x + w - d, "float", y + h - d, "float", d, "float", d, "float", 0, "float", 90)
    DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", x, "float", y + h - d, "float", d, "float", d, "float", 90, "float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "ptr", p)
}
GRound(g, color, x, y, w, h, r, a := 255) {
    if (w <= 0 || h <= 0)
        return
    p := 0, br := GBrush(color, a)
    DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &p)
    GPathRR(p, x, y, w, h, r)
    DllCall("gdiplus\GdipFillPath", "ptr", g, "ptr", br, "ptr", p)
    DllCall("gdiplus\GdipDeletePath", "ptr", p)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
}
; rounded ring of thickness t (focus visual)
GRing(g, color, x, y, w, h, r, t) {
    if (w <= 2 * t || h <= 2 * t)
        return
    p := 0, br := GBrush(color)
    DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &p)
    GPathRR(p, x, y, w, h, r)
    GPathRR(p, x + t, y + t, w - 2 * t, h - 2 * t, Max(0, r - t))
    DllCall("gdiplus\GdipFillPath", "ptr", g, "ptr", br, "ptr", p)
    DllCall("gdiplus\GdipDeletePath", "ptr", p)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
}
; rounded rectangle with a border of thickness t
GFramed(g, edge, fill, x, y, w, h, r, t) {
    GRound(g, edge, x, y, w, h, r)
    GRound(g, fill, x + t, y + t, w - 2 * t, h - 2 * t, Max(0, r - t))
}
GEllipse(g, color, x, y, w, h) {
    if (w <= 0 || h <= 0)
        return
    br := GBrush(color)
    DllCall("gdiplus\GdipFillEllipse", "ptr", g, "ptr", br, "float", x, "float", y, "float", w, "float", h)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
}
; text drawn with GDI+ (used on the header, where the background may be see-through for Mica)
GText(g, text, hfont, color, x, y, w, h) {
    static dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    lf := Buffer(92, 0), f := 0, fmt := 0, fmt0 := 0
    DllCall("GetObjectW", "ptr", hfont, "int", 92, "ptr", lf)
    DllCall("gdiplus\GdipCreateFontFromLogfontW", "ptr", dc, "ptr", lf, "ptr*", &f)
    DllCall("gdiplus\GdipStringFormatGetGenericTypographic", "ptr*", &fmt0)
    DllCall("gdiplus\GdipCloneStringFormat", "ptr", fmt0, "ptr*", &fmt)
    DllCall("gdiplus\GdipSetStringFormatFlags", "ptr", fmt, "int", 0x1000 | 0x4000)    ; no wrap, no clip
    DllCall("gdiplus\GdipSetStringFormatTrimming", "ptr", fmt, "int", 5)              ; ellipsis at a word
    rc := Buffer(16)
    NumPut("float", x, "float", y, "float", w, "float", h, rc)
    br := GBrush(color)
    DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", 4)                    ; anti-aliased
    DllCall("gdiplus\GdipDrawString", "ptr", g, "wstr", text, "int", -1, "ptr", f, "ptr", rc, "ptr", fmt, "ptr", br)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
    DllCall("gdiplus\GdipDeleteStringFormat", "ptr", fmt)
    DllCall("gdiplus\GdipDeleteFont", "ptr", f)
}

; ---------------------------------------------------------------- icons and bitmaps
; the app icon at px x px (HICON, cached), for title bars and the taskbar
AppIcon(px) {
    static cache := Map()
    if !cache.Has(px)
        cache[px] := DllCall("LoadImageW", "ptr", 0, "str", IconFile(), "uint", 1, "int", px, "int", px, "uint", 0x10, "ptr")
    return cache[px]
}
; the app icon as a GDI+ bitmap with its transparency, from the nearest frame at least px wide
IconBitmap(px) {
    sz := 256
    for f in [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
        if (f >= px) {
            sz := f
            break
        }
    hi := DllCall("LoadImageW", "ptr", 0, "str", IconFile(), "uint", 1, "int", sz, "int", sz, "uint", 0x10, "ptr")
    if !hi
        return 0
    ii := Buffer(32, 0)
    DllCall("GetIconInfo", "ptr", hi, "ptr", ii)
    hm := NumGet(ii, 16, "ptr"), hc := NumGet(ii, 24, "ptr")
    bi := Buffer(40, 0)
    NumPut("uint", 40, "int", sz, "int", -sz, "ushort", 1, "ushort", 32, bi)
    bits := Buffer(sz * sz * 4, 0)
    dc := DllCall("GetDC", "ptr", 0, "ptr")
    DllCall("GetDIBits", "ptr", dc, "ptr", hc, "uint", 0, "uint", sz, "ptr", bits, "ptr", bi, "uint", 0)
    DllCall("ReleaseDC", "ptr", 0, "ptr", dc)
    bmp := 0, out := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", sz, "int", sz, "int", sz * 4, "int", 0x26200A, "ptr", bits, "ptr*", &bmp)
    DllCall("gdiplus\GdipCloneBitmapAreaI", "int", 0, "int", 0, "int", sz, "int", sz, "int", 0x26200A, "ptr", bmp, "ptr*", &out)
    DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
    DllCall("DeleteObject", "ptr", hm), DllCall("DeleteObject", "ptr", hc), DllCall("DestroyIcon", "ptr", hi)
    return out
}
DibSection(w, h, bpp) {
    bi := Buffer(40, 0), bits := 0
    NumPut("uint", 40, "int", w, "int", -h, "ushort", 1, "ushort", bpp, bi)
    return DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", &bits, "ptr", 0, "uint", 0, "ptr")
}

; ---------------------------------------------------------------- window helpers
; groups the window's taskbar button with the Start menu shortcut (same app ID), so it shows the app icon
SetWindowAppId(hwnd, id) {
    ps := 0
    if DllCall("shell32\SHGetPropertyStoreForWindow", "ptr", hwnd, "ptr", GuidBuf("{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}"), "ptr*", &ps) || !ps
        return
    try {
        key := Buffer(20, 0)
        DllCall("ole32\CLSIDFromString", "wstr", "{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}", "ptr", key)
        NumPut("uint", 5, key, 16)                       ; PKEY_AppUserModel_ID
        str := Buffer(StrPut(id, "UTF-16") * 2, 0)
        StrPut(id, str, "UTF-16")
        pv := Buffer(24, 0)
        NumPut("ushort", 31, pv, 0), NumPut("ptr", str.Ptr, pv, 8)     ; VT_LPWSTR
        ComCall(6, ps, "ptr", key, "ptr", pv)            ; IPropertyStore::SetValue
        ComCall(7, ps)                                   ; Commit
    }
    ObjRelease(ps)
}
; a description that screen readers read after the control's name
AccDescription(hwnd, text) {
    static svc := 0
    try {
        if !svc
            svc := ComObject("{b5f8350b-0548-48b1-a6ee-88bd00b4a5e7}", "{6e26e776-04f0-495d-80e4-3330352e3169}")
        ComCall(7, svc, "ptr", hwnd, "uint", 0xFFFFFFFC, "uint", 0, "ptr", GuidBuf("{4d48dfe4-bd3f-491f-a648-492d6f20c588}"), "wstr", text)
    }
}
; dark or light menus (the tray menu) like the Windows app mode
UiMenuTheme() {
    static ux := 0
    if (WinBuild() < 18362)
        return
    try {
        if !ux
            ux := DllCall("LoadLibrary", "str", "uxtheme", "ptr")
        if (fn := DllCall("GetProcAddress", "ptr", ux, "ptr", 135, "ptr"))         ; SetPreferredAppMode
            DllCall(fn, "int", 1)                                                  ; follow the app mode
        if (fn := DllCall("GetProcAddress", "ptr", ux, "ptr", 133, "ptr"))         ; AllowDarkModeForWindow
            DllCall(fn, "ptr", A_ScriptHwnd, "int", 1)
        if (fn := DllCall("GetProcAddress", "ptr", ux, "ptr", 104, "ptr"))         ; RefreshImmersiveColorPolicyState
            DllCall(fn)
        if (fn := DllCall("GetProcAddress", "ptr", ux, "ptr", 136, "ptr"))         ; FlushMenuThemes
            DllCall(fn)
    }
}

; ---------------------------------------------------------------- custom-drawn controls
UiInit() {
    static done := false
    global Th
    if done
        return
    done := true
    if !Th
        ThemeLoad()
    GdipInit()
    DllCall("uxtheme\BufferedPaintInit")
    OnMessage(0x4E, UiOnNotify, 20)       ; WM_NOTIFY: NM_CUSTOMDRAW
    OnMessage(0x2E0, UiOnDpi)             ; WM_DPICHANGED
    OnMessage(0x100, UiOnKey)             ; WM_KEYDOWN: Ctrl+Tab between pages
    OnMessage(0x106, UiOnSysChar)         ; WM_SYSCHAR: Alt+letter, only for controls that are shown
    OnMessage(0x1A, UiOnSetting)          ; WM_SETTINGCHANGE: light or dark mode
    OnMessage(0x320, UiOnSetting)         ; WM_DWMCOLORIZATIONCOLORCHANGED: accent colour
}

UiReg(ctl, kind, win, surf, desc := "") {
    UiCtl[ctl.Hwnd] := {kind: kind, win: win, surf: surf, desc: desc, ctl: ctl, inset: 0}
    if (desc != "")
        AccDescription(ctl.Hwnd, desc)
    return ctl
}
UiSetDesc(ctl, desc) {
    UiCtl[ctl.Hwnd].desc := desc
    AccDescription(ctl.Hwnd, desc)
    DllCall("InvalidateRect", "ptr", ctl.Hwnd, "ptr", 0, "int", 0)
}

UiOnNotify(wParam, lParam, msg, hwnd) {
    from := NumGet(lParam, 0, "ptr")
    if (NumGet(lParam, 16, "int") != -12 || !UiCtl.Has(from))
        return
    stage := NumGet(lParam, 24, "uint")
    UiCdStats[stage] := (UiCdStats.Has(stage) ? UiCdStats[stage] : 0) + 1
    if (stage != 3 && stage != 1)         ; the whole control is drawn at CDDS_PREERASE (buttons) or CDDS_PREPAINT
        return 0
    rc := Buffer(16, 0)
    DllCall("GetClientRect", "ptr", from, "ptr", rc)
    try UiDraw(UiCtl[from], from, NumGet(lParam, 32, "ptr"), NumGet(rc, 8, "int"), NumGet(rc, 12, "int"))
    catch as e {
        global UiDrawErr := e.Message " (line " e.Line ", " e.What ")"
        Log("error", "drawing a control: " UiDrawErr)
    }
    return 4                              ; CDRF_SKIPDEFAULT
}

UiDraw(c, hw, hdc, w, h) {
    if (w <= 0 || h <= 0)
        return
    dpi := c.win.dpi, k := dpi / 96
    Px(v) => Round(v * k)
    bt := Max(1, Floor(k))
    en := DllCall("IsWindowEnabled", "ptr", hw)
    bs := c.kind = "slider" ? 0 : DllCall("SendMessageW", "ptr", hw, "uint", 0xF2, "ptr", 0, "ptr", 0, "ptr")
    ui := DllCall("SendMessageW", "ptr", hw, "uint", 0x129, "ptr", 0, "ptr", 0, "ptr")
    foc := DllCall("GetFocus", "ptr") = hw && !(ui & 1)
    pre := (ui & 2) ? 0x100000 : 0                     ; hide access-key underlines until the keyboard is used
    st := !en ? 3 : (bs & 4) ? 2 : (bs & 0x200) ? 1 : 0
    on := (bs & 3) = 1
    bg := SurfColor(c.surf)
    fB := UiFont(dpi, 14), fS := UiFont(dpi, 12)
    txt := WinTitle(hw)
    tc := st = 3 ? Th.text3 : Th.text
    dc := 0
    hpb := 0
    rcb := Buffer(16, 0), NumPut("int", w, "int", h, rcb, 8)
    hpb := DllCall("uxtheme\BeginBufferedPaint", "ptr", hdc, "ptr", rcb, "int", 0, "ptr", 0, "ptr*", &dc, "ptr")
    if !hpb
        dc := hdc
    g := GBegin(dc)
    GRect(g, bg, 0, 0, w, h)
    texts := []
    switch c.kind {
    case "button", "accent":
        r := Px(4)
        if (c.kind = "accent") {
            fill := AccentFill(c.surf, st)
            et := Mix(0xFFFFFF, fill, 0.08), eb := Mix(0, fill, Th.dark ? 0.14 : 0.4)
            fc := st = 3 ? (Th.dark ? 0xA7A7A7 : 0xFFFFFF) : Th.onAccent
        } else {
            fill := CtlFill(c.surf, st), et := EdgeTop(c.surf), eb := EdgeBottom(c.surf)
            fc := st = 3 ? Th.text3 : st = 2 ? Th.text2 : Th.text
        }
        GRound(g, eb, 0, 0, w, h, r)
        GRound(g, et, 0, 0, w, h - bt, r)
        GRound(g, fill, bt, bt, w - 2 * bt, h - 2 * bt, r - bt)
        if foc
            GRing(g, Th.focusOut, 0, 0, w, h, r, Px(2)), GRing(g, Th.focusIn, Px(2), Px(2), w - Px(4), h - Px(4), Max(0, r - Px(2)), bt)
        texts.Push([txt, fB, fc, 0, 0, w, h, 0x25 | pre])
    case "link":
        if (st = 1 || st = 2)
            GRound(g, SubtleFill(c.surf, st), 0, 0, w, h, Px(4))
        if foc
            GRing(g, Th.focusOut, 0, 0, w, h, Px(4), Px(2))
        texts.Push([txt, fB, st = 3 ? Th.text3 : st = 2 ? Mix(Th.link, bg, 0.75) : Th.link, 0, 0, w, h, 0x25 | 0x800])
    case "nav":
        if (st = 1 || st = 2)
            GRound(g, SubtleFill(c.surf, st), 0, Px(2), w, h - Px(4), Px(4))
        if on
            GRound(g, AccentFill(c.surf, 0), (w - Px(16)) // 2, h - Px(3) - Px(4), Px(16), Px(3), Px(1.5))
        if foc
            GRing(g, Th.focusOut, 0, 0, w, h, Px(4), Px(2))
        texts.Push([txt, fB, st = 3 ? Th.text3 : (on || st) ? Th.text : Th.text2, 0, 0, w, h - Px(2), 0x25 | pre])
    case "toggle":
        pad := Px(16) - c.inset
        sw := Px(40), sh := Px(20), sx := w - pad - sw, sy := (h - sh) // 2
        if on
            GRound(g, AccentFill(c.surf, st), sx, sy, sw, sh, sh / 2)
        else
            GFramed(g, st = 3 ? Th.text3 : StrongColor(c.surf), BoxFill(c.surf, st), sx, sy, sw, sh, sh / 2, bt)
        kh := Px(st = 1 ? 14 : 12), kw := st = 2 ? Px(17) : kh
        kh := st = 2 ? Px(14) : kh
        cx := on ? sx + sw - sh / 2 : sx + sh / 2
        cx := on ? Min(cx, sx + sw - Px(4) - kw / 2) : Max(cx, sx + Px(4) + kw / 2)
        kc := on ? (st = 3 ? (Th.dark ? 0x7A7A7A : 0xFFFFFF) : Th.onAccent) : (st = 3 ? Th.text3 : Th.text2)
        GRound(g, kc, cx - kw / 2, sy + (sh - kh) / 2, kw, kh, kh / 2)
        lab := T(on ? "ui.on" : "ui.off")
        lw := Max(TextBox(T("ui.on"), fB).w, TextBox(T("ui.off"), fB).w)
        lx := sx - Px(12) - lw
        tw := lx - Px(12) - pad
        hT := TextBox(NoAmp(txt), fB, tw).h, dh := c.desc != "" ? TextBox(c.desc, fS, tw).h + Px(1) : 0
        ty := (h - hT - dh) // 2
        if foc
            GRing(g, Th.focusOut, 0, 0, w, h, Px(4), Px(2))
        texts.Push([txt, fB, tc, pad, ty, pad + tw, ty + hT, 0x10 | pre])
        if dh
            texts.Push([c.desc, fS, st = 3 ? Th.text3 : Th.text2, pad, ty + hT + Px(1), pad + tw, h, 0x10 | 0x800])
        texts.Push([lab, fB, tc, lx, 0, lx + lw, h, 0x26])
    case "check", "radio":
        bx := Px(20)
        inl := c.desc != "" && c.HasOwnProp("oneLine") && c.oneLine
        one := c.desc = "" || inl
        lineH := TextBox("Ag", fB).h
        hT := one ? TextBox(NoAmp(txt), fB, w - bx - Px(8)).h : lineH
        dh := one ? 0 : TextBox("Ag", fS).h
        ty := (h - hT - dh) // 2
        by := one ? (h - bx) // 2 : ty + (lineH - bx) // 2
        if (c.kind = "check") {
            if on
                GRound(g, AccentFill(c.surf, st), 0, by, bx, bx, Px(4))
            else
                GFramed(g, st = 3 ? Th.text3 : StrongColor(c.surf), BoxFill(c.surf, st), 0, by, bx, bx, Px(4), bt)
            if on
                texts.Push([Chr(0xE73E), UiFont(dpi, 12, "icons"), st = 3 ? (Th.dark ? 0x7A7A7A : 0xFFFFFF) : Th.onAccent
                    , 0, by, bx, by + bx, 0x25 | 0x800])
        } else {
            if on {
                GEllipse(g, AccentFill(c.surf, st), 0, by, bx, bx)
                d := Px(st = 1 ? 14 : st = 2 ? 10 : 12)
                GEllipse(g, st = 3 ? (Th.dark ? 0x7A7A7A : 0xFFFFFF) : Th.onAccent, (bx - d) / 2, by + (bx - d) / 2, d, d)
            } else {
                GEllipse(g, st = 3 ? Th.text3 : StrongColor(c.surf), 0, by, bx, bx)
                GEllipse(g, BoxFill(c.surf, st), bt, by + bt, bx - 2 * bt, bx - 2 * bt)
            }
        }
        if foc
            GRing(g, Th.focusOut, 0, 0, w, h, Px(4), Px(2))
        tx := bx + Px(8)
        texts.Push([txt, fB, tc, tx, ty, w - Px(4), ty + hT, (one ? 0x10 : 0x20 | 0x8000) | pre])
        if inl {
            dx2 := tx + TextBox(NoAmp(txt), fB).w + Px(16), sh2 := TextBox("Ag", fS).h
            texts.Push([c.desc, fS, st = 3 ? Th.text3 : Th.text2, dx2, (h - sh2) // 2 + Px(1), w - Px(4), (h - sh2) // 2 + Px(1) + sh2, 0x20 | 0x8000 | 0x800])
        }
        if !one
            texts.Push([c.desc, fS, st = 3 ? Th.text3 : Th.text2, tx, ty + hT, w - Px(4), ty + hT + dh, 0x20 | 0x8000 | 0x800])
    case "slider":
        lo := DllCall("SendMessageW", "ptr", hw, "uint", 0x401, "ptr", 0, "ptr", 0, "ptr")
        hi := DllCall("SendMessageW", "ptr", hw, "uint", 0x402, "ptr", 0, "ptr", 0, "ptr")
        pos := DllCall("SendMessageW", "ptr", hw, "uint", 0x400, "ptr", 0, "ptr", 0, "ptr")
        cr := Buffer(16, 0)
        DllCall("SendMessageW", "ptr", hw, "uint", 0x41A, "ptr", 0, "ptr", cr, "ptr")      ; TBM_GETCHANNELRECT
        x0 := NumGet(cr, 0, "int"), x1 := NumGet(cr, 8, "int")
        cx := hi > lo ? x0 + (x1 - x0) * (pos - lo) / (hi - lo) : x0
        tr := Px(4), cy := h / 2
        GRound(g, st = 3 ? Th.text3 : StrongColor(c.surf), x0, cy - tr / 2, x1 - x0, tr, tr / 2)
        GRound(g, AccentFill(c.surf, st = 3 ? 3 : 0), x0, cy - tr / 2, cx - x0, tr, tr / 2)
        dd := Px(20)
        GEllipse(g, EdgeBottom(c.surf), cx - dd / 2, cy - dd / 2, dd, dd)
        GEllipse(g, Th.dark ? 0x454545 : 0xFFFFFF, cx - dd / 2 + bt, cy - dd / 2 + bt, dd - 2 * bt, dd - 2 * bt)
        dot := Px(st = 1 ? 14 : st = 2 ? 10 : 12)
        GEllipse(g, AccentFill(c.surf, st), cx - dot / 2, cy - dot / 2, dot, dot)
        if (DllCall("GetFocus", "ptr") = hw && !(ui & 1))
            GRing(g, Th.focusOut, 0, 0, w, h, Px(4), Px(2))
    }
    GEnd(g)
    for it in texts
        DrawTxt(dc, it[1], it[2], it[3], it[4], it[5], it[6], it[7], it[8])
    if hpb
        DllCall("uxtheme\EndBufferedPaint", "ptr", hpb, "int", 1)
}

UiOnDpi(wParam, lParam, msg, hwnd) {
    if UiTestDpi
        return
    for w in UiWin.Open
        if (w.g.Hwnd = hwnd) {
            w.Layout(wParam & 0xFFFF)
            fs := w.FrameSize(w.dpi)
            w.FitTo(MonInfo(DllCall("MonitorFromRect", "ptr", lParam, "uint", 2, "ptr")), w.dpi, &fs)
            DllCall("SetWindowPos", "ptr", hwnd, "ptr", 0, "int", NumGet(lParam, 0, "int"), "int", NumGet(lParam, 4, "int")
                , "int", fs.w, "int", fs.h, "uint", 0x14)
            return 0
        }
}
; Ctrl+Tab, Ctrl+Shift+Tab, Ctrl+Page Down and Ctrl+Page Up switch pages
UiOnKey(wParam, lParam, msg, hwnd) {
    if !(wParam = 9 || wParam = 0x21 || wParam = 0x22) || DllCall("GetKeyState", "int", 0x11, "short") >= 0
        return
    root := DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
    for w in UiWin.Open
        if (w.g.Hwnd = root && w.navs.Length > 1) {
            n := w.navs.Length, back := wParam = 0x21 || (wParam = 9 && DllCall("GetKeyState", "int", 0x10, "short") < 0)
            w.ShowPage(Mod(w.page - 1 + (back ? n - 1 : 1), n) + 1)
            w.navs[w.page].Focus()
            return 0
        }
}
; Alt+letter goes to the shown control with that access key; the dialog manager would also match
; controls of hidden pages (a label there passes the key on to the next shown control, OK for example)
UiOnSysChar(wParam, lParam, msg, hwnd) {
    root := DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
    for w in UiWin.Open
        if (w.g.Hwnd = root)
            return w.AccessKey(Chr(wParam))
}
UiOnSetting(wParam, lParam, msg, hwnd) {
    if (msg = 0x1A && !(lParam && StrGet(lParam) = "ImmersiveColorSet"))
        return
    SetTimer(UiThemeChanged, -400)
}
UiThemeChanged() {
    was := Th.dark "|" Th.accent
    ThemeLoad()
    UiMenuTheme()
    if (Th.dark "|" Th.accent = was)
        return
    for w in UiWin.Open
        try w.Retheme()
}

; ---------------------------------------------------------------- windows
; A window with a header (icon and title, on Mica), optional tabs, pages of setting cards and a row of
; buttons at the bottom. Controls are created once; Layout() places them for a DPI, so a window is redone
; for each screen it is moved to.
class UiWin {
    static Open := []

    __New(title, widthDip) {
        PM()                    ; the window and its controls are per-monitor DPI aware
        UiInit()
        this.title := title, this.wDip := widthDip, this.dpi := 0, this.page := 1, this.cur := 1
        this.pages := [[]], this.navs := [], this.foot := [], this.texts := [], this.fields := [], this.members := []
        this.off := Map(), this.deco := Map(), this.card := 0, this.hbmHead := 0, this.hbmBody := 0
        this.head := title, this.sub := "", this.iconDip := 32, this.headDip := 56, this.titlePx := 20, this.mica := false, this.sq := 1
        this.clientW := 0, this.clientH := 0, this.headPx := 0, this.footTop := 0, this.shown := false
        g := Gui("-MinimizeBox -MaximizeBox -DPIScale +0x2000000", title)
        g.MarginX := 0, g.MarginY := 0, g.BackColor := Hex6(Th.back)
        this.g := g
        this.headPic := g.AddText("x0 y0 w1 h1 +0xE Background000000")
        this.bodyPic := g.AddText("x0 y0 w1 h1 +0xE +0x4000000 Background" Hex6(Th.back))
        if !IsPackaged()
            SetWindowAppId(g.Hwnd, "YsIdeas.TaskbarPull")
        UiWin.Open.Push(this)
    }

    Header(title, sub := "", iconDip := 32, headDip := 56) {
        this.head := title, this.sub := sub, this.iconDip := iconDip, this.headDip := headDip
    }

    ; ---- building: blocks go to the current page
    UsePage(n) {
        while (this.pages.Length < n)
            this.pages.Push([])
        this.cur := n
    }
    Add(b) {
        this.pages[this.cur].Push(b)
        return b
    }
    Own(ctl, page := -1) {
        this.members.Push({ctl: ctl, page: page = -1 ? this.cur : page})
        return ctl
    }
    Text(text, role := "body", surf := "base") {          ; role: body, small, heading, label
        col := role = "small" ? Th.text2 : Th.text
        c := this.g.AddText("x0 y0 w1 h1 c" Hex6(col) " Background" Hex6(SurfColor(surf)) (role = "label" ? "" : " +0x80"), text)
        this.texts.Push({ctl: c, role: role, surf: surf})
        return this.Own(c)
    }
    Nav(names) {
        for i, n in names {
            c := this.g.AddRadio("x0 y0 w1 h1" (i = 1 ? " Checked Group" : ""), n)
            UiReg(c, "nav", this, "base")
            c.OnEvent("Click", ((k, *) => this.ShowPage(k)).Bind(i))
            this.navs.Push(this.Own(c, 0))
        }
    }
    Heading(text) => this.Add({t: "heading", ctl: this.Text(text, "heading")})
    Para(text, role := "body") => this.Add({t: "text", ctl: this.Text(text, role), role: role})
    Gap(h) => this.Add({t: "gap", h: h})
    Button(text, opts := "") {
        c := this.Own(UiReg(this.g.AddButton("x0 y0 w1 h1 +0x20000 " opts, text), "button", this, "base"))
        this.Add({t: "button", ctl: c})
        return c
    }
    Link(text, opts := "") {
        c := this.Own(UiReg(this.g.AddButton("x0 y0 w1 h1 +0x20000 " opts, text), "link", this, "base"))
        this.Add({t: "link", ctl: c})
        return c
    }
    Field(label, caption, value, lines, opts := "") {
        lab := this.Text(label, "label")
        cap := caption != "" ? this.Text(caption, "small") : 0
        e := this.Own(this.g.AddEdit("x0 y0 w1 h1 +0x20000 -E0x200 -Wrap Multi c" Hex6(Th.text) " Background" Hex6(CtlFill("base")) " " opts, value))
        bar := this.Own(this.g.AddText("x0 y0 w1 h1 Hidden Background" Hex6(Th.accent)))
        this.off[bar.Hwnd] := true
        e.OnEvent("Focus", (*) => (this.off.Delete(bar.Hwnd), bar.Visible := true))
        e.OnEvent("LoseFocus", (*) => (this.off[bar.Hwnd] := true, bar.Visible := false))
        f := {t: "field", label: lab, caption: cap, edit: e, lines: lines, bar: bar}
        this.fields.Push(f)
        return this.Add(f)
    }
    CardBegin() => this.card := this.Add({t: "card", rows: []})
    CardEnd() => this.card := 0
    Row(r) => (this.card.rows.Push(r), r)
    ToggleRow(text, desc, on, opts := "") {
        c := this.Own(UiReg(this.g.AddCheckbox("x0 y0 w1 h1 +0x20000" (on ? " Checked " : " ") opts, text), "toggle", this, "card", desc))
        this.Row({t: "toggle", ctl: c})
        return c
    }
    RadioRow(text, on, indent := 0, opts := "", inline := false) {
        c := this.Own(UiReg(this.g.AddRadio("x0 y0 w1 h1" (on ? " Checked " : " ") opts, text), "radio", this, "card"))
        this.Row({t: "radio", ctl: c, indent: indent, inline: inline})
        return c
    }
    CheckGrid(n, indent := 0) {
        ctls := []
        loop n
            ctls.Push(this.Own(UiReg(this.g.AddCheckbox("x0 y0 w1 h1 +0x20000", ""), "check", this, "card")))
        this.Row({t: "grid", ctls: ctls, indent: indent})
        return ctls
    }
    TitleRow(title, desc := "") {
        r := {t: "title", title: this.Text(title, "label", "card"), desc: desc != "" ? this.Text(desc, "small", "card") : 0}
        return this.Row(r)
    }
    SliderRow(lo, hi, value, valueText, opts := "") {
        c := this.Own(UiReg(this.g.AddSlider("x0 y0 w1 h1 +0x20000 Range" lo "-" hi " NoTicks Line1 Page5 +0x40 " opts, value), "slider", this, "card"))
        lab := this.Text(valueText, "body", "card")
        UiCtl[c.Hwnd].label := lab
        this.Row({t: "slider", ctl: c, label: lab})
        return c
    }
    ButtonRow(text, indent := 0, opts := "") {
        c := this.Own(UiReg(this.g.AddButton("x0 y0 w1 h1 +0x20000 " opts, text), "button", this, "card"))
        this.Row({t: "button", ctl: c, indent: indent})
        return c
    }
    TextRow(text, indent := 0) {
        c := this.Text(text, "small", "card")
        this.Row({t: "text", ctl: c, indent: indent})
        return c
    }
    Divider() => this.Row({t: "divider"})
    FootButton(text, primary := false, opts := "") {
        c := this.g.AddButton("x0 y0 w1 h1 +0x20000" (primary ? " Default " : " ") opts, text)
        UiReg(c, primary ? "accent" : "button", this, "base")
        this.foot.Push(this.Own(c, 0))
        return c
    }

    ; ---- layout, in physical pixels for the window's DPI
    Layout(dpi) {
        this.dpi := dpi, k := dpi / 96, sq := this.sq
        Px(v) => Round(v * k)
        Gp(v) => Round(v * k * sq)              ; spaces between blocks, smaller when the window must fit a small screen
        g := this.g, hw := g.Hwnd
        DllCall("SendMessageW", "ptr", hw, "uint", 0xB, "ptr", 0, "ptr", 0)          ; WM_SETREDRAW off
        W := Px(this.wDip), M := Px(24), CW := W - 2 * M
        fB := UiFont(dpi, 14), fS := UiFont(dpi, 12), fH := UiFont(dpi, 14, "semi")
        lineB := TextBox("Ag", fB).h
        for it in this.texts
            SetFontTo(it.ctl, it.role = "small" ? fS : it.role = "heading" ? fH : fB)
        for f in this.fields {
            SetFontTo(f.edit, fB)
            DllCall("SendMessageW", "ptr", f.edit.Hwnd, "uint", 0xD3, "ptr", 3, "ptr", 0)   ; EM_SETMARGINS: none
        }
        for c in this.members
            if UiCtl.Has(c.ctl.Hwnd)
                SetFontTo(c.ctl, fB)
        headH := Px(this.headDip), y0 := headH
        if this.navs.Length {
            x := M - Px(12)
            for c in this.navs {
                nw := TextBox(NoAmp(c.Text), fB).w + Px(24)
                c.Move(x, y0 + Px(2), nw, Px(40))
                x += nw + Px(4)
            }
            y0 += Px(44)
        }
        maxH := 0, this.pageH := []
        this.deco := Map()
        for p, blocks in this.pages {
            deco := [], y := y0 + Gp(this.navs.Length ? 8 : 20), first := true
            for b in blocks {
                switch b.t {
                case "gap":
                    y += Px(b.h)
                case "heading":
                    if !first
                        y += Gp(12)
                    b.ctl.Move(M, y, CW, lineB)
                    y += lineB + Px(8)
                case "text":
                    hT := TextBox(b.ctl.Text, b.role = "small" ? fS : fB, CW).h
                    b.ctl.Move(M, y, CW, hT)
                    y += hT + Gp(16)
                case "card":
                    top := y
                    y := this.LayoutRows(b.rows, M, y, CW, deco, k)
                    deco.Push({t: "card", x: M, y: top, w: CW, h: y - top})
                    y += Gp(12)
                case "field":
                    b.label.Move(M, y, CW, lineB), y += lineB + Px(2)
                    if b.caption {
                        ch := TextBox(b.caption.Text, fS, CW).h
                        b.caption.Move(M, y, CW, ch), y += ch + Px(6)
                    }
                    fh := b.lines * lineB + Px(12)
                    deco.Push({t: "field", x: M, y: y, w: CW, h: fh})
                    b.edit.Move(M + Px(10), y + Px(6), CW - Px(12), fh - Px(12))
                    b.bar.Move(M + Px(1), y + fh - Px(2), CW - Px(2), Px(2))
                    y += fh + Gp(16)
                case "button":
                    bw := Max(Px(96), TextBox(NoAmp(b.ctl.Text), fB).w + Px(40))
                    b.ctl.Move(M, y, bw, Px(32)), y += Px(32) + Gp(16)
                case "link":
                    lw := TextBox(NoAmp(b.ctl.Text), fB).w + Px(16)
                    b.ctl.Move(M - Px(8), y, lw, Px(32)), y += Px(32) + Px(8)
                }
                first := false
            }
            this.deco[p] := deco, this.pageH.Push(Round((y - y0) / k))
            maxH := Max(maxH, y - y0)
        }
        footH := Px(60)
        this.footTop := y0 + maxH + Px(4)
        H := this.footTop + footH
        bw := Px(96)
        for c in this.foot
            bw := Max(bw, TextBox(NoAmp(c.Text), fB).w + Px(40))
        x := W - M - this.foot.Length * bw - (this.foot.Length - 1) * Px(8)
        for c in this.foot
            c.Move(x, this.footTop + (footH - Px(32)) // 2, bw, Px(32)), x += bw + Px(8)
        this.clientW := W, this.clientH := H, this.headPx := headH
        this.headPic.Move(0, 0, W, headH)
        this.bodyPic.Move(0, headH, W, H - headH)
        DllCall("SetWindowPos", "ptr", this.bodyPic.Hwnd, "ptr", 1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
        this.ApplyFrame()
        this.PaintHeader()
        this.PaintBody()
        this.Visibility()
        this.ApplyIcons()
        DllCall("SendMessageW", "ptr", hw, "uint", 0xB, "ptr", 1, "ptr", 0)           ; WM_SETREDRAW on
        DllCall("RedrawWindow", "ptr", hw, "ptr", 0, "ptr", 0, "uint", 0x485)          ; invalidate, erase, all children, frame
    }

    LayoutRows(rows, X, y, CW, deco, k) {
        Px(v) => Round(v * k)
        dpi := this.dpi, fB := UiFont(dpi, 14), fS := UiFont(dpi, 12)
        lineB := TextBox("Ag", fB).h, lineS := TextBox("Ag", fS).h
        bt := Max(1, Floor(k)), ins := Px(6), pad := Px(16), vp := Round(24 * k * Max(this.sq, 0.6))
        y += bt
        last := "", rx := 0, ry := 0
        for r in rows {
            if (r.t = "radio" && r.inline) {       ; option buttons side by side, on as many lines as needed
                rw := TextBox(NoAmp(r.ctl.Text), fB).w + Px(36)
                if (last != "iradio" || rx + rw > X + CW - pad) {
                    y += last = "iradio" ? 0 : Px(2)
                    ry := y, rx := X + pad - Px(4), y += Px(32)
                }
                r.ctl.Move(rx, ry, rw, Px(32)), rx += rw + Px(16)
                last := "iradio"
                continue
            }
            switch r.t {
            case "divider":
                deco.Push({t: "line", x: X + bt, y: y, w: CW - 2 * bt, h: bt})
                y += bt
            case "toggle":
                c := UiCtl[r.ctl.Hwnd], c.inset := ins
                lw := Max(TextBox(T("ui.on"), fB).w, TextBox(T("ui.off"), fB).w)
                tw := CW - 2 * pad - Px(40) - Px(12) - lw - Px(12)
                hT := TextBox(NoAmp(r.ctl.Text), fB, tw).h
                dh := c.desc != "" ? TextBox(c.desc, fS, tw).h + Px(1) : 0
                h := Max(Px(44), hT + dh + vp)
                r.ctl.Move(X + ins, y, CW - 2 * ins, h)
                y += h
            case "radio":
                if (last != "radio")
                    y += Px(2)
                r.ctl.Move(X + pad + Px(r.indent) - Px(4), y, CW - 2 * pad - Px(r.indent) + Px(4), Px(32))
                y += Px(32)
            case "grid":
                used := []
                for c in r.ctls
                    if !this.off.Has(c.Hwnd)
                        used.Push(c)
                gx := X + pad + Px(r.indent) - Px(4), gw := CW - 2 * pad - Px(r.indent) + Px(4)
                need := 0                       ; two columns only when every name and second line fits
                for c in used
                    need := Max(need, TextBox(NoAmp(c.Text), fB).w, TextBox(UiCtl[c.Hwnd].desc, fS).w)
                cols := used.Length >= 2 && need + Px(36) <= (gw - Px(12)) // 2 ? 2 : 1
                inl := cols = 1                 ; one column: name and second line side by side when they fit
                for c in used
                    inl := inl && TextBox(NoAmp(c.Text), fB).w + Px(16) + TextBox(UiCtl[c.Hwnd].desc, fS).w + Px(36) <= gw
                for c in used
                    UiCtl[c.Hwnd].oneLine := inl
                cellW := (gw - (cols - 1) * Px(12)) // cols, ih := inl ? Px(32) : lineB + lineS + Px(10)
                for i, c in used
                    c.Move(gx + Mod(i - 1, cols) * (cellW + Px(12)), y + ((i - 1) // cols) * ih, cellW, ih)
                y += Ceil(used.Length / cols) * ih
            case "title":
                y += Px(12)
                r.title.Move(X + pad, y, CW - 2 * pad, lineB), y += lineB
                if r.desc {
                    dh := TextBox(r.desc.Text, fS, CW - 2 * pad).h
                    r.desc.Move(X + pad, y + Px(1), CW - 2 * pad, dh), y += dh + Px(1)
                }
                y += Px(4)
            case "slider":
                sw := Min(Px(320), CW - 2 * pad - Px(140))
                DllCall("SendMessageW", "ptr", r.ctl.Hwnd, "uint", 0x41B, "ptr", Px(22), "ptr", 0)   ; TBM_SETTHUMBLENGTH
                r.ctl.Move(X + pad - Px(10), y + Px(2), sw + Px(20), Px(36))
                r.label.Move(X + pad + sw + Px(20), y + Px(2) + (Px(36) - lineB) // 2, CW - 2 * pad - sw - Px(20), lineB)
                y += Px(40)
            case "button":
                bw := Max(Px(96), TextBox(NoAmp(r.ctl.Text), fB).w + Px(40))
                r.ctl.Move(X + pad + Px(r.indent), y + Px(4), bw, Px(32))
                y += Px(40)
            case "text":
                hT := TextBox(r.ctl.Text, fS, CW - 2 * pad - Px(r.indent)).h
                r.ctl.Move(X + pad + Px(r.indent), y + Px(2), CW - 2 * pad - Px(r.indent), hT)
                y += hT + Px(6)
            }
            last := r.t
        }
        if (last != "toggle" && last != "divider" && last != "")
            y += Px(10)
        return y + bt
    }

    ; ---- painting: header (see-through for Mica) and the body behind the controls
    PaintHeader() {
        W := this.clientW, H := this.headPx, k := this.dpi / 96
        bmp := 0, g := 0, hbm := 0
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", W, "int", H, "int", 0, "int", 0xE200B, "ptr", 0, "ptr*", &bmp)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", bmp, "ptr*", &g)
        GQuality(g)
        if !this.mica
            GRect(g, Th.back, 0, 0, W, H)
        ip := Round(this.iconDip * k), ix := Round(24 * k), iy := (H - ip) // 2
        if (ib := IconBitmap(ip)) {
            DllCall("gdiplus\GdipDrawImageRectI", "ptr", g, "ptr", ib, "int", ix, "int", iy, "int", ip, "int", ip)
            DllCall("gdiplus\GdipDisposeImage", "ptr", ib)
        }
        fT := UiFont(this.dpi, this.titlePx, "disp"), fSub := UiFont(this.dpi, 14)
        tx := ix + ip + Round(14 * k), tw := W - tx - Round(24 * k)
        hT := TextBox(this.head, fT).h, sh := this.sub != "" ? TextBox(this.sub, fSub).h : 0
        ty := (H - hT - sh) // 2
        GText(g, this.head, fT, Th.text, tx, ty, tw, hT)
        if sh
            GText(g, this.sub, fSub, Th.text2, tx, ty + hT, tw, sh)
        GEnd(g)
        DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "ptr", bmp, "ptr*", &hbm, "uint", 0)
        DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
        this.SetPic(this.headPic, hbm, "hbmHead")
    }
    PaintBody() {
        W := this.clientW, H := this.clientH - this.headPx, k := this.dpi / 96, oy := -this.headPx
        bt := Max(1, Floor(k)), rc := Round(6 * k), rf := Round(4 * k)
        hbm := DibSection(W, H, 24)
        dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        old := DllCall("SelectObject", "ptr", dc, "ptr", hbm, "ptr")
        g := GBegin(dc)
        GRect(g, Th.back, 0, 0, W, H)
        if this.deco.Has(this.page)
            for d in this.deco[this.page] {
                switch d.t {
                case "card":
                    GFramed(g, Th.stroke, Th.card, d.x, d.y + oy, d.w, d.h, rc, bt)
                case "line":
                    GRect(g, Th.divider, d.x, d.y + oy, d.w, d.h)
                case "field":
                    GRound(g, StrongColor("base"), d.x, d.y + oy, d.w, d.h, rf)
                    GRound(g, EdgeTop("base"), d.x, d.y + oy, d.w, d.h - bt, rf)
                    GRound(g, CtlFill("base"), d.x + bt, d.y + oy + bt, d.w - 2 * bt, d.h - 2 * bt, Max(0, rf - bt))
                }
            }
        GRect(g, Th.stroke, 0, this.footTop + oy, W, bt)
        GEnd(g)
        DllCall("SelectObject", "ptr", dc, "ptr", old)
        DllCall("DeleteDC", "ptr", dc)
        this.SetPic(this.bodyPic, hbm, "hbmBody")
    }
    SetPic(pic, hbm, slot) {
        prev := DllCall("SendMessageW", "ptr", pic.Hwnd, "uint", 0x172, "ptr", 0, "ptr", hbm, "ptr")   ; STM_SETIMAGE
        if prev
            DllCall("DeleteObject", "ptr", prev)
        if (this.%slot% && this.%slot% != prev)
            DllCall("DeleteObject", "ptr", this.%slot%)
        this.%slot% := hbm
    }

    ShowPage(n) {
        this.page := n
        for i, c in this.navs
            c.Value := i = n
        this.Visibility()
        if this.dpi
            this.PaintBody()
        f := DllCall("GetFocus", "ptr")
        for m in this.members
            if (m.ctl.Hwnd = f && m.page != 0 && m.page != n)
                this.navs[n].Focus()
    }
    Visibility() {
        for m in this.members
            m.ctl.Visible := (m.page = 0 || m.page = this.page) && !this.off.Has(m.ctl.Hwnd)
    }
    MemberOn(m) => (m.page = 0 || m.page = this.page) && !this.off.Has(m.ctl.Hwnd) && DllCall("IsWindowEnabled", "ptr", m.ctl.Hwnd)
    ; Alt+letter: the first shown control with that access key; a label hands it to the control after it
    AccessKey(ch) {
        if !RegExMatch(ch, "^[\p{L}\d]$")
            return                              ; Alt+Space and others: Windows handles them
        for i, m in this.members {
            if (!this.MemberOn(m) || !RegExMatch(StrReplace(m.ctl.Text, "&&"), "&(.)", &a) || a[1] != ch)
                continue
            hw := m.ctl.Hwnd, cls := WinCls(hw)
            if (cls = "Static") {                 ; a label: the next shown control that takes the focus
                loop this.members.Length - i {
                    n := this.members[i + A_Index]
                    if (this.MemberOn(n) && RegExMatch(WinCls(n.ctl.Hwnd), "^(Button|Edit|msctls_trackbar32)$")) {
                        n.ctl.Focus()
                        break
                    }
                }
            } else if (cls = "Button") {
                if ((DllCall("GetWindowLongPtrW", "ptr", hw, "int", -16, "ptr") & 0xF) > 1)
                    m.ctl.Focus()                   ; check boxes and option buttons take the focus
                DllCall("SendMessageW", "ptr", hw, "uint", 0xF5, "ptr", 0, "ptr", 0)    ; BM_CLICK
            } else
                m.ctl.Focus()
            return 0
        }
        return 0                                ; no shown control has that key: nothing happens
    }
    ; hide or show a control of the current layout (for example a screen that is not used)
    SetOff(ctl, off) {
        if off
            this.off[ctl.Hwnd] := true
        else if this.off.Has(ctl.Hwnd)
            this.off.Delete(ctl.Hwnd)
    }

    ; dark title bar in dark mode; Mica behind the title bar and the header on Windows 11
    ApplyFrame() {
        h := this.g.Hwnd, b := WinBuild()
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", h, "uint", b >= 19041 ? 20 : 19, "int*", Th.dark ? 1 : 0, "uint", 4)
        this.mica := b >= 22000 && !UiNoMica
        if (b >= 22621)
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", h, "uint", 38, "int*", this.mica ? 2 : 1, "uint", 4)
        else if (b >= 22000)
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", h, "uint", 1029, "int*", this.mica ? 1 : 0, "uint", 4)
        if (b >= 22000 && !this.mica)
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", h, "uint", 35, "uint*", BGR(Th.back), "uint", 4)   ; caption colour
        m := Buffer(16, 0)
        if this.mica
            NumPut("int", this.headPx, m, 8)
        DllCall("dwmapi\DwmExtendFrameIntoClientArea", "ptr", h, "ptr", m)
    }
    ApplyIcons() {
        h := this.g.Hwnd
        DllCall("SendMessageW", "ptr", h, "uint", 0x80, "ptr", 0, "ptr", AppIcon(DllCall("GetSystemMetricsForDpi", "int", 49, "uint", this.dpi)))
        DllCall("SendMessageW", "ptr", h, "uint", 0x80, "ptr", 1, "ptr", AppIcon(DllCall("GetSystemMetricsForDpi", "int", 11, "uint", this.dpi)))
    }
    FrameSize(dpi) {
        rc := Buffer(16, 0)
        NumPut("int", this.clientW, "int", this.clientH, rc, 8)
        st := DllCall("GetWindowLongPtrW", "ptr", this.g.Hwnd, "int", -16, "ptr")
        ex := DllCall("GetWindowLongPtrW", "ptr", this.g.Hwnd, "int", -20, "ptr")
        DllCall("AdjustWindowRectExForDpi", "ptr", rc, "uint", st, "int", 0, "uint", ex, "uint", UiTestDpi && this.HasOwnProp("frameDpi") ? this.frameDpi : dpi)
        return {w: NumGet(rc, 8, "int") - NumGet(rc, 0, "int"), h: NumGet(rc, 12, "int") - NumGet(rc, 4, "int")}
    }

    ; Shows the window centred on a screen (by default the one with the mouse pointer), laid out for its DPI.
    ; how: "" activates it, "NA" shows it without activating it, "Hide" only lays it out.
    Open(how := "", mon := 0) {
        PM()
        how := how != "" ? how : UiShowHow
        mon := mon ? mon : UiTestMon
        if !mon {
            pt := Buffer(8, 0)
            DllCall("GetCursorPos", "ptr", pt)
            mon := DllCall("MonitorFromPoint", "int64", NumGet(pt, 0, "int64"), "uint", 2, "ptr")
        }
        dx := 96, dy := 96
        DllCall("shcore\GetDpiForMonitor", "ptr", mon, "int", 0, "uint*", &dx, "uint*", &dy)
        this.frameDpi := dx                     ; the title bar always follows the screen's own DPI
        if UiTestDpi
            dx := UiTestDpi
        this.Layout(dx)
        mi := MonInfo(mon), fs := this.FrameSize(dx)
        this.FitTo(mi, dx, &fs)
        x := mi.work.l + (mi.work.r - mi.work.l - fs.w) // 2, y := mi.work.t + Max(0, (mi.work.b - mi.work.t - fs.h) // 2)
        hw := this.g.Hwnd
        this.g.Show("Hide x" x " y" y " w" this.clientW " h" this.clientH)
        DllCall("SetWindowPos", "ptr", hw, "ptr", 0, "int", x, "int", y, "int", fs.w, "int", fs.h, "uint", 0x14)
        if UiTestCloak
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hw, "uint", 13, "int*", 1, "uint", 4)   ; DWMWA_CLOAK
        if (!UiTestDpi && (d := DllCall("GetDpiForWindow", "ptr", hw)) && d != this.dpi) {
            this.Layout(d), fs := this.FrameSize(d)
            DllCall("SetWindowPos", "ptr", hw, "ptr", 0, "int", 0, "int", 0, "int", fs.w, "int", fs.h, "uint", 0x16)
        }
        this.shown := true
        ; access-key underlines and focus rectangles appear once the keyboard is used, as in Windows dialogs
        DllCall("SendMessageW", "ptr", hw, "uint", 0x127, "ptr", (0x3 << 16) | 3, "ptr", 0)   ; WM_CHANGEUISTATE, UIS_INITIALIZE
        if (how = "Hide")
            return this
        if (how = "NA")
            DllCall("ShowWindow", "ptr", hw, "int", 4)
        else {
            DllCall("ShowWindow", "ptr", hw, "int", 5)
            try WinActivate("ahk_id " hw)
        }
        return this
    }
    ; closer spacing when the window is taller than the screen's work area (small screen, large scaling)
    FitTo(mi, dpi, &fs) {
        if (mi && fs.h > mi.work.b - mi.work.t && this.sq = 1) {
            this.sq := 0.5, this.Layout(dpi), fs := this.FrameSize(dpi)
        } else if (mi && this.sq < 1 && fs.h + Round(120 * dpi / 96) < mi.work.b - mi.work.t) {
            this.sq := 1, this.Layout(dpi), fs := this.FrameSize(dpi)
        }
    }
    ; brings an open window back to the front
    Front() {
        hw := this.g.Hwnd
        if DllCall("IsIconic", "ptr", hw)
            DllCall("ShowWindow", "ptr", hw, "int", 9)
        DllCall("ShowWindow", "ptr", hw, "int", 5)
        try WinActivate("ahk_id " hw)
    }

    ; light/dark mode or accent colour changed while the window is open
    Retheme() {
        this.g.BackColor := Hex6(Th.back)
        for it in this.texts
            it.ctl.Opt("Background" Hex6(SurfColor(it.surf))), it.ctl.SetFont("c" Hex6(it.role = "small" ? Th.text2 : Th.text))
        for f in this.fields
            f.edit.Opt("Background" Hex6(CtlFill("base"))), f.edit.SetFont("c" Hex6(Th.text)), f.bar.Opt("Background" Hex6(Th.accent))
        this.ThemeScrollbars()
        this.Layout(this.dpi)
    }
    ThemeScrollbars() {
        for f in this.fields
            DllCall("uxtheme\SetWindowTheme", "ptr", f.edit.Hwnd, "str", Th.dark ? "DarkMode_Explorer" : "Explorer", "ptr", 0)
    }

    Destroy() {
        for m in this.members
            if UiCtl.Has(m.ctl.Hwnd)
                UiCtl.Delete(m.ctl.Hwnd)
        for pic in [this.headPic, this.bodyPic] {
            prev := DllCall("SendMessageW", "ptr", pic.Hwnd, "uint", 0x172, "ptr", 0, "ptr", 0, "ptr")
            if prev
                DllCall("DeleteObject", "ptr", prev)
        }
        for slot in ["hbmHead", "hbmBody"]
            if this.%slot%
                DllCall("DeleteObject", "ptr", this.%slot%)
        this.hbmHead := this.hbmBody := 0
        for i, w in UiWin.Open
            if (w = this) {
                UiWin.Open.RemoveAt(i)
                break
            }
        try this.g.Destroy()
        this.members := [], this.pages := [], this.texts := [], this.fields := []
    }
}
