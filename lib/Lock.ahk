; Remote access lock and machine registry.
;
;  - Every computer is identified by a salted SHA-256 hash of its computer name.
;  - The owner's dashboard keeps the list of locked hashes in a private (unlisted) GitHub gist.
;    Only hashes are stored there, never computer names.
;  - On start, and every few minutes afterwards, the macro reads that list. If its own hash is in it,
;    the macro shows a message and exits.
;  - If the list can't be reached the last known state is kept, so a locked computer stays locked
;    and an unlocked one is never locked out by a network problem.
;  - On start (and every 30 minutes) the macro announces its computer name on a free ntfy topic so
;    the dashboard can list it.
#Include %A_LineFile%\..\JSON.ahk
#Include %A_LineFile%\..\PartyNet.ahk

class MacroLock {
    static GistId := "ad3152b624c565d30a1f80ef2bf15e44"
    static GistOwner := "npalmstrikeme-oss"
    static Salt := "um-lock-v1|"
    static Relay := "https://ntfy.sh"
    static CacheFile := A_AppData "\Ultimate_Macro\lock.dat"
    static CheckEveryMs := 150000
    static AnnounceEveryMs := 1800000
    static PendingFile := ""
    static PreferRaw := false
    static LastAnnounce := 0
    static Locking := false

    static MachineName => RegExReplace(A_ComputerName, "[^\w\-]", "_")
    static MachineId => this.HashOf(this.MachineName)
    static Topic => "um-machines-" SubStr(PartyNet._Hash("registry|" this.Salt), 1, 24)
    static ApiUrl => "https://api.github.com/gists/" this.GistId
    static RawUrl => "https://gist.githubusercontent.com/" this.GistOwner "/" this.GistId "/raw/locks.json"

    static HashOf(name) => PartyNet._Hash(this.Salt StrLower(name))

    static Startup() {
        state := this.FetchState(4000)
        if (state = -1)
            state := (this._ReadCache() = 1) ? 1 : 0
        else
            this._WriteCache(state)
        if (state = 1)
            this.Lockdown()
        this.Announce()
        SetTimer(ObjBindMethod(this, "Tick"), this.CheckEveryMs)
    }

    ; 1 = this computer is locked, 0 = not locked, -1 = the list could not be read.
    static FetchState(timeoutMs := 3000) {
        for url in [this.ApiUrl, this.RawUrl] {
            state := this.ParseState(this._Get(url, timeoutMs))
            if (state != -1)
                return state
        }
        return -1
    }

    static ParseState(text) {
        if (!InStr(text, "locked"))
            return -1
        return InStr(this.Content(text), this.MachineId) ? 1 : 0
    }

    ; The gist API wraps the file in a JSON "content" string; the raw file is returned as is.
    static Content(text) {
        if RegExMatch(text, '"content":"((?:[^"\\]|\\.)*)"', &m)
            return m[1]
        return text
    }

    static Tick() {
        if (this.PendingFile != "")
            this._Collect()
        tmp := A_Temp "\um_lock_" A_TickCount ".tmp"
        this.PendingFile := tmp
        try Run('"' A_WinDir '\System32\curl.exe" -fsS -m 8 -H "User-Agent: UltimateMacro-Lock" -o "' tmp '" "' (this.PreferRaw ? this.RawUrl : this.ApiUrl) '"', , "Hide")
        SetTimer(ObjBindMethod(this, "_Collect"), -10000)
        if (A_TickCount - this.LastAnnounce >= this.AnnounceEveryMs)
            this.Announce()
    }

    static _Collect() {
        tmp := this.PendingFile
        this.PendingFile := ""
        if (tmp = "" || !FileExist(tmp))
            return
        text := ""
        try text := FileRead(tmp, "UTF-8")
        try FileDelete(tmp)
        state := this.ParseState(text)
        if (state = -1) {
            this.PreferRaw := !this.PreferRaw
            return
        }
        this._WriteCache(state)
        if (state = 1)
            this.Lockdown()
    }

    static Announce() {
        this.LastAnnounce := A_TickCount
        v := ""
        try v := %"ver"%
        body := "UMREG|" this.MachineName "|" this.MachineId "|" RegExReplace(v, "[^\d.]") "|" A_NowUTC
        try Run('"' A_WinDir '\System32\curl.exe" -fsS -m 8 -d "' body '" "' this.Relay '/' this.Topic '"', , "Hide")
    }

    static Lockdown() {
        if (this.Locking)
            return
        this.Locking := true
        pid := DllCall("GetCurrentProcessId")
        state := A_AppData "\Ultimate_Macro\state.ini"
        try IniWrite(0, state, "State", "Running")
        try IniDelete(state, "State", "Strategy")
        try IniDelete(state, "State", "ForceRobloxRestart")
        try {
            global RunningStrategy
            RunningStrategy := false
        }
        try PartyNet.Stop()
        try %"KillSubmacros"%()
        this._WriteCache(1)
        SetTimer(() => ProcessClose(pid), -12000)
        MsgBox("This macro has been locked by the administrator.`n`nComputer: " this.MachineName "`n`nContact the owner to have it unlocked.", "Ultimate Macro - Locked", "Iconx 0x40000 T10")
        ProcessClose(pid)
    }

    static _Get(url, timeoutMs) {
        try {
            http := ComObject("WinHttp.WinHttpRequest.5.1")
            http.SetTimeouts(timeoutMs, timeoutMs, timeoutMs, timeoutMs)
            http.Open("GET", url, false)
            http.SetRequestHeader("User-Agent", "UltimateMacro-Lock")
            http.SetRequestHeader("Cache-Control", "no-cache")
            http.Send()
            if (http.Status = 200)
                return http.ResponseText
        }
        return ""
    }

    static _ReadCache() {
        try return Integer(Trim(FileRead(this.CacheFile)))
        return 0
    }

    static _WriteCache(state) {
        try {
            if (this._ReadCache() = state && FileExist(this.CacheFile))
                return
            FileOpen(this.CacheFile, "w").Write(state)
        }
    }
}
