#Requires AutoHotkey v2.0
#SingleInstance Force

#Include %A_LineFile%/../../lib/Roblox.ahk
#Include %A_LineFile%/../../lib/ImageSearch/ImageSearch.ahk

SetWorkingDir(A_ScriptDir "\..\")
SetTitleMatchMode(1)
CoordMode("Mouse", "Client")

global isRunning := false
global skippedWaves := 0
global resumeTimerFn := () => (isRunning ? SetTimer(CheckSkipWave, 200) : "")

global aGui := Gui("+LastFound +Border +ToolWindow +AlwaysOnTop", "auto_skip.ahk")

aGui.SetFont("s9", "Segoe UI")
global text := aGui.Add("Text", "x10 y10 w180 h50 BackgroundTrans", "The tool for auto skipping waves.")

global skipped_text := aGui.Add("Text", "x10 y50 w180 BackgroundTrans", "Total skipped waves: " skippedWaves)

aGui.SetFont("s11", "Segoe UI")
global Start_Btn := aGui.Add("Button", "x10 y75 w85 h25", "Start (F3)")
global Stop_Btn := aGui.Add("Button", "x105 y75 w85 h25", "Stop (F4)")

Start_Btn.OnEvent("Click", (*) => StartMacro())
Stop_Btn.OnEvent("Click", (*) => StopMacro())

aGui.Show("w200 h110")
aGui.OnEvent("Close", (*) => ExitApp())

SetTimer(() => RemoveInitialFocus(), -50)

RemoveInitialFocus() {
    if !WinActive("ahk_id " aGui.Hwnd)
        return
    ControlFocus(text, "ahk_id " aGui.Hwnd)
}

F3::StartMacro()
F4::StopMacro()

StartMacro() {
    global isRunning
    if (isRunning)
        return
    isRunning := true

    try aGui.Title := "auto_skip.ahk - Running"
    SetTimer(CheckSkipWave, 200)
}

StopMacro() {
    global isRunning, resumeTimerFn
    if (!isRunning)
        return
    isRunning := false

    try aGui.Title := "auto_skip.ahk"
    SetTimer(CheckSkipWave, 0)
    SetTimer(resumeTimerFn, 0)
}

CheckSkipWave() {
    global isRunning, skippedWaves, skipped_text, resumeTimerFn
    if (!isRunning)
        return

    if (!GetRobloxHWND())
        return

    getRobloxPos(,,&w,&h)
    if (!w || !h || w < 200 || h < 200)
        return

    baseScale := h / 1009.0
    minS := Max(0.45, Round(baseScale - 0.15, 2))
    maxS := Min(1.80, Round(baseScale + 0.15, 2))

    searchX := Round(w * 0.25)
    searchY := 0
    searchW := Round(w * 0.5)
    searchH := Round(h * 0.35)

    res := AdvImageSearch("Resources/Skip.png", searchX, searchY, searchW, searchH, minS, maxS)
    if (res.status = "success" && res.score >= 0.65) {
        if (!isRunning || !ActivateRoblox())
            return
        oldMouseMode := A_CoordModeMouse
        CoordMode("Mouse", "Screen")
        MouseGetPos(&sx, &sy)
        CoordMode("Mouse", oldMouseMode)

        Click(res.x, res.y)

        CoordMode("Mouse", "Screen")
        MouseMove(sx, sy, 0)
        CoordMode("Mouse", oldMouseMode)

        skippedWaves++
        skipped_text.Value := "Total skipped waves: " skippedWaves
        try skipped_text.Redraw()

        if (isRunning) {
            SetTimer(CheckSkipWave, 0)
            SetTimer(resumeTimerFn, -1000)
        }
    }
}
