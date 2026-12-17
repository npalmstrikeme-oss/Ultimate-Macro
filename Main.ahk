OnError(MacroErrorHandler)

MacroErrorHandler(thrown, mode) {
    if InStr(thrown.Message, "Item has no value") {
        return -1
    }
    return 0
}

#Requires AutoHotkey v2.0
#SingleInstance Force

SetWorkingDir(A_ScriptDir)
CoordMode("Mouse", "Client")
CoordMode("Pixel", "Client")

ListLines(False)
KeyHistory(0)
SetTitleMatchMode(1)

global RunningStrategy := false, g_StopRequested := false, g_BusyInMenu := false
global watchdogPID := "", g_ResetPopupsNotNow := false
global IsRestarting := false, SafeExitFlag := false, RestartLock := false
global g_StartingStrategy := false, g_AbortStart := false, g_ModalDepth := 0
global g_StartInGame := false
global g_InPlay := false, g_LastActivityTick := A_TickCount
currPID := DllCall("GetCurrentProcessId")
prevDetect := A_DetectHiddenWindows, prevTitleMode := A_TitleMatchMode
DetectHiddenWindows(true), SetTitleMatchMode(2)
try {
    closedDupPids := []
    for dupHwnd in WinGetList("Main.ahk ahk_class AutoHotkey") {
        try {
            dupPid := WinGetPID("ahk_id " dupHwnd)
            if (dupPid && dupPid != currPID) {
                try ProcessClose(dupPid)
                closedDupPids.Push(dupPid)
            }
        }
    }
    for dupPid in closedDupPids {
        try ProcessWaitClose(dupPid, 0.15)
    }
    if (WinGetList("Main.ahk ahk_class AutoHotkey").Length > 1) {
        for process in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name LIKE 'AutoHotkey%'") {
            try {
                cmd := process.CommandLine
                if (process.ProcessId != currPID && InStr(cmd, "Main.ahk"))
                    try ProcessClose(process.ProcessId)
            }
        }
    }
}
DetectHiddenWindows(prevDetect), SetTitleMatchMode(prevTitleMode)

if (RegExMatch(A_ScriptDir, "i)\.(zip|rar)")) {
    MsgBox("You are attempting to run the script from a ZIP file.`n`nPlease Extract/Unzip the file first, then run the script in the extracted folder.","Running From ZIP", 0x10)
    ExitApp()
}

if WinExist("Ultimate Macro ahk_class AutoHotkeyGUI") {
    WinClose("Ultimate Macro ahk_class AutoHotkeyGUI")
}

if (A_PtrSize == 4) {
    MsgBox("You are running 32-bit AutoHotkey, the macro will not work properly, sadly.")
}

#Include lib\Gdip_All.ahk
#Include lib\OCR.ahk
#Include lib\Roblox.ahk
#Include lib\HyperSleep.ahk
#Include lib\ImageSearch\ImageSearch.ahk
#Include lib\JSON.ahk
#Include lib\Keys.ahk
#Include lib\Record.ahk
#Include lib\Ability.ahk
#Include lib\Guards.ahk
#Include lib\PartyNet.ahk
#Include lib\Party.ahk
#Include lib\Updater.ahk
#Include lib\Lock.ahk
ver := "1.3.43.0"

A_MaxHotkeysPerInterval := 9999

global Towers := Map(), RecordedSteps := []
global watchdogPID := ""
global g_ResetPopupsNotNow := false
global g_TowerUIVariant := 0
global g_SettingsCacheEpoch := 0

pToken := Gdip_Startup()
OnExit(CleanupGdip)
OnExit(HandleExit)

global AppDataOpt := A_AppData "\Ultimate_Macro\Options"
global SettingsFile := AppDataOpt "\Settings.tds"
global StateFile := A_AppData "\Ultimate_Macro\state.ini"

global WebhookQueue := []
global WebhookTimerActive := false
global WebhookInstantQueue := []
global WebhookInstantTimerActive := false
global WebhookEnabled := false

if !DirExist(AppDataOpt)
    DirCreate(AppDataOpt)

MacroLock.Startup()

global VipLink := IniRead(SettingsFile, "Options", "VipLink", "") 
global UseVipServer := IniRead(SettingsFile, "Options", "UseVipServer", "0")
global VipMapSelection := ReadIniBool(SettingsFile, "Options", "VipMapSelection", 0)
global AlreadyInGame := ReadIniBool(SettingsFile, "Options", "AlreadyInGame", 0)

global WebhookLink := IniRead(SettingsFile, "Webhook", "Link", "")
global WebhookLink2 := IniRead(SettingsFile, "Webhook", "Link2", "")
global WebhookUserID := IniRead(SettingsFile, "Webhook", "WebhookUserID", "")
global PingOnWin := ReadIniInt(SettingsFile, "Webhook", "PingOnWin", 0)
global PingOnLoss := ReadIniInt(SettingsFile, "Webhook", "PingOnLoss", 0)
global PingOnLossStreak := ReadIniBool(SettingsFile, "Webhook", "PingOnLossStreak", 0)
global LossStreakThreshold := Max(1, Min(99, ReadIniInt(SettingsFile, "Webhook", "LossStreakThreshold", 3)))
global PingOnTimescale := ReadIniInt(SettingsFile, "Webhook", "PingOnTimescale", 0)
global WebhookEnabled := ReadIniBool(SettingsFile, "Webhook", "Enabled", 0)
global WebhookSepatateTriumphScreenshots := ReadIniInt(SettingsFile, "Webhook", "WebhookSepatateTriumphScreenshots", 0)
global SendCurrenciesEnabled := ReadIniBool(SettingsFile, "Webhook", "SendCurrencies", 1)
global WebhookDebugLogs := ReadIniBool(SettingsFile, "Webhook", "WebhookDebugLogs", 0)
global WebhookScreenshots := ReadIniBool(SettingsFile, "Webhook", "WebhookScreenshots", 0)
global WebhookTriumphScreenshots := ReadIniBool(SettingsFile, "Webhook", "WebhookTriumphScreenshots", 1)

GetDiscordMention(rawId) {
    if (rawId = "" || Trim(rawId) = "")
        return ""
    cleanId := RegExReplace(Trim(rawId), "[<@!>]", "")
    cleanId := Trim(cleanId)
    if (cleanId = "" || !RegExMatch(cleanId, "^\d+$"))
        return ""
    return "<@" cleanId ">"
}
global UseRestartBtn := ReadIniBool(SettingsFile, "Options", "UseRestartBtn", 0)
global UsePlayAgainBtn := ReadIniBool(SettingsFile, "Options", "UsePlayAgainBtn", 1)
global AutoEquip := ReadIniBool(SettingsFile, "Options", "AutoEquip", 0)
global ScrollDownForMap := ReadIniBool(SettingsFile, "Options", "ScrollDownForMap", 0)
global ScrollDownAmount := Max(5, Min(20, ReadIniInt(SettingsFile, "Options", "ScrollDownAmount", 5)))
global HardcoreMapSelection := ReadIniBool(SettingsFile, "Options", "HardcoreMapSelection", 0)
global CheckTheMap := ReadIniBool(SettingsFile, "Options", "CheckTheMap", 1)
global UseNumbersForHotbar := ReadIniBool(SettingsFile, "Options", "UseNumbers", 1)
global UseHForUpgrade := ReadIniBool(SettingsFile, "Options", "UseHotkeyForUpgrade", 1)
global CollectPlaytimeRewards := ReadIniBool(SettingsFile, "Options", "CollectPlaytimeRewards", 0)
global Strategy1Path := IniRead(SettingsFile, "Options", "Strategy1", "")
global FirstLaunchWelcomeDone := ReadIniBool(SettingsFile, "Options", "FirstLaunchWelcomeDone", 0)

global DefaultMouseSpeed := Max(0, ReadIniInt(SettingsFile, "Options", "DefaultMouseSpeed", 2))
global MouseDelay := Max(0, ReadIniInt(SettingsFile, "Options", "MouseDelay", 10))
global KeyDelay := Max(0, ReadIniInt(SettingsFile, "Options", "KeyDelay", 20))

global g_IsFirstLaunch := ReadIniInt(StateFile, "State", "IsFirstLaunch", 1)

SendMode("Event")
SetDefaultMouseSpeed(DefaultMouseSpeed)
SetMouseDelay(MouseDelay)
SetKeyDelay(KeyDelay)

global LogLines := []
global OverlayHWND := 0
global OverlayBitmap := 0
global OverlayGraphics := 0
global OverlayPicHWND := 0
global OverlayWidth := 500
global OverlayHeight := 200
global OverlayX := 1400
global OverlayY := 820
global OverlayGdipCache := { hFamily: 0, hFont: 0, hFormat: 0, pBrushText: 0, pBrushBg: 0, pPenDivider: 0 }

global StrategyWidth := 1920
global StrategyHeight := 1090

global Slots := [
    ScaleX(800) ", " ScaleY(960), 
    ScaleX(880) ", " ScaleY(960), 
    ScaleX(960) ", " ScaleY(960), 
    ScaleX(1040) ", " ScaleY(960), 
    ScaleX(1120) ", " ScaleY(960)
]

GetHotbarSlotPos(slotIdx) {
    return ScaleX(720 + slotIdx * 80) ", " ScaleY(960)
}

global readyX := 0
global readyY := 0

global ChainKey, BeatKey, CaravanKey, CancelPlacementKey, TimeScaleMode, UseTimeScale, TimeScaleMultiplier
ChainKey := IniRead(SettingsFile, "Hotkeys", "Chain", "C")
BeatKey := IniRead(SettingsFile, "Hotkeys", "Beat", "B")
CaravanKey := IniRead(SettingsFile, "Hotkeys", "Caravan", "J")
global RaiseDeadKey := IniRead(SettingsFile, "Hotkeys", "RaiseTheDead", "V")
global HologramKey := IniRead(SettingsFile, "Hotkeys", "Hologram", "K")
global RepoKey := IniRead(SettingsFile, "Hotkeys", "Repo", "L")
CancelPlacementKey := IniRead(SettingsFile, "Hotkeys", "CancelPlacement", "Q")
global UpgradeTowerGKey := IniRead(SettingsFile, "Hotkeys", "UpgradeTower", "E")
global UpgradeTowerGBKey := IniRead(SettingsFile, "Hotkeys", "UpgradeBottom", "Z")
TimeScaleMode := IniRead(SettingsFile, "Options", "TimeScaleMode", "OFF")
global DebugConsole := IniRead(SettingsFile, "Options", "DebugConsole", "0")

global TimescaleActive := false
global g_MatchTimescaleStep := -1
global TimescaleDepleted := (ReadIniInt(StateFile, "State", "Running", 0) = 1 && ReadIniInt(StateFile, "State", "TimescaleDepleted", 0) = 1) ? 1 : 0
if (!TimescaleDepleted)
    try IniDelete(StateFile, "State", "TimescaleDepleted")

_ApplyTimeScaleConfig() {
    global TimeScaleMode, UseTimeScale, TimeScaleMultiplier, TimescaleDepleted
    if (TimescaleDepleted) {
        UseTimeScale := false, TimeScaleMultiplier := 1
    } else if (TimeScaleMode = "1.5x") {
        UseTimeScale := true,  TimeScaleMultiplier := 1.5
    } else if (TimeScaleMode = "2x") {
        UseTimeScale := true,  TimeScaleMultiplier := 2
    } else {
        UseTimeScale := false, TimeScaleMultiplier := 1
    }
}
_ApplyTimeScaleConfig()

global UpgradeDelay := Max(0, ReadIniInt(SettingsFile, "Options", "UpgradeDelay", 200))
global ScrollDelay := Max(0, ReadIniInt(SettingsFile, "Options", "ScrollDelay", 1000))

global gamemap := "", difficulty := "", requiredTowers := ""
global autoChain := "OFF", autoCaravan := "OFF", autoDropTheBeat := "OFF"
global Commander := false, AutoSkip := "ON", AbilitySpam := "ON"

global SpecialMaps := ["Simplicity", "Cataclysm"]

global MoveEnabled := false, MoveDirection := "W", MoveDuration := 750
global unfocusX := 150, unfocusY := 200
global modifiers := ""
global LastOpenedTowerID := ""
global g_StartingStrategy := false
global g_AbortStart := false
global g_ModalDepth := 0

global Recording := false, MacroRecording := false, MacroSteps := [], MacroStartTime := 0, InputHookObj := 0
global RecRegisteredKeys := [], RecordTabCtrls := [], PartyTabCtrls := [], RecModChecks := []
global KeyDownTimes := Map()
global ShowIndicators := true, ActiveRTowerID := "", CachedMenuUI := "", isUiPositionSaved := false
global CachedResV1 := 0, CachedResV2 := 0, ActivePathSelectTowerID := ""
global RecordingsDir := A_AppData "\Ultimate_Macro\Recordings"
try DirCreate(RecordingsDir)

global StartKey := IniRead(SettingsFile, "Hotkeys", "Start", "F1")
global StopKey := IniRead(SettingsFile, "Hotkeys", "Stop", "F2")
global PlaceTowerKey := IniRead(SettingsFile, "RecordingHotkeys", "PlaceTowerKey", "f")
global UpgradeTowerKey := IniRead(SettingsFile, "RecordingHotkeys", "UpgradeTowerKey", "^u")
global AlignCameraKey := IniRead(SettingsFile, "RecordingHotkeys", "AlignCameraKey", "^t")
global ChangeDJTrackKey := IniRead(SettingsFile, "RecordingHotkeys", "ChangeDJTrackKey", "^d")
global SellTowerKey := IniRead(SettingsFile, "RecordingHotkeys", "SellTowerKey", "^x")
global DeleteTowerRecordingKey := IniRead(SettingsFile, "RecordingHotkeys", "DeleteTowerRecordingKey", "^b")
global RecordInputsKey := IniRead(SettingsFile, "RecordingHotkeys", "RecordInputsKey", "^+e")
global HoloKey := IniRead(SettingsFile, "RecordingHotkeys", "HoloKey", "^!h")
global ChangeTargetsKey := IniRead(SettingsFile, "RecordingHotkeys", "ChangeTargetsKey", "^vkC0")
global RecordAbilityKey := IniRead(SettingsFile, "RecordingHotkeys", "RecordAbilityKey", "^a")
global ReenforcementsLevel := _ClampIniInt(SettingsFile, "Options", "ReenforcementsLevel", 0, 0, 10)

global HostName := IniRead(SettingsFile, "Multiplayer", "HostName", "")
global RobloxUsername := IniRead(SettingsFile, "Multiplayer", "RobloxUsername", "")
global PartyRoomCode := IniRead(SettingsFile, "Multiplayer", "RoomCode", "")
global PartyMembers := IniRead(SettingsFile, "Multiplayer", "PartyMembers", "")
global MultiplayerEnabled := ReadIniInt(SettingsFile, "Multiplayer", "MultiplayerEnabled", 0)
global PlayerRole := IniRead(SettingsFile, "Multiplayer", "PlayerRole", "Host")
global LeaveCondition := IniRead(SettingsFile, "Multiplayer", "LeaveCondition", "Any")

global AlwaysOnTop := ReadIniInt(SettingsFile, "Options", "AlwaysOnTop", 0)
global AutoCloseChat := ReadIniInt(SettingsFile, "Options", "AutoCloseChat", 1)
global SellTowerGKey := IniRead(SettingsFile, "Hotkeys", "SellTower", "")

global canUseAbility := true, canBeUpgraded := true, needtocheckTowerUI := true
global g_BlockChainKey := false, g_LastChainTime := 0, g_LastDropTime := 0, g_LastCaravanTime := 0

global AutorunStartTime := 0

global SC_L:="sc026"
global SC_R:="sc013" 
global SC_Esc:="sc001"
global SC_Enter:="sc01c" 
SC_E:="sc012"

if (DebugConsole = "1" || DebugConsole = 1)
    ShowDebugConsole()

IconPath := A_WorkingDir "\icon.ico"
if FileExist(IconPath)
    TraySetIcon(IconPath)

WM_LBUTTONDOWN_Drag(wParam, lParam, msg, hwnd) {
    global MainGui, GuiTitleCtrl, version_text, sysIcon
    DropdownHost.OnMouseDown(hwnd)
    if (!MainGui)
        return
    isTopCtrl := (IsSet(GuiTitleCtrl) && hwnd = GuiTitleCtrl.Hwnd)
        || (IsSet(version_text) && hwnd = version_text.Hwnd)
        || (IsSet(sysIcon) && hwnd = sysIcon.Hwnd)
    if (hwnd != MainGui.Hwnd && !isTopCtrl)
        return
    if (hwnd = MainGui.Hwnd) {
        mouseY := (lParam >> 16) & 0xFFFF
        if (mouseY >= 42)
            return
    }
    PostMessage(0xA1, 2, , , "ahk_id " MainGui.Hwnd)
}

ScaleX(baseX, Width := 1920) {
    getRobloxPos(&pX, &pY, &currentWidth, &currentHeight)
    return Round(baseX * (currentWidth / Width))
}

ScaleY(baseY, Height := 1009) {
    getRobloxPos(&pX, &pY, &currentWidth, &currentHeight)
    return Round(baseY * (currentHeight / Height))
}

sX(baseX, Width := 1920) {
    global StrategyHeight
    hwnd := GetRobloxHWND()
    if !hwnd
        return

    getRobloxPos(&pX, &pY, &currentWidth, &currentHeight, hwnd)
    if (Width == 0) 
        return baseX

    if (Width == 1920 && StrategyHeight == 1090) {
        WinGetClientPos(&cX, , , , "ahk_id " hwnd)
        WinGetPos(&wX, , , , "ahk_id " hwnd)
        currentBorderX := cX - wX
        baseX := baseX - currentBorderX 
        Width := 1920 
    }
    
    return Round(baseX * (currentWidth / Width))
}

sY(baseY, Height := 1090) {
    hwnd := GetRobloxHWND()
    if !hwnd
        return
    getRobloxPos(&pX, &pY, &currentWidth, &currentHeight, hwnd)
    if (Height == 0) 
        return baseY
    
    if (Height == 1090) {
        WinGetClientPos(, &cY, , , "ahk_id " hwnd)
        WinGetPos(, &wY, , , "ahk_id " hwnd)
        currentBorderY := cY - wY
        baseY := baseY - currentBorderY 
        Height := 1009 
    }
    
    return Round(baseY * (currentHeight / Height))
}

Join(arr, delim := ", ") {
    if !IsObject(arr)
        return String(arr)

    str := ""
    for index, value in arr
        str .= (index = 1 ? "" : delim) . value
    return str
}

AdvancedImageSearch(templ, x, y, w, h, minScale := 0.0, maxScale := 0.0, scaleStep := 0.05) {
    return AdvImageSearch(templ, x, y, w, h, minScale, maxScale, scaleStep)
}

autoRun := IniRead(StateFile, "State", "Running",   0)
autoStrat := IniRead(StateFile, "State", "Strategy",  "")
savedStartTime := IniRead(StateFile, "State", "StartTime", 0)

if (savedStartTime != 0)
    AutorunStartTime := Integer(savedStartTime)

global g_AutoResume := false
if (autoRun = 1 && autoStrat != "" && FileExist(autoStrat)) {
    LoadStrategyFile(autoStrat)
    RunningStrategy := true
    g_AutoResume := true
} else {
    if (conflictTool := _FindConflictingMultiClientTool()) {
        MsgBox("Conflicting program detected:`n" conflictTool "`n`nFor this script to work properly, please close all Roblox multi-client utilities.`nPlease close them and try again.", "Error", 48)
        ExitApp()
    }
}

SetEditPadding(ctrl, px := 8) {
    try DllCall("user32\SendMessageW", "Ptr", ctrl.Hwnd, "UInt", 0x00D3, "Ptr", 3, "Ptr", (px << 16) | px)
}

; Keeps at most one dropdown popup open across every dropdown in the app.
class DropdownHost {
    static owner := 0, popup := 0, openedAt := 0, closedOwner := 0, closedAt := 0, watcher := 0
    static rows := Map(), hovered := 0

    static Track(owner, popup, rows := "") {
        DropdownHost.Close()
        DropdownHost.owner := owner, DropdownHost.popup := popup
        DropdownHost.openedAt := A_TickCount
        DropdownHost.rows := Map(), DropdownHost.hovered := 0
        if (IsObject(rows))
            for row in rows
                DropdownHost.rows[row.ctrl.Hwnd] := row
        if (!DropdownHost.watcher)
            DropdownHost.watcher := ObjBindMethod(DropdownHost, "Watch")
        SetTimer(DropdownHost.watcher, 50)
    }

    static Hover(hwnd) {
        if (hwnd = DropdownHost.hovered)
            return
        prev := DropdownHost.hovered
        if (prev && DropdownHost.rows.Has(prev))
            DropdownHost.Paint(DropdownHost.rows[prev], false)
        DropdownHost.hovered := hwnd
        if (hwnd && DropdownHost.rows.Has(hwnd))
            DropdownHost.Paint(DropdownHost.rows[hwnd], true)
    }

    static Paint(row, hot) {
        row.ctrl.Opt("Background" (hot && !row.selected ? "27272A" : row.bg))
        row.ctrl.Redraw()
    }

    ; byClick remembers the owner so the click that closed it doesn't instantly reopen it.
    static Close(byClick := false) {
        popup := DropdownHost.popup
        if (byClick && popup)
            DropdownHost.closedOwner := DropdownHost.owner, DropdownHost.closedAt := A_TickCount
        DropdownHost.popup := 0, DropdownHost.owner := 0
        if (DropdownHost.watcher)
            SetTimer(DropdownHost.watcher, 0)
        if (popup)
            try popup.Destroy()
    }

    static WasJustClosedBy(owner) {
        return DropdownHost.closedOwner = owner && A_TickCount - DropdownHost.closedAt < 400
    }

    ; Any click that lands outside the open popup closes it.
    static OnMouseDown(hwnd) {
        popup := DropdownHost.popup
        if (!popup)
            return
        try {
            if (DllCall("GetAncestor", "Ptr", hwnd, "UInt", 2, "Ptr") = popup.Hwnd)
                return
        }
        DropdownHost.Close(true)
    }

    static Watch() {
        popup := DropdownHost.popup
        if (!popup)
            return DropdownHost.Close()
        try {
            if (!WinExist("ahk_id " popup.Hwnd))
                return DropdownHost.Close()
            ownerHwnd := DropdownHost.owner._gui.Hwnd
            if (!DllCall("IsWindowVisible", "Ptr", ownerHwnd) || WinGetMinMax("ahk_id " ownerHwnd) = -1)
                return DropdownHost.Close()
            if (A_TickCount - DropdownHost.openedAt > 400 && !WinActive("ahk_id " popup.Hwnd))
                return DropdownHost.Close()
            if (DropdownHost.rows.Count) {
                MouseGetPos(, , , &hCtrl, 2)
                DropdownHost.Hover(hCtrl)
            }
        } catch
            DropdownHost.Close()
    }
}

class DarkDropDown {
    __New(guiObj, x, y, w, h, items, initText := "OFF", hidden := false) {
        this._items := items
        this._text := initText
        this._callbacks := []
        hid := hidden ? " Hidden" : ""

        this._bdr := [
            guiObj.Add("Progress", "x" x " y" y " w" w " h1 Background3F3F46" hid, 0),
            guiObj.Add("Progress", "x" x " y" (y + h - 1) " w" w " h1 Background3F3F46" hid, 0),
            guiObj.Add("Progress", "x" x " y" y " w1 h" h " Background3F3F46" hid, 0),
            guiObj.Add("Progress", "x" (x + w - 1) " y" y " w1 h" h " Background3F3F46" hid, 0)
        ]
        guiObj.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
        this._lbl := guiObj.Add("Text", "x" (x + 1) " y" (y + 1) " w" (w - 22) " h" (h - 2) " Background0E0E11 0x200" hid, "  " initText)
        guiObj.SetFont("s7.5 w400 cA1A1AA", "Segoe UI")
        this._arr := guiObj.Add("Text", "x" (x + w - 21) " y" (y + 1) " w20 h" (h - 2) " Center Background0E0E11 0x200" hid, "▼")

        this._x := x, this._y := y, this._w := w, this._h := h, this._gui := guiObj
        this._lbl.OnEvent("Click", (*) => this._OpenMenu())
        this._arr.OnEvent("Click", (*) => this._OpenMenu())
    }
    _OpenMenu() {
        if (DropdownHost.WasJustClosedBy(this))
            return
        pGui := Gui("+Owner" this._gui.Hwnd " -Caption +Border +AlwaysOnTop", "")
        pGui.BackColor := "16161A"
        pGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
        itemH := 22
        rows := []
        for idx, item in this._items {
            selected := (item = this._text)
            bg := selected ? "2563EB" : "16161A"
            row := pGui.Add("Text", "x0 y" ((idx - 1) * itemH) " w" this._w " h" itemH " Background" bg " 0x200", "  " item)
            row.OnEvent("Click", this._MakeSelect(item))
            rows.Push({ctrl: row, bg: bg, selected: selected})
        }
        pGui.OnEvent("Escape", (*) => DropdownHost.Close())
        this._gui.GetPos(&gx, &gy)
        DropdownHost.Track(this, pGui, rows)
        pGui.Show("x" (gx + this._x) " y" (gy + this._y + this._h) " w" this._w " h" (this._items.Length * itemH))
    }
    _MakeSelect(item) {
        return (*) => (DropdownHost.Close(), this.Text := item, this._FireChange())
    }
    _FireChange() {
        for cb in this._callbacks
            cb(this)
    }
    OnEvent(evt, fn) {
        if (evt = "Change")
            this._callbacks.Push(fn)
    }
    Text {
        get => this._text
        set {
            this._text := value
            this._lbl.Text := "  " value
        }
    }
    Visible {
        get => this._lbl.Visible
        set {
            this._lbl.Visible := value
            this._arr.Visible := value
            for b in this._bdr
                b.Visible := value
        }
    }
}

class DarkCard {
    __New(guiObj, x, y, w, h, bgHex := "16161A", bdrHex := "27272A", hidden := false) {
        this._w := w
        this._h := h
        hid := hidden ? " Hidden" : ""
        this._ctrls := [
            guiObj.Add("Text", "x" x " y" y " w" w " h" h " Background" bgHex hid, ""),
            guiObj.Add("Progress", "x" x " y" y " w" w " h1 Background" bdrHex hid, 0),
            guiObj.Add("Progress", "x" x " y" (y + h - 1) " w" w " h1 Background" bdrHex hid, 0),
            guiObj.Add("Progress", "x" x " y" y " w1 h" h " Background" bdrHex hid, 0),
            guiObj.Add("Progress", "x" (x + w - 1) " y" y " w1 h" h " Background" bdrHex hid, 0)
        ]
    }
    Move(x, y) {
        w := this._w, h := this._h
        this._ctrls[1].Move(x, y, w, h)
        this._ctrls[2].Move(x, y, w, 1)
        this._ctrls[3].Move(x, y + h - 1, w, 1)
        this._ctrls[4].Move(x, y, 1, h)
        this._ctrls[5].Move(x + w - 1, y, 1, h)
    }
    Visible {
        get => this._ctrls[1].Visible
        set {
            for c in this._ctrls
                c.Visible := value
        }
    }
}

class BlueCheckbox {
    static _bmps := Map()

    static _GetBmp(checked, bgHex) {
        key := bgHex "_" (checked ? "1" : "0")
        if (!BlueCheckbox._bmps.Has(key))
            BlueCheckbox._bmps[key] := BlueCheckbox._MakeBmp(checked, Integer("0xFF" bgHex))
        return BlueCheckbox._bmps[key]
    }

    static _MakeBmp(checked, bgCol) {
        pBmp := Gdip_CreateBitmap(13, 13)
        G := Gdip_GraphicsFromImage(pBmp)
        Gdip_GraphicsClear(G, bgCol)
        Gdip_SetSmoothingMode(G, 4)
        if (checked) {
            pBrush := Gdip_BrushCreateSolid(0xFF2563EB)
            pPenBdr := Gdip_CreatePen(0xFF3B82F6, 1)
            pPenChk := Gdip_CreatePen(0xFFFFFFFF, 1.6)
            Gdip_FillRoundedRectangle(G, pBrush, 0, 0, 12, 12, 2)
            Gdip_DrawRoundedRectangle(G, pPenBdr, 0, 0, 12, 12, 2)
            Gdip_DrawLine(G, pPenChk, 2.8, 6.4, 5.4, 9.0)
            Gdip_DrawLine(G, pPenChk, 5.4, 9.0, 10.2, 3.4)
            Gdip_DeleteBrush(pBrush)
            Gdip_DeletePen(pPenBdr)
            Gdip_DeletePen(pPenChk)
        } else {
            pBrush := Gdip_BrushCreateSolid(0xFFFFFFFF)
            pPenBdr := Gdip_CreatePen(0xFF52525B, 1)
            Gdip_FillRoundedRectangle(G, pBrush, 0, 0, 12, 12, 2)
            Gdip_DrawRoundedRectangle(G, pPenBdr, 0, 0, 12, 12, 2)
            Gdip_DeleteBrush(pBrush)
            Gdip_DeletePen(pPenBdr)
        }
        hBmp := Gdip_CreateHBITMAPFromBitmap(pBmp, bgCol)
        Gdip_DeleteGraphics(G)
        Gdip_DisposeImage(pBmp)
        return hBmp
    }

    __New(guiObj, x, y, w, label, checked := 0, hidden := false, fontSize := "s8.5", bgHex := "121212") {
        this._bgHex := bgHex
        this._val := (checked = 1 || checked = "1" || checked = true) ? 1 : 0
        this._callbacks := []
        hidOpt := hidden ? " Hidden" : ""

        this.box := guiObj.Add("Picture", "x" x " y" (y + 3) " w13 h13" hidOpt, "HBITMAP:*" BlueCheckbox._GetBmp(this._val, this._bgHex))

        guiObj.SetFont(fontSize " w400 cFFFFFF", "Segoe UI")
        this.lbl := guiObj.Add("Text", "x" (x + 19) " y" y " w" (w - 19) " h18 Background" bgHex " 0x200" hidOpt, label)

        this.box.OnEvent("Click", (*) => this._Toggle())
        this.box.OnEvent("DoubleClick", (*) => this._Toggle())
        this.lbl.OnEvent("Click", (*) => this._Toggle())
        this.lbl.OnEvent("DoubleClick", (*) => this._Toggle())
    }
    _Toggle() {
        this.Value := this._val ? 0 : 1
        for cb in this._callbacks {
            cb(this)
        }
    }
    OnEvent(evt, fn) {
        if (evt = "Click")
            this._callbacks.Push(fn)
    }
    Value {
        get => this._val
        set {
            v := (value = 1 || value = "1" || value = true) ? 1 : 0
            if (this._val = v)
                return
            this._val := v
            this.box.Value := "HBITMAP:*" BlueCheckbox._GetBmp(v, this._bgHex)
        }
    }
    Visible {
        get => this.box.Visible
        set {
            this.box.Visible := value
            this.lbl.Visible := value
        }
    }
}

global MainGui := Gui("-Caption +Border +LastFound")
MainGui.BackColor := "121212"

global SystemHwnds := Map()

sysBar1 := MainGui.Add("Progress", "x0 y3 w700 h39 Disabled Background0A0A0A", 0)
SystemHwnds[sysBar1.Hwnd] := true

MainGui.SetFont("s11 w300 cFFFFFF", "Segoe UI")
if FileExist(IconPath) {
    global sysIcon := MainGui.Add("Picture", "BackgroundTrans x20 y12 w20 h20", IconPath)
    SystemHwnds[sysIcon.Hwnd] := true
}

global GuiTitleCtrl := MainGui.Add("Text", "x50 y12 w142 h25 BackgroundTrans", "Ultimate Macro | TDS")
SystemHwnds[GuiTitleCtrl.Hwnd] := true

MainGui.SetFont("s8.5 w400 c71717A", "Segoe UI")
global version_text := MainGui.Add("Text", "x196 y15 w64 h20 BackgroundTrans", "v" ver)
SystemHwnds[version_text.Hwnd] := true

global UpdateLabel := MainGui.Add("Text", "x372 y12 w218 h25 Right 0x200 Background0A0A0A", "Check for updates")
UpdateLabel.OnEvent("Click", (*) => Updater.OnClick())
SystemHwnds[UpdateLabel.Hwnd] := true
Updater.Init(UpdateLabel)

MainGui.SetFont("s11 w400 cFFFFFF", "Marlett")
global BtnMin   := MainGui.Add("Text", "x600 y12 w30 h25 Center BackgroundTrans", "0")
BtnMin.OnEvent("Click", MinimizeWindow)
SystemHwnds[BtnMin.Hwnd] := true

MainGui.SetFont("s11 w400 c888888", "Marlett")
sysDot := MainGui.Add("Text", "x630 y12 w30 h25 Center Disabled BackgroundTrans", "1")
SystemHwnds[sysDot.Hwnd] := true

MainGui.SetFont("s11 w400 cFFFFFF", "Marlett")
global BtnClose := MainGui.Add("Text", "x660 y12 w30 h25 Center BackgroundTrans", "r")
BtnClose.OnEvent("Click", CloseWindow)
SystemHwnds[BtnClose.Hwnd] := true

sysLine1 := MainGui.Add("Progress", "x0 y42 w700 h1 Disabled Background222222", 0)
SystemHwnds[sysLine1.Hwnd] := true

MainGui.SetFont("s10 w400 cA1A1AA", "Segoe UI")
global HoverTab := []
global TabCtrl  := []
global HoverEffect := []
global HoverMeta := Map()
RegisterHover(UpdateLabel, "0A0A0A", "71717A", "0A0A0A", "FFFFFF", "Norm", "Norm")
RegisterHover(ctrl, bg := "1E1E24", fg := "FFFFFF", hoverBg := "0E0E11", hoverFg := "FFFFFF", normW := "Norm", hoverW := "Bold") {
    global HoverEffect, HoverMeta
    HoverEffect.Push(ctrl)
    HoverMeta[ctrl.Hwnd] := {bg: bg, fg: fg, hoverBg: hoverBg, hoverFg: hoverFg, normW: normW, hoverW: hoverW}
}

ReadIniBool(file, section, key, defaultVal := 0) {
    raw := Trim(IniRead(file, section, key, String(defaultVal)))
    return (raw = "1" || raw = "true" || raw = "ON") ? 1 : 0
}

ReadIniInt(file, section, key, defaultVal := 0) {
    raw := Trim(IniRead(file, section, key, String(defaultVal)))
    return IsInteger(raw) ? Integer(raw) : defaultVal
}

GetOcrLangCode() {
    static cachedLang := ""
    if (cachedLang != "")
        return cachedLang
    try {
        raw := OCR.GetAvailableLanguages()
        langs := IsObject(raw) ? raw : StrSplit(raw, ["`n", "`r", ","], " `t")
        firstEn := ""
        for l in langs {
            l := Trim(l)
            if (l = "")
                continue
            if (l = "en-US") {
                cachedLang := "en-US"
                return cachedLang
            }
            if (firstEn = "" && SubStr(l, 1, 2) = "en")
                firstEn := l
        }
        if (firstEn != "") {
            cachedLang := firstEn
            return cachedLang
        }
        for l in langs {
            l := Trim(l)
            if (l != "") {
                cachedLang := l
                return cachedLang
            }
        }
    }
    cachedLang := "en-US"
    return cachedLang
}

DebouncedCheckWebhook(*) {
    global WebhookLinkCtrl
    CheckWebhookLink(WebhookLinkCtrl)
    SaveDiscordSettingsQuiet()
}

DebouncedCheckVip(*) {
    global VipLinkCtrl
    CheckVipLink(VipLinkCtrl)
    SaveAllSettingsQuiet()
}

UpdateToolsStatus(*) {
    global ToolsCards, CurrentTab, MainGui
    if !IsSet(ToolsCards) || !IsSet(MainGui) || !MainGui
        return
    if (CurrentTab != "Tab4" || !DllCall("IsWindowVisible", "Ptr", MainGui.Hwnd)) {
        SetTimer(UpdateToolsStatus, 0)
        return
    }
    prevTitleMode := A_TitleMatchMode
    prevDetect := A_DetectHiddenWindows
    SetTitleMatchMode(2)
    DetectHiddenWindows(true)
    try {
        for item in ToolsCards {
            running := WinExist(item.script " ahk_class AutoHotkey") ? 1 : 0
            if (item.isRunning != running) {
                item.isRunning := running
                item.btn.Value := running ? "Focus Window" : "Launch Tool"
                item.btn.Redraw()
            }
        }
    } finally {
        SetTitleMatchMode(prevTitleMode)
        DetectHiddenWindows(prevDetect)
    }
}

SetTutorialStatusColor(ctrl, state) {
    static colorCache := Map()
    if (colorCache.Has(ctrl.Hwnd) && colorCache[ctrl.Hwnd] = state)
        return
    colorCache[ctrl.Hwnd] := state
    col := (state = 1) ? "c06D6A0" : (state = 0 ? "cEF4444" : "cFFFFFF")
    ctrl.SetFont(col)
    ctrl.Redraw()
}

ReadRobloxXmlValue(xmlText, nameAttr) {
    if (xmlText != "" && RegExMatch(xmlText, '<(?:token|int|bool|float|string)\s+name="' nameAttr '">([^<]*)</(?:token|int|bool|float|string)>', &m))
        return Trim(m[1])
    return ""
}

_SetRobloxXmlValue(xmlText, tagType, nameAttr, newVal, &changed := false) {
    pattern := '(<' tagType '\s+name="' nameAttr '">)[^<]*(</' tagType '>)'
    if (RegExMatch(xmlText, pattern, &m)) {
        if (m[0] = m[1] newVal m[2])
            return xmlText
        changed := true
        return RegExReplace(xmlText, pattern, "$1" newVal "$2",, 1)
    }
    if (InStr(xmlText, "</Properties>")) {
        changed := true
        ins := "    <" tagType ' name="' nameAttr '">' newVal "</" tagType ">`r`n"
        return RegExReplace(xmlText, "(</Properties>)", ins "$1",, 1)
    }
    return xmlText
}

_ResolutionStatus(w, h) {
    if (w <= 0 || h <= 0)
        return { ok: false, text: "Unknown" }
    ratio := w / h
    if (Abs(ratio - 16 / 9) <= 0.03)
        label := "16:9"
    else if (Abs(ratio - 1.6) <= 0.03)
        label := "16:10"
    else if (Abs(ratio - 21 / 9) <= 0.1)
        label := "21:9"
    else if (Abs(ratio - 4 / 3) <= 0.03)
        label := "4:3"
    else
        label := Round(ratio, 2) ":1"
    return { ok: (label = "16:9" && w >= 1280 && h >= 720), text: w "x" h " (" label ")" }
}

_CanSetResolution1080p() {
    dm := Buffer(220, 0)
    i := 0
    Loop {
        NumPut("UShort", 220, dm, 68)
        if (!DllCall("User32\EnumDisplaySettingsW", "Ptr", 0, "Int", i, "Ptr", dm.Ptr))
            break
        if (NumGet(dm, 172, "UInt") = 1920 && NumGet(dm, 176, "UInt") = 1080)
            return true
        i++
    }
    return false
}

_SetPrimaryResolution1080p() {
    try {
        dm := Buffer(220, 0)
        NumPut("UShort", 220, dm, 68)
        if (!DllCall("User32\EnumDisplaySettingsW", "Ptr", 0, "Int", -1, "Ptr", dm.Ptr))
            return false
        if (NumGet(dm, 172, "UInt") = 1920 && NumGet(dm, 176, "UInt") = 1080)
            return true

        NumPut("UInt", 0x180000, dm, 72)
        NumPut("UInt", 1920, dm, 172)
        NumPut("UInt", 1080, dm, 176)

        if (DllCall("User32\ChangeDisplaySettingsW", "Ptr", dm.Ptr, "UInt", 2, "Int") != 0) {
            bestMode := 0, bestHz := 0, i := 0
            probe := Buffer(220, 0)
            Loop {
                NumPut("UShort", 220, probe, 68)
                if (!DllCall("User32\EnumDisplaySettingsW", "Ptr", 0, "Int", i, "Ptr", probe.Ptr))
                    break
                if (NumGet(probe, 172, "UInt") = 1920 && NumGet(probe, 176, "UInt") = 1080 && NumGet(probe, 168, "UInt") = 32) {
                    hz := NumGet(probe, 184, "UInt")
                    if (hz >= bestHz) {
                        bestHz := hz
                        bestMode := Buffer(220, 0)
                        DllCall("RtlMoveMemory", "Ptr", bestMode.Ptr, "Ptr", probe.Ptr, "UPtr", 220)
                    }
                }
                i++
            }
            if (!bestMode)
                return false
            dm := bestMode
            NumPut("UInt", 0x180000, dm, 72)
        }

        res := DllCall("User32\ChangeDisplaySettingsW", "Ptr", dm.Ptr, "UInt", 1, "Int")
        if (res = 0) {
            Sleep(250)
            return true
        }
    } catch {
        return false
    }
    return false
}

_DisableTaskbarAutoHide() {
    try {
        abd := Buffer(A_PtrSize = 8 ? 48 : 36, 0)
        NumPut("UInt", abd.Size, abd, 0)
        tbState := DllCall("Shell32\SHAppBarMessage", "UInt", 0x4, "Ptr", abd.Ptr, "UPtr")
        if ((tbState & 1) = 0)
            return true

        if (hTray := WinExist("ahk_class Shell_TrayWnd"))
            NumPut("Ptr", hTray, abd, A_PtrSize = 8 ? 8 : 4)
        NumPut("Ptr", tbState & ~1, abd, A_PtrSize = 8 ? 40 : 32)
        DllCall("Shell32\SHAppBarMessage", "UInt", 0xA, "Ptr", abd.Ptr, "UPtr")
        Sleep(150)

        checkAbd := Buffer(abd.Size, 0)
        NumPut("UInt", checkAbd.Size, checkAbd, 0)
        newState := DllCall("Shell32\SHAppBarMessage", "UInt", 0x4, "Ptr", checkAbd.Ptr, "UPtr")
        return ((newState & 1) = 0)
    } catch {
        return false
    }
}

_CollectAutoFixRobloxXmlTodo(env, xml, includeMissing := false) {
    todo := []
    addIfNeeded := (cond, tag, attr, val, label) => (cond ? todo.Push({tag: tag, attr: attr, val: val, label: label}) : "")

    camNeed := (env.camOk = 0) || (includeMissing && env.camOk = -1)
    gfxNeed := (env.gfxOk = 0) || (includeMissing && env.gfxOk = -1)
    fpsNeed := (env.fpsOk = 0) || (includeMissing && env.fpsOk = -1)
    txtNeed := (env.textSizeOk = 0) || (includeMissing && env.textSizeOk = -1)
    navNeed := (env.navOk = 0) || (includeMissing && env.navOk = -1)
    fsCur := ReadRobloxXmlValue(xml, "Fullscreen")
    winXmlNeed := (fsCur != "" && fsCur != "false") || (includeMissing && fsCur = "")

    addIfNeeded(camNeed, "token", "ComputerCameraMovementMode", "0", "Camera Mode")
    addIfNeeded(gfxNeed, "token", "SavedQualityLevel", "1", "Graphics")
    addIfNeeded(winXmlNeed, "bool", "Fullscreen", "false", "Window Mode")
    addIfNeeded(fpsNeed, "int", "FramerateCap", "60", "Max FPS")
    addIfNeeded(txtNeed, "token", "PreferredTextSize", "1", "Text Size")
    addIfNeeded(navNeed, "bool", "UiNavigationKeyBindEnabled", "true", "UI Navigation")
    return todo
}

FixAllRobloxSettingsTool(*) {
    _RunUnifiedFixAll(0, false)
}

_IsPidElevated(pid) {
    if (!pid)
        return -1
    hProc := DllCall("Kernel32\OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", pid, "Ptr")
    if (!hProc)
        return (A_LastError = 5) ? 1 : -1
    hTok := 0, elev := -1
    try {
        if (DllCall("Advapi32\OpenProcessToken", "Ptr", hProc, "UInt", 0x0008, "Ptr*", &hTok)) {
            buf := Buffer(4, 0), retLen := 0
            if (DllCall("Advapi32\GetTokenInformation", "Ptr", hTok, "Int", 20, "Ptr", buf.Ptr, "UInt", 4, "UInt*", &retLen))
                elev := NumGet(buf, 0, "UInt") ? 1 : 0
            DllCall("Kernel32\CloseHandle", "Ptr", hTok)
        }
    } finally {
        DllCall("Kernel32\CloseHandle", "Ptr", hProc)
    }
    return elev
}

_CheckHdrEnabled() {
    numPaths := 0, numModes := 0
    try {
        if (DllCall("User32\GetDisplayConfigBufferSizes", "UInt", 2, "UInt*", &numPaths, "UInt*", &numModes) != 0 || numPaths = 0)
            return -1
        paths := Buffer(numPaths * 72, 0)
        modes := Buffer(numModes * 64, 0)
        if (DllCall("User32\QueryDisplayConfig", "UInt", 2, "UInt*", &numPaths, "Ptr", paths.Ptr, "UInt*", &numModes, "Ptr", modes.Ptr, "Ptr", 0) != 0)
            return -1
        hdrOn := 0
        Loop numPaths {
            off := (A_Index - 1) * 72
            pkt := Buffer(32, 0)
            NumPut("Int", 9, pkt, 0)
            NumPut("UInt", 32, pkt, 4)
            NumPut("Int64", NumGet(paths, off + 20, "Int64"), pkt, 8)
            NumPut("UInt", NumGet(paths, off + 28, "UInt"), pkt, 16)
            if (DllCall("User32\DisplayConfigGetDeviceInfo", "Ptr", pkt.Ptr) = 0) {
                if (NumGet(pkt, 20, "UInt") & 2)
                    hdrOn := 1
            }
        }
        return hdrOn
    } catch {
        return -1
    }
}

_CheckNightLightOn() {
    nlHex := ""
    try nlHex := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\DefaultAccount\Current\default$windows.data.bluelightreduction.bluelightreductionstate\windows.data.bluelightreduction.bluelightreductionstate", "Data")
    if (nlHex = "")
        return -1
    return RegExMatch(nlHex, "i)43420100.{10,}?434201001000") ? 1 : 0
}

_FindConflictingMultiClientTool() {
    multiTools := "RobloxAccountManager.exe,Roblox Account Manager.exe,RAM.exe,RobloxMulti.exe,MultiRoblox.exe,MultipleRoblox.exe,Multiple Roblox.exe"
    Loop Parse, multiTools, "," {
        if ProcessExist(A_LoopField)
            return A_LoopField
    }
    return ""
}

_CollectTutorialEnvStatus(forceOcrCheck := false) {
    global MainGui
    static cachedOcrOk := false, cachedOcrLang := "", cachedOcrList := ""
    static cachedXmlTime := "", cachedXmlSize := -1, cachedRbxXml := ""
    static cachedSelfElev := -1

    physW := 0, physH := 0
    try {
        hDC := DllCall("User32\GetDC", "Ptr", 0, "Ptr")
        if (hDC) {
            physW := DllCall("Gdi32\GetDeviceCaps", "Ptr", hDC, "Int", 118, "Int")
            physH := DllCall("Gdi32\GetDeviceCaps", "Ptr", hDC, "Int", 117, "Int")
            DllCall("User32\ReleaseDC", "Ptr", 0, "Ptr", hDC)
        }
    }
    if (physW <= 0 || physH <= 0) {
        physW := A_ScreenWidth
        physH := A_ScreenHeight
    }
    resInfo := _ResolutionStatus(physW, physH)
    resOk := resInfo.ok ? 1 : 0

    dpi := 0
    try {
        hMon := DllCall("User32\MonitorFromWindow", "Ptr", MainGui.Hwnd, "UInt", 2, "Ptr")
        if (hMon && !DllCall("Shcore\GetDpiForMonitor", "Ptr", hMon, "Int", 0, "UInt*", &dpiX := 0, "UInt*", &dpiY := 0)) {
            if (dpiX > 0)
                dpi := dpiX
        }
    }
    if (dpi <= 0)
        dpi := A_ScreenDPI
    rbxDpi := 0
    if (hRbx := GetRobloxHWND()) {
        try rbxDpi := DllCall("User32\GetDpiForWindow", "Ptr", hRbx, "UInt")
    }
    scalePct := Round(dpi * 100 / 96)
    scaleOk := (dpi = 96 && (rbxDpi = 0 || rbxDpi = 96)) ? 1 : 0

    if (!cachedOcrOk || forceOcrCheck) {
        ocrOk := false
        ocrLang := ""
        ocrList := []
        try {
            rawLangs := OCR.GetAvailableLanguages()
            langs := IsObject(rawLangs) ? rawLangs : StrSplit(rawLangs, ["`n", "`r", ","], " `t")
            for l in langs {
                l := Trim(l)
                if (l = "")
                    continue
                ocrList.Push(l)
                if (ocrLang = "" && SubStr(l, 1, 2) = "en") {
                    ocrOk := true
                    ocrLang := l
                }
                if (l = "en-US")
                    ocrLang := "en-US"
            }
        }
        cachedOcrOk := ocrOk
        cachedOcrLang := ocrLang
        cachedOcrList := Join(ocrList, ", ")
    }

    taskOk := -1
    try {
        abd := Buffer(A_PtrSize = 8 ? 48 : 36, 0)
        NumPut("UInt", abd.Size, abd, 0)
        tbState := DllCall("Shell32\SHAppBarMessage", "UInt", 0x4, "Ptr", abd.Ptr, "UPtr")
        taskOk := ((tbState & 1) = 0) ? 1 : 0
    }

    rbxXml := ""
    rbxSettingsPath := EnvGet("LOCALAPPDATA") "\Roblox\GlobalBasicSettings_13.xml"
    if (FileExist(rbxSettingsPath)) {
        curXmlTime := "", curXmlSize := -1
        try curXmlTime := FileGetTime(rbxSettingsPath, "M")
        try curXmlSize := FileGetSize(rbxSettingsPath)
        if (forceOcrCheck || curXmlTime = "" || curXmlTime != cachedXmlTime || curXmlSize != cachedXmlSize) {
            try {
                cachedRbxXml := FileRead(rbxSettingsPath, "UTF-8")
                cachedXmlTime := curXmlTime
                cachedXmlSize := curXmlSize
            }
        }
        rbxXml := cachedRbxXml
    } else {
        cachedXmlTime := "", cachedXmlSize := -1, cachedRbxXml := ""
    }

    camVal := ReadRobloxXmlValue(rbxXml, "ComputerCameraMovementMode")
    camOk := (camVal = "") ? -1 : ((camVal = "0" || camVal = "1") ? 1 : 0)

    gfxVal := ReadRobloxXmlValue(rbxXml, "SavedQualityLevel")
    gfxOk := (gfxVal = "") ? -1 : ((gfxVal = "1") ? 1 : 0)

    fpsVal := ReadRobloxXmlValue(rbxXml, "FramerateCap")
    fpsOk := (fpsVal = "") ? -1 : ((fpsVal = "60" || fpsVal = "-1" || fpsVal = "0") ? 1 : 0)

    textSizeVal := ReadRobloxXmlValue(rbxXml, "PreferredTextSize")
    textSizeOk := (textSizeVal = "") ? -1 : ((textSizeVal = "1") ? 1 : 0)

    navVal := ReadRobloxXmlValue(rbxXml, "UiNavigationKeyBindEnabled")
    navOk := (navVal = "") ? -1 : ((navVal = "true") ? 1 : 0)

    winOk := -1
    winModeStr := "Unknown"
    if (hwnd := WinExist("Roblox ahk_exe RobloxPlayerBeta.exe")) {
        try {
            WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " hwnd)
            WinGetClientPos(&cx, &cy, &cw, &ch, "ahk_id " hwnd)
            style := WinGetStyle("ahk_id " hwnd)
            isBorderlessFs := (cy - wy < 10 && cx <= 0 && cy <= 0 && cw >= physW && ch >= physH) || ((style & 0x00C00000) = 0)
            winOk := isBorderlessFs ? 0 : 1
            winModeStr := isBorderlessFs ? "Fullscreen / Borderless" : "Windowed (" cw "x" ch ")"
        }
    } else {
        fsVal := ReadRobloxXmlValue(rbxXml, "Fullscreen")
        if (fsVal != "") {
            winOk := (fsVal = "false") ? 1 : 0
            winModeStr := (fsVal = "false") ? "Windowed (XML)" : "Fullscreen (XML)"
        }
    }

    if (cachedSelfElev = -1)
        cachedSelfElev := _IsPidElevated(DllCall("Kernel32\GetCurrentProcessId", "UInt"))
    selfElev := cachedSelfElev
    rbxElev := -1
    rbxMonDpi := 0
    sameMon := true
    hRbxMon := 0
    hMainMon := 0
    try hMainMon := DllCall("User32\MonitorFromWindow", "Ptr", MainGui.Hwnd, "UInt", 2, "Ptr")
    if (hRbx := GetRobloxHWND()) {
        try {
            rbxPid := WinGetPID("ahk_id " hRbx)
            rbxElev := _IsPidElevated(rbxPid)
        }
        try {
            hRbxMon := DllCall("User32\MonitorFromWindow", "Ptr", hRbx, "UInt", 2, "Ptr")
            if (hRbxMon && hMainMon)
                sameMon := (hRbxMon = hMainMon)
            if (hRbxMon && !DllCall("Shcore\GetDpiForMonitor", "Ptr", hRbxMon, "Int", 0, "UInt*", &mDpiX := 0, "UInt*", &mDpiY := 0)) {
                if (mDpiX > 0)
                    rbxMonDpi := mDpiX
            }
        }
    }
    uipiOk := (rbxElev = 1 && selfElev = 0) ? 0 : 1
    monOk := (!hRbx || ((rbxMonDpi = 0 || rbxMonDpi = 96) && (rbxDpi = 0 || rbxDpi = 96) && sameMon)) ? 1 : 0
    hdrOn := _CheckHdrEnabled()
    nightLightOn := _CheckNightLightOn()
    colorDistortOk := (hdrOn = 1 || nightLightOn = 1) ? 0 : 1
    conflictProc := _FindConflictingMultiClientTool()
    conflictOk := (conflictProc = "") ? 1 : 0

    return {
        physW: physW, physH: physH, resOk: resOk, resText: resInfo.text,
        dpi: dpi, rbxDpi: rbxDpi, scalePct: scalePct, scaleOk: scaleOk,
        ocrOk: cachedOcrOk ? 1 : 0, ocrLang: cachedOcrLang, ocrList: cachedOcrList,
        taskOk: taskOk,
        camVal: camVal, camOk: camOk,
        gfxVal: gfxVal, gfxOk: gfxOk,
        fpsVal: fpsVal, fpsOk: fpsOk,
        textSizeVal: textSizeVal, textSizeOk: textSizeOk,
        navVal: navVal, navOk: navOk,
        winOk: winOk, winModeStr: winModeStr,
        selfElev: selfElev, rbxElev: rbxElev, uipiOk: uipiOk,
        rbxMonDpi: rbxMonDpi, sameMon: sameMon, monOk: monOk,
        hdrOn: hdrOn, nightLightOn: nightLightOn, colorDistortOk: colorDistortOk,
        conflictProc: conflictProc, conflictOk: conflictOk
    }
}

UpdateTutorialStatus(forceCheck := false, *) {
    global CurrentTab, MainGui
    global Tut_Win_ResV, Tut_Win_ScaleV, Tut_Win_LangV, Tut_Win_TaskV, Tut_ToolsHint
    global Tut_Rbx_CamV, Tut_Rbx_GfxV, Tut_Rbx_WinV, Tut_Rbx_FpsV, Tut_Rbx_TextV, Tut_Rbx_NavV

    if !IsSet(MainGui) || !MainGui || !IsSet(Tut_Win_ResV)
        return
    if (CurrentTab != "Tab5" || !DllCall("IsWindowVisible", "Ptr", MainGui.Hwnd)) {
        SetTimer(UpdateTutorialStatus, 0)
        return
    }

    env := _CollectTutorialEnvStatus(forceCheck)
    SetTutorialStatusColor(Tut_Win_ResV, env.resOk)
    if (Tut_Win_ResV.Value != env.resText) {
        Tut_Win_ResV.Value := env.resText
        Tut_Win_ResV.Redraw()
    }
    SetTutorialStatusColor(Tut_Win_ScaleV, env.scaleOk)
    SetTutorialStatusColor(Tut_Win_LangV, env.ocrOk)
    SetTutorialStatusColor(Tut_Win_TaskV, env.taskOk)
    SetTutorialStatusColor(Tut_Rbx_CamV, env.camOk)
    SetTutorialStatusColor(Tut_Rbx_GfxV, env.gfxOk)
    SetTutorialStatusColor(Tut_Rbx_FpsV, env.fpsOk)
    SetTutorialStatusColor(Tut_Rbx_TextV, env.textSizeOk)
    SetTutorialStatusColor(Tut_Rbx_NavV, env.navOk)
    SetTutorialStatusColor(Tut_Rbx_WinV, env.winOk)

    if (IsSet(Tut_ToolsHint)) {
        hintMsg := "Restart your PC after changing the display scale  •  Tests require the TDS lobby"
        hintCol := "c71717A"
        if (env.uipiOk = 0) {
            hintMsg := "WARNING: Roblox is Admin but Macro is not (inputs blocked!)"
            hintCol := "cEF4444"
        } else if (env.conflictOk = 0) {
            hintMsg := "WARNING: Close conflicting multi-client tool (" env.conflictProc ")"
            hintCol := "cEF4444"
        } else if (env.monOk = 0) {
            hintMsg := "WARNING: Roblox monitor/DPI mismatch (" (env.rbxMonDpi > 0 ? env.rbxMonDpi " DPI" : "different display") ")"
            hintCol := "cEF4444"
        } else if (env.colorDistortOk = 0) {
            hintMsg := "WARNING: " (env.hdrOn = 1 ? "Windows HDR" : "Night Light") " is ON (may break color/image detect)"
            hintCol := "cFFB703"
        }
        if (Tut_ToolsHint.Value != hintMsg) {
            Tut_ToolsHint.Value := hintMsg
            Tut_ToolsHint.SetFont(hintCol)
            Tut_ToolsHint.Redraw()
        }
    }
}

_WaitCancellable(ms, cancelFn := 0, stepMs := 50) {
    if (ms <= 0)
        return !(cancelFn && cancelFn())
    endT := A_TickCount + ms
    Loop {
        if (cancelFn && cancelFn())
            return false
        rem := endT - A_TickCount
        if (rem <= 0)
            return true
        Sleep(Min(stepMs, rem))
    }
}

_MinimizeMainGuiForTest() {
    global MainGui
    try {
        if (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd)) {
            if (WinGetMinMax("ahk_id " MainGui.Hwnd) != -1)
                MainGui.Minimize()
        }
    }
}

_CleanupTutorialTestUi() {
    global MainGui, RunningStrategy, LogLines, DebugConsole
    if (!RunningStrategy) {
        LogLines := []
        if (DebugConsole = "1" || DebugConsole = 1)
            UpdateOverlay()
        else
            HideDebugConsole()
        SetTimer(CheckPopups, 0)
    }
    try {
        if (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd)) {
            if (WinGetMinMax("ahk_id " MainGui.Hwnd) = -1)
                MainGui.Restore()
            MainGui.Show("NA")
        }
    }
}

_ShowTutorialResult(title, text, iconType := "") {
    _CleanupTutorialTestUi()
    ModernMsgBox(title, text, "OK", iconType)
}

RunTutorialRobloxTool(btnCtrl, idleLabel, countdownPrefix, activeLabel, actionFn, launchIfClosed := false, notFoundTitle := "", notFoundMsg := "") {
    global RunningStrategy
    static states := Map()

    if (!states.Has(btnCtrl.Hwnd))
        states[btnCtrl.Hwnd] := { phase: "idle", countdown: 0, cancelled: false, timerFn: "", execFn: "" }
    state := states[btnCtrl.Hwnd]

    if (RunningStrategy)
        return

    _IsCancelled(*) {
        return state.cancelled || RunningStrategy
    }

    _StopCountdown() {
        if (state.timerFn) {
            SetTimer(state.timerFn, 0)
            state.timerFn := ""
        }
        state.countdown := 0
    }

    _ResetIdle() {
        state.phase := "idle"
        state.cancelled := false
        if (IsObject(btnCtrl))
            btnCtrl.Value := idleLabel
    }

    if (state.phase = "countdown") {
        _StopCountdown()
        _ResetIdle()
        return
    }

    if (state.phase = "activating" || state.phase = "running") {
        if (!state.cancelled) {
            state.cancelled := true
            btnCtrl.Value := "Cancelling..."
        }
        return
    }

    hwnd := GetRobloxHWND()
    if (!hwnd) {
        if (!launchIfClosed) {
            ModernMsgBox(notFoundTitle, notFoundMsg, "OK", "WARNING")
            return
        }
        state.phase := "running"
        state.cancelled := false
        btnCtrl.Value := activeLabel
        state.execFn := _Execute.Bind(false)
        SetTimer(state.execFn, -1)
        return
    }

    state.phase := "activating"
    state.cancelled := false
    btnCtrl.Value := activeLabel
    state.execFn := _ActivateAndRun.Bind(hwnd)
    SetTimer(state.execFn, -1)

    _ActivateAndRun(targetHwnd) {
        state.execFn := ""
        _MinimizeMainGuiForTest()
        Sleep(40)
        ActivateRoblox()

        activated := false
        Loop 12 {
            if (_IsCancelled() || !IsObject(btnCtrl)) {
                _CleanupTutorialTestUi()
                _ResetIdle()
                return
            }
            if (WinActive("ahk_id " targetHwnd)) {
                activated := true
                break
            }
            if (A_Index = 4 || A_Index = 8)
                ActivateRoblox()
            Sleep(50)
        }

        if (activated) {
            if (!_WaitCancellable(120, _IsCancelled)) {
                _CleanupTutorialTestUi()
                _ResetIdle()
                return
            }
            _Execute(true)
            return
        }

        if (_IsCancelled() || !IsObject(btnCtrl)) {
            _CleanupTutorialTestUi()
            _ResetIdle()
            return
        }

        state.phase := "countdown"
        state.countdown := 3
        btnCtrl.Value := countdownPrefix " in 3s (Cancel)"
        state.timerFn := _Tick
        SetTimer(state.timerFn, 1000)
    }

    _Tick() {
        if (state.phase != "countdown" || _IsCancelled() || !IsObject(btnCtrl)) {
            _StopCountdown()
            _CleanupTutorialTestUi()
            _ResetIdle()
            return
        }
        state.countdown -= 1
        if (state.countdown < 0) {
            _StopCountdown()
            _CleanupTutorialTestUi()
            _ResetIdle()
            return
        }
        if (state.countdown > 0) {
            btnCtrl.Value := countdownPrefix " in " state.countdown "s (Cancel)"
            return
        }
        _StopCountdown()
        _Execute(true)
    }

    _Execute(hasWindow) {
        state.execFn := ""
        if (_IsCancelled()) {
            _CleanupTutorialTestUi()
            _ResetIdle()
            return
        }
        state.phase := "running"
        btnCtrl.Value := activeLabel
        try {
            if (hasWindow) {
                _MinimizeMainGuiForTest()
                h := GetRobloxHWND()
                if (h) {
                    ActivateRoblox()
                    Loop 6 {
                        if (_IsCancelled() || WinActive("ahk_id " h))
                            break
                        Sleep(40)
                    }
                    if (_WaitCancellable(80, _IsCancelled))
                        actionFn(true, _IsCancelled)
                } else if (launchIfClosed && !_IsCancelled()) {
                    actionFn(false, _IsCancelled)
                }
            } else if (launchIfClosed && !_IsCancelled()) {
                actionFn(false, _IsCancelled)
            }
        } finally {
            _CleanupTutorialTestUi()
            _ResetIdle()
        }
    }
}

_GetRobloxDpiNotice() {
    hwnd := GetRobloxHWND()
    if (!hwnd)
        return ""
    try {
        rbxDpi := DllCall("User32\GetDpiForWindow", "Ptr", hwnd, "UInt")
        if (rbxDpi > 0 && rbxDpi != 96)
            return "`nRoblox Window DPI: " rbxDpi " (" Round(rbxDpi * 100 / 96) "% — 100% / 96 DPI required)"
    }
    return ""
}

_PrepareTutorialRobloxTest(btnCtrl, toolTitle, hasWindow, cancelFn, resetLabel, allowOpenOnTimeout := false, runPopups := true, requireLobby := false) {
    global DefaultMouseSpeed, MouseDelay
    SetDefaultMouseSpeed(DefaultMouseSpeed)
    SetMouseDelay(MouseDelay)
    _IsCancelled() => (cancelFn && cancelFn())
    if (_IsCancelled())
        return false
    _MinimizeMainGuiForTest()
    needLaunch := !hasWindow
    if (hasWindow && requireLobby) {
        if (!ActivateExistingRobloxLobby(2000, cancelFn)) {
            if (_IsCancelled())
                return false
            btnCtrl.Value := "Restarting Roblox..."
            CloseRoblox()
            if (_IsCancelled())
                return false
            needLaunch := true
        }
    }
    if (needLaunch) {
        btnCtrl.Value := "Opening Roblox..."
        if (!RunRoblox(false, cancelFn)) {
            if (_IsCancelled())
                return false
            if (allowOpenOnTimeout && GetRobloxHWND())
                return true
            btnCtrl.Value := resetLabel
            _CleanupTutorialTestUi()
            ModernMsgBox(toolTitle, "Failed to launch Roblox or detect the TDS lobby before the timeout.`n`nTip: If you recently changed the display scale to 100%, restart your PC and try again.", "OK", "WARNING")
            return false
        }
        if (_IsCancelled())
            return false
        btnCtrl.Value := "Testing..."
        if (!_WaitCancellable(300, _IsCancelled))
            return false
    } else if (!requireLobby) {
        hwnd := GetRobloxHWND()
        if (hwnd) {
            ExitFullScreen()
            try {
                if (WinGetMinMax("ahk_id " hwnd) != 1)
                    WinMaximize("ahk_id " hwnd)
            }
        }
    }
    if (_IsCancelled())
        return false
    if (!GetRobloxHWND()) {
        btnCtrl.Value := resetLabel
        _CleanupTutorialTestUi()
        ModernMsgBox(toolTitle, "The Roblox window was not found before testing.", "OK", "WARNING")
        return false
    }
    ActivateRoblox()
    if (_IsCancelled())
        return false
    if (runPopups) {
        CheckPopups(false)
        if (_IsCancelled())
            return false
    }
    return true
}

_PollImageSearch(imgPath, x1, y1, wSearch, hSearch, minScore, timeoutMs, sleepMs, isCancelledFn, minScale := 0.0, maxScale := 0.0, &bestScore := 0.0, strictGt := false) {
    bestScore := 0.0
    startT := A_TickCount
    Loop {
        if (isCancelledFn())
            return { status: "cancelled", score: bestScore }
        res := AdvancedImageSearch(imgPath, x1, y1, wSearch, hSearch, minScale, maxScale)
        if (isCancelledFn())
            return { status: "cancelled", score: bestScore }
        if (res.HasProp("score") && IsNumber(res.score) && res.score > bestScore)
            bestScore := res.score
        passed := (res.status = "success") && (strictGt ? (res.score > minScore) : (res.score >= minScore))
        if (passed)
            return res
        if (A_TickCount - startT >= timeoutMs)
            return { status: "failed", score: bestScore }
        if (sleepMs > 0 && !_WaitCancellable(sleepMs, isCancelledFn))
            return { status: "cancelled", score: bestScore }
    }
}

_HoldKeyCancellable(keyScan, holdMs, isCancelledFn) {
    SendEvent("{" keyScan " down}")
    try {
        return _WaitCancellable(holdMs, isCancelledFn)
    } finally {
        SendEvent("{" keyScan " up}")
    }
}

RunTestPlayTool(*) {
    global Tut_BtnTestPlay
    RunTutorialRobloxTool(
        Tut_BtnTestPlay, "Test Play Button", "Testing", "Testing...",
        _RunPlayTest, true
    )
}

_RunPlayTest(hasWindow, cancelFn := 0) {
    global Tut_BtnTestPlay, RunningStrategy
    _IsTestCancelled() => (cancelFn && cancelFn())
    try {
        if (!_PrepareTutorialRobloxTest(Tut_BtnTestPlay, "Test Play Button", hasWindow, cancelFn, "Test Play Button", true))
            return

        getRobloxPos(,, &rw, &rh)
        if (rw < 200 || rh < 200) {
            Tut_BtnTestPlay.Value := "Test Play Button"
            _ShowTutorialResult("Test Play Button", "Roblox client area is too small or minimized (" rw "x" rh ").", "WARNING")
            return
        }

        x1 := Round(rw * 0.25), y1 := Round(rh * 0.66)
        wSearch := Round(rw * 0.75), hSearch := Round(rh * 0.34)
        bestScore := 0.0
        resPlay := _PollImageSearch("Resources\Play.png", x1, y1, wSearch, hSearch, 0.65, 3000, 300, _IsTestCancelled, 0.0, 0.0, &bestScore, true)
        if (_IsTestCancelled() || resPlay.status = "cancelled")
            return

        if (resPlay.status != "success") {
            wideScore := 0.0, wideX := 0, wideY := 0
            resWide := AdvancedImageSearch("Resources\Play.png", 0, 0, rw, rh, 0.5, 1.6)
            if (_IsTestCancelled())
                return
            if (resWide.HasProp("score") && IsNumber(resWide.score)) {
                wideScore := resWide.score
                if (resWide.HasProp("x"))
                    wideX := resWide.x, wideY := resWide.y
            }

            Tut_BtnTestPlay.Value := "Test Play Button"
            msg := "Failed: Could not find Resources\Play.png (score > 0.65 required).`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "Best Lobby ROI score: " Round(bestScore, 3)
            if (wideScore > 0.65)
                msg .= "`nFull-Screen Scan: (" wideX ", " wideY ") score=" Round(wideScore, 3) " (outside normal ROI/scale)"
            else if (wideScore > bestScore)
                msg .= "`nBest Full-Screen score: " Round(wideScore, 3)
            msg .= _GetRobloxDpiNotice()
                . "`n`nTroubleshooting:`n"
                . "• Make sure you are in the TDS Lobby with the Play button visible.`n"
                . "• If Display Scale was recently changed to 100%, restart your PC and try again."
            _ShowTutorialResult("Test Play Button", msg, "WARNING")
            return
        }

        ClickRobloxUI(resPlay.x, resPlay.y)
        if (!_WaitCancellable(350, _IsTestCancelled))
            return

        modeImgs := ["SpecialMode.png", "Easy.png", "Casual.png", "Intermediate.png", "Molten.png", "Fallen.png", "Hardcore.png"]
        modeDetected := false
        matchedModeImg := "", matchedModeScore := 0.0
        bestModeImg := "None", bestModeScore := 0.0

        modeStart := A_TickCount
        Loop {
            if (_IsTestCancelled())
                return
            getRobloxPos(,, &rw, &rh)
            for mImg in modeImgs {
                if (_IsTestCancelled())
                    return
                resM := AdvancedImageSearch("Resources\" mImg, 0, 0, rw, rh)
                if (resM.HasProp("score") && IsNumber(resM.score) && resM.score > bestModeScore) {
                    bestModeScore := resM.score
                    bestModeImg := mImg
                }
                if (resM.status = "success" && resM.score >= 0.65) {
                    modeDetected := true
                    matchedModeImg := mImg
                    matchedModeScore := resM.score
                    break 2
                }
            }
            if (A_TickCount - modeStart >= 4500)
                break
            if (!_WaitCancellable(300, _IsTestCancelled))
                return
        }

        Tut_BtnTestPlay.Value := "Test Play Button"
        if (modeDetected) {
            msg := "Success! Play button clicked and Game Mode selection screen detected.`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "Play.png Click: (" resPlay.x ", " resPlay.y ") score=" Round(resPlay.score, 3) "`n"
                . "Game Mode Screen: " matchedModeImg " score=" Round(matchedModeScore, 3)
            _ShowTutorialResult("Test Play Button", msg)
        } else {
            msg := "Failed: Clicked Resources\Play.png at (" resPlay.x ", " resPlay.y ") [score=" Round(resPlay.score, 3) "], "
                . "but the Game Mode selection screen was NOT detected (>= 0.65 required).`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "Best Mode Match: " bestModeImg " score=" Round(bestModeScore, 3)
                . _GetRobloxDpiNotice()
                . "`n`nTip: If Display Scale was recently changed to 100%, restart your PC and try again."
            _ShowTutorialResult("Test Play Button", msg, "WARNING")
        }
    } finally {
        _CleanupTutorialTestUi()
    }
}

_RunMapDetectCore(btnCtrl, stagePrefix, isCancelledFn, logSteps := false) {
    global SC_E
    r := {
        cancelled: false, ok: false, failedStep: "", failDetail: "", failScore: -1, w: 0, h: 0,
        playOk: false, playScore: 0.0,
        easyOk: false, easyScore: 0.0,
        soloOk: false, soloScore: 0.0,
        readyOk: false, readyScore: 0.0,
        overrideOk: false, overrideNote: "Not run",
        enterOk: false, enterNote: "Not run",
        alignOk: false,
        mapOk: false, mapScore: 0.0
    }
    _SetStage(s) {
        if (IsObject(btnCtrl))
            btnCtrl.Value := (stagePrefix != "" ? stagePrefix " " : "") s
        if (logSteps)
            LogToConsole("[Test All] " s)
    }
    _Abort(stepName, detail, score := -1) {
        r.failedStep := stepName
        r.failDetail := detail
        r.failScore := score
        if (logSteps)
            LogToConsole("[Test All] FAILED (" stepName "): " detail (score >= 0 ? " [best=" Round(score, 3) "]" : ""))
        return r
    }

    getRobloxPos(,, &w, &h)
    r.w := w, r.h := h
    if (w < 200 || h < 200)
        return _Abort("Init", "Roblox client area too small or minimized (" w "x" h ").")

    _SetStage("Play...")
    x1 := Round(w * 0.25), y1 := Round(h * 0.66)
    x2 := Round(w * 0.75), y2 := Round(h * 0.34)
    resPlay := _PollImageSearch("Resources\Play.png", x1, y1, x2, y2, 0.65, 5000, 200, isCancelledFn, 0.0, 0.0, &playBest, true)
    if (isCancelledFn() || resPlay.status = "cancelled") {
        r.cancelled := true
        return r
    }
    r.playScore := playBest
    if (resPlay.status != "success")
        return _Abort("Play Button", "Could not find Resources\Play.png (score > 0.65 required).", playBest)
    r.playOk := true
    r.playScore := resPlay.score

    LowerGraphics()
    if (!_WaitCancellable(50, isCancelledFn)) {
        r.cancelled := true
        return r
    }
    ClickRobloxUI(resPlay.x, resPlay.y)
    if (!_WaitCancellable(500, isCancelledFn)) {
        r.cancelled := true
        return r
    }

    _SetStage("Easy...")
    easyBest := 0.0
    resEasy := _PollImageSearch("Resources\Easy.png", 0, 0, w, h, 0.70, 4000, 150, isCancelledFn, 0.0, 0.0, &easyBest)
    if (isCancelledFn() || resEasy.status = "cancelled") {
        r.cancelled := true
        return r
    }
    if (resEasy.status != "success") {
        resPlayRetry := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
        if (resPlayRetry.status = "success" && resPlayRetry.score > 0.65) {
            ClickRobloxUI(resPlayRetry.x, resPlayRetry.y)
        } else {
            MouseMove(Round(w * 0.5), Round(h * 0.5))
            Send("{WheelUp 5}")
        }
        if (!_WaitCancellable(500, isCancelledFn)) {
            r.cancelled := true
            return r
        }
        resEasy := _PollImageSearch("Resources\Easy.png", 0, 0, w, h, 0.70, 5000, 150, isCancelledFn, 0.0, 0.0, &easyBest)
        if (isCancelledFn() || resEasy.status = "cancelled") {
            r.cancelled := true
            return r
        }
    }
    r.easyScore := easyBest
    if (resEasy.status != "success")
        return _Abort("Easy Mode", "Could not find Resources\Easy.png (score >= 0.70 required).", easyBest)
    r.easyOk := true
    r.easyScore := resEasy.score
    ClickRobloxUI(resEasy.x, resEasy.y)
    if (!_WaitCancellable(300, isCancelledFn)) {
        r.cancelled := true
        return r
    }

    _SetStage("Solo...")
    resSolo := _PollImageSearch("Resources\Solo.png", 0, Round(h * 0.2), Round(w * 0.7), Round(h * 0.55), 0.70, 12000, 150, isCancelledFn, 0.0, 0.0, &soloBest)
    if (isCancelledFn() || resSolo.status = "cancelled") {
        r.cancelled := true
        return r
    }
    r.soloScore := soloBest
    if (resSolo.status != "success")
        return _Abort("Solo Button", "Could not find Resources\Solo.png (score >= 0.70 required).", soloBest)
    r.soloOk := true
    r.soloScore := resSolo.score
    ClickRobloxUI(resSolo.x, resSolo.y)

    _SetStage("Lobby...")
    if (!_WaitCancellable(6000, isCancelledFn)) {
        r.cancelled := true
        return r
    }
    resReady := _PollImageSearch("Resources\Ready.png", Round(w * 0.25), Round(h * 0.66), Round(w * 0.5), Round(h * 0.34), 0.70, 53000, 150, isCancelledFn, 0.6, 1.7, &readyBest)
    if (isCancelledFn() || resReady.status = "cancelled") {
        r.cancelled := true
        return r
    }
    r.readyScore := readyBest
    if (resReady.status != "success")
        return _Abort("Lobby Load", "Timed out waiting for Map Vote Lobby (Resources\Ready.png, score >= 0.70 required).", readyBest)
    r.readyOk := true
    r.readyScore := resReady.score

    getRobloxPos(,, &w, &h)
    r.w := w, r.h := h
    readyBtnX := Round(w * 0.5)
    readyBtnY := resReady.y

    _SetStage("Dead Ahead...")
    closeChat(false)
    eFound := false, eBest := 0.0
    Loop 3 {
        if (isCancelledFn()) {
            r.cancelled := true
            return r
        }
        ActivateRoblox()
        resetCharacter()
        if (!_WaitCancellable(7500, isCancelledFn)) {
            r.cancelled := true
            return r
        }
        AlignCamera(false, false, false, isCancelledFn)
        if (isCancelledFn()) {
            r.cancelled := true
            return r
        }
        if (!_HoldKeyCancellable("sc01f", 1900, isCancelledFn) || !_WaitCancellable(700, isCancelledFn)
            || !_HoldKeyCancellable("sc01e", 1800, isCancelledFn) || !_WaitCancellable(700, isCancelledFn)) {
            r.cancelled := true
            return r
        }
        getRobloxPos(,, &w, &h)
        resE := _PollImageSearch("Resources\e_prompt.png", 0, 0, w, h, 0.75, 450, 150, isCancelledFn, 1.0, 1.0, &eBest)
        if (isCancelledFn() || resE.status = "cancelled") {
            r.cancelled := true
            return r
        }
        if (resE.status = "success") {
            eFound := true
            break
        }
    }
    if (!eFound) {
        r.overrideNote := "E prompt not found (" Round(eBest, 3) ")"
        return _Abort("Map Override (Booth)", "Could not detect Resources\e_prompt.png at map override booth (score >= 0.75 required).", eBest)
    }

    if (!_HoldKeyCancellable(SC_E, 1000, isCancelledFn) || !_WaitCancellable(500, isCancelledFn)) {
        r.cancelled := true
        return r
    }
    getRobloxPos(,, &w, &h)
    resBar := _PollImageSearch("Resources\searchbar.png", Round(w * 0.1), 0, Round(w * 0.6), h, 0.60, 1000, 450, isCancelledFn, 0.5, 1.5, &barBest)
    if (isCancelledFn() || resBar.status = "cancelled") {
        r.cancelled := true
        return r
    }
    if (resBar.status != "success") {
        r.overrideNote := "searchbar.png not found (" Round(barBest, 3) ")"
        return _Abort("Map Override (Search)", "Could not find Resources\searchbar.png in map override menu (score >= 0.60 required).", barBest)
    }

    Click(resBar.x, resBar.y)
    if (!_WaitCancellable(120, isCancelledFn)) {
        r.cancelled := true
        return r
    }
    SendText("Dead Ahead")

    changedMap := false
    Loop 2 {
        if (!_WaitCancellable(300, isCancelledFn)) {
            r.cancelled := true
            return r
        }
        Click(resBar.x - ScaleX(90), resBar.y + ScaleY(80))
        if (!_WaitCancellable(400, isCancelledFn)) {
            r.cancelled := true
            return r
        }
        Loop 2 {
            if (isCancelledFn()) {
                r.cancelled := true
                return r
            }
            if (PixelSearch(&gx, &gy, Round(w * 0.2), Round(h * 0.24), Round(w * 0.7), Round(h * 0.3), 0x00EC00, 3)) {
                changedMap := true
                break 2
            }
            if (!_WaitCancellable(200, isCancelledFn)) {
                r.cancelled := true
                return r
            }
        }
        if (A_Index = 1 && ReadMessage(["already", "current", "rotation"])) {
            resVeto := AdvancedImageSearch("Resources\Veto.png", 0, 0, w, h, 0.5, 1.5)
            if (resVeto.status == "success" && resVeto.score > 0.65)
                ClickRobloxUI(resVeto.x, resVeto.y)
            else
                ClickRobloxUI(ScaleX(1152), ScaleY(834))
            if (!_WaitCancellable(300, isCancelledFn) || !_HoldKeyCancellable(SC_E, 760, isCancelledFn) || !_WaitCancellable(400, isCancelledFn)) {
                r.cancelled := true
                return r
            }
            continue
        }
        break
    }
    if (!changedMap) {
        r.overrideNote := "0x00EC00 not confirmed"
        return _Abort("Map Override (Dead Ahead)", "Typed 'Dead Ahead' and clicked result, but override confirmation (0x00EC00) was not detected.")
    }
    r.overrideOk := true
    r.overrideNote := "Confirmed (0x00EC00)"

    _SetStage("Entering...")
    if (!_WaitCancellable(200, isCancelledFn)) {
        r.cancelled := true
        return r
    }
    ActivateRoblox()
    if (!_WaitCancellable(100, isCancelledFn)
        || !_HoldKeyCancellable("sc020", 1800, isCancelledFn) || !_WaitCancellable(200, isCancelledFn)
        || !_HoldKeyCancellable("sc01f", 1680, isCancelledFn) || !_WaitCancellable(300, isCancelledFn)
        || !_HoldKeyCancellable("sc020", 1500, isCancelledFn) || !_WaitCancellable(600, isCancelledFn)) {
        r.cancelled := true
        return r
    }

    getRobloxPos(,, &w, &h)
    resPadE := _PollImageSearch("Resources\e_prompt.png", 0, 0, w, h, 0.65, 450, 150, isCancelledFn, 0.6, 1.5, &padEBest)
    if (isCancelledFn() || resPadE.status = "cancelled") {
        r.cancelled := true
        return r
    }
    if (resPadE.status != "success") {
        if (!_HoldKeyCancellable("sc01e", 300, isCancelledFn)) {
            r.cancelled := true
            return r
        }
        resPadE := _PollImageSearch("Resources\e_prompt.png", 0, 0, w, h, 0.65, 450, 150, isCancelledFn, 0.6, 1.5, &padEBest)
        if (isCancelledFn() || resPadE.status = "cancelled") {
            r.cancelled := true
            return r
        }
        if (resPadE.status != "success") {
            r.enterNote := "Pad E prompt missing (" Round(padEBest, 3) ")"
            return _Abort("Enter Match Pad", "Could not detect ready pad E prompt (score >= 0.65 required).", padEBest)
        }
    }

    if (!_HoldKeyCancellable(SC_E, 800, isCancelledFn) || !_WaitCancellable(150, isCancelledFn)) {
        r.cancelled := true
        return r
    }
    Click(readyBtnX, readyBtnY)

    _SetStage("Loading...")
    matchLoaded := false
    loadStart := A_TickCount
    Loop {
        if (isCancelledFn()) {
            r.cancelled := true
            return r
        }
        getRobloxPos(,, &w, &h)
        if (PixelSearch(&fx, &fy, Round(w * 0.4), Round(h * 0.05), Round(w * 0.7), Round(h * 0.35), 0x2BEB00, 2)) {
            matchLoaded := true
            break
        }
        if (A_TickCount - loadStart >= 40000)
            break
        if (!_WaitCancellable(100, isCancelledFn)) {
            r.cancelled := true
            return r
        }
    }
    if (!matchLoaded) {
        r.enterNote := "0x2BEB00 load timeout"
        return _Abort("Match Load", "Timed out waiting for Dead Ahead match to load (green Ready button pixel 0x2BEB00).")
    }
    r.enterOk := true
    r.enterNote := "Loaded (0x2BEB00)"

    _SetStage("Verifying...")
    AlignCamera(false, false, false, isCancelledFn)
    if (isCancelledFn()) {
        r.cancelled := true
        return r
    }
    r.alignOk := (GetRobloxHWND() != 0)

    getRobloxPos(,, &w, &h)
    r.w := w, r.h := h
    mapBest := 0.0
    resMap := _PollImageSearch("Resources\Maps\Dead Ahead.png", 0, 0, w, h, 0.62, 3000, 1000, isCancelledFn, 0.0, 0.0, &mapBest, true)
    if (isCancelledFn() || resMap.status = "cancelled") {
        r.cancelled := true
        return r
    }
    r.mapScore := mapBest
    if (resMap.status = "success") {
        r.mapScore := resMap.score
        r.mapOk := true
        r.ok := true
        if (logSteps)
            LogToConsole("[Test All] Dead Ahead verified! score=" Round(resMap.score, 3))
    } else {
        _Abort("Map Verify", "Entered match, but Resources\Maps\Dead Ahead.png did NOT match (> 0.62 required).", mapBest)
    }
    return r
}

RunTestMapDetectTool(*) {
    global Tut_BtnTestMap
    RunTutorialRobloxTool(
        Tut_BtnTestMap, "Test Map Detect", "Testing", "Testing...",
        _RunMapDetectTest, true
    )
}

_RunMapDetectTest(hasWindow, cancelFn := 0) {
    global Tut_BtnTestMap, RunningStrategy
    _IsTestCancelled() => (cancelFn && cancelFn())
    try {
        if (!_PrepareTutorialRobloxTest(Tut_BtnTestMap, "Test Map Detect", hasWindow, cancelFn, "Test Map Detect", false))
            return

        res := _RunMapDetectCore(Tut_BtnTestMap, "Map:", _IsTestCancelled)
        if (res.cancelled || _IsTestCancelled())
            return

        Tut_BtnTestMap.Value := "Test Map Detect"
        if (res.ok) {
            msg := "Success! Entered Dead Ahead (Easy) and verified the loaded map.`n`n"
                . "Client Size: " res.w "x" res.h "`n"
                . "Play.png: score=" Round(res.playScore, 3) "`n"
                . "Easy.png: score=" Round(res.easyScore, 3) "`n"
                . "Solo.png: score=" Round(res.soloScore, 3) "`n"
                . "Ready.png: score=" Round(res.readyScore, 3) "`n"
                . "Dead Ahead.png: score=" Round(res.mapScore, 3) " (> 0.62 required)`n`n"
                . "Stopped right before gameplay camera align."
            _ShowTutorialResult("Test Map Detect", msg)
        } else {
            msg := "Failed at " res.failedStep ".`n`n" res.failDetail "`nClient Size: " res.w "x" res.h
            if (res.failScore >= 0)
                msg .= "`nBest Score: " Round(res.failScore, 3)
            msg .= _GetRobloxDpiNotice()
                . "`n`nTip: Make sure Display Scale is 100% (restart PC after changing) and Graphics = 1."
            _ShowTutorialResult("Test Map Detect", msg, "WARNING")
        }
    } finally {
        _CleanupTutorialTestUi()
    }
}

_ExecutePlaytimeRewardCheck(isCancelledFn, logSteps := false) {
    res := {
        cancelled: false, ok: false, closed: false, w: 0, h: 0,
        hasRedDot: false, giftX: 0, giftY: 0,
        openReason: "", claimedIter: 0, closeSummary: ""
    }

    hasRedDot := _DetectPlaytimeRedDot(&pX, &pY, &w, &h)
    res.hasRedDot := hasRedDot
    res.w := w, res.h := h
    if (w < 200 || h < 200)
        return res

    openReason := ""
    openedMenu := _IsRewardMenuOpen(&openReason, false)
    giftX := w - 290, giftY := pY + 32
    res.giftX := giftX, res.giftY := giftY

    if (!openedMenu) {
        if (logSteps)
            LogToConsole("[Test All] Opening Playtime Reward modal...")
        ClickRobloxUI(giftX, giftY)
        if (!_WaitCancellable(550, isCancelledFn)) {
            res.cancelled := true
            return res
        }
        Loop 8 {
            if (isCancelledFn()) {
                res.cancelled := true
                return res
            }
            if (_IsRewardMenuOpen(&openReason, (A_Index = 4 || A_Index = 8))) {
                openedMenu := true
                break
            }
            if (!_WaitCancellable(200, isCancelledFn)) {
                res.cancelled := true
                return res
            }
        }
    }

    if (!openedMenu) {
        getRobloxPos(&pX, &pY, &w, &h)
        giftX := w - 290, giftY := pY + 32
        res.giftX := giftX, res.giftY := giftY
        ClickRobloxUI(giftX, giftY)
        if (!_WaitCancellable(500, isCancelledFn)) {
            res.cancelled := true
            return res
        }
        Loop 8 {
            if (isCancelledFn()) {
                res.cancelled := true
                return res
            }
            if (_IsRewardMenuOpen(&openReason, (A_Index = 4 || A_Index = 8))) {
                openedMenu := true
                break
            }
            if (!_WaitCancellable(200, isCancelledFn)) {
                res.cancelled := true
                return res
            }
        }
    }

    if (!openedMenu) {
        if (logSteps)
            LogToConsole("[Test All] Playtime Reward modal was not detected; attempting cleanup.")
        res.closed := _CloseRewardModal()
        return res
    }

    if (logSteps) {
        LogToConsole("[Test All] Playtime Reward modal opened (" openReason "). Checking Claim...")
        if (!_WaitCancellable(450, isCancelledFn)) {
            res.cancelled := true
            return res
        }
    }
    res.openReason := openReason
    res.claimedIter := _TryClaimOpenPlaytimeRewards(isCancelledFn, logSteps)
    if (isCancelledFn()) {
        res.cancelled := true
        return res
    }

    closeInfo := ""
    rcClose := _FindRewardCloseBtn(&closeInfo)
    res.closed := _CloseRewardModal()
    res.closeSummary := (rcClose.status = "success") ? (closeInfo " score=" Round(rcClose.score, 3)) : "Fallback gift/coord close"
    if (logSteps) {
        LogToConsole("[Test All] Playtime Reward modal " (res.closed ? "closed cleanly." : "close could not be confirmed!"))
        if (!_WaitCancellable(550, isCancelledFn)) {
            res.cancelled := true
            return res
        }
    }
    res.ok := true
    return res
}

RunTestPlaytimeRewardTool(*) {
    global Tut_BtnTestReward
    RunTutorialRobloxTool(
        Tut_BtnTestReward, "Test Playtime Reward", "Testing", "Testing...",
        _RunPlaytimeRewardTest, true
    )
}

_RunPlaytimeRewardTest(hasWindow, cancelFn := 0) {
    global Tut_BtnTestReward, RunningStrategy
    _IsTestCancelled() => (cancelFn && cancelFn())
    try {
        if (!_PrepareTutorialRobloxTest(Tut_BtnTestReward, "Test Playtime Reward", hasWindow, cancelFn, "Test Playtime Reward"))
            return

        res := _ExecutePlaytimeRewardCheck(_IsTestCancelled, false)
        if (res.cancelled || _IsTestCancelled())
            return

        Tut_BtnTestReward.Value := "Test Playtime Reward"
        if (res.w < 200 || res.h < 200) {
            _ShowTutorialResult("Test Playtime Reward", "Roblox client area is too small or minimized (" res.w "x" res.h ").", "WARNING")
            return
        }
        if (res.ok) {
            msg := (res.closed ? "Success! Playtime Reward modal opened and closed cleanly." : "Playtime Reward modal opened, but closing could not be confirmed.") "`n`n"
                . "Client Size: " res.w "x" res.h "`n"
                . "Red-Dot Detected: " (res.hasRedDot ? "Yes" : "No") "`n"
                . "Modal Detected Via: " res.openReason "`n"
                . "Rewards Claimed: " (res.claimedIter > 0 ? res.claimedIter " claim(s) processed" : "0 (none currently ready)") "`n"
                . "Close Detection: " res.closeSummary
            _ShowTutorialResult("Test Playtime Reward", msg, res.closed ? "" : "WARNING")
        } else {
            msg := "Failed: Clicked Gift icon at (" res.giftX ", " res.giftY "), but Playtime Reward modal did not open.`n`n"
                . "Client Size: " res.w "x" res.h "`n"
                . "Red-Dot Detected: " (res.hasRedDot ? "Yes" : "No")
                . _GetRobloxDpiNotice()
                . "`n`nTroubleshooting:`n"
                . "• Make sure you are in the TDS Lobby (Playtime gift icon visible at top-right).`n"
                . "• If Display Scale was recently changed to 100%, restart your PC and try again."
            _ShowTutorialResult("Test Playtime Reward", msg, "WARNING")
        }
    } finally {
        _CleanupTutorialTestUi()
    }
}

_FormatSettingsReportLines(env) {
    lines := ""
    lines .= "[WINDOWS SETTINGS (4)]`r`n"
    lines .= "Display Resolution = " (env.resOk = 1 ? "TRUE (" env.physW "x" env.physH ")" : "INCORRECT (" env.physW "x" env.physH ", expected a 16:9 resolution of at least 1280x720; 1920x1080 is recommended)") "`r`n"
    if (env.scaleOk = 1) {
        lines .= "Display Scale = TRUE (100% / 96 DPI)`r`n"
    } else {
        dpiDetail := env.scalePct "% / " env.dpi " DPI"
        if (env.rbxDpi > 0 && env.rbxDpi != env.dpi)
            dpiDetail .= ", Roblox DPI=" env.rbxDpi
        lines .= "Display Scale = INCORRECT (" dpiDetail ", expected 100% / 96 DPI)`r`n"
    }
    lines .= "Language (OCR) = " (env.ocrOk = 1 ? "TRUE (" env.ocrLang ")" : "INCORRECT (English OCR missing; available: " (env.ocrList != "" ? env.ocrList : "None") ")") "`r`n"
    lines .= "Taskbar = " (env.taskOk = 1 ? "TRUE (Always Visible)" : (env.taskOk = 0 ? "INCORRECT (Auto-Hide ON, expected Always Visible)" : "INCORRECT (Unable to read taskbar state)")) "`r`n`r`n"

    lines .= "[ROBLOX SETTINGS (6)]`r`n"
    lines .= "Camera Mode = " (env.camOk = 1 ? "TRUE (Default)" : (env.camOk = 0 ? "INCORRECT (Value=" env.camVal ", expected Default [0/1])" : "INCORRECT (Not set / GlobalBasicSettings_13.xml missing)")) "`r`n"
    lines .= "Graphics = " (env.gfxOk = 1 ? "TRUE (1 / Lowest)" : (env.gfxOk = 0 ? "INCORRECT (Level " env.gfxVal ", expected 1 / Lowest)" : "INCORRECT (Not set / XML missing)")) "`r`n"
    lines .= "Window Mode = " (env.winOk = 1 ? "TRUE (" env.winModeStr ")" : "INCORRECT (" env.winModeStr ", expected Windowed)") "`r`n"
    lines .= "Max FPS = " (env.fpsOk = 1 ? "TRUE (" (env.fpsVal = "60" ? "60 FPS" : "Default") ")" : (env.fpsOk = 0 ? "INCORRECT (" env.fpsVal " FPS, expected 60 or Default)" : "INCORRECT (Not set / XML missing)")) "`r`n"
    lines .= "Text Size = " (env.textSizeOk = 1 ? "TRUE (Default)" : (env.textSizeOk = 0 ? "INCORRECT (Value=" env.textSizeVal ", expected Default [1])" : "INCORRECT (Not set / XML missing)")) "`r`n"
    lines .= "UI Navigation = " (env.navOk = 1 ? "TRUE (Enabled)" : (env.navOk = 0 ? "INCORRECT (Disabled [" env.navVal "], expected Enabled [true])" : "INCORRECT (Not set / XML missing)")) "`r`n`r`n"

    lines .= "[ENVIRONMENT & SAFETY CHECKS (4)]`r`n"
    elevStr := "Macro=" (env.selfElev = 1 ? "Admin" : (env.selfElev = 0 ? "User" : "Unknown"))
    if (env.rbxElev != -1)
        elevStr .= ", Roblox=" (env.rbxElev = 1 ? "Admin" : "User")
    lines .= "Admin / UIPI Match = " (env.uipiOk = 1 ? "TRUE (" elevStr ")" : "INCORRECT (" elevStr " — run Macro as Admin or Roblox non-Admin)") "`r`n"

    monDetail := (env.rbxMonDpi > 0 ? env.rbxMonDpi " DPI" : "N/A") ", SameMonitor=" (env.sameMon ? "Yes" : "No")
    lines .= "Monitor & DPI = " (env.monOk = 1 ? "TRUE (" monDetail ")" : "INCORRECT (" monDetail ", expected primary monitor 96 DPI)") "`r`n"

    hdrTxt := (env.hdrOn = 1 ? "ON" : (env.hdrOn = 0 ? "OFF" : "Unknown"))
    nlTxt := (env.nightLightOn = 1 ? "ON" : (env.nightLightOn = 0 ? "OFF" : "Unknown"))
    lines .= "Display Color (HDR / Night Light) = " (env.colorDistortOk = 1 ? "TRUE (HDR=" hdrTxt ", NightLight=" nlTxt ")" : "INCORRECT (HDR=" hdrTxt ", NightLight=" nlTxt " — disable for accurate pixel/image detection)") "`r`n"
    lines .= "Multi-Client Conflict = " (env.conflictOk = 1 ? "TRUE (None detected)" : "INCORRECT (" env.conflictProc " is running)") "`r`n"
    return lines
}

RunTestAllShareTool(*) {
    global Tut_BtnTestAll
    RunTutorialRobloxTool(
        Tut_BtnTestAll, "Test All && Share Settings", "Testing", "Testing All...",
        _RunTestAllShare, true
    )
}

_RunTestAllShare(hasWindow, cancelFn := 0) {
    global Tut_BtnTestAll, RunningStrategy, ver
    _IsTestCancelled() => (cancelFn && cancelFn())
    try {
        ShowDebugConsole()
        LogToConsole("[Test All] Starting full diagnostic suite...")
        if (!hasWindow)
            LogToConsole("[Test All] Launching Roblox / waiting for TDS Lobby...")

        if (!_PrepareTutorialRobloxTest(Tut_BtnTestAll, "Test All & Share Settings", hasWindow, cancelFn, "Test All && Share Settings", false, false, true)) {
            LogToConsole("[Test All] Aborted: Roblox window unavailable or cancelled.")
            return
        }

        getRobloxPos(,, &w, &h)

        Tut_BtnTestAll.Value := "Step 1: Daily Reward..."
        LogToConsole("[Test All] Step 1: Checking Daily Reward...")
        dailyLine := "TRUE (None present)"
        resDaily := _PollImageSearch("Resources\Claim.png", Round(w * 0.20), Round(h * 0.30), Round(w * 0.60), Round(h * 0.55), 0.65, 900, 250, _IsTestCancelled, 0.5, 1.5, &dailyBest)
        if (_IsTestCancelled() || resDaily.status = "cancelled")
            return
        if (resDaily.status != "success") {
            resDaily2 := AdvancedImageSearch("Resources\claimdailyreward.png", Round(w * 0.20), Round(h * 0.30), Round(w * 0.60), Round(h * 0.55), 0.5, 1.5)
            if (resDaily2.status = "success" && resDaily2.score >= 0.65)
                resDaily := resDaily2
        }
        if (resDaily.status = "success") {
            ClickRobloxUI(resDaily.x, resDaily.y)
            dailyLine := "TRUE (Claimed, score=" Round(resDaily.score, 3) ")"
            LogToConsole("[Test All] Daily Reward claimed (score=" Round(resDaily.score, 3) ").")
            if (!_WaitCancellable(600, _IsTestCancelled))
                return
            Loop 3 {
                if (_IsTestCancelled())
                    return
                resDC := AdvancedImageSearch("Resources\claimreward.png", Round(w * 0.20), Round(h * 0.35), Round(w * 0.60), Round(h * 0.55), 0.5, 1.5)
                if (resDC.status != "success" || resDC.score < 0.62)
                    resDC := AdvancedImageSearch("Resources\claim_c.png", Round(w * 0.20), Round(h * 0.35), Round(w * 0.60), Round(h * 0.55), 0.5, 1.5)
                if (resDC.status = "success" && resDC.score >= 0.62) {
                    ClickRobloxUI(resDC.x, resDC.y)
                    if (!_WaitCancellable(500, _IsTestCancelled))
                        return
                } else {
                    break
                }
            }
        } else {
            LogToConsole("[Test All] No Daily Reward popup found.")
        }
        CheckPopups(false)
        if (_IsTestCancelled() || !_WaitCancellable(700, _IsTestCancelled))
            return

        Tut_BtnTestAll.Value := "Step 2: Playtime Reward..."
        LogToConsole("[Test All] Step 2: Testing Playtime Reward...")
        ptRes := _ExecutePlaytimeRewardCheck(_IsTestCancelled, true)
        if (ptRes.cancelled || _IsTestCancelled())
            return
        ptLine := ptRes.ok
            ? "TRUE (" ptRes.openReason ", claimed=" ptRes.claimedIter ", closed=" (ptRes.closed ? "Yes" : "No") ")"
            : "INCORRECT (Playtime Reward modal did not open; redDot=" (ptRes.hasRedDot ? "Yes" : "No") ")"
        if (!_WaitCancellable(800, _IsTestCancelled))
            return

        Tut_BtnTestAll.Value := "Step 3: Tower Menu..."
        LogToConsole("[Test All] Step 3: Testing Tower Menu...")
        menuRes := OpenTowersMenu(false, _IsTestCancelled)
        if (_IsTestCancelled() || menuRes.cancelled)
            return
        if (menuRes.opened) {
            towerLine := "TRUE (items=" Round(menuRes.bestItemsScore, 3) ", close=" Round(menuRes.bestCloseScore, 3) ")"
            LogToConsole("[Test All] Tower Menu opened (items=" Round(menuRes.bestItemsScore, 3) ", close=" Round(menuRes.bestCloseScore, 3) "). Closing...")
            if (menuRes.closeX > 0) {
                ClickRobloxUI(menuRes.closeX, menuRes.closeY)
                if (!_WaitCancellable(500, _IsTestCancelled))
                    return
            }
        } else {
            towerLine := "INCORRECT (itemsScore=" Round(menuRes.bestItemsScore, 3) ", closeScore=" Round(menuRes.bestCloseScore, 3) ")"
            LogToConsole("[Test All] Tower Menu failed (items=" Round(menuRes.bestItemsScore, 3) ", close=" Round(menuRes.bestCloseScore, 3) ").")
            if (menuRes.itemsClicked) {
                rcClose := _PollImageSearch("Resources\close_items.png", Round(w * 0.2), 0, Round(w * 0.8), Round(h * 0.4), 0.70, 800, 200, _IsTestCancelled)
                if (_IsTestCancelled())
                    return
                if (rcClose.status = "success") {
                    ClickRobloxUI(rcClose.x, rcClose.y)
                    if (!_WaitCancellable(400, _IsTestCancelled))
                        return
                }
            }
        }

        if (!_WaitCancellable(700, _IsTestCancelled))
            return

        LogToConsole("[Test All] Step 4: Testing Play -> Easy -> Solo -> Dead Ahead -> Align -> Map Verify...")
        mapRes := _RunMapDetectCore(Tut_BtnTestAll, "Step 4:", _IsTestCancelled, true)
        if (mapRes.cancelled || _IsTestCancelled())
            return

        LogToConsole("[Test All] Collecting Windows & Roblox settings...")
        env := _CollectTutorialEnvStatus(true)

        _FmtStep(ok, okDetail, failStepName, r) {
            if (ok)
                return "TRUE (" okDetail ")"
            if (r.failedStep = failStepName)
                return "INCORRECT (" r.failDetail (r.failScore >= 0 ? " [best=" Round(r.failScore, 3) "]" : "") ")"
            return "SKIPPED (Stopped at " r.failedStep ")"
        }

        checks := [
            (SubStr(dailyLine, 1, 4) = "TRUE"),
            !!ptRes.ok,
            !!menuRes.opened,
            !!mapRes.playOk,
            !!mapRes.easyOk,
            (mapRes.soloOk && mapRes.readyOk),
            !!mapRes.overrideOk,
            !!mapRes.enterOk,
            (mapRes.enterOk && mapRes.alignOk),
            !!mapRes.mapOk,
            (env.resOk = 1),
            (env.scaleOk = 1),
            (env.ocrOk = 1),
            (env.taskOk = 1),
            (env.camOk = 1),
            (env.gfxOk = 1),
            (env.winOk = 1),
            (env.fpsOk = 1),
            (env.textSizeOk = 1),
            (env.navOk = 1),
            (env.uipiOk = 1),
            (env.monOk = 1),
            (env.colorDistortOk = 1),
            (env.conflictOk = 1)
        ]
        passedCount := 0
        for okItem in checks {
            if (okItem)
                passedCount += 1
        }
        totalCount := checks.Length
        allPassed := (passedCount = totalCount)

        report := "=== TDS MACRO TEST & SETTINGS REPORT ===`r`n"
        report .= "Version: v" ver " | Passed: " passedCount "/" totalCount " | Client Size: " mapRes.w "x" mapRes.h "`r`n`r`n"
        report .= "[TEST RESULTS]`r`n"
        report .= "Daily Reward = " dailyLine "`r`n"
        report .= "Playtime Reward = " ptLine "`r`n"
        report .= "Tower Menu = " towerLine "`r`n"
        report .= "Play Button Detection = " _FmtStep(mapRes.playOk, "score=" Round(mapRes.playScore, 3), "Play Button", mapRes) "`r`n"
        report .= "Easy Mode Select = " _FmtStep(mapRes.easyOk, "score=" Round(mapRes.easyScore, 3), "Easy Mode", mapRes) "`r`n"
        report .= "Solo & Lobby Load = " ((mapRes.soloOk && mapRes.readyOk) ? "TRUE (Solo=" Round(mapRes.soloScore, 3) ", Ready=" Round(mapRes.readyScore, 3) ")" : (mapRes.failedStep = "Solo Button" || mapRes.failedStep = "Lobby Load" ? "INCORRECT (" mapRes.failDetail " [best=" Round(mapRes.failScore, 3) "])" : "SKIPPED (Stopped at " mapRes.failedStep ")")) "`r`n"
        report .= "Map Override (Dead Ahead) = " ((mapRes.overrideOk) ? "TRUE (" mapRes.overrideNote ")" : (InStr(mapRes.failedStep, "Map Override") ? "INCORRECT (" mapRes.failDetail ")" : "SKIPPED (Stopped at " mapRes.failedStep ")")) "`r`n"
        report .= "Match Enter & Load = " ((mapRes.enterOk) ? "TRUE (" mapRes.enterNote ")" : (mapRes.failedStep = "Enter Match Pad" || mapRes.failedStep = "Match Load" ? "INCORRECT (" mapRes.failDetail ")" : "SKIPPED (Stopped at " mapRes.failedStep ")")) "`r`n"
        report .= "Camera Align = " (mapRes.enterOk ? (mapRes.alignOk ? "TRUE" : "INCORRECT") : "SKIPPED (Stopped at " mapRes.failedStep ")") "`r`n"
        report .= "Dead Ahead Map Verify = " _FmtStep(mapRes.mapOk, "score=" Round(mapRes.mapScore, 3), "Map Verify", mapRes) "`r`n`r`n"
        report .= _FormatSettingsReportLines(env)

        A_Clipboard := report
        Tut_BtnTestAll.Value := "Test All && Share Settings"
        LogToConsole("[Test All] Finished (" passedCount "/" totalCount " passed)! Report copied to clipboard.")
        if (!_WaitCancellable(700, _IsTestCancelled))
            return

        summaryMsg := (allPassed ? "All checks passed! (" passedCount "/" totalCount ") " : "Diagnostics finished (" passedCount "/" totalCount " passed, some checks need attention). ")
            . "The full report has been copied to your clipboard.`n`n"
            . "Playtime Reward: " (ptRes.ok ? "TRUE" : "INCORRECT") "`n"
            . "Tower Menu: " (menuRes.opened ? "TRUE" : "INCORRECT") "`n"
            . "Map Flow (Dead Ahead): " (mapRes.ok ? "TRUE (score=" Round(mapRes.mapScore, 3) ")" : "INCORRECT (" mapRes.failedStep ")") "`n"
            . "Safety (UIPI/Color/Conflict): " ((env.uipiOk = 1 && env.monOk = 1 && env.colorDistortOk = 1 && env.conflictOk = 1) ? "TRUE" : "CHECK REPORT") "`n`n"
            . "Press Ctrl+V to paste and share the report."
        _ShowTutorialResult("Test All & Share Settings", summaryMsg, allPassed ? "" : "WARNING")
    } finally {
        _CleanupTutorialTestUi()
    }
}

RunTestTimescaleTool(*) {
    global Tut_BtnTestTimescale
    RunTutorialRobloxTool(
        Tut_BtnTestTimescale, "Test Timescale", "Testing", "Testing...",
        _RunTimescaleTest, false,
        "Test Timescale", "Roblox window was not found. Please launch TDS and enter a match first."
    )
}

_RunTimescaleTest(hasWindow, cancelFn := 0) {
    global Tut_BtnTestTimescale
    _IsTestCancelled() => (cancelFn && cancelFn())
    navOpened := false
    try {
        if (!hasWindow || !_PrepareTutorialRobloxTest(Tut_BtnTestTimescale, "Test Timescale", true, cancelFn, "Test Timescale", false, false))
            return

        getRobloxPos(,, &rw, &rh)
        if (rw < 200 || rh < 200) {
            Tut_BtnTestTimescale.Value := "Test Timescale"
            _ShowTutorialResult("Test Timescale", "Roblox client area is too small or minimized (" rw "x" rh ").", "WARNING")
            return
        }

        ClickRobloxUI(Round(rw * 0.5), Round(rh * 0.5))
        if (!_WaitCancellable(150, _IsTestCancelled))
            return

        Send("{#}")
        Send("{sc02B}")
        navOpened := true
        Sleep(80)
        Loop 10 {
            if (_IsTestCancelled())
                return
            Send("{Down}")
            Sleep(15)
        }
        Loop 20 {
            if (_IsTestCancelled())
                return
            Send("{Left}")
            Sleep(15)
        }
        Send("{Right}")
        Sleep(25)
        Send("{Enter}")

        if (!_WaitCancellable(350, _IsTestCancelled))
            return

        resConfirm := AdvancedImageSearch("Resources/confirm.png", Round(rw * 0.25), Round(rh * 0.45), Round(rw * 0.50), Round(rh * 0.55))
        resMore := AdvancedImageSearch("Resources/GetMore.png", Round(rw * 0.25), Round(rh * 0.45), Round(rw * 0.50), Round(rh * 0.55))

        Send("{sc02B}")
        Send("{#}")
        navOpened := false

        confirmScore := (resConfirm.HasProp("score") && IsNumber(resConfirm.score)) ? resConfirm.score : 0.0
        moreScore := (resMore.HasProp("score") && IsNumber(resMore.score)) ? resMore.score : 0.0
        okConfirm := (resConfirm.status = "success" && confirmScore >= 0.67)
        okMore := (resMore.status = "success" && moreScore >= 0.67)

        rbxXml := ""
        try rbxXml := FileRead(EnvGet("LOCALAPPDATA") "\Roblox\GlobalBasicSettings_13.xml", "UTF-8")
        navVal := ReadRobloxXmlValue(rbxXml, "UiNavigationKeyBindEnabled")

        Tut_BtnTestTimescale.Value := "Test Timescale"
        if (okConfirm || okMore) {
            detectedName := okConfirm ? "confirm.png (Tickets available)" : "GetMore.png (Out of tickets prompt)"
            msg := "Success! Timescale UI was navigated and recognized without spending a ticket.`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "Detected: " detectedName "`n"
                . "confirm.png score: " Round(confirmScore, 3) " (>= 0.67)`n"
                . "GetMore.png score: " Round(moreScore, 3) " (>= 0.67)`n"
                . "UI Navigation XML: " (navVal != "" ? navVal : "Unknown")
            _ShowTutorialResult("Test Timescale", msg)
        } else {
            msg := "Failed: Could not detect Resources\confirm.png or GetMore.png (>= 0.67 required).`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "confirm.png best: " Round(confirmScore, 3) "`n"
                . "GetMore.png best: " Round(moreScore, 3) "`n"
                . "UI Navigation XML: " (navVal != "" ? navVal : "Unknown")
                . _GetRobloxDpiNotice()
                . "`n`nTroubleshooting:`n"
                . "• Run this test while inside an active TDS match (not Lobby).`n"
                . "• Enable 'UI Navigation Toggle' in Roblox Esc -> Settings."
            _ShowTutorialResult("Test Timescale", msg, "WARNING")
        }
    } finally {
        if (navOpened) {
            try Send("{sc02B}")
            try Send("{#}")
        }
        _CleanupTutorialTestUi()
    }
}

RunTestTowerUiTool(*) {
    global Tut_BtnTestTowerUi
    RunTutorialRobloxTool(
        Tut_BtnTestTowerUi, "Test Tower UI", "Testing", "Testing...",
        _RunTowerUiTest, false,
        "Test Tower UI", "Roblox window was not found. Please launch TDS, enter a match, and open a tower upgrade panel first."
    )
}

_RunTowerUiTest(hasWindow, cancelFn := 0) {
    global Tut_BtnTestTowerUi
    _IsTestCancelled() => (cancelFn && cancelFn())
    try {
        if (!hasWindow || !_PrepareTutorialRobloxTest(Tut_BtnTestTowerUi, "Test Tower UI", true, cancelFn, "Test Tower UI", false, false))
            return

        getRobloxPos(,, &rw, &rh)
        if (rw < 200 || rh < 200) {
            Tut_BtnTestTowerUi.Value := "Test Tower UI"
            _ShowTutorialResult("Test Tower UI", "Roblox client area is too small or minimized (" rw "x" rh ").", "WARNING")
            return
        }

        resV2 := { status: "failed", score: 0.0 }
        resV1 := { status: "failed", score: 0.0 }
        foundUi := waitForTowerUI(&resV2, &resV1, 1500)
        if (_IsTestCancelled())
            return

        resLeft := AdvancedImageSearch("Resources/TowerUI/left.png", 0, 0, Round(rw / 2), Round(rh / 1.3))
        v2Score := (IsObject(resV2) && resV2.HasProp("score") && IsNumber(resV2.score)) ? resV2.score : 0.0
        v1Score := (IsObject(resV1) && resV1.HasProp("score") && IsNumber(resV1.score)) ? resV1.score : 0.0
        leftScore := (IsObject(resLeft) && resLeft.HasProp("score") && IsNumber(resLeft.score)) ? resLeft.score : 0.0

        Tut_BtnTestTowerUi.Value := "Test Tower UI"
        if (foundUi) {
            modeDetected := (IsObject(resV2) && resV2.status == "success" && v2Score > 0.55)
                ? "Vertical Upgrades (Variant2.png)"
                : "Legacy Horizontal (Variant1.png — enable Prefer Vertical Upgrades!)"
            msg := "Tower UI detected!`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "Layout: " modeDetected "`n"
                . "Variant2.png (Vertical): " Round(v2Score, 3) " (> 0.55 required)`n"
                . "Variant1.png (Legacy): " Round(v1Score, 3) " (> 0.68)`n"
                . "Target Arrow (left.png): " Round(leftScore, 3) " (> 0.66)"
            isVertical := (IsObject(resV2) && resV2.status == "success" && v2Score > 0.55)
            _ShowTutorialResult("Test Tower UI", msg, isVertical ? "" : "WARNING")
        } else {
            msg := "No open Tower UI detected.`n`n"
                . "Client Size: " rw "x" rh "`n"
                . "Variant2.png best: " Round(v2Score, 3) " (> 0.55 required)`n"
                . "Variant1.png best: " Round(v1Score, 3) " (> 0.68 required)`n"
                . "Target Arrow (left.png): " Round(leftScore, 3)
                . _GetRobloxDpiNotice()
                . "`n`nTroubleshooting:`n"
                . "• Place or click an existing tower in-game so its upgrade panel is open on screen.`n"
                . "• Enable 'Prefer Vertical Upgrades' and set 'UI Scale' to 'LARGE' in TDS Settings."
            _ShowTutorialResult("Test Tower UI", msg, "WARNING")
        }
    } finally {
        _CleanupTutorialTestUi()
    }
}

RunTestTowersMenuTool(*) {
    global Tut_BtnTestTowers
    RunTutorialRobloxTool(
        Tut_BtnTestTowers, "Test Tower Menu", "Testing", "Testing...",
        _RunTowersMenuTest, true
    )
}

_RunTowersMenuTest(hasWindow, cancelFn := 0) {
    global Tut_BtnTestTowers, RunningStrategy
    _IsTestCancelled() => (cancelFn && cancelFn())
    try {
        if (!_PrepareTutorialRobloxTest(Tut_BtnTestTowers, "Test Tower Menu", hasWindow, cancelFn, "Test Tower Menu"))
            return
        menuRes := OpenTowersMenu(false, cancelFn)
        if (_IsTestCancelled() || menuRes.cancelled)
            return
        Tut_BtnTestTowers.Value := "Test Tower Menu"

        if (menuRes.opened) {
            msg := "Success! Towers menu opened.`n`n"
                . "Client Size: " menuRes.rw "x" menuRes.rh "`n"
                . "items.png Click: (" menuRes.itemsX ", " menuRes.itemsY ") score=" Round(menuRes.bestItemsScore, 3) "`n"
                . "close_items.png: (" menuRes.closeX ", " menuRes.closeY ") score=" Round(menuRes.bestCloseScore, 3)
            _ShowTutorialResult("Test Tower Menu", msg)
        } else if (!menuRes.itemsClicked) {
            msg := "Failed: Could not find Resources\items.png (score > 0.56 required).`n`n"
                . "Client Size: " menuRes.rw "x" menuRes.rh "`n"
                . "Best items.png score: " Round(menuRes.bestItemsScore, 3)
                . _GetRobloxDpiNotice()
                . "`n`nTip: If you recently changed Display Scale to 100%, restart your PC and try again."
            _ShowTutorialResult("Test Tower Menu", msg, "WARNING")
        } else {
            msg := "Failed: Clicked items.png at (" menuRes.itemsX ", " menuRes.itemsY ") [score=" Round(menuRes.bestItemsScore, 3) "], "
                . "but Resources\close_items.png was NOT detected (>= 0.85 required).`n`n"
                . "Client Size: " menuRes.rw "x" menuRes.rh "`n"
                . "Best close_items.png score: " Round(menuRes.bestCloseScore, 3)
                . _GetRobloxDpiNotice()
            _ShowTutorialResult("Test Tower Menu", msg, "WARNING")
        }
    } finally {
        _CleanupTutorialTestUi()
    }
}

ResetConfigTool(*) {
    global RunningStrategy, AppDataOpt, SettingsFile, StateFile, ver
    global VipLink, UseVipServer, VipMapSelection, AlreadyInGame, WebhookLink, WebhookLink2, WebhookUserID, WebhookEnabled, WebhookSepatateTriumphScreenshots
    global VipLinkCtrl, UseVipServerCtrl, VipMapSelectionCtrl, AlreadyInGameCtrl, WebhookLinkCtrl, WebhookLinkCtrl2, WebhookUserIDCtrl, WebhookEnabledCtrl, WebhookSepatateTriumphScreenshotsCtrl
    global Strategy1Path, Strategy1Ctrl, AutoEquip, AutoEquipCtrl, ScrollDownForMap, ScrollDownForMapCtrl, ScrollDownAmount, ScrollDownAmountCtrl, HardcoreMapSelection, HardcoreMapSelectionCtrl
    global TimeScaleMode, TimeScaleModeCtrl, UseTimeScale, TimeScaleMultiplier, TimescaleDepleted
    global SendCurrCtrl, DebugLogsCtrl, WebhookScreenshotsCtrl, WebhookTriumphScreenshotsCtrl
    global WebhookPingOnWinCtrl, WebhookPingOnLossCtrl, WebhookPingOnTimescaleCtrl, WebhookPingOnLossStreakCtrl, WebhookLossStreakEdit
    global ChainKeyCtrl, BeatKeyCtrl, CaravanKeyCtrl, RaiseDeadKeyCtrl, HologramKeyCtrl, RepoKeyCtrl, UpgradeTowerGCtrl, UpgradeTowerGBCtrl, CancelPlacementKeyCtrl
    global UseUpgradeHCtrl, UseNumbersForHotbarCtrl, UseRestartBtnCtrl, CollectPlaytimeRewardsCtrl, UsePlayAgainBtnCtrl, CheckTheMapCtrl
    global UpgradeDelayCtrl, ScrollDelayCtrl, MouseSpeedUpDown, MouseDelayUpDown, KeyDelayUpDown, DebugConsoleCtrl
    global SellTowerGCtrl, AlwaysOnTopCtrl, AutoCloseChatCtrl

    if (RunningStrategy)
        return

    ans := ModernMsgBox(
        "Reset Config",
        "Reset all settings, keybinds, delays, strategy path, and AppData/local caches to defaults?`n`n"
        . "Discord Webhook links/ID, VIP Server link, and saved .strat files will be preserved.",
        "YESNO", "WARNING"
    )
    if (ans != "YES")
        return

    _StopPendingConfigTimers() {
        for fn in [SaveAllSettingsQuiet, SaveDiscordSettingsQuiet, CommitScrollDownAmount, DebouncedSaveModifiers, DebouncedCheckWebhook, DebouncedCheckVip]
            try SetTimer(fn, 0)
    }

    _StopPendingConfigTimers()

    savedVipLink := IsSet(VipLinkCtrl) ? VipLinkCtrl.Value : VipLink
    savedUseVipServer := IsSet(UseVipServerCtrl) ? UseVipServerCtrl.Value : UseVipServer
    savedWhLink := IsSet(WebhookLinkCtrl) ? WebhookLinkCtrl.Value : WebhookLink
    savedWhLink2 := IsSet(WebhookLinkCtrl2) ? WebhookLinkCtrl2.Value : WebhookLink2
    savedWhUid := IsSet(WebhookUserIDCtrl) ? WebhookUserIDCtrl.Value : WebhookUserID
    savedWhEnabled := IsSet(WebhookEnabledCtrl) ? WebhookEnabledCtrl.Value : WebhookEnabled
    savedWhSep := IsSet(WebhookSepatateTriumphScreenshotsCtrl) ? WebhookSepatateTriumphScreenshotsCtrl.Value : WebhookSepatateTriumphScreenshots

    appDataRoot := A_AppData "\Ultimate_Macro"
    if DirExist(AppDataOpt) {
        Loop Files, AppDataOpt "\*.*", "F"
            try FileDelete(A_LoopFileFullPath)
    }
    try FileDelete(StateFile)
    try DirDelete(appDataRoot "\Logs", 1)
    PurgeConfigFilesInDir(appDataRoot)
    forkMacroRoot := appDataRoot "\Macros\TDSMacro"
    if DirExist(forkMacroRoot) {
        try FileDelete(forkMacroRoot "\state.ini")
        try DirDelete(forkMacroRoot "\Options", 1)
        try DirDelete(forkMacroRoot "\Logs", 1)
        PurgeConfigFilesInDir(forkMacroRoot)
    }
    if !DirExist(AppDataOpt)
        DirCreate(AppDataOpt)

    localAppRoot := EnvGet("LOCALAPPDATA") "\Ultimate_Macro"
    if (localAppRoot != "" && DirExist(localAppRoot))
        try DirDelete(localAppRoot, 1)
    for localCfg in ["Settings.tds", "Settings.ini", "settings.ini", "state.ini", "Discord-Bot-Settings.ini", "reward_debug.log"] {
        try FileDelete(A_ScriptDir "\" localCfg)
        try FileDelete(A_ScriptDir "\Options\" localCfg)
    }
    try DirDelete(A_ScriptDir "\Options", 0)
    try DirDelete(A_ScriptDir "\Logs", 1)
    global g_SettingsCacheEpoch
    g_SettingsCacheEpoch += 1

    Strategy1Path := ""
    Strategy1Ctrl.Value := ""
    AutoEquip := 0
    AutoEquipCtrl.Value := 0
    ScrollDownForMap := 0
    ScrollDownForMapCtrl.Value := 0
    HardcoreMapSelection := 0
    HardcoreMapSelectionCtrl.Value := 0
    ScrollDownAmount := 5
    ScrollDownAmountCtrl.Value := "5"
    TimeScaleMode := "OFF"
    TimeScaleModeCtrl.Text := "OFF"
    TimescaleDepleted := 0
    UseTimeScale := false
    TimeScaleMultiplier := 1
    UpdateModifierUI("", false)

    WebhookLinkCtrl.Value := savedWhLink
    WebhookLinkCtrl2.Value := savedWhLink2
    WebhookUserIDCtrl.Value := savedWhUid
    WebhookEnabledCtrl.Value := savedWhEnabled
    WebhookSepatateTriumphScreenshotsCtrl.Value := savedWhSep
    WebhookLinkCtrl2.Visible := false
    SendCurrCtrl.Value := 1
    WebhookTriumphScreenshotsCtrl.Value := 1
    WebhookScreenshotsCtrl.Value := 0
    DebugLogsCtrl.Value := 0
    WebhookPingOnWinCtrl.Value := 0
    WebhookPingOnLossCtrl.Value := 0
    WebhookPingOnTimescaleCtrl.Value := 0
    WebhookPingOnLossStreakCtrl.Value := 0
    WebhookLossStreakEdit.Value := "3"

    ChainKeyCtrl.Value := "C"
    BeatKeyCtrl.Value := "B"
    CaravanKeyCtrl.Value := "J"
    RaiseDeadKeyCtrl.Value := "V"
    HologramKeyCtrl.Value := "K"
    RepoKeyCtrl.Value := "L"
    UpgradeTowerGCtrl.Value := "E"
    UpgradeTowerGBCtrl.Value := "Z"
    CancelPlacementKeyCtrl.Value := "Q"
    SellTowerGCtrl.Value := ""
    AlwaysOnTopCtrl.Value := 0
    AutoCloseChatCtrl.Value := 1
    UseUpgradeHCtrl.Value := 1
    UseNumbersForHotbarCtrl.Value := 1
    UseRestartBtnCtrl.Value := 0
    CollectPlaytimeRewardsCtrl.Value := 0
    UsePlayAgainBtnCtrl.Value := 1
    CheckTheMapCtrl.Value := 1
    UpgradeDelayCtrl.Value := "200"
    ScrollDelayCtrl.Value := "1000"
    MouseSpeedUpDown.Value := "2"
    MouseDelayUpDown.Value := "10"
    KeyDelayUpDown.Value := "20"
    DebugConsoleCtrl.Value := 0
    VipLinkCtrl.Value := savedVipLink
    UseVipServerCtrl.Value := savedUseVipServer
    VipMapSelection := 0
    VipMapSelectionCtrl.Value := 0
    AlreadyInGame := 0
    AlreadyInGameCtrl.Value := 0
    for d in RecordHotkeyDefs() {
        %d[1]% := d[3]
        try IniWrite(d[3], SettingsFile, d[4], d[5])
    }
    RegisterMacroHotkeys()
    _StopPendingConfigTimers()

    SaveWebhookSettingsInternal()
    SaveAllSettingsInternal()
    IniWrite(0, SettingsFile, "Options", "AutoEquip")
    IniWrite(0, SettingsFile, "Options", "ScrollDownForMap")
    IniWrite(0, SettingsFile, "Options", "HardcoreMapSelection")
    IniWrite(0, SettingsFile, "Options", "VipMapSelection")
    IniWrite(0, SettingsFile, "Options", "AlreadyInGame")
    IniWrite(5, SettingsFile, "Options", "ScrollDownAmount")
    IniWrite("", SettingsFile, "Options", "Strategy1")
    IniWrite("", SettingsFile, "Options", "Modifiers")

    try IniWrite(0, StateFile, "State", "IsFirstLaunch")
    try IniWrite(1, SettingsFile, "Options", "FirstLaunchWelcomeDone")
    try IniWrite(0, StateFile, "State", "Running")
    try IniWrite(0, StateFile, "State", "Strategy")
    try IniDelete(StateFile, "State", "TimescaleDepleted")

    ModernMsgBox("Reset Config", "All macro settings, AppData caches, and leftover local configuration files have been reset (v" ver ").`n`nYour webhook, VIP server links, and .strat files were preserved.", "OK")
}

global DiscordWebhookTab := []

tabNames := ["Main", "Record", "Party", "Discord", "Settings", "Tools", "Setup", "What's New"]
global tabKeys := ["Tab1", "TabRecord", "TabParty", "Tab2", "Tab3", "Tab4", "Tab5", "Tab6"]
global tabWidths := [70, 75, 70, 75, 80, 70, 80, 90]
global tabXs := [20, 96, 177, 253, 334, 420, 496, 582]

Loop tabNames.Length {
    i   := A_Index
    xTab := tabXs[i]
    wTab := tabWidths[i]
    
    hBg := MainGui.Add("Progress", "x" xTab " y43 w" wTab " h34 Hidden Background222222 Disabled")
    HoverTab.Push(hBg)
    SystemHwnds[hBg.Hwnd] := true 
    
    t := MainGui.Add("Text", "x" xTab " y52 w" wTab " h22 Center BackgroundTrans", tabNames[i])
    t.OnEvent("Click", SelectTab)
    TabCtrl.Push(t)
    SystemHwnds[t.Hwnd] := true 
}

global TabLine := MainGui.Add("Progress", "x20 y75 w70 h2 BackgroundFFFFFF", 0)
SystemHwnds[TabLine.Hwnd] := true 

sysLine2 := MainGui.Add("Progress", "x0 y77 w700 h1 Background222222", 0)
SystemHwnds[sysLine2.Hwnd] := true

global Tab1_Card1 := DarkCard(MainGui, 26, 88, 648, 88, "16161A", "27272A")
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab1_Section1 := MainGui.Add("Text", "x38 y96 w200 h16 Background16161A", "CUSTOM STRATEGY")

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab1_Lbl1 := MainGui.Add("Text", "x38 y119 w56 h18 Background16161A", "Strategy")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Strategy1Ctrl := MainGui.Add("Edit", "x98 y117 w388 h22 -E0x200 +Border +ReadOnly Background0E0E11 vStrategy1", StratDisplayName(Strategy1Path))
SetEditPadding(Strategy1Ctrl, 8)
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tab1_Btn1 := MainGui.Add("Text", "x492 y117 w60 h22 +Border 0x200 Center Background1E1E24", "Browse")
Tab1_Btn1.OnEvent("Click", SelectStrat1)
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tab1_BtnEdit := MainGui.Add("Text", "x558 y117 w48 h22 +Border 0x200 Center Background1E1E24", "Edit")
Tab1_BtnEdit.OnEvent("Click", EditStrat1)
MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab1_Btn2 := MainGui.Add("Text", "x612 y117 w50 h22 +Border 0x200 Center Background1E1E24", "Clear")
Tab1_Btn2.OnEvent("Click", ClearStrat1)

RegisterHover(Tab1_Btn1, "1E1E24", "FFFFFF", "0E0E11", "FFFFFF")
RegisterHover(Tab1_BtnEdit, "1E1E24", "FFFFFF", "0E0E11", "FFFFFF")
RegisterHover(Tab1_Btn2, "1E1E24", "FFFFFF", "0E0E11", "FFFFFF")

global Tab1_Line1 := MainGui.Add("Progress", "x38 y145 w624 h1 Background27272A", 0)

global AutoEquipCtrl := BlueCheckbox(MainGui, 38, 152, 126, "Auto Equip Towers", AutoEquip, false, "s8.5", "16161A")
AutoEquipCtrl.OnEvent("Click", EnableAutoEquip)
global ScrollDownForMapCtrl := BlueCheckbox(MainGui, 172, 152, 135, "Scroll Down for Map", ScrollDownForMap, false, "s8.5", "16161A")
ScrollDownForMapCtrl.OnEvent("Click", EnableScrollDownForMap)
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global ScrollDownAmountCtrl := MainGui.Add("Edit", "x309 y151 w32 h20 -E0x200 +Border Background0E0E11 Number Limit2 Center vScrollDownAmount", ScrollDownAmount)
ScrollDownAmountCtrl.OnEvent("Change", OnScrollDownAmountChange)
ScrollDownAmountCtrl.OnEvent("LoseFocus", CommitScrollDownAmount)
global HardcoreMapSelectionCtrl := BlueCheckbox(MainGui, 351, 152, 170, "Map selection for Hardcore", HardcoreMapSelection, false, "s8.5", "16161A")
HardcoreMapSelectionCtrl.OnEvent("Click", EnableHardcoreMapSelection)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab1_Lbl3 := MainGui.Add("Text", "x532 y153 w56 h18 Background16161A", "Timescale")
global TimeScaleModeCtrl := DarkDropDown(MainGui, 592, 151, 70, 20, ["OFF", "1.5x", "2x"], TimeScaleMode)
TimeScaleModeCtrl.OnEvent("Change", (*) => SaveAllSettingsQuiet())

global Tab1_Card2 := DarkCard(MainGui, 26, 184, 648, 118, "16161A", "27272A")
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab1_ModSection := MainGui.Add("Text", "x38 y192 w200 h16 Background16161A", "STRATEGY MODIFIERS")
MainGui.SetFont("s8 w400 c71717A", "Segoe UI")
global Tab1_ModLine := MainGui.Add("Text", "x500 y192 w162 h16 Right Background16161A", "Auto-synced with .strat")

global ModCb_Gla := BlueCheckbox(MainGui, 38,  214, 86, "Glass", 0, false, "s8.5", "16161A")
global ModCb_Hid := BlueCheckbox(MainGui, 127, 214, 86, "Hidden", 0, false, "s8.5", "16161A")
global ModCb_Exp := BlueCheckbox(MainGui, 216, 214, 86, "Exploding", 0, false, "s8.5", "16161A")
global ModCb_Lim := BlueCheckbox(MainGui, 305, 214, 86, "Limitation", 0, false, "s8.5", "16161A")
global ModCb_Com := BlueCheckbox(MainGui, 394, 214, 86, "Committed", 0, false, "s8.5", "16161A")
global ModCb_Fly := BlueCheckbox(MainGui, 483, 214, 86, "Flying", 0, false, "s8.5", "16161A")
global ModCb_Jai := BlueCheckbox(MainGui, 572, 214, 86, "Jailed", 0, false, "s8.5", "16161A")

global ModCb_Fog := BlueCheckbox(MainGui, 38,  238, 86, "Fog", 0, false, "s8.5", "16161A")
global ModCb_Qua := BlueCheckbox(MainGui, 127, 238, 86, "Quarantine", 0, false, "s8.5", "16161A")
global ModCb_Inf := BlueCheckbox(MainGui, 216, 238, 86, "Inflation", 0, false, "s8.5", "16161A")
global ModCb_Bro := BlueCheckbox(MainGui, 305, 238, 86, "Broke", 0, false, "s8.5", "16161A")
global ModCb_Spe := BlueCheckbox(MainGui, 394, 238, 86, "Speedy", 0, false, "s8.5", "16161A")
global ModCb_Hea := BlueCheckbox(MainGui, 483, 238, 86, "Healthy", 0, false, "s8.5", "16161A")

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab1_ModActiveLbl := MainGui.Add("Text", "x38 y268 w46 h18 Background16161A", "Active:")

MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global ModifiersTextCtrl := MainGui.Add("Edit", "x88 y266 w462 h22 -E0x200 +Border Background0E0E11 vModifiersText", modifiers)
SetEditPadding(ModifiersTextCtrl, 8)
ModifiersTextCtrl.OnEvent("Change", OnModifiersTextChange)

MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tab1_ModSaveBtn := MainGui.Add("Text", "x556 y266 w106 h22 +Border 0x200 Center Background1E1E24", "Save to Strat")
RegisterHover(Tab1_ModSaveBtn, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global ModifierCheckboxes := [
    { ctrl: ModCb_Gla, name: "Glass",        code: "Gla" },
    { ctrl: ModCb_Hid, name: "Hidden",       code: "Hid" },
    { ctrl: ModCb_Exp, name: "Exploding",    code: "Exp" },
    { ctrl: ModCb_Lim, name: "Limitation",   code: "Lim" },
    { ctrl: ModCb_Com, name: "Committed",    code: "Com" },
    { ctrl: ModCb_Fly, name: "Flying",       code: "Fly" },
    { ctrl: ModCb_Jai, name: "Jailed",       code: "Jai" },
    { ctrl: ModCb_Fog, name: "Fog",          code: "Fog" },
    { ctrl: ModCb_Qua, name: "Quarantine",   code: "Qua" },
    { ctrl: ModCb_Inf, name: "Inflation",    code: "Inf" },
    { ctrl: ModCb_Bro, name: "Broke",        code: "Bro" },
    { ctrl: ModCb_Spe, name: "Speedy",       code: "Spe" },
    { ctrl: ModCb_Hea, name: "Healthy",      code: "Hea" }
]

for item in ModifierCheckboxes {
    item.ctrl.OnEvent("Click", OnModifierCheckboxClick)
}
Tab1_ModSaveBtn.OnEvent("Click", OnSaveModifiersBtnClick)

MainGui.SetFont("s10 bold cFFFFFF", "Segoe UI")
global Tab1_Start := MainGui.Add("Text", "x26 y310 w319 h30 Center Background2563EB +Border 0x200", "Start (F1)")
Tab1_Start.OnEvent("Click", StartStrategy)
RegisterHover(Tab1_Start, "2563EB", "FFFFFF", "3B82F6", "FFFFFF", "Bold", "Bold")
MainGui.SetFont("s10 bold cE4E4E7", "Segoe UI")
global Tab1_Stop := MainGui.Add("Text",  "x355 y310 w319 h30 Center Background18181C +Border 0x200", "Stop (F2)")
Tab1_Stop.OnEvent("Click", StopStrategy)
RegisterHover(Tab1_Stop, "18181C", "E4E4E7", "27272A", "FFFFFF", "Bold", "Bold")

BuildRecordTab()
BuildPartyTab()
RegisterRecordingHotkeys()
RegisterMacroHotkeys()

global Tab4_Card1 := DarkCard(MainGui, 26, 88, 648, 96, "16161A", "27272A", true)
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab4_Title := MainGui.Add("Text", "x38 y97 vTab4_TITLE Background16161A h16 w200 Hidden", "WEBHOOK CONNECTION")
MainGui.SetFont("s8 w400 cFFFFFF", "Segoe UI")
global Tab4_BtnTestWebhook := MainGui.Add("Text", "x554 y94 w108 h20 +Border 0x200 Center Background1E1E24 Hidden", "Test Webhook")
Tab4_BtnTestWebhook.OnEvent("Click", TestDiscordWebhookBtn)
RegisterHover(Tab4_BtnTestWebhook, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")
global Tab4_Line1 := MainGui.Add("Progress", "x38 y116 w624 h1 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global WebhookLinkCtrl := MainGui.Add("Edit", "x38 y124 w624 h23 -E0x200 +Border Background0E0E11 Hidden vWebhookLink", WebhookLink)
SetEditPadding(WebhookLinkCtrl, 8)
WebhookLinkCtrl.OnEvent("Change", (*) => SetTimer(DebouncedCheckWebhook, -750))
DllCall("user32\SendMessageW", "Ptr", WebhookLinkCtrl.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "https://discord.com/api/webhooks/...")
global WebhookEnabledCtrl := BlueCheckbox(MainGui, 38, 156, 125, "Enable Webhook", WebhookEnabled, true, "s8.5", "16161A")
WebhookEnabledCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
global WebhookSepatateTriumphScreenshotsCtrl := BlueCheckbox(MainGui, 170, 156, 215, "Separate Triumph/Loss Channel", WebhookSepatateTriumphScreenshots, true, "s8.5", "16161A")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global WebhookLinkCtrl2 := MainGui.Add("Edit", "x390 y154 w272 h22 -E0x200 +Border Background0E0E11 Hidden vWebhookLink2", WebhookLink2)
SetEditPadding(WebhookLinkCtrl2, 8)
WebhookLinkCtrl2.OnEvent("Change", (*) => SetTimer(SaveDiscordSettingsQuiet, -750))
DllCall("user32\SendMessageW", "Ptr", WebhookLinkCtrl2.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Separate Webhook URL...")

EnableWebhookLink2(*) {
    if !IsSet(MainGui) or !MainGui or !IsSet(WebhookSepatateTriumphScreenshotsCtrl) or !IsSet(WebhookLinkCtrl2)
        return
    WebhookLinkCtrl2.Visible := (WebhookSepatateTriumphScreenshotsCtrl.Value == 1)
}
WebhookSepatateTriumphScreenshotsCtrl.OnEvent("Click", (*) => (EnableWebhookLink2(), SaveDiscordSettingsQuiet()))

global Tab4_Card2 := DarkCard(MainGui, 26, 194, 275, 144, "16161A", "27272A", true)
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab4_Section_Options := MainGui.Add("Text", "x38 y203 w200 h16 Hidden Background16161A", "WEBHOOK OPTIONS")
global Tab4_Line2 := MainGui.Add("Progress", "x38 y222 w251 h1 Hidden Background27272A", 0)

global SendCurrCtrl := BlueCheckbox(MainGui, 38, 248, 118, "Send Statistics", SendCurrenciesEnabled, true, "s8.5", "16161A")
SendCurrCtrl.OnEvent("Click", (CtrlObj, *) => (CtrlObj.Value && !CheckOcrLanguage() ? CtrlObj.Value := 0 : "", SaveDiscordSettingsQuiet()))
global WebhookTriumphScreenshotsCtrl := BlueCheckbox(MainGui, 162, 248, 134, "Triumph / Loss Shots", WebhookTriumphScreenshots, true, "s8.5", "16161A")
WebhookTriumphScreenshotsCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
global WebhookScreenshotsCtrl := BlueCheckbox(MainGui, 38, 286, 120, "Auto Screenshots", WebhookScreenshots, true, "s8.5", "16161A")
WebhookScreenshotsCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
global DebugLogsCtrl := BlueCheckbox(MainGui, 162, 286, 130, "Debug Logs", WebhookDebugLogs, true, "s8.5", "16161A")
DebugLogsCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())

global Tab4_Card3 := DarkCard(MainGui, 311, 194, 363, 144, "16161A", "27272A", true)
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab4_Section_Mention := MainGui.Add("Text", "x323 y203 w200 h16 Hidden Background16161A", "WEBHOOK MENTIONS")
global Tab4_Line_Mention := MainGui.Add("Progress", "x323 y222 w339 h1 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global WebhookUserIDLbl := MainGui.Add("Text", "x323 y236 w48 h18 Hidden Background16161A", "User ID")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global WebhookUserIDCtrl := MainGui.Add("Edit", "x376 y234 w286 h22 -E0x200 +Border Background0E0E11 Hidden vWebhookUserID", WebhookUserID)
SetEditPadding(WebhookUserIDCtrl, 8)
WebhookUserIDCtrl.OnEvent("Change", (*) => SetTimer(SaveDiscordSettingsQuiet, -750))
DllCall("user32\SendMessageW", "Ptr", WebhookUserIDCtrl.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "Discord User ID")
global WebhookPingOnWinCtrl := BlueCheckbox(MainGui, 323, 268, 92, "Ping on Win", PingOnWin, true, "s8.5", "16161A")
WebhookPingOnWinCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
global WebhookPingOnLossCtrl := BlueCheckbox(MainGui, 422, 268, 96, "Ping on Loss", PingOnLoss, true, "s8.5", "16161A")
WebhookPingOnLossCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
global WebhookPingOnTimescaleCtrl := BlueCheckbox(MainGui, 526, 268, 138, "Timescale Depleted", PingOnTimescale, true, "s8.5", "16161A")
WebhookPingOnTimescaleCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
global WebhookPingOnLossStreakCtrl := BlueCheckbox(MainGui, 323, 298, 142, "Ping on Loss Streak", PingOnLossStreak, true, "s8.5", "16161A")
WebhookPingOnLossStreakCtrl.OnEvent("Click", (*) => SaveDiscordSettingsQuiet())
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global WebhookLossStreakEdit := MainGui.Add("Edit", "x472 y297 w38 h20 Center Number Limit2 -E0x200 +Border Background0E0E11 Hidden", String(LossStreakThreshold))
WebhookLossStreakEdit.OnEvent("Change", (*) => SetTimer(SaveDiscordSettingsQuiet, -750))
MainGui.SetFont("s8 w400 cA1A1AA", "Segoe UI")
global WebhookLossStreakLbl := MainGui.Add("Text", "x516 y299 w148 h18 Hidden Background16161A", "losses+ (every loss)")

DiscordWebhookTab.Push(Tab4_Card1,Tab4_Title,Tab4_BtnTestWebhook,Tab4_Line1,WebhookLinkCtrl,WebhookEnabledCtrl,WebhookSepatateTriumphScreenshotsCtrl,Tab4_Card2,Tab4_Section_Options,Tab4_Line2,SendCurrCtrl,DebugLogsCtrl,WebhookScreenshotsCtrl,WebhookTriumphScreenshotsCtrl,Tab4_Card3,Tab4_Section_Mention,Tab4_Line_Mention,WebhookUserIDLbl,WebhookUserIDCtrl,WebhookPingOnWinCtrl,WebhookPingOnLossCtrl,WebhookPingOnTimescaleCtrl,WebhookPingOnLossStreakCtrl,WebhookLossStreakEdit,WebhookLossStreakLbl)

global Tab5_Card1 := DarkCard(MainGui, 26, 88, 319, 164, "16161A", "27272A", true)
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab5_Section1 := MainGui.Add("Text", "x38 y97 w200 h16 Hidden Background16161A", "TDS KEYBINDS")
global Tab5_Line1 := MainGui.Add("Progress", "x38 y116 w295 h1 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl1 := MainGui.Add("Text", "x38 y126 w90 h18 Hidden Background16161A", "Call of Arms")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global ChainKeyCtrl := MakeKeyBox(MainGui, 134, 124, 44, 20, ChainKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl2 := MainGui.Add("Text", "x188 y126 w95 h18 Hidden Background16161A", "Drop The Beat")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global BeatKeyCtrl := MakeKeyBox(MainGui, 286, 124, 44, 20, BeatKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl3 := MainGui.Add("Text", "x38 y149 w90 h18 Hidden Background16161A", "S. Caravan")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global CaravanKeyCtrl := MakeKeyBox(MainGui, 134, 147, 44, 20, CaravanKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl44 := MainGui.Add("Text", "x188 y149 w90 h18 Hidden Background16161A", "Raise Dead")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global RaiseDeadKeyCtrl := MakeKeyBox(MainGui, 286, 147, 44, 20, RaiseDeadKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl55 := MainGui.Add("Text", "x38 y172 w90 h18 Hidden Background16161A", "Hologram")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global HologramKeyCtrl := MakeKeyBox(MainGui, 134, 170, 44, 20, HologramKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl56 := MainGui.Add("Text", "x188 y172 w90 h18 Hidden Background16161A", "Reposition")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global RepoKeyCtrl := MakeKeyBox(MainGui, 286, 170, 44, 20, RepoKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

global Tab5_KeybindDivider := MainGui.Add("Progress", "x38 y197 w295 h1 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_LblUPG := MainGui.Add("Text", "x38 y207 w50 h18 Background16161A Hidden", "Upgrade")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global UpgradeTowerGCtrl := MakeKeyBox(MainGui, 90, 205, 38, 20, UpgradeTowerGKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

global Tab5_VDiv1 := MainGui.Add("Progress", "x134 y204 w1 h22 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_LblUPGBTM := MainGui.Add("Text", "x142 y207 w44 h18 Background16161A Hidden", "Bottom")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global UpgradeTowerGBCtrl := MakeKeyBox(MainGui, 188, 205, 40, 20, UpgradeTowerGBKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

global Tab5_VDiv2 := MainGui.Add("Progress", "x234 y204 w1 h22 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl99 := MainGui.Add("Text", "x242 y207 w40 h18 Background16161A Hidden", "Cancel")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global CancelPlacementKeyCtrl := MakeKeyBox(MainGui, 284, 205, 44, 20, CancelPlacementKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_LblSell := MainGui.Add("Text", "x38 y231 w50 h18 Background16161A Hidden", "Sell")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global SellTowerGCtrl := MakeKeyBox(MainGui, 90, 229, 38, 20, SellTowerGKey, _SettingsKeyChanged, false, _SettingsKeyValidate, true)
global Tab5_VDiv3 := MainGui.Add("Progress", "x134 y228 w1 h22 Hidden Background27272A", 0)
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tab5_BtnRecHotkeys := MainGui.Add("Text", "x142 y229 w186 h20 +Border 0x200 Center Background1E1E24 Hidden", "Hotkeys (Start, Stop, Recording)")
Tab5_BtnRecHotkeys.OnEvent("Click", ShowRecordingHotkeysDialog)
RegisterHover(Tab5_BtnRecHotkeys, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global Tab5_Card2 := DarkCard(MainGui, 355, 88, 319, 164, "16161A", "27272A", true)
MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tab5_Section2 := MainGui.Add("Text", "x367 y97 w200 h16 Hidden Background16161A", "MACRO SETTINGS")
global Tab5_Line2 := MainGui.Add("Progress", "x367 y116 w295 h1 Hidden Background27272A", 0)

global UseUpgradeHCtrl := BlueCheckbox(MainGui, 367, 123, 142, "Upgrade Hotkeys", UseHForUpgrade = 1, true, "s8", "16161A")
UseUpgradeHCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global UseNumbersForHotbarCtrl := BlueCheckbox(MainGui, 516, 123, 145, "Number Hotbar", (UseNumbersForHotbar = "1" || UseNumbersForHotbar = 1), true, "s8", "16161A")
UseNumbersForHotbarCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global UseRestartBtnCtrl := BlueCheckbox(MainGui, 367, 145, 142, "Click Restart", (UseRestartBtn = "1" || UseRestartBtn = 1), true, "s8", "16161A")
UseRestartBtnCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global CollectPlaytimeRewardsCtrl := BlueCheckbox(MainGui, 516, 145, 145, "Playtime Rewards", (CollectPlaytimeRewards = "1" || CollectPlaytimeRewards = 1), true, "s8", "16161A")
CollectPlaytimeRewardsCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global UsePlayAgainBtnCtrl := BlueCheckbox(MainGui, 367, 167, 142, "Click Play Again", (UsePlayAgainBtn = "1" || UsePlayAgainBtn = 1), true, "s8", "16161A")
UsePlayAgainBtnCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global CheckTheMapCtrl := BlueCheckbox(MainGui, 516, 167, 145, "Check the Map", (CheckTheMap = "1" || CheckTheMap = 1), true, "s8", "16161A")
CheckTheMapCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global AlwaysOnTopCtrl := BlueCheckbox(MainGui, 367, 189, 142, "Always on Top", AlwaysOnTop, true, "s8", "16161A")
AlwaysOnTopCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global AutoCloseChatCtrl := BlueCheckbox(MainGui, 516, 189, 145, "Auto Close Chat", AutoCloseChat, true, "s8", "16161A")
AutoCloseChatCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global Tab5_BehavDivider := MainGui.Add("Progress", "x367 y214 w295 h1 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab1_Lbl4 := MainGui.Add("Text", "x367 y226 w82 h18 Hidden Background16161A", "Upgrade Delay")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global UpgradeDelayCtrl := MainGui.Add("Edit", "x454 y224 w48 h20 Center -E0x200 +Border Background0E0E11 Hidden Number Limit3 vUpgradeDelay", UpgradeDelay)
UpgradeDelayCtrl.Text := UpgradeDelay
UpgradeDelayCtrl.OnEvent("Change", (*) => SetTimer(SaveAllSettingsQuiet, -750))

global Tab5_DelayVDiv := MainGui.Add("Progress", "x510 y223 w1 h22 Hidden Background27272A", 0)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_LblScrollDelay := MainGui.Add("Text", "x519 y226 w72 h18 Hidden Background16161A", "Scroll Delay")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global ScrollDelayCtrl := MainGui.Add("Edit", "x612 y224 w50 h20 Center -E0x200 +Border Background0E0E11 Hidden Number Limit4 vScrollDelay", ScrollDelay)
ScrollDelayCtrl.Text := ScrollDelay
ScrollDelayCtrl.OnEvent("Change", (*) => SetTimer(SaveAllSettingsQuiet, -750))

global Tab5_Line4 := DarkCard(MainGui, 26, 262, 648, 76, "16161A", "27272A", true)

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global MouseSpeedLbl := MainGui.Add("Text", "x38 y275 w75 h18 Hidden Background16161A", "Mouse Speed")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global MouseSpeedUpDown := MainGui.Add("Edit", "x116 y274 w32 h19 Center Number Limit1 -E0x200 +Border Background0E0E11 Hidden", DefaultMouseSpeed)
MouseSpeedUpDown.OnEvent("Change", (*) => SetTimer(SaveAllSettingsQuiet, -750))

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global MouseDelayLbl := MainGui.Add("Text", "x164 y275 w75 h18 Hidden Background16161A", "Mouse Delay")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global MouseDelayUpDown := MainGui.Add("Edit", "x242 y274 w34 h19 Center Number Limit2 -E0x200 +Border Background0E0E11 Hidden", MouseDelay)
MouseDelayUpDown.OnEvent("Change", (*) => SetTimer(SaveAllSettingsQuiet, -750))

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global KeyDelayLbl := MainGui.Add("Text", "x292 y275 w60 h18 Hidden Background16161A", "Key Delay")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global KeyDelayUpDown := MainGui.Add("Edit", "x354 y274 w34 h19 Center Number Limit3 -E0x200 +Border Background0E0E11 Hidden", KeyDelay)
KeyDelayUpDown.OnEvent("Change", (*) => SetTimer(SaveAllSettingsQuiet, -750))

global UseVipServerCtrl := BlueCheckbox(MainGui, 416, 274, 114, "Use VIP Server", (UseVipServer = "1" || UseVipServer = 1), true, "s8.5", "16161A")
UseVipServerCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global DebugConsoleCtrl := BlueCheckbox(MainGui, 545, 274, 118, "Debug Console", (DebugConsole = "1" || DebugConsole = 1), true, "s8.5", "16161A")
DebugConsoleCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tab5_Lbl4 := MainGui.Add("Text", "x38 y306 w54 h18 Hidden Background16161A", "VIP Link")
MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global VipLinkCtrl := MainGui.Add("Edit", "x96 y304 w310 h21 -E0x200 +Border Background0E0E11 Hidden", VipLink)
SetEditPadding(VipLinkCtrl, 8)
VipLinkCtrl.OnEvent("Change", (*) => SetTimer(DebouncedCheckVip, -750))
DllCall("user32\SendMessageW", "Ptr", VipLinkCtrl.Hwnd, "UInt", 0x1501, "Ptr", 1, "WStr", "https://www.roblox.com/games/...")

global AlreadyInGameCtrl := BlueCheckbox(MainGui, 416, 305, 124, "Already In Game", AlreadyInGame, true, "s8.5", "16161A")
AlreadyInGameCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

global VipMapSelectionCtrl := BlueCheckbox(MainGui, 545, 305, 117, "Override Booth", VipMapSelection, true, "s8.5", "16161A")
VipMapSelectionCtrl.OnEvent("Click", (*) => SaveAllSettingsQuiet())

MainGui.SetFont("s9 Bold c3A86FF", "Segoe UI")
global Tools_Section := MainGui.Add("Text", "x26 y92 w220 h18 Hidden", "STANDALONE TOOLS")
MainGui.SetFont("s8 w400 c71717A", "Segoe UI")
global Tools_SubHint := MainGui.Add("Text", "x340 y93 w334 h16 Right Hidden", "F3 Start / F4 Stop — Independent tools")
global Tools_Section_Line := MainGui.Add("Progress", "x26 y111 w648 h1 Hidden Background27272A", 0)

global ToolsTabCtrls := [Tools_Section, Tools_SubHint, Tools_Section_Line]
global ToolsCards := []
_toolDefs := [
    { title: "AUTO SPIN",        script: "auto_spin.ahk",            winTitle: "Auto Spin",            desc: "Automatically uses Spin Tickets in the reward roulette and tracks total spins.",           fn: RunAutoSpinTool },
    { title: "OPEN CONSUMABLES", script: "auto_open_consumable.ahk", winTitle: "Auto Open Consumable", desc: "Opens consumable crates in fast batches with auto claim handling and live crate counter.", fn: RunAutoConsumableTool },
    { title: "AUTO SKIP",        script: "auto_skip.ahk",            winTitle: "Auto Skip",            desc: "Continuously detects the on-screen wave Skip prompt and clicks it automatically.",        fn: RunAutoSkipTool }
]

for idx, t in _toolDefs {
    cx := 26 + (idx - 1) * 219
    cy := 120
    cw := 209
    ch := 218

    tCard := DarkCard(MainGui, cx, cy, cw, ch, "16161A", "27272A", true)
    MainGui.SetFont("s9 Bold c3A86FF", "Segoe UI")
    tTitle := MainGui.Add("Text", "x" (cx + 12) " y" (cy + 12) " w185 h18 Background16161A 0x200 Hidden", t.title)

    tDiv := MainGui.Add("Progress", "x" (cx + 12) " y" (cy + 36) " w185 h1 Hidden Background27272A", 0)

    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    tDesc := MainGui.Add("Text", "x" (cx + 12) " y" (cy + 45) " w185 h72 Background16161A Hidden", t.desc)

    MainGui.SetFont("s7.5 w600 cE4E4E7", "Segoe UI")
    tKey1 := MainGui.Add("Text", "x" (cx + 12) " y" (cy + 128) " w88 h20 Center +Border Background0E0E11 0x200 Hidden", "F3  Start")
    tKey2 := MainGui.Add("Text", "x" (cx + 109) " y" (cy + 128) " w88 h20 Center +Border Background0E0E11 0x200 Hidden", "F4  Stop")

    tBtnDiv := MainGui.Add("Progress", "x" (cx + 12) " y" (cy + 160) " w185 h1 Hidden Background27272A", 0)

    MainGui.SetFont("s9 w400 cFFFFFF", "Segoe UI")
    tBtn := MainGui.Add("Text", "x" (cx + 12) " y" (cy + 174) " w185 h30 +Border 0x200 Center Background1E1E24 Hidden", "Launch Tool")
    tBtn.OnEvent("Click", t.fn)
    RegisterHover(tBtn, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

    ToolsTabCtrls.Push(tCard, tTitle, tDiv, tDesc, tKey1, tKey2, tBtnDiv, tBtn)
    ToolsCards.Push({ script: t.script, winTitle: t.winTitle, btn: tBtn, isRunning: -1 })
}

CreateRightScrollRail(guiObj, onUp, onDn, onTrackClick) {
    guiObj.SetFont("s8 bold cA1A1AA", "Segoe UI")
    btnUp := guiObj.Add("Text", "x674 y120 w18 h20 Center +Border Background18181c 0x200 Hidden", "▲")
    btnDn := guiObj.Add("Text", "x674 y322 w18 h20 Center +Border Background18181c 0x200 Hidden", "▼")
    track := guiObj.Add("Text", "x680 y144 w6 h174 Hidden +0x04000000 Background18181C", "")
    thumb := guiObj.Add("Text", "x680 y144 w6 h60 Hidden +0x04000000 Background52525B", "")
    btnUp.OnEvent("Click", onUp)
    btnDn.OnEvent("Click", onDn)
    track.OnEvent("Click", onTrackClick)
    RegisterHover(btnUp, "18181c", "FFFFFF", "27272A", "FFFFFF")
    RegisterHover(btnDn, "18181c", "FFFFFF", "27272A", "FFFFFF")
    return { up: btnUp, dn: btnDn, track: track, thumb: thumb }
}

UpdateRightScrollBar(trackCtrl, thumbCtrl, isVisibleTab, scrollY, maxScroll, viewH, totalH) {
    if (isVisibleTab && maxScroll > 0 && totalH > 0) {
        trackY := 144, trackH := 174
        thumbH := Max(24, Round(trackH * (viewH / totalH)))
        thumbY := trackY + Round((trackH - thumbH) * (scrollY / maxScroll))
        trackCtrl.Visible := true
        thumbCtrl.Visible := true
        thumbCtrl.Move(680, thumbY, 6, thumbH)
        try DllCall("user32\SetWindowPos", "Ptr", thumbCtrl.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)
        thumbCtrl.Redraw()
    } else {
        trackCtrl.Visible := false
        thumbCtrl.Visible := false
    }
}

HandleRightScrollTrackClick(trackCtrl, maxScroll, applyFn) {
    if (maxScroll <= 0)
        return
    oldMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    MouseGetPos(, &mY)
    CoordMode("Mouse", oldMode)
    rect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "Ptr", trackCtrl.Hwnd, "Ptr", rect)
        return
    tTop := NumGet(rect, 4, "Int")
    tBottom := NumGet(rect, 12, "Int")
    tH := Max(1, tBottom - tTop)
    ratio := Max(0.0, Min(1.0, (mY - tTop) / tH))
    applyFn(Round(maxScroll * ratio))
}

global TutorialTab := []
global TutScrollItems := []
global tutScrollY := 0
global tutMaxScroll := 0
global tutViewH := 222
global tutTotalH := 418

RegTutScrollItem(obj, bx, by) {
    global TutScrollItems
    TutScrollItems.Push({ obj: obj, bx: bx, by: by })
    return obj
}

MainGui.SetFont("s9 Bold c3A86FF", "Segoe UI")
global Tut_Title := MainGui.Add("Text", "x30 y92 w260 h18 Hidden BackgroundTrans", "PREREQUISITES && SETUP")
MainGui.SetFont("s8 w400 c71717A", "Segoe UI")
global Tut_SubHint := MainGui.Add("Text", "x390 y92 w280 h18 Right Hidden BackgroundTrans", "Green: OK  •  Red: Fix  •  White: Manual")
Tut_SubHint.OnEvent("Click", (*) => UpdateTutorialStatus(true))
global Tut_TopLine := MainGui.Add("Progress", "x30 y112 w640 h1 Hidden Background27272A", 0)

_tutRail := CreateRightScrollRail(MainGui, (*) => ScrollTutorialUp(), (*) => ScrollTutorialDown(), OnTutScrollTrackClick)
global Tut_ScrollUp := _tutRail.up
global Tut_ScrollDn := _tutRail.dn
global Tut_ScrollTrack := _tutRail.track
global Tut_ScrollThumb := _tutRail.thumb

TutorialTab.Push(Tut_Title, Tut_SubHint, Tut_TopLine, Tut_ScrollUp, Tut_ScrollDn, Tut_ScrollTrack, Tut_ScrollThumb)

global TutScrollGui := Gui("+Parent" MainGui.Hwnd " -Caption +ToolWindow", "")
TutScrollGui.BackColor := "0E0E11"

global Tut_Card1 := RegTutScrollItem(DarkCard(TutScrollGui, 0, 0, 207, 222, "16161A", "27272A"), 0, 0)
TutScrollGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tut_Col1_Title := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y8 w187 h16 Background16161A", "1. WINDOWS"), 10, 8)
global Tut_Col1_Line := RegTutScrollItem(TutScrollGui.Add("Progress", "x10 y27 w187 h1 Background27272A", 0), 10, 27)

TutScrollGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tut_Win_ResL := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y39 w80 h16 Background16161A", "Resolution"), 10, 39)
global Tut_Win_ScaleL := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y71 w80 h16 Background16161A", "Display Scale"), 10, 71)
global Tut_Win_LangL := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y103 w80 h16 Background16161A", "Language"), 10, 103)
global Tut_Win_TaskL := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y135 w80 h16 Background16161A", "Taskbar"), 10, 135)
TutScrollGui.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
global Tut_Win_ResV := RegTutScrollItem(TutScrollGui.Add("Text", "x88 y39 w109 h16 Right Background16161A", "1920x1080 (16:9)"), 88, 39)
global Tut_Win_ScaleV := RegTutScrollItem(TutScrollGui.Add("Text", "x88 y71 w109 h16 Right Background16161A", "100% (Required)"), 88, 71)
global Tut_Win_LangV := RegTutScrollItem(TutScrollGui.Add("Text", "x88 y103 w109 h16 Right Background16161A", "English (US) OCR"), 88, 103)
global Tut_Win_TaskV := RegTutScrollItem(TutScrollGui.Add("Text", "x88 y135 w109 h16 Right Background16161A", "Always Visible"), 88, 135)

global Tut_BtnLine := RegTutScrollItem(TutScrollGui.Add("Progress", "x10 y166 w187 h1 Background27272A", 0), 10, 166)
TutScrollGui.SetFont("s8 w400 cFFFFFF", "Segoe UI")
global Tut_BtnDisplay := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y180 w90 h28 +Border 0x200 Center Background1E1E24", "Display"), 10, 180)
global Tut_BtnLang := RegTutScrollItem(TutScrollGui.Add("Text", "x107 y180 w90 h28 +Border 0x200 Center Background1E1E24", "Language / OCR"), 107, 180)
Tut_BtnDisplay.OnEvent("Click", OpenDisplaySettings)
Tut_BtnLang.OnEvent("Click", OpenLanguageSettings)
RegisterHover(Tut_BtnDisplay, "1E1E24", "FFFFFF", "27272A", "FFFFFF")
RegisterHover(Tut_BtnLang, "1E1E24", "FFFFFF", "27272A", "FFFFFF")

global Tut_Card2 := RegTutScrollItem(DarkCard(TutScrollGui, 217, 0, 207, 222, "16161A", "27272A"), 217, 0)
TutScrollGui.SetFont("s8.5 bold c06D6A0", "Segoe UI")
global Tut_Col2_Title := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y8 w187 h16 Background16161A", "2. ROBLOX CLIENT"), 227, 8)
global Tut_Col2_Line := RegTutScrollItem(TutScrollGui.Add("Progress", "x227 y26 w187 h1 Background27272A", 0), 227, 26)

TutScrollGui.SetFont("s8 w400 cA1A1AA", "Segoe UI")
global Tut_Rbx_VcL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y31 w96 h15 Background16161A", "Voice Chat"), 227, 31)
global Tut_Rbx_LangL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y49 w96 h15 Background16161A", "Language"), 227, 49)
global Tut_Rbx_CamL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y67 w96 h15 Background16161A", "Camera Mode"), 227, 67)
global Tut_Rbx_GfxL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y85 w96 h15 Background16161A", "Graphics"), 227, 85)
global Tut_Rbx_WinL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y103 w96 h15 Background16161A", "Window Mode"), 227, 103)
global Tut_Rbx_FpsL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y121 w96 h15 Background16161A", "Max FPS"), 227, 121)
global Tut_Rbx_TextL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y139 w96 h15 Background16161A", "Text Size"), 227, 139)
global Tut_Rbx_NavL := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y157 w96 h15 Background16161A", "UI Navigation"), 227, 157)
TutScrollGui.SetFont("s8 w500 cFFFFFF", "Segoe UI")
global Tut_Rbx_VcV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y31 w91 h15 Right Background16161A", "Enabled"), 323, 31)
global Tut_Rbx_LangV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y49 w91 h15 Right Background16161A", "English"), 323, 49)
global Tut_Rbx_CamV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y67 w91 h15 Right Background16161A", "Default"), 323, 67)
global Tut_Rbx_GfxV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y85 w91 h15 Right Background16161A", "1 (Lowest)"), 323, 85)
global Tut_Rbx_WinV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y103 w91 h15 Right Background16161A", "Windowed"), 323, 103)
global Tut_Rbx_FpsV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y121 w91 h15 Right Background16161A", "60 / Default"), 323, 121)
global Tut_Rbx_TextV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y139 w91 h15 Right Background16161A", "Default"), 323, 139)
global Tut_Rbx_NavV := RegTutScrollItem(TutScrollGui.Add("Text", "x323 y157 w91 h15 Right Background16161A", "Enabled"), 323, 157)

global Tut_Rbx_BtnLine := RegTutScrollItem(TutScrollGui.Add("Progress", "x227 y175 w187 h1 Background27272A", 0), 227, 175)
TutScrollGui.SetFont("s8 w400 cFFFFFF", "Segoe UI")
global Tut_BtnFixRoblox := RegTutScrollItem(TutScrollGui.Add("Text", "x227 y183 w187 h28 +Border 0x200 Center Background1E1E24", "Fix All"), 227, 183)
Tut_BtnFixRoblox.OnEvent("Click", FixAllRobloxSettingsTool)
RegisterHover(Tut_BtnFixRoblox, "1E1E24", "FFFFFF", "2563EB", "FFFFFF")

global Tut_Card3 := RegTutScrollItem(DarkCard(TutScrollGui, 434, 0, 206, 222, "16161A", "27272A"), 434, 0)
TutScrollGui.SetFont("s8.5 bold cFFB703", "Segoe UI")
global Tut_Col3_Title := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y8 w186 h16 Background16161A", "3. TDS IN-GAME"), 444, 8)
global Tut_Col3_Line := RegTutScrollItem(TutScrollGui.Add("Progress", "x444 y27 w186 h1 Background27272A", 0), 444, 27)

TutScrollGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tut_Tds_ScaleL := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y39 w72 h16 Background16161A", "UI Scale"), 444, 39)
global Tut_Tds_ShakeL := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y69 w94 h16 Background16161A", "Camera Shake"), 444, 69)
global Tut_Tds_NameL := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y99 w94 h16 Background16161A", "Nametag"), 444, 99)
global Tut_Tds_VertL := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y129 w94 h16 Background16161A", "Vertical Upgrades"), 444, 129)
global Tut_Tds_OptsL := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y159 w94 h16 Background16161A", "Dialog / Options"), 444, 159)
global Tut_Tds_BindL := RegTutScrollItem(TutScrollGui.Add("Text", "x444 y189 w94 h16 Background16161A", "TDS Keybinds"), 444, 189)
TutScrollGui.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
global Tut_Tds_ScaleV := RegTutScrollItem(TutScrollGui.Add("Text", "x518 y39 w112 h16 Right Background16161A", "Large (Required)"), 518, 39)
global Tut_Tds_ShakeV := RegTutScrollItem(TutScrollGui.Add("Text", "x536 y69 w94 h16 Right Background16161A", "OFF"), 536, 69)
global Tut_Tds_NameV := RegTutScrollItem(TutScrollGui.Add("Text", "x536 y99 w94 h16 Right Background16161A", "OFF"), 536, 99)
global Tut_Tds_VertV := RegTutScrollItem(TutScrollGui.Add("Text", "x536 y129 w94 h16 Right Background16161A", "ON"), 536, 129)
global Tut_Tds_OptsV := RegTutScrollItem(TutScrollGui.Add("Text", "x536 y159 w94 h16 Right Background16161A", "OFF / ON"), 536, 159)
global Tut_Tds_BindV := RegTutScrollItem(TutScrollGui.Add("Text", "x536 y189 w94 h16 Right Background16161A", "Match Settings"), 536, 189)

global Tut_ToolsCard := RegTutScrollItem(DarkCard(TutScrollGui, 0, 232, 640, 138, "16161A", "27272A"), 0, 232)
TutScrollGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
global Tut_ToolsTitle := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y240 w210 h16 Background16161A", "DIAGNOSTICS && SETUP TOOLS"), 10, 240)
TutScrollGui.SetFont("s8 w400 c71717A", "Segoe UI")
global Tut_ToolsHint := RegTutScrollItem(TutScrollGui.Add("Text", "x230 y240 w400 h16 Right Background16161A", "Restart your PC after changing the display scale  •  Tests require the TDS lobby"), 230, 240)
global Tut_ToolsLine := RegTutScrollItem(TutScrollGui.Add("Progress", "x10 y258 w620 h1 Background27272A", 0), 10, 258)

TutScrollGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tut_BtnTestPlay := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y266 w201 h28 +Border 0x200 Center Background1E1E24", "Test Play Button"), 10, 266)
Tut_BtnTestPlay.OnEvent("Click", RunTestPlayTool)
RegisterHover(Tut_BtnTestPlay, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global Tut_BtnTestTowers := RegTutScrollItem(TutScrollGui.Add("Text", "x219 y266 w202 h28 +Border 0x200 Center Background1E1E24", "Test Tower Menu"), 219, 266)
Tut_BtnTestTowers.OnEvent("Click", RunTestTowersMenuTool)
RegisterHover(Tut_BtnTestTowers, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global Tut_BtnTestReward := RegTutScrollItem(TutScrollGui.Add("Text", "x429 y266 w201 h28 +Border 0x200 Center Background1E1E24", "Test Playtime Reward"), 429, 266)
Tut_BtnTestReward.OnEvent("Click", RunTestPlaytimeRewardTool)
RegisterHover(Tut_BtnTestReward, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global Tut_BtnTestMap := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y300 w201 h28 +Border 0x200 Center Background1E1E24", "Test Map Detect"), 10, 300)
Tut_BtnTestMap.OnEvent("Click", RunTestMapDetectTool)
RegisterHover(Tut_BtnTestMap, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global Tut_BtnTestTimescale := RegTutScrollItem(TutScrollGui.Add("Text", "x219 y300 w202 h28 +Border 0x200 Center Background1E1E24", "Test Timescale"), 219, 300)
Tut_BtnTestTimescale.OnEvent("Click", RunTestTimescaleTool)
RegisterHover(Tut_BtnTestTimescale, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

global Tut_BtnTestTowerUi := RegTutScrollItem(TutScrollGui.Add("Text", "x429 y300 w201 h28 +Border 0x200 Center Background1E1E24", "Test Tower UI"), 429, 300)
Tut_BtnTestTowerUi.OnEvent("Click", RunTestTowerUiTool)
RegisterHover(Tut_BtnTestTowerUi, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

TutScrollGui.SetFont("s8.5 bold cFFFFFF", "Segoe UI")
global Tut_BtnTestAll := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y334 w411 h28 +Border 0x200 Center Background2563EB", "Test All && Share Settings"), 10, 334)
Tut_BtnTestAll.OnEvent("Click", RunTestAllShareTool)
RegisterHover(Tut_BtnTestAll, "2563EB", "FFFFFF", "3B82F6", "FFFFFF", "Bold", "Bold")

TutScrollGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tut_BtnResetCfg := RegTutScrollItem(TutScrollGui.Add("Text", "x429 y334 w201 h28 +Border 0x200 Center Background1E1E24", "Reset Config"), 429, 334)
Tut_BtnResetCfg.OnEvent("Click", ResetConfigTool)
RegisterHover(Tut_BtnResetCfg, "1E1E24", "FFFFFF", "DC2626", "FFFFFF", "Norm", "Norm")

global Tut_Card5 := RegTutScrollItem(DarkCard(TutScrollGui, 0, 372, 634, 40, "16161A", "27272A"), 0, 372)
TutScrollGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
global Tut_ReLbl := RegTutScrollItem(TutScrollGui.Add("Text", "x10 y382 w150 h18 Background16161A", "Re-enforcements level"), 10, 382)
TutScrollGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
global Tut_ReEdit := RegTutScrollItem(TutScrollGui.Add("Edit", "x164 y380 w40 h21 Center Number Limit2 -E0x200 +Border Background0E0E11", String(ReenforcementsLevel)), 164, 380)
Tut_ReEdit.OnEvent("Change", SaveReenforcementsLevel)
TutScrollGui.SetFont("s8 w400 c71717A", "Segoe UI")
global Tut_ReHint := RegTutScrollItem(TutScrollGui.Add("Text", "x216 y383 w410 h16 Background16161A", "0-10, from your lobby skill tree. Used to warn when a strategy places more towers than allowed."), 216, 383)

SaveReenforcementsLevel(*) {
    global ReenforcementsLevel, SettingsFile, Tut_ReEdit
    v := Trim(Tut_ReEdit.Value)
    ReenforcementsLevel := IsInteger(v) ? Max(0, Min(10, Integer(v))) : 0
    try IniWrite(ReenforcementsLevel, SettingsFile, "Options", "ReenforcementsLevel")
}

UpdateTutorialScrollLayout() {
    global tutScrollY, tutMaxScroll, tutViewH, tutTotalH, TutScrollItems, TutScrollGui, CurrentTab
    global Tut_ScrollTrack, Tut_ScrollThumb
    tutMaxScroll := Max(0, tutTotalH - tutViewH)
    tutScrollY := Max(0, Min(tutMaxScroll, tutScrollY))
    for it in TutScrollItems
        it.obj.Move(it.bx, it.by - tutScrollY)
    showTrack := (IsSet(CurrentTab) && CurrentTab = "Tab5")
    UpdateRightScrollBar(Tut_ScrollTrack, Tut_ScrollThumb, showTrack, tutScrollY, tutMaxScroll, tutViewH, tutTotalH)
    try DllCall("user32\RedrawWindow", "Ptr", TutScrollGui.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x0185)
}

ScrollTutorialUp(*) {
    global tutScrollY
    if (tutScrollY > 0) {
        tutScrollY := Max(0, tutScrollY - 28)
        UpdateTutorialScrollLayout()
    }
}

ScrollTutorialDown(*) {
    global tutScrollY, tutMaxScroll
    if (tutScrollY < tutMaxScroll) {
        tutScrollY := Min(tutMaxScroll, tutScrollY + 28)
        UpdateTutorialScrollLayout()
    }
}

_ApplyTutScrollY(newY) {
    global tutScrollY
    tutScrollY := newY
    UpdateTutorialScrollLayout()
}

OnTutScrollTrackClick(*) {
    global Tut_ScrollTrack, tutMaxScroll
    HandleRightScrollTrackClick(Tut_ScrollTrack, tutMaxScroll, _ApplyTutScrollY)
}

MainGui.SetFont("s9 Bold c3A86FF", "Segoe UI")
global Change_Title := MainGui.Add("Text", "x30 y92 w350 h18 Hidden", "WHAT'S NEW")
MainGui.SetFont("s8 w400 cFFFFFF", "Segoe UI")
global Change_Line := MainGui.Add("Progress", "x30 y114 w640 h1 Hidden Background27272A", 0)

_chgRail := CreateRightScrollRail(MainGui, (*) => ScrollChangelogUp(), (*) => ScrollChangelogDown(), OnChangeScrollTrackClick)
global Change_BtnUp := _chgRail.up
global Change_BtnDn := _chgRail.dn
global Change_ScrollTrack := _chgRail.track
global Change_ScrollThumb := _chgRail.thumb

global ChildGui := Gui("+Parent" MainGui.Hwnd " -Caption +ToolWindow +E0x02000000", "")
ChildGui.BackColor := "0E0E11"

global ChangelogItems := [
    { type: "cat", title: "  ■  NEW FEATURES", col: "c3A86FF" },
    { type: "item", cat: "FEATURE", title: "LOGIN REWARDS AUTO CLAIM", col: "c3A86FF",
      cause: "> Reason for Change:`n  • The Login Rewards window opens every time you join and had to be closed by hand.",
      fix:   "> Feature Details:`n  • The macro detects the Login Rewards window while joining, claims what is available and presses its Close button. An optional Resources\LoginClaim.png is used for the claim button when present; otherwise the Claim images and the text CLAIM are used." },
    { type: "item", cat: "FEATURE", title: "ABILITIES (CTRL+A) AND SAFETY CHECKS", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Tower abilities could not be recorded, input could reach other windows, and strategies could place more towers than the game allows.",
      fix:   "> Feature Details:`n  • Ctrl+A while recording records a UseAbility step (you pick the ability; the point is kept for aimed abilities). Ability keys are asked once. A focus guard keeps input going to Roblox only. The Setup tab (was Tutorial) has a Re-enforcements level, and the macro warns when a strategy keeps more towers placed than the limit." },
    { type: "item", cat: "FEATURE", title: "RECORDING: NUMBER KEYS + RELIABLE HOTKEYS", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Recording hotkeys such as Ctrl+T did nothing unless Roblox was the exact active window, and choices in the recording dialogs could only be clicked.",
      fix:   "> Feature Details:`n  • Like the original macro, recording hotkeys now work whenever a recording is active (except inside the macro's own dialogs), and Align Camera shows a short 'Aligning camera...' tooltip. In every choice dialog, such as the tower slot picker, you can press 1-9 (normal or numpad) or click the option." },
    { type: "item", cat: "FEATURE", title: "PRESS-TO-BIND HOTKEYS", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Keys had to be typed in by name, only one character was accepted, and numpad keys could not be told apart from normal keys, so hotkeys often did not work.",
      fix:   "> Feature Details:`n  • Every keybind box now captures the key you press (Esc cancels), so numpad - and normal - are different keys. The Hotkeys dialog (Settings or Record tab) also lets you change the Start and Stop keys, accepts Ctrl, Shift, Alt and Win combinations, and rejects duplicates immediately. Start and Stop now work even while a modifier is held." },
    { type: "item", cat: "FEATURE", title: "AUTO UPDATER", col: "c3A86FF",
      cause: "> Reason for Change:`n  • New versions had to be downloaded and copied over by hand.",
      fix:   "> Feature Details:`n  • The macro checks the GitHub repository at startup and offers to install new versions. Only changed files are downloaded, each one is verified, and the previous files are restored if anything fails. Click the update label in the title bar to check manually. Your settings and existing strategies are never overwritten." },
    { type: "item", cat: "FEATURE", title: "RECORD TAB", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Strategies had to be written by hand in a text editor, which was slow and error-prone.",
      fix:   "> Feature Details:`n  • Choose a map, mode, towers, and modifiers, then record placements, upgrades, targets, sells, abilities, and inputs live in Roblox. The recording is saved as a ready-to-use .strat file. Every recording hotkey can be changed." },
    { type: "item", cat: "FEATURE", title: "PARTY TAB", col: "c3A86FF",
      cause: "> Reason for Change:`n  • The macro could only farm solo, and party members had no way to tell each other what to do or when to start.",
      fix:   "> Feature Details:`n  • Party members now coordinate through a free, encrypted relay (ntfy.sh over HTTPS). Share one Room Code and every account knows when to invite, join, start, and return to the lobby. Messages are signed with the Room Code. Type your Roblox username in the Party tab. Invalid party settings are caught before the macro starts." },
    { type: "item", cat: "FEATURE", title: "VOTE MODIFIERS BUTTON", col: "c3A86FF",
      cause: "> Reason for Change:`n  • The Vote For Modifiers button was pressed at a fixed position.",
      fix:   "> Feature Details:`n  • After all wanted modifiers are selected, the macro finds the Vote For Modifiers button with image detection and presses it. Fixed coordinates are only used if it cannot be found." },
    { type: "item", cat: "FEATURE", title: "OVERRIDE BOOTH CALIBRATION", col: "c3A86FF",
      cause: "> Reason for Change:`n  • The override booth needs the camera facing the lobby sign, the opposite of the map board modes.",
      fix:   "> Feature Details:`n  • With Override Booth on, after turning 180 degrees left the macro looks for the lobby sign. If the sign is not in view it turns 180 degrees the other way. The map board modes still turn away from the sign." },
    { type: "item", cat: "FEATURE", title: "ALREADY IN GAME", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Starting the macro always closed Roblox and joined a new match, even when a match was already waiting to start.",
      fix:   "> Feature Details:`n  • Tick Already In Game on the Settings tab. When you press Start the macro looks for the green ready button at the top of the game. If it is there, Roblox is not closed, map selection is skipped, the camera is calibrated first, and then the macro readies up and plays the strategy. If the button is not found it starts normally. This only applies to the first Start press." },
    { type: "item", cat: "FEATURE", title: "MAP BOARD SELECTION", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Normal matches always walked to the override booth (S then A) even when VIP Map Select was off.",
      fix:   "> Feature Details:`n  • Normal matches now reset, turn the camera 180 degrees right (turning back the other way if the lobby sign is still in view), and walk forward for at most 4 seconds, checking for the E prompt every 0.1 seconds after the first 3 seconds and stopping as soon as it shows. Then the macro reads the map board; if the prompt never shows it resets and tries again. If the wanted map is missing it votes veto once, then restarts the game and looks again. Turn on the Override Booth checkbox on the Settings tab to use the old override booth instead. Hardcore keeps its original single camera turn." },
    { type: "item", cat: "FEATURE", title: "EVERY MODIFIER AND SETTING", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Only some strategy modifiers and settings were available in the interface.",
      fix:   "> Feature Details:`n  • All 13 strategy modifiers (including Jailed) are on the Main and Record tabs. The Settings tab now includes the Sell keybind, Recording Hotkeys, Always on Top, and Auto Close Chat." },
    { type: "item", cat: "FEATURE", title: "MORE RESOLUTION SUPPORT", col: "c3A86FF",
      cause: "> Reason for Change:`n  • The macro treated every display except 1920x1080 as incorrect, and image detection failed at high resolutions such as 4K.",
      fix:   "> Feature Details:`n  • Any 16:9 resolution from 1280x720 up to 4K is now accepted, the Tutorial shows your real resolution, and image detection scales correctly at high resolutions." },
    { type: "item", cat: "FEATURE", title: "DYNAMIC STRATEGY TIMESCALE", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Game speed could only be set at the start, which prevented mid-match speed changes inside strategies.",
      fix:   "> Feature Details:`n  • Added Timescale=0x/0.5x/1x/1.5x/2x and SetTimescale(...) steps in .strat files, dynamically scaling AutoChain & ability cooldowns." },
    { type: "item", cat: "FEATURE", title: "TUTORIAL DIAGNOSTICS & TEST SUITE", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Diagnosing Play, tower, reward, timescale, webhook, and environment issues required running a full strategy.",
      fix:   "> Feature Details:`n  • Added Tutorial diagnostic tests, a Test All and Share Settings button, a Roblox Fix All tool, display and admin safety checks, and a Discord Test Webhook button." },
    { type: "item", cat: "FEATURE", title: "STRATEGY EDIT BUTTON", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Editing a selected strategy required browsing to the file manually in Explorer.",
      fix:   "> Feature Details:`n  • Added an 'Edit' button between Browse and Clear to open the selected .strat file directly in Notepad." },
    { type: "item", cat: "FEATURE", title: "STANDALONE AUTOSKIP TOOL", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Auto Skip could not be used on its own, outside of a running strategy.",
      fix:   "> Feature Details:`n  • Added auto_skip.ahk to the Tools tab with F3/F4 hotkeys, a live wave counter, and instant Skip button detection." },
    { type: "item", cat: "FEATURE", title: "AUTOSAVE ALL SETTINGS", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Clicking 'Save' buttons every time was tedious and easy to forget.",
      fix:   "> Feature Details:`n  • All checkboxes, keys, and inputs now save silently in the background (two Save buttons were removed)." },
    { type: "item", cat: "FEATURE", title: "MAIN TAB TIMESCALE SELECTION", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Changing game speed required switching back and forth to the Settings tab.",
      fix:   "> Feature Details:`n  • Moved the timescale dropdown to the Main tab, next to 'Scroll Down for Map'." },
    { type: "item", cat: "FEATURE", title: "DYNAMIC AUTOCHAIN TOGGLE", col: "c3A86FF",
      cause: "> Reason for Change:`n  • AutoChain could only be set globally at the start, which prevented mid-match timing control.",
      fix:   "> Feature Details:`n  • Added AutoChain=ON and AutoChain=OFF support in strategy steps for dynamic toggling." },
    { type: "item", cat: "FEATURE", title: "LOBBY MAP SCROLL DOWN", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Bottom lobby maps (such as Molten) could not be selected when off-screen.",
      fix:   "> Feature Details:`n  • Automatically scrolls down the lobby list before selecting a map to ensure reliable detection." },
    { type: "item", cat: "FEATURE", title: "IN-APP STRATEGY MODIFIERS", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Changing the three-letter modifier codes (Gla, Hid, etc.) required opening strategy files in Notepad.",
      fix:   "> Feature Details:`n  • Checkboxes on the Main tab toggle modifiers instantly and sync with the strategy file in real time." },
    { type: "item", cat: "FEATURE", title: "DISCORD USER PINGS & ALERTS", col: "c3A86FF",
      cause: "> Reason for Change:`n  • Standard webhook messages lacked user pings, which made phone notifications easy to miss.",
      fix:   "> Feature Details:`n  • Added Discord user ID (<@ID>) pings on win and loss, plus an alert when Timescale tickets run out." },

    { type: "cat", title: "  ■  OPTIMIZATIONS", col: "c06D6A0" },
    { type: "item", cat: "OPTIMIZE", title: "AUTO CONSUMABLE & UI PERFORMANCE", col: "c06D6A0",
      cause: "> Reason for Change:`n  • Repeated image scans in auto_open_consumable and frequent link/hover checks slowed responsiveness.",
      fix:   "> Optimization Details:`n  • Clicks continuously after one scan, debounces link checks (750 ms), slows hover polling, and frees GDI+ handles." },
    { type: "item", cat: "OPTIMIZE", title: "PERFORMANCE & WATCHDOG CLEANUP", col: "c06D6A0",
      cause: "> Reason for Change:`n  • Frequent 100 ms watchdog loops and loose timers wasted CPU cycles and lowered FPS.",
      fix:   "> Optimization Details:`n  • Integrated the watchdogs into the main game loop and trimmed webhook timeouts by 10 seconds." },
    { type: "item", cat: "OPTIMIZE", title: "REMOVED BLOATWARE & UNUSED FEATURES", col: "c06D6A0",
      cause: "> Reason for Change:`n  • Unused Legacy Mode, Potato Mode, and Strategy Rotation caused crashes, desyncs, and high CPU usage.",
      fix:   "> Optimization Details:`n  • Removed Legacy Mode, Potato Mode, Strategy Rotation, the manual Save buttons, and over 40 lines of dead code." },
    { type: "item", cat: "OPTIMIZE", title: "NEW GITHUB UPDATER", col: "c06D6A0",
      cause: "> Reason for Change:`n  • The old updater was unreliable and ran background checks at startup.",
      fix:   "> Optimization Details:`n  • Replaced it with a verified, rollback-safe updater that only downloads changed files and never interrupts a running macro." },

    { type: "cat", title: "  ■  BUG FIXES", col: "cEF4444" },
    { type: "item", cat: "FIX", title: "MACRO STUCK WITHOUT PROGRESS", col: "cEF4444",
      cause: "> Cause of Bug:`n  • If the join/lobby phase stopped making progress, or the match-end screen was never recognized, nothing restarted the macro. The focus guard could also wait forever for Roblox to take focus while keeping the stall timer fresh.",
      fix:   "> Fix Details:`n  • A stall guard now restarts Roblox and the macro when the lobby/join phase logs no progress for 8 minutes (15 in party mode). A match that is still running 45 minutes after the last step is rejoined, and the focus guard gives up after 2 minutes and restarts." },
    { type: "item", cat: "FIX", title: "MANY ROBLOX WINDOWS / FULLSCREEN / PLAYTIME REWARDS STUCK", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Roblox was launched again while the first launch was still starting, which opened many Roblox processes and `"another RobloxPlayerInstaller is running`" errors. F11 was pressed whenever the window had no title bar, even while it was still loading, which could turn fullscreen on. Playtime rewards were checked on every join and had no time limit, so a reward window that would not close kept the lobby blocked.",
      fix:   "> Fix Details:`n  • Roblox is only launched when no Roblox process is running; otherwise the macro waits for it (up to 3 minutes), closes leftover installer error windows and relaunches at most twice. Closing Roblox also ends installer leftovers. F11 is only pressed when the window really covers the monitor (checked twice) and never repeated. Reconnects wait between attempts and restart the macro after 8 failures. Playtime rewards respect the check timer, stop after 60 seconds, retry closing the window and fall back to a 2 hour retry." },
    { type: "item", cat: "FIX", title: "CLONE FAILED: NOT ENOUGH CASH", col: "cEF4444",
      cause: "> Cause of Bug:`n  • When a clone was tried without enough cash, the macro treated it like a normal failure, waited 5 game seconds per try and gave up after a few tries.",
      fix:   "> Fix Details:`n  • It now waits for the money (checking every 1.5 s while auto chain and abilities keep running) and places the clone as soon as it can afford it. The wait stops after 3 minutes so the rest of the strategy is never blocked for good." },
    { type: "item", cat: "FIX", title: "PARTY MODE COORDINATION", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Party members had to be typed by hand, nobody could see who was in the room, and stale results from an earlier run could be counted as current.",
      fix:   "> Fix Details:`n  • The Party tab shows who is in the room and can fill the member list from it. Each run starts clean, and an existing relay connection is reused instead of reconnecting." },
    { type: "item", cat: "FIX", title: "CTRL+T DID NOTHING ON SIMPLICITY", col: "cEF4444",
      cause: "> Cause of Bug:`n  • On Simplicity and Cataclysm, Ctrl+T runs the same camera route as a match, but that route stopped at once because no strategy was running while recording.",
      fix:   "> Fix Details:`n  • The route now also runs while recording, exactly like in a match, and it never reloads the macro in the middle of a recording." },
    { type: "item", cat: "FIX", title: "STABILITY AND CLICK FIXES", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Several clicks (clone hover, Brawler reposition, veto) were written without brackets and never ran. Party waits could be satisfied by the previous match, the party relay could run out of its daily message limit, and Roblox could be closed after one bad check or never finish closing.",
      fix:   "> Fix Details:`n  • Those clicks now run, party waits only count the current match, the relay sends far fewer messages, and Roblox closing is bounded and recovers after an error popup. Also fixed: tab hover highlight, a stuck Shift key, saved Hardcore map selection, stale Ready position, atomic strategy saving, and a safer reload." },
    { type: "item", cat: "FIX", title: "LOOK-ALIKE BUTTONS CONFUSED", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Some buttons look almost the same (the DJ track icons, and the green Restart Match and Play Again buttons), so the image search could match the wrong one. The DJ also never checked that a track was really picked, and Restart or Play Again could be chosen wrongly.",
      fix:   "> Fix Details:`n  • The macro now compares look-alike buttons and ignores a match when another button fits the same spot better. The DJ skips the click when the wanted track is already selected, and checks that the track list closed after a pick, clicking again if not." },
    { type: "item", cat: "FIX", title: "DJ CLICKS THE WRONG TRACK", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The DJ track list is a menu that opens when you click the current track. The macro mistook the current track (purple) for the wanted one, clicked it, opened the menu and never picked a track.",
      fix:   "> Fix Details:`n  • It now tells the three track icons apart, rejects false matches, opens the track list by clicking the current track when the wanted track is not shown, then clicks the wanted track. The log shows what it saw." },
    { type: "item", cat: "FIX", title: "DJ TRACK CHANGE FAILING", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The macro searched for the track icon only once in a narrow area and clicked it instantly, so a slow menu or a missed hover made it give up or click without effect.",
      fix:   "> Fix Details:`n  • It now retries the icon search up to 4 times, falls back to the whole window, and hovers before clicking. The log shows the match score when the icon is not found." },
    { type: "item", cat: "FIX", title: "FASTER LOBBY SIGN DETECTION", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The camera always turned a full 180 degrees first and only then looked for the lobby sign, with long waits between checks.",
      fix:   "> Fix Details:`n  • The sign is now detected before turning. If it is already in view, Override Booth skips the turn completely and the board modes turn straight away from it. The waits after turning and between checks are also shorter." },
    { type: "item", cat: "FIX", title: "F2 NOT STOPPING THE MACRO", col: "cEF4444",
      cause: "> Cause of Bug:`n  • After the macro restarted itself between matches, the resumed run blocked the startup, so the Start and Stop hotkeys were never registered and F2 did nothing. The restart watchdog could also still be working when F2 was pressed.",
      fix:   "> Fix Details:`n  • A resumed run now starts only after startup finishes, so F1 and F2 always work. The watchdog also watches the Stop key and stops the run itself if the macro did not.`n  • The watchdog no longer leaves the game on a momentary glitch: Roblox must be gone for 8 seconds and a disconnect popup must be seen twice in a row." },
    { type: "item", cat: "FIX", title: "CTRL+T CAMERA ALIGN NOW IDENTICAL TO ORIGINAL", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Align Camera still differed from the original macro: it waited for the keys to be released, forced Roblox to the front, added extra drag input and checked a different chat pixel.",
      fix:   "> Fix Details:`n  • The hotkey now runs immediately and uses the original alignment code 1:1 (move, right-hold, drag, release, wheel zoom out). Errors are still shown on screen." },
    { type: "item", cat: "FIX", title: "CTRL+T CAMERA ALIGN NOT MOVING THE MOUSE", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The camera alignment was rewritten and no longer matched the original: it moved to the screen centre and used a different click and drag sequence, and any error was hidden behind the game.",
      fix:   "> Fix Details:`n  • Alignment now follows the original sequence (close chat, move to the camera spot, hold right button, drag down, release, zoom out with the mouse wheel) and errors are shown on screen and in the console." },
    { type: "item", cat: "FIX", title: "CAMERA ALIGNMENT IGNORED BY ROBLOX", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Roblox locks the cursor while the right mouse button is held, so the absolute mouse moves used to drag the camera produced no camera movement and Ctrl+T (and the macro's own alignment) did nothing.",
      fix:   "> Fix Details:`n  • The camera drag now uses relative mouse input, which Roblox reads as real mouse movement, so the camera tilts to the aligned view." },
    { type: "item", cat: "FIX", title: "PARTY STUCK WAITING FOR LOBBY", col: "cEF4444",
      cause: "> Cause of Bug:`n  • A member's lobby announcement was sent only once, so if the host missed it the host waited for the lobby forever.",
      fix:   "> Fix Details:`n  • Clients now wait for the relay connection before announcing and repeat their state every few seconds, so a missed message is recovered." },
    { type: "item", cat: "FIX", title: "STRATEGY PATH DISPLAY", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The Strategy box showed the full file path, which was long and cluttered.",
      fix:   "> Fix Details:`n  • The box now shows only the strategy's name. The full location is still stored and used." },
    { type: "item", cat: "FIX", title: "PARTY INVITE NAMES", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Invite names were typed in one burst that Roblox garbled, leftover text stayed in the search box between invites, and the result was clicked before the list had refreshed.",
      fix:   "> Fix Details:`n  • The search box is cleared first, names are typed one key at a time, the macro waits for the results before clicking, and usernames are cleaned of @, spaces, and other invalid characters." },
    { type: "item", cat: "FIX", title: "CONSISTENT MAP SELECTION CAMERA", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The camera sometimes turned the wrong way, or too far, while looking for the Hardcore map board.",
      fix:   "> Fix Details:`n  • The camera now turns in short pulses, rechecks for the board after each pulse, and stops as soon as the board is in view." },
    { type: "item", cat: "FIX", title: "REMAINING STABILITY & UI FIXES", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Some UI scroll alignment, Debug Console, reward claim detection, and RestartLock startup issues remained.",
      fix:   "> Fix Details:`n  • Unified the scrollbars, restored the Debug Console style and cleanup, fixed Playtime Reward claiming and active-window focus, and fixed RestartLock initialization." },
    { type: "item", cat: "FIX", title: "SCROLL INPUT & MODERN DIALOGS", col: "cEF4444",
      cause: "> Cause of Bug:`n  • Typing two digits in Scroll Down for Map was clamped too early, and native message boxes broke the dark UI.",
      fix:   "> Fix Details:`n  • Fixed two-digit input clamping, prevented duplicate submacro launches, and unified popups with ModernMsgBox." },
    { type: "item", cat: "FIX", title: "MOLTEN ABILITY CRASH", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The tower ID was not validated before firing abilities, which caused an unhandled crash.",
      fix:   "> Fix Details:`n  • Added pre-call ID validation and a safe exception wrapper to stop these crashes." },
    { type: "item", cat: "FIX", title: "REWARD STATS DETECTION", col: "cEF4444",
      cause: "> Cause of Bug:`n  • A single scan method often missed reward stats (Coins, Gems, EXP) or timed out.",
      fix:   "> Fix Details:`n  • Multi-step detection: adaptive OCR scanning and three-pass retry fallbacks." },
    { type: "item", cat: "FIX", title: "END-GAME MOUSE HOVER PREVENTION", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The mouse cursor stayed in the center of the screen at match end and triggered card hover tooltips.",
      fix:   "> Fix Details:`n  • Automatically parks the cursor in a safe top-left corner at game end to prevent card hover." },
    { type: "item", cat: "FIX", title: "PLAYTIME REWARDS CLAIM & RED-DOT", col: "cEF4444",
      cause: "> Cause of Bug:`n  • The gift icon failed to open, outdated close images broke the exit, and the Play button shifted.",
      fix:   "> Fix Details:`n  • Added modern x.png / close_freerewards.png, an RGB-delta red-dot check, and a fresh Play button re-scan." }
]

global ChangelogCtrls := []
global changelogScrollY := 0
global maxChangelogScroll := 0

for idx, item in ChangelogItems {
    if (item.type = "cat") {
        ChildGui.SetFont("s8 bold " item.col, "Segoe UI")
        banner := ChildGui.Add("Text", "x0 y0 w640 h20 +Border Background16161A 0x200 0x80", item.title)
        ChangelogCtrls.Push({type: "cat", ctrl: banner, data: item})
    } else {
        isFirstItem := (idx == 2)
        item.expanded := isFirstItem
        ChildGui.SetFont("s9 bold " item.col, "Segoe UI")
        hBtn := ChildGui.Add("Text", "x0 y0 w640 h26 +Border Background1E1E24 0x200 0x80", (isFirstItem ? "  ▼  [" : "  ▶  [") item.cat "] " item.title)
        
        cParts := StrSplit(item.cause, "`n", , 2)
        fParts := StrSplit(item.fix, "`n", , 2)
        cHdrText := cParts.Length >= 1 ? Trim(cParts[1]) : ""
        cBdyText := cParts.Length >= 2 ? Trim(cParts[2]) : ""
        fHdrText := fParts.Length >= 1 ? Trim(fParts[1]) : ""
        fBdyText := fParts.Length >= 2 ? Trim(fParts[2]) : ""

        dCardBg := ChildGui.Add("Text", "x1 y0 w638 h10" (isFirstItem ? "" : " Hidden") " Background16161A 0x80", "")

        ChildGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
        dCHdr := ChildGui.Add("Text", "x12 y0 w616 h17" (isFirstItem ? "" : " Hidden") " Background16161A 0x80", cHdrText)
        dFHdr := ChildGui.Add("Text", "x12 y0 w616 h17" (isFirstItem ? "" : " Hidden") " Background16161A 0x80", fHdrText)

        ChildGui.SetFont("s8.5 w400 cE4E4E7", "Segoe UI")
        dCBdy := ChildGui.Add("Text", "x20 y0 w608" (isFirstItem ? "" : " Hidden") " Background16161A 0x80", cBdyText)
        dCBdy.GetPos(, , , &rawCBdyH)
        cBdyH := Max(18, rawCBdyH + 2)

        dFBdy := ChildGui.Add("Text", "x20 y0 w608" (isFirstItem ? "" : " Hidden") " Background16161A 0x80", fBdyText)
        dFBdy.GetPos(, , , &rawFBdyH)
        fBdyH := Max(20, rawFBdyH + 2)

        detH := item.HasProp("h") ? Max(item.h, 7 + 17 + cBdyH + 3 + 17 + fBdyH + 8) : (7 + 17 + cBdyH + 3 + 17 + fBdyH + 8)
        dCBdy.Move(, , 608, cBdyH)
        dFBdy.Move(, , 608, fBdyH)

        dBdrL := ChildGui.Add("Progress", "x0 y0 w1 h" detH (isFirstItem ? "" : " Hidden") " Background3F3F46", 0)
        dBdrR := ChildGui.Add("Progress", "x639 y0 w1 h" detH (isFirstItem ? "" : " Hidden") " Background3F3F46", 0)
        dBdrB := ChildGui.Add("Progress", "x0 y0 w640 h1" (isFirstItem ? "" : " Hidden") " Background3F3F46", 0)
        try DllCall("user32\SetWindowPos", "Ptr", dCardBg.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)
        
        hBtn.OnEvent("Click", MakeChangelogToggle(idx))
        ChangelogCtrls.Push({type: "item", header: hBtn, cardBg: dCardBg, cHdr: dCHdr, cBdy: dCBdy, fHdr: dFHdr, fBdy: dFBdy, bdrL: dBdrL, bdrR: dBdrR, bdrB: dBdrB, data: item, cBdyH: cBdyH, fBdyH: fBdyH, detH: detH})
    }
}
UpdateChangelogLayout()

MakeChangelogToggle(i) {
    return (*) => ToggleChangelogItem(i)
}

ToggleChangelogItem(i) {
    global ChangelogCtrls
    it := ChangelogCtrls[i]
    if (it.type != "item")
        return
    it.data.expanded := !it.data.expanded
    it.header.Text := (it.data.expanded ? "  ▼  [" : "  ▶  [") it.data.cat "] " it.data.title
    UpdateChangelogLayout()
    try it.header.Redraw()
}

_LayoutChangelogPass(scrollOffset, updateVis := false) {
    global ChangelogCtrls
    y := -scrollOffset
    for it in ChangelogCtrls {
        if (it.type = "cat") {
            it.ctrl.Move(0, y, 640, 20)
            y += 24
        } else {
            it.header.Move(0, y, 640, 26)
            if (it.data.expanded) {
                y += 26
                detH := it.detH
                fHdrY := y + 24 + it.cBdyH + 3
                if (updateVis) {
                    for sub in [it.cardBg, it.cHdr, it.cBdy, it.fHdr, it.fBdy, it.bdrL, it.bdrR, it.bdrB]
                        sub.Visible := true
                }
                it.cardBg.Move(1, y, 638, detH - 1)
                it.cHdr.Move(12, y + 7, 616, 17)
                it.cBdy.Move(20, y + 24, 608, it.cBdyH)
                it.fHdr.Move(12, fHdrY, 616, 17)
                it.fBdy.Move(20, fHdrY + 17, 608, it.fBdyH)
                it.bdrL.Move(0, y, 1, detH)
                it.bdrR.Move(639, y, 1, detH)
                it.bdrB.Move(0, y + detH - 1, 640, 1)
                y += detH + 3
            } else {
                y += 28
                if (updateVis) {
                    for sub in [it.cardBg, it.cHdr, it.cBdy, it.fHdr, it.fBdy, it.bdrL, it.bdrR, it.bdrB]
                        sub.Visible := false
                }
            }
        }
    }
    return y + scrollOffset
}

UpdateChangelogLayout() {
    global changelogScrollY, maxChangelogScroll, ChildGui, CurrentTab
    global Change_ScrollTrack, Change_ScrollThumb
    viewH := 222
    totalH := _LayoutChangelogPass(changelogScrollY, true)
    maxChangelogScroll := Max(0, totalH - viewH)
    if (changelogScrollY > maxChangelogScroll) {
        changelogScrollY := Max(0, maxChangelogScroll)
        totalH := _LayoutChangelogPass(changelogScrollY, false)
    }
    showTrack := (IsSet(CurrentTab) && CurrentTab = "Tab6")
    UpdateRightScrollBar(Change_ScrollTrack, Change_ScrollThumb, showTrack, changelogScrollY, maxChangelogScroll, viewH, totalH)
    try DllCall("user32\RedrawWindow", "Ptr", ChildGui.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x0185)
}

ScrollChangelogUp(*) {
    global changelogScrollY
    if (changelogScrollY > 0) {
        changelogScrollY := Max(0, changelogScrollY - 35)
        UpdateChangelogLayout()
    }
}

ScrollChangelogDown(*) {
    global changelogScrollY, maxChangelogScroll
    if (changelogScrollY < maxChangelogScroll) {
        changelogScrollY := Min(maxChangelogScroll, changelogScrollY + 35)
        UpdateChangelogLayout()
    }
}

_ApplyChangeScrollY(newY) {
    global changelogScrollY
    changelogScrollY := newY
    UpdateChangelogLayout()
}

OnChangeScrollTrackClick(*) {
    global Change_ScrollTrack, maxChangelogScroll
    HandleRightScrollTrackClick(Change_ScrollTrack, maxChangelogScroll, _ApplyChangeScrollY)
}

AppMouseWheel(wParam, lParam, msg, hwnd) {
    global CurrentTab, g_ModalDepth
    if (g_ModalDepth > 0 || (CurrentTab != "Tab5" && CurrentTab != "Tab6"))
        return
    distance := (wParam >> 16) & 0xFFFF
    if (distance > 0x7FFF)
        distance := distance - 0x10000

    if (CurrentTab = "Tab5") {
        if (distance > 0)
            ScrollTutorialUp()
        else
            ScrollTutorialDown()
    } else if (CurrentTab = "Tab6") {
        if (distance > 0)
            ScrollChangelogUp()
        else
            ScrollChangelogDown()
    }
}
OnMessage(0x020A, AppMouseWheel)

MainGui.Title := "Ultimate Macro"
if (!g_AutoResume)
    MainGui.Show("w700 h350")

MainGui.Opt(AlwaysOnTop ? "+AlwaysOnTop" : "-AlwaysOnTop")

SetTimer(() => RemoveInitialFocus(), -50)

global CurrentTab := "Tab1"
TabCtrl[1].SetFont("cFFFFFF")
ShowTabContent("Tab1")
if (Strategy1Path != "" && FileExist(Strategy1Path)) {
    try UpdateModifierUI(IniRead(Strategy1Path, "Settings", "modifiers", ""))
} else {
    try UpdateModifierUI(IniRead(SettingsFile, "Options", "Modifiers", ""))
}

SetTimer(Hoverwatchdog, 35)
SetTimer(StallGuard, 15000)
if (!g_AutoResume) {
    SetTimer(() => Updater.ShowResult(), -1500)
    SetTimer(() => Updater.AutoCheck(), -8000)
}
if (autoRun != "1" && autoRun != 1) {
    if (!FirstLaunchWelcomeDone)
        SetTimer(_RunFirstLaunchWelcome, -250)
}

OnMessage(0x0201, WM_LBUTTONDOWN_Drag)

; The resumed strategy runs only after startup finishes, so the Start/Stop hotkeys are already registered.
if (g_AutoResume)
    SetTimer(_AutoResumeStrategy, -1)

_AutoResumeStrategy(*) {
    global RunningStrategy
    if (!RunningStrategy)
        return
    ShowDebugConsole()
    ActivateRoblox()
    RunStrategy()
}

_RunFirstLaunchWelcome(*) {
    global FirstLaunchWelcomeDone, SettingsFile, TabCtrl, RunningStrategy, g_StartingStrategy, RestartLock, autoRun
    if (FirstLaunchWelcomeDone || RunningStrategy || g_StartingStrategy || RestartLock)
        return

    ans := ModernMsgBox(
        "Welcome to Ultimate Macro",
        "Is this your first time using this macro?`n`nYes: Auto-fix Windows & Roblox settings (Fix All) and open the Setup tab.`nNo: Save to config and don't show this again.",
        "YESNO"
    )

    FirstLaunchWelcomeDone := 1
    try IniWrite(1, SettingsFile, "Options", "FirstLaunchWelcomeDone")

    if (ans = "YES") {
        try SelectTab(TabCtrl[7])
        Sleep(100)
        _RunUnifiedFixAll(0, false)
    }
}

RemoveInitialFocus() {
    if !WinActive("ahk_id " MainGui.Hwnd)
        return
    ControlFocus(GuiTitleCtrl, "ahk_id " MainGui.Hwnd)
}


SelectTab(ctrl, *) {
    global CurrentTab, TabCtrl, TabLine, HoverTab, tabKeys
    idx := 0
    Loop HoverTab.Length {
        if (TabCtrl[A_Index] = ctrl) {
            idx := A_Index
            break
        }
    }
    if (!idx)
        return
    newTab := tabKeys[idx]
    if (newTab = CurrentTab)
        return
    
    oldIdx := 1
    for i, key in tabKeys {
        if (key = CurrentTab) {
            oldIdx := i
            break
        }
    }
    TabCtrl[oldIdx].SetFont("cA1A1AA")
    HideAllTabContent()
    
    CurrentTab := newTab
    TabCtrl[idx].SetFont("cFFFFFF")
    
    global tabXs, tabWidths
    TabLine.Move(tabXs[idx], , tabWidths[idx])
    
    ShowTabContent(newTab)
}

ApplyHoverStyle(ctrl, isHover) {
    global HoverMeta
    if (IsSet(HoverMeta) && HoverMeta.Has(ctrl.Hwnd)) {
        m := HoverMeta[ctrl.Hwnd]
        if (isHover) {
            ctrl.Opt("Background" m.hoverBg)
            ctrl.SetFont("c" m.hoverFg " " m.hoverW)
        } else {
            ctrl.Opt("Background" m.bg)
            ctrl.SetFont("c" m.fg " " m.normW)
        }
    } else if (RegExMatch(ctrl.Name, "i)title")) {
        if (isHover) {
            ctrl.Opt("Background222222")
            ctrl.SetFont("c3A86FF Bold")
        } else {
            ctrl.Opt("BackgroundTrans")
            ctrl.SetFont("c3A86FF Norm")
        }
    } else {
        if (isHover) {
            ctrl.Opt("Background222222")
            ctrl.SetFont("c3A86FF Bold")
        } else {
            ctrl.Opt("Background0E0E11")
            ctrl.SetFont("cFFFFFF Norm")
        }
    }
    ctrl.Redraw()
}

Hoverwatchdog(*) {
    static hClose := 0, hMin := 0, hMain := 0
    static hoverClose := false, hoverMin := false
    static hoverTabs := [false, false, false, false, false, false, false, false]
    static activeHoverHwnd := 0
    static rcCtrl := Buffer(16, 0), rcClip := Buffer(16, 0)
    static lastX := -999999, lastY := -999999, lastWin := 0, lastCtrl := 0, lastTab := "", lastTutScrollY := -1

    if (!hMain)
        hMain := MainGui.Hwnd

    if (!WinExist("ahk_id " hMain) || !DllCall("IsWindowVisible", "Ptr", hMain) || WinGetMinMax("ahk_id " hMain) = -1)
        return

    oldMode := A_CoordModeMouse
    CoordMode("Mouse", "Screen")
    MouseGetPos(&screenX, &screenY, &mouseWin, &mouseCtrl, 2)
    CoordMode("Mouse", oldMode)

    curTutScroll := tutScrollY
    if (screenX = lastX && screenY = lastY && mouseWin = lastWin && mouseCtrl = lastCtrl && CurrentTab = lastTab && curTutScroll = lastTutScrollY)
        return
    lastX := screenX, lastY := screenY, lastWin := mouseWin, lastCtrl := mouseCtrl, lastTab := CurrentTab, lastTutScrollY := curTutScroll

    isInMainTree := (mouseWin = hMain)
    if (!isInMainTree && mouseWin)
        isInMainTree := (DllCall("user32\GetAncestor", "Ptr", mouseWin, "UInt", 2, "Ptr") = hMain)

    if (!isInMainTree) {
        Loop HoverTab.Length {
            if (hoverTabs[A_Index]) {
                HoverTab[A_Index].Visible := false
                if (CurrentTab != tabKeys[A_Index])
                    TabCtrl[A_Index].SetFont("cA1A1AA")
                hoverTabs[A_Index] := false
            }
        }
        if (hoverClose) {
            BtnClose.SetFont("cFFFFFF")
            hoverClose := false
        }
        if (hoverMin) {
            BtnMin.SetFont("cFFFFFF")
            hoverMin := false
        }

        if (activeHoverHwnd != 0 && IsSet(HoverEffect)) {
            for ctrl in HoverEffect {
                if (ctrl.Hwnd = activeHoverHwnd) {
                    ApplyHoverStyle(ctrl, false)
                    break
                }
            }
            activeHoverHwnd := 0
        }
        return
    }

    if (!hClose) {
        hClose := BtnClose.Hwnd
        hMin := BtnMin.Hwnd
    }

    if (mouseCtrl = hClose) {
        if (!hoverClose) {
            BtnClose.SetFont("cEF4444")
            hoverClose := true
        }
    } else if (hoverClose) {
        BtnClose.SetFont("cFFFFFF")
        hoverClose := false
    }

    if (mouseCtrl = hMin) {
        if (!hoverMin) {
            BtnMin.SetFont("c3A86FF")
            hoverMin := true
        }
    } else if (hoverMin) {
        BtnMin.SetFont("cFFFFFF")
        hoverMin := false
    }

    Loop HoverTab.Length {
        hTab := TabCtrl[A_Index].Hwnd
        if (mouseCtrl = hTab) {
            if (!hoverTabs[A_Index]) {
                HoverTab[A_Index].Visible := true
                TabCtrl[A_Index].SetFont("cFFFFFF")
                hoverTabs[A_Index] := true
            }
        } else if (hoverTabs[A_Index]) {
            if (CurrentTab != tabKeys[A_Index]) {
                HoverTab[A_Index].Visible := false
                TabCtrl[A_Index].SetFont("cA1A1AA")
            } else {
                HoverTab[A_Index].Visible := false
            }
            hoverTabs[A_Index] := false
        }
    }

    if (IsSet(HoverEffect)) {
        matchedAny := false
        for ctrl in HoverEffect {
            if (!ctrl.Visible)
                continue
            ctrlGui := ctrl.Gui
            if (!ctrlGui || !DllCall("user32\IsWindowVisible", "Ptr", ctrlGui.Hwnd))
                continue
            if (!DllCall("user32\GetWindowRect", "Ptr", ctrl.Hwnd, "Ptr", rcCtrl))
                continue
            cL := NumGet(rcCtrl, 0, "Int"), cT := NumGet(rcCtrl, 4, "Int")
            cR := NumGet(rcCtrl, 8, "Int"), cB := NumGet(rcCtrl, 12, "Int")
            if (ctrlGui.Hwnd != hMain && DllCall("user32\GetWindowRect", "Ptr", ctrlGui.Hwnd, "Ptr", rcClip)) {
                cL := Max(cL, NumGet(rcClip, 0, "Int"))
                cT := Max(cT, NumGet(rcClip, 4, "Int"))
                cR := Min(cR, NumGet(rcClip, 8, "Int"))
                cB := Min(cB, NumGet(rcClip, 12, "Int"))
            }
            if (screenX >= cL && screenX <= cR && screenY >= cT && screenY <= cB) {
                matchedAny := true
                if (activeHoverHwnd != ctrl.Hwnd) {
                    if (activeHoverHwnd != 0) {
                        for oldCtrl in HoverEffect {
                            if (oldCtrl.Hwnd = activeHoverHwnd) {
                                ApplyHoverStyle(oldCtrl, false)
                                break
                            }
                        }
                    }
                    ApplyHoverStyle(ctrl, true)
                    activeHoverHwnd := ctrl.Hwnd
                }
                break
            }
        }
        if (!matchedAny && activeHoverHwnd != 0) {
            for ctrl in HoverEffect {
                if (ctrl.Hwnd = activeHoverHwnd) {
                    ApplyHoverStyle(ctrl, false)
                    break
                }
            }
            activeHoverHwnd := 0
        }
    }
}

HideAllTabContent() {
    SetTimer(UpdateToolsStatus, 0)
    SetTimer(UpdateTutorialStatus, 0)
    if IsSet(ToolsTabCtrls) {
        for ctrl in ToolsTabCtrls
            ctrl.Visible := false
    }
    global MainGui, SystemHwnds, ChildGui, TutScrollGui
    try ChildGui.Hide()
    try TutScrollGui.Hide()
    for hwnd, ctrl in MainGui {
        if (SystemHwnds.Has(hwnd))
            continue

        try {
            ctrl.Visible := false
        }
    }
}

ShowTabContent(tab) {
    if (tab = "Tab1") {
        for ctrl in [Tab1_Card1, Tab1_Section1, Tab1_Line1, Tab1_Lbl1, Strategy1Ctrl, Tab1_Btn1, Tab1_BtnEdit, Tab1_Btn2,
                     AutoEquipCtrl, ScrollDownForMapCtrl,
                     ScrollDownAmountCtrl, HardcoreMapSelectionCtrl, Tab1_Lbl3, TimeScaleModeCtrl,
                     Tab1_Card2, Tab1_ModSection, Tab1_ModLine,
                     ModCb_Gla, ModCb_Hid, ModCb_Exp, ModCb_Lim, ModCb_Com, ModCb_Fly, ModCb_Jai,
                     ModCb_Fog, ModCb_Qua, ModCb_Inf, ModCb_Bro, ModCb_Spe, ModCb_Hea,
                     Tab1_ModActiveLbl, ModifiersTextCtrl, Tab1_ModSaveBtn,
                     Tab1_Start, Tab1_Stop]
            ctrl.Visible := true
        TimeScaleModeCtrl.Text := TimeScaleMode
    } else if (tab = "TabRecord") {
        for ctrl in RecordTabCtrls
            ctrl.Visible := true
        RecordUpdateStatus()
    } else if (tab = "TabParty") {
        for ctrl in PartyTabCtrls
            ctrl.Visible := true
    } else if (tab = "Tab2") {
        for ctrl in DiscordWebhookTab
            ctrl.Visible := true
        EnableWebhookLink2()
    } else if (tab = "Tab3") {
        for ctrl in [Tab5_Card1, Tab5_Section1, Tab5_Line1, Tab5_Lbl1, ChainKeyCtrl,
                     Tab5_Lbl2, BeatKeyCtrl, Tab5_Lbl3, CaravanKeyCtrl,
                     Tab5_Lbl44, RaiseDeadKeyCtrl, Tab5_Lbl55, Tab5_Lbl56, HologramKeyCtrl, RepoKeyCtrl,
                     Tab5_KeybindDivider, Tab5_VDiv1, Tab5_VDiv2, Tab5_Lbl99, Tab5_LblUPG, Tab5_LblUPGBTM, CancelPlacementKeyCtrl, UpgradeTowerGCtrl, UpgradeTowerGBCtrl, Tab1_Lbl4, UpgradeDelayCtrl, Tab5_LblScrollDelay, ScrollDelayCtrl,
                     Tab5_Card2, Tab5_Section2, Tab5_Line2, Tab5_BehavDivider, Tab5_DelayVDiv,
                     UseRestartBtnCtrl, UsePlayAgainBtnCtrl,
                     CheckTheMapCtrl, UseNumbersForHotbarCtrl, UseUpgradeHCtrl,
                     CollectPlaytimeRewardsCtrl, AlwaysOnTopCtrl, AutoCloseChatCtrl,
                     Tab5_LblSell, SellTowerGCtrl, Tab5_VDiv3, Tab5_BtnRecHotkeys,
                     Tab5_Line4, Tab5_Lbl4, VipLinkCtrl, UseVipServerCtrl, AlreadyInGameCtrl, VipMapSelectionCtrl, DebugConsoleCtrl,
                     MouseSpeedLbl, MouseSpeedUpDown,
                     MouseDelayLbl, MouseDelayUpDown, KeyDelayLbl, KeyDelayUpDown]
            ctrl.Visible := true

        ChainKeyCtrl.Value := ChainKey
        BeatKeyCtrl.Value := BeatKey
        CaravanKeyCtrl.Value := CaravanKey
        RaiseDeadKeyCtrl.Value := RaiseDeadKey
        HologramKeyCtrl.Value := HologramKey
        RepoKeyCtrl.Value := RepoKey
        CancelPlacementKeyCtrl.Value := CancelPlacementKey
        UpgradeTowerGCtrl.Value := UpgradeTowerGKey
        UpgradeTowerGBCtrl.Value := UpgradeTowerGBKey
        SellTowerGCtrl.Value := SellTowerGKey

        MouseSpeedUpDown.Value := DefaultMouseSpeed
        MouseDelayUpDown.Value := MouseDelay
        KeyDelayUpDown.Value := KeyDelay
        UpgradeDelayCtrl.Value := UpgradeDelay
        ScrollDelayCtrl.Value := ScrollDelay

    } else if (tab = "Tab4") {
        for ctrl in ToolsTabCtrls
            ctrl.Visible := true
        UpdateToolsStatus()
        SetTimer(UpdateToolsStatus, 1000)
    } else if (tab = "Tab5") {
        for ctrl in TutorialTab
            ctrl.Visible := true
        try {
            TutScrollGui.Show("x30 y120 w640 h222 NA")
            UpdateTutorialScrollLayout()
            TutScrollGui.Redraw()
        }
        UpdateTutorialStatus()
        SetTimer(UpdateTutorialStatus, 1500)
    } else if (tab = "Tab6") {
        for ctrl in [Change_Title, Change_Line, Change_BtnUp, Change_BtnDn, Change_ScrollTrack, Change_ScrollThumb]
            ctrl.Visible := true
        try {
            ChildGui.Show("x30 y120 w640 h222 NA")
            UpdateChangelogLayout()
            ChildGui.Redraw()
        }
    }
}

OpenDisplaySettings(*) {
    try Run("ms-settings:display")
}
OpenLanguageSettings(*) {
    try Run("ms-settings:regionlanguage")
}

MinimizeWindow(ctrl, *) {
    MainGui.Minimize()
}
CloseWindow(ctrl := 0, *) {
    try FlushPendingConfigTimers(true)
    ExitApp()
}

EnableAutoEquip(*) {
    global SettingsFile, AutoEquip, AutoEquipCtrl
    AutoEquip := AutoEquipCtrl.Value
    IniWrite(AutoEquip, SettingsFile, "Options", "AutoEquip")
}

EnableScrollDownForMap(*) {
    global SettingsFile, ScrollDownForMap, ScrollDownForMapCtrl
    ScrollDownForMap := ScrollDownForMapCtrl.Value
    IniWrite(ScrollDownForMap, SettingsFile, "Options", "ScrollDownForMap")
}

EnableHardcoreMapSelection(*) {
    global SettingsFile, HardcoreMapSelection, HardcoreMapSelectionCtrl
    HardcoreMapSelection := HardcoreMapSelectionCtrl.Value
    IniWrite(HardcoreMapSelection, SettingsFile, "Options", "HardcoreMapSelection")
}

OnScrollDownAmountChange(*) {
    SetTimer(CommitScrollDownAmount, -600)
}

CommitScrollDownAmount(*) {
    global ScrollDownAmountCtrl, ScrollDownAmount, SettingsFile
    SetTimer(CommitScrollDownAmount, 0)
    raw := Trim(ScrollDownAmountCtrl.Text)
    if (raw == "")
        return
    try val := Integer(raw)
    catch
        return
    if (val > 20) {
        val := 20
        ScrollDownAmountCtrl.Text := "20"
    } else if (val < 5) {
        val := 5
        ScrollDownAmountCtrl.Text := "5"
    }
    ScrollDownAmount := val
    IniWrite(val, SettingsFile, "Options", "ScrollDownAmount")
}

SelectStrat1(ctrl, *) {
    global Strategy1Path
    defaultDir := DirExist(A_ScriptDir "\Strategies") ? A_ScriptDir "\Strategies" : A_ScriptDir
    targDir := defaultDir
    if (Strategy1Path != "") {
        SplitPath(Strategy1Path, , &parentDir)
        if (DirExist(parentDir))
            targDir := parentDir
    }
    f := FileSelect("3", targDir, "Select strategy file 1", "Strategy (*.strat)")
    if (f != "")
        SetStrategy1(f)
}
ClearStrat1(ctrl, *) {
    global Strategy1Path
    Strategy1Ctrl.Value := ""
    Strategy1Path := ""
    IniWrite(" ", SettingsFile, "Options", "Strategy1")
    try UpdateModifierUI("")
}
EditStrat1(ctrl, *) {
    global Strategy1Path
    stratFile := Trim(Strategy1Path)
    if (stratFile = "" || !FileExist(stratFile)) {
        ModernMsgBox("Warning", "No valid strategy file is selected to edit.", "OK", "WARNING")
        return
    }
    try Run('notepad.exe "' stratFile '"')
    catch as e {
        ModernMsgBox("Error", "Could not open strategy file:`n" e.Message, "OK", "WARNING")
    }
}
; The box shows only the strategy's name; Strategy1Path keeps the real location.
StratDisplayName(path) {
    if (Trim(path) = "")
        return ""
    SplitPath(path, , , , &name)
    return name
}

SetStrategy1(path) {
    global Strategy1Path, Strategy1Ctrl, SettingsFile
    Strategy1Path := path
    Strategy1Ctrl.Value := StratDisplayName(path)
    IniWrite(path, SettingsFile, "Options", "Strategy1")
    if (path != "" && FileExist(path)) {
        try LoadStrategyFile(path)
    }
}

_LaunchStrategyAsync(*) {
    global RunningStrategy, RestartLock, DefaultMouseSpeed, MouseDelay, KeyDelay
    if (RunningStrategy && !RestartLock) {
        ; A new thread starts with the delays from startup, so apply any changed in Settings.
        SetDefaultMouseSpeed(DefaultMouseSpeed)
        SetMouseDelay(MouseDelay)
        SetKeyDelay(KeyDelay)
        RunStrategy("", true)
    }
}

PurgeConfigFilesInDir(dirPath) {
    if !DirExist(dirPath)
        return
    Loop Files, dirPath "\*.*", "F" {
        if RegExMatch(A_LoopFileExt, "i)^(ini|tds|txt|log|json|cfg|bak|tmp)$")
            try FileDelete(A_LoopFileFullPath)
    }
}

FlushPendingConfigTimers(commitEdits := true) {
    for fn in [SaveAllSettingsQuiet, SaveDiscordSettingsQuiet, CommitScrollDownAmount, DebouncedSaveModifiers, DebouncedCheckWebhook, DebouncedCheckVip]
        try SetTimer(fn, 0)
    if (commitEdits) {
        try CommitScrollDownAmount()
        try DebouncedSaveModifiers()
        try SaveAllSettingsQuiet()
        try SaveDiscordSettingsQuiet()
    }
}

_StrategyActive() {
    global RunningStrategy, Recording
    return RunningStrategy || Recording
}

_StrategyInactive(*) => !_StrategyActive()

_SleepWhileRunning(totalMs, allowChain := false, unfocusUI := true) {
    global RunningStrategy
    if (totalMs <= 0)
        return _StrategyActive()
    endTick := A_TickCount + totalMs
    while (_StrategyActive() && A_TickCount < endTick) {
        if (allowChain)
            _TryAutoChain(true, false, unfocusUI)
        rem := endTick - A_TickCount
        if (rem > 0)
            Sleep(Min(100, rem))
    }
    return _StrategyActive()
}

_DisableWindowsHdr() {
    numPaths := 0, numModes := 0
    changed := 0
    try {
        if (DllCall("User32\GetDisplayConfigBufferSizes", "UInt", 2, "UInt*", &numPaths, "UInt*", &numModes) != 0 || numPaths = 0)
            return false
        paths := Buffer(numPaths * 72, 0)
        modes := Buffer(numModes * 64, 0)
        if (DllCall("User32\QueryDisplayConfig", "UInt", 2, "UInt*", &numPaths, "Ptr", paths.Ptr, "UInt*", &numModes, "Ptr", modes.Ptr, "Ptr", 0) != 0)
            return false
        Loop numPaths {
            off := (A_Index - 1) * 72
            adapterId := NumGet(paths, off + 20, "Int64")
            targetId := NumGet(paths, off + 28, "UInt")
            getPkt := Buffer(32, 0)
            NumPut("Int", 9, getPkt, 0)
            NumPut("UInt", 32, getPkt, 4)
            NumPut("Int64", adapterId, getPkt, 8)
            NumPut("UInt", targetId, getPkt, 16)
            if (DllCall("User32\DisplayConfigGetDeviceInfo", "Ptr", getPkt.Ptr) = 0 && (NumGet(getPkt, 20, "UInt") & 2)) {
                setPkt := Buffer(24, 0)
                NumPut("Int", 10, setPkt, 0)
                NumPut("UInt", 24, setPkt, 4)
                NumPut("Int64", adapterId, setPkt, 8)
                NumPut("UInt", targetId, setPkt, 16)
                NumPut("UInt", 0, setPkt, 20)
                if (DllCall("User32\DisplayConfigSetDeviceInfo", "Ptr", setPkt.Ptr, "Int") = 0)
                    changed++
            }
        }
    } catch {
        return false
    }
    return (_CheckHdrEnabled() = 0) || (changed > 0)
}

_DisableWindowsNightLight() {
    nlKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\DefaultAccount\Current\default$windows.data.bluelightreduction.bluelightreductionstate\windows.data.bluelightreduction.bluelightreductionstate"
    nlHex := ""
    try nlHex := RegRead(nlKey, "Data")
    if (nlHex = "")
        return false
    if (!RegExMatch(nlHex, "i)^(43420100.{10,}?)(..)(43420100)1000(.*)$", &m))
        return (_CheckNightLightOn() = 0)
    try {
        prefix := m[1]
        lenByte := Integer("0x" m[2])
        newLenByte := Format("{:02X}", Max(0, lenByte - 2))
        if (StrLen(prefix) >= 22) {
            tsByte := Integer("0x" SubStr(prefix, 21, 2))
            low7 := tsByte & 0x7F
            newTsByte := (low7 < 0x7E) ? (tsByte + 1) : ((tsByte & 0x80) | 0x01)
            prefix := SubStr(prefix, 1, 20) Format("{:02X}", newTsByte) SubStr(prefix, 23)
        }
        newHex := prefix . newLenByte . m[3] . m[4]
        RegWrite(newHex, "REG_BINARY", nlKey, "Data")
        Sleep(150)
        return (_CheckNightLightOn() = 0)
    } catch {
        return false
    }
}

_RunUnifiedFixAll(env := 0, fromPreflight := false) {
    if (!IsObject(env))
        env := _CollectTutorialEnvStatus(true)

    fixed := []
    manual := []

    if (env.resOk = 0 && _CanSetResolution1080p()) {
        if (_SetPrimaryResolution1080p())
            fixed.Push("Changed display resolution to 1920x1080")
        else
            manual.Push("Set Windows display resolution to 1920x1080")
    }
    if (env.taskOk = 0) {
        if (_DisableTaskbarAutoHide())
            fixed.Push("Set Windows Taskbar to Always Visible")
        else
            manual.Push("Turn off Taskbar Auto-Hide in Windows Taskbar settings")
    }
    if (env.hdrOn = 1) {
        if (_DisableWindowsHdr())
            fixed.Push("Turned OFF Windows HDR")
        else
            manual.Push("Turn off Windows HDR in Display settings")
    }
    if (env.nightLightOn = 1) {
        if (_DisableWindowsNightLight())
            fixed.Push("Turned OFF Windows Night Light")
        else {
            if (fromPreflight)
                try Run("ms-settings:nightlight")
            manual.Push("Turn off Windows Night Light in Display settings")
        }
    }

    rbxSettingsPath := EnvGet("LOCALAPPDATA") "\Roblox\GlobalBasicSettings_13.xml"
    hasRbxXml := FileExist(rbxSettingsPath) ? true : false
    xml := ""
    xmlTodo := []
    if (hasRbxXml) {
        try xml := FileRead(rbxSettingsPath, "UTF-8")
        xmlTodo := _CollectAutoFixRobloxXmlTodo(env, xml, !fromPreflight)
    } else if (!fromPreflight && (env.camOk = 0 || env.gfxOk = 0 || env.fpsOk = 0 || env.textSizeOk = 0 || env.navOk = 0 || env.winOk = 0)) {
        manual.Push("Launch Roblox once to generate GlobalBasicSettings_13.xml")
    }

    if (xmlTodo.Length > 0) {
        canEditXml := true
        if (GetRobloxHWND()) {
            ans := ModernMsgBox("Roblox Is Running", "Roblox is currently open and will overwrite these settings when it exits.`n`nClose Roblox now and apply the Roblox settings that are not yet correct?", "YESNO", "WARNING")
            if (ans != "YES") {
                canEditXml := false
                manual.Push("Close Roblox and click Fix All again to update Roblox settings")
            } else {
                CloseRoblox()
                Loop 10 {
                    if (!GetRobloxHWND())
                        break
                    Sleep(300)
                }
                if (GetRobloxHWND()) {
                    canEditXml := false
                    manual.Push("Close Roblox manually and click Fix All again to update Roblox settings")
                }
            }
        }
        if (canEditXml) {
            try {
                try FileCopy(rbxSettingsPath, rbxSettingsPath ".bak", 1)
                appliedLabels := []
                for item in xmlTodo {
                    c := false
                    xml := _SetRobloxXmlValue(xml, item.tag, item.attr, item.val, &c)
                    if (c)
                        appliedLabels.Push(item.label)
                }
                if (appliedLabels.Length > 0) {
                    fOut := FileOpen(rbxSettingsPath, "w", "UTF-8-RAW")
                    fOut.Write(xml)
                    fOut.Close()
                    fixed.Push("Updated Roblox settings (" Join(appliedLabels, ", ") ")")
                }
            } catch Error as err {
                manual.Push("Failed to update GlobalBasicSettings_13.xml: " err.Message)
            }
        }
    } else if (env.winOk = 0 && GetRobloxHWND()) {
        ActivateRoblox()
        ExitFullScreen()
        Sleep(200)
        if (_CollectTutorialEnvStatus(false).winOk = 1)
            fixed.Push("Exited Roblox Fullscreen (Windowed)")
        else
            manual.Push("Exit Roblox Fullscreen (press F11 or Alt+Enter)")
    }

    if (fromPreflight) {
        if (env.scaleOk = 0 || (env.rbxMonDpi > 0 && env.rbxMonDpi != 96)) {
            try Run("ms-settings:display")
            manual.Push("Set Windows Display Scale to 100% (96 DPI)")
        }
        if (env.ocrOk = 0) {
            try Run("ms-settings:regionlanguage")
            manual.Push("Install English Windows OCR language pack")
        }
        if (env.uipiOk = 0)
            manual.Push("Run Macro as Administrator (or Roblox without Admin)")
        if (env.conflictOk = 0)
            manual.Push("Close conflicting tool: " env.conflictProc)
    }

    try UpdateTutorialStatus(true)

    resMsg := ""
    if (fixed.Length > 0) {
        resMsg .= "Applied fixes:`n"
        for f in fixed
            resMsg .= "• " f "`n"
        resMsg .= "`n"
    }
    if (manual.Length > 0) {
        resMsg .= "Remaining manual action(s):`n"
        for mItem in manual
            resMsg .= "• " mItem "`n"
    } else if (fixed.Length > 0) {
        resMsg .= fromPreflight
            ? "All fixable issues are resolved! Press " KeyDisplay(StartKey) " / Start to run."
            : "All auto-fixable Windows & Roblox settings are updated!"
    } else {
        resMsg := "All auto-fixable Windows & Roblox settings are already at recommended values!"
    }
    ModernMsgBox(fromPreflight ? "Preflight Fix All" : "Fix All", Trim(resMsg), "OK", (manual.Length > 0) ? "WARNING" : "")
}

_FixPreflightIssues(env) {
    _RunUnifiedFixAll(env, true)
}

_CheckStartPreflight() {
    env := _CollectTutorialEnvStatus(true)
    canFixRes := (env.resOk = 0 && _CanSetResolution1080p())
    issues := []
    if (env.conflictOk = 0)
        issues.Push("• Conflicting multi-client utility detected: " env.conflictProc " (please close it).")
    if (env.uipiOk = 0)
        issues.Push("• Admin / UIPI mismatch: Roblox is running as Administrator while Macro is not (run Macro as Admin or Roblox normally).")
    if (canFixRes)
        issues.Push("• Display Resolution is " env.physW "x" env.physH ", which is not a supported 16:9 resolution (1280x720 or higher; 1920x1080 is recommended).")
    if (env.scaleOk = 0 || (env.rbxMonDpi > 0 && env.rbxMonDpi != 96))
        issues.Push("• Display Scale is not 100% / 96 DPI (detected " env.scalePct "% / " env.dpi " DPI" (env.rbxDpi > 0 ? ", Roblox DPI=" env.rbxDpi : "") ").")
    if (env.taskOk = 0)
        issues.Push("• Windows Taskbar Auto-Hide is ON (set Taskbar to Always Visible).")
    if (env.ocrOk = 0)
        issues.Push("• English OCR language pack is missing (required by Windows OCR).")
    if (env.colorDistortOk = 0)
        issues.Push("• Display color filter is ON (HDR=" (env.hdrOn = 1 ? "ON" : "OFF") ", Night Light=" (env.nightLightOn = 1 ? "ON" : "OFF") "). Disable for accurate detection.")

    rbxBad := []
    if (env.camOk = 0)
        rbxBad.Push("Camera Mode")
    if (env.gfxOk = 0)
        rbxBad.Push("Graphics")
    if (env.winOk = 0)
        rbxBad.Push("Window Mode")
    if (env.fpsOk = 0)
        rbxBad.Push("Max FPS")
    if (env.textSizeOk = 0)
        rbxBad.Push("Text Size")
    if (env.navOk = 0)
        rbxBad.Push("UI Navigation")
    if (rbxBad.Length > 0)
        issues.Push("• Roblox setting(s) not at recommended values: " Join(rbxBad, ", ") ".")

    if (issues.Length = 0)
        return true

    hasAutoFix := (env.hdrOn = 1 || env.nightLightOn = 1 || env.taskOk = 0 || canFixRes || rbxBad.Length > 0)
    msg := "Cannot start macro due to environment issue(s):`n`n"
    for item in issues
        msg .= item "`n"
    msg .= hasAutoFix
        ? "`nClick 'Fix All' to automatically fix supported Windows && Roblox settings, or fix manually and try again."
        : "`nFix these issues and try again."
    ans := ModernMsgBox("Preflight Check Failed", msg, hasAutoFix ? "FIXALL_OK" : "OK", "WARNING")
    if (ans = "FIXALL")
        _FixPreflightIssues(env)
    return false
}

StartStrategy(*) {
    static startingLock := false
    global g_StartingStrategy, g_AbortStart, g_ModalDepth, g_StopRequested, g_BusyInMenu, Recording, g_StartInGame
    if (RunningStrategy || startingLock || RestartLock || g_ModalDepth > 0) {
        return
    }
    if (Recording) {
        ModernMsgBox("Recording In Progress", "Stop the current recording before starting a strategy.", "OK", "WARNING")
        return
    }
    partyError := PartyValidate()
    if (partyError != "") {
        ModernMsgBox("Party Settings", partyError, "OK", "WARNING")
        return
    }
    startingLock := true
    g_StartingStrategy := true
    g_AbortStart := false
    g_StopRequested := false
    g_BusyInMenu := false
    shouldLaunch := false
    try {
        FlushPendingConfigTimers(true)
        g_IsFirstLaunch := ReadIniInt(StateFile, "State", "IsFirstLaunch", 1)

        global RunningStrategy, gamemap, difficulty, requiredTowers, modifiers
        global autoChain, autoCaravan, autoDropTheBeat, AutoSkip, AbilitySpam, MoveEnabled, MoveDirection, MoveDuration
        global AutorunStartTime, TimescaleDepleted

        guiValid := false
        try guiValid := (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd))
        if (!guiValid)
            return

        stratFile := Trim(Strategy1Path)
        IniWrite(stratFile, SettingsFile, "Options", "Strategy1")

        if (stratFile == "" || !FileExist(stratFile)) {
            ModernMsgBox("Warning", "No valid strategy file is selected.", "OK", "WARNING")
            return
        }

        if (g_IsFirstLaunch = 1) {
            IniWrite(0, StateFile, "State", "IsFirstLaunch")
            ModernMsgBox("First Launch Setup", "Since this is your first time starting the macro, please read this so it can work properly:`n`n1. In the TDS settings, enable 'Prefer Vertical Upgrades'.`n2. In the TDS settings, set UI Scale to 'LARGE'.`n3. Set your Roblox Camera Mode to Classic.`n4. If your Roblox graphics quality is automatic, set it to manual.`n5. Turn off camera shake in TDS.`n6. Disable Dialog in TDS.`n7. Enable the UI Navigation toggle in the Roblox settings.`n8. Enable 'Show Tower Options' in TDS.`n9. Make sure Roblox runs at 60 FPS.`n`nThe recommended screen resolution is 1920x1080. Any 16:9 resolution from 1280x720 up to 4K (for example 1366x768, 1600x900, 2560x1440, and 3840x2160) is supported. The display scale must be 100%.`nThis macro needs a reasonably fast CPU. If your device is slow, you can still use it by increasing the delays.`nPlease join my Discord server to get help and read the FAQ.", "OK", "WARNING")
        }
        if (g_AbortStart || RestartLock)
            return

        if (!_CheckStartPreflight())
            return
        if (g_AbortStart || RestartLock)
            return

        IniDelete(StateFile, "State", "Coins")
        IniDelete(StateFile, "State", "Gems")
        IniDelete(StateFile, "State", "EXP")
        IniDelete(StateFile, "State", "TotalTriumphs")
        IniDelete(StateFile, "State", "TotalLosses")
        IniDelete(StateFile, "State", "LossStreak")
        IniDelete(StateFile, "State", "TotalTimeSeconds")
        IniDelete(StateFile, "State", "Timescale")
        try IniDelete(StateFile, "State", "TimescaleDepleted")
        TimescaleDepleted := 0
        _ApplyTimeScaleConfig()
        IniDelete(StateFile, "State", "StartTime")
        IniDelete(StateFile, "State", "TimeWhenStartedPlaying")
        IniDelete(StateFile, "State", "Equipped")
        try IniDelete(StateFile, "State", "Mode")
        try IniDelete(StateFile, "State", "ForceRobloxRestart")
        try IniDelete(StateFile, "State", "RejoinReason")
        try IniDelete(StateFile, "State", "DetectedMismatchMap")
        try IniDelete(StateFile, "State", "LastStepTick")

        AutorunStartTime := 0
        LoadStrategyFile(stratFile)

        stratWarnings := _ValidateStrategySteps()
        if (stratWarnings.Length > 0) {
            warnPreview := ""
            maxShow := Min(8, stratWarnings.Length)
            Loop maxShow
                warnPreview .= "• " stratWarnings[A_Index] "`n"
            if (stratWarnings.Length > maxShow)
                warnPreview .= "...and " (stratWarnings.Length - maxShow) " more.`n"
            ansStrat := ModernMsgBox("Strategy Check Warning", "Potential issues were found in the strategy file:`n`n" warnPreview "`nStart the strategy anyway?", "YESNO", "WARNING")
            if (ansStrat != "YES") {
                g_AbortStart := true
                return
            }
        }

        if (requiredTowers != "" && !AutoEquip)
            ModernMsgBox("Required Towers", requiredTowers, "OK")
        if (g_AbortStart || RestartLock)
            return

        IniWrite(1, StateFile, "State", "Running")
        IniWrite(stratFile, StateFile, "State", "Strategy")
        if (gamemap != "")
            IniWrite(gamemap, StateFile, "State", "Map")
        if (difficulty != "")
            IniWrite(difficulty, StateFile, "State", "Mode")

        try MainGui.Hide()
        g_StartInGame := (AlreadyInGame = 1 || AlreadyInGame = "1")
        RunningStrategy := true

        time := FormatTime(, "HH:mm:ss")
        SplitPath(stratFile, &fileName)
        startInfo := "[" time "] Started strategy: " fileName "`n"
        startInfo .= "Map = " gamemap "`nMode = " difficulty "`nTimescale = " TimeScaleMode "`nRequired Towers: " requiredTowers
        if (modifiers != "")
            startInfo .= "`nModifiers: " modifiers
        SendToWebhookInstant(startInfo,, flush := false)

        shouldLaunch := (RunningStrategy && !RestartLock && !g_AbortStart)
    } finally {
        g_StartingStrategy := false
        startingLock := false
    }

    if (shouldLaunch) {
        ShowDebugConsole()
        SetTimer(_LaunchStrategyAsync, -1)
    }
}

_ReleaseMovementKeys() {
    for k in ["w", "a", "s", "d", "o", "sc011", "sc01e", "sc01f", "sc020", "sc012", "sc02a", "RButton"]
        try SendEvent("{" k " up}")
}

StopStrategy(*) {
    global RunningStrategy, AutorunStartTime, RestartLock, g_StartingStrategy, g_AbortStart, g_StopRequested, g_BusyInMenu, watchdogPID, LogLines, TimescaleDepleted, Recording
    static stopping := false

    if (Recording) {
        StopRecord()
        return
    }
    if (stopping || (IsSet(RestartLock) && RestartLock))
        return
    stopping := true
    try {
        g_StopRequested := true
        g_BusyInMenu := false

        if (IsSet(g_StartingStrategy) && g_StartingStrategy)
            g_AbortStart := true

        _ReleaseMovementKeys()

        if (IsSet(RunningStrategy) && RunningStrategy) {
            RunningStrategy := false
            try IniWrite(0, StateFile, "State", "Running")
            try IniWrite(0, StateFile, "State", "Strategy")
            try SetTimer(UseAbilities, 0)
            try SetTimer(checkCondition, 0)
            try SetTimer(CheckPopups, 0)

            if (AutorunStartTime > 0) {
                runtime := FormatRuntime(AutorunStartTime)
                LogToConsole("Strategy stopped. Runtime: " runtime)
                time := FormatTime(, "HH:mm:ss")
                SendToWebhookInstant("[" time "] Strategy stopped. Runtime: " runtime,, false)
                try IniDelete(StateFile, "State", "StartTime")
                AutorunStartTime := 0
            }
            LogLines := []
            for k in ["Coins", "Gems", "EXP", "TotalTriumphs", "TotalLosses", "LossStreak", "TotalTimeSeconds", "Timescale", "TimescaleDepleted", "TimeWhenStartedPlaying", "Equipped", "Mode", "ForceRobloxRestart", "RejoinReason", "DetectedMismatchMap", "LastStepTick"]
                try IniDelete(StateFile, "State", k)
            TimescaleDepleted := 0
            SafeReload()
        } else {
            hasWatchdog := (IsSet(watchdogPID) && watchdogPID != "")
            if (!hasWatchdog) {
                prevDetect := A_DetectHiddenWindows, prevTitleMode := A_TitleMatchMode
                DetectHiddenWindows(true), SetTitleMatchMode(2)
                try hasWatchdog := WinExist("watchdog.ahk ahk_class AutoHotkey") ? true : false
                finally DetectHiddenWindows(prevDetect), SetTitleMatchMode(prevTitleMode)
            }
            if (hasWatchdog)
                KillSubmacros()
        }
    } finally {
        stopping := false
    }
}

CataclysmPath() {
    AlignCamera(true, false)

    SendEvent("{WheelUp}")
}

SimplicityPath() {
    global RunningStrategy
    attempts := 0
    Loop {
        if (!_StrategyActive())
            return
        AlignCamera(false, false)
        if (!_StrategyActive())
            return
        try {
            SendEvent("{sc01f Down}")
            HyperSleep(2500)
            SendEvent("{sc01f Up}")
            if (!_WaitCancellable(300, _StrategyInactive))
                return
            SendEvent("{sc01f Down}")
            SendEvent("{sc020 Down}")
            HyperSleep(2000)
            SendEvent("{sc01f Up}")
            SendEvent("{sc020 Up}")
            if (!_WaitCancellable(300, _StrategyInactive))
                return
            SendEvent("{sc01e Down}")
            HyperSleep(125)
            SendEvent("{sc01e Up}")
            if (!_WaitCancellable(300, _StrategyInactive))
                return
            SendEvent("{sc01f Down}")
            SendEvent("{sc020 Down}")
            HyperSleep(2000)
            SendEvent("{sc01f Up}")
            SendEvent("{sc020 Up}")
            if (!_WaitCancellable(300, _StrategyInactive))
                return
            Send("{sc011 Down}")
            HyperSleep(1300)
            Send("{sc011 Up}")
        } finally {
            if (!_StrategyActive()) {
                for k in ["sc01f", "sc020", "sc01e", "sc011"]
                    try SendEvent("{" k " Up}")
            }
        }
        if (!_StrategyActive())
            return

        modifiers_str := (modifiers is Array) ? Join(modifiers) : String(modifiers)

        if (FileExist("Resources\Maps\Simplicity.png") && CheckTheMap = 1 && !RegExMatch(modifiers_str, "i)fog"))
        {
            getRobloxPos(,,&w,&h)
            FoundMap := false
            Loop 5 {
                if (!_StrategyActive())
                    return
                res := AdvancedImageSearch("Resources\Maps\Simplicity.png", 0, 0, w, h, 0.5, 2)
                
                if (res.score > 0.65) {
                    FoundMap := true
                    LogToConsole("break " res.score )
                    break
                }
                
                if (!_WaitCancellable(300, _StrategyInactive))
                    return
            }

            if (!FoundMap) {
                if (attempts > 3 && !Recording)
                    SafeReload()
                LogToConsole("Can't detect the correct position! Resetting..", true)
                resetCharacter()
                if (!_WaitCancellable(7500, _StrategyInactive))
                    return
                attempts++
                continue
            }
        }
        break
    }
}

ToggleAutoskip() {
    global AutoSkip
    if AutoSkip = "ON" {
        AutoSkip := "OFF"
        LogToConsole("Toggled auto-skip: OFF")
    } else {
        AutoSkip := "ON"
        LogToConsole("Toggled auto-skip: ON")
    }
}

ChangeTargets(towerID, target) {
    global LastOpenedTowerID, needtocheckTowerUI, Towers, ResV2, ResV1, canBeUpgraded, unfocusX, unfocusY, canUseAbility, RunningStrategy
    if (!Towers.Has(towerID)) {
        LogToConsole("Tower " towerID " not found for ChangeTargets!")
        return false
    }
    canUseAbility := false
    try {
        if (LastOpenedTowerID != towerID) {
            Click(Towers[towerID].x, Towers[towerID].y)
            Sleep 250
        } else {
            MouseMove(0, ScaleY(50),, "R")
        }

        LastOpenedTowerID := towerID
        needtocheckTowerUI := true
        attempts := 0
        outerAttempts := 0
        targets := ["First Enemy", "Last Enemy", "Strongest", "Weakest", "Closest", "Farthest", "Random"]

        LogToConsole("Changing " towerID " targets to " target "...")

        upgTime := A_TickCount
        Loop {
            outerAttempts++
            if (!_StrategyActive() || outerAttempts > 8) {
                LogToConsole("Failed to change " towerID " target to " target)
                return false
            }
            openedSuccessfully := false
            StartTime := A_TickCount

            needtocheckTowerUI := true

            if (needtocheckTowerUI || (!IsObject(ResV2) && !IsObject(ResV1))) {
                openedSuccessfully := waitForTowerUI(&ResV2, &ResV1)

                if (!openedSuccessfully && canBeUpgraded) {
                    attempts++
                    if (attempts > 30) {
                        LogToConsole("Tower " towerID " menu not found after 30 attempts, reloading...", true)
                        SafeReload()
                        return false
                    }
                    variation := Random(-4, 4)
                    Click(Towers[towerID].x, Towers[towerID].y + ScaleY(variation))
                    Sleep(100)
                    continue
                } else {
                    attempts := 0
                    needtocheckTowerUI := false
                }
            }

            startedSearching := A_TickCount
            loop {
                if (!_StrategyActive() || A_TickCount - startedSearching > 5000)
                {
                    LogToConsole("Failed to change tower targets...", true)
                    return false
                }

                getRobloxPos(,,&w,&h)
                left := AdvancedImageSearch("Resources/TowerUI/left.png", 0,0,w/2,h/1.3)

                if left.score > 0.66 {
                    bandY := Max(0, left.y - ScaleY(60))
                    bandH := Min(h - bandY, ScaleY(120))
                    right := AdvancedImageSearch("Resources/TowerUI/right.png", left.x+20, bandY, Round(w/2) - left.x, bandH)
                    if (right.score <= 0.66)
                        right := AdvancedImageSearch("Resources/TowerUI/right.png", left.x+20,0,w/2,h/1.3)
                    if right.score > 0.66 {
                        break
                    } 
                }
                Sleep 150
            }

            currentTarget := Towers[towerID].HasProp("target") ? Towers[towerID].target : "First Enemy"
            currentIndex := 0
            targetIndex := 0

            for index, name in targets {
                if (name == currentTarget)
                    currentIndex := index
                if (name == target)
                    targetIndex := index
            }

            if (targetIndex == 0) {
                LogToConsole("Invalid target '" target "' for " towerID)
                return false
            }

            if (currentIndex == 0)
                currentIndex := 1

            if (currentIndex == targetIndex) {
                Towers[towerID].target := target
            } else {
                diffRight := targetIndex - currentIndex
                if (diffRight < 0)
                    diffRight += 7

                diffLeft := currentIndex - targetIndex
                if (diffLeft < 0)
                    diffLeft += 7

                if (diffRight <= diffLeft) {
                    clickCount := diffRight
                    buttonToClick := right
                } else {
                    clickCount := diffLeft
                    buttonToClick := left
                }

                Loop clickCount {
                    Click(buttonToClick.x, buttonToClick.y)
                    Sleep 150
                }
                Towers[towerID].target := target
            }

            Sleep 150
            getRobloxPos(,,&w,&h)
            tBandX := Max(0, left.x)
            tBandY := Max(0, left.y - ScaleY(60))
            tBandW := Max(ScaleX(180), Min(Round(w * 0.5) - tBandX, (right.x - left.x) + ScaleX(80)))
            tBandH := Min(h - tBandY, ScaleY(120))
            checkTargetImg := AdvancedImageSearch("Resources/TowerUI/" target ".png", tBandX, tBandY, tBandW, tBandH)
            if (checkTargetImg.score > 0.66) {
                LogToConsole("Successfully changed tower's target to " target)
                break
            }

            Click(ScaleX(unfocusX), ScaleY(unfocusY))
            Sleep 250

            LastOpenedTowerID := ""
            Click(Towers[towerID].x, Towers[towerID].y)
            Sleep 250
            LastOpenedTowerID := towerID
            needtocheckTowerUI := true

            reopenAttempts := 0
            Loop {
                if (!_StrategyActive())
                    return false
                openedSuccessfully := false
                if (needtocheckTowerUI || (!IsObject(ResV2) && !IsObject(ResV1))) {
                    openedSuccessfully := waitForTowerUI(&ResV2, &ResV1)
                    if (!openedSuccessfully && canBeUpgraded) {
                        reopenAttempts++
                        if (reopenAttempts > 30) {
                            LogToConsole("Tower " towerID " menu not found on target verify, reloading...", true)
                            SafeReload()
                            return false
                        }
                        variation := Random(-4, 4)
                        Click(Towers[towerID].x, Towers[towerID].y + ScaleY(variation))
                        Sleep(100)
                        continue
                    } else {
                        needtocheckTowerUI := false
                        break
                    }
                }
                break
            }

            getRobloxPos(,,&w,&h)
            checkTargetImg := AdvancedImageSearch("Resources/TowerUI/" target ".png", 0,0,w/2,h/1.3)
            
            if (checkTargetImg.score > 0.66) {
                LogToConsole("Successfully changed tower's target to " target)
                break
            }

            bestScore := 0
            detectedTarget := "First Enemy"
            
            for index, name in targets {
                imgScan := AdvancedImageSearch("Resources/TowerUI/" name ".png", 0,0,w/2,h/1.3)
                if (imgScan.score > bestScore) {
                    bestScore := imgScan.score
                    detectedTarget := name
                }
            }

            Towers[towerID].target := detectedTarget
            
            if (detectedTarget == target) {
                LogToConsole("Successfully changed tower's target to " target)
                break
            }
        }
        return true
    } finally {
        canUseAbility := true
    }
}

CloneTower(towerId, x, y, wait := 0) {
    global Towers, unfocusX, unfocusY, LastOpenedTowerID, CancelPlacementKey, HologramKey, canUseAbility, RunningStrategy

    if (!Towers.Has(towerID)) {
        LogToConsole("Tower " towerID " not found!")
        return false
    }

    x := sX(x, StrategyWidth)
    y := sY(y, StrategyHeight)
    if (!IsInteger(x) || !IsInteger(y)) {
        LogToConsole("CloneTower failed: Roblox window unavailable.")
        return false
    }

    if (wait > 0 && !Recording) {
        if (!_SleepWhileRunning(wait, true))
            return false
    }

    canUseAbility := false
    try {
        SendEvent("{" CancelPlacementKey "}")
        Sleep 50

        cloneAttempts := 0
        placeErrRetries := 0
        cashWaitStart := 0
        loop {
            cloneAttempts++
            if (!_StrategyActive() || cloneAttempts > 15) {
                LogToConsole("CloneTower failed after " (cloneAttempts - 1) " attempts for " towerId)
                return false
            }

            SendEvent("{" CancelPlacementKey "}")
            Click(ScaleX(unfocusX), ScaleY(unfocusY))
            LastOpenedTowerID := ""
            Sleep(100)

            SendEvent("{" HologramKey "}")
            Sleep 300

            _TryAutoChain(true, false, false)
            if (_CloneDetectHologramCooldown()) {
                retryDelayMs := _CloneRetryDelayMs()
                LogToConsole("Failed to clone " towerId "! (hologram cooldown) Retrying in " Round(retryDelayMs / 1000, 2) "s (5 game seconds)...")
                canUseAbility := true
                if (!_SleepWhileRunning(retryDelayMs, true, false))
                    return false
                canUseAbility := false
                continue
            }

            baseX := Towers[towerId].x
            baseY := Towers[towerId].y

            found := false
            startTime := A_TickCount

            while (!found && (A_TickCount - startTime < 6000)) {
                if (!_StrategyActive())
                    return false
                loop 15 {
                    variationY := A_Index - 8 

                    MouseMove(baseX, baseY + variationY)
                    _TryAutoChain(true, false, false)
                    _TryAutoCaravan(true)
                    Sleep 270 

                    MouseGetPos(&mx, &my)
                    
                    cashX := mx + 69 
                    cashY := my - 59
                    
                    hoverX1 := cashX - 20
                    hoverY1 := cashY - 5
                    hoverX2 := cashX + 10
                    hoverY2 := cashY + 5

                    if PixelSearch(&Fx, &Fy, hoverX1, hoverY1, hoverX2, hoverY2, 0x99BFD4, 6) {
                        found := true
                        MouseClick()
                        break 2
                    }
                }
                
                if (!found) {
                    if (!_SleepWhileRunning(100, true, false))
                        return false
                }
            }

            if !found {
                MouseClick(, baseX, baseY)
            }

            if (!_SleepWhileRunning(100, true, false))
                return false

            _TryAutoChain(true, false, false)
            openedUI := waitForTowerUI(,,150)
            _TryAutoChain(true, false, false)
            if (openedUI) {
                LogToConsole("Failed to clone tower: accidentally opened upgrade ui! Retrying again..")
                Click(ScaleX(unfocusX), ScaleY(unfocusY))
                if (!_SleepWhileRunning(350, true, false))
                    return false
                continue
            }

            MouseMove(x,y)
            Sleep 90
            hadPreClickStun := (_CloneDetectPlacementError(false) = "tower is stunned")
            MouseClick(, x, y)

            Sleep 100
            errReason := ""
            Loop 2 {
                sawOtherRed := false
                errReason := _CloneDetectPlacementError(hadPreClickStun, &sawOtherRed)
                if (errReason != "" || sawOtherRed || A_Index = 2)
                    break
                Sleep 100
            }
            _TryAutoChain(true, false, false)
            if (errReason != "") {
                SendEvent("{" CancelPlacementKey "}")
                if (errReason = "invalid placement") {
                    placeErrRetries++
                    if (placeErrRetries <= 2) {
                        retryDelayMs := _CloneRetryDelayMs()
                        LogToConsole("Failed to clone " towerId " (" errReason "). Retrying in " Round(retryDelayMs / 1000, 2) "s (5 game seconds)...")
                        canUseAbility := true
                        if (!_SleepWhileRunning(retryDelayMs, true, false))
                            return false
                        canUseAbility := false
                        continue
                    }
                    LogToConsole("Failed to clone " towerId " (" errReason ").")
                    return false
                }
                if (errReason = "insufficient cash") {
                    ; Not an error: wait for the money (auto chain and abilities keep running), then place it. The wait is bounded so the strategy can never stall forever.
                    if (cashWaitStart = 0) {
                        cashWaitStart := A_TickCount
                        LogToConsole("Not enough cash to clone " towerId " yet; waiting for the money, then placing it.")
                    }
                    if (A_TickCount - cashWaitStart > 180000) {
                        LogToConsole("Gave up cloning " towerId ": still not enough cash after 3 minutes.")
                        return false
                    }
                    cloneAttempts--
                    canUseAbility := true
                    if (!_SleepWhileRunning(1500, true, false))
                        return false
                    canUseAbility := false
                    continue
                }
                retryDelayMs := _CloneRetryDelayMs()
                LogToConsole("Failed to clone " towerId "! (" errReason ") Retrying in " Round(retryDelayMs / 1000, 2) "s (5 game seconds)...")
                canUseAbility := true
                if (!_SleepWhileRunning(retryDelayMs, true, false))
                    return false
                canUseAbility := false
                continue
            }

            Sleep 50
            SendEvent("{" CancelPlacementKey "}")

            if (!_SleepWhileRunning(260, true, false))
                return false

            MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))

            LogToConsole("Successfully cloned tower " towerId ".")
            break
        }
        return true
    } finally {
        canUseAbility := true
    }
}

BrawlerReposition(towerId, x, y) {
    global Towers, unfocusX, unfocusY, LastOpenedTowerID, CancelPlacementKey, RepoKey, canUseAbility, RunningStrategy

    x := sX(x, StrategyWidth)
    y := sY(y, StrategyHeight)
    if (!IsInteger(x) || !IsInteger(y)) {
        LogToConsole("BrawlerReposition failed: Roblox window unavailable.")
        return false
    }

    canUseAbility := false
    try {
        repoAttempts := 0
        loop {
            repoAttempts++
            if (!_StrategyActive() || repoAttempts > 12) {
                LogToConsole("BrawlerReposition failed after " (repoAttempts - 1) " attempts.")
                return false
            }

            if (!Towers.Has(towerID)) {
                LogToConsole("Tower " towerID " not found!")
                return false
            }

            SendEvent("{" CancelPlacementKey "}")
            Sleep 20

            if (LastOpenedTowerID != towerId && LastOpenedTowerID != "") {
                click(ScaleX(unfocusX), ScaleY(unfocusY))
            }

            Sleep 50

            if (LastOpenedTowerID != towerId) {
                click(Towers[towerId].x, Towers[towerId].y)
                LastOpenedTowerID := towerId
            }

            attempts := 0
            
            Loop {
                if (!_StrategyActive())
                    return false
                opened := waitForTowerUI()
                if opened {
                    attempts := 0
                    break
                } else {
                    attempts++
                    if (attempts > 30) {
                        LogToConsole("Tower " towerID " menu not found after 30 attempts, reloading...", true)
                        SafeReload()
                        return false
                    }
                    variation := Random(-4, 4)
                    Click(Towers[towerId].x, Towers[towerId].y + ScaleY(variation))
                    Sleep(100)
                    continue
                }

            }

            getRobloxPos(,,&w,&h)
            send "{" RepoKey "}"

            x1 := Round(w * 0.2)
            y1 := Round(h * 0.18)
            x2 := Round(w * 0.7)
            y2 := Round(h * 0.3)

            Sleep 300

            if (ImageSearch(&fx,&fy,x1,y1,x2,y2, "*Trans000000 *50 " A_WorkingDir "/Resources/reposition_cooldown.png") || ReadMessage(["reposition", "ability", "is on", "cooldown", "ility"])) {
                LogToConsole("Failed to reposition brawler! Retrying again in 4.5 seconds...")
                if (!_SleepWhileRunning(4500, true))
                    return false
                continue
            }

            placeattempts := 0
            px := x, py := y
            Loop {
                if (!_StrategyActive())
                    return false
                placeattempts++

                if (placeattempts > 5) {
                    Send("{" CancelPlacementKey "}")
                    LogToConsole("Failed to reposition brawler :( ")
                    return false
                }

                MouseMove(px,py)
                Sleep 20
                MouseClick()

                sleep 400

                if (ImageSearch(&fx,&fy,x1,y1,x2,y2, "*Trans000000 *50 " A_WorkingDir "/Resources/cannot_place_here.png") || ReadMessage(["cannot", "here", "hereg", "herd", "here!", "cann", "cannd", "hed"],,["need", "more", "to"],"\$|\d")) {
                    LogToConsole("Failed to reposition brawler: cannot place here! Retrying..")
                    if (!_SleepWhileRunning(4400, true))
                        return false
                    variation := Random(-3, 3)
                    py := y + variation
                    continue
                } else {
                    break
                }
            }

            if (ImageSearch(&fx,&fy,x1,y1,x2,y2, "*Trans000000 *50 " A_WorkingDir "/Resources/stunned.png") || ReadMessage(["error", "that", "cannot", "cann", "activated", "while", "tower", "tmeer", "stunned"],,["need", "more", "to"],"\$|\d")) {
                LogToConsole("Failed to reposition brawler! Retrying again in 4.5 seconds...")
                if (!_SleepWhileRunning(4400, true))
                    return false
                continue
            }

            Towers[towerId].x := px
            Towers[towerId].y := py
            LogToConsole("Successfully reposited " towerId " to " px ", " py ".")
            break
        }
        return true
    } finally {
        canUseAbility := true
    }
}

ActivateRaiseTheDead(wait := 0) {
    global CancelPlacementKey, LastOpenedTowerID, unfocusX, unfocusY, RaiseDeadKey

    if (wait > 0 && !Recording) {
        if (!_SleepWhileRunning(wait, true))
            return false
    }

    SendEvent("{" CancelPlacementKey "}")
    if (LastOpenedTowerID != "") {
        Click(ScaleX(unfocusX), ScaleY(unfocusY))
        Sleep(450)
    }

    SendEvent("{" RaiseDeadKey "}")
    LogToConsole("Successfully activated 'Raise the Dead'")
}

_IniWriteIfChanged(file, section, key, value) {
    global g_SettingsCacheEpoch
    static savedVals := Map(), savedEpoch := -1
    if (savedEpoch != g_SettingsCacheEpoch || !FileExist(file)) {
        savedVals := Map()
        savedEpoch := g_SettingsCacheEpoch
    }
    cacheKey := section "`n" key
    valStr := String(value)
    if (savedVals.Has(cacheKey) && savedVals[cacheKey] == valStr)
        return
    IniWrite(value, file, section, key)
    savedVals[cacheKey] := valStr
}

SaveDiscordSettingsQuiet(*) {
    SaveWebhookSettingsInternal()
}

SaveWebhookSettingsInternal() {
    global WebhookLink, WebhookLink2, WebhookSepatateTriumphScreenshots, WebhookEnabled, SendCurrenciesEnabled, WebhookDebugLogs, WebhookScreenshots, WebhookTriumphScreenshots
    global WebhookUserID, PingOnWin, PingOnLoss, PingOnLossStreak, LossStreakThreshold, PingOnTimescale
    
    if !IsSet(MainGui) or !MainGui
        return
        
    try {
        WebhookLink := WebhookLinkCtrl.Value
        WebhookLink2 := WebhookLinkCtrl2.Value
        WebhookSepatateTriumphScreenshots := WebhookSepatateTriumphScreenshotsCtrl.Value
        WebhookEnabled := WebhookEnabledCtrl.Value
        SendCurrenciesEnabled := SendCurrCtrl.Value
        WebhookDebugLogs := DebugLogsCtrl.Value
        WebhookScreenshots := WebhookScreenshotsCtrl.Value
        WebhookTriumphScreenshots := WebhookTriumphScreenshotsCtrl.Value
        WebhookUserID := WebhookUserIDCtrl.Value
        PingOnWin := WebhookPingOnWinCtrl.Value
        PingOnLoss := WebhookPingOnLossCtrl.Value
        PingOnLossStreak := WebhookPingOnLossStreakCtrl.Value
        rawStreak := Trim(WebhookLossStreakEdit.Value)
        if IsInteger(rawStreak)
            LossStreakThreshold := Max(1, Min(99, Integer(rawStreak)))
        PingOnTimescale := WebhookPingOnTimescaleCtrl.Value
        _IniWriteIfChanged(SettingsFile, "Webhook", "Link", WebhookLink)
        _IniWriteIfChanged(SettingsFile, "Webhook", "Link2", WebhookLink2)
        _IniWriteIfChanged(SettingsFile, "Webhook", "WebhookUserID", WebhookUserID)
        _IniWriteIfChanged(SettingsFile, "Webhook", "PingOnWin", PingOnWin)
        _IniWriteIfChanged(SettingsFile, "Webhook", "PingOnLoss", PingOnLoss)
        _IniWriteIfChanged(SettingsFile, "Webhook", "PingOnLossStreak", PingOnLossStreak)
        _IniWriteIfChanged(SettingsFile, "Webhook", "LossStreakThreshold", LossStreakThreshold)
        _IniWriteIfChanged(SettingsFile, "Webhook", "PingOnTimescale", PingOnTimescale)
        _IniWriteIfChanged(SettingsFile, "Webhook", "Enabled", WebhookEnabled)
        _IniWriteIfChanged(SettingsFile, "Webhook", "SendCurrencies", SendCurrenciesEnabled)
        _IniWriteIfChanged(SettingsFile, "Webhook", "WebhookDebugLogs", WebhookDebugLogs)
        _IniWriteIfChanged(SettingsFile, "Webhook", "WebhookScreenshots", WebhookScreenshots)
        _IniWriteIfChanged(SettingsFile, "Webhook", "WebhookTriumphScreenshots", WebhookTriumphScreenshots)
        _IniWriteIfChanged(SettingsFile, "Webhook", "WebhookSepatateTriumphScreenshots", WebhookSepatateTriumphScreenshots)
    }
}

_KeyOrDefault(v, def) {
    v := Trim(v)
    return (v != "" && KeyCanon(v) != "") ? v : def
}

_SettingsKeyBoxes() {
    global ChainKeyCtrl, BeatKeyCtrl, CaravanKeyCtrl, RaiseDeadKeyCtrl, HologramKeyCtrl, RepoKeyCtrl
    global UpgradeTowerGCtrl, UpgradeTowerGBCtrl, CancelPlacementKeyCtrl, SellTowerGCtrl
    return [ChainKeyCtrl, BeatKeyCtrl, CaravanKeyCtrl, RaiseDeadKeyCtrl, HologramKeyCtrl, RepoKeyCtrl
          , UpgradeTowerGCtrl, UpgradeTowerGBCtrl, CancelPlacementKeyCtrl, SellTowerGCtrl]
}

; Rejects a key that another TDS keybind already uses.
_SettingsKeyValidate(ctrl, newKey) {
    canon := KeyCanon(newKey)
    for box in _SettingsKeyBoxes() {
        if (box != ctrl && box.Value != "" && KeyCanon(box.Value) = canon)
            return "'" KeyDisplay(newKey) "' is already used by another keybind."
    }
    return ""
}

_SettingsKeyChanged(*) {
    SetTimer(SaveAllSettingsQuiet, -300)
}
SaveAllSettingsQuiet(*) {
    SaveAllSettingsInternal()
}

SaveAllSettingsInternal() {
    global ChainKey, BeatKey, CaravanKey, CancelPlacementKey, TimeScaleMode, UseTimeScale
    global TimeScaleMultiplier, VipLink, UseVipServer, VipMapSelection, AlreadyInGame, DebugConsole
    global UseRestartBtn, UsePlayAgainBtn, CheckTheMap
    global SettingsFile, OverlayHWND
    global DefaultMouseSpeed, MouseDelay, KeyDelay, UpgradeDelay, ScrollDelay
    global RaiseDeadKey, HologramKey, RepoKey, CollectPlaytimeRewards, UpgradeTowerGKey, UpgradeTowerGBKey, UseHForUpgrade, UseNumbersForHotbar
    global ChainKeyCtrl, BeatKeyCtrl, CaravanKeyCtrl, CancelPlacementKeyCtrl, UpgradeTowerGCtrl, UpgradeTowerGBCtrl
    global RaiseDeadKeyCtrl, HologramKeyCtrl, RepoKeyCtrl, TimeScaleModeCtrl, VipLinkCtrl, UseVipServerCtrl, VipMapSelectionCtrl, AlreadyInGameCtrl, DebugConsoleCtrl
    global UseRestartBtnCtrl, UsePlayAgainBtnCtrl, CheckTheMapCtrl, UseNumbersForHotbarCtrl, CollectPlaytimeRewardsCtrl, UseUpgradeHCtrl
    global MouseSpeedUpDown, MouseDelayUpDown, KeyDelayUpDown, UpgradeDelayCtrl, ScrollDelayCtrl
    global SellTowerGKey, SellTowerGCtrl, AlwaysOnTop, AutoCloseChat, AlwaysOnTopCtrl, AutoCloseChatCtrl, HardcoreMapSelection, HardcoreMapSelectionCtrl

    if !IsSet(MainGui) or !MainGui
        return

    try {
        tempChainKey := _KeyOrDefault(ChainKeyCtrl.Value, "C")
        tempBeatKey := _KeyOrDefault(BeatKeyCtrl.Value, "B")
        tempCaravanKey := _KeyOrDefault(CaravanKeyCtrl.Value, "J")
        tempCancelPlacementKey := _KeyOrDefault(CancelPlacementKeyCtrl.Value, "Q")
        tempUpgradeTowerGKey := _KeyOrDefault(UpgradeTowerGCtrl.Value, "E")
        tempUpgradeTowerGBKey := _KeyOrDefault(UpgradeTowerGBCtrl.Value, "Z")
        tempSellKey := _KeyOrDefault(SellTowerGCtrl.Value, "")
        tempRaiseDeadKey := _KeyOrDefault(RaiseDeadKeyCtrl.Value, "V")
        tempHologramKey := _KeyOrDefault(HologramKeyCtrl.Value, "K")
        tempRepoKey := _KeyOrDefault(RepoKeyCtrl.Value, "L")

        UsedKeys := Map()
        hasKeyError := false
        for k in [tempChainKey, tempBeatKey, tempCaravanKey, tempCancelPlacementKey, tempUpgradeTowerGKey
                , tempUpgradeTowerGBKey, tempSellKey, tempRaiseDeadKey, tempHologramKey, tempRepoKey] {
            if (k = "")
                continue
            canon := KeyCanon(k)
            if (UsedKeys.Has(canon)) {
                hasKeyError := true
                break
            }
            UsedKeys[canon] := true
        }

        if (!hasKeyError) {
            ChainKey := tempChainKey
            BeatKey := tempBeatKey
            CaravanKey := tempCaravanKey
            CancelPlacementKey := tempCancelPlacementKey
            UpgradeTowerGKey := tempUpgradeTowerGKey
            UpgradeTowerGBKey := tempUpgradeTowerGBKey
            SellTowerGKey := tempSellKey
            RaiseDeadKey := tempRaiseDeadKey
            HologramKey := tempHologramKey
            RepoKey := tempRepoKey
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "SellTower", SellTowerGKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "Chain", ChainKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "Beat", BeatKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "Caravan", CaravanKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "CancelPlacement", CancelPlacementKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "UpgradeTower", UpgradeTowerGKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "UpgradeBottom", UpgradeTowerGBKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "RaiseTheDead", RaiseDeadKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "Hologram", HologramKey)
            _IniWriteIfChanged(SettingsFile, "Hotkeys", "Repo", RepoKey)
            RegisterRecordingHotkeys()
        }

        TimeScaleMode := (TimeScaleModeCtrl.Text = "") ? "OFF" : TimeScaleModeCtrl.Text
        VipLink := VipLinkCtrl.Value
        UseVipServer := UseVipServerCtrl.Value
        VipMapSelection := VipMapSelectionCtrl.Value
        AlreadyInGame := AlreadyInGameCtrl.Value ? 1 : 0
        prevDebugConsole := DebugConsole
        DebugConsole := DebugConsoleCtrl.Value ? 1 : 0
        UseRestartBtn := UseRestartBtnCtrl.Value
        UsePlayAgainBtn := UsePlayAgainBtnCtrl.Value
        CheckTheMap := CheckTheMapCtrl.Value
        HardcoreMapSelection := HardcoreMapSelectionCtrl.Value
        UseNumbersForHotbar := UseNumbersForHotbarCtrl.Value
        CollectPlaytimeRewards := CollectPlaytimeRewardsCtrl.Value
        UseHForUpgrade := UseUpgradeHCtrl.Value
        AutoCloseChat := AutoCloseChatCtrl.Value ? 1 : 0
        prevOnTop := AlwaysOnTop
        AlwaysOnTop := AlwaysOnTopCtrl.Value ? 1 : 0
        if (AlwaysOnTop != prevOnTop)
            MainGui.Opt(AlwaysOnTop ? "+AlwaysOnTop" : "-AlwaysOnTop")
        
        DefaultMouseSpeed := IsInteger(MouseSpeedUpDown.Value) ? Max(0, Integer(MouseSpeedUpDown.Value)) : 2
        MouseDelay := IsInteger(MouseDelayUpDown.Value) ? Max(0, Integer(MouseDelayUpDown.Value)) : 10
        KeyDelay := IsInteger(KeyDelayUpDown.Value) ? Max(0, Integer(KeyDelayUpDown.Value)) : 20
        UpgradeDelay := IsInteger(UpgradeDelayCtrl.Value) ? Max(0, Integer(UpgradeDelayCtrl.Value)) : 200
        ScrollDelay := IsInteger(ScrollDelayCtrl.Value) ? Max(0, Integer(ScrollDelayCtrl.Value)) : 1000
        
        _IniWriteIfChanged(SettingsFile, "Options", "TimeScaleMode", TimeScaleMode)
        _IniWriteIfChanged(SettingsFile, "Options", "VipLink", VipLink)
        _IniWriteIfChanged(SettingsFile, "Options", "UseVipServer", UseVipServer)
        _IniWriteIfChanged(SettingsFile, "Options", "VipMapSelection", VipMapSelection)
        _IniWriteIfChanged(SettingsFile, "Options", "AlreadyInGame", AlreadyInGame)
        _IniWriteIfChanged(SettingsFile, "Options", "DebugConsole", DebugConsole)
        _IniWriteIfChanged(SettingsFile, "Options", "UseRestartBtn", UseRestartBtn)
        _IniWriteIfChanged(SettingsFile, "Options", "UsePlayAgainBtn", UsePlayAgainBtn)
        _IniWriteIfChanged(SettingsFile, "Options", "CheckTheMap", CheckTheMap)
        _IniWriteIfChanged(SettingsFile, "Options", "HardcoreMapSelection", HardcoreMapSelection)
        _IniWriteIfChanged(SettingsFile, "Options", "UseNumbers", UseNumbersForHotbar)
        _IniWriteIfChanged(SettingsFile, "Options", "CollectPlaytimeRewards", CollectPlaytimeRewards)
        _IniWriteIfChanged(SettingsFile, "Options", "UseHotkeyForUpgrade", UseHForUpgrade)
        _IniWriteIfChanged(SettingsFile, "Options", "AutoCloseChat", AutoCloseChat)
        _IniWriteIfChanged(SettingsFile, "Options", "AlwaysOnTop", AlwaysOnTop)
        _IniWriteIfChanged(SettingsFile, "Options", "DefaultMouseSpeed", DefaultMouseSpeed)
        _IniWriteIfChanged(SettingsFile, "Options", "MouseDelay", MouseDelay)
        _IniWriteIfChanged(SettingsFile, "Options", "KeyDelay", KeyDelay)
        _IniWriteIfChanged(SettingsFile, "Options", "UpgradeDelay", UpgradeDelay)
        _IniWriteIfChanged(SettingsFile, "Options", "ScrollDelay", ScrollDelay)

        _ApplyTimeScaleConfig()

        if (DebugConsole = 1) {
            if (!IsSet(OverlayHWND) || !OverlayHWND || prevDebugConsole != 1)
                ShowDebugConsole()
        } else if (IsSet(OverlayHWND) && OverlayHWND) {
            HideDebugConsole()
        }

        SetDefaultMouseSpeed(DefaultMouseSpeed)
        SetMouseDelay(MouseDelay)
        SetKeyDelay(KeyDelay)
    }
}

HttpGetQuickAsync(url, timeoutMs := 3000) {
    global RunningStrategy, RestartLock
    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("GET", url, true)
        whr.SetTimeouts(timeoutMs, timeoutMs, timeoutMs, timeoutMs)
        whr.Send()
        startT := A_TickCount
        while (!whr.WaitForResponse(0)) {
            if (RunningStrategy || RestartLock) {
                try whr.Abort()
                return {ok: false, status: 0, text: ""}
            }
            if (A_TickCount - startT >= timeoutMs) {
                try whr.Abort()
                return {ok: false, status: 0, text: ""}
            }
            Sleep(25)
        }
        return {ok: true, status: whr.Status, text: whr.ResponseText}
    } catch {
        return {ok: false, status: 0, text: ""}
    }
}

CheckVipLink(ctrl, *) {
    str := Trim(VipLinkCtrl.Value)

    if (RegExMatch(str, "i)roblox\.com\/(?:[a-z]{2}\/)?games\/3260590327\/[^\/]*\?privateServerLinkCode=(?<code>[a-z0-9]{32})", &m)) {
        UseVipServerCtrl.Value := 1
        return
    }
    if (RegExMatch(str, "i)roblox\.com\/share\?code=(?<code>[a-z0-9]{32})", &m)) {
        res := HttpGetQuickAsync("https://www.roblox.com/share?code=" m["code"] "&type=Server", 3000)
        if (!res.ok)
            return
        if (res.status = 200 && InStr(res.text, "3260590327")) {
            UseVipServerCtrl.Value := 1
            return
        }
    }
    UseVipServerCtrl.Value := 0
}

CheckWebhookLink(ctrl, *) {
    link := Trim(WebhookLinkCtrl.Value)
    if (link = "" || (!InStr(link, "discord.com/api/webhooks/") && !InStr(link, "discordapp.com/api/webhooks/"))) {
        WebhookEnabledCtrl.Value := 0
        return
    }
    res := HttpGetQuickAsync(link, 3000)
    if (res.ok && res.status != 200) {
        WebhookEnabledCtrl.Value := 0
    }
}

NormalizeModifierToken(token) {
    tok := Trim(token)
    if (tok = "")
        return ""
    tokLower := StrLower(tok)
    
    static modMap := [
        { code: "Gla", prefix: "gl", name: "glass" },
        { code: "Hid", prefix: "hi", name: "hidden" },
        { code: "Exp", prefix: "ex", name: "exploding" },
        { code: "Lim", prefix: "li", name: "limitation" },
        { code: "Com", prefix: "co", name: "committed" },
        { code: "Fly", prefix: "fl", name: "flying" },
        { code: "Jai", prefix: "ja", name: "jailed",     aliases: ["jail"] },
        { code: "Fog", prefix: "fo", name: "fog",        aliases: ["foggy"] },
        { code: "Qua", prefix: "qu", name: "quarantine", aliases: ["arm", "armored"] },
        { code: "Inf", prefix: "in", name: "inflation",  aliases: ["reg", "regeneration"] },
        { code: "Bro", prefix: "br", name: "broke",      aliases: ["slo", "slow"] },
        { code: "Spe", prefix: "sp", name: "speedy" },
        { code: "Hea", prefix: "he", name: "healthy",    aliases: ["str", "strong"] }
    ]
    
    for item in modMap {
        if (tokLower = StrLower(item.code)
            || tokLower = item.prefix
            || tokLower = item.name
            || (StrLen(tokLower) >= 2 && SubStr(tokLower, 1, 2) = item.prefix)
            || InStr(item.name, tokLower) = 1) {
            return item.code
        }
        if (item.HasProp("aliases")) {
            for alias in item.aliases {
                if (tokLower = alias || (StrLen(tokLower) >= 3 && InStr(alias, tokLower) = 1))
                    return item.code
            }
        }
    }
    
    if (StrLen(tok) >= 3)
        return StrUpper(SubStr(tok, 1, 1)) . StrLower(SubStr(tok, 2, 2))
    return tok
}

ModifierCodeToName(code) {
    global ModifierCheckboxes
    codeLower := StrLower(Trim(code))
    if IsSet(ModifierCheckboxes) {
        for item in ModifierCheckboxes {
            if (StrLower(item.code) = codeLower || StrLower(item.name) = codeLower)
                return item.name
        }
    }
    return code
}

UpdateModifierUI(modString, autoSave := false) {
    global ModifierCheckboxes, ModifiersTextCtrl, modifiers
    
    activeMap := Map()
    normalizedCodes := []
    fullNamesList := []
    
    Loop Parse, modString, "," {
        c := NormalizeModifierToken(A_LoopField)
        if (c != "" && !activeMap.Has(c)) {
            activeMap[c] := true
            normalizedCodes.Push(c)
            fullNamesList.Push(ModifierCodeToName(c))
        }
    }
    
    if IsSet(ModifierCheckboxes) {
        for item in ModifierCheckboxes {
            isChecked := activeMap.Has(item.code) ? 1 : 0
            try item.ctrl.Value := isChecked
        }
    }
    
    cleanCodesStr := ""
    for idx, code in normalizedCodes {
        cleanCodesStr .= (idx = 1 ? "" : ", ") . code
    }
    
    fullNamesStr := ""
    for idx, fn in fullNamesList {
        fullNamesStr .= (idx = 1 ? "" : ", ") . fn
    }
    
    modifiers := cleanCodesStr
    
    if IsSet(ModifiersTextCtrl) {
        try ModifiersTextCtrl.Value := fullNamesStr
    }
    
    if (autoSave || (cleanCodesStr != "" && cleanCodesStr != modString)) {
        SaveModifiersToStrategyFile(cleanCodesStr)
    }
}

OnModifierCheckboxClick(*) {
    global ModifierCheckboxes, ModifiersTextCtrl, modifiers
    
    activeCodes := []
    activeFullNames := []
    for item in ModifierCheckboxes {
        if (item.ctrl.Value = 1) {
            activeCodes.Push(item.code)
            activeFullNames.Push(item.name)
        }
    }
    
    currentRaw := IsSet(ModifiersTextCtrl) ? ModifiersTextCtrl.Value : ""
    Loop Parse, currentRaw, "," {
        tok := Trim(A_LoopField)
        if (tok = "")
            continue
        c := NormalizeModifierToken(tok)
        isStandard := false
        for item in ModifierCheckboxes {
            if (c = item.code) {
                isStandard := true
                break
            }
        }
        if (!isStandard) {
            alreadyIn := false
            for ac in activeCodes {
                if (ac = c) {
                    alreadyIn := true
                    break
                }
            }
            if (!alreadyIn) {
                activeCodes.Push(c)
                activeFullNames.Push(tok)
            }
        }
    }
    
    newCodesStr := ""
    for idx, c in activeCodes {
        newCodesStr .= (idx = 1 ? "" : ", ") . c
    }
    
    newFullNamesStr := ""
    for idx, fn in activeFullNames {
        newFullNamesStr .= (idx = 1 ? "" : ", ") . fn
    }
    
    if IsSet(ModifiersTextCtrl) {
        ModifiersTextCtrl.Value := newFullNamesStr
    }
    modifiers := newCodesStr
    SaveModifiersToStrategyFile(newCodesStr)
}

OnModifiersTextChange(*) {
    global ModifierCheckboxes, ModifiersTextCtrl, modifiers
    
    if !IsSet(ModifiersTextCtrl)
        return
        
    rawText := ModifiersTextCtrl.Value
    
    activeMap := Map()
    Loop Parse, rawText, "," {
        c := NormalizeModifierToken(A_LoopField)
        if (c != "")
            activeMap[c] := true
    }
    
    if IsSet(ModifierCheckboxes) {
        for item in ModifierCheckboxes {
            isChecked := activeMap.Has(item.code) ? 1 : 0
            try item.ctrl.Value := isChecked
        }
    }
    
    SetTimer(DebouncedSaveModifiers, -600)
}

DebouncedSaveModifiers() {
    global ModifiersTextCtrl, modifiers
    if !IsSet(ModifiersTextCtrl)
        return
        
    rawText := ModifiersTextCtrl.Value
    activeMap := Map()
    normalizedCodes := []
    fullNamesList := []
    Loop Parse, rawText, "," {
        c := NormalizeModifierToken(A_LoopField)
        if (c != "" && !activeMap.Has(c)) {
            activeMap[c] := true
            normalizedCodes.Push(c)
            fullNamesList.Push(ModifierCodeToName(c))
        }
    }
    cleanCodesStr := ""
    for idx, c in normalizedCodes {
        cleanCodesStr .= (idx = 1 ? "" : ", ") . c
    }
    fullNamesStr := ""
    for idx, fn in fullNamesList {
        fullNamesStr .= (idx = 1 ? "" : ", ") . fn
    }
    modifiers := cleanCodesStr
    SaveModifiersToStrategyFile(cleanCodesStr)
    
    if (ModifiersTextCtrl.Value != fullNamesStr && !(MainGui.FocusedCtrl == ModifiersTextCtrl)) {
        try ModifiersTextCtrl.Value := fullNamesStr
    }
}

OnSaveModifiersBtnClick(*) {
    global ModifiersTextCtrl, modifiers
    rawText := IsSet(ModifiersTextCtrl) ? ModifiersTextCtrl.Value : ""
    
    UpdateModifierUI(rawText, true)
    fullNames := ModifiersTextCtrl.Value
    ModernMsgBox("Modifiers Saved", "Strategy modifiers were saved successfully.`n`nActive: " (fullNames != "" ? fullNames : "(None)") "`nApplied codes: " (modifiers != "" ? modifiers : "(None)"), "OK")
}

SaveModifiersToStrategyFile(modStr) {
    global Strategy1Path, SettingsFile
    stratPath := Strategy1Path
    if (stratPath != "" && FileExist(stratPath)) {
        try IniWrite(modStr, stratPath, "Settings", "modifiers")
    }
    try IniWrite(modStr, SettingsFile, "Options", "Modifiers")
}

LoadStrategyFile(file) {
    global Towers, RecordedSteps, gamemap, difficulty, requiredTowers, autoChain, autoCaravan
    global autoDropTheBeat, AutoSkip, AbilitySpam, MoveEnabled, MoveDirection, MoveDuration
    global modifiers, Commander, StrategyWidth, StrategyHeight

    Towers := Map()
    RecordedSteps := []

    gamemap := IniRead(file, "Settings", "map", "")
    if (gamemap != "")
        IniWrite(gamemap, StateFile, "State", "Map")
    difficulty := IniRead(file, "Settings", "difficulty", "")
    if (difficulty != "")
        IniWrite(difficulty, StateFile, "State", "Mode")
    requiredTowers  := IniRead(file, "Settings", "requiredTowers",  "")
    autoChain := IniRead(file, "Settings", "autoChain", "OFF")
    autoCaravan := IniRead(file, "Settings", "autoCaravan", "OFF")
    autoDropTheBeat := IniRead(file, "Settings", "autoDropTheBeat", "OFF")
    AutoSkip := IniRead(file, "Settings", "autoSkip", "ON")
    AbilitySpam := IniRead(file, "Settings", "abilitySpam", "ON")
    modifiers := IniRead(file, "Settings", "modifiers", "")
    try UpdateModifierUI(modifiers)

    moveDown := IniRead(file, "Settings", "moveDown", "false")
    tempEnabled := IniRead(file, "Settings", "moveEnabled",   "")
    tempDir := IniRead(file, "Settings", "moveDirection", "")
    tempDur := IniRead(file, "Settings", "moveDuration",  "")

    if (tempEnabled != "") {
        MoveEnabled := (tempEnabled = "true" || tempEnabled = "1") ? true : false
        MoveDirection := (tempDir != "" && (tempDir = "W" || tempDir = "A" || tempDir = "S" || tempDir = "D")) ? tempDir : "W"
        MoveDuration := IsNumber(tempDur) ? Integer(tempDur) : 750
    } else {
        if (moveDown = "true") {
            MoveEnabled := true, MoveDirection := "S", MoveDuration := 750
        } else {
            MoveEnabled := false, MoveDirection := "W", MoveDuration := 750
        }
    }

    Commander := false

    StrategyWidth  := ReadIniInt(file, "DO NOT EDIT", "width",  1920)
    StrategyHeight := ReadIniInt(file, "DO NOT EDIT", "height", 1090)

    inSteps := false
    Loop Read, file {
        line := Trim(A_LoopReadLine)
        if (line ~= "i)^\[Settings\]") { 
            inSteps := false
        } else if (line ~= "i)^\[Steps\]") { 
            inSteps := true
        } else if (inSteps && line != "") {
            cleanLine := Trim(RegExReplace(line, "\s*;.*$", ""))
            if (cleanLine != "")
                RecordedSteps.Push(cleanLine)
        }
    }
}

_ValidateStrategySteps() {
    global RecordedSteps
    warnings := []
    if (!IsObject(RecordedSteps) || RecordedSteps.Length = 0) {
        warnings.Push("No [Steps] found in strategy file.")
        return warnings
    }

    declared := Map()
    validTargets := Map("First Enemy", 1, "Last Enemy", 1, "Strongest", 1, "Weakest", 1, "Closest", 1, "Farthest", 1, "Random", 1)

    for idx, rawLine in RecordedSteps {
        step := Trim(RegExReplace(rawLine, "\s*;.*$", ""))
        if (step = "")
            continue

        if (RegExMatch(step, "i)^(?:AutoChain|AutoCaravan|AbilitySpam)\s*=\s*(ON|OFF)$")
            || RegExMatch(step, "i)^ToggleAutoskip\s*\(\s*\)$")
            || RegExMatch(step, "i)^ActivateRaiseTheDead\s*\(\s*(?:\d+\s*)?\)$")
            || RegExMatch(step, "i)^Click\s*\(\s*\d+\s*,\s*\d+(?:\s*,\s*.+?)?\s*\)$")
            || RegExMatch(step, 'i)^Send\s*\(\s*"[^"]+"\s*,\s*hold:=\d+\s*\)$')
            || RegExMatch(step, "i)^Sleep\s*\(\s*\d+\s*\)$")
            || RegExMatch(step, "i)^Commander\s*:=\s*true$")) {
            continue
        }

        if RegExMatch(step, "i)^UseAbility\s*\(") {
            kind := AbilityParseStep(step, &spec)
            if (kind = "name")
                warnings.Push("Line " idx ": UseAbility names an unknown ability: '" SubStr(step, 1, 48) "'.")
            else if (kind != "ok")
                warnings.Push("Line " idx ": UseAbility step is malformed: '" SubStr(step, 1, 48) "'.")
            else if (AbilityKey(spec.entry) = "")
                warnings.Push("Line " idx ": No key is set for '" spec.entry.label "' (record it again with Ctrl+A or set Ability_" spec.entry.id " under [Hotkeys]).")
            continue
        }

        if RegExMatch(step, "i)^SpawnTower\s*\(\s*\d+\s*,\s*\d+\s*,\s*(\d+)\s*,\s*([^,)]+?)\s*\)$", &m) {
            slotNum := Integer(m[1])
            tid := Trim(m[2])
            if (slotNum < 1 || slotNum > 5)
                warnings.Push("Line " idx ": Invalid slot '" slotNum "' (must be 1-5) for '" tid "'.")
            if (tid = "")
                warnings.Push("Line " idx ": Empty tower ID in SpawnTower.")
            else
                declared[tid] := true
            continue
        }

        if RegExMatch(step, "i)^UpgradeTower\s*\(\s*([^,)]+?)\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)$", &m) {
            tid := Trim(m[1])
            if (!declared.Has(tid))
                warnings.Push("Line " idx ": UpgradeTower references unplaced tower '" tid "'.")
            continue
        }

        if RegExMatch(step, "i)^CloneTower\s*\(\s*([^,)]+?)\s*,\s*\d+\s*,\s*\d+(?:\s*,\s*\d+)?\s*\)$", &m) {
            tid := Trim(m[1])
            if (!declared.Has(tid))
                warnings.Push("Line " idx ": CloneTower references unplaced tower '" tid "'.")
            continue
        }

        if RegExMatch(step, "i)^ChangeTargets\s*\(\s*([^,)]+?)\s*,\s*([^)]+?)\s*\)$", &m) {
            tid := Trim(m[1]), tgt := Trim(m[2])
            if (!declared.Has(tid))
                warnings.Push("Line " idx ": ChangeTargets references unplaced tower '" tid "'.")
            if (!validTargets.Has(tgt))
                warnings.Push("Line " idx ": Unknown target '" tgt "'.")
            continue
        }

        if RegExMatch(step, "i)^BrawlerReposition\s*\(\s*([^,)]+?)\s*,\s*\d+\s*,\s*\d+\s*\)$", &m) {
            tid := Trim(m[1])
            if (!declared.Has(tid))
                warnings.Push("Line " idx ": BrawlerReposition references unplaced tower '" tid "'.")
            continue
        }

        if RegExMatch(step, "i)^SetDJTrack\s*\(\s*(.+?)\s*\)$", &m) {
            if (!declared.Has("DJ"))
                warnings.Push("Line " idx ": SetDJTrack used without placing 'DJ'.")
            if (Trim(m[1], ' "') = "")
                warnings.Push("Line " idx ": Empty track name in SetDJTrack.")
            continue
        }

        if RegExMatch(step, "i)^SellTower\s*\(\s*([^)]+?)\s*\)$", &m) {
            tid := Trim(m[1])
            if (!declared.Has(tid))
                warnings.Push("Line " idx ": SellTower references unplaced tower '" tid "'.")
            else
                declared.Delete(tid)
            continue
        }

        if RegExMatch(step, "i)^Timescale\s*=\s*(.+)$", &m) {
            if (!_ParseTimescaleTarget(m[1]))
                warnings.Push("Line " idx ": Invalid Timescale value '" Trim(m[1]) "' (use 0, 0.5, 1, 1.5, or 2).")
            continue
        }

        if RegExMatch(step, "i)^(?:Set)?Timescale\s*\(\s*(.+?)\s*\)$", &m) {
            if (!_ParseTimescaleTarget(m[1]))
                warnings.Push("Line " idx ": Invalid SetTimescale argument '" Trim(m[1]) "' (use 0, 0.5, 1, 1.5, or 2).")
            continue
        }

        warnings.Push("Line " idx ": Unrecognized step '" SubStr(step, 1, 48) "'.")
    }
    return warnings
}

RunStrategy(stratFile := "", skipRestart := false) {
    global RunningStrategy, difficulty, MoveEnabled, MoveDirection, MoveDuration
    global unfocusX, unfocusY, UseTimeScale, TimeScaleMultiplier, TimeScaleMode, TimescaleDepleted
    global SettingsFile, requiredTowers, modifiers, LastOpenedTowerID
    global AutorunStartTime, StateFile, readyX, readyY
    global WebhookEnabled, gamemap, AutoEquip, IsRestarting, g_InPlay, g_LastActivityTick

    if (RunningStrategy != true)
        return

    g_InPlay := false
    g_LastActivityTick := A_TickCount

    If (!skiprestart)
    	isDisconnected()

    KillSubmacros()

    global g_TowerUIVariant, g_MatchTimescaleStep
    g_TowerUIVariant := 0
    g_MatchTimescaleStep := -1
    try IniDelete(StateFile, "State", "LastStepTick")

    LastOpenedTowerID := ""
    ShowDebugConsole()
    PartyStartNet()
    LogToConsole("Map = " gamemap)
    LogToConsole("Mode = " difficulty)
    LogToConsole("Timescale = " TimeScaleMode (TimescaleDepleted ? " (Disabled: tickets depleted)" : ""))
    LogToConsole("Required Towers: " requiredTowers)
    if (modifiers != "")
        LogToConsole("Modifiers: " modifiers)

    checkStart := IniRead(StateFile, "State", "StartTime", 0)
    if (checkStart = 0) {
        IniWrite(A_TickCount, StateFile, "State", "StartTime")
        AutorunStartTime := A_TickCount
    } else {
        AutorunStartTime := checkStart
    }

    global g_StartInGame
    inGameStart := false
    if (g_StartInGame) {
        g_StartInGame := false
        inGameStart := _DetectReadyInGame()
        if (!RunningStrategy)
            return
        if (!inGameStart)
            LogToConsole("Ready button not found, starting normally.")
    }

    if (inGameStart) {
        IsRestarting := false
        LogToConsole("Already in a game: ready button found, skipping Roblox restart and map selection.")
        startWatchdog()
    } else if (!skipRestart) {
        CheckRestart()
    } else {
        IsRestarting := false
        matchEndAction := ""
        if (!ActivateExistingRobloxLobby(2000, 0, &matchEndAction, true)) {
            if (!RunningStrategy)
                return
            CloseRoblox()
            RunRoblox()
        }
        if (!RunningStrategy)
            return
        if (matchEndAction != "restart" && matchEndAction != "playagain") {
            startWatchdog()
            if (AutoEquip) {
                EquipTowers(RequiredTowers)
            }
            if (!RunningStrategy)
                return
            JoinGame()
        }
    }

    if (!RunningStrategy)
        return
    if (!inGameStart) {
        readyX := 0
        readyY := 0
    }
    if (readyX = 0 && readyY = 0) {
        waitReady()
    }
    if (!RunningStrategy)
        return

    if (!IsRestarting) {
        if (!inGameStart) {
            CheckTheMapF()
            if (!RunningStrategy)
                return
        }
        if (inGameStart || !InArray(SpecialMaps, gamemap)) {
            if (inGameStart)
                LogToConsole("Already in game: calibrating the camera before readying up.")
            AlignCamera()
        }
    }
    if (!RunningStrategy)
        return

    activateTimescale()
    if (!RunningStrategy)
        return

    ClickReady()
    if (!RunningStrategy)
        return
    
    PlayStrategy()
}

_DetectReadyInGame(timeoutMs := 3000) {
    global readyX, readyY, RunningStrategy
    if (!GetRobloxHWND())
        return false
    LogToConsole("Checking for the ready button (already in game)...")
    ActivateRoblox()
    start := A_TickCount
    while (RunningStrategy && A_TickCount - start < timeoutMs) {
        getRobloxPos(, , &w, &h)
        if (w >= 200 && h >= 200
            && PixelSearch(&fx, &fy, Round(w * 0.4), Round(h * 0.05), Round(w * 0.7), Round(h * 0.35), 0x2BEB00, 2)) {
            readyX := fx
            readyY := fy
            return true
        }
        Sleep(100)
    }
    return false
}

PlayStrategy() {
    global canUseAbility, StateFile, LastOpenedTowerID, RunningStrategy, Towers, RecordedSteps, unfocusX, unfocusY
    global g_BlockChainKey, g_LastChainTime, g_LastDropTime, g_LastCaravanTime, IsRestarting, MultiplayerEnabled, g_InPlay

    g_InPlay := true
    IsRestarting := false
    g_BlockChainKey := false
    g_LastChainTime := 0
    g_LastDropTime := 0
    g_LastCaravanTime := 0
    IniWrite(A_TickCount, StateFile, "State", "TimeWhenStartedPlaying")
    IniWrite(A_TickCount, StateFile, "State", "LastStepTick")
    SetTimer(UseAbilities, 250)
    if (MultiplayerEnabled)
        SetTimer(checkCondition, 15000)
    CheckTowerLimit()

    totalSteps := RecordedSteps.Length
    i := 1
    while (i <= totalSteps) {
        if (!RunningStrategy)
            return
        step := Trim(RegExReplace(RecordedSteps[i], "\s*;.*$", ""))
        if (step = "") {
            i++
            continue
        }
        if (!FocusGate())
            return
        try IniWrite(A_TickCount, StateFile, "State", "LastStepTick")

        if RegExMatch(step, "i)UpgradeTower\s*\(\s*([^,)]+?)\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)", &m) {
            currentID        := Trim(m[1])
            currentSkip      := (m[2] = "true")
            countUpgrades    := (m[3] != "") ? Integer(m[3]) : 1
            currentPath      := (m[4] != "") ? Integer(m[4]) : 0
            currentpathLevel := (m[5] != "") ? Integer(m[5]) : 4

            lookAhead := i + 1
            while (lookAhead <= totalSteps) {
                nextStep := Trim(RegExReplace(RecordedSteps[lookAhead], "\s*;.*$", ""))
                if (nextStep = "") {
                    lookAhead++
                    continue
                }
                if RegExMatch(nextStep, "i)UpgradeTower\s*\(\s*\Q" currentID "\E\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)", &mN) {
                    nextSkip      := (mN[1] = "true")
                    nextPath      := (mN[3] != "") ? Integer(mN[3]) : 0
                    nextPathLevel := (mN[4] != "") ? Integer(mN[4]) : 4
                    if (nextPath != currentPath || nextPathLevel != currentpathLevel || nextSkip != currentSkip)
                        break
                    countUpgrades += (mN[2] != "") ? Integer(mN[2]) : 1
                    lookAhead++
                } else {
                    break
                }
            }

            success := false
            try {
                success := UpgradeTower(currentID, currentSkip, countUpgrades, currentPath, currentpathLevel)
            } catch Error as e {
                LogToConsole("ERROR upgrading step " . i . ": " . step . " '" . e.Message . "' ")
            }
            i := lookAhead
        } else if RegExMatch(step, "i)SetDJTrack\s*\(\s*([^)]+?)\s*\)", &t) {
            track := Trim(t[1], ' "')
            if (track != "") {
                try {
                    SetDJTrack(track)
                } catch Error as e {
                    LogToConsole("ERROR setting DJ track step " . i . ": " . step . " '" . e.Message . "' ")
                }
            }
            i++
        } else {
            try {
                ExecuteStep(step)
            } catch Error as e { 
                LogToConsole("ERROR executing step " . i . ": " . step . " '" . e.Message . "' ")
            }
            i++
        }
    }

    if (!RunningStrategy)
        return
    try IniWrite(0, StateFile, "State", "LastStepTick")
    Click(ScaleX(unfocusX), ScaleY(unfocusY))
    LogToConsole("All strategy steps completed...")
    endIdleStart := A_TickCount
    Loop {
        if (!RunningStrategy)
            return
        ; The match-end screen is normally caught by the watchdog; this only fires if it never was.
        if (A_TickCount - endIdleStart > 2700000) {
            LogToConsole("The match did not end 45 minutes after the last step, rejoining...", true)
            try IniWrite(1, StateFile, "State", "ForceRobloxRestart")
            SafeReload()
            return
        }
        canUseAbility := true
        LastOpenedTowerID := ""
        if (!_WaitCancellable(3000, () => !RunningStrategy))
            return
    }
}

ExecuteStep(step) {
    global Commander, unfocusX, unfocusY, autoChain, autoCaravan, AbilitySpam
    step := RegExReplace(step, "\s*;.*$", "")
    step := Trim(step)
    if (step = "")
        return

    if RegExMatch(step, "i)^(AutoChain|AutoCaravan|AbilitySpam)\s*=\s*(ON|OFF)$", &toggleMatch) {
        key := StrLower(toggleMatch[1])
        val := StrUpper(toggleMatch[2])
        if (key = "autochain") {
            autoChain := val
            LogToConsole("AutoChain set to " val)
        } else if (key = "autocaravan") {
            autoCaravan := val
            LogToConsole("AutoCaravan set to " val)
        } else {
            AbilitySpam := val
            LogToConsole("AbilitySpam set to " val)
        }
        return
    }
    if RegExMatch(step, "i)^UseAbility\s*\(") {
        kind := AbilityParseStep(step, &spec)
        if (kind = "ok")
            UseAbility(spec)
        else
            LogToConsole("UseAbility: step not understood, skipped: " SubStr(step, 1, 60), true)
        return
    }
    if RegExMatch(step, "i)^Timescale\s*=\s*(.+)$", &m) {
        SetTimescale(m[1])
        return
    }
    if RegExMatch(step, "i)^(?:Set)?Timescale\s*\(\s*(.+?)\s*\)$", &m) {
        SetTimescale(m[1])
        return
    }
    if RegExMatch(step, "i)SpawnTower\s*\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(.*?)\s*\)", &m) {
        SpawnTower(m[1], m[2], m[3], Trim(m[4]))
        return
    }
    if RegExMatch(step, "i)UpgradeTower\s*\(\s*([^,)]+?)\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)", &m) {
        UpgradeTower(Trim(m[1]), (m[2]="true"), (m[3]!="") ? Integer(m[3]) : 1, (m[4]!="") ? Integer(m[4]) : 0, (m[5]!="") ? Integer(m[5]) : 4)
        return
    }
    
    if RegExMatch(step, "i)CloneTower\s*\(\s*([^,)]+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", &m) {
        CloneTower(Trim(m[1]), Integer(m[2]), Integer(m[3]), Integer(m[4]))
        return
    }

    if RegExMatch(step, "i)^ToggleAutoskip\s*\(\s*\)$", &m) {
        ToggleAutoskip()
        return
    }
    if RegExMatch(step, "i)ChangeTargets\s*\(\s*([^,)]+?)\s*,\s*([^)]+?)\s*\)", &m) {
        ChangeTargets(Trim(m[1]), Trim(m[2]))
        return
    }

    if RegExMatch(step, "i)CloneTower\s*\(\s*([^,)]+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", &m) {
        CloneTower(Trim(m[1]), Integer(m[2]), Integer(m[3]), 0)
        return
    }
    if RegExMatch(step, "i)ActivateRaiseTheDead\s*\(\s*(\d+)\s*\)", &m) {
        ActivateRaiseTheDead(Integer(m[1]))
        return
    }
    if RegExMatch(step, "i)ActivateRaiseTheDead\s*\(\s*\)", &m) {
        ActivateRaiseTheDead(0)
        return
    }

    if RegExMatch(step, "i)BrawlerReposition\s*\(\s*([^,)]+?)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", &m) {
        BrawlerReposition(Trim(m[1]), Integer(m[2]), Integer(m[3]))
        return
    }

    if RegExMatch(step, "i)SetDJTrack\s*\(\s*(.+?)\s*\)", &m) {
        track := Trim(m[1], ' "')
        if (track != "")
            SetDJTrack(track)
        return
    }
    if RegExMatch(step, "i)^Click\s*\(\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*(.+?))?\s*\)$", &m) {
        button := InStr(m[3], "Right") ? "Right" : "Left"
        Click(ScaleX(m[1]) " " ScaleY(m[2]) " " button)
        return
    }
    if RegExMatch(step, 'i)^Send\s*\(\s*"([^"]+)"\s*,\s*hold:=(\d+)\s*\)$', &m) {
        SendEvent("{" m[1] " down}")
        try {
            HyperSleep(Integer(m[2]))
        } finally {
            try SendEvent("{" m[1] " up}")
        }
        return
    }
    if RegExMatch(step, "i)^Sleep\s*\(\s*(\d+)\s*\)$", &m) {
        _WaitCancellable(Integer(m[1]), () => !RunningStrategy)
        return
    }
    if RegExMatch(step, "i)Commander\s*:=\s*true") {
        Commander := true
        return
    }
    if RegExMatch(step, "i)SellTower\s*\(\s*([^)]+?)\s*\)", &m) {
        SellTower(Trim(m[1]))
        return
    }
}

LowerGraphics() {
    ActivateRoblox()
    SendEvent("{SC02A down}")
    try {
        Loop 10 {
            SendEvent("{SC044}")
            Sleep(20)
        }
    } finally {
        SendEvent("{SC02A up}")
    }
}

OpenTowersMenu(log := true, cancelFn := 0) {
    getRobloxPos(,, &rw, &rh)

    result := {
        opened: false,
        cancelled: false,
        closeX: 0,
        closeY: 0,
        rw: rw,
        rh: rh,
        itemsClicked: false,
        itemsX: 0,
        itemsY: 0,
        bestItemsScore: 0.0,
        bestCloseScore: 0.0
    }

    _IsMenuCancelled() {
        if (cancelFn && cancelFn()) {
            result.cancelled := true
            return true
        }
        return false
    }

    if (_IsMenuCancelled() || rw < 200 || rh < 200)
        return result

    closeChat(log)
    if (!_WaitCancellable(600, _IsMenuCancelled))
        return result

    _TryClickItems(4000, 500)
    if (_IsMenuCancelled() || !_WaitCancellable(800, _IsMenuCancelled))
        return result
    if (!_TryDetectClose(4000)) {
        if (_IsMenuCancelled())
            return result
        _TryClickItems(5000, 0)
        if (_IsMenuCancelled())
            return result
        _TryDetectClose(2000)
    }
    return result

    _TryClickItems(timeoutMs, sleepMs) {
        startT := A_TickCount
        wSearch := Round(rw * 0.3)
        hSearch := rh
        Loop {
            if (_IsMenuCancelled())
                return false
            resItems := AdvancedImageSearch("Resources\items.png", 0, 0, wSearch, hSearch)
            if (_IsMenuCancelled())
                return false
            if (resItems.HasProp("score") && IsNumber(resItems.score) && resItems.score > result.bestItemsScore)
                result.bestItemsScore := resItems.score
            if (resItems.status == "success" && resItems.score > 0.56) {
                fx := resItems.x
                fy := resItems.y
                cy := fy + ScaleY(7)
                result.itemsClicked := true
                result.itemsX := fx
                result.itemsY := Round(cy)
                MouseMove(fx, cy, A_DefaultMouseSpeed + 1)
                if (!_WaitCancellable(100, _IsMenuCancelled))
                    return false
                MouseClick(, fx, cy)
                return true
            }
            if (A_TickCount - startT > timeoutMs)
                return false
            if (sleepMs > 0 && !_WaitCancellable(sleepMs, _IsMenuCancelled))
                return false
        }
    }

    _TryDetectClose(timeoutMs) {
        startT := A_TickCount
        x1 := Round(rw * 0.2)
        wSearch := Round(rw * 1) - x1
        hSearch := Round(rh * 0.4)
        Loop {
            if (_IsMenuCancelled())
                return false
            resclose := AdvancedImageSearch("Resources\close_items.png", x1, 0, wSearch, hSearch)
            if (_IsMenuCancelled())
                return false
            if (resclose.HasProp("score") && IsNumber(resclose.score) && resclose.score > result.bestCloseScore)
                result.bestCloseScore := resclose.score
            if (resclose.status = "success" && resclose.score >= 0.85) {
                result.opened := true
                result.closeX := resclose.x
                result.closeY := resclose.y
                return true
            }
            if (A_TickCount - startT > timeoutMs)
                return false
            if (!_WaitCancellable(500, _IsMenuCancelled))
                return false
        }
    }
}

EquipTowers(towers) {
    global RunningStrategy, g_BusyInMenu
    if (!RunningStrategy)
        return
    g_BusyInMenu := true
    try {
        getRobloxPos(,,&rw,&rh)

    menuRes := OpenTowersMenu(true, (*) => !RunningStrategy)
    if (!RunningStrategy)
        return
    savedCloseX := menuRes.closeX
    savedCloseY := menuRes.closeY

    if (!menuRes.opened) {
        LogToConsole("Failed to equip towers! The macro can't see the towers menu! Reloading...", true, false)
        if (!_SleepWhileRunning(400))
            return
        SafeReload()
        return
    }

    srchX := ScaleX(484)
    srchY := ScaleY(229)

    StartTime := A_TickCount
    Loop {
        if (!RunningStrategy)
            return
        resBar := AdvancedImageSearch("Resources\searchbar_items.png", 0,0,Round(rw*0.5),Round(rh*0.5))
        if (!RunningStrategy)
            return
        if (resBar.status == "success" && resBar.score > 0.67) {
            srchX := resBar.x+30
            srchY := resBar.y
            break
        }
        if (A_TickCount - StartTime > 4000)
            break
        if (!_SleepWhileRunning(400))
            return
    }

    if (!RunningStrategy)
        return
    Click(srchX, srchY)
    Sleep(150)
    if (!RunningStrategy)
        return

    SendText("Sniper")
    if (!_SleepWhileRunning(400))
        return
    Click(srchX+10, ScaleY(409))
    if (!_SleepWhileRunning(500))
        return

    X := Round(rw * 0.61)
    Y := ScaleY(830)
    X1 := Round(rw * 0.4)
    Y1 := Round(rh * 0.4)
    W := Round(rw * 0.9) - X1
    H := rh - Y1

    StartTime := A_TickCount
    Loop {
        if (!RunningStrategy)
            return
        if (A_TickCount - StartTime > 20000)
            break
        getRobloxPos(,,&w,&h)
        baseScale := h / 1009

        resAlign := AdvancedImageSearch("Resources\equip.png", X1, Y1, W, H, 0.5 * baseScale, 2, 0.05)
        if (!RunningStrategy)
            return

        if (resAlign.status == "success" && resAlign.score > 0.4) {
            Y := resAlign.y+ScaleY(110)
        }

        offset := -30
        baseY := Y

        MouseMove(X, Y+ ScaleY(offset))

        oldMode := A_SendMode
        oldDelay := A_MouseDelay
        SendMode("Input")
        SetMouseDelay(0)

        while (offset <= 30 && RunningStrategy) {
            cY := baseY + ScaleY(offset)

            MouseClick("Left", X, cY)

            offset += 5
            Sleep 5
        }
        SendMode(oldMode)
        SetMouseDelay(oldDelay)
        if (!RunningStrategy)
            return

        if (!_SleepWhileRunning(600))
            return
        failCount := 0
        
        InnerStart := A_TickCount
        Loop {
            if (!RunningStrategy)
                return
            X1 := Round(rw * 0.4)
            Y1 := Round(rh * 0.5)
            W := Round(rw * 0.9) - X1
            H := rh - Y1

            getRobloxPos(,,&w,&h)
            baseScale := Max(0.3, h / 1009)

            resUnequip := AdvancedImageSearch("Resources\unequip.png", X1, Y1, W, H, 0.3 * baseScale, 1.4, 0.05)
            if (!RunningStrategy)
                return
            if (resUnequip.status == "success" && resUnequip.score > 0.63) {
                if (PixelSearch(&uX, &uY, resUnequip.x-ScaleX(40), resUnequip.y-ScaleY(25), resUnequip.x+ScaleX(40), resUnequip.y+ScaleY(25), 0x7A797A, 5)) {
                    Click(resUnequip.x, resUnequip.y)
		    MouseMove(resUnequip.x, resUnequip.y-ScaleY(80))
                    failCount := 0
                    break
                } else {
                    failCount++
                    if (failCount >= 5) {
                        break 2
                    }
                    if (!_SleepWhileRunning(200))
                        return
                    continue
                }
            } else {
                failCount++
                if (failCount >= 3) {
                    break 2
                }
            }
            if (A_TickCount - InnerStart > 3000)
                break
            if (!_SleepWhileRunning(200))
                return
        }
        if (!_SleepWhileRunning(400))
            return
    }
    
    Loop Parse, towers, ","
    {
        if (!RunningStrategy)
            return
        ActivateRoblox()
        tower := Trim(A_LoopField)

        goldtower := RegExMatch(tower, "i)\b(Golden|G\.|G)\b") ? true : false
        regulartower := RegExMatch(tower, "i)\b(Regular|R\.|R)\b") ? true : false

        towerToEnter := RegExReplace(tower, "i)\b(Golden|G\.|G|Regular|R\.|R)\b\s*|\.")
        towerToEnter := Trim(towerToEnter) 

        Click(srchX, srchY)
        Sleep(150)
        if (!RunningStrategy)
            return

        SendText(towerToEnter)
        if (!_SleepWhileRunning(500))
            return
        Click(srchX+10, ScaleY(409))
        if (!_SleepWhileRunning(500))
            return

        X1 := Round(rw * 0.4)
        Y1 := Round(rh * 0.5)
        W := Round(rw * 0.9) - X1
        H := rh - Y1

        TowerStart := A_TickCount
        Loop {
            if (!RunningStrategy)
                return
            getRobloxPos(,,&w,&h)
            baseScale := h / 1009

            resEquip := AdvancedImageSearch("Resources\equip.png", X1, Y1, W, H, 0.5 * baseScale, 1.4, 0.05)
            if (!RunningStrategy)
                return

            if (resEquip.status == "success" && resEquip.score > 0.4) {
                If (PixelSearch(&eX, &eY, resEquip.x-ScaleX(40), resEquip.y-ScaleY(25), resEquip.x+ScaleX(40), resEquip.y+ScaleY(25), 0x45DC4A, 7)) {
                    Click(resEquip.x, resEquip.y)
                    
                    if (goldtower) {
                        GoldStart := A_TickCount
                        Loop {
                            if (!RunningStrategy)
                                return
                            resGolden := AdvancedImageSearch("Resources\notgolden.png", X1, Y1, W, H) 
                            if (!RunningStrategy)
                                return
                            if (resGolden.status == "success" && resGolden.score > 0.55) {
                                If (PixelSearch(&eX, &eY, resGolden.x-ScaleX(40), resGolden.y-ScaleY(25), resGolden.x+ScaleX(40), resGolden.y+ScaleY(25), 0x1E1E1E, 4)) {
                                    Click(resGolden.x, resGolden.y)
                                    if (!_SleepWhileRunning(300))
                                        return
                                    break
                                }
                            }
                            if (A_TickCount - GoldStart > 1000)
                                break
                            if (!_SleepWhileRunning(400))
                                return
                        }
                    }
                    
                    if (regulartower) {
                        RegStart := A_TickCount
                        Loop {
                            if (!RunningStrategy)
                                return
                            resGolden := AdvancedImageSearch("Resources\golden.png", X1, Y1, W, H, 0.4, 2) 
                            if (!RunningStrategy)
                                return
                            if (resGolden.status == "success" && resGolden.score > 0.55) {
                                If (PixelSearch(&eX, &eY, resGolden.x-ScaleX(40), resGolden.y-ScaleY(25), resGolden.x+ScaleX(40), resGolden.y+ScaleY(25), 0xFFC11F, 8)) {
                                    Click(resGolden.x, resGolden.y)
                                    if (!_SleepWhileRunning(300))
                                        return
                                    break
                                }
                            }
                            if (A_TickCount - RegStart > 1000)
                                break
                            if (!_SleepWhileRunning(400))
                                return
                        }
                    }
                    break
                }
                Sleep(100)
            }
            if (A_TickCount - TowerStart > 5000)
                break
            if (!_SleepWhileRunning(400))
                return
        }
        if (!_SleepWhileRunning(400))
            return
    }
    if (!RunningStrategy)
        return
    X1 := Round(rw * 0.2)
    Y1 := 0
    W := Round(rw * 1) - X1
    H := Round(rh * 0.4) - Y1
    resclose := AdvancedImageSearch("Resources\close_items.png", X1, Y1, W, H)
    if (!RunningStrategy)
        return

    If (resclose.status = "success" && resclose.score >= 0.85) {
        Click(resclose.x, resclose.y)
    } else if (savedCloseX != 0 && savedCloseY != 0) {
        Click(savedCloseX, savedCloseY)
    }
    
        LogToConsole("Successfully equipped towers: " towers, true, false)
        IniWrite(1, StateFile, "State", "Equipped")
    } finally {
        g_BusyInMenu := false
    }
}

_RestartRobloxToLobby(shouldEquip) {
    global IsRestarting, requiredTowers, AutoEquip
    IsRestarting := false
    CloseRoblox()
    RunRoblox()
    startWatchdog()
    if (shouldEquip && AutoEquip) {
        EquipTowers(requiredTowers)
    }
    JoinGame()
}

_PartyShouldClickRestart() {
    global MultiplayerEnabled, PlayerRole
    if (!MultiplayerEnabled)
        return true
    members := PartyMemberList().Length
    if (members = 2 || members = 3)
        return PlayerRole != "Host"
    return PlayerRole = "Host"
}

; Green end-screen buttons look alike. True when a different button matches the same spot better.
_BetterButtonAt(res, imgs, x, y, w, h, scaleStep := 0.05) {
    for img in imgs {
        other := AdvancedImageSearch(img, x, y, w, h, 0.5, 1.5, scaleStep)
        if (other.status = "success" && other.score > res.score && Abs(other.x - res.x) < 40 && Abs(other.y - res.y) < 25)
            return true
    }
    return false
}

_TryClickRestartBtn(w, h) {
    global IsRestarting, RunningStrategy, MultiplayerEnabled, PlayerRole
    resRestart := AdvancedImageSearch("Resources\Restart.png", 0, h * 0.5, w, h * 0.5, 0.5, 1.5)
    res := 0
    if (resRestart.status == "success" && resRestart.score > 0.64) {
        res := resRestart
    } else {
        resRestart2 := AdvancedImageSearch("Resources\Restart2.png", 0, h * 0.5, w, h * 0.5, 0.5, 1.5)
        if (resRestart2.status == "success" && resRestart2.score > 0.64)
            res := resRestart2
    }
    if (IsObject(res) && _BetterButtonAt(res, ["Resources\PlayAgain.png"], 0, h * 0.5, w, h * 0.5, 0.025))
        res := 0
    if (!IsObject(res) || !RunningStrategy)
        return false

    if (!PartyEndSync())
        return false
    IsRestarting := true
    LogToConsole("Restarting the match")
    if (_PartyShouldClickRestart())
        Click(res.x, res.y)
    Sleep(150)
    startWatchdog()
    return true
}

_TryClickPlayAgainBtn(w, h) {
    global RunningStrategy, MultiplayerEnabled, PlayerRole
    resReplay := AdvancedImageSearch("Resources\PlayAgain.png", 0, h * 0.5, w, h * 0.5, 0.5, 1.5, 0.025)
    if (resReplay.status != "success" || resReplay.score <= 0.64 || !RunningStrategy)
        return false
    if (_BetterButtonAt(resReplay, ["Resources\Restart.png", "Resources\Restart2.png"], 0, h * 0.5, w, h * 0.5))
        return false

    LogToConsole("Play Again detected, returning to map selection...")
    if (!PartyEndSync())
        return false
    if (!MultiplayerEnabled || PlayerRole = "Host")
        Click(resReplay.x, resReplay.y)
    Sleep(150)
    WaitForLobbyLoad()
    startWatchdog()
    return true
}

_TryHandleMatchEndScreen(w, h, allowRestart := true, allowPlayAgain := true, preferRestart := true) {
    global RunningStrategy
    if (w < 200 || h < 200 || !RunningStrategy)
        return ""

    resRevive := AdvancedImageSearch("Resources\use_revive_ticket.png", w * 0.2, h * 0.2, w * 0.6, h * 0.7)
    if (resRevive.status == "success" && resRevive.score > 0.7) {
        resCancel := AdvancedImageSearch("Resources\cancel.png", w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        if (resCancel.status == "success" && resCancel.score > 0.7) {
            ActivateRoblox()
            Click(resCancel.x, resCancel.y)
            Sleep 250
        }
    }
    if (!RunningStrategy)
        return ""

    if (preferRestart) {
        if (allowRestart && _TryClickRestartBtn(w, h))
            return "restart"
        if (allowPlayAgain && _TryClickPlayAgainBtn(w, h))
            return "playagain"
    } else {
        if (allowPlayAgain && _TryClickPlayAgainBtn(w, h))
            return "playagain"
        if (allowRestart && _TryClickRestartBtn(w, h))
            return "restart"
    }
    return ""
}

CheckRestart() {
    global IsRestarting, difficulty, UseRestartBtn, UsePlayAgainBtn, CollectPlaytimeRewards, requiredTowers, AutoEquip, gamemap, RunningStrategy, MultiplayerEnabled

    if (!RunningStrategy)
        return

    forceRobloxRestart := Number(IniRead(StateFile, "State", "ForceRobloxRestart", 0))
    mismatchMap := Trim(IniRead(StateFile, "State", "DetectedMismatchMap", ""))
    rejoinReason := Trim(IniRead(StateFile, "State", "RejoinReason", ""))
    try IniDelete(StateFile, "State", "ForceRobloxRestart")
    try IniDelete(StateFile, "State", "DetectedMismatchMap")
    try IniDelete(StateFile, "State", "RejoinReason")

    shouldCollectRewards := !MultiplayerEnabled && (CollectPlaytimeRewards = "1" || CollectPlaytimeRewards = 1) && CheckDailyRewardTime() && (AutorunStartTime > 0 && (A_TickCount - AutorunStartTime) > 300000)
    shouldEquip := !Number(IniRead(StateFile, "State", "Equipped", 0))

    if (shouldCollectRewards) {
        LogToConsole("Navigating to lobby to check playtime rewards...", true, false)
        _RestartRobloxToLobby(shouldEquip)
        return
    }

    if (forceRobloxRestart) {
        msg := (mismatchMap != "" && gamemap != "")
            ? "Wrong map detected (" mismatchMap " instead of " gamemap ")! Restarting Roblox..."
            : "Wrong map detected! Restarting Roblox..."
        if (rejoinReason != "")
            msg := rejoinReason
        LogToConsole(msg, true)
        _RestartRobloxToLobby(shouldEquip)
        return
    }

    KillSubmacros()

    if GetRobloxHWND() {
        ActivateRoblox()
        if (!_WaitCancellable(700, () => !RunningStrategy))
            return
        ActivateRoblox()
        SendEvent("{" CancelPlacementKey "}")
        getRobloxPos(,, &w, &h)

        allowRestart := (UseRestartBtn = "1" || UseRestartBtn = 1)
        allowPlayAgain := (UsePlayAgainBtn = "1" || UsePlayAgainBtn = 1)
        if (_TryHandleMatchEndScreen(w, h, allowRestart, allowPlayAgain, true) != "")
            return
    }

    _RestartRobloxToLobby(shouldEquip)
}

ActivateExistingRobloxLobby(timeoutMs := 2000, cancelFn := 0, &matchEndAction := "", allowMatchEnd := false) {
    global RunningStrategy, UseRestartBtn
    matchEndAction := ""
    hwnd := GetRobloxHWND()
    if (!hwnd)
        return false

    LogToConsole("Roblox window detected, checking for TDS Lobby (2s)...")
    try {
        if (WinGetMinMax("ahk_id " hwnd) = -1)
            WinRestore("ahk_id " hwnd)
    }
    ActivateRoblox()
    ExitFullScreen()
    try {
        if (WinGetMinMax("ahk_id " hwnd) != 1)
            WinMaximize("ahk_id " hwnd)
    }
    ActivateRoblox()

    startTime := A_TickCount
    Loop {
        if (cancelFn ? cancelFn() : !RunningStrategy)
            return false
        if (!GetRobloxHWND())
            return false

        ActivateRoblox()
        CheckPopups(false)
        getRobloxPos(, , &w, &h)
        if (w >= 200 && h >= 200) {
            res0 := AdvancedImageSearch("Resources/Play.png", Round(w * 0.25), Round(h * 0.66), Round(w * 0.75), Round(h * 0.34))
            if (res0.status = "success" && res0.score > 0.65) {
                LogToConsole("TDS Lobby detected on active Roblox window.")
                matchEndAction := "lobby"
                if (!cancelFn)
                    SetTimer(CheckPopups, 5000)
                return true
            }
            if (allowMatchEnd) {
                preferRestart := (UseRestartBtn = "1" || UseRestartBtn = 1)
                action := _TryHandleMatchEndScreen(w, h, true, true, preferRestart)
                if (action != "") {
                    matchEndAction := action
                    return true
                }
            }
        }
        if (A_TickCount - startTime >= timeoutMs) {
            LogToConsole("Lobby not detected within " Round(timeoutMs / 1000) "s. Closing and launching TDS...")
            return false
        }
        Sleep(250)
    }
}

RunRoblox(doReload := true, cancelFn := 0) {
    global VipLink, UseVipServer, g_ResetPopupsNotNow
    PlaceID := "3260590327"
    g_ResetPopupsNotNow := true

    launchRound := 0
    Loop {
        if (cancelFn && cancelFn())
            return false
        launchRound++
        if (launchRound > 4) {
            LogToConsole("Roblox keeps failing to load, giving up this attempt.", true)
            CloseRoblox()
            if (doReload)
                SafeReload()
            return false
        }

        DeepLink := "roblox://placeID=" PlaceID
        if ((UseVipServer = "1" || UseVipServer = 1) && VipLink != "") {
            if (InStr(VipLink, "privateServerLinkCode=") && RegExMatch(VipLink, "i)privateServerLinkCode=([a-z0-9_-]+)", &f)) {
                DeepLink := "roblox://placeID=" PlaceID "&linkcode=" f[1]
            } else if (InStr(VipLink, "share?code=") && RegExMatch(VipLink, "i)code=([a-z0-9_-]+)", &f)) {
                DeepLink := "roblox://navigation/share_links?code=" f[1] "&type=Server"
            }
        }

        ; Launch only when nothing Roblox-related is alive; a second launch while the installer runs spawns error dialogs.
        lastLaunch := 0
        if (GetRobloxHWND()) {
            LogToConsole("Roblox is already open, not launching another one.", false, false)
        } else if (RobloxProcessesRunning()) {
            LogToConsole("Roblox is already starting, waiting for it...", false, false)
        } else {
            Run(DeepLink)
            lastLaunch := A_TickCount
        }
        robloxopened := false
        relaunches := 0
        Loop 180 {
            if (cancelFn && cancelFn())
                return false
            if WinExist("Roblox ahk_exe RobloxPlayerBeta.exe") {
                robloxopened := true
                break
            }
            if WinExist("Roblox ahk_exe ApplicationFrameHost.exe") {
                robloxopened := true
                break
            }
            if (Mod(A_Index, 3) = 0)
                DismissRobloxInstallerErrors()
            ; Only relaunch when the launcher died without producing a window.
            if (!RobloxProcessesRunning() && relaunches < 2 && A_TickCount - lastLaunch > 20000) {
                relaunches++
                Run(DeepLink)
                lastLaunch := A_TickCount
            }

            if (!_WaitCancellable(1000, cancelFn))
                return false
        }
        if (!robloxopened) {
            LogToConsole("Roblox did not open in time, closing leftover Roblox processes.", true)
            CloseRoblox()
            if (doReload) {
                SafeReload()
                return false
            }
            return false
        }
        if (cancelFn && cancelFn())
            return false
        ActivateRoblox()
        ExitFullScreen()
        if (cancelFn && cancelFn())
            return false
        if (hwnd := GetRobloxHWND()) {
            try WinMinimize("ahk_id " hwnd)
            try WinMaximize("ahk_id " hwnd)
        }
        ActivateRoblox()

        SetTimer(CheckPopups, 5000)

        startTime := A_TickCount
        Loop {
            if (cancelFn && cancelFn()) {
                if (!doReload)
                    SetTimer(CheckPopups, 0)
                return false
            }
            ActivateRoblox()

            if (A_TickCount - startTime > 90000) {
                if (doReload) {
                    SafeReload()
                    return false
                } else {
                    SetTimer(CheckPopups, 0)
                    return false
                }
            }

            if (cancelFn && cancelFn()) {
                if (!doReload)
                    SetTimer(CheckPopups, 0)
                return false
            }
            if (Mod(A_Index, 3) = 0 && DetectRobloxErrorPopup(&errReason)) {
                LogToConsole("Roblox error detected while loading (" errReason "). Reconnecting...", true)
                if (doReload) {
                    CloseRoblox()
                    continue 2
                } else {
                    SetTimer(CheckPopups, 0)
                    return false
                }
            }
            getRobloxPos(,,&w,&h)
            if (w >= 200 && h >= 200) {
                if (RunningStrategy)
                    ClaimLoginRewards()
                res0 := AdvancedImageSearch("Resources/Play.png", Round(w * 0.25), Round(h * 0.66), Round(w * 0.75), Round(h * 0.34))
                if (res0.status = "success" && res0.score > 0.65) {
                    break
                }
            }
            if (!_WaitCancellable(1500, cancelFn)) {
                if (!doReload)
                    SetTimer(CheckPopups, 0)
                return false
            }
        }
        SendEvent("{sc00F}")
        return true
    }
}

ExitFullScreen() {
    hwnd := GetRobloxHWND()
    if (!hwnd)
        return
    try {
        if (WinGetMinMax("ahk_id " hwnd) = -1)
            WinRestore("ahk_id " hwnd)
    }
    ; F11 toggles, so it is only pressed when the window really covers the monitor without a title bar (confirmed twice).
    if (_RobloxIsFullscreen(hwnd)) {
        Sleep(400)
        if (_RobloxIsFullscreen(hwnd)) {
            ActivateRoblox()
            SendEvent("{F11}")
            Sleep(700)
            if (_RobloxIsFullscreen(hwnd))
                LogToConsole("Roblox is still fullscreen after F11. Press F11 manually if needed.", false, false)
        }
    }
    try WinRestore("ahk_id " hwnd)
    ActivateRoblox()
}

CloseRoblox() {
	
	if (hwnd := GetRobloxHWND())
	{
        getRobloxPos(,,,&windowHeight)
		if (windowHeight >= 500) 
		{
			ActivateRoblox()
			PrevKeyDelay := A_KeyDelay
			SetKeyDelay 500
			send "{" SC_Esc "}{" SC_L "}{" SC_Enter "}"
			SetKeyDelay PrevKeyDelay
		}
		try WinClose "ahk_id " hwnd
		Sleep 500
		try WinClose "ahk_id " hwnd
		closeDeadline := A_TickCount + 4500
		while (A_TickCount < closeDeadline && (ProcessExist("RobloxPlayerBeta.exe") || GetRobloxHWND()))
			Sleep 100
	}
	
	DismissRobloxInstallerErrors()
	if (RobloxProcessesRunning() || ProcessExist("RobloxCrashHandler.exe") || GetRobloxHWND()) {
		for exeName in ["RobloxPlayerBeta.exe", "RobloxPlayerLauncher.exe", "RobloxPlayerInstaller.exe", "RobloxCrashHandler.exe"] {
			killDeadline := A_TickCount + 5000
			while ((p := ProcessExist(exeName)) && A_TickCount < killDeadline) {
				try ProcessClose(p)
				Sleep(100)
			}
		}
		if (GetRobloxHWND()) {
			try {
				for p in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId FROM Win32_Process WHERE Name LIKE '%Roblox%' OR CommandLine LIKE '%ROBLOXCORPORATION%'")
					try ProcessClose(p.ProcessId)
			}
		}
	}
}

resetCharacter() {
	if (hwnd := GetRobloxHWND())
	{
        getRobloxPos(,,,&windowHeight)
		if (windowHeight >= 500) 
		{
            LogToConsole("Resetting character...")
			ActivateRoblox()
			send "{" SC_Esc "}"
            Sleep 550 
            send "{" SC_R "}"
            Sleep 550 
            send "{" SC_Enter "}"
		}
	}
}

WaitForLobbyLoad() {
    global difficulty, RunningStrategy, MultiplayerEnabled, PlayerRole, modifiers

    SetTimer(CheckPopups, 0)

    startTime := A_TickCount
    if (difficulty != "Pizza Party" && difficulty != "Badlands II" && difficulty != "Polluted Wasteland II") {
        if (!_WaitCancellable(1500, () => !RunningStrategy))
            return
        Loop {
            if (!RunningStrategy)
                return
            if (A_TickCount - startTime > 60000) {
                CloseRoblox()
                SafeReload()
                return
            }
            getRobloxPos(,,&w,&h)

            res := AdvancedImageSearch("Resources/Ready.png", Round(w * 0.25), Round(h * 0.66), Round(w * 0.5), Round(h * 0.34), 0.6, 1.7)
            if (res.status = "success" && res.score >= 0.7) {
                break
            }
            if (!_WaitCancellable(150, () => !RunningStrategy))
                return
        }
        if (!MultiplayerEnabled || PlayerRole = "Host") {
            SelectMap(res.x, res.y)
        } else {
            Click(Round(w * 0.5), res.y)
            if (!_WaitCancellable(250, () => !RunningStrategy))
                return
            Click(Round(w * 0.6), res.y)
            if (modifiers != "")
                ApplyModifiers()
        }
    }
}

JoinGame() {
    global SendCurrenciesEnabled, WebhookEnabled, difficulty, CollectPlaytimeRewards, ScrollDownForMap, ScrollDownAmount, ScrollDelay, RunningStrategy, MultiplayerEnabled, PlayerRole
    getRobloxPos(,, &w, &h)

    startTime := A_TickCount
    Loop {
        if (!RunningStrategy)
            return
        if (A_TickCount - startTime > 80000) {
            SafeReload()
            break
        }

        x1 := Round(w * 0.25)
        y1 := Round(h * 0.66)
        x2 := Round(w * 0.75)
        y2 := Round(h * 0.34)
        
        res := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
        if (ClaimLoginRewards()) {
            getRobloxPos(,, &w, &h)
            x1 := Round(w * 0.25)
            y1 := Round(h * 0.66)
            x2 := Round(w * 0.75)
            y2 := Round(h * 0.34)
            res := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
        }
        if (res.status == "success" && res.score > 0.65) {
            ActivateRoblox()
            if ((CollectPlaytimeRewards = "1" || CollectPlaytimeRewards = 1) && CheckDailyRewardTime()) {
                if (claimPlaytimeRewards()) {
                    getRobloxPos(,, &w, &h)
                    x1 := Round(w * 0.25)
                    y1 := Round(h * 0.66)
                    x2 := Round(w * 0.75)
                    y2 := Round(h * 0.34)
                    resFresh := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
                    if (!(resFresh.status == "success" && resFresh.score > 0.65)) {
                        ; A reward window still covering the lobby hides the Play button.
                        _CloseRewardModal()
                        resFresh := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
                    }
                    if (resFresh.status == "success" && resFresh.score > 0.65) {
                        res := resFresh
                    }
                }
            }
            
            LowerGraphics()
            Sleep(50)

            if (MultiplayerEnabled) {
                if (PlayerRole = "Member") {
                    if (!AcceptInvite(res.x, res.y))
                        return
                    WaitForLobbyLoad()
                    return
                }
                if (!CreateParty(res.x, res.y))
                    return
            }

            LogToConsole("Joining " difficulty "...", true, false)
            
            Click(res.x, res.y)
            break
        }
        if (!_WaitCancellable(100, () => !RunningStrategy))
            return
    }
    if (!_WaitCancellable(500, () => !RunningStrategy))
        return

    startTime := A_TickCount
    modeImg := ""

    if (difficulty = "Pizza Party" || difficulty = "Badlands II" || difficulty = "Polluted Wasteland II") {
        modeImg := "SpecialMode.png"
    }

    if modeImg != "" {
        getRobloxPos(,, &w, &h)
        lastPlayClick := 0
        Loop {
            if (!RunningStrategy)
                return
            if (A_TickCount - startTime > 45000) {
                LogToConsole("Timed out waiting for special mode, reloading...", true, false)
                SafeReload()
                break
            }

            if (A_TickCount - startTime > 15000 && A_TickCount - lastPlayClick > 8000) {
                lastPlayClick := A_TickCount
                resPlay := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
                if (resPlay.status == "success" && resPlay.score > 0.65) {
                    Click(resPlay.x, resPlay.y)
                    if (!_WaitCancellable(500, () => !RunningStrategy))
                        return
                }
            }

            res := AdvancedImageSearch("Resources/" modeImg, 0, 0, w, h)
            if (res.status = "success" && res.score >= 0.67) {
                Click(res.x, res.y)
                break 
            }
            if (!_WaitCancellable(100, () => !RunningStrategy))
                return
        }
        if (!_WaitCancellable(300, () => !RunningStrategy))
            return
    }

    getRobloxPos(,, &w, &h)
    diffImg := "Resources/" difficulty ".png"
    scrollAmt := 5
    try scrollAmt := Min(Max(Integer(ScrollDownAmount), 5), 20)
    delayMs := 1000
    try delayMs := Max(Integer(ScrollDelay), 0)

    if (ScrollDownForMap) {
        MouseMove(Round(w * 0.5), Round(h * 0.5))
        if (!_WaitCancellable(delayMs, () => !RunningStrategy))
            return
        Send("{WheelDown " scrollAmt "}")
        if (!_WaitCancellable(500, () => !RunningStrategy))
            return
    } else {
        if (!_WaitCancellable(delayMs, () => !RunningStrategy))
            return
    }

    startTime := A_TickCount
    lastRetry := 0
    Loop {
        if (!RunningStrategy)
            return
        getRobloxPos(,, &w, &h)
        if (A_TickCount - startTime > 45000) {
            LogToConsole("Timed out waiting for difficulty " difficulty ", reloading...", true, false)
            SafeReload()
            break
        }

        res := AdvancedImageSearch(diffImg, 0, 0, w, h)
        if (res.status = "success" && res.score >= 0.7) {
            Click(res.x, res.y)
            break 
        }

        if (A_TickCount - startTime > 8000 && A_TickCount - lastRetry > 8000) {
            lastRetry := A_TickCount
            resPlay := AdvancedImageSearch("Resources\Play.png", x1, y1, x2, y2)
            if (resPlay.status == "success" && resPlay.score > 0.65) {
                Click(resPlay.x, resPlay.y)
                if (!_WaitCancellable(delayMs, () => !RunningStrategy))
                    return
                if (ScrollDownForMap) {
                    MouseMove(Round(w * 0.5), Round(h * 0.5))
                    Send("{WheelDown " scrollAmt "}")
                    if (!_WaitCancellable(500, () => !RunningStrategy))
                        return
                }
            } else {
                MouseMove(Round(w * 0.5), Round(h * 0.5))
                if (ScrollDownForMap) {
                    Send("{WheelUp 4}")
                } else {
                    Send("{WheelDown 5}")
                }
                if (!_WaitCancellable(500, () => !RunningStrategy))
                    return
            }
        }
        if (!_WaitCancellable(100, () => !RunningStrategy))
            return
    }
    if (!_WaitCancellable(300, () => !RunningStrategy))
        return

    startTime := A_TickCount
    Loop {
        if (!RunningStrategy)
            return
        getRobloxPos(,, &w, &h)
        if (A_TickCount - startTime > 40000) { 
            LogToConsole("Timed out waiting for Solo button, reloading...", true, false)
            SafeReload()
            break
        }
        res := _FindGroupSizeButton(w, h)
        if (res.status = "success" && res.score >= 0.7) {
            Click(res.x, res.y)
            break 
        }
        if (!_WaitCancellable(100, () => !RunningStrategy))
            return
    }
    WaitForLobbyLoad()
}

_FindGroupSizeButton(w, h) {
    global MultiplayerEnabled
    if (MultiplayerEnabled) {
        image := Map(1, "duo", 2, "trio", 3, "quad").Get(PartyMemberList().Length, "")
        if (image != "")
            return AdvancedImageSearch("Resources/" image ".png", Round(w * 0.2), Round(h * 0.2), Round(w * 0.6), Round(h * 0.6))
    }
    return AdvancedImageSearch("Resources/Solo.png", 0, Round(h * 0.2), Round(w * 0.7), Round(h * 0.55))
}

_FindHardcoreBoard(attempts := 3) {
    global RunningStrategy
    image := A_WorkingDir "/Resources/map_selection.png"
    Loop attempts {
        if (!RunningStrategy)
            return false
        getRobloxPos(&x, &y, &w, &h)
        res := AdvancedImageSearch(image, 0, 0, Round(w / 2), h)
        if (res.status == "success" && res.score >= 0.51)
            return true
        if (!_WaitCancellable(500, () => !RunningStrategy))
            return false
    }
    return false
}

_FaceHardcoreBoard() {
    if (_FindHardcoreBoard(3))
        return true

    LogToConsole("Wrong camera position!")
    _TurnCamera("Left", 1500)
    Sleep(50)
    return false
}

_TurnCamera(direction, ms) {
    global RunningStrategy
    try {
        SendEvent("{" direction " down}")
        _WaitCancellable(ms, () => !RunningStrategy)
    } finally {
        try SendEvent("{" direction " up}")
    }
}

; Looks for the lobby sign (GameTDS.png) on screen.
_LobbySignInView(tries := 2, gapMs := 60) {
    global RunningStrategy
    getRobloxPos(,, &w, &h)
    Loop tries {
        if (!RunningStrategy)
            return false
        res := AdvancedImageSearch("Resources\GameTDS.png", 0, 0, w, h, 0.5, 1.5)
        if (res.status == "success" && res.score >= 0.65)
            return true
        if (A_Index < tries && !_WaitCancellable(gapMs, () => !RunningStrategy))
            return false
    }
    return false
}

; Board mode (wantSign=false): the sign must be out of view. Override booth mode (wantSign=true): the sign must be in view.
; The sign is checked BEFORE turning: in view now means it is behind us after a 180 turn (board mode) or we already face it
; (booth mode, no turn). Otherwise the camera turns 180 degrees toward firstDir and the sign is checked again; a wrong result turns back.
_CalibrateCameraTurn(firstDir, otherDir, wantSign := false) {
    global RunningStrategy
    if (_LobbySignInView(2, 60)) {
        if (!RunningStrategy)
            return
        if (wantSign) {
            LogToConsole("Lobby sign already in view. Skipping the camera turn.", true, false)
            return
        }
        LogToConsole("Lobby sign in view. Turning " firstDir " away from it...", true, false)
        _TurnCamera(firstDir, 1500)
        _WaitCancellable(150, () => !RunningStrategy)
        return
    }
    if (!RunningStrategy)
        return
    _TurnCamera(firstDir, 1500)
    if (!_WaitCancellable(150, () => !RunningStrategy))
        return
    found := _LobbySignInView(3, 80)
    if (!RunningStrategy)
        return
    if (found != wantSign) {
        LogToConsole("Lobby sign " (found ? "in view" : "not in view") " after turning " firstDir ". Turning " otherDir " instead...", true, false)
        _TurnCamera(otherDir, 1500)
        _WaitCancellable(300, () => !RunningStrategy)
    }
}

_FindMapSlotOnBoard() {
    global gamemap, RunningStrategy

    getRobloxPos(,, &w, &h)
    regions := [[0, 0, Floor(w * 0.3307), Floor(h * 0.6)],
    [Floor(w * 0.3307), 0, Floor(w * 0.1729), Floor(h * 0.6)],
    [Floor(w * 0.5036), 0, Floor(w * 0.1729), Floor(h * 0.6)],
    [Floor(w * 0.6765), 0, w - Floor(w * 0.6765), Floor(h * 0.6)]]

    langCode := GetOcrLangCode()
    hasOrigin := GetRobloxClientOrigin(&ox, &oy)
    normMap := Trim(RegExReplace(gamemap, "[\s\r\n\-_:]+", " "))
    prefixGuard := RegExMatch(normMap, "i)^Retro\b") ? "" : "(?<!Retro )"
    suffixGuard := RegExMatch(normMap, "i)\bII$") ? "" : "(?! II\b)"

    Loop 4 {
        if (!RunningStrategy)
            return 0
        r := regions[A_Index]
        pBmp := hasOrigin ? Gdip_BitmapFromScreen((ox + r[1]) "|" (oy + r[2]) "|" r[3] "|" r[4]) : 0
        result := ""
        if (IsInteger(pBmp) && pBmp > 0) {
            try {
                result := OCR.FromBitmap(pBmp, {lang:langCode, scale:1.5, grayscale: 1}).Text
            } finally {
                try Gdip_DisposeImage(pBmp)
            }
        }
        normRes := RegExReplace(result, "[\s\r\n\-_:]+", " ")
        if (normMap != "" && RegExMatch(normRes, "i)" prefixGuard "\b\Q" . normMap . "\E\b" suffixGuard))
            return A_Index
    }
    return 0
}

_VoteVetoOnBoard() {
    global RunningStrategy
    getRobloxPos(,, &w, &h)
    clicked := false
    Loop 3 {
        if (!RunningStrategy)
            return false
        resVeto := AdvancedImageSearch("Resources\Veto.png", 0, 0, w, h, 0.5, 1.5)
        if (resVeto.status == "success" && resVeto.score > 0.65) {
            ClickRobloxUI(resVeto.x, resVeto.y)
            clicked := true
            break
        }
        Sleep(250)
    }
    if (!clicked) {
        LogToConsole("Veto button not found on screen. Clicking its usual position...", true, false)
        ClickRobloxUI(ScaleX(1152), ScaleY(834))
    }
    ; Give the vote time to pass and the board time to refresh
    return _WaitCancellable(4500, () => !RunningStrategy)
}

_LeaveAndRejoinForMap() {
    global RunningStrategy, StateFile, gamemap
    if (!RunningStrategy)
        return
    try IniWrite(1, StateFile, "State", "ForceRobloxRestart")
    try IniWrite(gamemap " is not on the map board! Leaving and rejoining...", StateFile, "State", "RejoinReason")
    SafeReload()
}

_SelectHardcoreSlotMap(resetFirst := false, fallbackToOverrideOnMiss := false) {
    global gamemap, RunningStrategy

    if (!RunningStrategy)
        return "failed"

    if (resetFirst) {
        resetCharacter()
        if (!_WaitCancellable(8000, () => !RunningStrategy))
            return "failed"
    }

    _FaceHardcoreBoard()
    if (!RunningStrategy)
        return "failed"
    Sleep(50)

    attempts := 0
    Sleep(300)
    Send("{WheelDown}")

    Loop {
        if (!RunningStrategy)
            return "failed"
        Sleep(200)
        ActivateRoblox()
        if (!_WaitCancellable(600, () => !RunningStrategy))
            return "failed"
        SendEvent("{sc011 down}")
        try _WaitCancellable(3550, () => !RunningStrategy)
        finally try SendEvent("{sc011 up}")
        if (!RunningStrategy)
            return "failed"
        Sleep(300)

        LogToConsole("Trying to find: " gamemap ". Please wait..")

        FoundSlot := _FindMapSlotOnBoard()
        if (!RunningStrategy)
            return "failed"

        if (FoundSlot = 0) {
            if (fallbackToOverrideOnMiss) {
                LogToConsole("Map is not found! Resetting to use Map Selector...", true, false)
                return "fallback"
            }
            attempts++
            if (attempts >= 5) {
                LogToConsole("Map is not found after 5 attempts! Reloading...", true)
                SafeReload()
                return "failed"
            }
            LogToConsole("Map is not found! Resetting...", true, false)
            resetCharacter()
            if (!_WaitCancellable(8000, () => !RunningStrategy))
                return "failed"
            _TurnCamera("Left", 1500)
            if (!RunningStrategy)
                return "failed"
            Sleep(50)
            continue
        } else {
            LogToConsole(gamemap " found in slot " FoundSlot, true, false)
            break
        }
    }

    return _WalkToBoardSlotAndStart(FoundSlot, 400)
}

; Normal (non-hardcore) matches: spawn faces away from the board, so turn 180 degrees,
; walk to the board, and confirm the E prompt before reading the map slots.
_SelectNormalBoardMap() {
    global gamemap, RunningStrategy

    attempts := 0
    Loop {
        if (!RunningStrategy)
            return "failed"

        ActivateRoblox()
        resetCharacter()
        if (!_WaitCancellable(7500, () => !RunningStrategy))
            return "failed"

        _CalibrateCameraTurn("Right", "Left")
        if (!_WaitCancellable(300, () => !RunningStrategy))
            return "failed"
        Send("{WheelDown}")
        if (!_WaitCancellable(300, () => !RunningStrategy))
            return "failed"
        ActivateRoblox()

        if (!_WalkToEPrompt(3000, 4000, &eScore)) {
            if (!RunningStrategy)
                return "failed"
            attempts++
            if (attempts >= 5) {
                LogToConsole("The macro can't see the E prompt after 5 attempts! Reloading...", true)
                SafeReload()
                return "failed"
            }
            LogToConsole("The macro can't see the E prompt (" eScore "), resetting...", true, false)
            continue
        }
        if (!_WaitCancellable(300, () => !RunningStrategy))
            return "failed"

        LogToConsole("Trying to find: " gamemap ". Please wait..")
        FoundSlot := _FindMapSlotOnBoard()
        if (FoundSlot = 0 && RunningStrategy) {
            Sleep(700)
            FoundSlot := _FindMapSlotOnBoard()
        }
        if (!RunningStrategy)
            return "failed"

        if (FoundSlot = 0) {
            LogToConsole(gamemap " is not on the map board! Voting veto...", true, false)
            if (_VoteVetoOnBoard()) {
                FoundSlot := _FindMapSlotOnBoard()
                if (FoundSlot = 0 && RunningStrategy) {
                    Sleep(1500)
                    FoundSlot := _FindMapSlotOnBoard()
                }
            }
            if (!RunningStrategy)
                return "failed"
        }

        if (FoundSlot = 0) {
            LogToConsole(gamemap " is still not on the map board after the veto! Restarting the game to look again...", true, false)
            _LeaveAndRejoinForMap()
            return "failed"
        }

        LogToConsole(gamemap " found in slot " FoundSlot, true, false)
        return _WalkToBoardSlotAndStart(FoundSlot, 400)
    }
}

; Holds W for at most maxMs; from checkFromMs on, looks for the E prompt every 0.1 s and stops once it is seen twice in a row.
_WalkToEPrompt(checkFromMs, maxMs, &bestScore) {
    global RunningStrategy
    getRobloxPos(,, &w, &h)
    bestScore := 0
    seen := false
    hits := 0
    start := A_TickCount
    SendEvent("{sc011 down}")
    try {
        while (RunningStrategy) {
            if (A_TickCount - start >= checkFromMs) {
                res := AdvancedImageSearch("Resources\e_prompt.png", 0, 0, w, h, 1, 1)
                if (res.score > bestScore)
                    bestScore := res.score
                hits := (res.score >= 0.75) ? hits + 1 : 0
                if (hits >= 2) {
                    seen := true
                    break
                }
            }
            if (A_TickCount - start >= maxMs)
                break
            Sleep(100)
        }
    } finally {
        try SendEvent("{sc011 up}")
    }
    return seen
}

_WalkToBoardSlotAndStart(FoundSlot, forwardMs) {
    global modifiers

    Sleep(300)
    ActivateRoblox()
    Sleep(100)

    if (forwardMs > 0) {
        SendEvent("{sc011 down}")
        HyperSleep(forwardMs)
        SendEvent("{sc011 up}")
        Sleep(200)
    }

    if (FoundSlot = 1) {
        SendEvent("{sc01e down}")
        Sleep(1400)
        SendEvent("{sc01e up}")
        Sleep(600)
    } else if (FoundSlot = 2) {
        SendEvent("{sc01e down}")
        Sleep(500)
        SendEvent("{sc01e up}")
        Sleep(600)
    } else if (FoundSlot = 3) {
        SendEvent("{sc020 down}")
        Sleep(500)
        SendEvent("{sc020 up}")
        Sleep(600)
    } else if (FoundSlot = 4) {
        SendEvent("{sc020 down}")
        Sleep(1400)
        SendEvent("{sc020 up}")
        Sleep(600)
    }

    if (modifiers != "")
        ApplyModifiers()

    SendEvent("{sc012 down}")
    Sleep(1000)
    SendEvent("{sc012 up}")
    Sleep(100)
    return "selected"
}

SelectMap(readyX := ScaleX(963), readyY := ScaleY(838), retryCount := 0) {
    global gamemap, difficulty, modifiers, CheckTheMap, RunningStrategy, HardcoreMapSelection, VipMapSelection

    if (!RunningStrategy)
        return

    getRobloxPos(,,&w,&h)
    readyX := Round(w*0.5)

    LogToConsole("Selecting map: " gamemap, true, false)
    Sleep(100)
    closeChat()

    isHardcoreMode := (difficulty = "Hardcore" || difficulty = "Voidcore")
    useOverrideBooth := (VipMapSelection = 1 || VipMapSelection = true)
    useBoard := !isHardcoreMode && !useOverrideBooth
    useOverrideSelector := !isHardcoreMode && useOverrideBooth

    if (useBoard) {
        if (_SelectNormalBoardMap() != "selected" || !RunningStrategy)
            return
    } else if (isHardcoreMode && retryCount = 0) {
        hcRes := _SelectHardcoreSlotMap(false, HardcoreMapSelection)
        if (hcRes = "failed" || !RunningStrategy)
            return
        if (hcRes = "fallback")
            useOverrideSelector := true
    } else if (isHardcoreMode && retryCount > 0) {
        useOverrideSelector := (HardcoreMapSelection = 1 || HardcoreMapSelection = true)
    }

    if (useOverrideSelector) {
        ActivateRoblox()
        resetCharacter()
        if (!_WaitCancellable(7500, () => !RunningStrategy))
            return
        if (!isHardcoreMode) {
            _CalibrateCameraTurn("Left", "Right", true)
            if (!RunningStrategy)
                return
        }
        AlignCamera(false, false)
        if (!RunningStrategy)
            return
        ActivateRoblox()
        Sleep(150)
        try {
            SendEvent("{sc01f down}")
            if (!_WaitCancellable(1900, () => !RunningStrategy))
                return
            SendEvent("{sc01f up}")
            if (!_WaitCancellable(700, () => !RunningStrategy))
                return
            SendEvent("{sc01e down}")
            if (!_WaitCancellable(1800, () => !RunningStrategy))
                return
            SendEvent("{sc01e up}")
        } finally {
            try SendEvent("{sc01f up}")
            try SendEvent("{sc01e up}")
        }
        if (!_WaitCancellable(700, () => !RunningStrategy))
            return

        Loop 3 {
            if (!RunningStrategy)
                return
            e_pr := AdvancedImageSearch("Resources\e_prompt.png", 0, 0, w, h,1,1)

            if (e_pr.score >= 0.75) {
                break
            } else {
                Sleep(150)
            }
        }

        if !(e_pr.score >= 0.75) {
            if (retryCount >= 3) {
                LogToConsole("The macro can't see the E prompt (" e_pr.score ") after 3 retries, reloading...", true)
                SafeReload()
                return
            }
            LogToConsole("The macro can't see the E prompt (" e_pr.score "), retrying again... ", true) 
            SelectMap(readyX, readyY, retryCount + 1)
            return
        }

        SendEvent("{sc012 down}") 
        Sleep(1000)
        SendEvent("{sc012 up}")
        Sleep(500)

        foundsearchbar := false
        getRobloxPos(&x, &y, &w, &h)
        Loop 2 {
            res := AdvancedImageSearch("Resources/searchbar.png", Round(w*0.1),0,Round(w*0.6),h,0.5,1.5)

            if (res.status = "success" && res.score >= 0.6)  { 
                Click(res.x, res.y)
                foundsearchbar := true 
                break
            } 

            Sleep(500)
        }

        if (!foundsearchbar) {
            LogToConsole("Can not found the search bar in the override map menu! Reloading..", true)
            SafeReload()
            return 
        }        

        Sleep(100)
        SendText(gamemap)
        vetoAttempts := 0
        usedHardcoreSlotFallback := false
        Loop {
            vetoAttempts++
            if (!RunningStrategy || vetoAttempts > 6) {
                if (RunningStrategy) {
                    LogToConsole("Failed to change the map to " gamemap, true)
                    SafeReload()
                }
                return
            }
            Sleep(300)
            if (InArray(SpecialMaps, gamemap)) {
                selPath := "Resources/Maps/" gamemap "_Selection.png"
                SelectionICON := FileExist(selPath) ? AdvancedImageSearch(selPath, Round(w*0.1),0,Round(w*0.7),h,0.5,1.5) : {status: "error", score: 0}
            
                if (SelectionICON.status = "success" && SelectionICON.score >= 0.65)  { 
                    Click(SelectionICON.x, SelectionICON.y)
                } else {
                    Click(res.x - ScaleX(90), res.y + ScaleY(80))
                }
            } else {
                Click(res.x - ScaleX(90), res.y + ScaleY(80))
            }
            Sleep(400)

            changedMap := false
            alreadyInRotation := false
            Loop 2 {
                if (!RunningStrategy)
                    return
                if PixelSearch(&gx, &gy, Round(w*0.2), Round(h*0.24), Round(w*0.7), Round(h*0.3), 0x00EC00, 3) {
                    LogToConsole("Successfully changed the map to " gamemap,true,false)
                    changedMap := true
                    break
                }
                if (_IsMapAlreadyInRotationToast()) {
                    alreadyInRotation := true
                    break
                }

                Sleep(200)
            }

            if (changedMap) {
                break
            }

            if (alreadyInRotation || _IsMapAlreadyInRotationToast()) {
                if (isHardcoreMode) {
                    LogToConsole(gamemap " is already in current rotation. Resetting to Hardcore slot selection...", true, false)
                    if (_SelectHardcoreSlotMap(true, false) != "selected")
                        return
                    usedHardcoreSlotFallback := true
                    break
                }
                LogToConsole(gamemap " is already in the current rotation. Clicking veto..", true)
                resVeto := AdvancedImageSearch("Resources\Veto.png", 0, 0, w, h,0.5,1.5)
                if (resVeto.status == "success" && resVeto.score > 0.65) {
                    MouseMove(resVeto.x, resVeto.y)
                    Sleep(30)
                    MouseClick()
                } else {
                    MouseMove(ScaleX(1152), ScaleY(834))
                    Sleep(30)
                    MouseClick()
                }
                Sleep(300)
                Send("{" SC_E " down}")
                try _WaitCancellable(760, () => !RunningStrategy)
                finally try Send("{" SC_E " up}")
                if (!RunningStrategy)
                    return
                Sleep(400)
                continue
            }

            if (!changedMap) {
                LogToConsole("Failed to change the map to " gamemap, true)
                SafeReload()
                return
            } else {
                break
            }
        }

        if (!usedHardcoreSlotFallback) {
            if (modifiers != "")
                ApplyModifiers()
            if (!RunningStrategy)
                return

            Sleep(200)
            ActivateRoblox()
            Sleep(100)
            try {
                SendEvent("{sc020 down}")
                if (!_WaitCancellable(1800, () => !RunningStrategy))
                    return
                SendEvent("{sc020 up}")
                Sleep(200)
                SendEvent("{sc01f down}")
                if (!_WaitCancellable(1680, () => !RunningStrategy))
                    return
                SendEvent("{sc01f up}")
                Sleep(300)
                SendEvent("{sc020 down}")
                if (!_WaitCancellable(1500, () => !RunningStrategy))
                    return
                SendEvent("{sc020 up}")
            } finally {
                try SendEvent("{sc020 up}")
                try SendEvent("{sc01f up}")
            }
            if (!_WaitCancellable(600, () => !RunningStrategy))
                return
            Loop 3 {
                e_pr := AdvancedImageSearch("Resources\e_prompt.png", 0, 0, w, h,0.6,1.5)

                if (e_pr.score >= 0.65) {
                    break
                } else {
                    Sleep(150)
                }
            }

            if !(e_pr.score >= 0.65) {
                LogToConsole("The macro can't see the E prompt (" e_pr.score "), moving slightly to the left... ", true) 
                SendEvent("{sc01e down}") 
                Sleep 300
                SendEvent("{sc01e up}") 
                Loop 3 {
                    e_pr := AdvancedImageSearch("Resources\e_prompt.png", 0, 0, w, h,0.6,1.5)

                    if (e_pr.score >= 0.65) {
                        break
                    } else {
                        Sleep(150)
                    }
                }
                if !(e_pr.score >= 0.65) {
                    LogToConsole("The macro can't see the E prompt (" e_pr.score "), reloading... ", true) 
                    SafeReload()
                    return
                }
            }

            SendEvent("{sc012 down}") 
            Sleep(800)
            SendEvent("{sc012 up}")
        }
    }
    Sleep(100)

    Click(readyX, readyY)
    waitReady()
}

CheckTheMapF() {
    global gamemap, CheckTheMap, modifiers

    modifiers_str := (modifiers is Array) ? Join(modifiers) : String(modifiers)

    if (FileExist("Resources\Maps\" . gamemap . ".png") && CheckTheMap = 1 && !InArray(SpecialMaps, gamemap) && !RegExMatch(modifiers_str, "i)fog"))
    {
        AlignCamera(false, false, false)

        LogToConsole("Checking the map... (Make sure you have the lowest graphics)")

        getRobloxPos(,,&w,&h)
        FoundMap := false
        Loop 2 {
            res := AdvancedImageSearch("Resources\Maps\" gamemap ".png", 0, 0, w, h)

            if (res.score > 0.62) {
                FoundMap := true
                break
            }
            
            Sleep(1250)
        }

        if (!FoundMap) {
            LogToConsole("Can't detect the map! Reloading script...", true)
            Sleep 300
            SafeReload()
        }
    }

    if (InArray(SpecialMaps, gamemap)) {
        functionName := gamemap . "Path"

        %functionName%() 
    }
}

ApplyModifiers() {
    global modifiers, RunningStrategy
    if (!RunningStrategy)
        return
    LogToConsole("Setting up modifiers: " modifiers)
    Click(ScaleX(56), ScaleY(930))

    Sleep(300)

    searchX := ScaleX(951)
    searchY := ScaleY(262)

    foundsearchbar := false
    getRobloxPos(&x, &y, &w, &h)
    Loop 2 {
        if (!RunningStrategy)
            return
        res := AdvancedImageSearch("Resources/searchbar_modifiers.png", Round(w*0.1),0,Round(w*0.7),Round(h*0.6), 0.5, 1.5)
        
        if (res.status = "success" && res.score >= 0.7)  { 
            searchX := res.x
            searchY := res.y
            foundsearchbar := true 
            break
          } 
        Sleep(500)
    }
    if (!foundsearchbar)
        LogToConsole("Modifiers search bar not detected, using fallback coordinates.")

    Loop Parse, modifiers, "," {
        if (!RunningStrategy)
            return
        modifier := Trim(A_LoopField)
        if (modifier = "") {
            continue
        }
        Click(searchX, searchY)
        Sleep(100)
        SendText(modifier)
        Sleep(100)
        Click(Round(w/2), searchY+ScaleY(80))
        Sleep(50)
        LogToConsole("Modifier added: " modifier)
    }
    Sleep(100)
    voteX := ScaleX(1122)
    voteY := ScaleY(853)
    foundVote := false
    Loop 4 {
        if (!RunningStrategy)
            return
        res := AdvancedImageSearch("Resources/VoteModifiers.png", 0, 0, w, h, 0.5, 1.5)
        if (res.status = "success" && res.score >= 0.7) {
            voteX := res.x
            voteY := res.y
            foundVote := true
            break
        }
        Sleep(250)
    }
    if (!foundVote)
        LogToConsole("Vote For Modifiers button not detected, using fallback coordinates.")
    Click(voteX, voteY)
    LogToConsole("All modifiers configured")
}

ClickReady() {
    global readyX, readyY, RunningStrategy

    Loop 15 {
        if (!RunningStrategy)
            return
        MouseMove(readyX, readyY)
        Sleep 50
        MouseClick(, readyX, readyY)
        Sleep 200

        getRobloxPos(,,&w,&h)
        readyc := AdvancedImageSearch("Resources/ready_gs.png",Round(w * 0.25), Round(h * 0.08), Round(w * 0.5), Round(h * 0.34))
        if !(readyc.score > 0.7) {
            LogToConsole("Successfully started the match by clicking the ready button.")
            break
        } else {
            LogToConsole("Failed to press the ready button, retrying...")
            if PixelSearch(&fx, &fy, Round(w*0.4),Round(h*0.05), Round(w*0.7), Round(h*0.35), 0x2BEB00, 2) {
                readyX := fx
                readyY := fy
                continue
            } else {
                break
            }
        }
    }
}

waitReady() {
    global readyX, readyY, RunningStrategy, MultiplayerEnabled, PlayerRole
    start := A_TickCount
    getRobloxPos(&x, &y, &w, &h)
    KillSubmacros()
    Loop {
        if (!RunningStrategy)
            return
        wt := (MultiplayerEnabled && PlayerRole = "Member") ? 90000 : 40000
        If (A_TickCount - start > wt) {
            LogToConsole("The ready button hasn't appeared for too long! Reloading the script...", true)
            CloseRoblox()
            SafeReload()
            return
        }
        if PixelSearch(&fx, &fy, Round(w*0.4),Round(h*0.05), Round(w*0.7), Round(h*0.35), 0x2BEB00, 2) {
            readyX := fx
            readyY := fy
            break
        } else {
            if (!_WaitCancellable(50, () => !RunningStrategy))
                return
        }
    }
    startWatchdog()
}

_ParseTimescaleTarget(modeStr, &targetStep := 0, &label := "") {
    norm := StrLower(Trim(modeStr, " `t`"'"))
    if (norm = "0x" || norm = "0" || norm = "pause") {
        targetStep := 0, label := "0x"
        return true
    } else if (norm = "0.5x" || norm = "0.5") {
        targetStep := 1, label := "0.5x"
        return true
    } else if (norm = "1x" || norm = "1" || norm = "off") {
        targetStep := 2, label := "1x"
        return true
    } else if (norm = "1.5x" || norm = "1.5") {
        targetStep := 3, label := "1.5x"
        return true
    } else if (norm = "2x" || norm = "2") {
        targetStep := 4, label := "2x"
        return true
    }
    return false
}

_TimescaleStepLabel(step) {
    return (step = 4) ? "2x" : (step = 3) ? "1.5x" : (step = 2) ? "1x" : (step = 1) ? "0.5x" : "0x"
}

_TimescaleStepMultiplier(step) {
    return (step = 4) ? 2 : (step = 3) ? 1.5 : (step = 1) ? 0.5 : 1
}

_FocusTimescaleButtonViaUiNav() {
    prevDelay := A_KeyDelay
    prevPress := A_KeyDuration
    SetKeyDelay(20, 25)
    try {
        Send("{#}")
        Sleep(25)
        Send("{sc02B}")
        Sleep(120)
        Loop 10 {
            Send("{Down}")
            Sleep(10)
        }
        Loop 20 {
            Send("{Left}")
            Sleep(10)
        }
        Sleep(40)
        Send("{Right}")
        Sleep(80)
    } finally {
        SetKeyDelay(prevDelay, prevPress)
    }
}

SetTimescale(modeStr) {
    global g_MatchTimescaleStep, TimescaleActive, TimeScaleMultiplier
    global CancelPlacementKey, unfocusX, unfocusY, LastOpenedTowerID
    global canUseAbility, needtocheckTowerUI, RunningStrategy, g_BlockChainKey

    if (!RunningStrategy)
        return false

    targetStep := 0, label := ""
    if (!_ParseTimescaleTarget(modeStr, &targetStep, &label)) {
        LogToConsole("Invalid Timescale mode: " modeStr)
        return false
    }

    if (g_MatchTimescaleStep < 0) {
        LogToConsole("Skipped Timescale=" label " (timescale ticket not unlocked in this match)")
        return false
    }

    presses := Mod(targetStep - g_MatchTimescaleStep + 5, 5)
    if (presses = 0) {
        LogToConsole("Timescale is already " label)
        return true
    }

    prevAbility := canUseAbility
    prevBlock := g_BlockChainKey
    canUseAbility := false
    g_BlockChainKey := true
    try {
        ActivateRoblox()
        _SendGameHotkey(CancelPlacementKey, 20)
        try Click(ScaleX(unfocusX), ScaleY(unfocusY))
        Sleep(80)
        LastOpenedTowerID := ""
        needtocheckTowerUI := true

        tx := ScaleX(650)
        ty := ScaleY(950)
        MouseMove(tx, ty)
        Sleep(40)
        Loop presses {
            Click(tx, ty)
            Sleep(100)
        }
        MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))

        prevLabel := _TimescaleStepLabel(g_MatchTimescaleStep)
        g_MatchTimescaleStep := targetStep
        TimescaleActive := (targetStep != 2)
        TimeScaleMultiplier := _TimescaleStepMultiplier(targetStep)
        LogToConsole("Changed timescale: " prevLabel " -> " label " (" presses "x click at " tx "," ty ")")
        return true
    } finally {
        g_BlockChainKey := prevBlock
        canUseAbility := prevAbility
    }
}

activateTimescale() {
    global UseTimeScale, TimeScaleMode, TimeScaleMultiplier, difficulty, SettingsFile, StateFile, AutorunStartTime, TimescaleActive, TimescaleDepleted, PingOnTimescale, WebhookUserID
    global g_MatchTimescaleStep, MultiplayerEnabled

    g_MatchTimescaleStep := -1
    if (MultiplayerEnabled) {
        TimescaleActive := false
        return
    }
    getRobloxPos(&x, &y, &w, &h)
    if (UseTimeScale && !TimescaleDepleted && difficulty != "Pizza Party" && difficulty != "Badlands II" && difficulty != "Polluted Wasteland II") {
        LogToConsole("Applying timescale: " TimeScaleMode ". Please, enable UI Navigation Toggle.")
        Click(Round(w*0.5), Round(h*0.5))

        _FocusTimescaleButtonViaUiNav()
        _SendGameHotkey("Enter", 35)

        Sleep(250)

        res := AdvancedImageSearch("Resources/GetMore.png", Round(w * 0.25), Round(h * 0.45), Round(w * 0.50), Round(h * 0.55))
        outOfTickets := (res.status = "success" && res.score >= 0.67)
        if (outOfTickets) {
            ; The confirm button looks like the Get More button: it must not match better.
            confirmCheck := AdvancedImageSearch("Resources/confirm.png", Round(w * 0.25), Round(h * 0.45), Round(w * 0.50), Round(h * 0.55))
            if (confirmCheck.status = "success" && confirmCheck.score > res.score)
                outOfTickets := false
        }
        if (outOfTickets) {
            Click(res.x, res.y+55)
            LogToConsole("Failed to activate timescale! You are out of tickets. Timescale disabled until macro stops.", true, false)
            timescaleMention := (PingOnTimescale = 1) ? GetDiscordMention(WebhookUserID) : ""
            SendToWebhookInstant("⚠️ **Timescale Tickets Depleted!**`nFailed to activate timescale because you are out of tickets. Timescale disabled until the macro stops.", 16724526, true, timescaleMention)
            TimescaleDepleted := 1
            try IniWrite(1, StateFile, "State", "TimescaleDepleted")
            UseTimeScale := false
            TimescaleActive := false
            TimeScaleMultiplier := 1
            g_MatchTimescaleStep := -1
        } else {
            res := AdvancedImageSearch("Resources/confirm.png", Round(w * 0.25), Round(h * 0.45), Round(w * 0.50), Round(h * 0.55))
            if (res.status = "success" && res.score >= 0.67) {
                Click(res.x, res.y)
            } else {
                LogToConsole("failed to activate timescale. the macro can't see the confirm/get more button... (" res.score ")", true)
                SafeReload()
                return
            }

            timescales := ReadIniInt(StateFile, "State", "Timescale", 0)
            timescales := timescales+1
            LogToConsole("-1 Timescale ticket. Total Timescale Tickets Used: " timescales)
            SendToWebhookInstant("[" runtime := FormatRuntime(AutorunStartTime) "] -1 Timescale ticket. `n-# Total Timescale Tickets Used: " . timescales, 12370112, false)
            IniWrite(timescales, StateFile, "State", "Timescale")
            TimescaleActive := true

            Sleep(250)
            if (TimeScaleMode = "2x") {
                Loop 2 {
                    Sleep(40)
                    _SendGameHotkey("Enter", 35)
                    Sleep(80)
                }
                g_MatchTimescaleStep := 4
            } else if (TimeScaleMode = "1.5x") {
                Sleep(40)
                _SendGameHotkey("Enter", 35)
                Sleep(80)
                g_MatchTimescaleStep := 3
            } else {
                g_MatchTimescaleStep := 2
            }
        }

        Sleep(40)
        _SendGameHotkey("sc02B", 30)
        Sleep(25)
        Send("{#}")
    }
}

AlignCamera(move := true, skipZoom := false, log := true, cancelFn := 0) {
    global MoveEnabled, MoveDirection, MoveDuration, IsRestarting
    if (IsRestarting || (cancelFn && cancelFn()))
        return
    if (log) {
        LogToConsole("Aligning camera")
    }
    try closeChat()
    if (IsRestarting || (cancelFn && cancelFn()))
        return

    getRobloxPos(&rx, &ry, &rw, &rh)

    rightHeld := false
    moveHeld := false
    try {
        MouseMove(rw/2, rh/2.5)
        if (!_WaitCancellable(50, cancelFn))
            return
        SendInput("{RButton down}")
        rightHeld := true
        if (!_WaitCancellable(30, cancelFn))
            return
        MouseMove(0, rh/8,, "R")
        Sleep(25)
        SendInput("{RButton Up}")
        rightHeld := false
        If (!skipZoom)
            Send("{WheelDown 30}")
        if (MoveEnabled && !IsRestarting && move) {
            if (!_WaitCancellable(200, cancelFn))
                return
            SendEvent("{" MoveDirection " down}")
            moveHeld := true
            if (cancelFn) {
                if (!_WaitCancellable(MoveDuration, cancelFn))
                    return
            } else {
                HyperSleep(MoveDuration)
            }
            SendEvent("{" MoveDirection " up}")
            moveHeld := false
        }
    } finally {
        if (rightHeld)
            try SendInput("{RButton Up}")
        if (moveHeld)
            try SendEvent("{" MoveDirection " up}")
    }
}

SpawnTower(X, Y, slotNumber, towerID) {
    global Towers, LastOpenedTowerID, CancelPlacementKey, canUseAbility, UseNumbersForHotbar, Slots, RunningStrategy, g_BlockChainKey
    LogToConsole("Placing tower " towerID " (slot " slotNumber ") at x:" X " y:" Y "...")

    slotIdx := IsInteger(slotNumber) ? Integer(slotNumber) : -1
    if (slotIdx < 1 || slotIdx > 5) {
        LogToConsole("Invalid tower slot (" slotNumber ") for " towerID)
        return false
    }

    X := sX(X, StrategyWidth)
    Y := sY(Y, StrategyHeight)
    if (!IsInteger(X) || !IsInteger(Y)) {
        LogToConsole("SpawnTower failed: Roblox window unavailable.")
        return false
    }
    
    getRobloxPos(,,,&h)
    TowerY := Y
    if (Y < h * 0.5) {
        TowerY := Y - ScaleY(5)
    }

    placeAttempts := 0
    attemptMultiplier := 1
    startTime := A_TickCount
    canUseAbility := false

    try {
        Loop {
            if (!RunningStrategy)
                return false
            placeAttempts++

            if (A_TickCount - startTime > 300000) {
                LogToConsole("Tower placement timed out (5+ minutes). Reloading the macro...")
                SafeReload()
                return false
            }

            ActivateRoblox()
            g_BlockChainKey := true
            
            if UseNumbersForHotbar {
                Send("{" slotIdx "}")
            } else {
                Click(GetHotbarSlotPos(slotIdx))
            }

            Sleep(30)
            
            MouseMove(X, Y, A_DefaultMouseSpeed)
            Sleep(40)
            MouseClick(, X, Y)
            Sleep(100)
            SendEvent("{" CancelPlacementKey "}")
            g_BlockChainKey := false

            placedSuccessfully := waitForTowerUI(&resV2)

            if (placedSuccessfully) {
                Towers[towerID] := {x: X, y: TowerY, slot: slotIdx, level: 0, path: 0, pathLevel: 0, target: "First Enemy"}
                LogToConsole("Tower " towerID " placed successfully")
                try IniWrite(A_TickCount, StateFile, "State", "LastStepTick")
                LastOpenedTowerID := towerID
                break
            } else {
                LogToConsole("Tower " towerID " placement failed, retrying...")
                _TryAutoChain(true, false)
                TrySkipWave()
                if (placeAttempts = 1) {
                    continue
                }

                getRobloxPos(,,&w,&h)
                x1 := Round(w * 0.2)
                y1 := Round(h * 0.18)
                x2 := Round(w * 0.7)
                y2 := Round(h * 0.3)
                if (ImageSearch(&fx,&fy,x1,y1,x2,y2, "*Trans000000 *50 " A_WorkingDir "/Resources/cannot_place_here.png") || ReadMessage(["cannot", "here", "hereg", "herd", "here!", "cann", "cannd", "hed"],,["need", "more", "to"],"\$|\d")) {
                    MouseClick(, X, Y)

                    placedSuccessfully := waitForTowerUI(&resV2)
                    if (placedSuccessfully) {
                        Towers[towerID] := {x: X, y: TowerY, slot: slotIdx, level: 0, path: 0, pathLevel: 0, target: "First Enemy"}
                        LogToConsole("Tower " towerID " placed successfully")
                        try IniWrite(A_TickCount, StateFile, "State", "LastStepTick")
                        LastOpenedTowerID := towerID
                        break
                    }

                    offsets := [[0, -5 * attemptMultiplier], [5 * attemptMultiplier, 0], [0, 5 * attemptMultiplier], [-5 * attemptMultiplier, 0]]
                    placedSuccessfully := false

                    ActivateRoblox()
                    g_BlockChainKey := true
            
                    if UseNumbersForHotbar {
                        Send("{" slotIdx "}")
                    } else {
                        Click(GetHotbarSlotPos(slotIdx))
                    }
                    Sleep(30)

                    LogToConsole("Cannot place here! Trying to place tower in different spots...")
                    
                    for index, offset in offsets {
                        if (!RunningStrategy)
                            return false
                        if (A_TickCount - startTime > 300000) {
                            LogToConsole("Tower placement timed out during offset retry. Executing SafeReload()...")
                            SafeReload()
                            return false
                        }

                        newX := X + offset[1]
                        newY := Y + offset[2]
                        
                        MouseMove(newX, newY, A_DefaultMouseSpeed)
                        Sleep(40)
                        MouseClick(, newX, newY)
                        Sleep(100)

                        placedSuccessfully := waitForTowerUI(&resV2)
                        if (placedSuccessfully) {
                            Towers[towerID] := {x: newX, y: newY, slot: slotIdx, level: 0, path: 0, pathLevel: 0, target: "First Enemy"}
                            LogToConsole("Tower " towerID " placed successfully")
                            try IniWrite(A_TickCount, StateFile, "State", "LastStepTick")
                            LastOpenedTowerID := towerID
                            break 2
                        }
                    }
                    
                    if (!placedSuccessfully) {
                        SendEvent("{" CancelPlacementKey "}")
                        attemptMultiplier := Min(16, attemptMultiplier * 2)
                        g_BlockChainKey := false
                        _TryAutoChain(true, false)
                        TrySkipWave()
                    }
                    g_BlockChainKey := false
                } 
            }
        }
        return true
    } finally {
        g_BlockChainKey := false
        canUseAbility := true
    }
}

SellTower(towerID) {
    global Towers, unfocusX, unfocusY, LastOpenedTowerID, canUseAbility, RunningStrategy, SellTowerGKey

    if (!Towers.Has(towerID)) {
        LogToConsole("Tower " towerID " not found for selling!")
        return false
    }

    canUseAbility := false
    try {
        LogToConsole("Selling tower " towerID "...")
        targetX := Towers[towerID].x
        targetY := Towers[towerID].y
        Click(targetX, targetY)
        Sleep(150)

        if (SellTowerGKey != "") {
            Sleep(150)
            SendEvent("{" SellTowerGKey "}")
            Sleep(250)
            LogToConsole("Tower " towerID " sold with the Sell keybind")
            Towers.Delete(towerID)
            if (LastOpenedTowerID = towerID)
                LastOpenedTowerID := ""
            return true
        }

        attempts := 0
        Loop {
            if (!_StrategyActive())
                return false
            resV2 := 0, resV1 := 0
            menuFound := waitForTowerUI(&resV2, &resV1)

            if (!menuFound) {
                attempts++
                if (attempts > 15) {
                    LogToConsole("Tower " towerID " menu not found for selling")
                    return false
                }
                variation := Random(-10, 10)
                Click(Towers[towerID].x, Towers[towerID].y + ScaleY(variation))
                Sleep(400)
                continue
            }
            if (!IsObject(resV2) || !resV2.HasProp("score") || resV2.score <= 0.55) {
                getRobloxPos(&rx, &ry, &w, &h)
                X1_v2 := 0
                Y1_v2 := Round(h/2)
                W_v2 := Round(w * 0.3) - X1_v2
                H_v2 := Round(h) - Y1_v2
                resV2 := AdvancedImageSearch("Resources\TowerUI\Variant2.png", X1_v2, Y1_v2, W_v2, H_v2, ,,0.05)
            }

            if (IsObject(resV2) && resV2.HasProp("score") && resV2.score > 0.55) {
                Click(resV2.x, resV2.y)
                LogToConsole("Tower " towerID " sold successfully")
                Towers.Delete(towerID)
                if (LastOpenedTowerID = towerID)
                    LastOpenedTowerID := ""
                return true
            }

            attempts++
            if (attempts > 10) {
                LogToConsole("Sell button not found for tower " towerID)
                return false
            }
            Sleep(250)
        }
        return false
    } finally {
        canUseAbility := true
    }
}

UpgradeTower(towerID, skipOpen := false, totalUpgrades := 1, path := 0, pathLevel := 0) {
    global Towers, unfocusX, unfocusY, LastOpenedTowerID, needtocheckTowerUI, UpgradeDelay
    global Commander, canUseAbility, canBeUpgraded, RunningStrategy

    static resV2 := 0
    static resV1 := 0

    needtocheckTowerUI := true

    if (!Towers.Has(towerID)) {
        LogToConsole("Tower " towerID " not found!")
        return false
    }

    targetX := Towers[towerID].x
    targetY := Towers[towerID].y

    try {
        if (!skipOpen && LastOpenedTowerID != towerID) {
            canUseAbility := false
            Click(targetX, targetY)
            Sleep 250
            canUseAbility := true
        }

        LastOpenedTowerID := towerID
        upgradesDone := 0
        attempts := 0
        v1MissingCount := 0
        lastUiVerifyTick := 0
        resV2 := 0
        resV1 := 0

        upgTime := A_TickCount

        Sleep(20)

        Loop {
            if (!RunningStrategy)
                return false
            openedSuccessfully := false
            StartTime := A_TickCount

            needVerify := needtocheckTowerUI || (A_TickCount - lastUiVerifyTick >= 600) || (!IsObject(resV2) && !IsObject(resV1))
            if (needVerify) {
                openedSuccessfully := waitForTowerUI(&resV2, &resV1)

                if (!openedSuccessfully && canBeUpgraded) {
                    attempts++
                    if (attempts > 30) {
                        LogToConsole("Tower " towerID " menu not found after 30 attempts, reloading...", true)
                        SafeReload()
                        return false
                    }
                    variation := Random(-4, 4)
                    Click(targetX, targetY + ScaleY(variation))
                    Sleep(100)
                    _TryAutoChain(true, true)
                    continue
                } else {
                    attempts := 0
                    needtocheckTowerUI := false
                    lastUiVerifyTick := A_TickCount
                }
            }
            
            doResV2 := (IsObject(resV2) && resV2.HasProp("score") && resV2.score > 0.55)

            if (doResV2) {
                v1MissingCount := 0
                UpgradeX := resV2.x+ScaleX(50)
                UpgradeY := resV2.y-ScaleY(220)

                upgAX := resV2.x + ScaleX(20)
                upgAY := resV2.y - ScaleY(240)
                upgAW := ScaleX(80)
                upgAH := ScaleY(70)
            } else {
                if (!IsObject(ResV1)) {
                    v1MissingCount++
                    if (v1MissingCount > 60) {
                        LogToConsole("Tower " towerID " upgrade UI missing repeatedly, reloading...", true)
                        SafeReload()
                        return false
                    }
                    if (Mod(v1MissingCount, 15) = 0) {
                        Click(targetX, targetY)
                        Sleep(150)
                    }
                    needtocheckTowerUI := true
                    _TryAutoChain(true, true)
                    Sleep(50)
                    continue
                }
                v1MissingCount := 0
                UpgradeX := resV1.x-ScaleX(164)
                UpgradeY := resV1.y+ScaleY(383)

                upgAX := resV1.x - ScaleX(194)
                upgAY := resV1.y + ScaleY(363)
                upgAW := ScaleX(80)
                upgAH := ScaleY(70)
            }
            
            nextLevel := Towers[towerID].level + 1

            region := [upgAX, upgAY, upgAW, upgAH]

            if (path != 0 && nextLevel > pathLevel && pathLevel != 0) {
                if (path = 2) { 
                    if (doResV2) {
                        region := [resV2.x+ScaleX(20), resV2.y-ScaleY(95), ScaleX(80), ScaleY(70)]
                        UpgradeY := resV2.y-ScaleY(120)
                    } else {
                        region := [resV1.x - ScaleX(194), resV1.y + ScaleY(508), ScaleX(80), ScaleY(70)]
                        UpgradeY := resV1.y + ScaleY(483)
                    }
                }
            } 

            XA := region[1]
            YA := region[2]
            WA := region[3]
            HA := region[4]

            X2 := XA + WA
            Y2 := YA + HA

            searchArea := XA "|" YA "|" X2 "|" Y2

            canUseAbility := false
            try {
                isGreen := PixelSearch(&gx, &gy, XA, YA, X2, Y2, 0x206235, 12)
            } catch Error {
                isGreen := false
            }
            if (isGreen && canBeUpgraded) {
                if (UseHForUpgrade) {
                    if (path != 0 && nextLevel > pathLevel && pathLevel != 0) {
                        if (path = 1) { 
                            SendEvent("{" UpgradeTowerGKey "}")
                        } else if (path = 2) {
                        SendEvent("{" UpgradeTowerGBKey "}")
                        } 
                    } else {
                        SendEvent("{" UpgradeTowerGKey "}")
                    }
                } else {
                    Click(UpgradeX, UpgradeY)
                }

                Sleep(UpgradeDelay)

                Towers[towerID].level += 1
                upgradesDone++
                try IniWrite(A_TickCount, StateFile, "State", "LastStepTick")
                LogToConsole("Tower " towerID " upgraded to level " Towers[towerID].level " (" upgradesDone "/" totalUpgrades ")")

                if (Towers[towerID].level >= 2 && RegExMatch(towerID, "i)^Commander[\s_\-]*\d*$") && !Commander) {
                    Commander := true
                }

                canUseAbility := true
                needtocheckTowerUI := true

                if (upgradesDone >= totalUpgrades) 
                    return true

                continue
            }
            canUseAbility := true
            _TryAutoChain(true, true)
            if (!needtocheckTowerUI)
                Sleep(40)
        }
    } finally {
        canUseAbility := true
    }
}

DetectRobloxErrorPopup(&reason := "") {
    reason := ""
    hwnd := GetRobloxHWND()
    if (!hwnd)
        return false
    try {
        WinGetClientPos(&rx, &ry, &rw, &rh, "ahk_id " hwnd)
        if (rw < 200 || rh < 200)
            return false
        ocrRes := OCR.FromRect(rx, ry, Round(rw * 0.75), Round(rh * 0.65), {lang: GetOcrLangCode(), scale: 1.5})
        txt := ocrRes.Text
        if (txt = "")
            return false
        if RegExMatch(txt, "i)(Join\s*Error|Error\s*Code\s*:?\s*\d+|Http\s*error|Disconnected|Lost\s*connection|Same\s*account\s*launched)", &m) {
            reason := m[1]
            return true
        }
    }
    return false
}

ClickRobloxUI(x, y) {
    ActivateRoblox()
    oldMode := A_CoordModeMouse
    try {
        if (GetRobloxClientOrigin(&ox, &oy)) {
            CoordMode("Mouse", "Screen")
            MouseMove(ox + x, oy + y, 2)
        } else {
            MouseMove(x, y, 2)
        }
        Sleep(60)
        Click("Down")
        Sleep(45)
        Click("Up")
    } finally {
        CoordMode("Mouse", oldMode)
    }
}

isDisconnected() {
    getRobloxPos(,, &w, &h)
    ActivateRoblox()

    ox := 0, oy := 0
    if (!GetRobloxClientOrigin(&ox, &oy) || w <= 0 || h <= 0) {
        ox := 0, oy := 0
        w := A_ScreenWidth
        h := A_ScreenHeight
    }

    oldMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    try {
        if ImageSearch(&FoundX, &FoundY, ox, oy, ox + w, oy + h, "*26 Resources\Disconnected.png") {
            CoordMode("Pixel", oldMode)
            TryReconnect()
        } else if ImageSearch(&FoundX, &FoundY, ox, oy, ox + w, oy + h, "*26 Resources\disconnected2.png") {
            CoordMode("Pixel", oldMode)
            TryReconnect()
        } else if (DetectRobloxErrorPopup(&errReason)) {
            CoordMode("Pixel", oldMode)
            LogToConsole("Roblox error detected (" errReason "), reconnecting...", true)
            TryReconnect()
        }
    } finally {
        CoordMode("Pixel", oldMode)
    }
}

TryReconnect() {
    global RunningStrategy
    attempts := 0
    Loop {
        if (!RunningStrategy)
            return
        attempts++
        LogToConsole("Reconnecting... Attempt " attempts ".", true, false)
        KillSubmacros()
        CloseRoblox()
        if (RunRoblox(false) == false) {
            if (attempts >= 8) {
                LogToConsole("Reconnect keeps failing, restarting the macro...", true)
                SafeReload()
                return
            }
            if (!_WaitCancellable(3000, () => !RunningStrategy))
                return
            continue
        } else {
            LogToConsole("Reconnect successful after " attempts " attempts!", true, false)
            startWatchdog()
            break
        }
    }
}

CheckPopups(log := true, *) {
    global g_ResetPopupsNotNow, g_BusyInMenu
    if (IsSet(g_BusyInMenu) && g_BusyInMenu)
        return
    static clickedNotNow := false
    if (IsSet(g_ResetPopupsNotNow) && g_ResetPopupsNotNow) {
        clickedNotNow := false
        g_ResetPopupsNotNow := false
    }

    getRobloxPos(,,&w,&h)

    res := AdvancedImageSearch("Resources/Claim.png", Round(w * 0.25), Round(h * 0.4), Round(w * 0.5), Round(h * 0.5))
    if (res.status = "success" && res.score >= 0.72) {
        if (log)
            LogToConsole("Claimed daily reward.")
        ClickRobloxUI(res.x, res.y)
    }

    res := AdvancedImageSearch("Resources/cancel_rejoin.png", Round(w * 0.15), Round(h * 0.4), Round(w * 0.7), Round(h * 0.4))
    if (res.status = "success" && res.score >= 0.65) {
        ClickRobloxUI(res.x, res.y)
    }

    if (!clickedNotNow) {
        res2 := AdvancedImageSearch("Resources/notnow.png", Round(w * 0.25), Round(h * 0.4), Round(w * 0.5), Round(h * 0.5))
        if (res2.status = "success" && res2.score >= 0.65) {
            clickedNotNow := true
            ClickRobloxUI(res2.x, res2.y)
        }
    }
}

TrySkipWave() {
    global AutoSkip, CancelPlacementKey

    if (AutoSkip != "ON")
        return

    getRobloxPos(,, &w, &h)
    if (!w || !h || w < 200 || h < 200)
        return

    baseScale := h / 1009.0
    minS := Max(0.45, Round(baseScale - 0.15, 2))
    maxS := Min(3.0, Round(baseScale + 0.15, 2))
    searchX := Round(w * 0.25), searchW := Round(w * 0.50), searchH := Round(h * 0.35)

    res := AdvancedImageSearch("Resources/Skip.png", searchX, 0, searchW, searchH, minS, maxS)
    if (res.status = "success" && res.score >= 0.65) {
        Sleep(80)
        cx1 := Max(0, res.x - 60)
        cy1 := Max(0, res.y - 40)
        cw1 := Min(w - cx1, 120)
        ch1 := Min(h - cy1, 80)
        res := AdvancedImageSearch("Resources/Skip.png", cx1, cy1, cw1, ch1, res.scale, res.scale)
        if (res.status = "success" && res.score >= 0.65) {
            SendEvent("{" CancelPlacementKey "}")
            MouseGetPos(&cx, &cy)
            Click(res.x, res.y)
            Sleep(30)
            MouseMove(cx, cy)
            Sleep(20)
            LogToConsole("skipped wave")
        }
    }
}

_SendGameHotkey(keyName, holdMs := 25) {
    k := Trim(keyName)
    if (k = "")
        return
    if (StrLen(k) = 1)
        k := StrLower(k)
    hwnd := GetRobloxHWND()
    if (hwnd && !WinActive("ahk_id " hwnd))
        ActivateRoblox()
    SendEvent("{" k " down}")
    Sleep(holdMs)
    SendEvent("{" k " up}")
}

_AutoChainIntervalMs(multiplier, abilitySpam) {
    multiplier := (multiplier > 0) ? multiplier : 1
    if (abilitySpam = "ON") {
        if (Abs(multiplier - 1) < 0.01)
            return 9000
        if (Abs(multiplier - 1.5) < 0.01)
            return 6000
        if (Abs(multiplier - 2) < 0.01)
            return 4800
        return Floor(9000 / multiplier)
    }
    return Floor(10000 / multiplier)
}

_AutoCaravanIntervalMs(multiplier) {
    multiplier := (multiplier > 0) ? multiplier : 1
    return Floor(10000 / multiplier)
}

_TryAutoCaravan(allowDuringWait := false) {
    global autoCaravan, CaravanKey, TimescaleActive, TimeScaleMultiplier, Towers
    global canUseAbility, canBeUpgraded, RunningStrategy, g_LastCaravanTime
    static inCaravan := false

    if (inCaravan || !RunningStrategy || autoCaravan != "ON" || (!allowDuringWait && !canUseAbility))
        return false

    hasCommander := false
    for name, tower in Towers {
        if (tower.HasProp("level") && tower.level >= 4 && RegExMatch(name, "i)^Commander[\s_\-]*\d*$")) {
            hasCommander := true
            break
        }
    }
    if (!hasCommander)
        return false

    multiplier := (TimescaleActive && TimeScaleMultiplier > 0) ? TimeScaleMultiplier : 1
    intervalMs := _AutoCaravanIntervalMs(multiplier)
    now := A_TickCount
    if (now - g_LastCaravanTime < intervalMs)
        return false

    inCaravan := true
    prevAbility := canUseAbility
    prevUpgrade := canBeUpgraded
    try {
        canUseAbility := false
        canBeUpgraded := false
        g_LastCaravanTime := now
        _SendGameHotkey(CaravanKey)
        LogToConsole("Activated Support Caravan")
        return true
    } finally {
        canUseAbility := prevAbility
        canBeUpgraded := prevUpgrade
        inCaravan := false
    }
}

_TryAutoChain(allowDuringWait := false, restoreOpenedUI := true, unfocusUI := true) {
    global ChainKey, TimeScaleMultiplier, AbilitySpam, autoChain, Commander, unfocusX, unfocusY
    global LastOpenedTowerID, Towers, TimescaleActive, needtocheckTowerUI, canUseAbility, canBeUpgraded
    global RunningStrategy, g_BlockChainKey, g_LastChainTime
    static inChain := false

    if (inChain || !RunningStrategy || g_BlockChainKey || (!allowDuringWait && !canUseAbility) || autoChain != "ON")
        return false

    if (!Commander) {
        for name, t in Towers {
            if (t.HasProp("level") && t.level >= 2 && RegExMatch(name, "i)^Commander[\s_\-]*\d*$")) {
                Commander := true
                break
            }
        }
        if (!Commander)
            return false
    }

    inChain := true
    prevAbility := canUseAbility
    prevUpgrade := canBeUpgraded
    try {
        multiplier := (TimescaleActive && TimeScaleMultiplier > 0) ? TimeScaleMultiplier : 1
        intervalMs := _AutoChainIntervalMs(multiplier, AbilitySpam)
        now := A_TickCount
        if (now - g_LastChainTime < intervalMs)
            return false

        canUseAbility := false
        canBeUpgraded := false

        hadOpenUI := unfocusUI && (LastOpenedTowerID != "" && LastOpenedTowerID != 0 && LastOpenedTowerID != "0")
        if (hadOpenUI) {
            try Click(ScaleX(unfocusX), ScaleY(unfocusY))
            Sleep(80)
        }

        _SendGameHotkey(ChainKey)
        g_LastChainTime := A_TickCount
        LogToConsole("Activated Call of Arms")

        if (hadOpenUI) {
            if (restoreOpenedUI && Towers.Has(LastOpenedTowerID)) {
                try Click(Towers[LastOpenedTowerID].x, Towers[LastOpenedTowerID].y)
                Sleep(180)
            } else {
                LastOpenedTowerID := ""
            }
            needtocheckTowerUI := true
        }
        return true
    } finally {
        canUseAbility := prevAbility
        canBeUpgraded := prevUpgrade
        inChain := false
    }
}

_ResolveDJKey() {
    global Towers
    if (Towers.Has("DJ"))
        return "DJ"
    for k, _ in Towers {
        if (StrLower(k) = "dj")
            return k
    }
    return ""
}

UseAbilities(*) {
    global BeatKey, CancelPlacementKey, TimeScaleMultiplier
    global autoDropTheBeat, unfocusX, unfocusY, canUseAbility
    global LastOpenedTowerID, Towers, TimescaleActive, needtocheckTowerUI, canBeUpgraded, RunningStrategy
    global g_LastDropTime
    static LastSkipCheckTick := 0

    try {
        if (!canUseAbility || !RunningStrategy) {
            return
        }

        _TryAutoChain()

        multiplier := 1
        if (TimescaleActive) {
            multiplier := TimeScaleMultiplier
        } 

        _TryAutoCaravan()

        if (A_TickCount - LastSkipCheckTick >= 750) {
            LastSkipCheckTick := A_TickCount
            TrySkipWave()
        }

        djKey := (autoDropTheBeat = "ON") ? _ResolveDJKey() : ""
        needBeat := (djKey != "" && Towers[djKey].level >= 3 && (A_TickCount - g_LastDropTime > 28000 / multiplier))

        if (needBeat) {
            canBeUpgraded := false
            canUseAbility := false
            try {
                _SendGameHotkey(CancelPlacementKey, 15)
                hasOpenedTower := (LastOpenedTowerID != "" && LastOpenedTowerID != 0 && LastOpenedTowerID != "0")
                needUnfocus := hasOpenedTower && (StrLower(LastOpenedTowerID) != StrLower(djKey))
                if (needUnfocus) {
                    try Click(ScaleX(unfocusX), ScaleY(unfocusY))
                    Sleep(80)
                }

                g_LastDropTime := A_TickCount
                _SendGameHotkey(BeatKey)
                LogToConsole("Activated Drop the Beat")

                if (needUnfocus && Towers.Has(LastOpenedTowerID)) {
                    try Click(Towers[LastOpenedTowerID].x, Towers[LastOpenedTowerID].y)
                    Sleep(120)
                }
                needtocheckTowerUI := true
            } finally {
                canUseAbility := true
                canBeUpgraded := true
            }
        }
    } catch {
    }
}

; Searches the left panel first, then the whole window, and returns the better match.
_FindDJTrackIcon(trackName) {
    getRobloxPos(,, &w, &h)
    img := "Resources\" trackName ".png"
    best := AdvancedImageSearch(img, 0, 0, Round(w * 0.55), h, 0.5, 1.5, 0.05)
    if (best.status = "success" && best.score > 0.6)
        return best
    full := AdvancedImageSearch(img, 0, 0, w, h, 0.5, 1.5, 0.05)
    if (full.status = "success" && full.score > best.score)
        return full
    return best
}

; Finds the wanted track icon and, separately, any other track icon that is on screen (the
; currently selected track, which opens the track list when clicked). A wanted match that
; sits on top of a better-scoring different track icon is a false match and is rejected.
_DJScan(trackName) {
    names := ["red", "green", "purple"]
    hits := Map()
    for n in names
        hits[n] := _FindDJTrackIcon(n)
    want := ""
    if (hits.Has(trackName)) {
        want := hits[trackName]
        if (want.status != "success" || want.score <= 0.6)
            want := ""
        else
            for n, h in hits {
                if (n = trackName || h.status != "success" || h.score <= want.score)
                    continue
                if (Abs(h.x - want.x) < 25 && Abs(h.y - want.y) < 25) {
                    want := ""
                    break
                }
            }
    } else {
        one := _FindDJTrackIcon(trackName)
        if (one.status = "success" && one.score > 0.6)
            want := one
    }
    other := ""
    for n, h in hits {
        if (n = trackName || h.status != "success" || h.score <= 0.6)
            continue
        if (IsObject(want) && Abs(h.x - want.x) < 25 && Abs(h.y - want.y) < 25)
            continue
        if (!IsObject(other) || h.score > other.score)
            other := h
    }
    desc := ""
    for n, h in hits
        desc .= (desc = "" ? "" : ", ") n " " (h.HasOwnProp("score") ? h.score : 0)
    LogToConsole("DJ scan [" desc "] wanted=" (IsObject(want) ? "yes" : "no") " other=" (IsObject(other) ? "yes" : "no"), true, false)
    return {want: want, other: other}
}

SetDJTrack(track) {
    global Towers, unfocusX, unfocusY, LastOpenedTowerID, UseTimeScale, TimeScaleMode, canUseAbility, needtocheckTowerUI, RunningStrategy
    djKey := _ResolveDJKey()
    if (djKey = "") {
        LogToConsole("DJ tower not found!")
        return
    }
    LogToConsole("Setting DJ track to " track "...")
    canUseAbility := false
    needtocheckTowerUI := true
    
    cleanTrack := StrReplace(track, '"', '')
    cleanTrack := StrReplace(cleanTrack, "'", "")
    trackName  := Format("{:L}", cleanTrack)

    try {
        if (LastOpenedTowerID != djKey) {
            Click(Towers[djKey].x, Towers[djKey].y)
            LastOpenedTowerID := djKey
        }

        Sleep(200)

        attempts := 0
        pleaseWaitRetries := 0
        iconMisses := 0
        menuClicks := 0
        clickRetries := 0
        skipUiCheck := false
        Loop {
            if (!RunningStrategy)
                return
            getRobloxPos(&rx, &ry, &w, &h)

            needtocheckTowerUI := true

            if (skipUiCheck) {
                skipUiCheck := false
            } else if (needtocheckTowerUI) {
                openedSuccessfully := waitForTowerUI(&resv2, &resv1)

                if (!openedSuccessfully) {
                    attempts++
                    if (attempts > 30) {
                        LogToConsole("DJ menu not found after 30 attempts, reloading...", true)
                        SafeReload()
                        return
                    }
                    variation := Random(-10, 10)
                    Click(Towers[djKey].x, Towers[djKey].y + ScaleY(variation))
                    Sleep(400)
                    continue
                }
                attempts := 0
            }

            scan := _DJScan(trackName)
            DJTrack := scan.want
            if (IsObject(DJTrack) && !IsObject(scan.other) && menuClicks = 0) {
                ; Only the wanted icon is visible and no list is open: it is already the current track.
                LogToConsole("DJ track is already " track)
                break
            }
            if (!IsObject(DJTrack) && IsObject(scan.other) && menuClicks < 3) {
                ; The wanted track is not shown yet: open the track list by clicking the current track.
                menuClicks++
                cur := scan.other
                LogToConsole("DJ: opening the track list to pick " trackName "...", true, false)
                MouseMove(cur.x, cur.y, 2)
                Sleep(70)
                MouseMove(cur.x + 1, cur.y, 2)
                Sleep(40)
                Click("Down")
                Sleep(60)
                Click("Up")
                Sleep(450)
                skipUiCheck := true
                continue
            }
            if (IsObject(DJTrack)) {
                MouseGetPos(&cx, &cy)
                MouseMove(DJTrack.x, DJTrack.y, 2)
                Sleep(70)
                MouseMove(DJTrack.x + 1, DJTrack.y, 2)
                Sleep(40)
                Click("Down")
                Sleep(60)
                Click("Up")

                Sleep 400
                getRobloxPos(,,&w,&h)
                x1 := Round(w * 0.2)
                y1 := Round(h * 0.18)
                x2 := Round(w * 0.7)
                y2 := Round(h * 0.3)
                If (ImageSearch(&fx,&fy,x1,y1,x2,y2, "*Trans000000 *50 " A_WorkingDir "/Resources/please_wait.png") || ReadMessage(["please", "wait"])) {
                    pleaseWaitRetries++
                    if (pleaseWaitRetries > 5) {
                        LogToConsole("DJ track switch timed out waiting for cooldown.")
                        break
                    }
                    LogToConsole("Need to wait before swithcing the track. Waiting 5 seconds...")
                    menuClicks := 0
                    if (!_SleepWhileRunning(4500, true))
                        return
                    continue
                } else if (menuClicks > 0 && clickRetries < 2) {
                    ; The list was opened by us, so after a good pick it must be closed. If the list is still
                    ; open the click did not register: click the wanted track again.
                    Sleep(350)
                    recheck := _DJScan(trackName)
                    if (IsObject(recheck.want) && IsObject(recheck.other)) {
                        Sleep(500)
                        recheck := _DJScan(trackName)
                    }
                    if (IsObject(recheck.want) && IsObject(recheck.other)) {
                        clickRetries++
                        LogToConsole("DJ track list is still open, clicking " trackName " again...", true, false)
                        MouseMove(cx, cy)
                        skipUiCheck := true
                        continue
                    }
                    LogToConsole("Successfully changed DJ track to " track)
                } else {
                    LogToConsole("Successfully changed DJ track to " track)
                }

                Sleep 10
                MouseMove(cx, cy)
            } else {
                iconMisses++
                if (iconMisses < 4) {
                    LogToConsole("DJ track icon not found (" trackName "). Retrying...", true, false)
                    if (!_SleepWhileRunning(350, true))
                        return
                    continue
                }
                LogToConsole("DJ track icon not found: " trackName)
            }
            break
        }
    } finally {
        canUseAbility := true
    }
}

ModernMsgBox(Title, Text, Buttons := "OK", type := "") {
    if (IsSet(RunningStrategy) && RunningStrategy) {
        try LogToConsole("[Modal Suppressed] " Title ": " Text)
        return (Buttons = "YESNO" ? "NO" : "OK")
    }
    global MainGui, g_ModalDepth
    modalRes := "NO"
    modalW := (StrLen(Text) > 250) ? 440 : 340

    mainHwnd := 0
    mainVisible := false
    try {
        if (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd)) {
            mainHwnd := MainGui.Hwnd
            mainVisible := (DllCall("IsWindowVisible", "Ptr", mainHwnd) && WinGetMinMax("ahk_id " mainHwnd) != -1)
        }
    }

    ownerOpt := mainVisible ? "+Owner" mainHwnd " " : ""
    mGui := Gui(ownerOpt "-Caption +Border +AlwaysOnTop", Title)
    mGui.BackColor := "16161A"

    mGui.Add("Progress", "x0 y0 w" modalW " h34 Disabled Background0A0A0A", 0)
    hdrCol := (type = "WARNING") ? "cFFB703" : "c3A86FF"
    mGui.SetFont("s9.5 bold " hdrCol, "Segoe UI")
    hdrTitle := mGui.Add("Text", "x14 y7 w" (modalW - 60) " h20 BackgroundTrans", Title)
    hdrTitle.OnEvent("Click", (*) => PostMessage(0xA1, 2, , , "ahk_id " mGui.Hwnd))

    mGui.SetFont("s9 norm cA1A1AA", "Segoe UI")
    btnClose := mGui.Add("Text", "x" (modalW - 30) " y6 w22 h22 Center BackgroundTrans 0x200", "✕")
    btnClose.OnEvent("Click", (*) => (modalRes := "NO", mGui.Destroy()))

    mGui.Add("Progress", "x0 y34 w" modalW " h1 Disabled Background27272A", 0)

    mGui.SetFont("s9 norm w400 cE4E4E7", "Segoe UI")
    txtCtrl := mGui.Add("Text", "x16 y46 w" (modalW - 32) " 0x80 Background16161A", Text)
    txtCtrl.GetPos(, , , &actualH)
    bodyH := Max(24, actualH)
    modalH := 46 + bodyH + 16 + 34

    btnY := modalH - 34
    if (Buttons = "OK") {
        mGui.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
        btnOk := mGui.Add("Text", "x" (modalW - 78) " y" btnY " w64 h24 Center +Border Background2563EB 0x200", "OK")
        btnOk.OnEvent("Click", (*) => (modalRes := "YES", mGui.Destroy()))
    } else if (Buttons = "FIXALL_OK") {
        mGui.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
        btnFix := mGui.Add("Text", "x" (modalW - 154) " y" btnY " w70 h24 Center +Border Background2563EB 0x200", "Fix All")
        btnFix.OnEvent("Click", (*) => (modalRes := "FIXALL", mGui.Destroy()))
        btnOk := mGui.Add("Text", "x" (modalW - 78) " y" btnY " w64 h24 Center +Border Background27272A 0x200", "OK")
        btnOk.OnEvent("Click", (*) => (modalRes := "OK", mGui.Destroy()))
    } else {
        mGui.SetFont("s8.5 w500 cFFFFFF", "Segoe UI")
        btnYes := mGui.Add("Text", "x" (modalW - 148) " y" btnY " w64 h24 Center +Border Background2563EB 0x200", "Yes")
        btnYes.OnEvent("Click", (*) => (modalRes := "YES", mGui.Destroy()))
        btnNo := mGui.Add("Text", "x" (modalW - 78) " y" btnY " w64 h24 Center +Border Background27272A 0x200", "No")
        btnNo.OnEvent("Click", (*) => (modalRes := "NO", mGui.Destroy()))
    }

    mGui.OnEvent("Escape", (*) => (modalRes := "NO", mGui.Destroy()))
    mGui.OnEvent("Close", (*) => (modalRes := "NO", mGui.Destroy()))

    g_ModalDepth += 1
    disabledMain := false
    try {
        if (mainVisible) {
            try {
                MainGui.GetPos(&mx, &my, &mw, &mh)
                if (mx > -16000 && my > -16000 && mw > 50 && mh > 50) {
                    vLeft := SysGet(76), vTop := SysGet(77), vW := SysGet(78), vH := SysGet(79)
                    px := Max(vLeft + 10, Min(vLeft + vW - modalW - 10, mx + Round((mw - modalW) / 2)))
                    py := Max(vTop + 10, Min(vTop + vH - modalH - 10, my + Round((mh - modalH) / 2)))
                    if (g_ModalDepth = 1) {
                        MainGui.Opt("+Disabled")
                        disabledMain := true
                    }
                    mGui.Show("x" px " y" py " w" modalW " h" modalH)
                } else {
                    mGui.Show("w" modalW " h" modalH)
                }
            } catch {
                mGui.Show("w" modalW " h" modalH)
            }
        } else {
            mGui.Show("w" modalW " h" modalH)
        }

        mHwnd := mGui.Hwnd
        while WinExist("ahk_id " mHwnd) {
            if (IsSet(g_StartingStrategy) && g_StartingStrategy && IsSet(g_AbortStart) && g_AbortStart) {
                modalRes := (Buttons = "YESNO" ? "NO" : "OK")
                try mGui.Destroy()
                break
            }
            Sleep(20)
        }
    } finally {
        g_ModalDepth := Max(0, g_ModalDepth - 1)
        if (disabledMain && g_ModalDepth = 0 && mainHwnd && DllCall("IsWindow", "Ptr", mainHwnd)) {
            try MainGui.Opt("-Disabled")
            if (DllCall("IsWindowVisible", "Ptr", mainHwnd) && WinGetMinMax("ahk_id " mainHwnd) != -1)
                try WinActivate("ahk_id " mainHwnd)
        }
    }
    return modalRes
}

ShowDebugConsole() {
    global DebugConsole, OverlayHWND, OverlayBitmap, OverlayGraphics, OverlayPicHWND
    global OverlayX, OverlayY, OverlayWidth, OverlayHeight
    
    if (DebugConsole != "1" && DebugConsole != 1) {
        return
    }
    if (OverlayHWND && WinExist("ahk_id " OverlayHWND)) {
        try WinSetAlwaysOnTop(1, "ahk_id " OverlayHWND)
        return
    }

    OverlayWidth  := Round(A_ScreenWidth  * 0.26)
    OverlayHeight := Round(A_ScreenHeight * 0.185)
    OverlayX      := Round(A_ScreenWidth  * 0.73)
    OverlayY      := Round(A_ScreenHeight * 0.76)

    og := Gui("+AlwaysOnTop +ToolWindow -Caption +E0x20 +E0x08000000 +E0x00000008 +LastFound")
    og.BackColor := "000000"
    og.Title     := "DebugOverlay"
    
    global OverlayPicCtrl := og.Add("Picture", "x0 y0 w" OverlayWidth " h" OverlayHeight " +0xE")
    OverlayPicHWND := OverlayPicCtrl.Hwnd
    OverlayHWND    := og.Hwnd
    
    og.Show("x" OverlayX " y" OverlayY " w" OverlayWidth " h" OverlayHeight " NA")
    
    WinSetTransColor("0x000000", "ahk_id " OverlayHWND)

    OverlayBitmap   := Gdip_CreateBitmap(OverlayWidth, OverlayHeight)
    OverlayGraphics := Gdip_GraphicsFromImage(OverlayBitmap)
    Gdip_SetSmoothingMode(OverlayGraphics, 0)
    _RenderOverlayNow()
}

ReleaseOverlayGdipResources() {
    global OverlayGdipCache
    if (!IsSet(OverlayGdipCache) || !IsObject(OverlayGdipCache)) {
        OverlayGdipCache := { hFamily: 0, hFont: 0, hFormat: 0, pBrushText: 0, pBrushBg: 0, pPenDivider: 0 }
        return
    }
    if (OverlayGdipCache.pPenDivider) {
        try Gdip_DeletePen(OverlayGdipCache.pPenDivider)
        OverlayGdipCache.pPenDivider := 0
    }
    if (OverlayGdipCache.pBrushText) {
        try Gdip_DeleteBrush(OverlayGdipCache.pBrushText)
        OverlayGdipCache.pBrushText := 0
    }
    if (OverlayGdipCache.pBrushBg) {
        try Gdip_DeleteBrush(OverlayGdipCache.pBrushBg)
        OverlayGdipCache.pBrushBg := 0
    }
    if (OverlayGdipCache.hFormat) {
        try Gdip_DeleteStringFormat(OverlayGdipCache.hFormat)
        OverlayGdipCache.hFormat := 0
    }
    if (OverlayGdipCache.hFont) {
        try Gdip_DeleteFont(OverlayGdipCache.hFont)
        OverlayGdipCache.hFont := 0
    }
    if (OverlayGdipCache.hFamily) {
        try Gdip_DeleteFontFamily(OverlayGdipCache.hFamily)
        OverlayGdipCache.hFamily := 0
    }
}

EnsureOverlayGdipResources(fontName, fontSize, style, textColor) {
    global OverlayGdipCache
    if (!IsSet(OverlayGdipCache) || !IsObject(OverlayGdipCache))
        OverlayGdipCache := { hFamily: 0, hFont: 0, hFormat: 0, pBrushText: 0, pBrushBg: 0, pPenDivider: 0 }
    if (OverlayGdipCache.hFont && OverlayGdipCache.hFormat && OverlayGdipCache.pBrushText && OverlayGdipCache.pBrushBg && OverlayGdipCache.pPenDivider)
        return true

    ReleaseOverlayGdipResources()
    OverlayGdipCache.hFamily := Gdip_FontFamilyCreate(fontName)
    OverlayGdipCache.hFont   := Gdip_FontCreate(OverlayGdipCache.hFamily, fontSize, style)
    OverlayGdipCache.hFormat := Gdip_StringFormatCreate(0x0000)

    if (!OverlayGdipCache.hFormat || !OverlayGdipCache.hFont) {
        ReleaseOverlayGdipResources()
        return false
    }
    try {
        Gdip_SetStringFormatAlign(OverlayGdipCache.hFormat, 0)
    } catch {
        ReleaseOverlayGdipResources()
        return false
    }
    OverlayGdipCache.pBrushText  := Gdip_BrushCreateSolid(textColor)
    OverlayGdipCache.pBrushBg    := Gdip_BrushCreateSolid(0xFF393939)
    OverlayGdipCache.pPenDivider := Gdip_CreatePen(0xFF3E3E3E, 1)
    if (!OverlayGdipCache.pBrushText || !OverlayGdipCache.pBrushBg || !OverlayGdipCache.pPenDivider) {
        ReleaseOverlayGdipResources()
        return false
    }
    return true
}

HideDebugConsole() {
    global OverlayHWND, OverlayBitmap, OverlayGraphics, OverlayPicHWND

    try SetTimer(_RenderOverlayNow, 0)
    if (OverlayPicHWND) {
        try SetImage(OverlayPicHWND, 0)
    }
    if (OverlayGraphics) {
        try Gdip_DeleteGraphics(OverlayGraphics)
        OverlayGraphics := 0
    }
    if (OverlayBitmap) {
        try Gdip_DisposeImage(OverlayBitmap)
        OverlayBitmap := 0
    }
    if (OverlayHWND) {
        destroyed := false
        try {
            if (g := GuiFromHwnd(OverlayHWND)) {
                g.Destroy()
                destroyed := true
            }
        }
        if (!destroyed)
            try WinClose("ahk_id " OverlayHWND)
    }
    ReleaseOverlayGdipResources()
    OverlayHWND    := 0
    OverlayPicHWND := 0
}

UpdateOverlay() {
    try SetTimer(_RenderOverlayNow, -30)
}

_RenderOverlayNow(*) {
    global OverlayBitmap, OverlayGraphics, OverlayPicHWND, LogLines, OverlayWidth, OverlayHeight, OverlayGdipCache
    if (!OverlayGraphics) {
        return
    }

    if (IsSet(OverlayGraphics) && OverlayGraphics) {
        if (OverlayGraphics != 0 && OverlayGraphics != "") {
            try {
                Gdip_GraphicsClear(OverlayGraphics, 0x00000000)
            } catch Error as err {
                OverlayGraphics := 0
                return
            }
        }
    }

    fontSize := 12
    if (!EnsureOverlayGdipResources("Consolas", fontSize, 1, 0xFFFFFFFF))
        return

    hFontOverlay := OverlayGdipCache.hFont
    hFormatOverlay := OverlayGdipCache.hFormat
    pBrushTextOverlay := OverlayGdipCache.pBrushText
    pBrushBgOverlay := OverlayGdipCache.pBrushBg

    maxLines   := Floor(OverlayHeight / (fontSize * 1.4))
    startIndex := Max(1, LogLines.Length - maxLines + 1)
    yPos := 5, maxWidth := OverlayWidth - 20

    wrappedLines := []
    Loop maxLines {
        idx := startIndex + A_Index - 1
        if (idx > LogLines.Length)
            break
        line := LogLines[idx]
        while (StrLen(line) > 0) {
            if (StrLen(line) * fontSize * 0.6 <= maxWidth) {
                wrappedLines.Push(line)
                break
            }
            cutPos := Floor(maxWidth / (fontSize * 0.6))
            wrappedLines.Push(SubStr(line, 1, cutPos))
            line := SubStr(line, cutPos + 1)
        }
    }
    while (wrappedLines.Length > maxLines)
        wrappedLines.RemoveAt(1)

    rowH := Ceil(fontSize * 1.4)
    for i, line in wrappedLines {
        Gdip_FillRectangle(OverlayGraphics, pBrushBgOverlay, 5, yPos, OverlayWidth - 10, rowH)
        if (i > 1 && OverlayGdipCache.pPenDivider)
            Gdip_DrawLine(OverlayGraphics, OverlayGdipCache.pPenDivider, 5, yPos, OverlayWidth - 6, yPos)
        CreateRectF(&RC, 5, yPos, OverlayWidth - 5, rowH)
        try {
            Gdip_DrawString(OverlayGraphics, line, hFontOverlay, hFormatOverlay, pBrushTextOverlay, &RC)
        }
        yPos += rowH
    }

    if (IsSet(OverlayBitmap) && OverlayBitmap && OverlayPicHWND) {
        try {
            hBitmap := Gdip_CreateHBITMAPFromBitmap(OverlayBitmap, 0xFF000000)
            if (hBitmap) {
                try SetImage(OverlayPicHWND, hBitmap)
                catch
                    try DllCall("DeleteObject", "Ptr", hBitmap)
            }
        }
    }
}

LogToConsole(text, SendWebhookInstantly := false, flush := true) {
    global DebugConsole, LogLines, OverlayHWND, WebhookEnabled, WebhookLink, RunningStrategy, AutorunStartTime, RestartLock, g_LastActivityTick
    g_LastActivityTick := A_TickCount

    time := FormatTime(, "HH:mm:ss")
    formattedText := "[" time "] " text
    LogLines.Push(formattedText)
    while (LogLines.Length > 60)
        LogLines.RemoveAt(1)

    if (RunningStrategy && !RestartLock && (DebugConsole = "1" || DebugConsole = 1) && (!OverlayHWND || !WinExist("ahk_id " OverlayHWND)))
        ShowDebugConsole()
    else if (OverlayHWND && WinExist("ahk_id " OverlayHWND))
        UpdateOverlay()

    if (WebhookEnabled && WebhookLink != "" && RunningStrategy) {
        runtime := (AutorunStartTime > 0) ? FormatRuntime(AutorunStartTime) : "00:00"
        wText := "[" runtime "] " text
        if (!SendWebhookInstantly && WebhookDebugLogs) {
            SendToWebhook(wText)
        } else if (SendWebhookInstantly) {
            SendToWebhookInstant(wText,,flush)
        }
    }
}

FormatRuntime(StartTicks) {
    if (StartTicks = 0) {
        return "00:00"
    }
    elapsed := Floor((A_TickCount - StartTicks) / 1000)
    h := Floor(elapsed / 3600)
    m := Floor(Mod(elapsed, 3600) / 60)
    s := Mod(elapsed, 60)
    return (h > 0) ? Format("{:d}:{:02d}:{:02d}", h, m, s) : Format("{:d}:{:02d}", m, s)
}

_DetectPlaytimeRedDot(&pX := 0, &pY := 0, &w := 0, &h := 0) {
    getRobloxPos(&pX, &pY, &w, &h)
    if (w < 200 || h < 200)
        return false
    prevPixMode := A_CoordModePixel
    CoordMode("Pixel", "Client")
    try {
        popupColor := PixelGetColor(w - 268, pY + 5, "RGB")
        r1 := (popupColor >> 16) & 0xFF, g1 := (popupColor >> 8) & 0xFF, b1 := popupColor & 0xFF
        diff := Sqrt((r1 - 0xEE)**2 + (g1 - 0x18)**2 + (b1 - 0x18)**2)
        if (diff < 15)
            return true
        return PixelSearch(&rx, &ry, w - 280, pY, w - 250, pY + 20, 0xEE1818, 20)
    } finally {
        CoordMode("Pixel", prevPixMode)
    }
}

_FindRewardCloseBtn(&matchedImg := "", wideScale := false, minScore := 0.68) {
    getRobloxPos(,, &rw, &rh)
    X1 := Round(rw * 0.48), Y1 := Round(rh * 0.08)
    W := Round(rw * 0.37), H := Round(rh * 0.42)
    bestRes := {status: "failed", score: 0}
    bestImg := ""
    minS := wideScale ? 0.5 : 0.0
    maxS := wideScale ? 1.5 : 0.0
    stepS := 0.05
    for imgName in ["close_freerewards.png", "close.png", "x.png"] {
        res := AdvancedImageSearch("Resources\" imgName, X1, Y1, W, H, minS, maxS, stepS)
        if (res.status == "success" && res.score >= minScore && res.score > bestRes.score) {
            bestRes := res
            bestImg := imgName
        }
    }
    matchedImg := bestImg
    return bestRes
}

_FindRedCloseSquareBtn() {
    getRobloxPos(,, &rw, &rh)
    if (!rw || !rh || !GetRobloxClientOrigin(&ox, &oy))
        return {status: "failed", x: 0, y: 0}

    X1 := Round(rw * 0.48), Y1 := Round(rh * 0.08)
    W := Round(rw * 0.37), H := Round(rh * 0.42)
    prevPixMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    try {
        if (!PixelSearch(&rx, &ry, ox + X1, oy + Y1, ox + X1 + W, oy + Y1 + H, 0xFF2828, 65))
            return {status: "failed", x: 0, y: 0}
    } finally {
        CoordMode("Pixel", prevPixMode)
    }

    bx := Max(ox, rx - 36), by := Max(oy, ry - 4)
    bwCap := Min((ox + rw) - bx, 104), bhCap := Min((oy + rh) - by, 96)
    if (bwCap < 20 || bhCap < 20)
        return {status: "failed", x: 0, y: 0}

    pBmp := 0
    try {
        pBmp := Gdip_BitmapFromScreen(bx "|" by "|" bwCap "|" bhCap)
        if (!IsInteger(pBmp) || pBmp <= 0)
            return {status: "failed", x: 0, y: 0}

        minX := bwCap, maxX := -1, minY := bhCap, maxY := -1, rCnt := 0
        yy := 0
        while (yy < bhCap) {
            xx := 0
            while (xx < bwCap) {
                argb := Gdip_GetPixel(pBmp, xx, yy)
                r := (argb >> 16) & 0xFF, g := (argb >> 8) & 0xFF, b := argb & 0xFF
                if (r >= 195 && g <= 95 && b <= 95 && (r - Max(g, b)) >= 120) {
                    rCnt++
                    if (xx < minX)
                        minX := xx
                    if (xx > maxX)
                        maxX := xx
                    if (yy < minY)
                        minY := yy
                    if (yy > maxY)
                        maxY := yy
                }
                xx += 2
            }
            yy += 2
        }

        if (maxX < minX || maxY < minY || rCnt < 40)
            return {status: "failed", x: 0, y: 0}

        boxW := maxX - minX + 1, boxH := maxY - minY + 1
        if (boxW < 18 || boxW > 76 || boxH < 18 || boxH > 76)
            return {status: "failed", x: 0, y: 0}
        ratio := boxW / boxH
        if (ratio < 0.72 || ratio > 1.38)
            return {status: "failed", x: 0, y: 0}

        cx := Round((minX + maxX) / 2), cy := Round((minY + maxY) / 2)
        whiteCnt := 0
        wy1 := Max(0, cy - 9), wy2 := Min(bhCap - 1, cy + 9)
        wx1 := Max(0, cx - 9), wx2 := Min(bwCap - 1, cx + 9)
        yy := wy1
        while (yy <= wy2) {
            xx := wx1
            while (xx <= wx2) {
                argb := Gdip_GetPixel(pBmp, xx, yy)
                r := (argb >> 16) & 0xFF, g := (argb >> 8) & 0xFF, b := argb & 0xFF
                if (r >= 205 && g >= 205 && b >= 205)
                    whiteCnt++
                xx += 2
            }
            yy += 2
        }
        if (whiteCnt < 6)
            return {status: "failed", x: 0, y: 0}

        return {status: "success", x: (bx - ox) + cx, y: (by - oy) + cy}
    } catch {
        return {status: "failed", x: 0, y: 0}
    } finally {
        if (IsInteger(pBmp) && pBmp > 0)
            try Gdip_DisposeImage(pBmp)
    }
}

_CloseRewardModal() {
    global unfocusX, unfocusY
    getRobloxPos(&rx, &ry, &rw, &rh)
    rc := _FindRewardCloseBtn(, true, 0.58)
    if (rc.status == "success") {
        ClickRobloxUI(rc.x, rc.y)
        MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
        Sleep(350)
        if (!_IsRewardMenuOpen(&dummyReason, false))
            return true
    }

    rcSq := _FindRedCloseSquareBtn()
    if (rcSq.status == "success") {
        ClickRobloxUI(rcSq.x, rcSq.y)
        MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
        Sleep(350)
        if (!_IsRewardMenuOpen(&dummyReason, false))
            return true
    }

    ClickRobloxUI(ScaleX(1126), ScaleY(307))
    MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
    Sleep(350)
    if (!_IsRewardMenuOpen(&dummyReason, false))
        return true

    ClickRobloxUI(rw - 290, ry + 32)
    MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
    Sleep(350)
    return !_IsRewardMenuOpen(&dummyReason, false)
}

_IsRewardMenuOpen(&reason := "", allowOcr := true) {
    getRobloxPos(,, &rw, &rh)
    closeImg := ""
    rc := _FindRewardCloseBtn(&closeImg, false)
    if (rc.status == "success" && rc.score >= 0.70) {
        reason := closeImg " (score=" Round(rc.score, 3) ")"
        return true
    }
    resClaimed := AdvancedImageSearch("Resources/claimed.png", Round(rw * 0.20), Round(rh * 0.18), Round(rw * 0.60), Round(rh * 0.60), 0.0, 0.0)
    if (resClaimed.status == "success" && resClaimed.score >= 0.65) {
        reason := "claimed.png (score=" Round(resClaimed.score, 3) ")"
        return true
    }
    for cImg in ["claimdailyreward.png", "Claim.png"] {
        resC := AdvancedImageSearch("Resources/" cImg, Round(rw * 0.18), Round(rh * 0.18), Round(rw * 0.64), Round(rh * 0.60), 0.0, 0.0)
        if (resC.status == "success" && resC.score >= 0.60) {
            reason := cImg " (score=" Round(resC.score, 3) ")"
            return true
        }
    }
    if (allowOcr) {
        rcWide := _FindRewardCloseBtn(&closeImg, true)
        if (rcWide.status == "success" && rcWide.score >= 0.70) {
            reason := closeImg " (score=" Round(rcWide.score, 3) ")"
            return true
        }
        try {
            if (GetRobloxClientOrigin(&ox, &oy)) {
                ocrTxt := OCR.FromRect(ox + Round(rw * 0.26), oy + Round(rh * 0.14), Round(rw * 0.48), Round(rh * 0.30), {lang: GetOcrLangCode(), scale: 1.5}).Text
                if (RegExMatch(ocrTxt, "i)(PLAYTIME|FREE\s*REWARD|DAILY\s*REWARD)")) {
                    reason := "Modal Title OCR"
                    return true
                }
            }
        }
    }
    reason := ""
    return false
}

_FindPlaytimeClaimButton(w, h, wideRetry := false) {
    rx := Round(w * 0.22), ry := Round(h * 0.22)
    rw := Round(w * 0.56), rh := Round(h * 0.54)

    for cImg in ["claimdailyreward.png", "Claim.png", "claimreward.png", "claim_c.png"] {
        minScore := (cImg == "claimdailyreward.png") ? 0.60 : 0.62
        resC := AdvancedImageSearch("Resources/" cImg, rx, ry, rw, rh, 0.0, 0.0)
        if (resC.status == "success" && resC.score >= minScore)
            return { found: true, x: resC.x, y: resC.y, via: cImg " score=" Round(resC.score, 3) }
    }

    if (wideRetry) {
        for cImg in ["claimdailyreward.png", "Claim.png", "claimreward.png", "claim_c.png"] {
            resC := AdvancedImageSearch("Resources/" cImg, rx, ry, rw, rh, 0.55, 1.45, 0.08)
            if (resC.status == "success" && resC.score >= 0.62)
                return { found: true, x: resC.x, y: resC.y, via: cImg " wide score=" Round(resC.score, 3) }
        }
    }

    try {
        if (GetRobloxClientOrigin(&ox, &oy)) {
            ox1 := Round(w * 0.24), oy1 := Round(h * 0.36)
            ow := Round(w * 0.52), oh := Round(h * 0.36)
            ocrRes := OCR.FromRect(ox + ox1, oy + oy1, ow, oh, {lang: GetOcrLangCode(), scale: 1.5})
            for word in ocrRes.Words {
                if (RegExMatch(Trim(word.Text), "i)^CLAIM!?$")) {
                    wx := ox1 + word.x + Round(word.w / 2)
                    wy := oy1 + word.y + Round(word.h / 2)
                    return { found: true, x: wx, y: wy, via: "OCR CLAIM" }
                }
            }
        }
    }
    return { found: false, x: 0, y: 0, via: "" }
}

_TryClaimOpenPlaytimeRewards(cancelFn := 0, logProgress := false) {
    global unfocusX, unfocusY
    claimedCount := 0
    Loop 12 {
        if (cancelFn && cancelFn())
            break
        getRobloxPos(&pX, &pY, &w, &h)

        claimHit := _FindPlaytimeClaimButton(w, h, claimedCount > 0)
        if (!claimHit.found && A_Index = 1) {
            Sleep(250)
            if (cancelFn && cancelFn())
                break
            getRobloxPos(&pX, &pY, &w, &h)
            claimHit := _FindPlaytimeClaimButton(w, h, true)
        }

        if (!claimHit.found) {
            if (logProgress && claimedCount = 0)
                LogToConsole("[Test All] No claimable rewards found.")
            break
        }

        claimedCount += 1
        if (logProgress)
            LogToConsole("[Test All] Clicking Claim #" claimedCount " (" claimHit.via ")...")
        ClickRobloxUI(claimHit.x, claimHit.y)
        MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
        Sleep(550)

        Loop 4 {
            if (cancelFn && cancelFn())
                return claimedCount
            resConfirm := AdvancedImageSearch("Resources/claimreward.png", Round(w * 0.20), Round(h * 0.28), Round(w * 0.60), Round(h * 0.58), 0.0, 0.0)
            if (resConfirm.status == "success" && resConfirm.score >= 0.60) {
                ClickRobloxUI(resConfirm.x, resConfirm.y)
                MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
                Sleep(550)
            } else {
                resConfirm2 := AdvancedImageSearch("Resources/claim_c.png", Round(w * 0.20), Round(h * 0.28), Round(w * 0.60), Round(h * 0.58), 0.0, 0.0)
                if (resConfirm2.status == "success" && resConfirm2.score >= 0.60) {
                    ClickRobloxUI(resConfirm2.x, resConfirm2.y)
                    MouseMove(ScaleX(unfocusX), ScaleY(unfocusY))
                    Sleep(550)
                } else {
                    break
                }
            }
        }
    }
    return claimedCount
}

; Daily Login Rewards window that opens on every join: claim what is claimable, then press its Close button.
; Optional Resources\LoginClaim.png is used for the claim button when present; otherwise the Claim images and OCR ("CLAIM") are used.
ClaimLoginRewards() {
    global RunningStrategy
    static lastCheck := 0
    if (!RunningStrategy || A_TickCount - lastCheck < 1000)
        return false
    lastCheck := A_TickCount
    if (!FileExist("Resources\LoginRewards.png") || !FileExist("Resources\LoginClose.png"))
        return false

    getRobloxPos(,, &w, &h)
    if (w < 200 || h < 200)
        return false
    title := AdvancedImageSearch("Resources\LoginRewards.png", 0, 0, w, Round(h * 0.6))
    if (!(title.status == "success" && title.score >= 0.7))
        return false

    LogToConsole("Login rewards window detected, claiming...", false, false)
    deadline := A_TickCount + 25000
    claims := 0
    closed := false
    while (RunningStrategy && A_TickCount < deadline) {
        getRobloxPos(,, &w, &h)
        titleNow := AdvancedImageSearch("Resources\LoginRewards.png", 0, 0, w, Round(h * 0.6))
        if (!(titleNow.status == "success" && titleNow.score >= 0.65)) {
            closed := true
            break
        }

        claim := claims < 8 ? _FindLoginClaimButton(w, h) : {found: false}
        if (claim.found) {
            claims++
            ClickRobloxUI(claim.x, claim.y)
            if (!_WaitCancellable(700, () => !RunningStrategy))
                return true
            continue
        }

        closeBtn := AdvancedImageSearch("Resources\LoginClose.png", 0, 0, w, h)
        if (closeBtn.status == "success" && closeBtn.score >= 0.7) {
            ClickRobloxUI(closeBtn.x, closeBtn.y)
            if (!_WaitCancellable(800, () => !RunningStrategy))
                return true
        } else if (!_WaitCancellable(400, () => !RunningStrategy)) {
            return true
        }
    }
    if (closed)
        LogToConsole("Login rewards " (claims > 0 ? "claimed (" claims ") and " : "") "closed.", false, false)
    else if (RunningStrategy)
        LogToConsole("Could not close the login rewards window in time, continuing.", true, false)
    return true
}

_FindLoginClaimButton(w, h) {
    sx := Round(w * 0.1), sy := Round(h * 0.15), sw := Round(w * 0.8), sh := Round(h * 0.8)
    imgs := FileExist("Resources\LoginClaim.png") ? ["LoginClaim.png"] : ["claimdailyreward.png", "Claim.png"]
    for img in imgs {
        res := AdvancedImageSearch("Resources\" img, sx, sy, sw, sh)
        if (res.status == "success" && res.score >= 0.7)
            return {found: true, x: res.x, y: res.y}
    }
    try {
        if (GetRobloxClientOrigin(&ox, &oy)) {
            ocr := OCR.FromRect(ox + sx, oy + sy, sw, sh, {lang: GetOcrLangCode(), scale: 1.2})
            for word in ocr.Words {
                if (RegExMatch(Trim(word.Text), "i)^CLAIM!?$"))
                    return {found: true, x: sx + word.x + Round(word.w / 2), y: sy + word.y + Round(word.h / 2)}
            }
        }
    }
    return {found: false}
}

claimPlaytimeRewards() {
    global CollectPlaytimeRewards, NextCheckInterval, unfocusX, unfocusY, RunningStrategy

    if (CollectPlaytimeRewards != "1" && CollectPlaytimeRewards != 1) {
        return false
    }

    hasRedDot := _DetectPlaytimeRedDot(&pX, &pY, &w, &h)
    if (!hasRedDot) {
        UpdateDailyRewardTime()
        return false
    }

    LogToConsole("Claiming playtime rewards..")
    Click(w - 290, pY + 32)
    Sleep(1000)

    openedMenu := false
    Loop 10 {
        if (_IsRewardMenuOpen()) {
            openedMenu := true
            break
        }
        Sleep(300)
    }

    if (!openedMenu) {
        getRobloxPos(&pX, &pY, &w, &h)
        MouseMove(w - 290, pY + 32, A_DefaultMouseSpeed+1)
        Sleep(50)
        MouseClick(, w - 290, pY + 32)

        Loop 10 {
            if (_IsRewardMenuOpen()) {
                openedMenu := true
                break
            }
            Sleep(300)
        }
    }

    if (!openedMenu) {
        _CloseRewardModal()
        LogToConsole("Failed to claim rewards!", true, false)
        NextCheckInterval := 7200000
        UpdateDailyRewardTime()
        return true
    }

    ; The claim phase is bounded so a misdetected window can never hold the macro in the lobby.
    claimDeadline := A_TickCount + 60000
    _TryClaimOpenPlaytimeRewards(() => (!RunningStrategy || A_TickCount > claimDeadline))

    Sleep(800)

    try {
        getRobloxPos(&pX, &pY, &w, &h)
        x1 := Round(w*0.39)
        y1 := Round(h*0.36)
        x2 := Round(w*0.22)
        y2 := Round(h*0.4)

        if (!GetRobloxClientOrigin(&ox, &oy) || x2 <= 0 || y2 <= 0)
            throw Error("Invalid Roblox window bounds")

        langCode := GetOcrLangCode()
        
        ocrResult := OCR.FromRect(ox + x1, oy + y1, x2, y2, {lang: langCode, invertcolors: 1, scale: 2})
        textOnScreen := ocrResult.Text

        claimedCount := 0
        StrReplace(textOnScreen, "CLAIMED", , , &claimedCount)
        
        if (claimedCount != 0) {
            LogToConsole("Claimed free rewards (" . claimedCount . "/6)")   
        }

        if (claimedCount >= 6) {
            LogToConsole("All rewards collected! Next check in 24 hours.")
            NextCheckInterval := 86400000 
        } else {
            LogToConsole("Not all rewards collected. Next check in 2 hours.")
            NextCheckInterval := 7200000  
        }
    } catch {
        NextCheckInterval := 7200000
    }

    Loop 3 {
        if (_CloseRewardModal())
            break
        Sleep(400)
    }
    UpdateDailyRewardTime()
    return true
}

UpdateDailyRewardTime() {
    global StateFile, NextCheckInterval

    if (!IsSet(NextCheckInterval) || NextCheckInterval == "") {
        NextCheckInterval := Max(60000, ReadIniInt(StateFile, "State", "NextCheckInterval", 7200000))
    }
      
    IniWrite(A_Now, StateFile, "State", "LastDailyCheck")
    IniWrite(NextCheckInterval, StateFile, "State", "NextCheckInterval")
}

CheckDailyRewardTime() {
    global StateFile
    
    lastCheckTime := IniRead(StateFile, "State", "LastDailyCheck", "")
    
    currentIntervalMs := Max(60000, ReadIniInt(StateFile, "State", "NextCheckInterval", 7200000))
    
    if (lastCheckTime == "") {
        return true
    }

    intervalSeconds := currentIntervalMs / 1000
    
    try {
        timeDiffSeconds := DateDiff(A_Now, lastCheckTime, "Seconds")
        
        if (timeDiffSeconds >= intervalSeconds) {
            return true
        }
    } catch {
        return true
    }
    
    return false
}

closeChat(log := true) {
    global AutoCloseChat
    if (!AutoCloseChat)
        return
    getRobloxPos(&pX, &pY, &w, &h)
    chatColor := PixelGetColor(pX + 138, pY + 37, "RGB")
    r1 := (chatColor >> 16) & 0xFF, g1 := (chatColor >> 8) & 0xFF, b1 := chatColor & 0xFF
    r2 := 0xF4, g2 := 0xF5, b2 := 0xF8
    diff := Sqrt((r1-r2)**2 + (g1-g2)**2 + (b1-b2)**2)
    if (diff < 12) {
        MouseGetPos(&cx, &cy)
        MouseMove(pX + 140, pY + 35, 2)
        Sleep(100)
        Click()
        Sleep(100)
        MouseMove(cx, cy)
        if (log)
            LogToConsole("Closed chat")
    }
}

SendToWebhook(message) {
    global WebhookQueue, WebhookTimerActive
    if (message = "" || Trim(message) = "") {
        return
    }
    WebhookQueue.Push(message)
    if (!WebhookTimerActive) {
        WebhookTimerActive := true
        SetTimer(ProcessWebhookQueue, -100)
    }
}

SendToWebhookInstant(message, embedColor := 3447003, flush := true, mention := "") {
    global WebhookInstantQueue, WebhookInstantTimerActive, WebhookEnabled
    if (!WebhookEnabled || message = "" || Trim(message) = "") { 
        return
    }
    if (flush) {
        FlushWebhookQueue()
    }

    WebhookInstantQueue.Push({msg: message, color: embedColor, mention: mention})
    
    if (!WebhookInstantTimerActive) {
        WebhookInstantTimerActive := true
        SetTimer(ProcessWebhookInstantQueue, -100)
    }
}

EscapeJsonStr(str) {
    escaped := StrReplace(str, "\", "\\")
    escaped := StrReplace(escaped, '"', '\"')
    escaped := StrReplace(escaped, "`b", "\b")
    escaped := StrReplace(escaped, "`f", "\f")
    escaped := StrReplace(escaped, "`r", "\r")
    escaped := StrReplace(escaped, "`t", "\t")
    escaped := StrReplace(escaped, "`n", "\n")
    return RegExReplace(escaped, "[\x00-\x1F]", "")
}

TruncateRawForWebhook(text, maxLen := 3800) {
    if (StrLen(text) <= maxLen)
        return text
    return SubStr(text, 1, maxLen - 20) "`n... [truncated]"
}

SendWebhookPayload(url, payload, sync := false, timeoutMs := 8000) {
    static activeReqs := []
    if (Trim(url) = "" || payload = "")
        return false

    i := activeReqs.Length
    while (i >= 1) {
        reqDone := true
        try reqDone := (activeReqs[i].WaitForResponse(0) != 0)
        if (reqDone)
            activeReqs.RemoveAt(i)
        i--
    }
    while (activeReqs.Length >= 8) {
        try activeReqs[1].Abort()
        activeReqs.RemoveAt(1)
    }

    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("POST", url, !sync)
        whr.SetRequestHeader("Content-Type", "application/json")
        whr.SetTimeouts(timeoutMs, timeoutMs, timeoutMs, timeoutMs)
        whr.Send(payload)
        if (!sync)
            activeReqs.Push(whr)
        return true
    } catch Error as err {
        if (sync)
            LogToConsole("Webhook send failed: " err.Message)
        return false
    }
}

_SendWebhookTestPost(url, label, mentionStr := "", pBitmap := 0) {
    global ver
    cleanUrl := Trim(url)
    if (!InStr(cleanUrl, "discord.com/api/webhooks/") && !InStr(cleanUrl, "discordapp.com/api/webhooks/"))
        return { ok: false, status: 0, msg: "Invalid Discord webhook URL format" }

    desc := "Webhook test (" label ") - Connection successful (v" ver ")"
    escapedDesc := EscapeJsonStr(desc)
    contentField := (mentionStr != "") ? '"content":"' EscapeJsonStr(mentionStr) '",' : ""

    fields := []
    if (IsInteger(pBitmap) && pBitmap > 0) {
        payload_json := '{' contentField '"embeds":[{"description":"' escapedDesc '","color":3447003,"image":{"url":"attachment://screenshot.png"}}]}'
        fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
        fields.Push(Map("name", "files[0]", "filename", "screenshot.png", "content-type", "image/png", "pBitmap", pBitmap))
    } else {
        payload_json := '{' contentField '"embeds":[{"description":"' escapedDesc '","color":3447003}]}'
        fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
    }

    CreateFormData(&postdata, &contentType, fields)
    if (!IsSet(postdata) || !IsObject(postdata))
        return { ok: false, status: 0, msg: "Failed to build multipart payload" }

    targetUrl := cleanUrl (InStr(cleanUrl, "?") ? "&" : "?") "wait=true"
    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("POST", targetUrl, true)
        whr.SetRequestHeader("Content-Type", contentType)
        whr.SetTimeouts(5000, 5000, 15000, 15000)
        whr.Send(postdata)

        startT := A_TickCount
        while (!whr.WaitForResponse(0)) {
            if (A_TickCount - startT >= 10000) {
                try whr.Abort()
                return { ok: false, status: 0, msg: "Request timed out (10s)" }
            }
            Sleep(25)
        }
        st := whr.Status
        ok := (st >= 200 && st < 300)
        return { ok: ok, status: st, msg: ok ? ("HTTP " st " OK") : ("HTTP " st " " Trim(whr.StatusText)) }
    } catch Error as err {
        return { ok: false, status: 0, msg: err.Message }
    }
}

TestDiscordWebhookBtn(*) {
    static isTesting := false
    global Tab4_BtnTestWebhook, WebhookLinkCtrl, WebhookLinkCtrl2, WebhookSepatateTriumphScreenshotsCtrl, WebhookUserIDCtrl, WebhookEnabledCtrl
    if (isTesting)
        return
    isTesting := true
    pBitmap := 0
    try {
        try SaveDiscordSettingsQuiet()
        primaryUrl := Trim(WebhookLinkCtrl.Value)
        if (primaryUrl = "") {
            ModernMsgBox("Test Webhook", "The primary webhook URL is empty.`nPlease paste a Discord webhook URL first.", "OK", "WARNING")
            return
        }

        Tab4_BtnTestWebhook.Value := "Testing..."
        pBitmap := CaptureRobloxOrPrimaryBitmap()
        mentionStr := GetDiscordMention(WebhookUserIDCtrl.Value)
        res1 := _SendWebhookTestPost(primaryUrl, "Main", mentionStr, pBitmap)

        resultsText := "Main Webhook: " (res1.ok ? "SUCCESS (" res1.msg ")" : "FAILED (" res1.msg ")")
        allOk := res1.ok

        if (WebhookSepatateTriumphScreenshotsCtrl.Value == 1) {
            secUrl := Trim(WebhookLinkCtrl2.Value)
            if (secUrl = "") {
                resultsText .= "`nSeparate Channel: SKIPPED (URL empty)"
                allOk := false
            } else {
                res2 := _SendWebhookTestPost(secUrl, "Triumph/Loss", mentionStr, pBitmap)
                resultsText .= "`nSeparate Channel: " (res2.ok ? "SUCCESS (" res2.msg ")" : "FAILED (" res2.msg ")")
                allOk := allOk && res2.ok
            }
        }

        if (WebhookEnabledCtrl.Value != 1)
            resultsText .= "`n`nNote: 'Enable Webhook' checkbox is currently OFF (test sent manually)."

        ModernMsgBox("Test Webhook", resultsText, "OK", allOk ? "" : "WARNING")
    } finally {
        if (IsInteger(pBitmap) && pBitmap > 0)
            try Gdip_DisposeImage(pBitmap)
        if (IsSet(Tab4_BtnTestWebhook))
            Tab4_BtnTestWebhook.Value := "Test Webhook"
        isTesting := false
    }
}

BuildQueuedLogMessages(maxCount := 0, maxEscapedLen := 3800) {
    global WebhookQueue
    allMessages := ""
    count := 0
    while (WebhookQueue.Length > 0 && (maxCount = 0 || count < maxCount)) {
        msg := WebhookQueue[1]
        if (Trim(msg) = "") {
            WebhookQueue.RemoveAt(1)
            count++
            continue
        }
        escaped := EscapeJsonStr(TruncateRawForWebhook(msg, 1800))
        if (Trim(escaped) = "") {
            WebhookQueue.RemoveAt(1)
            count++
            continue
        }
        sep := (allMessages != "" ? "\n" : "")
        if (allMessages != "" && StrLen(allMessages) + StrLen(sep) + StrLen(escaped) > maxEscapedLen)
            break
        WebhookQueue.RemoveAt(1)
        count++
        allMessages .= sep . escaped
    }
    return allMessages
}

ProcessWebhookInstantQueue(sync := false, timeoutMs := 8000) {
    global WebhookInstantQueue, WebhookInstantTimerActive, WebhookLink

    if (WebhookInstantQueue.Length = 0) {
        WebhookInstantTimerActive := false
        return
    }

    allMessages := ""
    finalColor := 3447003
    hasCustomColor := false
    finalMention := ""

    while (WebhookInstantQueue.Length > 0) {
        item := WebhookInstantQueue.RemoveAt(1)
        if (Trim(item.msg) = "")
            continue

        allMessages .= (allMessages != "") ? "`n" item.msg : item.msg

        if (item.HasProp("mention") && item.mention != "" && finalMention = "") {
            finalMention := item.mention
        }

        if (item.color != 3447003) {
            finalColor := item.color
            hasCustomColor := true
        }
    }

    WebhookInstantTimerActive := false
    SetTimer(ProcessWebhookInstantQueue, 0)
    if (allMessages = "" || Trim(WebhookLink) = "")
        return

    if (!hasCustomColor) {
        lower := Format("{:L}", allMessages)
        if (InStr(lower, "error") || InStr(lower, "failed") || InStr(lower, "reloading")) {
            finalColor := 15158332
        } else if (InStr(lower, "success") || InStr(lower, "completed")) {
            finalColor := 3066993
        } else if (InStr(lower, "warning")) {
            finalColor := 16776960
        }
    }

    escaped := EscapeJsonStr(TruncateRawForWebhook(allMessages, 3800))
    if (finalMention != "") {
        escapedMention := EscapeJsonStr(finalMention)
        payload := '{"content":"' escapedMention '","embeds":[{"description":"' escaped '","color":' finalColor '}]}'
    } else {
        payload := '{"embeds":[{"description":"' escaped '","color":' finalColor '}]}'
    }

    SendWebhookPayload(WebhookLink, payload, sync, timeoutMs)
}

ProcessWebhookQueue() {
    global WebhookQueue, WebhookTimerActive, WebhookLink
    static firstQueuedTick := 0

    if (WebhookQueue.Length = 0) {
        firstQueuedTick := 0
        WebhookTimerActive := false
        return
    }
    if (Trim(WebhookLink) = "") {
        firstQueuedTick := 0
        WebhookQueue := []
        WebhookTimerActive := false
        return
    }
    if (firstQueuedTick = 0)
        firstQueuedTick := A_TickCount
    if (WebhookQueue.Length < 20 && (A_TickCount - firstQueuedTick) < 15000) {
        SetTimer(ProcessWebhookQueue, -2000)
        return
    }

    allMessages := BuildQueuedLogMessages(20, 3800)
    if (allMessages = "") {
        firstQueuedTick := 0
        WebhookTimerActive := false
        return
    }

    embedColor := 9868950
    payload := '{"embeds":[{"description":"``````\n' allMessages '\n``````","color":' embedColor '}]}'
    SendWebhookPayload(WebhookLink, payload, false, 8000)
    firstQueuedTick := (WebhookQueue.Length > 0) ? A_TickCount : 0

    if (WebhookQueue.Length > 0)
        SetTimer(ProcessWebhookQueue, -1000)
    else
        WebhookTimerActive := false
}

FlushWebhookQueue(timeoutMs := 8000, maxBatches := 0) {
    global WebhookQueue, WebhookTimerActive, WebhookLink

    if (WebhookQueue.Length = 0)
        return

    WebhookTimerActive := false
    SetTimer(ProcessWebhookQueue, 0)

    if (Trim(WebhookLink) = "") {
        WebhookQueue := []
        return
    }

    embedColor := 9868950
    batches := 0
    while (WebhookQueue.Length > 0 && (maxBatches = 0 || batches < maxBatches)) {
        allMessages := BuildQueuedLogMessages(0, 3800)
        if (allMessages = "")
            break
        payload := '{"embeds":[{"description":"``````\n' allMessages '\n``````","color":' embedColor '}]}'
        SendWebhookPayload(WebhookLink, payload, true, timeoutMs)
        batches++
    }
    if (maxBatches > 0 && WebhookQueue.Length > 0)
        WebhookQueue := []
}

SafeReload() {
    global RestartLock, StateFile, RunningStrategy, MainGui, WebhookEnabled, WebhookLink
    if (RestartLock) {
        return
    }
    RestartLock := true
    try PartyNetLeave("reload")
    try SetTimer(Hoverwatchdog, 0)
    try SetTimer(UpdateToolsStatus, 0)
    try SetTimer(UpdateTutorialStatus, 0)
    try SetTimer(UseAbilities, 0)
    try SetTimer(checkCondition, 0)
    try SetTimer(CheckPopups, 0)
    HideDebugConsole()

    try {
        if (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd))
            MainGui.Hide()
    }

    KillSubmacros()
    if (RunningStrategy) {
        currentStrat := IniRead(StateFile, "State", "Strategy", "")
        if (currentStrat != "") {
            IniWrite(1, StateFile, "State", "Running")
        }
    }

    if (WebhookEnabled && Trim(WebhookLink) != "") {
        whTimeout := RunningStrategy ? 1500 : 350
        if (RunningStrategy)
            FlushWebhookQueue(whTimeout, 1)
        ProcessWebhookInstantQueue(true, whTimeout)
    }

    try {
        if (IsSet(MainGui) && MainGui && MainGui.Hwnd && DllCall("IsWindow", "Ptr", MainGui.Hwnd))
            MainGui.Destroy()
    }

    try Reload()
    Sleep(2000)
    ; Reload() only returns when it failed
    try Run('"' A_AhkPath '" "' A_ScriptFullPath '"')
    ExitApp()
}

startWatchdog() {
    global watchdogPID
    KillSubmacros()

    currentPID := DllCall("GetCurrentProcessId")
    Run('"' A_ScriptDir '\submacros\AutoHotkey64.exe" "' A_ScriptDir '\submacros\watchdog.ahk" ' currentPID, , , &watchdogPID)
}

KillSubmacros() {
    global watchdogPID

    if (IsSet(watchdogPID) && watchdogPID != "") {
        try {
            ProcessClose(watchdogPID)
            ProcessWaitClose(watchdogPID, 0.25)
            if (ProcessExist(watchdogPID)) {
                RunWait(A_ComSpec " /c taskkill /PID " watchdogPID " /F /T", , "Hide")
            }
        } catch Error {
        }
        watchdogPID := ""
    }

    prevDetect := A_DetectHiddenWindows, prevTitleMode := A_TitleMatchMode
    DetectHiddenWindows(true), SetTitleMatchMode(2)
    try {
        closedPids := []
        for wdHwnd in WinGetList("watchdog.ahk ahk_class AutoHotkey") {
            try {
                pID := WinGetPID("ahk_id " wdHwnd)
                if (pID) {
                    try ProcessClose(pID)
                    closedPids.Push(pID)
                }
            }
        }
        for pID in closedPids {
            try ProcessWaitClose(pID, 0.15)
        }
        if (WinExist("watchdog.ahk ahk_class AutoHotkey")) {
            for process in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name = 'AutoHotkey64.exe' OR Name = 'AutoHotkey.exe' OR Name = 'AutoHotkey32.exe'") {
                try {
                    cmd := process.CommandLine
                    if (cmd && InStr(cmd, "watchdog.ahk")) {
                        try {
                            pID := process.ProcessId
                            try ProcessClose(pID)
                            try process.Terminate()
                        }
                    }
                }
            }
        }
    } catch Error {
    } finally {
        DetectHiddenWindows(prevDetect), SetTitleMatchMode(prevTitleMode)
    }
}

HandleExit(ExitReason, ExitCode) {
    global StateFile, RestartLock, RunningStrategy

    if (!RestartLock && RunningStrategy && (ExitReason = "Close" || ExitReason = "Exit" || ExitReason = "Menu" || ExitReason = "Shutdown" || ExitReason = "Logoff"))
        try PartyNetLeave("exit")
    try PartyNet.Stop()

    if (RunningStrategy) {
        KillSubmacros()
        if (!RestartLock && (ExitReason = "Close" || ExitReason = "Exit" || ExitReason = "Menu" || ExitReason = "Shutdown" || ExitReason = "Logoff")) {
            IniWrite(0, StateFile, "State", "Running")
            IniDelete(StateFile, "State", "Strategy")
            IniDelete(StateFile, "State", "StartTime")
            IniDelete(StateFile, "State", "Coins")
            IniDelete(StateFile, "State", "Gems")
            IniDelete(StateFile, "State", "EXP")
            IniDelete(StateFile, "State", "TotalTriumphs")
            IniDelete(StateFile, "State", "TotalLosses")
            IniDelete(StateFile, "State", "LossStreak")
            IniDelete(StateFile, "State", "TotalTimeSeconds")
            IniDelete(StateFile, "State", "Timescale")
            try IniDelete(StateFile, "State", "TimescaleDepleted")
            IniDelete(StateFile, "State", "TimeWhenStartedPlaying")
            IniDelete(StateFile, "State", "Equipped")
            try IniDelete(StateFile, "State", "ForceRobloxRestart")
            try IniDelete(StateFile, "State", "DetectedMismatchMap")
            try IniDelete(StateFile, "State", "RejoinReason")
            try IniDelete(StateFile, "State", "LastStepTick")
        }
    }
}

CleanupGdip(exitReason, exitCode) {
    global pToken
    HideDebugConsole()
    try {
        for _, hBmp in BlueCheckbox._bmps
            try DllCall("DeleteObject", "Ptr", hBmp)
    }
    if (IsSet(pToken) && pToken) {
        try Gdip_Shutdown(pToken)
        pToken := 0
    }
}

MainGui.OnEvent("Close", CloseWindow)

CheckOcrLanguage() {
    global RunningStrategy
    try {
        rawLangs := OCR.GetAvailableLanguages()
        hasEnglish := false

        availableLangs := IsObject(rawLangs) ? rawLangs : StrSplit(rawLangs, ["`n", "`r", ",", " "])

        for lang in availableLangs {
            if (lang = "")
                continue

            if InStr(lang, "en") {
                hasEnglish := true
                break
            }
        }

        if (!hasEnglish) {
            if (IsSet(RunningStrategy) && RunningStrategy) {
                LogToConsole("Warning: English OCR language pack is not installed.")
                return false
            }
            msgText := "English language pack for OCR (text detection) is not installed on your system!`n`n"
                    . "Without it, the script cannot read text from the screen properly.`n`n"
                    . "Would you like to open Windows Settings to download the Language?"

            result := ModernMsgBox("Missing OCR Language", msgText, "YESNO", "WARNING")

            if (result = "YES") {
                try Run("ms-settings:regionlanguage")
            }

            return false
        }
        return true
    } catch {
        return true
    }
}

CaptureRobloxOrPrimaryBitmap() {
    hwnd := GetRobloxHWND()
    if (hwnd) {
        try {
            WinGetClientPos(&rwX, &rwY, &rwW, &rwH, "ahk_id " hwnd)
            if (rwW > 100 && rwH > 100) {
                bmp := Gdip_BitmapFromScreen(rwX "|" rwY "|" rwW "|" rwH)
                if (IsInteger(bmp) && bmp > 0)
                    return bmp
            }
        }
    }
    mon := GetPrimaryMonitor()
    return Gdip_BitmapFromScreen(mon ? mon : ("0|0|" A_ScreenWidth "|" A_ScreenHeight))
}

CreateFormData(&retData, &contentType, fields) {
    chars := "0123456789abcdefghijklmnopqrstuvwxyz"
    boundary := ""
    Loop 12 {
        boundary .= SubStr(chars, Random(1, StrLen(chars)), 1)
    }

    hData := DllCall("GlobalAlloc", "UInt", 0x2, "UPtr", 0, "Ptr")
    if (!hData)
        throw Error("GlobalAlloc failed in CreateFormData")
    pStream := 0
    hr := DllCall("ole32\CreateStreamOnHGlobal", "Ptr", hData, "Int", 0, "PtrP", &pStream)
    if (hr != 0 || !pStream) {
        try DllCall("GlobalFree", "Ptr", hData, "Ptr")
        throw Error("CreateStreamOnHGlobal failed in CreateFormData")
    }
    pData := 0
    retData := ""

    try {
        for index, field in fields {
            str := "`r`n------------------------------" boundary "`r`n"
            str .= 'Content-Disposition: form-data; name="' field["name"] '"'
            if (field.Has("filename"))
                str .= '; filename="' field["filename"] '"'
            str .= "`r`nContent-Type: " field["content-type"] "`r`n`r`n"
            if (field.Has("content"))
                str .= field["content"] "`r`n"

            length := StrPut(str, "UTF-8") - 1
            if (length > 0) {
                utf8 := Buffer(length)
                StrPut(str, utf8, length, "UTF-8")
                DllCall("shlwapi\IStream_Write", "Ptr", pStream, "Ptr", utf8, "UInt", length, "UInt")
            }

            if (field.Has("pBitmap")) {
                pBitmapArg := field["pBitmap"]
                pFileStream := 0
                try {
                    if (IsInteger(pBitmapArg) && pBitmapArg > 0) {
                        pFileStream := Gdip_SaveBitmapToStream(pBitmapArg)
                        if (IsInteger(pFileStream) && pFileStream > 0) {
                            DllCall("shlwapi\IStream_Size",  "Ptr", pFileStream, "UInt64*", &size := 0, "UInt")
                            DllCall("shlwapi\IStream_Reset", "Ptr", pFileStream, "UInt")
                            if (size > 0)
                                DllCall("shlwapi\IStream_Copy",  "Ptr", pFileStream, "Ptr", pStream, "UInt", size, "UInt")
                        }
                    }
                } catch Error as err {
                    LogToConsole("Failed to attach screenshot to webhook: " err.Message)
                } finally {
                    if (IsInteger(pFileStream) && pFileStream > 0)
                        try ObjRelease(pFileStream)
                }
            }
        }

        str := "`r`n------------------------------" boundary "--`r`n"
        length := StrPut(str, "UTF-8") - 1
        utf8 := Buffer(length)
        StrPut(str, utf8, length, "UTF-8")
        DllCall("shlwapi\IStream_Write", "Ptr", pStream, "Ptr", utf8, "UInt", length, "UInt")
        ObjRelease(pStream)
        pStream := 0

        size  := DllCall("GlobalSize", "Ptr", hData, "UPtr")
        pData := DllCall("GlobalLock", "Ptr", hData, "Ptr")
        if (size > 0 && pData) {
            retData := ComObjArray(0x11, size)
            pvData := NumGet(ComObjValue(retData), 8 + A_PtrSize, "Ptr")
            DllCall("RtlMoveMemory", "Ptr", pvData, "Ptr", pData, "UPtr", size)
        }
    } finally {
        if (pStream)
            try ObjRelease(pStream)
        if (pData)
            try DllCall("GlobalUnlock", "Ptr", hData)
        if (hData)
            try DllCall("GlobalFree",   "Ptr", hData, "Ptr")
    }
    contentType := "multipart/form-data; boundary=----------------------------" boundary
}

InArray(arr, value) {
    for item in arr
        if (item = value)
            return true
    return false
}

ReadMessage(includeStr := "", includeRx := "", excludeStr := "", excludeRx := "") {
    langCode := GetOcrLangCode()

    getRobloxPos(,,&w,&h)
    x := Round(w * 0.2), y := Round(h * 0.18)
    width := Round(w * 0.7) - x, height := Round(h * 0.35) - y

    if (width <= 0 || height <= 0 || !GetRobloxClientOrigin(&ox, &oy))
        return false

    prevPixMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    hasRedBanner := PixelSearch(&rx, &ry, ox + x, oy + y, ox + x + width, oy + y + height, 0xF40000, 65)
    CoordMode("Pixel", prevPixMode)
    if (!hasRedBanner)
        return false

    pBitmap := 0
    pBitmapFiltered := 0
    pGraphicsFiltered := 0
    hBitmap := 0
    ocrText := ""

    try {
        pBitmap := Gdip_BitmapFromScreen((ox + x) "|" (oy + y) "|" width "|" height)
        if (!IsInteger(pBitmap) || pBitmap <= 0)
            return false
        Matrix := "
        (
        5.0|0.0|0.0|0.0|0.0|
        0.0|-5.0|0.0|0.0|0.0|
        0.0|0.0|-5.0|0.0|0.0|
        0.0|0.0|0.0|1.0|0.0|
        -2.5|1.0|1.0|0.0|1.0
        )"
        pBitmapFiltered := Gdip_CreateBitmap(width, height)
        if (!IsInteger(pBitmapFiltered) || pBitmapFiltered <= 0)
            return false
        pGraphicsFiltered := Gdip_GraphicsFromImage(pBitmapFiltered)
        if (pGraphicsFiltered)
            Gdip_DrawImage(pGraphicsFiltered, pBitmap, 0, 0, width, height, 0, 0, width, height, Matrix)
        hBitmap := Gdip_CreateHBITMAPFromBitmap(pBitmapFiltered)
        if (!hBitmap)
            return false

        ocrResult := OCR.FromBitmap(hBitmap, {lang: langCode, scale: 3, grayscale: 1})
        ocrText := ocrResult.Text
    } catch {
        return false
    } finally {
        if (hBitmap)
            try DeleteObject(hBitmap)
        if (pGraphicsFiltered)
            try Gdip_DeleteGraphics(pGraphicsFiltered)
        if (pBitmapFiltered > 0)
            try Gdip_DisposeImage(pBitmapFiltered)
        if (pBitmap > 0)
            try Gdip_DisposeImage(pBitmap)
    }

    for s in (HasMethod(excludeStr, "__Enum") ? excludeStr : [excludeStr]) {
        if (s != "" && RegExMatch(ocrText, "i)\b" . s . "\b"))
            return false
    }
    for rx in (HasMethod(excludeRx, "__Enum") ? excludeRx : [excludeRx]) {
        if (rx != "" && RegExMatch(ocrText, "i)" . rx))
            return false
    }

    matchStr := (includeStr == "")
    for s in (HasMethod(includeStr, "__Enum") ? includeStr : [includeStr]) {
        if (s != "" && RegExMatch(ocrText, "i)\b" . s . "\b")) {
            matchStr := true
            break
        }
    }

    matchRx := (includeRx == "")
    for rx in (HasMethod(includeRx, "__Enum") ? includeRx : [includeRx]) {
        if (rx != "" && RegExMatch(ocrText, "i)" . rx)) {
            matchRx := true
            break
        }
    }

    return matchStr && matchRx
}

_IsMapAlreadyInRotationToast() {
    return ReadMessage(["already", "current", "rotation"]) || _HasRawRedBannerMatch("i)(?:already|current|rotat)")
}

_HasRawRedBannerMatch(errRx, excludeRx := "") {
    getRobloxPos(,, &w, &h)
    if (!w || !h || !GetRobloxClientOrigin(&ox, &oy))
        return false

    langCode := GetOcrLangCode()
    bands := [
        {x1: Round(w * 0.15), y1: Round(h * 0.16), x2: Round(w * 0.80), y2: Round(h * 0.36)},
        {x1: Round(w * 0.15), y1: Round(h * 0.05), x2: Round(w * 0.80), y2: Round(h * 0.18)}
    ]

    prevPixMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    try {
        for band in bands {
            if (!PixelSearch(&rx, &ry, ox + band.x1, oy + band.y1, ox + band.x2, oy + band.y2, 0xF40000, 95))
                continue

            cx := ox + Round(w * 0.12)
            cy := Max(oy, ry - 18)
            cw := Round(w * 0.76)
            ch := Min((oy + h) - cy, 56)
            if (cw <= 20 || ch <= 10)
                continue

            pBitmap := 0
            matched := false
            try {
                pBitmap := Gdip_BitmapFromScreen(cx "|" cy "|" cw "|" ch)
                if (!IsInteger(pBitmap) || pBitmap <= 0)
                    continue
                for grayOpt in [1, 0] {
                    ocrText := OCR.FromBitmap(pBitmap, {lang: langCode, scale: 3, grayscale: grayOpt}).Text
                    if (ocrText = "")
                        continue
                    if (excludeRx != "" && RegExMatch(ocrText, excludeRx))
                        continue
                    if (RegExMatch(ocrText, errRx)) {
                        matched := true
                        break
                    }
                }
            } catch {
                matched := false
            } finally {
                if (IsInteger(pBitmap) && pBitmap > 0)
                    try Gdip_DisposeImage(pBitmap)
            }
            if (matched)
                return true
        }
    } finally {
        CoordMode("Pixel", prevPixMode)
    }
    return false
}

_CloneRetryDelayMs() {
    global TimescaleActive, TimeScaleMultiplier
    multiplier := (TimescaleActive && TimeScaleMultiplier > 0) ? TimeScaleMultiplier : 1
    return Round(5000 / multiplier)
}

_CloneDetectHologramCooldown() {
    getRobloxPos(,, &w, &h)
    if (!w || !h || !GetRobloxClientOrigin(&ox, &oy))
        return false

    prevPixMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    try {
        x1 := ox + Round(w * 0.01), y1 := oy + Round(h * 0.02)
        x2 := ox + Round(w * 0.99), y2 := oy + Round(h * 0.30)
        return ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *50 " A_WorkingDir "/Resources/hologram_tower_cooldown.png") ? true : false
    } catch {
        return false
    } finally {
        CoordMode("Pixel", prevPixMode)
    }
}

_CloneClassifyPlacementText(ocrText, ignoreStun := false) {
    if (ocrText = "")
        return ""

    if (RegExMatch(ocrText, "i)stunn|(?:error|ability|activat).{0,60}(?:while|tower|tmeer|stunn)|(?:while|tower|tmeer).{0,35}stunn"))
        return ignoreStun ? "" : "tower is stunned"

    if (RegExMatch(ocrText, "i)hologram.{0,30}(?:cooldown|cool\s*down)|(?:cooldown|cool\s*down).{0,30}hologram|(?:ability|tower).{0,25}(?:cooldown|cool\s*down)"))
        return "hologram cooldown"

    if (RegExMatch(ocrText, "i)(?:don.?t|do\s+not).{0,30}(?:have|enough).{0,20}(?:cash|money)|(?:not\s+enough|insufficient|need\s+more).{0,25}(?:cash|money)|(?:cash|money).{0,25}(?:required|needed)|out\s+of\s+(?:cash|money)|need\s+\$?\d[\d,]*\s+more"))
        return "insufficient cash"

    if (!RegExMatch(ocrText, "i)need\s+more|need\s+\$?\d[\d,]*\s+more")
        && RegExMatch(ocrText, "i)(?:cannot|can\s+not|can.?t|unable|cann?t|cannd).{0,30}(?:place|here|hereg|herd|hed|install|clone)|place\s*(?:here|hereg|herd|hed)"))
        return "invalid placement"

    return ""
}

_CloneDetectPlacementError(ignoreStun := false, &sawOtherRed := false) {
    sawOtherRed := false
    getRobloxPos(,, &w, &h)
    if (!w || !h || !GetRobloxClientOrigin(&ox, &oy))
        return ""

    prevPixMode := A_CoordModePixel
    CoordMode("Pixel", "Screen")
    try {
        x1 := ox + Round(w * 0.01), y1 := oy + Round(h * 0.02)
        x2 := ox + Round(w * 0.99), y2 := oy + Round(h * 0.35)

        imgChecks := []
        if (!ignoreStun)
            imgChecks.Push({ file: "stunned.png", reason: "tower is stunned" })
        imgChecks.Push({ file: "hologram_tower_cooldown.png", reason: "hologram cooldown" })
        imgChecks.Push({ file: "no_cash_cloning.png", reason: "insufficient cash" })
        imgChecks.Push({ file: "cannot_place_here.png", reason: "invalid placement" })

        for item in imgChecks {
            try {
                if (ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *50 " A_WorkingDir "/Resources/" item.file))
                    return item.reason
            }
        }

        bandX1 := ox + Round(w * 0.20), bandY1 := oy + Round(h * 0.14)
        bandX2 := ox + Round(w * 0.80), bandY2 := oy + Round(h * 0.35)
        if (!PixelSearch(&fx, &fy, bandX1, bandY1, bandX2, bandY2, 0xF40000, 65))
            return ""

        cx := ox + Round(w * 0.05)
        cy := Max(oy, fy - 18)
        cw := Round(w * 0.90)
        ch := Min((oy + h) - cy, 56)
        if (cw <= 20 || ch <= 10)
            return ""

        langCode := GetOcrLangCode()
        pBitmap := 0
        try {
            pBitmap := Gdip_BitmapFromScreen(cx "|" cy "|" cw "|" ch)
            if (!IsInteger(pBitmap) || pBitmap <= 0)
                return ""
            ocrText := OCR.FromBitmap(pBitmap, {lang: langCode, scale: 2, grayscale: 1}).Text
            if (ocrText = "")
                ocrText := OCR.FromBitmap(pBitmap, {lang: langCode, scale: 2, grayscale: 0}).Text
            reason := _CloneClassifyPlacementText(ocrText, ignoreStun)
            if (reason != "")
                return reason
            if (ocrText != "")
                sawOtherRed := true
        } catch {
        } finally {
            if (IsInteger(pBitmap) && pBitmap > 0)
                try Gdip_DisposeImage(pBitmap)
        }
    } catch {
    } finally {
        CoordMode("Pixel", prevPixMode)
    }
    return ""
}

waitForTowerUI(&resV2 := "", &resV1 := "", timeout := 0) {
    global g_TowerUIVariant, g_StopRequested
    maxTimeout := (timeout > 0) ? timeout : 2200
    StartTime := A_TickCount
    iter := 0
    Loop {
        if (IsSet(g_StopRequested) && g_StopRequested)
            return false
        iter++
        getRobloxPos(&rx, &ry, &w, &h)
        X1_v2 := Round(w * 0.02)
        Y1_v2 := Round(h/2.5)
        W_v2 := Round(w * 0.22) - X1_v2
        H_v2 := Round(h * 0.95) - Y1_v2

        X1_v1 := Round(w * 0.16)
        Y1_v1 := Round(h * 0.05)
        W_v1  := Round(w * 0.2) - X1_v1
        H_v1 := Round(h * 0.3) - Y1_v1

        if (g_TowerUIVariant != 1) {
            resV2 := AdvancedImageSearch("Resources\TowerUI\Variant2.png", X1_v2, Y1_v2, W_v2, H_v2, ,,0.05)
            if (resV2.status == "success" && resV2.score > 0.55) {
                g_TowerUIVariant := 2
                resV1 := 0
                return true
            }
            if (g_TowerUIVariant = 0 || Mod(iter, 3) = 0) {
                Sleep(30)
                resV1 := AdvancedImageSearch("Resources\TowerUI\Variant1.png", X1_v1, Y1_v1, W_v1, H_v1, ,,0.05)
                if (resV1.status == "success" && resV1.score > 0.68) {
                    g_TowerUIVariant := 1
                    resV2 := 0
                    return true
                }
            }
        } else {
            resV1 := AdvancedImageSearch("Resources\TowerUI\Variant1.png", X1_v1, Y1_v1, W_v1, H_v1, ,,0.05)
            if (resV1.status == "success" && resV1.score > 0.68) {
                resV2 := 0
                return true
            }
            if (Mod(iter, 3) = 0) {
                Sleep(30)
                resV2 := AdvancedImageSearch("Resources\TowerUI\Variant2.png", X1_v2, Y1_v2, W_v2, H_v2, ,,0.05)
                if (resV2.status == "success" && resV2.score > 0.55) {
                    g_TowerUIVariant := 2
                    resV1 := 0
                    return true
                }
            }
        }
        if (IsSet(g_StopRequested) && g_StopRequested)
            return false
        Sleep(30)

        if (A_TickCount - StartTime > maxTimeout) {
            return false
        }
    }
}

LaunchSubmacro(scriptName) {
    prevTitleMode := A_TitleMatchMode
    prevDetect := A_DetectHiddenWindows
    SetTitleMatchMode(2)
    DetectHiddenWindows(true)
    hwnd := WinExist(scriptName " ahk_class AutoHotkey")
    if (hwnd) {
        try {
            pid := WinGetPID("ahk_id " hwnd)
            for guiHwnd in WinGetList("ahk_pid " pid) {
                if (WinGetClass("ahk_id " guiHwnd) = "AutoHotkeyGUI") {
                    WinActivate("ahk_id " guiHwnd)
                    SetTitleMatchMode(prevTitleMode)
                    DetectHiddenWindows(prevDetect)
                    return
                }
            }
        }
    }
    SetTitleMatchMode(prevTitleMode)
    DetectHiddenWindows(prevDetect)
    Run('"' A_ScriptDir '\submacros\AutoHotkey64.exe" "' A_ScriptDir '\submacros\' scriptName '"')
}

RunAutoSpinTool(*) {
    LaunchSubmacro("auto_spin.ahk")
    SetTimer(UpdateToolsStatus, -300)
}

RunAutoConsumableTool(*) {
    LaunchSubmacro("auto_open_consumable.ahk")
    SetTimer(UpdateToolsStatus, -300)
}

RunAutoSkipTool(*) {
    LaunchSubmacro("auto_skip.ahk")
    SetTimer(UpdateToolsStatus, -300)
}
