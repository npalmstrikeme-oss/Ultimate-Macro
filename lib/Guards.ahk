; Safety checks: the focus guard (input only goes to Roblox) and the tower-limit check.

_RobloxWindowExists() {
    return WinExist("Roblox ahk_exe RobloxPlayerBeta.exe") || WinExist("Roblox ahk_exe ApplicationFrameHost.exe")
}

_RobloxWindowActive() {
    return WinActive("Roblox ahk_exe RobloxPlayerBeta.exe") || WinActive("Roblox ahk_exe ApplicationFrameHost.exe")
}

; Called before every strategy step. Brings Roblox to the front and waits until it is there, so no click or key press
; is sent to another window. Returns false only when the macro was stopped while waiting.
; Turn it off with FocusGuard=0 under [Options] in the settings file.
FocusGate() {
    global SettingsFile, StateFile
    static enabled := "", lastWarn := 0
    if (enabled = "")
        enabled := ReadIniBool(SettingsFile, "Options", "FocusGuard", 1)
    if (!enabled)
        return true

    if (!_RobloxWindowExists())
        return _StrategyActive()
    if (_RobloxWindowActive())
        return true

    start := A_TickCount
    _ReleaseMovementKeys()
    Loop {
        if (!_StrategyActive())
            return false
        if (!_RobloxWindowExists())
            return true
        try ActivateRoblox()
        if (_RobloxWindowActive()) {
            LogToConsole("Focus guard: Roblox was in the background; it was brought back to the front.")
            return true
        }
        if (A_TickCount - start > 5000 && A_TickCount - lastWarn > 30000) {
            lastWarn := A_TickCount
            LogToConsole("Focus guard: waiting for the Roblox window to take focus; nothing is sent until it does.", true)
        }
        if (A_TickCount - start > 120000) {
            LogToConsole("Focus guard: Roblox could not be focused for 2 minutes, restarting...", true)
            try IniWrite(1, StateFile, "State", "ForceRobloxRestart")
            SafeReload()
            return false
        }
        try IniWrite(A_TickCount, StateFile, "State", "LastStepTick")
        Sleep(250)
    }
}

_ClampIniInt(file, section, key, default, lo, hi) {
    value := IniRead(file, section, key, default)
    return IsInteger(value) ? Max(lo, Min(hi, Integer(value))) : default
}

; The most towers alive at once in the loaded strategy: SpawnTower and CloneTower add one, SellTower frees one when its tower was placed here.
StrategyTowerPeak() {
    global RecordedSteps
    alive := Map()
    count := 0, peak := 0
    if (!IsObject(RecordedSteps))
        return 0
    for rawLine in RecordedSteps {
        step := Trim(RegExReplace(rawLine, "\s*;.*$", ""))
        if RegExMatch(step, "i)^SpawnTower\s*\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*([^,)]+?)\s*\)$", &m) {
            id := Trim(m[1])
            if (!alive.Has(id))
                count++
            alive[id] := true
        } else if RegExMatch(step, "i)^CloneTower\s*\(") {
            count++
        } else if RegExMatch(step, "i)^SellTower\s*\(\s*([^)]+?)\s*\)$", &m) {
            id := Trim(m[1])
            if (alive.Has(id)) {
                alive.Delete(id)
                count--
            }
        }
        peak := Max(peak, count)
    }
    return peak
}

; The Re-enforcements skill adds up to 10 towers. The base of 40 (20 with Limitation) is unverified, so this only warns.
TowerLimitValue() {
    global modifiers, ReenforcementsLevel
    mods := (modifiers is Array) ? Join(modifiers) : String(modifiers)
    base := RegExMatch(mods, "i)\bLim") ? 20 : 40
    return base + Max(0, Min(10, Integer(ReenforcementsLevel)))
}

CheckTowerLimit() {
    peak := StrategyTowerPeak()
    limit := TowerLimitValue()
    if (peak > limit)
        LogToConsole("Tower limit: this strategy keeps up to " peak " towers placed at once, but the limit is about " limit " (set your Re-enforcements level in the Setup tab). Extra placements will fail.", true)
}

; Restarts Roblox and the macro when the lobby/join phase makes no progress (no log line) for too long.
StallGuard() {
    global RunningStrategy, g_InPlay, g_LastActivityTick, RestartLock, Recording, g_ModalDepth, MultiplayerEnabled, StateFile
    if (!RunningStrategy || g_InPlay || RestartLock || Recording || g_ModalDepth > 0)
        return
    limit := MultiplayerEnabled ? 900000 : 480000
    if (A_TickCount - g_LastActivityTick < limit)
        return
    g_LastActivityTick := A_TickCount
    LogToConsole("No progress for " Round(limit / 60000) " minutes, restarting Roblox and the macro...", true)
    try IniWrite(1, StateFile, "State", "ForceRobloxRestart")
    try IniWrite("The macro was stuck, rejoining...", StateFile, "State", "RejoinReason")
    SafeReload()
}
