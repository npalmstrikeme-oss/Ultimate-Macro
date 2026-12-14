RecordMapList() {
    static maps := [
        "Abandoned City", "Area 52", "Autumn Falling",
        "Badlands II", "Black Spot Exchange", "Candy Valley", "Cataclysm", "Chess Board",
        "Construction Crazy", "Coral Deep", "Crossroads", "Crystal Cave",
        "Cyber City", "Dead Ahead", "Derelict Outpost", "Deserted Village", "Dusty Bridges",
        "Enchanted Forest", "Farm Lands", "Forest Camp", "Forgotten Docks", "Four Seasons",
        "Fungi Island", "Grass Isle", "Happy Home of Robloxia", "Harbor", "Honey Valley",
        "Hot Spot", "Iceville", "Infernal Abyss", "Lay By", "Lighthouse", "Marshlands", "Mason Arch", "Medieval Times", "Meltdown",
        "Midnight Issue", "Moon Base", "Musaceae Kingdom", "Necropolis", "Nether", "Night Station",
        "Northern Lights", "Outskirts Commune", "Pier Pressure", "Pizza Party", "Polluted Wasteland II",
        "Portland", "Retro Crossroads", "Retro Lighthouse", "Retro Rocket Arena", "Retro Stained Temple",
        "Retro The Heights", "Retro Zone", "Rocket Arena", "Ruby Escort", "Sacred Mountains",
        "Simplicity", "Sky Islands", "Space City", "Spring Fever", "Stained Temple", "Sugar Rush",
        "The Heavens", "The Heights", "Toyboard", "Tropical Industries", "Tropical Isles", "U-Turn",
        "Unknown Garden", "Winter Abyss", "Winter Bridges", "Winter Stronghold", "Wrecked Battlefield",
        "Wrecked Battlefield II", "Wretched Front"
    ]
    return maps
}

RecordModeList() {
    static modes := ["Easy", "Casual", "Intermediate", "Molten", "Fallen", "Frost", "Hardcore", "Voidcore", "Pizza Party", "Badlands II", "Polluted Wasteland II"]
    return modes
}

RecordTargetList() {
    static targets := ["First Enemy", "Last Enemy", "Strongest", "Weakest", "Closest", "Farthest", "Random"]
    return targets
}

class DarkListPicker extends DarkDropDown {
    _OpenMenu() {
        if (DropdownHost.WasJustClosedBy(this))
            return
        pGui := Gui("+Owner" this._gui.Hwnd " -Caption +Border +AlwaysOnTop")
        pGui.BackColor := "16161A"
        pGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
        pw := Max(this._w, 200)
        search := pGui.Add("Edit", "x5 y5 w" (pw - 10) " h22 -E0x200 +Border Background0E0E11")
        SetEditPadding(search, 6)
        try DllCall("user32\SendMessageW", "Ptr", search.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Type to search...")
        lb := pGui.Add("ListBox", "x5 y32 w" (pw - 10) " r10 -E0x200 +Border Background0E0E11", this._items)
        try DllCall("uxtheme\SetWindowTheme", "Ptr", lb.Hwnd, "Str", "DarkMode_Explorer", "Ptr", 0)
        for i, it in this._items {
            if (it = this._text) {
                lb.Choose(i)
                break
            }
        }
        lb.GetPos(, , , &lbH)
        search.OnEvent("Change", (*) => this._Refill(search, lb))
        lb.OnEvent("Change", (*) => this._Pick(pGui, lb))
        lb.OnEvent("DoubleClick", (*) => this._Pick(pGui, lb))
        defBtn := pGui.Add("Button", "x-40 y-40 w1 h1 Default")
        defBtn.OnEvent("Click", (*) => this._Pick(pGui, lb))
        pGui.OnEvent("Escape", (*) => DropdownHost.Close())

        this._gui.GetPos(&gx, &gy)
        DropdownHost.Track(this, pGui)
        pGui.Show("x" (gx + this._x) " y" (gy + this._y + this._h) " w" pw " h" (32 + lbH + 5))
        search.Focus()
    }

    _Refill(search, lb) {
        query := Trim(search.Value)
        matches := []
        for it in this._items {
            if (query = "" || InStr(it, query))
                matches.Push(it)
        }
        lb.Delete()
        if (matches.Length) {
            lb.Add(matches)
            lb.Choose(1)
        }
    }

    _Pick(pGui, lb) {
        picked := lb.Text
        if (picked = "")
            return
        DropdownHost.Close()
        this.Text := picked
        this._FireChange()
    }
}

_RecDialogHandler(dlg, result, resultText) {
    return (*) => (result.Result := "OK", result.Value := resultText, dlg.Destroy())
}

_RecDialogReadEdit(dlg, result, edit) {
    return (*) => (result.Result := "OK", result.Value := edit.Value, dlg.Destroy())
}

RecDialog(title, prompt, kind := "input", default := "", choices := "", wide := false) {
    global MainGui, g_ModalDepth
    result := {Result: "Cancel", Value: ""}
    w := wide ? 560 : 360

    mainHwnd := 0
    mainVisible := false
    try {
        if (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd)) {
            mainHwnd := MainGui.Hwnd
            mainVisible := (DllCall("IsWindowVisible", "Ptr", mainHwnd) && WinGetMinMax("ahk_id " mainHwnd) != -1)
        }
    }

    dlg := Gui((mainVisible ? "+Owner" mainHwnd " " : "") "-Caption +Border +AlwaysOnTop", title)
    dlg.BackColor := "16161A"
    dlg.Add("Progress", "x0 y0 w" w " h34 Disabled Background0A0A0A", 0)
    dlg.SetFont("s9.5 bold c3A86FF", "Segoe UI")
    hdr := dlg.Add("Text", "x14 y7 w" (w - 60) " h20 BackgroundTrans", title)
    hdr.OnEvent("Click", (*) => PostMessage(0xA1, 2, , , "ahk_id " dlg.Hwnd))
    dlg.SetFont("s9 norm cA1A1AA", "Segoe UI")
    btnX := dlg.Add("Text", "x" (w - 30) " y6 w22 h22 Center BackgroundTrans 0x200", "✕")
    btnX.OnEvent("Click", (*) => dlg.Destroy())
    dlg.Add("Progress", "x0 y34 w" w " h1 Disabled Background27272A", 0)

    dlg.SetFont("s9 norm w400 cE4E4E7", "Segoe UI")
    txt := dlg.Add("Text", "x16 y46 w" (w - 32) " 0x80 Background16161A", prompt)
    txt.GetPos(, , , &textH)
    y := 46 + Max(20, textH) + 12

    if (kind = "choice") {
        perRow := Min(choices.Length, 4)
        gap := 8
        bw := Floor((w - 32 - (perRow - 1) * gap) / perRow)
        dlg.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
        for i, label in choices {
            col := Mod(i - 1, perRow)
            row := Floor((i - 1) / perRow)
            shown := (i <= 9 && label != i) ? i ". " label : label
            b := dlg.Add("Text", "x" (16 + col * (bw + gap)) " y" (y + row * 32) " w" bw " h26 Center +Border Background1E1E24 0x200", shown)
            b.OnEvent("Click", _RecDialogHandler(dlg, result, label))
        }
        y += Ceil(choices.Length / perRow) * 32 + 6
        bCancel := dlg.Add("Text", "x" (w - 86) " y" y " w70 h24 Center +Border Background27272A 0x200", "Cancel")
        bCancel.OnEvent("Click", (*) => dlg.Destroy())
        y += 24
    } else {
        dlg.SetFont("s9 w400 cFFFFFF", "Segoe UI")
        edit := dlg.Add("Edit", "x16 y" y " w" (w - 32) " h24 -E0x200 +Border Background0E0E11", default)
        SetEditPadding(edit, 8)
        y += 36
        dlg.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
        bOk := dlg.Add("Text", "x" (w - 160) " y" y " w70 h24 Center +Border Background2563EB 0x200", "OK")
        bOk.OnEvent("Click", _RecDialogReadEdit(dlg, result, edit))
        bCancel := dlg.Add("Text", "x" (w - 82) " y" y " w66 h24 Center +Border Background27272A 0x200", "Cancel")
        bCancel.OnEvent("Click", (*) => dlg.Destroy())
        defBtn := dlg.Add("Button", "x-40 y-40 w1 h1 Default")
        defBtn.OnEvent("Click", _RecDialogReadEdit(dlg, result, edit))
        y += 24
    }

    dlg.OnEvent("Escape", (*) => dlg.Destroy())
    dlg.OnEvent("Close", (*) => dlg.Destroy())
    h := y + 16

    numberKeys := []
    numberCond := 0
    g_ModalDepth += 1
    try {
        placed := false
        if (mainVisible) {
            try {
                MainGui.GetPos(&mx, &my, &mw, &mh)
                if (mx > -16000 && my > -16000 && mw > 50 && mh > 50) {
                    dlg.Show("x" (mx + Round((mw - w) / 2)) " y" (my + Round((mh - h) / 2)) " w" w " h" h)
                    placed := true
                }
            }
        }
        if (!placed)
            dlg.Show("w" w " h" h)
        if (kind != "choice")
            edit.Focus()
        dHwnd := dlg.Hwnd
        if (kind = "choice") {
            try WinActivate("ahk_id " dHwnd)
            numberCond := (*) => WinExist("ahk_id " dHwnd)
            HotIf(numberCond)
            for i, label in choices {
                if (i > 9)
                    break
                pick := _RecDialogHandler(dlg, result, label)
                for prefix in ["", "Numpad"]
                    try {
                        Hotkey(prefix i, pick, "On")
                        numberKeys.Push(prefix i)
                    }
            }
            HotIf()
        }
        while (WinExist("ahk_id " dHwnd))
            Sleep(20)
    } finally {
        if (numberKeys.Length) {
            HotIf(numberCond)
            for key in numberKeys
                try Hotkey(key, "Off")
            HotIf()
        }
        g_ModalDepth := Max(0, g_ModalDepth - 1)
        try dlg.Destroy()
    }
    return result
}

RecNotify(text, ms := 2500) {
    ToolTip(text)
    SetTimer(() => ToolTip(), -ms)
}

IsRecordingActive(*) {
    global Recording
    if (!Recording)
        return false
    ; Like the original macro, recording hotkeys work anywhere while recording, except in this macro's own
    ; windows, so typing in a dialog is never swallowed.
    hwnd := WinExist("A")
    return !(hwnd && WinGetPID("ahk_id " hwnd) = ProcessExist())
}

RegisterRecordingHotkeys() {
    global RecRegisteredKeys, PlaceTowerKey, UpgradeTowerKey, ChangeDJTrackKey, DeleteTowerRecordingKey
    global SellTowerKey, AlignCameraKey, RecordInputsKey, HoloKey, ChangeTargetsKey, RepoKey, RaiseDeadKey, RecordAbilityKey

    HotIf(IsRecordingActive)
    for key in RecRegisteredKeys
        try Hotkey(key, "Off")
    RecRegisteredKeys := []

    bindings := [
        [PlaceTowerKey, PlaceTowerHK],
        [UpgradeTowerKey, UpgradeTowerHK],
        [ChangeDJTrackKey, ChangeDJTrackHK],
        [DeleteTowerRecordingKey, DeleteTowerRecordingHK],
        [SellTowerKey, SellTowerHK],
        [AlignCameraKey, AlignCameraHK],
        [RecordInputsKey, RecordInputsHK],
        [HoloKey, CloneTowerHK],
        [ChangeTargetsKey, ChangeTargetsHK],
        ["~^" RepoKey, BrawlerRepositionHK],
        ["~^" RaiseDeadKey, ActivateRaiseTheDeadHK],
        [RecordAbilityKey, RecordAbilityHK],
        ["^sc02C", RecordUndoHK],
        ["~RButton", RecordRightClickHK],
        ["~LButton", DetectTowerForUpgrading],
        ["~LButton Up", DetectUpgrade]
    ]
    for pair in bindings {
        if (pair[1] = "")
            continue
        try {
            ; Align Camera runs immediately with the modifier still held, exactly like the original macro
            handler := pair[2] != AlignCameraHK && RegExMatch(pair[1], "^[~*$]*[\^+!#]") && !InStr(pair[1], "Button") ? _RecAfterModifiersUp.Bind(pair[2]) : pair[2]
            Hotkey(pair[1], handler, "On")
            RecRegisteredKeys.Push(pair[1])
        } catch as err {
            try LogToConsole("Could not register recording hotkey '" pair[1] "': " err.Message)
        }
    }
    HotIf()
}

; Combination hotkeys run only after Ctrl, Shift, Alt and Win are released, so the held modifier does not
; turn the clicks and key presses the handler sends into Ctrl/Shift/Alt combinations.
_RecAfterModifiersUp(handler, *) {
    for k in ["Ctrl", "Shift", "Alt", "LWin", "RWin"]
        KeyWait(k, "T1.5")
    handler()
}

RecordSelectedModifierCodes() {
    global RecModChecks
    codes := []
    for item in RecModChecks {
        if (item.ctrl.Value = 1)
            codes.Push(item.code)
    }
    return codes
}

StartRecording(*) {
    global Recording, RunningStrategy, g_ModalDepth, gamemap, difficulty, requiredTowers, modifiers
    global autoChain, autoCaravan, autoDropTheBeat, AutoSkip, AbilitySpam, MoveEnabled, MoveDirection, MoveDuration
    global Commander, RecordedSteps, Towers, StrategyWidth, StrategyHeight, ActiveRTowerID, CachedResV1, CachedResV2
    global RecMapCtrl, RecModeCtrl, RecTowersCtrl, RecChainCtrl, RecCaravanCtrl, RecDropCtrl, RecSkipCtrl, RecSpamCtrl
    global RecMoveCtrl, RecMoveDirCtrl, RecMoveDurCtrl, GuiTitleCtrl

    if (Recording || RunningStrategy || g_ModalDepth > 0)
        return

    mapName := Trim(RecMapCtrl.Text)
    modeName := Trim(RecModeCtrl.Text)
    towerList := Trim(RecTowersCtrl.Value)
    if (!InArray(RecordMapList(), mapName) || !InArray(RecordModeList(), modeName) || towerList = "") {
        ModernMsgBox("Cannot Start Recording", "Please choose a map, choose a mode, and enter your towers before recording.", "OK", "WARNING")
        return
    }
    if (!GetRobloxHWND()) {
        ModernMsgBox("Roblox Not Found", "Open Roblox and join your Tower Defense Simulator match first, then start recording.", "OK", "WARNING")
        return
    }
    if (A_ScreenWidth != 1920 || A_ScreenHeight != 1080) {
        if (ModernMsgBox("Resolution Warning", "Your screen resolution is not 1920x1080. Recording is most reliable at 1920x1080.`n`nDo you want to continue anyway?", "YESNO", "WARNING") != "YES")
            return
    }

    gamemap := mapName
    difficulty := modeName
    requiredTowers := towerList
    codes := RecordSelectedModifierCodes()
    modifiers := Join(codes)
    autoChain := RecChainCtrl.Value ? "ON" : "OFF"
    autoCaravan := RecCaravanCtrl.Value ? "ON" : "OFF"
    autoDropTheBeat := RecDropCtrl.Value ? "ON" : "OFF"
    AutoSkip := RecSkipCtrl.Value ? "ON" : "OFF"
    AbilitySpam := RecSpamCtrl.Value ? "ON" : "OFF"
    MoveEnabled := RecMoveCtrl.Value ? true : false
    MoveDirection := RecMoveDirCtrl.Text
    moveMs := Trim(RecMoveDurCtrl.Value)
    MoveDuration := IsInteger(moveMs) ? Integer(moveMs) : 750

    getRobloxPos(, , &cw, &ch)
    StrategyWidth := cw
    StrategyHeight := ch

    Commander := false
    RecordedSteps := []
    Towers := Map()
    ActiveRTowerID := ""
    CachedResV1 := 0
    CachedResV2 := 0
    DeleteAllIndicators()

    Recording := true
    RecordUpdateStatus()
    SetTimer(RecordUpdateStatus, 500)
    try GuiTitleCtrl.SetFont("cEF4444")
    LogToConsole("Recording started for " gamemap " (" difficulty ").")
    ActivateRoblox()
}

_RecordSanitizeFileName(name) {
    name := Trim(RegExReplace(name, '[\\/:*?"<>|]'))
    name := RegExReplace(name, "i)\.strat$")
    return Trim(name, " .")
}

StopRecord(*) {
    global Recording, MacroRecording, InputHookObj, MacroSteps, RecordedSteps, RecordingsDir
    global gamemap, difficulty, requiredTowers, modifiers, autoChain, autoCaravan, autoDropTheBeat
    global AutoSkip, AbilitySpam, MoveEnabled, MoveDirection, MoveDuration, GuiTitleCtrl, Strategy1Ctrl, Strategy1Path

    if (MacroRecording) {
        MacroRecording := false
        if (InputHookObj)
            try InputHookObj.Stop()
        LogToConsole("Input recording stopped automatically.")
        if (MacroSteps.Length && ModernMsgBox("Add Recorded Inputs", "Add the recorded clicks and keys to this strategy?", "YESNO") = "YES") {
            for step in MacroSteps
                RecordedSteps.Push(step)
        }
    }

    if (!Recording)
        return
    Recording := false
    SetTimer(RecordUpdateStatus, 0)
    RecordUpdateStatus()
    DeleteAllIndicators()
    try GuiTitleCtrl.SetFont("cFFFFFF")

    if (RecordedSteps.Length = 0) {
        LogToConsole("Recording stopped. Nothing was recorded, so no strategy was saved.")
        return
    }
    if (ModernMsgBox("Save Strategy", "Save this recording as a strategy file?`n`nSteps recorded: " RecordedSteps.Length, "YESNO") != "YES") {
        LogToConsole("Recording discarded.")
        return
    }

    DirCreate(RecordingsDir)
    suggested := RegExReplace(gamemap, "[^\w ]") " " difficulty
    filePath := ""
    Loop {
        box := RecDialog("Save Strategy", "Enter a file name (without .strat):", "input", suggested)
        if (box.Result != "OK") {
            LogToConsole("Recording discarded.")
            return
        }
        fileName := _RecordSanitizeFileName(box.Value)
        if (fileName = "") {
            suggested := ""
            continue
        }
        filePath := RecordingsDir "\" fileName ".strat"
        if (FileExist(filePath)) {
            if (ModernMsgBox("File Exists", "A strategy named '" fileName "' already exists.`n`nDo you want to replace it?", "YESNO", "WARNING") != "YES") {
                suggested := fileName
                continue
            }
        }
        break
    }

    getRobloxPos(, , &cw, &ch)
    content := "[Settings]`nmap=" gamemap "`ndifficulty=" difficulty "`nrequiredTowers=" requiredTowers
        . "`nmodifiers=" modifiers
        . "`nautoChain=" autoChain "`nautoCaravan=" autoCaravan "`nautoDropTheBeat=" autoDropTheBeat
        . "`nautoSkip=" AutoSkip "`nabilitySpam=" AbilitySpam
        . "`nmoveEnabled=" (MoveEnabled ? "true" : "false") "`nmoveDirection=" MoveDirection "`nmoveDuration=" MoveDuration
        . "`n`n[DO NOT EDIT]`nwidth=" cw "`nheight=" ch "`n`n[Steps]`n"
    for step in RecordedSteps
        content .= step "`n"
    try {
        tmpPath := filePath ".tmp"
        if (FileExist(tmpPath))
            FileDelete(tmpPath)
        FileAppend(content, tmpPath)
        FileMove(tmpPath, filePath, true)
    } catch as err {
        ModernMsgBox("Save Failed", "The strategy could not be saved:`n" err.Message, "OK", "WARNING")
        return
    }

    LogToConsole("Strategy saved: " StratDisplayName(filePath))
    SetStrategy1(filePath)
    ModernMsgBox("Strategy Saved", "Your recording was saved and selected as the current strategy:`n" StratDisplayName(filePath), "OK")
}

RecordUpdateStatus(*) {
    global Recording, RecordedSteps, RecStatusCtrl
    if (!IsSet(RecStatusCtrl) || !RecStatusCtrl)
        return
    if (Recording) {
        RecStatusCtrl.SetFont("cEF4444")
        RecStatusCtrl.Text := "● Recording  ·  " RecordedSteps.Length (RecordedSteps.Length = 1 ? " step" : " steps")
    } else {
        RecStatusCtrl.SetFont("c71717A")
        RecStatusCtrl.Text := "Idle"
    }
}

RecordToggleAutoskip(*) {
    global Recording, RecordedSteps
    if (!Recording)
        return
    RecordedSteps.Push("ToggleAutoskip()")
    ToggleAutoskip()
}

_RecTowerAt(mx, my, half := 16) {
    global Towers
    for id, t in Towers {
        if (Abs(mx - t.x) <= half && Abs(my - t.y) <= half)
            return id
    }
    return ""
}

HasStep(searchStep) {
    global RecordedSteps
    for s in RecordedSteps {
        if (s = searchStep)
            return true
    }
    return false
}

GetNextTowerID(slot) {
    global requiredTowers, Towers
    names := StrSplit(requiredTowers, ",")
    slotIdx := Integer(slot)
    baseName := (slotIdx >= 1 && slotIdx <= names.Length) ? Trim(names[slotIdx]) : ""
    baseName := RegExReplace(baseName, "i)^(Golden|G\.?)\s+")
    baseName := RegExReplace(baseName, "[^\w]")

    if (baseName = "")
        baseName := "Tower" slotIdx
    if (InStr(baseName, "DJ"))
        return "DJ"

    count := 0
    for id in Towers {
        if (RegExMatch(id, "i)^" baseName "(\d+)$", &m))
            count := Max(count, Integer(m[1]))
    }
    return baseName (count + 1)
}

_RecDestroyIndicator(hwnd) {
    if (hwnd && WinExist("ahk_id " hwnd))
        try GuiFromHwnd(hwnd).Destroy()
}

UpdateTowerIndicator(towerID) {
    global Towers, Recording, ShowIndicators, MainGui
    if (!Recording || !ShowIndicators || !Towers.Has(towerID))
        return

    tower := Towers[towerID]
    if (tower.HasOwnProp("hwnd"))
        _RecDestroyIndicator(tower.hwnd)
    tower.hwnd := 0

    hwnd := GetRobloxHWND()
    if (!hwnd)
        return
    pt := Buffer(8, 0)
    DllCall("ClientToScreen", "UPtr", hwnd, "Ptr", pt)
    x := NumGet(pt, 0, "Int") + tower.x - 16
    y := NumGet(pt, 4, "Int") + tower.y - 16

    hasPath := (tower.path != 0 && tower.path != "")
    tg := Gui("+ToolWindow +AlwaysOnTop -Caption +Disabled +Border +E0x20 +E0x08000000", "TowerIndicator_" towerID)
    tg.BackColor := hasPath ? "1A1A1A" : "FFFFFF"

    idLen := StrLen(towerID)
    fontSize := idLen <= 3 ? "s10" : idLen <= 5 ? "s8" : idLen <= 8 ? "s6" : idLen <= 11 ? "s4" : "s3"
    tg.SetFont("bold " fontSize " " (hasPath ? "cFFFFFF" : "c000000"), "Segoe UI")
    tg.Add("Text", "x0 y0 w30 h17 Center BackgroundTrans 0x200", towerID)
    tg.SetFont("s8 norm", "Segoe UI")
    tg.Add("Text", "x0 y16 w30 h14 Center BackgroundTrans 0x200", tower.level)
    tg.Show("x" x " y" y " w32 h32 NoActivate")
    WinSetTransparent(150, "ahk_id " tg.Hwnd)
    tower.hwnd := tg.Hwnd
}

DeleteAllIndicators() {
    global Towers
    for id, t in Towers {
        if (t.HasOwnProp("hwnd")) {
            _RecDestroyIndicator(t.hwnd)
            t.hwnd := 0
        }
    }
}

_RecRefreshTowerUI(&resV2, &resV1, timeout := 0) {
    global CachedResV2, CachedResV1
    resV2 := 0
    resV1 := 0
    if (!waitForTowerUI(&resV2, &resV1, timeout))
        return false
    CachedResV2 := resV2
    CachedResV1 := resV1
    return true
}

DetectTowerForUpgrading(*) {
    global MacroRecording, MacroSteps, MacroStartTime, Recording, ActiveRTowerID

    MouseGetPos(&mx, &my, &clickWindow)
    if (MacroRecording) {
        elapsed := A_TickCount - MacroStartTime
        MacroStartTime := A_TickCount
        MacroSteps.Push("Sleep(" elapsed ")")
        MacroSteps.Push("Click(" mx ", " my ")")
        return
    }
    if (!Recording)
        return

    towerID := _RecTowerAt(mx, my)
    if (towerID != "") {
        ActiveRTowerID := towerID
        if (!_RecRefreshTowerUI(&rv2, &rv1))
            ActiveRTowerID := ""
    } else if (ActiveRTowerID != "") {
        if (!_RecRefreshTowerUI(&rv2, &rv1, 120))
            ActiveRTowerID := ""
    }
}

DetectUpgrade(*) {
    global Recording, ActiveRTowerID, Towers, RecordedSteps, Commander, CachedResV2, CachedResV1

    if (!Recording || ActiveRTowerID = "")
        return
    towerID := ActiveRTowerID
    if (!Towers.Has(towerID)) {
        ActiveRTowerID := ""
        return
    }

    MouseGetPos(&mx, &my)
    resV2 := CachedResV2
    resV1 := CachedResV1
    if (!IsObject(resV2) && !IsObject(resV1)) {
        if (!_RecRefreshTowerUI(&resV2, &resV1)) {
            ActiveRTowerID := ""
            return
        }
    }

    tower := Towers[towerID]
    nextLevel := tower.level + 1
    useV2 := (IsObject(resV2) && resV2.HasProp("score") && resV2.score > 0.55)
    if (useV2) {
        region := [resV2.x - ScaleX(100), resV2.y - ScaleY(260), ScaleX(300), ScaleY(110)]
    } else if (IsObject(resV1)) {
        region := [resV1.x - ScaleX(344), resV1.y + ScaleY(343), ScaleX(300), ScaleY(110)]
        if (tower.path = 2 && tower.pathLevel != 0 && nextLevel > tower.pathLevel)
            region[2] := resV1.y + ScaleY(488)
    } else {
        return
    }

    x1 := region[1], y1 := region[2]
    x2 := x1 + region[3], y2 := y1 + region[4]
    if (mx < x1 || mx > x2 || my < y1 || my > y2)
        return
    if (!PixelSearch(&gx, &gy, x1, y1, x2, y2, 0x206435, 7))
        return
    if (AdvancedImageSearch("Resources/fully_upgraded.png", x1, y1, region[3], region[4]).score >= 0.69)
        return

    _RecAddUpgradeStep(towerID)
}

_RecAddUpgradeStep(towerID) {
    global Towers, RecordedSteps, Commander
    tower := Towers[towerID]
    tower.level += 1
    LogToConsole("Recorded upgrade: tower " towerID " is now level " tower.level ".")
    UpdateTowerIndicator(towerID)

    if (tower.path != 0 && tower.path != "")
        RecordedSteps.Push("UpgradeTower(" towerID ", false, 1, " tower.path ", " tower.pathLevel ")")
    else
        RecordedSteps.Push("UpgradeTower(" towerID ")")

    if (tower.level >= 2 && RegExMatch(towerID, "i)^Commander\d*$") && !Commander) {
        Commander := true
        if (!HasStep("Commander := true"))
            RecordedSteps.Push("Commander := true")
    }
}

PlaceTowerHK(*) {
    global Towers, RecordedSteps, ActiveRTowerID, UseNumbersForHotbar, CancelPlacementKey
    MouseGetPos(&mx, &my)

    slotRes := RecDialog("Place Tower", "Which hotbar slot holds this tower?", "choice", "", ["1", "2", "3", "4", "5"])
    if (slotRes.Result != "OK") {
        ActivateRoblox()
        return
    }
    slot := Integer(slotRes.Value)

    suggested := GetNextTowerID(slot)
    towerID := ""
    Loop {
        idRes := RecDialog("Tower ID", "Enter a unique ID for this tower. Use letters, numbers, and underscores only.", "input", suggested)
        if (idRes.Result != "OK") {
            ActivateRoblox()
            return
        }
        towerID := RegExReplace(Trim(idRes.Value), "[^\w]")
        if (towerID = "") {
            suggested := GetNextTowerID(slot)
            continue
        }
        if (Towers.Has(towerID)) {
            ModernMsgBox("ID Already Used", "A tower with the ID '" towerID "' already exists in this recording. Please choose another ID.", "OK", "WARNING")
            suggested := GetNextTowerID(slot)
            continue
        }
        break
    }

    ActivateRoblox()
    LogToConsole("Recording: placing tower " towerID " (slot " slot ") at x:" mx " y:" my "...")
    if (UseNumbersForHotbar)
        Send("{" slot "}")
    else
        Click(GetHotbarSlotPos(slot))
    Sleep(30)
    MouseMove(mx, my, A_DefaultMouseSpeed)
    Sleep(40)
    MouseClick(, mx, my)
    Sleep(100)
    SendEvent("{" CancelPlacementKey "}")

    if (!_RecRefreshTowerUI(&rv2, &rv1, 3000)) {
        RecNotify("Placement was not detected, so nothing was recorded. Try again.")
        return
    }

    getRobloxPos(, , , &ch)
    towerY := (my < ch * 0.5) ? my - ScaleY(5) : my
    Towers[towerID] := {x: mx, y: towerY, slot: slot, level: 0, path: 0, pathLevel: 0, target: "First Enemy", hwnd: 0}
    RecordedSteps.Push("SpawnTower(" mx ", " my ", " slot ", " towerID ")")
    LogToConsole("Recorded tower " towerID " (slot " slot ").")
    UpdateTowerIndicator(towerID)
    ActiveRTowerID := towerID

    if (RegExMatch(towerID, "i)(Juggernaut|Hacker|Pursuit|Kingpin)")) {
        ShowTowerPathDialog(towerID)
        ActivateRoblox()
    }
}

UpgradeTowerHK(*) {
    global Towers
    MouseGetPos(&mx, &my)
    towerID := _RecTowerAt(mx, my, 14)
    if (towerID != "")
        _RecAddUpgradeStep(towerID)
}

ChangeDJTrackHK(*) {
    global RecordedSteps
    res := RecDialog("DJ Track", "Which track did you select?", "choice", "", ["Green", "Red", "Purple"])
    if (res.Result = "OK") {
        RecordedSteps.Push('SetDJTrack("' res.Value '")')
        LogToConsole("Recorded DJ track: " res.Value)
    }
    ActivateRoblox()
}

DeleteTowerRecordingHK(*) {
    global Towers, RecordedSteps
    MouseGetPos(&mx, &my)
    towerID := _RecTowerAt(mx, my, 14)
    if (towerID = "")
        return

    _RecDestroyIndicator(Towers[towerID].hwnd)
    idRx := RegExReplace(towerID, "([\\.*+?^$|(){}\[\]])", "\$1")
    kept := []
    for step in RecordedSteps {
        if (RegExMatch(step, "i)^SpawnTower\s*\([^,]+,[^,]+,[^,]+,\s*" idRx "\s*\)$")
            || RegExMatch(step, "i)^(?:UpgradeTower|SellTower|ChangeTargets|BrawlerReposition|CloneTower)\s*\(\s*" idRx "\s*[,)]"))
            continue
        kept.Push(step)
    }
    RecordedSteps := kept
    Towers.Delete(towerID)
    LogToConsole("Removed tower " towerID " and its steps from the recording.")
}

SellTowerHK(*) {
    global Towers, RecordedSteps
    MouseGetPos(&mx, &my)
    towerID := _RecTowerAt(mx, my, 14)
    if (towerID = "")
        return

    indicator := Towers[towerID].hwnd
    if (SellTower(towerID)) {
        _RecDestroyIndicator(indicator)
        RecordedSteps.Push("SellTower(" towerID ")")
        LogToConsole("Recorded sale of tower " towerID ".")
    } else {
        RecNotify("The tower could not be sold, so nothing was recorded.")
    }
}

AlignCameraHK(*) {
    global gamemap, SpecialMaps
    try {
        if (InArray(SpecialMaps, gamemap)) {
            LogToConsole("Aligning camera with the " gamemap " route (same as in a match)")
            functionName := gamemap "Path"
            %functionName%()
        } else {
            AlignCamera()
        }
    } catch as err {
        LogToConsole("Camera alignment failed: " err.Message " (line " err.Line ")")
        RecNotify("Camera alignment failed: " err.Message, 5000)
    }
}

RecordInputsHK(*) {
    global MacroRecording, InputHookObj, MacroSteps, MacroStartTime, RecordedSteps, KeyDownTimes
    if (MacroRecording) {
        MacroRecording := false
        if (InputHookObj)
            try InputHookObj.Stop()
        LogToConsole("Input recording stopped. Steps captured: " MacroSteps.Length)
        if (MacroSteps.Length && ModernMsgBox("Add Recorded Inputs", "Add the recorded clicks and keys to this strategy?", "YESNO") = "YES") {
            for step in MacroSteps
                RecordedSteps.Push(step)
            LogToConsole("Added " MacroSteps.Length " input steps to the strategy.")
        }
        ActivateRoblox()
    } else {
        LogToConsole("Recording all clicks and keys...")
        MacroRecording := true
        MacroSteps := []
        KeyDownTimes := Map()
        MacroStartTime := A_TickCount
        InputHookObj := InputHook("V")
        InputHookObj.KeyOpt("{All}", "N")
        InputHookObj.OnKeyDown := OnKeyDown
        InputHookObj.OnKeyUp := OnKeyUp
        InputHookObj.Start()
    }
}

CloneTowerHK(*) {
    global Towers, RecordedSteps
    MouseGetPos(&mx, &my)
    idRes := RecDialog("Clone Tower", "Enter the ID of the tower to clone.", "input", "")
    towerID := Trim(idRes.Value)
    ActivateRoblox()
    if (idRes.Result != "OK" || towerID = "")
        return
    if (!Towers.Has(towerID)) {
        RecNotify("Tower '" towerID "' does not exist in this recording.")
        return
    }
    MouseMove(mx, my)
    CloneTower(towerID, mx, my)
    RecordedSteps.Push("CloneTower(" towerID ", " mx ", " my ")")
    UpdateTowerIndicator(towerID)
}

BrawlerRepositionHK(*) {
    global Towers, RecordedSteps, ActiveRTowerID
    MouseGetPos(&mx, &my)
    towerID := ActiveRTowerID
    if (towerID = "" || !Towers.Has(towerID)) {
        idRes := RecDialog("Reposition Brawler", "Enter the ID of the tower to reposition.", "input", "")
        towerID := Trim(idRes.Value)
        ActivateRoblox()
        if (idRes.Result != "OK" || towerID = "" || !Towers.Has(towerID)) {
            if (idRes.Result = "OK")
                RecNotify("Tower '" towerID "' does not exist in this recording.")
            return
        }
        MouseMove(mx, my)
    }
    BrawlerReposition(towerID, mx, my)
    Towers[towerID].x := mx
    Towers[towerID].y := my
    UpdateTowerIndicator(towerID)
    RecordedSteps.Push("BrawlerReposition(" towerID ", " mx ", " my ")")
    LogToConsole("Recorded BrawlerReposition(" towerID ", " mx ", " my ").")
}

ActivateRaiseTheDeadHK(*) {
    global RecordedSteps
    static lastCallTime := 0
    waitTime := 0
    now := A_TickCount
    if (RecordedSteps.Length > 0 && InStr(RecordedSteps[RecordedSteps.Length], "ActivateRaiseTheDead") && lastCallTime > 0)
        waitTime := now - lastCallTime
    lastCallTime := now
    ActivateRaiseTheDead(waitTime)
    RecordedSteps.Push("ActivateRaiseTheDead(" waitTime ")")
}

ChangeTargetsHK(*) {
    global Towers, RecordedSteps, ActiveRTowerID, LastOpenedTowerID
    towerID := ActiveRTowerID
    if (towerID = "" || !Towers.Has(towerID)) {
        idRes := RecDialog("Change Targets", "Enter the ID of the tower.", "input", "")
        towerID := Trim(idRes.Value)
        if (idRes.Result != "OK" || towerID = "" || !Towers.Has(towerID)) {
            ActivateRoblox()
            if (idRes.Result = "OK")
                RecNotify("Tower '" towerID "' does not exist in this recording.")
            return
        }
    } else {
        LastOpenedTowerID := towerID
    }

    targetRes := RecDialog("Change Targets", "Choose the new target for tower " towerID ".", "choice", "", RecordTargetList())
    ActivateRoblox()
    if (targetRes.Result != "OK")
        return
    ChangeTargets(towerID, targetRes.Value)
    RecordedSteps.Push("ChangeTargets(" towerID ", " targetRes.Value ")")
    LogToConsole("Recorded ChangeTargets(" towerID ", " targetRes.Value ").")
}

RecordUndoHK(*) {
    global RecordedSteps, Towers, Commander
    if (RecordedSteps.Length = 0)
        return

    lastStep := RecordedSteps.Pop()
    LogToConsole("Undo: removed the step " lastStep)

    if (RegExMatch(lastStep, "i)^UpgradeTower\s*\(\s*([^,)]+)", &m)) {
        id := Trim(m[1])
        if (Towers.Has(id)) {
            Towers[id].level := Max(0, Towers[id].level - 1)
            UpdateTowerIndicator(id)
        }
    } else if (RegExMatch(lastStep, "i)^SpawnTower\s*\([^,]+,[^,]+,[^,]+,\s*([^)]+?)\s*\)", &m)) {
        id := m[1]
        if (Towers.Has(id)) {
            _RecDestroyIndicator(Towers[id].hwnd)
            Towers.Delete(id)
        }
    } else if (lastStep = "Commander := true") {
        Commander := false
    }
}

RecordRightClickHK(*) {
    global MacroRecording, MacroSteps, MacroStartTime
    MouseGetPos(&mx, &my)
    if (MacroRecording) {
        elapsed := A_TickCount - MacroStartTime
        MacroStartTime := A_TickCount
        MacroSteps.Push("Sleep(" elapsed ")")
        MacroSteps.Push("Click(" mx ", " my ", Right)")
        return
    }
    towerID := _RecTowerAt(mx, my)
    if (towerID != "")
        ShowTowerPathDialog(towerID)
}

ShowTowerPathDialog(towerID) {
    global Towers
    if (!Towers.Has(towerID))
        return
    if (Towers[towerID].path != 0 && Towers[towerID].path != "")
        return

    res := RecDialog("Path Selection", "Choose the upgrade path for tower " towerID ".`nRight-click a tower's indicator to open this dialog again.", "choice", "", ["Path 1 (Top)", "Path 2 (Bottom)"])
    if (res.Result != "OK")
        return
    pathNum := InStr(res.Value, "1") ? 1 : 2

    defaultLevel := RegExMatch(towerID, "i)Hacker") ? "4" : "3"
    lvl := RecDialog("Path Level", "At which level do the paths appear?`nUse 3 for Pursuit, Juggernaut, and Kingpin, and 4 for Hacker.", "input", defaultLevel)
    if (lvl.Result != "OK" || !IsInteger(Trim(lvl.Value)))
        return

    Towers[towerID].path := pathNum
    Towers[towerID].pathLevel := Integer(Trim(lvl.Value))
    UpdateTowerIndicator(towerID)
    LogToConsole("Tower " towerID " set to path " pathNum " from level " Towers[towerID].pathLevel ".")
}

_RecIsModifierVK(vk) {
    return (vk >= 0xA0 && vk <= 0xA5) || vk = 0x5B || vk = 0x5C || vk = 0x11 || vk = 0x12 || vk = 0x10
}

OnKeyDown(ih, vk, sc) {
    global MacroSteps, MacroStartTime, MacroRecording, KeyDownTimes
    if (!MacroRecording || _RecIsModifierVK(vk))
        return
    keyId := vk "-" sc
    if (KeyDownTimes.Has(keyId))
        return
    now := A_TickCount
    MacroSteps.Push("Sleep(" (now - MacroStartTime) ")")
    MacroStartTime := now
    KeyDownTimes[keyId] := now
}

OnKeyUp(ih, vk, sc) {
    global MacroSteps, MacroStartTime, MacroRecording, KeyDownTimes
    if (!MacroRecording || _RecIsModifierVK(vk))
        return
    now := A_TickCount
    keyId := vk "-" sc
    holdDuration := 50
    if (KeyDownTimes.Has(keyId)) {
        holdDuration := now - KeyDownTimes[keyId]
        KeyDownTimes.Delete(keyId)
    }
    elapsed := now - MacroStartTime
    MacroStartTime := now

    keyName := GetKeyName(Format("vk{:02X}sc{:03X}", vk, sc))
    if (keyName = "")
        keyName := "VK" Format("{:02X}", vk)
    MacroSteps.Push('Send("' keyName '", hold:=' holdDuration ')')
    if (elapsed > 0)
        MacroSteps.Push("Sleep(" elapsed ")")
}

BuildRecordTab() {
    global MainGui, SettingsFile, RecordTabCtrls, RecModChecks, RecordingsDir
    global RecMapCtrl, RecModeCtrl, RecTowersCtrl, RecChainCtrl, RecCaravanCtrl, RecDropCtrl, RecSkipCtrl, RecSpamCtrl
    global RecMoveCtrl, RecMoveDirCtrl, RecMoveDurCtrl, RecStatusCtrl

    RecordTabCtrls := []
    add := (ctrl) => (RecordTabCtrls.Push(ctrl), ctrl)
    sec := "RecordSetup"

    add(DarkCard(MainGui, 26, 88, 648, 76, "16161A", "27272A", true))
    MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
    add(MainGui.Add("Text", "x38 y96 w200 h16 Background16161A Hidden", "RECORD SETUP"))
    MainGui.SetFont("s8.5 bold c71717A", "Segoe UI")
    RecStatusCtrl := add(MainGui.Add("Text", "x402 y96 w260 h16 Right Background16161A Hidden", "Idle"))

    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x38 y121 w36 h18 Background16161A Hidden", "Map"))
    RecMapCtrl := add(DarkListPicker(MainGui, 76, 117, 180, 22, RecordMapList(), IniRead(SettingsFile, sec, "Map", "Select a map"), true))
    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x270 y121 w34 h18 Background16161A Hidden", "Mode"))
    RecModeCtrl := add(DarkDropDown(MainGui, 306, 117, 124, 22, RecordModeList(), IniRead(SettingsFile, sec, "Mode", "Select a mode"), true))
    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x442 y121 w42 h18 Background16161A Hidden", "Towers"))
    MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
    RecTowersCtrl := add(MainGui.Add("Edit", "x488 y117 w174 h22 -E0x200 +Border Background0E0E11 Hidden", IniRead(SettingsFile, sec, "Towers", "")))
    SetEditPadding(RecTowersCtrl, 8)
    try DllCall("user32\SendMessageW", "Ptr", RecTowersCtrl.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Minigunner, Ranger, DJ")
    MainGui.SetFont("s8 w400 c71717A", "Segoe UI")
    add(MainGui.Add("Text", "x38 y144 w624 h14 Background16161A Hidden", "Separate towers with commas. Put G before a tower that must be golden, for example: G Minigunner, Ranger, DJ."))

    add(DarkCard(MainGui, 26, 170, 648, 74, "16161A", "27272A", true))
    MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
    add(MainGui.Add("Text", "x38 y177 w200 h16 Background16161A Hidden", "STRATEGY MODIFIERS"))
    savedMods := "," IniRead(SettingsFile, sec, "Modifiers", "") ","
    defs := [["Glass", "Gla"], ["Hidden", "Hid"], ["Exploding", "Exp"], ["Limitation", "Lim"], ["Committed", "Com"], ["Flying", "Fly"], ["Jailed", "Jai"],
             ["Fog", "Fog"], ["Quarantine", "Qua"], ["Inflation", "Inf"], ["Broke", "Bro"], ["Speedy", "Spe"], ["Healthy", "Hea"]]
    RecModChecks := []
    for i, d in defs {
        col := Mod(i - 1, 7)
        row := (i - 1) // 7
        cb := BlueCheckbox(MainGui, 38 + col * 89, 197 + row * 22, 86, d[1], InStr(savedMods, "," d[2] ",") ? 1 : 0, true, "s8.5", "16161A")
        cb.OnEvent("Click", RecordSaveSetup)
        add(cb)
        RecModChecks.Push({ctrl: cb, name: d[1], code: d[2]})
    }

    add(DarkCard(MainGui, 26, 250, 648, 55, "16161A", "27272A", true))
    RecChainCtrl := add(BlueCheckbox(MainGui, 38, 256, 112, "Call of Arms", ReadIniBool(SettingsFile, sec, "Chain", 0), true, "s8.5", "16161A"))
    RecCaravanCtrl := add(BlueCheckbox(MainGui, 156, 256, 130, "Support Caravan", ReadIniBool(SettingsFile, sec, "Caravan", 0), true, "s8.5", "16161A"))
    RecDropCtrl := add(BlueCheckbox(MainGui, 292, 256, 118, "Drop The Beat", ReadIniBool(SettingsFile, sec, "Drop", 0), true, "s8.5", "16161A"))
    RecSkipCtrl := add(BlueCheckbox(MainGui, 416, 256, 90, "Auto Skip", ReadIniBool(SettingsFile, sec, "Skip", 1), true, "s8.5", "16161A"))
    RecSpamCtrl := add(BlueCheckbox(MainGui, 512, 256, 120, "Ability Spam", ReadIniBool(SettingsFile, sec, "Spam", 0), true, "s8.5", "16161A"))
    RecMoveCtrl := add(BlueCheckbox(MainGui, 38, 280, 128, "Move Before Start", ReadIniBool(SettingsFile, sec, "Move", 0), true, "s8.5", "16161A"))
    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x176 y282 w54 h18 Background16161A Hidden", "Direction"))
    RecMoveDirCtrl := add(DarkDropDown(MainGui, 234, 280, 46, 20, ["W", "A", "S", "D"], IniRead(SettingsFile, sec, "Dir", "W"), true))
    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x296 y282 w84 h18 Background16161A Hidden", "Duration (ms)"))
    MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
    RecMoveDurCtrl := add(MainGui.Add("Edit", "x384 y280 w58 h20 -E0x200 +Border Background0E0E11 Number Limit5 Center Hidden", IniRead(SettingsFile, sec, "Dur", "750")))
    for c in [RecChainCtrl, RecCaravanCtrl, RecDropCtrl, RecSkipCtrl, RecSpamCtrl, RecMoveCtrl]
        c.OnEvent("Click", RecordSaveSetup)
    RecMoveDirCtrl.OnEvent("Change", RecordSaveSetup)
    RecMapCtrl.OnEvent("Change", RecordSaveSetup)
    RecModeCtrl.OnEvent("Change", RecordSaveSetup)
    RecTowersCtrl.OnEvent("Change", (*) => SetTimer(RecordSaveSetup, -600))
    RecMoveDurCtrl.OnEvent("Change", (*) => SetTimer(RecordSaveSetup, -600))
    MainGui.SetFont("s8 w400 c71717A", "Segoe UI")
    add(MainGui.Add("Text", "x456 y282 w206 h18 Right Background16161A Hidden", "Recording keys: see Hotkeys"))

    MainGui.SetFont("s10 bold cFFFFFF", "Segoe UI")
    b := add(MainGui.Add("Text", "x26 y311 w160 h30 Center Background2563EB +Border 0x200 Hidden", "Start Recording"))
    b.OnEvent("Click", StartRecording)
    RegisterHover(b, "2563EB", "FFFFFF", "3B82F6", "FFFFFF", "Bold", "Bold")
    MainGui.SetFont("s9 bold cE4E4E7", "Segoe UI")
    b := add(MainGui.Add("Text", "x194 y311 w100 h30 Center Background18181C +Border 0x200 Hidden", "Stop"))
    b.OnEvent("Click", StopRecord)
    RegisterHover(b, "18181C", "E4E4E7", "27272A", "FFFFFF", "Bold", "Bold")
    MainGui.SetFont("s9 w400 cFFFFFF", "Segoe UI")
    for spec in [[302, 120, "Hotkeys", (*) => ShowRecordingHotkeysDialog()]
               , [430, 120, "Video Guide", (*) => Run("https://www.youtube.com/watch?v=j8Y5qHBaYOs")]
               , [558, 116, "Open Folder", (*) => (DirCreate(RecordingsDir), Run(RecordingsDir))]] {
        b := add(MainGui.Add("Text", "x" spec[1] " y311 w" spec[2] " h30 Center Background1E1E24 +Border 0x200 Hidden", spec[3]))
        b.OnEvent("Click", spec[4])
        RegisterHover(b, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")
    }
}

RecordSaveSetup(*) {
    global SettingsFile, RecMapCtrl, RecModeCtrl, RecTowersCtrl, RecChainCtrl, RecCaravanCtrl, RecDropCtrl, RecSkipCtrl, RecSpamCtrl
    global RecMoveCtrl, RecMoveDirCtrl, RecMoveDurCtrl
    SetTimer(RecordSaveSetup, 0)
    sec := "RecordSetup"
    try {
        IniWrite(RecMapCtrl.Text, SettingsFile, sec, "Map")
        IniWrite(RecModeCtrl.Text, SettingsFile, sec, "Mode")
        IniWrite(Trim(RecTowersCtrl.Value), SettingsFile, sec, "Towers")
        IniWrite(Join(RecordSelectedModifierCodes(), ","), SettingsFile, sec, "Modifiers")
        IniWrite(RecChainCtrl.Value, SettingsFile, sec, "Chain")
        IniWrite(RecCaravanCtrl.Value, SettingsFile, sec, "Caravan")
        IniWrite(RecDropCtrl.Value, SettingsFile, sec, "Drop")
        IniWrite(RecSkipCtrl.Value, SettingsFile, sec, "Skip")
        IniWrite(RecSpamCtrl.Value, SettingsFile, sec, "Spam")
        IniWrite(RecMoveCtrl.Value, SettingsFile, sec, "Move")
        IniWrite(RecMoveDirCtrl.Text, SettingsFile, sec, "Dir")
        IniWrite(Trim(RecMoveDurCtrl.Value), SettingsFile, sec, "Dur")
    }
}

RecordHotkeyDefs() {
    ; [variable, label, default, ini section, ini key]
    static defs := [
        ["StartKey", "Start Macro", "F1", "Hotkeys", "Start"],
        ["StopKey", "Stop Macro", "F2", "Hotkeys", "Stop"],
        ["PlaceTowerKey", "Place Tower", "f", "RecordingHotkeys", "PlaceTowerKey"],
        ["UpgradeTowerKey", "Record Upgrade", "^u", "RecordingHotkeys", "UpgradeTowerKey"],
        ["SellTowerKey", "Sell Tower", "^x", "RecordingHotkeys", "SellTowerKey"],
        ["ChangeTargetsKey", "Change Targets", "^vkC0", "RecordingHotkeys", "ChangeTargetsKey"],
        ["AlignCameraKey", "Align Camera", "^t", "RecordingHotkeys", "AlignCameraKey"],
        ["ChangeDJTrackKey", "DJ Track", "^d", "RecordingHotkeys", "ChangeDJTrackKey"],
        ["DeleteTowerRecordingKey", "Delete Tower", "^b", "RecordingHotkeys", "DeleteTowerRecordingKey"],
        ["RecordInputsKey", "Record Inputs", "^+e", "RecordingHotkeys", "RecordInputsKey"],
        ["HoloKey", "Clone Tower", "^!h", "RecordingHotkeys", "HoloKey"],
        ["RecordAbilityKey", "Use Ability", "^a", "RecordingHotkeys", "RecordAbilityKey"]
    ]
    return defs
}

ShowRecordingHotkeysDialog(*) {
    global MainGui, SettingsFile, g_ModalDepth, Recording
    global StartKey, StopKey, PlaceTowerKey, UpgradeTowerKey, ChangeDJTrackKey, DeleteTowerRecordingKey, SellTowerKey
    global AlignCameraKey, RecordInputsKey, HoloKey, ChangeTargetsKey, RecordAbilityKey
    if (g_ModalDepth > 0)
        return

    defs := RecordHotkeyDefs()
    w := 560
    mainVisible := false
    try mainVisible := (DllCall("IsWindowVisible", "Ptr", MainGui.Hwnd) && WinGetMinMax("ahk_id " MainGui.Hwnd) != -1)
    dlg := Gui((mainVisible ? "+Owner" MainGui.Hwnd " " : "") "-Caption +Border +AlwaysOnTop", "Hotkeys")
    dlg.BackColor := "16161A"
    dlg.Add("Progress", "x0 y0 w" w " h34 Disabled Background0A0A0A", 0)
    dlg.SetFont("s9.5 bold c3A86FF", "Segoe UI")
    hdr := dlg.Add("Text", "x14 y7 w300 h20 BackgroundTrans", "Hotkeys")
    hdr.OnEvent("Click", (*) => PostMessage(0xA1, 2, , , "ahk_id " dlg.Hwnd))
    dlg.SetFont("s9 norm cA1A1AA", "Segoe UI")
    dlg.Add("Text", "x" (w - 30) " y6 w22 h22 Center BackgroundTrans 0x200", "✕").OnEvent("Click", (*) => dlg.Destroy())
    dlg.Add("Progress", "x0 y34 w" w " h1 Disabled Background27272A", 0)

    dlg.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    dlg.Add("Text", "x16 y44 w" (w - 32) " h32 Background16161A", "Click a box, then press the key or combination you want (hold Ctrl, Shift or Alt first for a combination). Esc cancels. Recording keys only work while recording with Roblox active.")

    boxes := Map()
    validate := (ctrl, newKey) => _RecHotkeyConflict(boxes, defs, ctrl, newKey)
    for i, d in defs {
        col := Mod(i - 1, 2)
        row := (i - 1) // 2
        x := 16 + col * 270
        y := 88 + row * 30
        dlg.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
        dlg.Add("Text", "x" x " y" (y + 3) " w110 h18 Background16161A", d[2])
        boxes[d[1]] := MakeKeyBox(dlg, x + 114, y, 130, 22, %d[1]%, 0, true, validate, false, "s8.5")
    }
    y := 88 + Ceil(defs.Length / 2) * 30 + 4
    dlg.SetFont("s8 w400 c71717A", "Segoe UI")
    dlg.Add("Text", "x16 y" y " w" (w - 32) " h32 Background16161A", "Reposition and Raise The Dead use the keys from the Settings tab with Ctrl held. Right-click a tower to set its upgrade path. Press Ctrl+Z to undo the last step.")
    y += 40

    result := {saved: false}
    onSave := (*) => (result.saved := true, dlg.Hide())
    onReset := (*) => (_RecHotkeyFill(boxes, defs, true))
    dlg.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
    bReset := dlg.Add("Text", "x16 y" y " w120 h26 Center +Border Background1E1E24 0x200", "Reset Defaults")
    bReset.OnEvent("Click", onReset)
    bSave := dlg.Add("Text", "x" (w - 172) " y" y " w74 h26 Center +Border Background2563EB 0x200", "Save")
    bSave.OnEvent("Click", onSave)
    bCancel := dlg.Add("Text", "x" (w - 90) " y" y " w74 h26 Center +Border Background27272A 0x200", "Cancel")
    bCancel.OnEvent("Click", (*) => dlg.Destroy())
    dlg.OnEvent("Escape", (*) => dlg.Destroy())
    dlg.OnEvent("Close", (*) => dlg.Destroy())
    h := y + 42

    g_ModalDepth += 1
    try {
        placed := false
        if (mainVisible) {
            try {
                MainGui.GetPos(&mx, &my, &mw, &mh)
                if (mx > -16000 && my > -16000) {
                    dlg.Show("x" (mx + Round((mw - w) / 2)) " y" (my + Round((mh - h) / 2)) " w" w " h" h)
                    placed := true
                }
            }
        }
        if (!placed)
            dlg.Show("w" w " h" h)
        dHwnd := dlg.Hwnd
        Loop {
            if (result.saved) {
                if (_RecHotkeysCommit(boxes, defs)) {
                    break
                }
                result.saved := false
                dlg.Show("NA")
            }
            if (!WinExist("ahk_id " dHwnd))
                break
            Sleep(20)
        }
    } finally {
        g_ModalDepth := Max(0, g_ModalDepth - 1)
        try dlg.Destroy()
    }
}

; Returns an error message if another hotkey in the dialog already uses newKey.
_RecHotkeyConflict(boxes, defs, ctrl, newKey) {
    canon := KeyCanon(newKey)
    for d in defs {
        other := boxes[d[1]]
        if (other != ctrl && other.Value != "" && KeyCanon(other.Value) = canon)
            return "'" KeyDisplay(newKey) "' is already used for '" d[2] "'."
    }
    return ""
}

_RecHotkeyFill(boxes, defs, useDefaults) {
    global StartKey, StopKey, PlaceTowerKey, UpgradeTowerKey, ChangeDJTrackKey, DeleteTowerRecordingKey, SellTowerKey
    global AlignCameraKey, RecordInputsKey, HoloKey, ChangeTargetsKey, RecordAbilityKey
    for d in defs
        boxes[d[1]].Value := useDefaults ? d[3] : %d[1]%
}

_RecHotkeysCommit(boxes, defs) {
    global SettingsFile
    global StartKey, StopKey, PlaceTowerKey, UpgradeTowerKey, ChangeDJTrackKey, DeleteTowerRecordingKey, SellTowerKey
    global AlignCameraKey, RecordInputsKey, HoloKey, ChangeTargetsKey, RecordAbilityKey
    seen := Map()
    values := Map()
    for d in defs {
        v := Trim(boxes[d[1]].Value)
        canon := KeyCanon(v)
        if (canon = "") {
            ModernMsgBox("Hotkeys", "The '" d[2] "' hotkey is empty or not a valid key.", "OK", "WARNING")
            return false
        }
        if (seen.Has(canon)) {
            ModernMsgBox("Hotkeys", "'" KeyDisplay(v) "' is used for both '" seen[canon] "' and '" d[2] "'. Every hotkey must be different.", "OK", "WARNING")
            return false
        }
        seen[canon] := d[2]
        values[d[1]] := v
    }

    for d in defs {
        %d[1]% := values[d[1]]
        try IniWrite(values[d[1]], SettingsFile, d[4], d[5])
    }
    RegisterRecordingHotkeys()
    RegisterMacroHotkeys()
    return true
}