; Taskbar Pull - tray icon, first-run window, settings window and About box.
; Their look (Windows 11 style, light and dark, per-monitor DPI) comes from Theme.ahk.

global SetGui := 0, FirstGui := 0, AboutGui := 0
global AssetDir := A_ScriptDir "\assets"
global ScreenSlots := 8         ; screens the "only on these screens" list can show

IconFile(off := false) => AssetDir "\TaskbarPull" (off ? "-off" : "") ".ico"

; ---------------------------------------------------------------- tray
TrayBuild() {
    UiInit()                    ; follows light/dark mode changes from now on
    UiMenuTheme()
    m := A_TrayMenu
    m.Delete()
    m.Add(T("tray.enabled"), (*) => ToggleEnabled())
    m.Add(T("tray.settings"), (*) => SettingsShow())
    m.Add(T("tray.logs"), (*) => OpenLogFolder())
    m.Add(T("tray.about"), (*) => AboutShow())
    m.Add()
    m.Add(T("tray.exit"), (*) => ExitApp())
    m.Default := T("tray.settings")
    m.ClickCount := 2
    TrayUpdate()
}

TrayUpdate() {
    if S.Enabled
        A_TrayMenu.Check(T("tray.enabled"))
    else
        A_TrayMenu.Uncheck(T("tray.enabled"))
    try TraySetIcon(IconFile(!S.Enabled), , true)
    tip := T("tip.off")
    if S.Enabled {
        parts := []
        if S.AltClick
            parts.Push(T("tip.alt"))
        if S.PlainClick
            parts.Push(PlainIsAll() ? T("tip.plain.all") : T("tip.plain.some", Join(S.PlainScreens)))
        if A_IsAdmin
            parts.Push(T("tip.admin"))
        tip := T("tip.on", Join(parts))
    }
    A_IconTip := SubStr(tip, 1, 127)
}

PlainIsAll() {
    for scr in S.PlainScreens
        if (scr = "*")
            return true
    return false
}

ToggleEnabled() {
    S.Enabled := !S.Enabled
    SettingsSave()
    if S.Enabled
        EngineStart()
    else
        EngineStop("disabled from the tray menu")
    Log("tray", S.Enabled ? "enabled from the tray menu" : "disabled from the tray menu")
    TrayUpdate()
    if SetGui
        try SetGui.g["Enabled"].Value := S.Enabled
}

OpenLogFolder() {
    LogWrite()
    try DirCreate(LogDir())
    Run('explorer.exe "' RealPath(LogDir()) '"')
}

; ---------------------------------------------------------------- screens in plain words
; label of a screen: its monitor name, or "Screen 2" when Windows gives none
ScreenLabel(m) => (m.name != "" && m.name != m.gdi) ? m.name : T("scr.n", RegExMatch(m.gdi, "\d+$", &d) ? d[0] : "?")

; where each screen sits, by GDI device name: "Main screen", "Left of the main screen", "Further left"...
ScreenPlaces(list) {
    out := Map(), byDir := Map()
    hp := DllCall("MonitorFromPoint", "int64", 0, "uint", 1, "ptr")
    prim := list.Length ? list[1] : 0
    for m in list
        if (m.h = hp)
            prim := m
    for m in list {
        if (m = prim) {
            out[m.gdi] := T("scr.main")
            continue
        }
        p := prim.rect, r := m.rect
        dx := r.r <= p.l ? -1 : r.l >= p.r ? 1 : 0
        dy := r.b <= p.t ? -1 : r.t >= p.b ? 1 : 0
        dir := dx < 0 ? "left" : dx > 0 ? "right" : dy < 0 ? "above" : dy > 0 ? "below"
            : (r.l + r.r < p.l + p.r ? "left" : "right")
        dist := dir = "left" ? p.l - r.r : dir = "right" ? r.l - p.r : dir = "above" ? p.t - r.b : r.t - p.b
        if !byDir.Has(dir)
            byDir[dir] := []
        arr := byDir[dir], i := arr.Length + 1
        while (i > 1 && arr[i - 1].d > dist)
            i--
        arr.InsertAt(i, {m: m, d: dist})
    }
    for dir, arr in byDir
        for i, e in arr
            out[e.m.gdi] := T(i = 1 ? "scr." dir : "scr." dir "2")
    return out
}

; fills the screen check boxes of window w: connected screens, then chosen ones not connected now
FillScreens(w, chosen) {
    slots := w.screens, names := [], list := ScreenList(), places := ScreenPlaces(list), i := 0
    for m in list {
        if (i >= slots.Length)
            break
        on := false
        for c in chosen
            if (c = m.name || c = m.hwid)
                on := true
        c := slots[++i]
        c.Text := ScreenLabel(m), c.Value := on
        UiSetDesc(c, places[m.gdi] " · " T("scr.scale", m.scale))
        names.Push(m.name)
        w.SetOff(c, false)
    }
    for c in chosen {
        if (c = "*" || i >= slots.Length)
            continue
        found := false
        for m in list
            if (c = m.name || c = m.hwid)
                found := true
        if found
            continue
        sl := slots[++i]
        sl.Text := c, sl.Value := 1
        UiSetDesc(sl, T("scr.off"))
        names.Push(c)
        w.SetOff(sl, false)
    }
    while (i < slots.Length)
        w.SetOff(slots[++i], true)
    w.screenNames := names
}

; names of the ticked screens
CheckedScreens(w) {
    out := []
    for i, c in w.screens
        if (i <= w.screenNames.Length && c.Value)
            out.Push(w.screenNames[i])
    return out
}

OnDisplayChange(*) {
    SetTimer(RefreshScreenLists, -1500)     ; let Windows finish setting up the new screen layout
}
RefreshScreenLists() {
    Log("screens", "screens changed: " ScreensDesc())
    for w in [FirstGui, SetGui]
        if w
            try {
                FillScreens(w, CheckedScreens(w))
                SyncPlainControls(w)
                w.Layout(w.dpi)
                fs := w.FrameSize(w.dpi)
                DllCall("SetWindowPos", "ptr", w.g.Hwnd, "ptr", 0, "int", 0, "int", 0, "int", fs.w, "int", fs.h, "uint", 0x16)
            }
}

; ---------------------------------------------------------------- shared pieces
SyncPlainControls(w) {
    g := w.g, on := g["Plain"].Value
    g["PlainAll"].Enabled := on, g["PlainSome"].Enabled := on
    some := on && g["PlainSome"].Value
    for c in w.screens
        c.Enabled := some
}

; card with Alt+click, plain click (all screens or chosen screens)
AddClickOptions(w, st) {
    all := false
    for v in st.PlainScreens
        if (v = "*")
            all := true
    w.CardBegin()
    w.ToggleRow(T("opt.alt"), T("opt.alt.d"), st.AltClick, "vAlt")
    w.Divider()
    w.ToggleRow(T("opt.plain"), T("opt.plain.d"), st.PlainClick, "vPlain").OnEvent("Click", (*) => SyncPlainControls(w))
    w.RadioRow(T("opt.all"), all, 0, "vPlainAll Group").OnEvent("Click", (*) => SyncPlainControls(w))
    w.RadioRow(T("opt.chosen"), !all, 0, "vPlainSome").OnEvent("Click", (*) => SyncPlainControls(w))
    w.screens := w.CheckGrid(ScreenSlots, 28)
    w.CardEnd()
    chosen := []
    for v in st.PlainScreens
        if (v != "*")
            chosen.Push(v)
    FillScreens(w, chosen)
    SyncPlainControls(w)
}

ReadClickOptions(w, st) {
    g := w.g
    st.AltClick := g["Alt"].Value
    st.PlainClick := g["Plain"].Value
    st.PlainScreens := g["PlainAll"].Value ? ["*"] : CheckedScreens(w)
}

; ---------------------------------------------------------------- first run
; Shows the welcome window. Nothing is changed (no hook, no settings file, no startup entry)
; until the user selects Start. onStart is called after the settings are saved.
FirstRunShow(onStart, onCancel) {
    global FirstGui
    w := UiWin(T("fr.title"), 620)
    FirstGui := w
    w.Header(T("fr.title"))
    w.Para(T("fr.intro"))
    w.Heading(T("fr.choose"))
    AddClickOptions(w, S)
    ; installed by the installer without its "start with Windows" choice: start unticked
    installedNoRun := FileExist(A_ScriptDir "\unins000.exe") && RunEntryGet() = ""
    w.CardBegin()
    w.ToggleRow(T("opt.startup"), T("opt.startup.d"), !installedNoRun, "vStartup")
    w.CardEnd()
    w.Para(T("fr.note"), "small")
    w.FootButton(T("fr.start"), true, "vStart").OnEvent("Click", Confirm)
    w.FootButton(T("fr.cancel")).OnEvent("Click", Cancel)
    w.g.OnEvent("Close", Cancel)
    w.g.OnEvent("Escape", Cancel)
    w.Open()
    Log("firstrun", "first-run dialog shown (" LangCode() ")")

    Confirm(*) {
        global FirstGui
        ReadClickOptions(w, S)
        S.StartWithWindows := w.g["Startup"].Value
        S.Enabled := true
        w.Destroy(), FirstGui := 0
        SettingsSave()
        Log("firstrun", Format("confirmed: Alt+click {}, plain click {}, start with Windows {}"
            , S.AltClick ? "on" : "off", S.PlainClick ? PlainDesc() : "off", S.StartWithWindows ? "on" : "off"))
        if (err := StartupApply()) != ""
            MsgBox(err, "Taskbar Pull", "Icon!")
        onStart()
    }
    Cancel(*) {
        global FirstGui
        w.Destroy(), FirstGui := 0
        onCancel()
    }
}

; ---------------------------------------------------------------- settings
SettingsShow(page := 1) {
    global SetGui
    if SetGui {
        SetGui.Front()
        return
    }
    pk := IsPackaged()
    w := UiWin(T("set.title"), 680)
    SetGui := w
    w.Header(T("set.head"))
    w.Nav(StrSplit(T("set.tabs"), "|"))

    ; -- General
    w.UsePage(1)
    w.CardBegin()
    w.ToggleRow(T("opt.enabled"), T("opt.enabled.d"), S.Enabled, "vEnabled")
    w.Divider()
    if pk {
        st := StoreStartupState()
        w.ToggleRow(T("opt.startup"), T("set.startup.store"), st = 2 || st = 4, "vStartup")
        w.ButtonRow(T("set.startup.open")).OnEvent("Click", (*) => Run("ms-settings:startupapps"))
    } else
        w.ToggleRow(T("opt.startup"), T("opt.startup.d"), S.StartWithWindows || S.AdminMode, "vStartup")
    w.CardEnd()
    w.Heading(T("set.clicks"))
    AddClickOptions(w, S)

    ; -- Game guard
    w.UsePage(2)
    w.Para(T("set.guard.intro"))
    w.Para(T("set.guard.why"), "small")
    w.Field(T("set.guard.exes"), T("set.guard.exes.d"), Join(S.GameExes, "`r`n"), 3, "vGameExes")
    w.Field(T("set.guard.paths"), T("set.guard.paths.d"), Join(S.GamePaths, "`r`n"), 6, "vGamePaths")
    w.Button(T("set.guard.reset")).OnEvent("Click", ResetGuard)

    ; -- Advanced
    w.UsePage(3)
    w.CardBegin()
    w.TitleRow(T("opt.lang"), T("opt.lang.d"))
    w.RadioRow(T("opt.lang.auto"), S.Language != "en" && S.Language != "fr", 0, "vLangAuto Group", true)
    w.RadioRow("English", S.Language = "en", 0, "vLangEn", true)
    w.RadioRow("Français", S.Language = "fr", 0, "vLangFr", true)
    w.CardEnd()
    w.CardBegin()
    w.TitleRow(T("opt.arm"), T("opt.arm.d"))
    sec := Round(S.ArmMs / 1000)
    w.SliderRow(2, 30, sec, T("opt.seconds", sec), "vArm").OnEvent("Change", (c, *) => UiCtl[c.Hwnd].label.Text := T("opt.seconds", c.Value))
    w.CardEnd()
    w.CardBegin()
    w.ToggleRow(T("opt.logging"), T("opt.logging.d", S.LogKeepDays), S.Logging, "vLogging")
    w.ButtonRow(T("set.logs")).OnEvent("Click", (*) => OpenLogFolder())
    w.CardEnd()
    w.CardBegin()
    if !pk
        w.ToggleRow(T("set.admin"), T("set.admin.d"), S.AdminMode, "vAdmin").OnEvent("Click", (*) => SyncAdmin(w))
    else
        w.TitleRow(NoAmp(T("set.admin")), T("set.admin.store"))
    w.CardEnd()

    w.FootButton(T("set.ok"), true, "vOk").OnEvent("Click", (*) => Apply(true))
    w.FootButton(T("set.cancel")).OnEvent("Click", Close)
    w.FootButton(T("set.apply"), false, "vApply").OnEvent("Click", (*) => Apply(false))
    w.g.OnEvent("Close", Close)
    w.g.OnEvent("Escape", Close)
    if !pk
        SyncAdmin(w)
    w.ThemeScrollbars()
    w.ShowPage(page)
    w.Open()

    ResetGuard(*) {
        w.g["GameExes"].Value := Join(DefaultGameExes, "`r`n")
        w.g["GamePaths"].Value := Join(DefaultGamePaths, "`r`n")
    }
    Close(*) {
        global SetGui
        w.Destroy(), SetGui := 0
    }
    Apply(close) {
        global SetGui
        g := w.g
        oldLang := LangCode(), wasOn := S.Enabled
        S.Enabled := g["Enabled"].Value
        ReadClickOptions(w, S)
        S.StartWithWindows := g["Startup"].Value
        S.Language := g["LangEn"].Value ? "en" : g["LangFr"].Value ? "fr" : "auto"
        S.GameExes := SplitList(g["GameExes"].Value)
        S.GamePaths := SplitList(g["GamePaths"].Value)
        S.ArmMs := Clamp(Number0(g["Arm"].Value), 2, 30) * 1000
        S.Logging := g["Logging"].Value
        if !pk
            S.AdminMode := g["Admin"].Value
        SettingsSave()
        err := StartupApply()      ; may show a UAC prompt for admin mode
        SettingsSave()             ; StartupApply may have reverted admin mode
        Log("settings", Format("saved: enabled {}, Alt+click {}, plain click {}, start with Windows {}, admin mode {}, language {}, logging {}, arm {} s"
            , S.Enabled, S.AltClick, S.PlainClick ? PlainDesc() : "off", S.StartWithWindows, S.AdminMode, S.Language, S.Logging, S.ArmMs // 1000))
        EngineStop("settings changed")
        if S.Enabled
            EngineStart()
        if !pk
            try g["Admin"].Value := S.AdminMode, SyncAdmin(w)
        if (oldLang != LangCode())
            TrayBuild()
        else
            TrayUpdate()
        if (err != "")
            MsgBox(err, "Taskbar Pull", "Icon! Owner" g.Hwnd)
        ; admin mode just switched on from a normal instance: hand over to the elevated one
        if (!pk && S.AdminMode && !A_IsAdmin && err = "")
            SetTimer(HandOverToAdminTask, -200)
        if (close || oldLang != LangCode()) {
            p := w.page
            w.Destroy(), SetGui := 0
            if !close
                SettingsShow(p)
        }
    }
}

; in admin mode the task starts the app with Windows, so "start with Windows" is implied
SyncAdmin(w) {
    g := w.g, adm := g["Admin"].Value
    if adm
        g["Startup"].Value := 1
    g["Startup"].Enabled := !adm
    UiSetDesc(g["Startup"], T(adm ? "opt.startup.admin" : "opt.startup.d"))
}

; ---------------------------------------------------------------- about
AboutShow() {
    global AboutGui
    if AboutGui {
        AboutGui.Front()
        return
    }
    w := UiWin(T("about.title"), 460)
    AboutGui := w
    w.Header("Taskbar Pull", T("about.version", AppVersion) (IsPackaged() ? T("about.store") : ""), 48, 96)
    w.Para(T("about.desc"))
    w.Para(T("about.licence"), "small")
    w.Link(RegExReplace(ProjectUrl, "^https?://")).OnEvent("Click", (*) => Run(ProjectUrl))
    w.FootButton(T("about.ok"), true).OnEvent("Click", AboutClose)
    w.g.OnEvent("Close", AboutClose)
    w.g.OnEvent("Escape", AboutClose)
    w.Open()
}
AboutClose(*) {
    global AboutGui
    if AboutGui
        AboutGui.Destroy()
    AboutGui := 0
}
