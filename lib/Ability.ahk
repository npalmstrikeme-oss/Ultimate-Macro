; Tower abilities: the UseAbility(...) strategy step and its recording (Ctrl+A while recording).
;
; Step forms (Name is an ability id or label, quotes optional; x, y are strategy coordinates, scaled like every other step):
;   UseAbility(Name)   UseAbility(Name, waitMs)   UseAbility(Name, x, y)   UseAbility(Name, x, y, waitMs)
;
; The game fires an ability with its hotkey on the tower NEAREST to the character whose ability is ready, so the step carries
; no tower id. The game gives no confirmation for an ability without a click, so the log says "key sent", never "activated".
; The hotkeys that the macro already has (Chain, Caravan, Beat, Raise the Dead) are reused. Every other ability uses the key
; stored under [Hotkeys] Ability_<id>; Ctrl+A asks for it the first time the ability is recorded.

AbilityCatalog() {
    static list := AbilityCatalogBuild()
    return list
}

AbilityCatalogBuild() {
    list := []
    A(id, label, tower, aim, keyVar := "") {
        list.Push({ id: id, label: label, tower: tower, aim: aim, keyVar: keyVar })
    }
    ; aim: "point" asks for a spot on the map, "none" takes no click, "either" may ask for a spot
    A("Airstrike", "Airstrike", "Military Base", "point")
    A("AirDrop", "Air-Drop", "Mercenary Base", "point")
    A("ShockBarrier", "Shock Barrier", "Mecha Base", "point")
    A("EmergencyOrder", "Emergency Order", "Mecha Base", "point")
    A("AggressiveToxins", "Aggressive Toxins", "Saboteur", "point")
    A("Missile", "Missile", "Commando", "point")
    A("IceTurret", "Ice Turret", "Elementalist", "point")
    A("Thorns", "Thorns", "Harvester", "point")
    A("CallToArms", "Call to Arms", "Commander", "none", "ChainKey")
    A("SupportCaravan", "Support Caravan", "Commander", "none", "CaravanKey")
    A("DropTheBeat", "Drop the Beat", "DJ Booth", "none", "BeatKey")
    A("RaiseTheDead", "Raise the Dead", "Necromancer", "none", "RaiseDeadKey")
    A("Ubercharge", "Ubercharge", "Medic", "none")
    A("TimeWarp", "Time Warp", "Time Dilator", "none")
    A("Sweeper", "Sweeper", "Pulse Trooper", "none")
    A("ToggleReverse", "Toggle Reverse", "Ace Pilot", "none")
    A("FireStarCannon", "Fire Star Cannon", "Star Cannon", "none")
    A("WarCry", "War Cry", "Gladiator", "none")
    A("BeeSwarm", "Bee Swarm Grenade", "Swarmer", "none")
    A("Heatwave", "Heatwave", "Elementalist", "none")
    A("EquipBombs", "Equip Bombs", "Jester", "none")
    A("Convoy", "Convoy", "War Machine", "none")
    A("Bounty", "Bounty", "Kingpin", "either")
    A("BlissOfFinality", "Bliss of Finality", "Mecha Base", "either")
    A("FrostGrenade", "Frost Grenade", "Freezer", "either")
    return list
}

; Letters and digits only, lowercase: "Air-Drop", "air drop" and "AirDrop" are the same name.
AbilityNormalize(text) {
    return StrLower(RegExReplace(String(text), "[^A-Za-z0-9]"))
}

AbilityFind(name) {
    name := Trim(String(name))
    if (StrLen(name) >= 2 && (SubStr(name, 1, 1) = Chr(34) || SubStr(name, 1, 1) = "'") && SubStr(name, -1) = SubStr(name, 1, 1))
        name := Trim(SubStr(name, 2, StrLen(name) - 2))
    wanted := AbilityNormalize(name)
    if (wanted = "")
        return 0
    for entry in AbilityCatalog() {
        if (AbilityNormalize(entry.id) = wanted || AbilityNormalize(entry.label) = wanted)
            return entry
    }
    return 0
}

; Parses a UseAbility step. Returns "ok" with spec = {entry, hasPoint, x, y, wait}, "name" for an unknown ability or "" if the text is not a UseAbility step.
AbilityParseStep(step, &spec) {
    spec := 0
    if !RegExMatch(Trim(step), "i)^UseAbility\s*\(\s*(?:`"([^`"]+)`"|'([^']+)'|([^,)]+?))\s*(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\)$", &m)
        return ""
    entry := AbilityFind(m[1] != "" ? m[1] : (m[2] != "" ? m[2] : m[3]))
    if !IsObject(entry)
        return "name"
    nums := []
    for i in [4, 5, 6] {
        if (m[i] != "")
            nums.Push(Integer(m[i]))
    }
    spec := { entry: entry, hasPoint: false, x: 0, y: 0, wait: 0 }
    if (nums.Length = 1) {
        spec.wait := nums[1]
    } else if (nums.Length >= 2) {
        spec.hasPoint := true
        spec.x := nums[1]
        spec.y := nums[2]
        if (nums.Length = 3)
            spec.wait := nums[3]
    }
    return "ok"
}

; The key of an ability: a key of the macro for the four that already had one, else the one saved in the settings file. "" when none is set.
AbilityKey(entry) {
    global SettingsFile, ChainKey, CaravanKey, BeatKey, RaiseDeadKey
    key := ""
    if (entry.keyVar != "") {
        key := %entry.keyVar%
    } else {
        try key := Trim(IniRead(SettingsFile, "Hotkeys", "Ability_" entry.id, ""))
    }
    return RegExMatch(key, "^[^\s{}]+$") ? key : ""
}

AbilitySetKey(entry, key) {
    global SettingsFile
    IniWrite(key, SettingsFile, "Hotkeys", "Ability_" entry.id)
}

; Plays one UseAbility step.
UseAbility(spec) {
    global CancelPlacementKey, LastOpenedTowerID, unfocusX, unfocusY, canUseAbility, Towers
    entry := spec.entry
    if (spec.wait > 0 && !_SleepWhileRunning(spec.wait, true))
        return false
    key := AbilityKey(entry)
    if (key = "") {
        LogToConsole(entry.label ": no key is set for this ability, so nothing was pressed. Record it again with Ctrl+A or set it under [Hotkeys] Ability_" entry.id " in the settings file.", true)
        return false
    }
    if (IsObject(Towers) && Towers.Count = 0)
        LogToConsole(entry.label ": no tower has been placed yet in this run; pressing the key anyway.")

    prevAbility := canUseAbility
    canUseAbility := false
    try {
        SendEvent("{" CancelPlacementKey "}")
        if (LastOpenedTowerID != "") {
            Click(ScaleX(unfocusX), ScaleY(unfocusY))
            Sleep(450)
        }
        if (spec.hasPoint) {
            px := ScaleX(spec.x), py := ScaleY(spec.y)
            MouseMove(px, py)
            Sleep(150)
            SendEvent("{" key "}")
            Sleep(350)
            Click(px, py)
            LogToConsole(entry.label ": key sent (" key ") and the point (" spec.x ", " spec.y ") clicked. The game gives no confirmation that it worked.")
        } else {
            SendEvent("{" key "}")
            LogToConsole(entry.label ": key sent (" key "). The game gives no confirmation that it worked.")
        }
    } finally {
        canUseAbility := prevAbility
    }
    return true
}

; Ctrl+A while recording: the player picks the ability they used in game; the mouse position is kept when it aims at a point.
; The ability is not used here, so the player uses it in game themselves.
RecordAbilityHK(*) {
    global RecordedSteps
    MouseGetPos(&mx, &my)
    getRobloxPos(, , &cw, &ch)
    inClient := (mx >= 0 && my >= 0 && mx < cw && my < ch)

    labels := []
    for entry in AbilityCatalog()
        labels.Push(entry.label)
    res := RecDialog("Use Ability", "Which ability do you use here? Use it in game yourself; only the step is recorded.", "choice", "", labels, true)
    if (res.Result != "OK") {
        ActivateRoblox()
        return
    }
    entry := AbilityFind(res.Value)
    if !IsObject(entry) {
        ActivateRoblox()
        return
    }

    hasPoint := false
    if (entry.aim = "point") {
        if !inClient {
            RecNotify(entry.label " needs a point: put the mouse over the game and press the key again.", 4000)
            ActivateRoblox()
            return
        }
        hasPoint := true
    } else if (entry.aim = "either" && inClient) {
        answer := ModernMsgBox("Use Ability", entry.label " may ask for a point on the map.`n`nRecord it aimed at the mouse position (" mx ", " my ")?", "YESNO")
        hasPoint := (answer = "YES")
    }

    if (AbilityKey(entry) = "") {
        keyRes := RecDialog("Ability Key", "Which key does the game use for " entry.label "? Type it once (for example G); it is saved.", "input", "")
        key := Trim(keyRes.Value)
        if (keyRes.Result = "OK" && RegExMatch(key, "^[^\s{}]+$"))
            AbilitySetKey(entry, key)
        else
            LogToConsole(entry.label " has no key yet: the step is recorded, but it will not press anything until a key is set.", true)
    }
    ActivateRoblox()

    step := "UseAbility(`"" entry.id "`"" (hasPoint ? ", " mx ", " my : "") ")"
    RecordedSteps.Push(step)
    LogToConsole("Recorded " step "; use it in game yourself.")
}
