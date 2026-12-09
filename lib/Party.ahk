PartyMemberList() {
    global PartyMembers
    list := []
    Loop Parse, PartyMembers, "," {
        name := Trim(A_LoopField)
        if (name != "")
            list.Push(name)
    }
    return list
}

PartyValidate() {
    global MultiplayerEnabled, PartyRoomCode
    if (!MultiplayerEnabled)
        return ""
    count := PartyMemberList().Length
    if (count < 1)
        return "Party mode is enabled, but no party members are listed.`n`nOpen the Party tab and enter the other players' usernames, separated by commas."
    if (count > 3)
        return "A party supports at most four players: the host and three members.`n`nRemove some names from Party Members."
    if (StrLen(PartyNet.NormalizeCode(PartyRoomCode)) < 8)
        return "Party mode needs a Room Code so the macros can talk to each other.`n`nOpen the Party tab and press New on the host, then enter the same code on every member."
    return ""
}

; The name this account plays as: the typed username, otherwise the one detected from Roblox.
PartyMyName() {
    global RobloxUsername
    static detected := ""
    if (Trim(RobloxUsername) != "")
        return Trim(RobloxUsername)
    if (detected = "")
        detected := PartyDetectUsername()
    return detected
}

; Reads the username of the account being played. Returns "" when it can't be found.
PartyDetectUsername(&source := "") {
    source := ""
    name := TDSRobloxMemory.ReadLocalPlayerName()
    if (name != "") {
        source := "the running Roblox client"
        return name
    }

    ; Roblox Studio keeps a per-account folder named after the account's user id.
    newest := "", newestTime := ""
    Loop Files, EnvGet("LOCALAPPDATA") "\Roblox\*", "D" {
        if (!RegExMatch(A_LoopFileName, "^[1-9]\d{3,}$"))
            continue
        if (newestTime = "" || A_LoopFileTimeModified > newestTime)
            newest := A_LoopFileName, newestTime := A_LoopFileTimeModified
    }
    if (newest = "")
        return ""
    try {
        http := ComObject("WinHttp.WinHttpRequest.5.1")
        http.SetTimeouts(3000, 3000, 4000, 4000)
        http.Open("GET", "https://users.roblox.com/v1/users/" newest, false)
        http.Send()
        if (http.Status = 200 && RegExMatch(http.ResponseText, '"name"\s*:\s*"(\w{3,20})"', &m)) {
            source := "the Roblox account last used with Roblox Studio"
            return m[1]
        }
    }
    return ""
}

PartyHostName() {
    global HostName
    if (Trim(HostName) != "")
        return Trim(HostName)
    host := PartyNet.FindPeer("Host")
    return IsObject(host) ? host.name : ""
}

PartyStartNet() {
    global MultiplayerEnabled, PlayerRole, PartyRoomCode
    if (!MultiplayerEnabled || PartyNet.Active)
        return
    PartyNet.OnAbort := PartyOnRemoteAbort
    if (PartyNet.Start(PartyRoomCode, PartyMyName(), PlayerRole)) {
        LogToConsole("Party relay started (room " PartyRoomCode ").")
        PartyAnnounce("hello")
    } else {
        LogToConsole("Party relay unavailable: " PartyNet.LastError ". Falling back to on-screen coordination.", true)
    }
}

PartyAnnounce(phase, cycle := 0) {
    if (!PartyNet.Active)
        return
    if (PartyNet.Name = "")
        PartyNet.Name := RegExReplace(PartyMyName(), "\W")
    PartyNet.Announce(phase, cycle)
}

PartyNetLeave(reason) {
    PartyNet.Leave(reason)
}

PartyOnRemoteAbort(name, reason) {
    global LeaveCondition, RunningStrategy
    if (!RunningStrategy)
        return
    if (LeaveCondition = "All") {
        PartyNet.LeftNames[name] := true
        needed := PartyMemberList().Length
        if (PartyNet.LeftNames.Count < needed) {
            LogToConsole(name " left (" PartyNet.LeftNames.Count "/" needed "), waiting for the others.")
            return
        }
    }
    LogToConsole(name " left the party (" reason "). Closing Roblox and reloading the macro...", true)
    PartyNet.SuppressLeave := true
    CloseRoblox()
    SafeReload()
}

; Keeps the party in step at the end of a match: everyone reports in, then the host acts.
PartyEndSync() {
    global MultiplayerEnabled, PlayerRole, RunningStrategy
    if (!MultiplayerEnabled)
        return true
    if (!PartyNet.Active)
        return (PlayerRole != "Host") || _PartySleep(5000)
    PartyNet.Round += 1
    round := PartyNet.Round
    PartyAnnounce("end", round)
    if (PlayerRole = "Host") {
        total := PartyMemberList().Length
        PartyNet.Wait(() => PartyNet.CountReached("Member", "end", round) >= total, 8000, () => !RunningStrategy)
    }
    return RunningStrategy
}

_PartySleep(ms) {
    global RunningStrategy
    return _WaitCancellable(ms, () => !RunningStrategy)
}

_PartyFail(message) {
    global RunningStrategy
    if (!RunningStrategy)
        return false
    LogToConsole(message, true)
    SafeReload()
    return false
}

_PartyType(text) {
    SendInput("{Text}" text)
}

; Sleeps up to ms, returning early once every member reports that they joined the party.
_PartyJoinedSleep(ms, total) {
    global RunningStrategy
    end := A_TickCount + ms
    while (A_TickCount < end) {
        if (!RunningStrategy)
            return false
        if (PartyNet.Active) {
            PartyNet.Poll()
            if (PartyNet.CountReached("Member", "joined") >= total)
                return true
        }
        Sleep(50)
    }
    return true
}

; Sleeps up to ms, returning early once the host reports that the invites were sent.
_PartyInviteSleep(ms) {
    global RunningStrategy
    end := A_TickCount + ms
    while (A_TickCount < end) {
        if (!RunningStrategy)
            return false
        if (PartyNet.Active) {
            PartyNet.Poll()
            if (PartyNet.CountReached("Host", "invited") >= 1)
                return _PartySleep(Min(1000, Max(0, end - A_TickCount)))
        }
        Sleep(50)
    }
    return true
}

_PartyOpenMenu(x, y, timeout) {
    start := A_TickCount
    Loop {
        if (A_TickCount - start > timeout)
            return false
        Click(x + 200, y)
        inner := A_TickCount
        getRobloxPos(, , &w, &h)
        Loop {
            res := AdvancedImageSearch("Resources\close.png", Round(w * 0.25), Round(h * 0.1), Round(w * 0.5), Round(h * 0.4))
            if (res.status = "success" && res.score >= 0.7)
                return true
            if (A_TickCount - inner > 5000)
                break
            if (!_PartySleep(500))
                return false
        }
    }
}

_PartyCloseMenu() {
    getRobloxPos(, , &w, &h)
    res := AdvancedImageSearch("Resources\close.png", Round(w * 0.25), Round(h * 0.1), Round(w * 0.5), Round(h * 0.4))
    if (res.status = "success" && res.score >= 0.7)
        Click(res.x, res.y)
}

_PartyInviteAll(searchBar) {
    for member in PartyMemberList() {
        Click(searchBar.x, searchBar.y)
        if (!_PartySleep(100))
            return false
        _PartyType(member)
        if (!_PartySleep(100))
            return false
        Click(searchBar.x + ScaleX(75), searchBar.y + ScaleY(92))
        if (!_PartySleep(50))
            return false
        LogToConsole("Invited " member ".")
    }
    return true
}

CreateParty(x, y) {
    members := PartyMemberList()
    total := members.Length

    if (!_PartyOpenMenu(x, y, 10000))
        return _PartyFail("Failed to create the party: the macro cannot see the party menu.")
    if (!_PartySleep(150))
        return false

    getRobloxPos(, , &w, &h)
    createBtn := AdvancedImageSearch("Resources\create_party.png", Round(w * 0.25), Round(h * 0.5), Round(w * 0.5), Round(h * 0.5))
    if (!_PartySleep(500))
        return false
    if (createBtn.score <= 0.58)
        return _PartyFail("Failed to create the party: the macro cannot see the Create Party button.")
    Click(createBtn.x, createBtn.y)
    LogToConsole("Created the party.")
    if (!_PartySleep(300))
        return false

    SetTimer(CancelInviteIfAppeared, 7500)
    try {
        searchBar := ""
        Loop 3 {
            res := AdvancedImageSearch("Resources\type_to_search.png", Round(w * 0.25), Round(h * 0.1), Round(w * 0.5), Round(h * 0.3))
            if (res.score > 0.58) {
                searchBar := res
                break
            }
            if (!_PartySleep(1500))
                return false
        }
        if (!IsObject(searchBar))
            return _PartyFail("Failed to create the party: the macro cannot see the player search bar.")
        if (PartyNet.Active) {
            LogToConsole("Waiting for " total " member(s) to reach the lobby...")
            PartyAnnounce("lobby")
            if (!PartyNet.Wait(() => PartyNet.CountReached("Member", "lobby") >= total, 180000, () => !RunningStrategy)) {
                if (!RunningStrategy)
                    return false
                LogToConsole("Not every member reported in, inviting anyway.", true)
            }
        }
        if (!_PartyInviteAll(searchBar))
            return false
        PartyAnnounce("invited")
        if (!_PartySleep(300))
            return false

        joined := 0
        scanY := Round(h * 0.1)
        waitStart := A_TickCount
        Loop {
            xBtn := AdvancedImageSearch("Resources\x.png", Round(w * 0.25), scanY, Round(w * 0.25), Round(h * 0.75) - scanY)
            if (xBtn.score > 0.7) {
                joined++
                scanY := xBtn.y + xBtn.h / 2
            }
            netJoined := PartyNet.Active ? PartyNet.CountReached("Member", "joined") : 0
            LogToConsole("Waiting for " total " players... (" Max(joined, netJoined) "/" total ")")
            if (joined >= total || netJoined >= total) {
                LogToConsole("All players have joined: " Join(members) ".")
                break
            }
            if (A_TickCount - waitStart > 30000) {
                scanY := Round(h * 0.1)
                joined := 0
                if (!_PartyInviteAll(searchBar))
                    return false
                PartyAnnounce("invited")
                waitStart := A_TickCount
            }
            if (!_PartyJoinedSleep(5000, total))
                return false
        }
    } finally {
        SetTimer(CancelInviteIfAppeared, 0)
    }

    _PartyCloseMenu()
    return _PartySleep(200)
}

CancelInviteIfAppeared(*) {
    getRobloxPos(, , &w, &h)
    cancelBtn := AdvancedImageSearch("Resources/cancel_invite.png", Round(w * 0.2), Round(h * 0.2), Round(w * 0.6), Round(h * 0.65))
    if (cancelBtn.status = "success" && cancelBtn.score >= 0.65)
        Click(cancelBtn.x, cancelBtn.y)
}

AcceptInvite(x, y) {
    PartyAnnounce("lobby")
    host := PartyHostName()
    if (host = "" && PartyNet.Active) {
        LogToConsole("Waiting for the host to join the party room...")
        PartyNet.Wait(() => PartyHostName() != "", 240000, () => !RunningStrategy)
        host := PartyHostName()
    }
    if (host = "")
        return _PartyFail("Failed to accept the invite: the host's username is unknown. Check the Room Code or enter the host's username.")

    if (!_PartyOpenMenu(x, y, 15000))
        return _PartyFail("Failed to accept the invite: the macro cannot see the party menu.")
    if (!_PartySleep(150))
        return false

    getRobloxPos(, , &w, &h)
    invitesBtn := ""
    Loop 5 {
        res := AdvancedImageSearch("Resources\invites_btn.png", Round(w * 0.25), 0, Round(w * 0.5), Round(h * 0.4))
        if (res.score > 0.58) {
            invitesBtn := res
            break
        }
        if (!_PartySleep(200))
            return false
    }
    if (!IsObject(invitesBtn)) {
        _PartySleep(300)
        return _PartyFail("Failed to accept the invite: the macro cannot see the Invites button.")
    }
    Click(invitesBtn.x, invitesBtn.y)
    searchX := invitesBtn.x - 250
    searchY := invitesBtn.y + 50
    if (!_PartySleep(200))
        return false

    Click(searchX, searchY)
    if (!_PartySleep(100))
        return false
    _PartyType(host)
    if (!_PartySleep(100))
        return false

    start := A_TickCount
    Loop {
        LogToConsole("Waiting for an invite from " host "...")
        acceptBtn := AdvancedImageSearch("Resources\accept_invite.png", Round(w * 0.25), Round(h * 0.1), Round(w * 0.5), Round(h * 0.3))
        if (acceptBtn.score > 0.66) {
            Click(acceptBtn.x, acceptBtn.y)
            if (!ReadMessage(["Error", "Party", "not", "found"])) {
                LogToConsole("Accepted the invitation from " host ".")
                PartyAnnounce("joined")
                break
            }
        }
        if (A_TickCount - start > 180000)
            return _PartyFail("No invite arrived from the host within 3 minutes. Reloading and rejoining...")
        if (!_PartyInviteSleep(5000))
            return false
    }

    _PartyCloseMenu()
    return true
}

checkCondition(*) {
    global LeaveCondition, RunningStrategy
    if (!RunningStrategy)
        return

    count := PartyMemberList().Length
    if (LeaveCondition = "All") {
        img := "(1"
    } else if (count >= 1 && count <= 3) {
        img := "(" (count + 1)
    } else {
        return
    }

    ActivateRoblox()
    getRobloxPos(, , &w, &h)
    half := Round(w * 0.5)
    result := AdvancedImageSearch("Resources/" img ".png", half, 0, w - half, h)
    found := (result.score > 0.8)

    if (LeaveCondition = "All" && found) {
        LogToConsole("Every other player has left. Closing Roblox and reloading the macro...", true)
        CloseRoblox()
        SafeReload()
    } else if (LeaveCondition != "All" && !found) {
        LogToConsole("A party member has left. Closing Roblox and reloading the macro...", true)
        CloseRoblox()
        SafeReload()
    }
}

BuildPartyTab() {
    global MainGui, PartyTabCtrls, PartyEnabledCtrl, PartyNameEdit, PartyDetectBtn, PartyCodeEdit, PartyNewCodeBtn, PartyCopyCodeBtn
    global PartyHostEdit, PartyMembersEdit, PartyRoleCtrl, PartyLeaveCtrl, PartyStatusText, PartyStatusHint
    global HostName, PartyMembers, MultiplayerEnabled, PlayerRole, LeaveCondition, RobloxUsername, PartyRoomCode

    PartyTabCtrls := []
    add := (ctrl) => (PartyTabCtrls.Push(ctrl), ctrl)
    tip := (ctrl, text) => (SendMessage(0x1501, 1, StrPtr(text), ctrl.Hwnd))
    button := (x, y, w, label) => add(MainGui.Add("Text", "x" x " y" y " w" w " h22 +Border 0x200 Center Background1E1E24 Hidden", label))

    add(DarkCard(MainGui, 26, 88, 648, 134, "16161A", "27272A", true))
    MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
    add(MainGui.Add("Text", "x38 y94 w200 h16 Background16161A Hidden", "PARTY SETUP"))
    PartyEnabledCtrl := add(BlueCheckbox(MainGui, 520, 92, 142, "Enable Party Mode", MultiplayerEnabled, true, "s8.5", "16161A"))

    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x38 y119 w100 h18 Background16161A Hidden", "Your Username"))
    add(MainGui.Add("Text", "x38 y145 w100 h18 Background16161A Hidden", "Room Code"))
    add(MainGui.Add("Text", "x38 y171 w100 h18 Background16161A Hidden", "Host Username"))
    add(MainGui.Add("Text", "x38 y197 w100 h18 Background16161A Hidden", "Party Members"))
    MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
    PartyNameEdit := add(MainGui.Add("Edit", "x142 y117 w410 h22 -E0x200 +Border Background0E0E11 Hidden", RobloxUsername))
    PartyCodeEdit := add(MainGui.Add("Edit", "x142 y143 w410 h22 -E0x200 +Border Background0E0E11 Hidden", PartyRoomCode))
    PartyHostEdit := add(MainGui.Add("Edit", "x142 y169 w520 h22 -E0x200 +Border Background0E0E11 Hidden", HostName))
    PartyMembersEdit := add(MainGui.Add("Edit", "x142 y195 w520 h22 -E0x200 +Border Background0E0E11 Hidden", PartyMembers))
    for ctrl in [PartyNameEdit, PartyCodeEdit, PartyHostEdit, PartyMembersEdit]
        SetEditPadding(ctrl, 8)
    tip(PartyNameEdit, "Auto-detected if empty")
    tip(PartyCodeEdit, "Same code on every account")
    tip(PartyHostEdit, "Optional. Taken from the room if empty")
    tip(PartyMembersEdit, "Usernames separated by commas (max 3)")

    MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
    PartyDetectBtn := button(558, 117, 104, "Detect")
    PartyNewCodeBtn := button(558, 143, 50, "New")
    PartyCopyCodeBtn := button(612, 143, 50, "Copy")
    for btn in [PartyDetectBtn, PartyNewCodeBtn, PartyCopyCodeBtn]
        RegisterHover(btn, "1E1E24", "FFFFFF", "2563EB", "FFFFFF", "Norm", "Norm")

    add(DarkCard(MainGui, 26, 228, 648, 56, "16161A", "27272A", true))
    MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
    add(MainGui.Add("Text", "x38 y233 w200 h16 Background16161A Hidden", "ROLE AND BEHAVIOR"))
    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x38 y257 w56 h18 Background16161A Hidden", "You are"))
    PartyRoleCtrl := add(DarkDropDown(MainGui, 98, 255, 96, 22, ["Host", "Member"], PlayerRole = "Member" ? "Member" : "Host", true))
    MainGui.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
    add(MainGui.Add("Text", "x226 y257 w120 h18 Background16161A Hidden", "Return to lobby if"))
    PartyLeaveCtrl := add(DarkDropDown(MainGui, 350, 255, 170, 22, ["Any member leaves", "All members leave"], LeaveCondition = "All" ? "All members leave" : "Any member leaves", true))

    add(DarkCard(MainGui, 26, 290, 648, 52, "16161A", "27272A", true))
    MainGui.SetFont("s8.5 bold c3A86FF", "Segoe UI")
    add(MainGui.Add("Text", "x38 y296 w56 h16 Background16161A Hidden", "STATUS"))
    MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
    PartyStatusText := add(MainGui.Add("Text", "x100 y296 w562 h16 Background16161A Hidden", ""))
    MainGui.SetFont("s8 w400 c71717A", "Segoe UI")
    PartyStatusHint := add(MainGui.Add("Text", "x38 y317 w624 h14 Background16161A Hidden", ""))

    PartyEnabledCtrl.OnEvent("Click", PartySaveSettings)
    PartyRoleCtrl.OnEvent("Change", PartySaveSettings)
    PartyLeaveCtrl.OnEvent("Change", PartySaveSettings)
    for ctrl in [PartyNameEdit, PartyCodeEdit, PartyHostEdit, PartyMembersEdit] {
        ctrl.OnEvent("Change", (*) => SetTimer(PartySaveSettings, -600))
        ctrl.OnEvent("LoseFocus", PartySaveSettings)
    }
    PartyDetectBtn.OnEvent("Click", PartyDetectClick)
    PartyNewCodeBtn.OnEvent("Click", PartyNewCodeClick)
    PartyCopyCodeBtn.OnEvent("Click", PartyCopyCodeClick)

    PartyRefreshStatus()
    SetTimer(PartyRefreshStatus, 1000)
}

PartyDetectClick(*) {
    global PartyNameEdit
    name := PartyDetectUsername(&source)
    if (name = "") {
        ModernMsgBox("Detect Username", "The macro could not find your Roblox username.`n`nJoin Tower Defense Simulator and try again, or type your username into the field.", "OK", "WARNING")
        return
    }
    PartyNameEdit.Value := name
    PartySaveSettings()
    ModernMsgBox("Detect Username", "Detected " name " from " source ".`n`nChange the field if this is not the account you play with.", "OK")
}

PartyNewCodeClick(*) {
    global PartyCodeEdit
    PartyCodeEdit.Value := PartyNet.GenerateCode()
    PartySaveSettings()
}

PartyCopyCodeClick(*) {
    global PartyCodeEdit
    if (Trim(PartyCodeEdit.Value) = "")
        return
    A_Clipboard := Trim(PartyCodeEdit.Value)
    PartyCodeEdit.Focus()
}

PartyRefreshStatus() {
    global PartyStatusText, PartyStatusHint, MultiplayerEnabled, PlayerRole
    static lastText := "", lastHint := ""
    if (!IsSet(PartyStatusText) || !PartyStatusText)
        return

    if (!MultiplayerEnabled) {
        text := "Party mode is off"
        hint := "Turn it on to play with other accounts, each running its own macro."
    } else if (!PartyNet.Active) {
        text := "Ready. The party connects when you press Start."
        hint := PlayerRole = "Host"
            ? "Give the Room Code to your members, and list their usernames under Party Members."
            : "Enter the host's Room Code. The host's username is picked up automatically."
    } else {
        members := PartyNet.Peers.Count
        text := (PartyNet.Connected ? "Connected" : "Connecting to the relay...") "  |  " PartyNet.Name " (" PlayerRole ")  |  " members " other player(s) in the room"
        hint := PartyNet.LastError != "" ? "Relay warning: " PartyNet.LastError : "Messages are signed with your Room Code and relayed over HTTPS."
    }
    if (text != lastText) {
        PartyStatusText.Value := text
        lastText := text
    }
    if (hint != lastHint) {
        PartyStatusHint.Value := hint
        lastHint := hint
    }
}

PartySaveSettings(*) {
    global SettingsFile, HostName, PartyMembers, MultiplayerEnabled, PlayerRole, LeaveCondition, RobloxUsername, PartyRoomCode
    global PartyEnabledCtrl, PartyNameEdit, PartyCodeEdit, PartyHostEdit, PartyMembersEdit, PartyRoleCtrl, PartyLeaveCtrl
    SetTimer(PartySaveSettings, 0)

    RobloxUsername := RegExReplace(Trim(PartyNameEdit.Value), "[^\w]")
    PartyRoomCode := Trim(PartyCodeEdit.Value)
    HostName := Trim(PartyHostEdit.Value)
    names := []
    Loop Parse, PartyMembersEdit.Value, "," {
        name := Trim(A_LoopField)
        if (name != "")
            names.Push(name)
    }
    PartyMembers := Join(names, ",")
    MultiplayerEnabled := PartyEnabledCtrl.Value ? 1 : 0
    PlayerRole := (PartyRoleCtrl.Text = "Member") ? "Member" : "Host"
    LeaveCondition := (PartyLeaveCtrl.Text = "All members leave") ? "All" : "Any"

    try {
        IniWrite(RobloxUsername, SettingsFile, "Multiplayer", "RobloxUsername")
        IniWrite(PartyRoomCode, SettingsFile, "Multiplayer", "RoomCode")
        IniWrite(HostName, SettingsFile, "Multiplayer", "HostName")
        IniWrite(PartyMembers, SettingsFile, "Multiplayer", "PartyMembers")
        IniWrite(MultiplayerEnabled, SettingsFile, "Multiplayer", "MultiplayerEnabled")
        IniWrite(PlayerRole, SettingsFile, "Multiplayer", "PlayerRole")
        IniWrite(LeaveCondition, SettingsFile, "Multiplayer", "LeaveCondition")
    }
}

