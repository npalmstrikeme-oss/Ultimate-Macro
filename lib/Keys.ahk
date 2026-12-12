; Key capture and hotkey helpers: press-to-bind key boxes, key name canonicalisation and display names.

global g_CapturingKey := false
global g_MacroHotkeysRegistered := []

_KeyIsModifierVK(vk) {
    return (vk >= 0xA0 && vk <= 0xA5) || vk = 0x5B || vk = 0x5C || vk = 0x10 || vk = 0x11 || vk = 0x12
}

; Builds a stable key token from a virtual key and scan code. Letters and digits are lower-case characters,
; named keys (NumpadSub, F5, Space...) keep their AutoHotkey name and other symbols use their vk code so they
; can never be mistaken for the ^ + ! # modifier symbols.
_KeyToken(vk, sc) {
    name := GetKeyName(Format("vk{:X}sc{:X}", vk, sc))
    if (name = "")
        return Format("vk{:X}", vk)
    if (StrLen(name) = 1)
        return RegExMatch(name, "i)^[a-z0-9]$") ? StrLower(name) : Format("vk{:X}", vk)
    return name
}

; Splits a hotkey string such as "^+e" into its modifier symbols and the key part.
_KeySplit(s, &mods, &key) {
    s := Trim(s)
    mods := ""
    while (StrLen(s) > 1 && InStr("~*$<>^+!#", SubStr(s, 1, 1))) {
        ch := SubStr(s, 1, 1)
        if (InStr("^+!#", ch) && !InStr(mods, ch))
            mods .= ch
        s := SubStr(s, 2)
    }
    key := s
}

; Returns a canonical identifier (modifiers plus virtual key and scan code) or "" if the key is not valid.
; Two bindings that press the same physical key always give the same identifier.
KeyCanon(s) {
    _KeySplit(s, &mods, &key)
    if (key = "")
        return ""
    vk := 0, sc := 0
    try {
        vk := GetKeyVK(key)
        sc := GetKeySC(key)
    }
    if (!vk && !sc)
        return ""
    sorted := ""
    for ch in ["^", "+", "!", "#"]
        sorted .= InStr(mods, ch) ? ch : ""
    return sorted Format("vk{:X}sc{:X}", vk, sc)
}

KeyDisplay(s, short := false) {
    _KeySplit(s, &mods, &key)
    if (key = "")
        return ""
    name := key
    if (RegExMatch(key, "i)^(vk[0-9a-f]+|sc[0-9a-f]+)(sc[0-9a-f]+)?$")) {
        try name := GetKeyName(key)
        if (name = "")
            name := key
    }
    static longMap := Map(
        "numpadadd", "Num+", "numpadsub", "Num-", "numpadmult", "Num*", "numpaddiv", "Num/",
        "numpaddot", "Num.", "numpaddel", "Num.", "numpadenter", "NumEnt",
        "numpadins", "Num0", "numpadend", "Num1", "numpaddown", "Num2", "numpadpgdn", "Num3",
        "numpadleft", "Num4", "numpadclear", "Num5", "numpadright", "Num6",
        "numpadhome", "Num7", "numpadup", "Num8", "numpadpgup", "Num9",
        "lshift", "LShift", "rshift", "RShift", "lcontrol", "LCtrl", "rcontrol", "RCtrl",
        "lalt", "LAlt", "ralt", "RAlt", "lwin", "LWin", "rwin", "RWin"
    )
    static shortMap := Map(
        "lshift", "LShft", "rshift", "RShft", "backspace", "Bksp", "escape", "Esc", "capslock", "Caps",
        "delete", "Del", "insert", "Ins", "pgup", "PgUp", "pgdn", "PgDn", "scrolllock", "ScrLk",
        "printscreen", "PrtSc", "appskey", "Menu", "numlock", "NumLk"
    )
    low := StrLower(name)
    if (longMap.Has(low))
        name := longMap[low]
    else if (RegExMatch(name, "i)^Numpad(\d)$", &m))
        name := "Num" m[1]
    else if (short && shortMap.Has(low))
        name := shortMap[low]
    else if (StrLen(name) = 1)
        name := StrUpper(name)

    shown := ""
    if (InStr(mods, "^"))
        shown .= "Ctrl+"
    if (InStr(mods, "+"))
        shown .= "Shift+"
    if (InStr(mods, "!"))
        shown .= "Alt+"
    if (InStr(mods, "#"))
        shown .= "Win+"
    return shown name
}

_KeyModGroup(vk) {
    if (vk = 0xA2 || vk = 0xA3 || vk = 0x11)
        return "^"
    if (vk = 0xA0 || vk = 0xA1 || vk = 0x10)
        return "+"
    if (vk = 0xA4 || vk = 0xA5 || vk = 0x12)
        return "!"
    return "#"
}

_KeyCapDown(state, allowCombo, ih, vk, sc) {
    if (state.done)
        return
    if (vk = 0x1B) {
        state.done := true
        ih.Stop()
        return
    }
    if (_KeyIsModifierVK(vk)) {
        state.pendingMod := _KeyToken(vk, sc)
        state.held[_KeyModGroup(vk)] := true
        state.everHeld[_KeyModGroup(vk)] := true
        return
    }
    state.sawKey := true
    mods := ""
    if (allowCombo) {
        for ch in ["^", "+", "!", "#"] {
            if (state.held.Has(ch))
                mods .= ch
        }
    }
    state.result := mods _KeyToken(vk, sc)
    state.done := true
    ih.Stop()
}

; A single modifier pressed and released on its own is accepted as the key (for example LShift).
_KeyCapUp(state, ih, vk, sc) {
    if (state.done || !_KeyIsModifierVK(vk))
        return
    grp := _KeyModGroup(vk)
    if (state.held.Has(grp))
        state.held.Delete(grp)
    if (!state.sawKey && state.everHeld.Count = 1 && state.pendingMod != "") {
        state.result := state.pendingMod
        state.done := true
        ih.Stop()
    }
}
; Waits for the next key press and returns its AutoHotkey name. With allowCombo the held Ctrl, Shift, Alt and
; Win keys are included as a prefix. Returns "" if Esc was pressed or nothing was pressed in time.
CaptureKeyPress(allowCombo := false, timeoutSec := 15) {
    global g_CapturingKey
    state := {done: false, result: "", pendingMod: "", sawKey: false, held: Map(), everHeld: Map()}
    ih := InputHook("T" timeoutSec)
    ih.KeyOpt("{All}", "NS")
    ih.OnKeyDown := _KeyCapDown.Bind(state, allowCombo)
    ih.OnKeyUp := _KeyCapUp.Bind(state)
    g_CapturingKey := true
    try {
        ih.Start()
        ih.Wait()
    } finally {
        try ih.Stop()
        SetTimer(() => g_CapturingKey := false, -150)
    }
    return state.result
}

; Creates a click-to-bind key box. The box behaves like an edit control: .Value reads and writes the key name.
; validate(ctrl, newKey) may return an error message to reject a key; onChange(ctrl) runs after a new key is set.
MakeKeyBox(gui, x, y, w, h, key, onChange := 0, allowCombo := false, validate := 0, hidden := false, fontOpt := "s8") {
    gui.SetFont(fontOpt " w400 cFFFFFF", "Segoe UI")
    ctrl := gui.Add("Text", "x" x " y" y " w" w " h" h " Center 0x200 +Border Background0E0E11" (hidden ? " Hidden" : ""), "")
    ctrl._key := ""
    ctrl._combo := allowCombo
    ctrl._short := (w < 90)
    ctrl._validate := validate
    ctrl._onChange := onChange
    ctrl.DefineProp("Value", {
        get: (this) => this._key,
        set: (this, v, *) => (this._key := Trim(v), this.Text := KeyDisplay(this._key, this._short), v)
    })
    ctrl.Value := key
    ctrl.OnEvent("Click", _KeyBoxClick)
    return ctrl
}

_KeyBoxClick(ctrl, *) {
    static busy := false
    if (busy)
        return
    busy := true
    old := ctrl.Value
    try {
        ctrl.Text := "..."
        ToolTip("Press the key you want" (ctrl._combo ? " (hold Ctrl, Shift or Alt for a combination)" : "") ". Esc cancels.")
        k := CaptureKeyPress(ctrl._combo)
        ToolTip()
        if (k = "" || KeyCanon(k) = "") {
            ctrl.Value := old
            return
        }
        if (ctrl._validate) {
            msg := ctrl._validate.Call(ctrl, k)
            if (msg != "") {
                ctrl.Value := old
                RecNotify(msg, 3000)
                return
            }
        }
        ctrl.Value := k
        if (k != old && ctrl._onChange)
            ctrl._onChange.Call(ctrl)
    } finally {
        ToolTip()
        busy := false
    }
}

_MacroHotkeysActive(*) {
    global g_CapturingKey
    return !g_CapturingKey
}

; Registers the Start and Stop hotkeys. They use the wildcard so they still fire while the macro holds modifier keys.
RegisterMacroHotkeys() {
    global StartKey, StopKey, g_MacroHotkeysRegistered
    HotIf(_MacroHotkeysActive)
    for key in g_MacroHotkeysRegistered
        try Hotkey(key, "Off")
    g_MacroHotkeysRegistered := []
    for pair in [[StartKey, "F1", (*) => StartStrategy(0, 0)], [StopKey, "F2", (*) => StopStrategy(0, 0)]] {
        key := _MacroHotkeyName(pair[1])
        try {
            Hotkey(key, pair[3], "On")
        } catch {
            key := _MacroHotkeyName(pair[2])
            try Hotkey(key, pair[3], "On")
        }
        g_MacroHotkeysRegistered.Push(key)
    }
    HotIf()
    UpdateStartStopLabels()
}

_MacroHotkeyName(key) {
    _KeySplit(key, &mods, &k)
    return "~" (mods = "" ? "*" : "") key
}

UpdateStartStopLabels() {
    global StartKey, StopKey, Tab1_Start, Tab1_Stop
    try Tab1_Start.Text := "Start (" KeyDisplay(StartKey) ")"
    try Tab1_Stop.Text := "Stop (" KeyDisplay(StopKey) ")"
}
