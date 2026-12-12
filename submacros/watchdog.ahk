#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon

ListLines(False)
KeyHistory(0)

#MaxThreads 4
SetTitleMatchMode(1)

CoordMode("Mouse", "Client")
CoordMode("Pixel", "Client")

SetWorkingDir(A_ScriptDir "\..\")

#Include  "%A_LineFile%\..\..\lib\ImageSearch\ImageSearch.ahk"
#Include "%A_LineFile%\..\..\lib\Gdip_All.ahk"
#Include "%A_LineFile%\..\..\lib\OCR.ahk"
#Include "%A_LineFile%\..\..\lib\Roblox.ahk"
#Include "%A_LineFile%\..\..\lib\JSON.ahk"

Opt := A_AppData "\Ultimate_Macro\Options"
SettingsFile := Opt "\Settings.tds"
global StateFile := A_AppData "\Ultimate_Macro\state.ini"

ReadIniIntSafe(file, section, key, defaultVal := 0) {
    raw := Trim(IniRead(file, section, key, String(defaultVal)))
    return IsInteger(raw) ? Integer(raw) : defaultVal
}

global WebhookLink := IniRead(SettingsFile, "Webhook", "Link", "")
global WebhookLink2 := IniRead(SettingsFile, "Webhook", "Link2", "")
tWebhook := IniRead(SettingsFile, "Webhook", "Enabled", 0)
global WebhookEnabled := (tWebhook = 1) ? true : false
global SendCurrenciesEnabled := IniRead(SettingsFile, "Webhook", "SendCurrencies", 1)
global WebhookScreenshots := IniRead(SettingsFile, "Webhook", "WebhookScreenshots", 0)
global WebhookTriumphScreenshots := IniRead(SettingsFile, "Webhook", "WebhookTriumphScreenshots", 1)
global WebhookSepatateTriumphScreenshots := ReadIniIntSafe(SettingsFile, "Webhook", "WebhookSepatateTriumphScreenshots", 0)
global WebhookUserID := IniRead(SettingsFile, "Webhook", "WebhookUserID", "")
global PingOnWin := ReadIniIntSafe(SettingsFile, "Webhook", "PingOnWin", 0)
global PingOnLoss := ReadIniIntSafe(SettingsFile, "Webhook", "PingOnLoss", 0)
tStreakPing := Trim(IniRead(SettingsFile, "Webhook", "PingOnLossStreak", "0"))
global PingOnLossStreak := (tStreakPing = "1" || tStreakPing = "true") ? 1 : 0
tStreakThresh := Trim(IniRead(SettingsFile, "Webhook", "LossStreakThreshold", "3"))
global LossStreakThreshold := Max(1, IsInteger(tStreakThresh) ? Integer(tStreakThresh) : 3)

GetDiscordMention(rawId) {
    if (rawId = "" || Trim(rawId) = "")
        return ""
    cleanId := RegExReplace(Trim(rawId), "[<@!>]", "")
    cleanId := Trim(cleanId)
    if (cleanId = "" || !RegExMatch(cleanId, "^\d+$"))
        return ""
    return "<@" cleanId ">"
}

global ResourcesDir := A_WorkingDir "\Resources"
global TriumphImg1 := ResourcesDir "\triumph.png"
global TriumphImg2 := ResourcesDir "\PlayAgain.png"
global YouLostImg := ResourcesDir "\YouLost.png"
global ReviveIMG := ResourcesDir "\use_revive_ticket.png"
global cancel := ResourcesDir "\cancel.png"
global CoinsImg := ResourcesDir "\coins.png"
global GemImg := ResourcesDir "\gem.png"
global XpImg := ResourcesDir "\xp.png"

pToken := Gdip_Startup()

OnExit(CleanupGdip)

if (A_Args.Length < 1) {
    MsgBox("You are not supposed to run it manually!")
    ExitApp()
}

MainPID := A_Args[1]

; Failsafe for the Stop hotkey: if the main script is busy, restarting or already gone and did not stop the run
; itself, the watchdog stops it.
global StopKeyRaw := Trim(IniRead(SettingsFile, "Hotkeys", "Stop", "F2"))
if (StopKeyRaw = "")
    StopKeyRaw := "F2"
SetTimer(WatchStopKey, 15)

WatchStopKey() {
    static handling := false
    if (handling || !_StopKeyDown())
        return
    handling := true
    try {
        Sleep(1500)
        if (!ReadIniIntSafe(StateFile, "State", "Running", 0))
            return
        try IniWrite(0, StateFile, "State", "Running")
        try IniDelete(StateFile, "State", "Strategy")
        try IniDelete(StateFile, "State", "StartTime")
        try IniDelete(StateFile, "State", "ForceRobloxRestart")
        RestartMain()
    } finally {
        handling := false
    }
}

_StopKeyDown() {
    global StopKeyRaw
    mods := "", base := StopKeyRaw
    if (RegExMatch(StopKeyRaw, "^([\^+!#]*)(.+)$", &m))
        mods := m[1], base := m[2]
    for pair in [["^", "Ctrl"], ["+", "Shift"], ["!", "Alt"], ["#", "LWin"]] {
        if (InStr(mods, pair[1]) && !GetKeyState(pair[2], "P"))
            return false
    }
    try return GetKeyState(base, "P") ? true : false
    return false
}

if (WebhookEnabled && WebhookLink != "" && WebhookScreenshots = "1") {
    screenshotDelay := Random(25000, 300000)
    SetTimer(TakeRandomScreenshot, screenshotDelay)
}

Loop 5 {
    if !ReadIniIntSafe(StateFile, "State", "Running", 0)
        ExitApp()
    Sleep(500)
}
Loop 60 {
    if !ReadIniIntSafe(StateFile, "State", "Running", 0)
        ExitApp()
    if WinExist("Roblox ahk_exe RobloxPlayerBeta.exe")
        break
    if WinExist("Roblox ahk_exe ApplicationFrameHost.exe")
        break
        
    Sleep(500)
}
loopCounter := 0
robloxMissingSince := 0, errImgHits := 0, errOcrHits := 0
Loop {
    if !ReadIniIntSafe(StateFile, "State", "Running", 0)
        ExitApp()

    loopCounter++ 

    if WinExist("Roblox Crash") {
        if (WebhookEnabled && WebhookLink != "") {
            SendScreenshot(,"Roblox has crashed!")
        }
        RestartMain()
        return
    }

    robloxHwnd := GetRobloxHWND()
    if (!robloxHwnd) {
        if !ReadIniIntSafe(StateFile, "State", "Running", 0)
            ExitApp()
        if (!robloxMissingSince)
            robloxMissingSince := A_TickCount
        ; The window can disappear for a moment (fullscreen toggle, loading); only a lasting absence means Roblox closed.
        if (A_TickCount - robloxMissingSince < 8000) {
            Sleep(300)
            continue
        }
        if (WebhookEnabled && WebhookLink != "") {
            SendScreenshot(,"Roblox is not running!")
        }
        RestartMain()
        return
    }
    robloxMissingSince := 0

    rx := 0, ry := 0, w := 0, h := 0
    try WinGetClientPos(&rx, &ry, &w, &h, "ahk_id " robloxHwnd)

    if (w < 200 || h < 200) {
        Sleep(300)
        continue
    }

    if (Mod(loopCounter, 50) == 0) {
        playedStartTick := ReadIniIntSafe(StateFile, "State", "TimeWhenStartedPlaying", 0)
        lastStepTick := ReadIniIntSafe(StateFile, "State", "LastStepTick", 0)
        if (playedStartTick > 0 && lastStepTick > 0) {
            elapsedStep := A_TickCount - lastStepTick
            if (elapsedStep > 600000 && elapsedStep < 86400000) {
                try IniDelete(StateFile, "State", "LastStepTick")
                try IniWrite(1, StateFile, "State", "ForceRobloxRestart")
                if (WebhookEnabled && WebhookLink != "") {
                    SendScreenshot(, "Strategy stalled for 10+ minutes on a single step! Restarting...")
                }
                RestartMain()
                ExitApp()
            }
        }
    }

    if (Mod(loopCounter, 3) == 0) {
        try {
            CoordMode("Pixel", "Screen")
            discX1 := rx + Round(w * 0.25)
            discY1 := ry + Round(h * 0.25)
            discX2 := rx + Round(w * 0.75)
            discY2 := ry + Round(h * 0.75)

            ocrChecked := false
            isErrImg := ImageSearch(&FoundX, &FoundY, discX1, discY1, discX2, discY2, "*26 Resources/Disconnected.png")
                || ImageSearch(&FoundX, &FoundY, discX1, discY1, discX2, discY2, "*26 Resources/disconnected2.png")
            isErrOcr := false
            if (!isErrImg && Mod(loopCounter, 6) == 0) {
                try {
                    ocrChecked := true
                    errOcr := OCR.FromRect(discX1, discY1, discX2 - discX1, discY2 - discY1, {lang: GetOcrLangCode(), scale: 1.5}).Text
                    if RegExMatch(errOcr, "i)(Join\s*Error|Error\s*Code\s*:?\s*\d+|Http\s*error|Disconnected|Lost\s*connection|Same\s*account\s*launched)")
                        isErrOcr := true
                }
            }
            ; A popup must be seen twice in a row so a single misread frame never makes the macro leave the game.
            errImgHits := isErrImg ? errImgHits + 1 : 0
            if (ocrChecked)
                errOcrHits := isErrOcr ? errOcrHits + 1 : 0
            isErrPopup := (errImgHits >= 2 || errOcrHits >= 2)
            if (isErrPopup) {
                CoordMode("Pixel", "Client")
                if (WebhookEnabled && WebhookLink != "") {
                    SendScreenshot(, "Disconnected / Join Error, rejoining")
                }
                RestartMain()
                ExitApp()
            }
            CoordMode("Pixel", "Client")
        } catch Error as err {
            CoordMode("Pixel", "Client")
        }
    }

    if (Mod(loopCounter, 2) == 0) {
        resTriumph1 := AdvancedImageSearch(TriumphImg1, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        
        if (resTriumph1.status == "success" && resTriumph1.score > 0.7) {
            _FinishMatchAndRestart("Triumph", resTriumph1)
        }
    } else {
        resRevive := AdvancedImageSearch(ReviveIMG, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        if (resRevive.status == "success" && resRevive.score > 0.7) {
            resCancel := AdvancedImageSearch(cancel, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
            if (resCancel.status == "success" && resCancel.score > 0.7) {
                if (ActivateRoblox())
                    Click(resCancel.x, resCancel.y)
            }
        }

        resTriumph2 := AdvancedImageSearch(TriumphImg2, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        if (resTriumph2.status == "success" && resTriumph2.score > 0.7) {
            _FinishMatchAndRestart("Triumph", resTriumph2)
        }

        resLost := AdvancedImageSearch(YouLostImg, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        if (resLost.status == "success" && resLost.score > 0.7) {
            _FinishMatchAndRestart("Loss", resLost)
        }
    }
    Sleep(300)
}

_FinishMatchAndRestart(matchResult, anchorObj := "") {
    global WebhookEnabled, WebhookLink
    CloseMainProcesses()
    if (WebhookEnabled && WebhookLink != "") {
        try SendInfo(matchResult)
    } else {
        try VerifyEndGameMapMismatch()
    }
    RestartMain()
    ExitApp()
}

sX(baseX, Width := 1920) {
    static lastCheck := 0, cachedW := 1920
    if (A_TickCount - lastCheck > 1000) {
        getRobloxPos(,,&cachedW,)
        lastCheck := A_TickCount
    }
    return Round(baseX * (cachedW / Width))
}

sY(baseY, Height := 1009) {
    static lastCheck := 0, cachedH := 1009
    if (A_TickCount - lastCheck > 1000) {
        getRobloxPos(,,,&cachedH)
        lastCheck := A_TickCount
    }
    return Round(baseY * (cachedH / Height))
}

SendInfo(matchResult := "") {
    global WebhookLink, WebhookLink2, WebhookSepatateTriumphScreenshots, StateFile, SendCurrenciesEnabled, WebhookEnabled

    targetWebhook := (WebhookSepatateTriumphScreenshots == 1 && WebhookLink2 != "") ? WebhookLink2 : WebhookLink

    mapName := "Unknown"
    timeInSeconds := 0
    coinVal := 0
    gemVal := 0
    expVal := 0

    timeCompleted_T := IniRead(StateFile, "State", "TimeWhenStartedPlaying", "Failed")

    if (timeCompleted_T != "Failed" && IsInteger(timeCompleted_T)) {
        ms := A_TickCount - Integer(timeCompleted_T)
        if (ms < 0 || ms > 86400000) {
            timeCompleted := "N/A"
            timeInSeconds := 0
        } else {
            total_seconds := ms // 1000
            timeInSeconds := total_seconds
            hours := total_seconds // 3600
            minutes := (total_seconds // 60) - (hours * 60)
            seconds := Mod(total_seconds, 60)
            
            timeCompleted := ""
            if (hours > 0)
                timeCompleted .= hours "h "
            if (minutes > 0 || hours > 0)
                timeCompleted .= minutes "m "
            timeCompleted .= seconds "s"
        }
    } else {
        timeCompleted := "N/A"
        timeInSeconds := 0
    }

    try IniDelete(StateFile, "State", "TimeWhenStartedPlaying")

    getRobloxPos(&pX, &pY, &w, &h)

    robloxHwnd := GetRobloxHWND()
    winClientX := 0, winClientY := 0
    if (robloxHwnd) {
        try WinGetClientPos(&winClientX, &winClientY,,, "ahk_id " robloxHwnd)
        try WinActivate("ahk_id " robloxHwnd)
    }

    Send("{q}")
    Sleep(50)

    MouseMove(Round(w * 0.05), Round(h * 0.05), 0)

    Sleep(3500)

    MouseMove(Round(w * 0.05), Round(h * 0.05), 0)
    Sleep(150)

    if (SendCurrenciesEnabled = "1") {
        coinVal := 0
        gemVal := 0
        expVal := 0
        detectedLevel := 0
        detectedNextExp := 0

        ocrInfo := _ReadEndGameInfoOcr(winClientX, winClientY, w, h)

        stateMode := IniRead(StateFile, "State", "Mode", "")
        isHardcore := (RegExMatch(ocrInfo, "i)\bh[aou]rd\s*c[o0][re]{1,3}\b") > 0) || (InStr(stateMode, "Hardcore") > 0)
        isVoidcore := (RegExMatch(ocrInfo, "i)\bvo[i1l]d(?:\s*c[o0][re]{1,3})?\b") > 0) || (InStr(stateMode, "Void") > 0)
        isNoCoinsMode := isHardcore || isVoidcore
        isCoinsEligible := !isNoCoinsMode
        isGemsEligible := isHardcore || isVoidcore || (InStr(ocrInfo, "Frost") > 0) || (InStr(ocrInfo, "Event") > 0) || (InStr(stateMode, "Frost") > 0) || (InStr(stateMode, "Event") > 0)

        expAreaX := winClientX + Round(w * 0.27)
        expAreaY := winClientY + Round(h * 0.40)
        expAreaW := Round(w * 0.30)
        expAreaH := Round(h * 0.11)

        ocrExpArea := ""
        pBitmapExp := Gdip_BitmapFromScreen(expAreaX . "|" . expAreaY . "|" . expAreaW . "|" . expAreaH)
        if (pBitmapExp > 0) {
            pExpResized := 0, GExp := 0
            try {
                sEW := Round(expAreaW * 1.5), sEH := Round(expAreaH * 1.5)
                pExpResized := Gdip_CreateBitmap(sEW, sEH)
                if (pExpResized) {
                    GExp := Gdip_GraphicsFromImage(pExpResized)
                    if (GExp) {
                        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", GExp, "Int", 7)
                        Gdip_DrawImage(GExp, pBitmapExp, 0, 0, sEW, sEH, 0, 0, expAreaW, expAreaH)
                        try ocrExpArea := OCR.FromBitmap(pExpResized, {lang:GetOcrLangCode()}).Text
                    }
                }
            } finally {
                if (GExp)
                    try Gdip_DeleteGraphics(GExp)
                if (pExpResized)
                    try Gdip_DisposeImage(pExpResized)
                try Gdip_DisposeImage(pBitmapExp)
            }
        }

        allExpVals := []
        topBarExpVal := 0

        pos := 1
        while RegExMatch(ocrExpArea, "i)(?:\+\s*)?(\d[\d,]{2,5})[ \t]*(?:exp|xp)\b", &mBarExp, pos) {
            vExp := Integer(StrReplace(mBarExp[1], ",", ""))
            if (vExp >= 50 && vExp <= 2500) {
                allExpVals.Push(vExp)
                if (topBarExpVal == 0)
                    topBarExpVal := vExp
            }
            pos := mBarExp.Pos + StrLen(mBarExp[0])
        }
        if (topBarExpVal > 0)
            expVal := topBarExpVal

        if (RegExMatch(ocrExpArea, "i)Lv\.?\s*(\d[\d,]*)", &mLv)) {
            detectedLevel := Integer(StrReplace(mLv[1], ",", ""))
        }
        pos := 1
        while RegExMatch(ocrExpArea, "(\d[\d,]+)", &mNum, pos) {
            numVal := Integer(StrReplace(mNum[1], ",", ""))
            if (numVal != detectedLevel && (allExpVals.Length == 0 || numVal != allExpVals[1])) {
                if (numVal > detectedNextExp)
                    detectedNextExp := numVal
            }
            pos := mNum.Pos + StrLen(mNum[0])
        }

        cardsStartClientY := Round(h * 0.46)

        calibratedLeftCoinX := winClientX + Round(w * 0.24)
        calibratedLeftCoinW := Round(w * 0.13)
        calibratedCoinX := winClientX + Round(w * 0.37)
        calibratedCoinY := winClientY + Round(h * 0.58)
        calibratedCoinW := Round(w * 0.09)
        calibratedCoinH := Round(h * 0.19)

        coinFound := false
        if (isCoinsEligible) {
            cText := ""
            coinCard := AdvancedImageSearch(CoinsImg, w * 0.17, h * 0.44, w * 0.36, h * 0.36)
            if (coinCard.status = "success" && coinCard.score >= 0.58 && coinCard.y >= cardsStartClientY) {
                coinFound := true
                cText := OcrRewardCard(winClientX, winClientY, w, h, coinCard.x, coinCard.y, 4, "i)coin|c[o0][i1l]n|corn|gold|\d")
                coinVal := _ExtractCoinsFromText(cText, false, detectedLevel, detectedNextExp, expVal)
            } else if (matchResult = "Triumph") {
                cText := OcrScreenRegion(calibratedLeftCoinX, calibratedCoinY, calibratedLeftCoinW, calibratedCoinH, 4, true, "i)(?:\+\s*)?\d[\d,]*[ \t]*(?:coins?|c[o0][i1l]ns?|corns?|gold)\b")
                coinVal := _ExtractCoinsFromText(cText, true, detectedLevel, detectedNextExp, expVal)
                if (coinVal == 0) {
                    cText := OcrScreenRegion(calibratedCoinX, calibratedCoinY, calibratedCoinW, calibratedCoinH, 4, true, "i)(?:\+\s*)?\d[\d,]*[ \t]*(?:coins?|c[o0][i1l]ns?|corns?|gold)\b")
                    coinVal := _ExtractCoinsFromText(cText, true, detectedLevel, detectedNextExp, expVal)
                }
                if (coinVal > 0)
                    coinFound := true
            }
        }

        gemFound := false
        if (isGemsEligible) {
            gemCard := AdvancedImageSearch(GemImg, w * 0.17, h * 0.35, w * 0.38, h * 0.42)
            if (gemCard.status = "success" && gemCard.score >= 0.55 && gemCard.y >= cardsStartClientY) {
                gemFound := true
                gText := OcrRewardCard(winClientX, winClientY, w, h, gemCard.x, gemCard.y, 4, "i)\d[\d,]*\s*(?:gems?|gern[s5]?)")
                if (gText != "") {
                    if (RegExMatch(gText, "i)(?:\+\s*)?(\d[\d,]*)\s*(?:gems?|gern[s5]?)\b", &mGNum)) {
                        val := Integer(StrReplace(mGNum[1], ",", ""))
                        if (val > 0 && val <= 500 && val != expVal)
                            gemVal := val
                    }
                }
            }
        }

        expFound := (topBarExpVal > 0)
        if (expVal == 0) {
            xpCard := AdvancedImageSearch(XpImg, w * 0.17, h * 0.35, w * 0.38, h * 0.42)
            if (xpCard.status = "success" && xpCard.score >= 0.60 && xpCard.y >= cardsStartClientY) {
                expFound := true
                xText := OcrRewardCard(winClientX, winClientY, w, h, xpCard.x, xpCard.y, 2.5, "\d")
                if (xText != "" && !RegExMatch(xText, "i)\b(?:lvl|level|till)\b")) {
                    if (RegExMatch(xText, "i)(?:\+\s*)?(\d[\d,]*)[ \t]*(?:exp|xp)\b", &mXNum)) {
                        val := Integer(StrReplace(mXNum[1], ",", ""))
                        if (val >= 50 && val <= 2500) {
                            allExpVals.Push(val)
                            expVal := val
                        }
                    }
                }
            }
        }

        cardsPanelX := winClientX + Round(w * 0.17)
        cardsPanelY := winClientY + Round(h * 0.50)
        cardsPanelW := Round(w * 0.36)
        cardsPanelH := Round(h * 0.28)

        ocrCards := ""
        pBitmapCards := Gdip_BitmapFromScreen(cardsPanelX . "|" . cardsPanelY . "|" . cardsPanelW . "|" . cardsPanelH)
        if (pBitmapCards > 0) {
            pCardsResized := 0, G1 := 0
            try {
                scaleW := Round(cardsPanelW * 2.5), scaleH := Round(cardsPanelH * 2.5)
                pCardsResized := Gdip_CreateBitmap(scaleW, scaleH)
                if (pCardsResized) {
                    G1 := Gdip_GraphicsFromImage(pCardsResized)
                    if (G1) {
                        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", G1, "Int", 7)
                        Gdip_DrawImage(G1, pBitmapCards, 0, 0, scaleW, scaleH, 0, 0, cardsPanelW, cardsPanelH)
                        try ocrCards := OCR.FromBitmap(pCardsResized, {lang:GetOcrLangCode()}).Text
                        needCoinsBin := (isCoinsEligible && coinVal == 0 && !RegExMatch(ocrCards, "i)(?:\+\s*)?\d[\d,]*[ \t]*(?:coins?|c[o0][i1l]ns?|corns?|gold)\b"))
                        needGemsBin := (isGemsEligible && gemVal == 0 && !RegExMatch(ocrCards, "i)\d[\d,]*[ \t]*(?:gems?|gern[s5]?)\b"))
                        if (needCoinsBin || needGemsBin) {
                            BinarizeTargetBitmap(pCardsResized)
                            try ocrCards .= "`n" OCR.FromBitmap(pCardsResized, {lang:GetOcrLangCode()}).Text
                        }
                    }
                }
            } finally {
                if (G1)
                    try Gdip_DeleteGraphics(G1)
                if (pCardsResized)
                    try Gdip_DisposeImage(pCardsResized)
                try Gdip_DisposeImage(pBitmapCards)
            }
        }

        if (isCoinsEligible && coinVal == 0 && (coinFound || matchResult = "Triumph")) {
            val := _ExtractCoinsFromText(ocrCards, true, detectedLevel, detectedNextExp, expVal)
            if (val > 0) {
                coinVal := val
                coinFound := true
            }
        }

        if (gemVal == 0 && isGemsEligible) {
            pos := 1
            while RegExMatch(ocrCards, "i)(?:(?:\+\s*)?(\d[\d,]*)[ \t]*(?:gems?|gern[s5]?)\b|(?:gems?|gern[s5]?)[ \t]*[:=]?[ \t]*(?:\+\s*)?(\d[\d,]*))", &gemsMatch, pos) {
                valStr := gemsMatch[1] != "" ? gemsMatch[1] : gemsMatch[2]
                val := Integer(StrReplace(valStr, ",", ""))
                if (val > 0 && val <= 500 && val != expVal && val != detectedLevel && val != detectedNextExp) {
                    gemVal := val
                    gemFound := true
                    break
                }
                pos := gemsMatch.Pos + StrLen(gemsMatch[0])
            }
        }

        if (expVal == 0 && (expFound || matchResult = "Triumph")) {
            pos := 1
            while RegExMatch(ocrCards, "i)(?:([a-zA-Z.]+)\s+)?(?:\+\s*)?(\d[\d,]*)[ \t]*(?:exp|xp)\b", &expMatch, pos) {
                prefix := StrLower(expMatch[1])
                if (prefix = "till" || prefix = "level" || prefix = "lvl" || prefix = "lv" || prefix = "lv.") {
                    pos := expMatch.Pos + StrLen(expMatch[0])
                    continue
                }
                val := Integer(StrReplace(expMatch[2], ",", ""))
                if (val >= 50 && val <= 2500)
                    allExpVals.Push(val)
                pos := expMatch.Pos + StrLen(expMatch[0])
            }

            if (allExpVals.Length > 0) {
                maxV := 0
                for v in allExpVals {
                    if (v > maxV)
                        maxV := v
                }
                expVal := maxV
                expFound := true
            }
        }

        ocrCoinVal := coinVal
        ocrGemVal := gemVal
        ocrExpVal := expVal

        ocrDetectedMap := _ExtractMapNameFromOcr(ocrInfo)
        _FlagMapMismatchIfNeeded(ocrDetectedMap)
        mapName := ocrDetectedMap

        if (mapName == "Unknown") {
            mapName := IniRead(StateFile, "State", "Map", "Unknown")
        }

        if (mapName == "Unknown") {
            currentStrat := IniRead(StateFile, "State", "Strategy", "")
            if (currentStrat != "" && currentStrat != "0") {
                SplitPath(currentStrat, &stratFileName)
                cleanStrat := StrLower(RegExReplace(stratFileName, "[\s\r\n\-_:]+", ""))
                for currentMap in _GetSortedMapList() {
                    cleanMap := StrLower(RegExReplace(currentMap, "[\s\r\n\-_:]+", ""))
                    if InStr(cleanStrat, cleanMap) {
                        mapName := currentMap
                        break
                    }
                }
            }
        }

        if (!isCoinsEligible || !coinFound) {
            coinVal := 0
            coinFound := false
        }

        if (!isGemsEligible || !gemFound) {
            gemVal := 0
        }

        if (!expFound) {
            expVal := 0
        }

        if (matchResult = "Loss" && !isHardcore && !isVoidcore)
            gemVal := 0

        if (expVal > 2500)
            expVal := 0

        lastTriumphCoins := ReadIniIntSafe(StateFile, "LastRewards", "LastTriumphCoins", 0)
        lastTriumphGems  := ReadIniIntSafe(StateFile, "LastRewards", "LastTriumphGems", 0)

        if (matchResult = "Triumph") {
            if (isCoinsEligible) {
                if (coinVal > 0 && (coinVal < 100 || (detectedLevel > 0 && coinVal == detectedLevel) || (detectedNextExp > 0 && coinVal == detectedNextExp)))
                    coinVal := 0

                if (coinVal == 0) {
                    if (lastTriumphCoins >= 100) {
                        coinVal := lastTriumphCoins
                    } else {
                        priorCoins := ReadIniIntSafe(StateFile, "State", "Coins", 0)
                        priorWins  := ReadIniIntSafe(StateFile, "State", "TotalTriumphs", 0)
                        priorLoss  := ReadIniIntSafe(StateFile, "State", "TotalLosses", 0)
                        if (priorLoss == 0 && priorWins > 0 && priorCoins >= 100) {
                            estCoins := Round(priorCoins / priorWins)
                            if (estCoins >= 100)
                                coinVal := estCoins
                        }
                    }
                }
                if (coinVal >= 100) {
                    try IniWrite(coinVal, StateFile, "LastRewards", "LastTriumphCoins")
                }
            }

            if (gemFound && isGemsEligible) {
                if ((gemVal == 0 || gemVal > 500) && lastTriumphGems > 0 && (isHardcore || isVoidcore)) {
                    gemVal := lastTriumphGems
                } else if (gemVal > 0 && gemVal <= 500) {
                    try IniWrite(gemVal, StateFile, "LastRewards", "LastTriumphGems")
                }
            }
        }

        try {
            logsDir := A_AppData "\Ultimate_Macro\Logs"
            if !DirExist(logsDir)
                DirCreate(logsDir)
            modeLabel := isVoidcore ? "Voidcore" : (isHardcore ? "Hardcore" : "Survival")
            logEntry := FormatTime(, "yyyy-MM-dd HH:mm:ss") " [" matchResult "] Mode: " modeLabel " | Map: " mapName "`n"
            logEntry .= "  OCR: coins=" ocrCoinVal ", gems=" ocrGemVal ", exp=" ocrExpVal " (candidates: "
            for idx, cv in allExpVals
                logEntry .= (idx > 1 ? ", " : "") cv
            logEntry .= "), Level=" detectedLevel ", NextEXP=" detectedNextExp "`n"
            logEntry .= "  Final Result: +" expVal " EXP, +" coinVal " Coins, +" gemVal " Gems`n"
            logEntry .= "------------------------------------------------------------`n"
            FileAppend(logEntry, logsDir "\reward_debug.log", "UTF-8")
        }

        if ((timeCompleted = "N/A" || timeCompleted = "Failed" || timeInSeconds == 0) && RegExMatch(ocrInfo, "i)Time\s*Completed\s*[:;]?\s*([0-9hm\s]+s|[0-9]+m|[0-9]+s)", &tcMatch)) {
            timeCompleted := RegExReplace(Trim(tcMatch[1]), "\s+", " ")
            tcSec := 0
            if RegExMatch(timeCompleted, "(\d+)\s*h", &hM)
                tcSec += Integer(hM[1]) * 3600
            if RegExMatch(timeCompleted, "(\d+)\s*m", &mM)
                tcSec += Integer(mM[1]) * 60
            if RegExMatch(timeCompleted, "(\d+)\s*s", &sM)
                tcSec += Integer(sM[1])
            if (tcSec > 0 && timeInSeconds == 0)
                timeInSeconds := tcSec
        }
    } else {
        try VerifyEndGameMapMismatch(winClientX, winClientY, w, h, true)
    }

    totalTriumphs := ReadIniIntSafe(StateFile, "State", "TotalTriumphs", 0)
    totalLosses := ReadIniIntSafe(StateFile, "State", "TotalLosses", 0)
    lossStreak := ReadIniIntSafe(StateFile, "State", "LossStreak", 0)

    if (matchResult = "Triumph") {
        totalTriumphs += 1
        lossStreak := 0
        IniWrite(totalTriumphs, StateFile, "State", "TotalTriumphs")
        IniWrite(0, StateFile, "State", "LossStreak")
    } else if (matchResult = "Loss") {
        totalLosses += 1
        lossStreak += 1
        IniWrite(totalLosses, StateFile, "State", "TotalLosses")
        IniWrite(lossStreak, StateFile, "State", "LossStreak")
    }
    
    savedCoins := ReadIniIntSafe(StateFile, "State", "Coins", 0)
    savedGems := ReadIniIntSafe(StateFile, "State", "Gems", 0)
    savedExp := ReadIniIntSafe(StateFile, "State", "EXP", 0)
    savedTime := ReadIniIntSafe(StateFile, "State", "TotalTimeSeconds", 0)
    
    totalCoins := savedCoins + coinVal
    totalGems := savedGems + gemVal
    totalExp := savedExp + expVal
    totalTime := savedTime + timeInSeconds
    
    IniWrite(totalCoins, StateFile, "State", "Coins")
    IniWrite(totalGems, StateFile, "State", "Gems")
    IniWrite(totalExp, StateFile, "State", "EXP")
    IniWrite(totalTime, StateFile, "State", "TotalTimeSeconds")

    autorunStart := ReadIniIntSafe(StateFile, "State", "StartTime", 0)
    coinsPerHour := 0, gemsPerHour := 0, expPerHour := 0
    elapsedHours := 0

    if (autorunStart > 0) {
        elapsedMs := A_TickCount - autorunStart
        if (elapsedMs > 0 && elapsedMs < 2592000000) {
            elapsedHours := elapsedMs / 3600000
        }
    }

    if (elapsedHours <= 0.001 && totalTime > 60) {
        elapsedHours := totalTime / 3600
    }

    if (elapsedHours > 0.001) {
        coinsPerHour := Round(totalCoins / elapsedHours)
        gemsPerHour := Round(totalGems / elapsedHours)
        expPerHour := Round(totalExp / elapsedHours)
    }
    
    totalMatches := totalTriumphs + totalLosses
    winrate := (totalMatches > 0) ? Round((totalTriumphs / totalMatches) * 100) : 0
    rawRatio := (totalLosses > 0) ? (totalTriumphs / totalLosses) : totalTriumphs
    roundedRatio := Round(rawRatio, 2)
    wlRatioStr := (Mod(roundedRatio, 1) == 0) ? String(Integer(roundedRatio)) : Format("{:0.2f}", roundedRatio)

    avgTimeStr := "0s"
    if (totalMatches > 0 && totalTime > 0) {
        avgSeconds := Round(totalTime / totalMatches)
        avgMinutes := Floor(avgSeconds / 60)
        avgRemSeconds := Mod(avgSeconds, 60)
        avgTimeStr := (avgMinutes > 0) ? avgMinutes "m " avgRemSeconds "s" : avgRemSeconds "s"
    }

    description := ""
    color := (matchResult = "Triumph") ? 3066993 : 16724526

    if (matchResult = "Triumph") {
        description := "### :trophy: TRIUMPH!"
    } else {
        description := "### :skull: YOU LOST!"
    }

    if (SendCurrenciesEnabled = "1") {
        description .= "`n"
        description .= "Map: **" mapName "**  Time Completed: **" timeCompleted "**`n"
        description .= "+" expVal " EXP (+" totalExp ")`n"
        description .= "+" coinVal " Coins (+" totalCoins ")  +" gemVal " Gems (+" totalGems ")`n"
        description .= "-# Total Matches: " totalMatches ", wins: " totalTriumphs ", losses: " totalLosses ", W/R: " winrate "%, W/L ratio: " wlRatioStr ", " coinsPerHour " coins/h, " gemsPerHour " gems/h, " expPerHour " exp/h, avg. time: " avgTimeStr
    }

    mention := ""
    if (matchResult = "Triumph" && PingOnWin = 1) {
        mention := GetDiscordMention(WebhookUserID)
    } else if (matchResult = "Loss" && (PingOnLoss = 1 || (PingOnLossStreak = 1 && lossStreak >= LossStreakThreshold))) {
        mention := GetDiscordMention(WebhookUserID)
        if (PingOnLossStreak = 1 && lossStreak >= LossStreakThreshold)
            description .= "`n-# Loss Streak: " lossStreak
    }

    if (WebhookEnabled && Trim(targetWebhook) != "") {
        wantShot := (WebhookTriumphScreenshots != "0" && WebhookTriumphScreenshots != 0)
        pBitmap := wantShot ? CaptureRobloxOrPrimaryBitmap() : 0
        try {
            SendScreenshot(pBitmap, description, color, WebhookTriumphScreenshots, mention, targetWebhook)
        } finally {
            if (pBitmap > 0)
                try Gdip_DisposeImage(pBitmap)
        }
    }
}

_GetSortedMapList() {
    static sorted := 0
    if (IsObject(sorted))
        return sorted

    mapList := [
        "Abandoned City", "Area 52", "Autumn Falling",
        "Badlands II", "Black Spot Exchange", "Candy Valley", "Cataclysm", "Chess Board",
        "Construction Crazy", "Coral Deep", "Crossroads", "Crystal Cave",
        "Cyber City", "Dead Ahead", "Derelict Outpost", "Deserted Village", "Dusty Bridges",
        "Enchanted Forest", "Farm Lands", "Forest Camp", "Forgotten Docks", "Four Seasons",
        "Fungi Island", "Grass Isle", "Simplicity", "Happy Home of Robloxia", "Harbor", "Honey Valley",
        "Hot Spot", "Iceville", "Infernal Abyss", "Lay By", "Lighthouse", "Marshlands", "Mason Arch", "Medieval Times", "Meltdown",
        "Midnight Issue", "Moon Base", "Musaceae Kingdom", "Necropolis", "Nether", "Night Station",
        "Northern Lights", "Outskirts Commune", "Pier Pressure", "Pizza Party", "Polluted Wasteland II",
        "Portland", "Retro Crossroads", "Retro Lighthouse", "Retro Rocket Arena", "Retro Stained Temple",
        "Retro The Heights", "Retro Zone", "Rocket Arena", "Ruby Escort", "Sacred Mountains",
        "Sky Islands", "Space City", "Spring Fever", "Stained Temple", "Sugar Rush",
        "The Heavens", "The Heights", "Toyboard", "Tropical Industries", "Tropical Isles", "U-Turn",
        "Unknown Garden", "Winter Abyss", "Winter Bridges", "Winter Stronghold", "Wrecked Battlefield",
        "Wrecked Battlefield II", "Wretched Front"
    ]

    sorted := []
    for m in mapList {
        inserted := false
        for i, existing in sorted {
            if (StrLen(m) > StrLen(existing)) {
                sorted.InsertAt(i, m)
                inserted := true
                break
            }
        }
        if (!inserted)
            sorted.Push(m)
    }
    return sorted
}

_ReadEndGameInfoOcr(winClientX, winClientY, w, h) {
    infoX := winClientX + Round(w * 0.50)
    infoY := winClientY + Round(h * 0.18)
    InfoW := Round(w * 0.35)
    InfoH := Round(h * 0.54)

    ocrInfo := ""
    pBitmapInfo := Gdip_BitmapFromScreen(infoX . "|" . infoY . "|" . InfoW . "|" . InfoH)
    if (pBitmapInfo > 0) {
        pBitmapInfoResized := 0, G2 := 0
        try {
            scaleIW := Round(InfoW * 1.5), scaleIH := Round(InfoH * 1.5)
            pBitmapInfoResized := Gdip_CreateBitmap(scaleIW, scaleIH)
            if (pBitmapInfoResized) {
                G2 := Gdip_GraphicsFromImage(pBitmapInfoResized)
                if (G2) {
                    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", G2, "Int", 7)
                    Gdip_DrawImage(G2, pBitmapInfo, 0, 0, scaleIW, scaleIH, 0, 0, InfoW, InfoH)
                    try ocrInfo := OCR.FromBitmap(pBitmapInfoResized, {lang:GetOcrLangCode()}).Text
                    if (!RegExMatch(ocrInfo, "i)h[aou]rd\s*c[o0]r|vo[i1l]d|frost|event|fallen|molten|casual|intermediate|easy")
                        || _ExtractMapNameFromOcr(ocrInfo) == "Unknown") {
                        BinarizeTargetBitmap(pBitmapInfoResized)
                        try ocrInfo .= "`n" OCR.FromBitmap(pBitmapInfoResized, {lang:GetOcrLangCode()}).Text
                    }
                }
            }
        } finally {
            if (G2)
                try Gdip_DeleteGraphics(G2)
            if (pBitmapInfoResized)
                try Gdip_DisposeImage(pBitmapInfoResized)
            try Gdip_DisposeImage(pBitmapInfo)
        }
    }
    return ocrInfo
}

_ExtractMapNameFromOcr(ocrInfo) {
    if (ocrInfo = "")
        return "Unknown"
    sortedMaps := _GetSortedMapList()
    for currentMap in sortedMaps {
        if InStr(ocrInfo, currentMap)
            return currentMap
    }
    cleanOcrInfo := StrLower(RegExReplace(ocrInfo, "[\s\r\n\-_:]+", ""))
    for currentMap in sortedMaps {
        cleanMap := StrLower(RegExReplace(currentMap, "[\s\r\n\-_:]+", ""))
        if InStr(cleanOcrInfo, cleanMap)
            return currentMap
    }
    return "Unknown"
}

_FlagMapMismatchIfNeeded(ocrDetectedMap) {
    global StateFile
    expectedMap := Trim(IniRead(StateFile, "State", "Map", ""))
    if (expectedMap == "" || ocrDetectedMap == "" || ocrDetectedMap == "Unknown") {
        try IniDelete(StateFile, "State", "ForceRobloxRestart")
        try IniDelete(StateFile, "State", "DetectedMismatchMap")
        return false
    }
    cleanDetected := StrLower(RegExReplace(ocrDetectedMap, "[\s\r\n\-_:]+", ""))
    cleanExpected := StrLower(RegExReplace(expectedMap, "[\s\r\n\-_:]+", ""))
    if (cleanDetected != cleanExpected) {
        try IniWrite(1, StateFile, "State", "ForceRobloxRestart")
        try IniWrite(ocrDetectedMap, StateFile, "State", "DetectedMismatchMap")
        return true
    }
    try IniDelete(StateFile, "State", "ForceRobloxRestart")
    try IniDelete(StateFile, "State", "DetectedMismatchMap")
    return false
}

VerifyEndGameMapMismatch(winClientX := 0, winClientY := 0, w := 0, h := 0, skipWait := false) {
    global StateFile
    if (Trim(IniRead(StateFile, "State", "Map", "")) == "")
        return false
    if (!skipWait)
        Sleep(1200)
    if (w <= 0 || h <= 0) {
        robloxHwnd := GetRobloxHWND()
        if (!robloxHwnd)
            return false
        try WinGetClientPos(&winClientX, &winClientY, &w, &h, "ahk_id " robloxHwnd)
        if (w <= 0 || h <= 0)
            return false
    }
    ocrInfo := _ReadEndGameInfoOcr(winClientX, winClientY, w, h)
    return _FlagMapMismatchIfNeeded(_ExtractMapNameFromOcr(ocrInfo))
}

_StripNonCoinOcrLines(rawText) {
    out := ""
    for line in StrSplit(rawText, "`n", "`r") {
        t := Trim(line)
        if (t = "" || RegExMatch(t, "i)\b(?:exp|xp|lv|lvl|level|till|cp)\b"))
            continue
        out .= (out = "" ? "" : "`n") t
    }
    return out
}

_ExtractCoinsFromText(rawText, requireLabel := false, detectedLevel := 0, detectedNextExp := 0, expVal := 0) {
    cleanText := RegExReplace(_StripNonCoinOcrLines(rawText), "(\d+)'", "$19")
    if (cleanText = "")
        return 0

    pos := 1
    while RegExMatch(cleanText, "i)(?:(?:\+\s*)?(\d[\d,]*)[ \t]*(?:coins?|c[o0][i1l]ns?|corns?|gold)\b|(?:coins?|c[o0][i1l]ns?|corns?|gold)[ \t]*[:=]?[ \t]*(?:\+\s*)?(\d[\d,]*))", &mNum, pos) {
        valStr := (mNum[1] != "") ? mNum[1] : mNum[2]
        val := Integer(StrReplace(valStr, ",", ""))
        if (val > 0 && (detectedLevel <= 0 || val != detectedLevel) && (detectedNextExp <= 0 || val != detectedNextExp))
            return val
        pos := mNum.Pos + StrLen(mNum[0])
    }

    if (!requireLabel) {
        if (RegExMatch(cleanText, "i)(\d{2,4})B\b", &mB)) {
            val := Integer(mB[1] "79")
            if (val > 0 && (detectedLevel <= 0 || val != detectedLevel) && (detectedNextExp <= 0 || val != detectedNextExp) && (expVal <= 0 || val != expVal))
                return val
        }
        pos := 1
        while RegExMatch(cleanText, "(\d{1,3}(?:,\d{3})+|\d{3,5})", &mAnyNum, pos) {
            val := Integer(StrReplace(mAnyNum[1], ",", ""))
            if (val >= 100 && (detectedLevel <= 0 || val != detectedLevel) && (detectedNextExp <= 0 || val != detectedNextExp) && (expVal <= 0 || val != expVal))
                return val
            pos := mAnyNum.Pos + StrLen(mAnyNum[0])
        }
    }
    return 0
}

OcrRewardCard(winClientX, winClientY, w, h, clientX, clientY, scale := 3, skipBinPattern := "\d") {
    boxX := Max(winClientX, winClientX + clientX - sX(46))
    boxY := Max(winClientY, winClientY + clientY - sY(25))
    boxW := Min(winClientX + w - boxX, sX(94))
    boxH := Min(winClientY + h - boxY, sY(105))
    return OcrScreenRegion(boxX, boxY, boxW, boxH, scale, true, skipBinPattern)
}

OcrScreenRegion(x, y, w, h, scale := 2, binarizeFallback := true, skipBinPattern := "\d") {
    if (w <= 0 || h <= 0)
        return ""
    txt := ""
    pBmp := Gdip_BitmapFromScreen(x . "|" . y . "|" . w . "|" . h)
    if (!pBmp || pBmp <= 0)
        return ""
    pResized := 0, G := 0
    try {
        sw := Round(w * scale), sh := Round(h * scale)
        pResized := Gdip_CreateBitmap(sw, sh)
        if (pResized) {
            G := Gdip_GraphicsFromImage(pResized)
            if (G) {
                DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", G, "Int", 7)
                Gdip_DrawImage(G, pBmp, 0, 0, sw, sh, 0, 0, w, h)
                try txt := OCR.FromBitmap(pResized, {lang:GetOcrLangCode()}).Text
                if (binarizeFallback && (skipBinPattern = "" || !RegExMatch(txt, skipBinPattern))) {
                    BinarizeTargetBitmap(pResized)
                    try txt .= "`n" OCR.FromBitmap(pResized, {lang:GetOcrLangCode()}).Text
                }
            }
        }
    } finally {
        if (G)
            try Gdip_DeleteGraphics(G)
        if (pResized)
            try Gdip_DisposeImage(pResized)
        try Gdip_DisposeImage(pBmp)
    }
    return txt
}

BinarizeTargetBitmap(pBitmap) {
    Gdip_GetImageDimensions(pBitmap, &w, &h)
    Rect := Buffer(16, 0)
    NumPut("int", 0, Rect, 0), NumPut("int", 0, Rect, 4)
    NumPut("int", w, Rect, 8), NumPut("int", h, Rect, 12)
    
    BitmapData := Buffer(A_PtrSize = 8 ? 32 : 24, 0)
    if DllCall("gdiplus\GdipBitmapLockBits", "Ptr", pBitmap, "Ptr", Rect, "UInt", 3, "Int", 0x26200A, "Ptr", BitmapData)
        return
        
    Scan0 := NumGet(BitmapData, A_PtrSize = 8 ? 16 : 12, "Ptr")
    Stride := NumGet(BitmapData, 8, "Int")
    
    rowPtr := Scan0
    Loop h {
        pxPtr := rowPtr
        Loop w {
            argb := NumGet(pxPtr, 0, "UInt")
            b := argb & 0xFF
            g := (argb >> 8) & 0xFF
            r := (argb >> 16) & 0xFF
            alpha := argb & 0xFF000000
            if ((r + g + b) > 525 || (r > 150 && g > 120 && b < 120) || (r > 120 && b > 130 && g < 130) || (g > 140 && b > 150)) {
                NumPut("UInt", alpha | 0x00FFFFFF, pxPtr, 0)
            } else {
                NumPut("UInt", alpha, pxPtr, 0)
            }
            pxPtr += 4
        }
        rowPtr += Stride
    }
    DllCall("gdiplus\GdipBitmapUnlockBits", "Ptr", pBitmap, "Ptr", BitmapData)
}

CaptureRobloxOrPrimaryBitmap() {
    hwnd := WinExist("Roblox ahk_exe RobloxPlayerBeta.exe")
    if (!hwnd)
        hwnd := WinExist("Roblox ahk_exe ApplicationFrameHost.exe")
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

TakeRandomScreenshot() {
    global WebhookEnabled, WebhookLink
    static busy := false
    if (busy || !WebhookEnabled || Trim(WebhookLink) = "")
        return
    busy := true
    try {
        pBitmap := CaptureRobloxOrPrimaryBitmap()
        if (pBitmap > 0) {
            try {
                SendScreenshot(pBitmap, "Automatic screenshot", 3447003)
            } finally {
                Gdip_DisposeImage(pBitmap)
            }
        }
    } finally {
        busy := false
    }
    
    screenshotDelay := Random(180000, 360000)
    SetTimer(TakeRandomScreenshot, screenshotDelay)
}

SendScreenshot(pBitmap := 0, description := "", color := 12434877, screenshot := WebhookScreenshots, mention := "", webhookUrlOverride := "") {
    global WebhookLink
    targetWebhook := Trim((webhookUrlOverride != "") ? webhookUrlOverride : WebhookLink)
    if (targetWebhook = "")
        return

    escapedDescription := StrReplace(description, "\", "\\")
    escapedDescription := StrReplace(escapedDescription, '"', '\"')
    escapedDescription := StrReplace(escapedDescription, "`r", "")
    escapedDescription := StrReplace(escapedDescription, "`t", "\t")
    escapedDescription := StrReplace(escapedDescription, "`n", "\n")

    fields := []
    internalBitmap := 0

    contentPrefix := (mention != "") ? '"content": "' mention '", ' : ''

    if (screenshot == "0" || screenshot == 0) {
        payload_json := '{' contentPrefix '"embeds": [{"description": "' escapedDescription '", "color": ' color '}]}'
        fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
    } 
    else {
        if (!pBitmap || pBitmap <= 0) {
            pBitmap := CaptureRobloxOrPrimaryBitmap()
            internalBitmap := (pBitmap > 0) ? pBitmap : 0
        }
        if (pBitmap > 0) {
            payload_json := '{' contentPrefix '"embeds": [{"description": "' escapedDescription '", "color": ' color ', "image": {"url": "attachment://screenshot.jpg"}}]}'
            fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
            fields.Push(Map("name", "files[0]", "filename", "screenshot.jpg", "content-type", "image/jpeg", "pBitmap", pBitmap))
        } else {
            payload_json := '{' contentPrefix '"embeds": [{"description": "' escapedDescription '", "color": ' color '}]}'
            fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
        }
    }
    
    try {
        CreateFormData(&postdata, &contentType, fields)
    } finally {
        if (internalBitmap > 0) {
            try Gdip_DisposeImage(internalBitmap)
        }
    }
    if (!IsSet(postdata) || !IsSet(contentType) || contentType = "")
        return

    postUrl := targetWebhook (InStr(targetWebhook, "?") ? "&" : "?") "wait=true"

    try {
        MaxAttempts := 3
        Loop MaxAttempts {
            try {
                whr := ComObject("WinHttp.WinHttpRequest.5.1")
                whr.Open("POST", postUrl, false)
                whr.SetRequestHeader("Content-Type", contentType)
                whr.SetTimeouts(10000, 10000, 10000, 10000)
                whr.Send(postdata)

                if (whr.Status >= 200 && whr.Status < 300)
                    break
                if (whr.Status >= 400 && whr.Status < 500 && whr.Status != 429)
                    break
                if (A_Index == MaxAttempts)
                    break

                retryWait := 2500
                if (whr.Status == 429) {
                    retryWait := 5000
                    try {
                        if RegExMatch(whr.ResponseText, '"retry_after"\s*:\s*([\d.]+)', &mWait) {
                            retryWait := Max(1000, Round(Float(mWait[1]) * 1000) + 500)
                        }
                    }
                }
                Sleep(retryWait)
            } catch as err {
                if (A_Index < MaxAttempts)
                    Sleep(2500)
            }
        }
    }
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

CreateFormData(&retData, &contentType, fields) {
    charArray := StrSplit("0123456789abcdefghijklmnopqrstuvwxyz")
    boundary := ""
    Loop 12 {
        boundary .= charArray[Random(1, charArray.Length)]
    }

    hData := DllCall("GlobalAlloc", "UInt", 0x2, "UPtr", 0, "Ptr")
    pStream := 0
    DllCall("ole32\CreateStreamOnHGlobal", "Ptr", hData, "Int", 0, "PtrP", &pStream, "UInt")
    pData := 0

    try {
        for index, field in fields {
            str := "`r`n------------------------------" boundary "`r`n"
            str .= 'Content-Disposition: form-data; name="' field["name"] '"'

            if field.Has("filename")
                str .= '; filename="' field["filename"] '"'

            str .= "`r`n"
            str .= "Content-Type: " field["content-type"] "`r`n`r`n"

            if field.Has("content")
                str .= field["content"] "`r`n"

            length := StrPut(str, "UTF-8") - 1
            utf8 := Buffer(length)
            StrPut(str, utf8, "UTF-8")
            DllCall("shlwapi\IStream_Write", "Ptr", pStream, "Ptr", utf8.Ptr, "UInt", length, "UInt")

            if field.Has("pBitmap") && (field["pBitmap"] > 0) {
                pFileStream := 0
                try {
                    imgExt := InStr(field["content-type"], "jpeg") ? "JPG" : "PNG"
                    pFileStream := Gdip_SaveBitmapToStream(field["pBitmap"], imgExt, 85)
                    if (pFileStream > 0) {
                        DllCall("shlwapi\IStream_Size", "Ptr", pFileStream, "UInt64P", &size := 0, "UInt")
                        DllCall("shlwapi\IStream_Reset", "Ptr", pFileStream, "UInt")
                        DllCall("shlwapi\IStream_Copy", "Ptr", pFileStream, "Ptr", pStream, "UInt", size, "UInt")
                    }
                } finally {
                    if (pFileStream > 0)
                        try ObjRelease(pFileStream)
                }
            }
        }

        str := "`r`n------------------------------" boundary "--`r`n"
        length := StrPut(str, "UTF-8") - 1
        utf8 := Buffer(length)
        StrPut(str, utf8, "UTF-8")
        DllCall("shlwapi\IStream_Write", "Ptr", pStream, "Ptr", utf8.Ptr, "UInt", length, "UInt")

        ObjRelease(pStream)
        pStream := 0

        size := DllCall("GlobalSize", "Ptr", hData, "UPtr")
        pData := DllCall("GlobalLock", "Ptr", hData, "Ptr")
        retData := ComObjArray(0x11, size)
        if (size > 0 && pData) {
            pvData := NumGet(ComObjValue(retData), 8 + A_PtrSize, "Ptr")
            DllCall("RtlMoveMemory", "Ptr", pvData, "Ptr", pData, "UPtr", size)
        }
    } finally {
        if (pStream)
            try ObjRelease(pStream)
        if (pData)
            try DllCall("GlobalUnlock", "Ptr", hData)
        if (hData)
            try DllCall("GlobalFree", "Ptr", hData, "Ptr")
    }

    contentType := "multipart/form-data; boundary=----------------------------" boundary
}

CloseMainProcesses() {
    global MainPID
    if (MainPID) {
        try ProcessClose(MainPID)
        try ProcessWaitClose(MainPID, 0.2)
    }

    needWmi := (MainPID && ProcessExist(MainPID))
    if (!needWmi) {
        prevDetect := A_DetectHiddenWindows, prevTitleMode := A_TitleMatchMode
        DetectHiddenWindows(true), SetTitleMatchMode(2)
        try {
            closedPids := []
            for h in WinGetList("Main.ahk ahk_class AutoHotkey") {
                if (p := WinGetPID("ahk_id " h)) {
                    try ProcessClose(p)
                    closedPids.Push(p)
                }
            }
            for p in closedPids
                try ProcessWaitClose(p, 0.15)
            needWmi := WinExist("Main.ahk ahk_class AutoHotkey") ? true : false
        } finally DetectHiddenWindows(prevDetect), SetTitleMatchMode(prevTitleMode)
    }

    if (needWmi) {
        try {
            wmi := ComObjGet("winmgmts:")
            query := "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name = 'AutoHotkey.exe' OR Name = 'AutoHotkeyU64.exe' OR Name = 'AutoHotkeyU32.exe' OR Name = 'AutoHotkey64.exe' OR Name = 'AutoHotkey32.exe'"
            for process in wmi.ExecQuery(query) {
                try {
                    cmd := process.CommandLine
                    if (cmd && InStr(cmd, "Main.ahk")) {
                        ProcessClose(process.ProcessId)
                    }
                }
            }
        }
    }

    for k in ["w", "a", "s", "d", "o", "sc011", "sc01e", "sc01f", "sc020", "sc012"]
        try SendEvent("{" k " up}")
}

RestartMain() {
    global StateFile
    CloseMainProcesses()
    try IniDelete(StateFile, "State", "LastStepTick")

    Run('"' A_WorkingDir '\submacros\AutoHotkey64.exe" "' A_WorkingDir '\Main.ahk"')

    ExitApp()
}

CleanupGdip(exitReason, exitCode) {
    global pToken
    if (IsSet(pToken) && pToken) {
        try Gdip_Shutdown(pToken)
        pToken := 0
    }
}

AdvancedImageSearch(templ, x, y, w, h, minScale := 0.0, maxScale := 0.0, scaleStep := 0.05) {
    return AdvImageSearch(templ, x, y, w, h, minScale, maxScale, scaleStep)
}
