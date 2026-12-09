#Requires AutoHotkey v2.0
#SingleInstance Force

#Include %A_LineFile%/../../lib/Roblox.ahk
#Include %A_LineFile%/../../lib/ImageSearch/ImageSearch.ahk

SetWorkingDir(A_ScriptDir "\..\")
SetTitleMatchMode(1)
CoordMode("Mouse", "Client")

global unfocusX := 150, unfocusY := 200
global isRunning := false
global usedt := 0

global aGui := Gui("+LastFound +Border +ToolWindow +AlwaysOnTop")

aGui.SetFont("s9")
global text := aGui.Add("Text", "x10 y10 w180 h50 BackgroundTrans", "The tool for auto claiming prizes via spinning wheel.")

global usedtickets_text := aGui.Add("Text", "x10 y50 w180 BackgroundTrans", "Total used tickets: " usedt)

aGui.SetFont("s11")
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
    global IsRunning
    if (IsRunning)
        return
    IsRunning := true

    try aGui.Title := "auto_spin.ahk - Running"

    SetTimer(StartSpinningtheWheel, 100)
}

StopMacro() {
    global IsRunning, usedt
    if (!IsRunning)
        return
    IsRunning := false

    usedt := 0
    usedtickets_text.Value := "Total used tickets: " usedt
    usedtickets_text.Redraw()

    try aGui.Title := "auto_spin.ahk"

    SetTimer(StartSpinningtheWheel, 0)
}

StartSpinningtheWheel() {
    global IsRunning
    static busy := false

    if (!IsRunning || busy)
        return

    SetTimer(StartSpinningtheWheel, 0) 
    busy := true
    try {
        SpinWheel()
    } finally {
        busy := false
    }
    
    if (IsRunning)
        SetTimer(StartSpinningtheWheel, 100) 
}

SpinWheel() {
    global IsRunning, usedt
    if (!ActivateRoblox()) {
        Sleep(250)
        return
    }

    if (!IsRunning)
        return

    getRobloxPos(,,&w,&h)
    if (!w || !h || w < 200 || h < 200) {
        Sleep(250)
        return
    }

    SendEvent("{e}")
    usedt++
    usedtickets_text.Value := "Total used tickets: " usedt
    usedtickets_text.Redraw()

    startTime := A_TickCount
    Loop {
        if (!IsRunning)
            break

        if (A_TickCount - startTime > 15000) {
            break
        }
            
        resConfirm := AdvImageSearch("Resources/claimreward.png", Round(w*0.3), Round(h*0.5), Round(w*0.4), Round(h*0.5))
        
        if (resConfirm.status == "success" && resConfirm.score > 0.65) {
            Click(resConfirm.x, resConfirm.y)
            MouseMove(Round(unfocusX * (w / 1920)), Round(unfocusY * (h / 1009)))
            Sleep(800)
            break
        }
        Sleep(250)
    }
}
