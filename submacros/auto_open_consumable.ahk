#Requires AutoHotkey v2.0
#SingleInstance Force

#Include %A_LineFile%/../../lib/Roblox.ahk
#Include %A_LineFile%/../../lib/ImageSearch/ImageSearch.ahk

SetWorkingDir(A_ScriptDir "\..\")
SetTitleMatchMode(1)
CoordMode("Mouse", "Client")
SendMode("Event")
SetDefaultMouseSpeed(2)
SetMouseDelay(10)

global unfocusX := 150, unfocusY := 200
global isRunning := false
global usedt := 0

global aGui := Gui("+LastFound +Border +ToolWindow +AlwaysOnTop")

aGui.SetFont("s9")
global text := aGui.Add("Text", "x10 y10 w180 h50 BackgroundTrans", "The tool for auto opening consumable crates.")

global usedtickets_text := aGui.Add("Text", "x10 y50 w180 BackgroundTrans", "Total opened consumable crates: " usedt)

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

    try aGui.Title := "Running..."

    SetTimer(StartSpinningtheWheel, 100)
}

StopMacro() {
    global IsRunning, usedt
    if (!IsRunning)
        return
    IsRunning := false

    try aGui.Title := "auto_open_consumable.ahk"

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
        SetTimer(StartSpinningtheWheel, 4)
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

    startTime := A_TickCount

    Loop {
        if (!IsRunning)
            return
        resOpen := AdvImageSearch("Resources/open.png", Round(w*0.25), Round(h*0.6), Round(w*0.5), Round(h*0.4))
        if (resOpen.status == "success" && resOpen.score > 0.7) {
            MouseMove(resOpen.x, resOpen.y)
            Sleep(30)
            MouseClick()
            Sleep(400)
            break
        }
        if (A_TickCount - startTime > 3000) {
            StopMacro()
            return
        }
        Sleep(30)
    }

    loop 15 {
        if (!IsRunning)
            return
        Click(Round(w*0.5),Round(h*0.5))
        Sleep 5
    }

    usedt++
    usedtickets_text.Value := "Total opened consumable crates: " usedt
    usedtickets_text.Redraw()

    attempts := 0
    Loop {
        if (!IsRunning)
            break

        resConfirm := AdvImageSearch("Resources/next.png", Round(w*0.25), Round(h*0.6), Round(w*0.5), Round(h*0.4))
        if (resConfirm.status == "success" && resConfirm.score > 0.55) {
            oldMode := A_SendMode
            oldDelay := A_MouseDelay
            SetMouseDelay(0)
            SendMode('Input')
            try {
                Loop 30 {
                    if (!IsRunning)
                        break
                    Click(resConfirm.x, resConfirm.y)
                    Sleep(1)
                }
            } finally {
                SetMouseDelay(oldDelay)
                SendMode(oldMode)
            }
            break
        }

        resClaim := AdvImageSearch("Resources/claim_c.png", Round(w*0.25), Round(h*0.6), Round(w*0.5), Round(h*0.4))
        if (resClaim.status == "success" && resClaim.score > 0.55) {
            MouseMove(resClaim.x, resClaim.y)
            Sleep(30)
            MouseClick()
            Sleep(50)
            MouseMove(Round(unfocusX * (w / 1920)), Round(unfocusY * (h / 1009)))
            Sleep(4)
            break
        }

        if (attempts >= 1) {
            resNextOpen := AdvImageSearch("Resources/open.png", Round(w*0.25), Round(h*0.6), Round(w*0.5), Round(h*0.4))
            if (resNextOpen.status == "success" && resNextOpen.score > 0.7)
                break
        }

        attempts++
        if (attempts >= 4)
            break
        Sleep(15)
    }
}
