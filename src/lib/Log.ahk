; Taskbar Pull - log: one file per day in %LOCALAPPDATA%\Taskbar Pull\logs
; (taskbar-pull-YYYY-MM-DD.log). A day's file that passes 5 MB is renamed to .log.1;
; files older than LogKeepDays (14 by default) are removed at start and at each new day.
; Lines are kept in memory and written together in a quiet moment: on a PC whose disk is busy a write can take
; seconds, during which a window would wait to be moved and the next click would be missed.

global LogMaxBytes := 5 * 1024 * 1024, LogDay := ""
global LogText := "", LogFirst := 0             ; the lines not written yet, and when the first of them came

LogPath(day := "") => LogDir() "\taskbar-pull-" (day != "" ? day : FormatTime(, "yyyy-MM-dd")) ".log"

Log(kind, msg) {
    global LogText, LogFirst
    if (!IsObject(S) || !S.HasOwnProp("Logging") || !S.Logging)
        return
    LogText .= FormatTime(, "yyyy-MM-dd HH:mm:ss") "." A_MSec " [" kind "] " msg "`n"
    if !LogFirst {
        LogFirst := A_TickCount
        SetTimer(LogTick, 1000)
    }
}

; A quiet moment: no key, click or mouse move for 3 s, and neither a taskbar with its thumbnails nor another part of the
; Windows shell in front. Lines wait 30 s at most, or until the request that is open then has ended.
LogTick() {
    if IsObject(Armed)
        return
    quiet := A_TimeIdle >= 3000 && !IsShellUi(DllCall("GetForegroundWindow", "ptr"))
    if (quiet || A_TickCount - LogFirst >= 30000)
        LogWrite()
}

LogWrite() {
    global LogText, LogFirst, LogDay
    SetTimer(LogTick, 0)
    text := LogText, LogText := "", LogFirst := 0
    if (text = "")
        return
    try {
        day := SubStr(text, 1, 10)              ; the day of the first line
        if (day != LogDay) {
            LogDay := day
            DirCreate(LogDir())
            LogPrune()
        }
        f := LogPath(day)
        if (FileExist(f) && FileGetSize(f) > LogMaxBytes)
            FileMove(f, f ".1", 1)
        FileAppend(text, f, "UTF-8")
    }
}

LogPrune() {
    keep := S.HasOwnProp("LogKeepDays") ? S.LogKeepDays : 14
    cutoff := DateAdd(A_Now, -keep, "Days")
    loop files LogDir() "\taskbar-pull-*.log*" {
        if RegExMatch(A_LoopFileName, "^taskbar-pull-(\d{4})-(\d{2})-(\d{2})\.log", &m)
            && (m[1] m[2] m[3] "000000") < SubStr(cutoff, 1, 8) "000000"
            try FileDelete(A_LoopFileFullPath)
    }
}

LogError(e, mode) {
    Log("error", Format("{}: {} (line {}, {}) [{}]", Type(e), e.Message, e.Line, e.What, mode))
    return 1      ; never show AutoHotkey's error dialog
}
