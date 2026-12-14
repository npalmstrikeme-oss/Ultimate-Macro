; Roblox usernames only contain letters, digits and underscores, so anything else (@, spaces, display-name text) is dropped.
PartyCleanName(name) {
    return RegExReplace(name, "[^A-Za-z0-9_]")
}

PartyMemberList() {
    global PartyMembers
    list := []
    Loop Parse, PartyMembers, "," {
        name := PartyCleanName(A_LoopField)
        if (name != "")
            list.Push(name)
    }
    return list
}

PartyValidate() {
    global MultiplayerEnabled, PartyRoomCode
    if (!MultiplayerEnabled)
        return ""
    if (PartyMyName() = "")
        return "Party mode needs your Roblox username so the other players can recognize you.`n`nOpen the Party tab and type it into Your Username."
    if (StrLen(PartyNet.NormalizeCode(PartyRoomCode)) < 8)
        return "Party mode needs a Room Code so the macros can talk to each other.`n`nOpen the Party tab and press New on the host, then enter the same code on every member."
    if (PartyMemberList().Length < 1)
        PartyAutoFillMembers()
    count := PartyMemberList().Length
    if (count < 1)
        return "Party mode is enabled, but no party members are listed or connected.`n`nOpen the Party tab: every member must run the macro with Party Mode on and the same Room Code (they appear in the status line), or type their usernames, separated by commas."
    if (count > 3)
        return "A party supports at most four players: the host and three members.`n`nRemove some names from Party Members."
    return ""
}

; Keeps the connection to the room open while Party Mode is on, so the Party tab shows who is there and the members can be filled in from the room.
; Idle presence costs one message when connecting and one per newcomer.
PartyPresenceSync(*) {
    global MultiplayerEnabled, PlayerRole, PartyRoomCode, RunningStrategy
    SetTimer(PartyPresenceSync, 0)
    if (RunningStrategy)
        return
    code := PartyNet.NormalizeCode(PartyRoomCode)
    name := PartyMyName()
    if (!MultiplayerEnabled || StrLen(code) < 8 || name = "") {
        if (PartyNet.Active) {
            PartyNet.Leave("left")
            PartyNet.Stop()
        }
        return
    }
    if (PartyNet.Matches(code, name, PlayerRole))
        return
    if (PartyNet.Active) {
        PartyNet.Leave("left")
        PartyNet.Stop()
    }
    PartyNet.OnAbort := PartyOnRemoteAbort
    if (PartyNet.Start(code, name, PlayerRole))
        PartyAnnounce("hello")
}

PartyPresenceSoon(ms := 800) {
    SetTimer(PartyPresenceSync, -ms)
}

; Fills Party Members from the players seen in the room (plus yourself when you are a member). Returns how many names were set.
PartyAutoFillMembers() {
    global PartyMembers, SettingsFile, PlayerRole, PartyMembersEdit
    PartyPresenceSync()
    if (PartyNet.Active) {
        deadline := A_TickCount + 3000
        while (!PartyNet.Connected && A_TickCount < deadline) {
            PartyNet.Poll()
            Sleep(50)
        }
        PartyNet.Poll()
        deadline := A_TickCount + 1500
        while (PartyNet.Roster().Length = 0 && A_TickCount < deadline) {
            PartyNet.Poll()
            Sleep(50)
        }
    }
    names := []
    seen := Map()
    for peer in PartyNet.Roster() {
        name := PartyCleanName(peer.name)
        if (peer.role = "Member" && name != "" && !seen.Has(StrLower(name))) {
            seen[StrLower(name)] := true
            names.Push(name)
        }
    }
    me := PartyCleanName(PartyMyName())
    if (PlayerRole = "Member" && me != "" && !seen.Has(StrLower(me)))
        names.Push(me)
    if (names.Length = 0)
        return 0
    PartyMembers := Join(names, ",")
    try IniWrite(PartyMembers, SettingsFile, "Multiplayer", "PartyMembers")
    try PartyMembersEdit.Value := PartyMembers
    LogToConsole("Party members taken from the room: " PartyMembers ".")
    return names.Length
}

; One line for the Party tab: who is in the room and how far along they are.
PartyRosterText() {
    parts := []
    for peer in PartyNet.Roster() {
        state := (peer.phase = "") ? "" : ", " peer.phase
        parts.Push(peer.name " (" peer.role state ")")
    }
    return parts.Length ? Join(parts, "   ") : "nobody else yet"
}

; The username typed in the Party tab.
PartyMyName() {
    global RobloxUsername
    return Trim(RobloxUsername)
}

PartyHostName() {
    global HostName
    if (PartyCleanName(HostName) != "")
        return PartyCleanName(HostName)
    host := PartyNet.FindPeer("Host")
    return IsObject(host) ? host.name : ""
}

PartyStartNet() {
    global MultiplayerEnabled, PlayerRole, PartyRoomCode
    if (!MultiplayerEnabled)
        return
    PartyNet.OnAbort := PartyOnRemoteAbort
    if (PartyNet.Matches(PartyRoomCode, PartyMyName(), PlayerRole)) {
        ; The connection from the Party tab is reused; only the state of the earlier run is forgotten.
        PartyNet.ResetRun()
        PartyNet.Poll()
        LogToConsole("Party relay ready (room " PartyRoomCode ", " PartyNet.Roster().Length " other player(s) seen).")
        PartyAnnounce("hello")
        return
    }
    if (PartyNet.Active)
        PartyNet.Stop()
    if (PartyNet.Start(PartyRoomCode, PartyMyName(), PlayerRole)) {
        LogToConsole("Party relay started (room " PartyRoomCode ").")
        PartyAnnounce("hello")
    } else {
        LogToConsole("Party relay unavailable: " PartyNet.LastError ". Falling back to on-screen coordination.", true)
    }
}

PartyAnnounce(phase, cycle := -1) {
    if (!PartyNet.Active)
        return
    if (PartyNet.Name = "")
        PartyNet.Name := RegExReplace(PartyMyName(), "\W")
    ; Phases of the current match use cycle Round+1, so a peer still reporting the previous match's "end" is never counted.
    PartyNet.Announce(phase, cycle < 0 ? PartyNet.Round + 1 : cycle)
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

; Clears the focused Roblox search box, then types one key at a time. A single burst
; (SendInput) drops or garbles characters in Roblox, and leftover text from the previous
; invite would otherwise be appended to the next name.
_PartyType(text) {
    SendEvent("{End}{BackSpace 30}")
    Sleep(80)
    Loop Parse, text {
        SendEvent("{Text}" A_LoopField)
        Sleep(45)
    }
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
        if (!_PartySleep(250))
            return false
        _PartyType(member)
        ; The result list refreshes while typing; clicking early invites whoever matched a partial name.
        if (!_PartySleep(600))
            return false
        Click(searchBar.x + ScaleX(75), searchBar.y + ScaleY(92))
        if (!_PartySleep(150))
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
    if (!_PartySleep(250))
        return false
    _PartyType(host)
    if (!_PartySleep(400))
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
    found := (result.status = "success" && result.score > 0.8)
    if (result.status != "success")
        return

    static misses := 0
    if (LeaveCondition != "All") {
        ; A loading screen or popup can hide the player count, so require several misses in a row.
        misses := found ? 0 : misses + 1
        if (misses < 3)
            return
        misses := 0
    }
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
    global MainGui, PartyTabCtrls, PartyEnabledCtrl, PartyNameEdit, PartyCodeEdit, PartyNewCodeBtn, PartyCopyCodeBtn
    global PartyHostEdit, PartyMembersEdit, PartyFillBtn, PartyRoleCtrl, PartyLeaveCtrl, PartyStatusText, PartyStatusHint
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
    PartyNameEdit := add(MainGui.Add("Edit", "x142 y117 w520 h22 -E0x200 +Border Background0E0E11 Hidden", RobloxUsername))
    PartyCodeEdit := add(MainGui.Add("Edit", "x142 y143 w410 h22 -E0x200 +Border Background0E0E11 Hidden", PartyRoomCode))
    PartyHostEdit := add(MainGui.Add("Edit", "x142 y169 w520 h22 -E0x200 +Border Background0E0E11 Hidden", HostName))
    PartyMembersEdit := add(MainGui.Add("Edit", "x142 y195 w410 h22 -E0x200 +Border Background0E0E11 Hidden", PartyMembers))
    for ctrl in [PartyNameEdit, PartyCodeEdit, PartyHostEdit, PartyMembersEdit]
        SetEditPadding(ctrl, 8)
    tip(PartyNameEdit, "The Roblox account you play with")
    tip(PartyCodeEdit, "Same code on every account")
    tip(PartyHostEdit, "Optional. Taken from the room if empty")
    tip(PartyMembersEdit, "Usernames separated by commas (max 3)")

    MainGui.SetFont("s8.5 w400 cFFFFFF", "Segoe UI")
    PartyNewCodeBtn := button(558, 143, 50, "New")
    PartyCopyCodeBtn := button(612, 143, 50, "Copy")
    PartyFillBtn := button(558, 195, 104, "From Room")
    tip(PartyFillBtn, "Fill the members from the players connected to this room")
    for btn in [PartyNewCodeBtn, PartyCopyCodeBtn, PartyFillBtn]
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
    PartyNewCodeBtn.OnEvent("Click", PartyNewCodeClick)
    PartyCopyCodeBtn.OnEvent("Click", PartyCopyCodeClick)
    PartyFillBtn.OnEvent("Click", PartyFillClick)
    PartyPresenceSoon(1500)

    PartyRefreshStatus()
    SetTimer(PartyRefreshStatus, 1000)
}

PartyNewCodeClick(*) {
    global PartyCodeEdit
    PartyCodeEdit.Value := PartyNet.GenerateCode()
    PartySaveSettings()
}

PartyFillClick(*) {
    global PartyMembers, PartyRoomCode
    PartySaveSettings()
    PartyPresenceSync()
    if (PartyAutoFillMembers() = 0)
        ModernMsgBox("Party Members", "Nobody else is in the room yet.`n`nOn the other accounts, enter the same Room Code and turn on Party Mode (the macro does not need to be started), then try again.", "OK", "WARNING")
}

PartyCopyCodeClick(*) {
    global PartyCodeEdit
    if (Trim(PartyCodeEdit.Value) = "")
        return
    A_Clipboard := Trim(PartyCodeEdit.Value)
    PartyCodeEdit.Focus()
}

PartyRefreshStatus() {
    global PartyStatusText, PartyStatusHint, MultiplayerEnabled, PlayerRole, PartyRoomCode
    static lastText := "", lastHint := ""
    if (!IsSet(PartyStatusText) || !PartyStatusText)
        return

    if (!MultiplayerEnabled) {
        text := "Party mode is off"
        hint := "Turn it on to play with other accounts, each running its own macro."
    } else if (!PartyNet.Active) {
        text := (StrLen(PartyNet.NormalizeCode(PartyRoomCode)) < 8) ? "Enter or create a Room Code to connect" : (PartyMyName() = "" ? "Type your username to connect" : "Connecting...")
        hint := PlayerRole = "Host"
            ? "Give the Room Code to your members. Their names can be filled in with From Room."
            : "Enter the host's Room Code. The host's username is picked up automatically."
    } else {
        text := (PartyNet.Connected ? "Connected" : "Connecting to the relay...") "  |  " PartyNet.Name " (" PlayerRole ")  |  " PartyNet.Peers.Count " other player(s) in the room"
        hint := PartyNet.LastError != "" ? "Relay warning: " PartyNet.LastError : "In the room: " PartyRosterText()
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
    HostName := PartyCleanName(PartyHostEdit.Value)
    names := []
    Loop Parse, PartyMembersEdit.Value, "," {
        name := PartyCleanName(A_LoopField)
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
    PartyPresenceSoon()
}

