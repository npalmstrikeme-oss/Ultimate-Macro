; Party relay client.
;
; Macro clients in a party talk to each other through a free public ntfy relay.
;  - The relay topic is a SHA-256 hash of the room code, so it can't be guessed
;    or traced back to the code.
;  - Every message carries an HMAC-SHA256 signature keyed from the room code;
;    anything that fails verification is dropped.
;  - Messages are pushed over a long-lived HTTPS stream (curl.exe, shipped with
;    Windows 10+) so they arrive in a few hundred milliseconds instead of being
;    polled.
;
; Wire format (one relay message): UM1|id|name|role|seq|type|data|signature
; Types: "st" (state: "phase,cycle") and "abort" (reason).

class PartyNet {
    static Relay := "https://ntfy.sh"
    static Active := false
    static Connected := false
    static Polling := false
    static SuppressLeave := false
    static Topic := ""
    static Key := ""
    static Id := ""
    static Name := ""
    static Role := ""
    static Seq := 0
    static Round := 0
    static Phase := ""
    static PhaseCycle := 0
    static PhaseAt := 0
    static Peers := Map()
    static LeftNames := Map()
    static LastError := ""
    static OnAbort := 0
    static StreamFile := ""
    static PidFile := ""
    static StreamPos := 0
    static Partial := ""
    static CurlPid := 0
    static LastId := ""
    static LastData := 0
    static LastSend := 0
    static LastConnect := 0
    static BootTime := 0
    static ReconnectDelay := 1000
    static PollTimer := 0
    static Config := ""
    static Ranks := Map("hello", 1, "lobby", 2, "invited", 3, "joined", 4, "end", 5)

    ; True when the running connection already uses this room, name and role.
    static Matches(code, name, role) {
        return this.Active && this.Config = this.NormalizeCode(code) "|" RegExReplace(name, "[^\w]") "|" (role = "Member" ? "Member" : "Host")
    }

    ; Forgets everything learned in an earlier run, so a stale "end" of a previous match is never counted.
    static ResetRun() {
        this.Round := 0, this.Phase := "", this.PhaseCycle := 0
        for id, peer in this.Peers {
            peer.phase := ""
            peer.cycle := 0
        }
    }

    ; The other players seen in the room, sorted with the host first.
    static Roster() {
        list := []
        for id, peer in this.Peers
            list.Push(peer)
        return list
    }

    static NormalizeCode(code) => StrUpper(RegExReplace(code, "[^A-Za-z0-9]"))

    static GenerateCode() {
        alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        buf := Buffer(12, 0)
        DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", buf, "UInt", 12, "UInt", 2)
        code := ""
        Loop 12 {
            code .= SubStr(alphabet, (NumGet(buf, A_Index - 1, "UChar") & 31) + 1, 1)
            if (A_Index = 4 || A_Index = 8)
                code .= "-"
        }
        return code
    }

    static Start(code, name, role) {
        this.Stop()
        code := this.NormalizeCode(code)
        if (StrLen(code) < 8) {
            this.LastError := "the room code is too short"
            return false
        }
        curl := A_WinDir "\System32\curl.exe"
        if !FileExist(curl) {
            this.LastError := "curl.exe was not found (Windows 10 or newer is required)"
            return false
        }
        try {
            this.Topic := "um1-" SubStr(this._Hash("topic|" code), 1, 40)
            this.Key := this._Hash("sign|" code)
        } catch as err {
            this.LastError := "cryptography is unavailable (" err.Message ")"
            return false
        }

        dir := A_AppData "\Ultimate_Macro"
        if !DirExist(dir)
            DirCreate(dir)
        this._KillStale(dir)

        this.Id := this._RandomHex(4)
        this.StreamFile := dir "\party_" this.Id ".jsonl"
        this.PidFile := dir "\party_" this.Id ".pid"
        this.Name := RegExReplace(name, "[^\w]")
        this.Role := (role = "Member") ? "Member" : "Host"
        this.Config := code "|" this.Name "|" this.Role
        this.Seq := 0, this.Round := 0, this.Phase := "", this.PhaseCycle := 0
        this.Peers := Map(), this.LeftNames := Map()
        this.LastId := "", this.BootTime := 0, this.Connected := false
        this.SuppressLeave := false, this.LastError := ""
        this.ReconnectDelay := 1000

        this._Connect()
        this.PollTimer := ObjBindMethod(this, "Poll")
        SetTimer(this.PollTimer, 100)
        this.Active := true
        ; Messages sent before the stream opens are never delivered to us, so don't announce until it is up.
        openBy := A_TickCount + 4000
        while (!this.Connected && A_TickCount < openBy) {
            Sleep(50)
            this.Poll()
        }
        return true
    }

    static Stop() {
        if (this.PollTimer) {
            SetTimer(this.PollTimer, 0)
            this.PollTimer := 0
        }
        this._KillCurl()
        this.Active := false
        this.Connected := false
        if (this.StreamFile != "")
            try FileDelete(this.StreamFile)
        if (this.PidFile != "")
            try FileDelete(this.PidFile)
    }

    static Leave(reason) {
        if (!this.Active || this.SuppressLeave)
            return
        this.Send("abort", reason)
    }

    static Send(type, data := "") {
        if (!this.Active)
            return false
        data := RegExReplace(data, "[|\r\n]", "/")
        this.Seq += 1
        this.LastSend := A_TickCount
        body := "UM1|" this.Id "|" this.Name "|" this.Role "|" this.Seq "|" type "|" data
        return this._Publish(body "|" this._Hash(body, this.Key))
    }

    static Announce(phase, cycle := 0) {
        if (phase != this.Phase || cycle != this.PhaseCycle)
            this.PhaseAt := A_TickCount
        this.Phase := phase
        this.PhaseCycle := cycle
        return this.Send("st", phase "," cycle)
    }

    ; Peers only learn our state from messages they were connected for, so repeat it while idle.
    ; A lost or early announcement would otherwise leave the other side waiting forever.
    ; The free relay caps messages per day, so repeat quickly only for a while after a state change.
    static Heartbeat() {
        ; Idle in the room ("hello"): newcomers ask for our state themselves, so nothing is repeated (saves the relay's daily limit).
        if (this.Phase = "" || this.Phase = "hello")
            return
        gap := (A_TickCount - this.PhaseAt < 120000) ? 8000 : 90000
        if (A_TickCount - this.LastSend < gap)
            return
        this.Announce(this.Phase, this.PhaseCycle)
    }

    static FindPeer(role) {
        for id, peer in this.Peers {
            if (peer.role = role)
                return peer
        }
        return ""
    }

    static CountReached(role, phase, cycle := -1) {
        if (cycle < 0)
            cycle := this.Round + 1
        count := 0
        want := this.Ranks[phase]
        for id, peer in this.Peers {
            if (peer.role != role)
                continue
            if (peer.cycle > cycle || (peer.cycle = cycle && this.Ranks.Get(peer.phase, 0) >= want))
                count++
        }
        return count
    }

    ; Waits until pred() is true, re-announcing our own state with a growing delay in
    ; case a message was lost. Returns false on timeout or cancellation.
    static Wait(pred, timeoutMs, cancelFn := 0) {
        start := A_TickCount
        step := 2000
        nextAnnounce := start + step
        Loop {
            this.Poll()
            if (pred())
                return true
            if (cancelFn && cancelFn())
                return false
            if (A_TickCount - start > timeoutMs)
                return false
            if (this.Active && this.Phase != "" && A_TickCount >= nextAnnounce) {
                this.Announce(this.Phase, this.PhaseCycle)
                step := Min(step * 2, 20000)
                nextAnnounce := A_TickCount + step
            }
            Sleep(40)
        }
    }

    static Poll(*) {
        if (!this.Active || this.Polling)
            return
        this.Polling := true
        try {
            this._ReadStream()
            this._Supervise()
            this.Heartbeat()
        } catch as err {
            this.LastError := err.Message
        } finally {
            this.Polling := false
        }
    }

    static _Connect() {
        curl := A_WinDir "\System32\curl.exe"
        try FileDelete(this.StreamFile)
        url := this.Relay "/" this.Topic "/json" (this.LastId != "" ? "?since=" this.LastId : "")
        pid := 0
        try Run('"' curl '" -sS -N --connect-timeout 8 -o "' this.StreamFile '" "' url '"', , "Hide", &pid)
        this.CurlPid := pid
        this.StreamPos := 0
        this.Partial := ""
        this.LastData := A_TickCount
        this.LastConnect := A_TickCount
        if (pid) {
            try {
                pidFile := FileOpen(this.PidFile, "w")
                pidFile.Write(pid "|" ProcessExist())
                pidFile.Close()
            }
        }
    }

    static _KillCurl() {
        pid := this.CurlPid
        if (pid && ProcessExist(pid)) {
            try {
                if (StrLower(ProcessGetName(pid)) = "curl.exe") {
                    ProcessClose(pid)
                    ProcessWaitClose(pid, 1)
                }
            }
        }
        this.CurlPid := 0
    }

    ; Removes streams left behind by a macro instance that crashed or was killed.
    static _KillStale(dir) {
        Loop Files, dir "\party_*.pid" {
            try {
                fields := StrSplit(Trim(FileRead(A_LoopFileFullPath)), "|")
                curlPid := Integer(fields[1]), ownerPid := Integer(fields[2])
                if (!ProcessExist(ownerPid) && ProcessExist(curlPid) && StrLower(ProcessGetName(curlPid)) = "curl.exe")
                    ProcessClose(curlPid)
                if (!ProcessExist(ownerPid)) {
                    FileDelete(A_LoopFileFullPath)
                    FileDelete(RegExReplace(A_LoopFileFullPath, "\.pid$", ".jsonl"))
                }
            }
        }
        Loop Files, dir "\party_*.jsonl" {
            if (!FileExist(RegExReplace(A_LoopFileFullPath, "\.jsonl$", ".pid")))
                try FileDelete(A_LoopFileFullPath)
        }
    }

    static _Supervise() {
        alive := this.CurlPid && ProcessExist(this.CurlPid)
        stale := (A_TickCount - this.LastData > 150000)
        if (alive && !stale)
            return
        this.Connected := false
        if (A_TickCount - this.LastConnect < this.ReconnectDelay)
            return
        this._KillCurl()
        this.ReconnectDelay := Min(this.ReconnectDelay * 2, 10000)
        this._Connect()
    }

    static _ReadStream() {
        if (!FileExist(this.StreamFile))
            return
        chunk := ""
        try {
            f := FileOpen(this.StreamFile, "r", "UTF-8-RAW")
            if (f && f.Length > this.StreamPos) {
                f.Pos := this.StreamPos
                chunk := f.Read()
                this.StreamPos := f.Pos
            }
            if (f)
                f.Close()
        }
        if (chunk = "")
            return
        this.LastData := A_TickCount
        lines := StrSplit(this.Partial chunk, "`n", "`r")
        this.Partial := lines.Pop()
        for line in lines {
            if (line != "")
                this._HandleLine(line)
        }
    }

    static _HandleLine(line) {
        try event := JSON.parse(line)
        catch
            return
        kind := event.Get("event", "")
        if (kind = "open") {
            if (!this.BootTime)
                this.BootTime := Number(event.Get("time", 0))
            this.Connected := true
            this.ReconnectDelay := 1000
            return
        }
        if (kind != "message")
            return
        id := event.Get("id", "")
        if (id != "")
            this.LastId := id
        sent := Number(event.Get("time", 0))
        if (this.BootTime && sent && sent < this.BootTime - 2)
            return
        this._HandleMessage(event.Get("message", ""))
    }

    static _HandleMessage(text) {
        parts := StrSplit(text, "|")
        if (parts.Length != 8 || parts[1] != "UM1")
            return
        body := parts[1] "|" parts[2] "|" parts[3] "|" parts[4] "|" parts[5] "|" parts[6] "|" parts[7]
        if (!(this._Hash(body, this.Key) = parts[8]))
            return
        id := parts[2]
        if (id = this.Id)
            return

        name := parts[3], role := parts[4], type := parts[6], data := parts[7]
        isNew := !this.Peers.Has(id)
        peer := isNew ? {name: name, role: role, phase: "", cycle: 0, seen: 0} : this.Peers[id]
        peer.name := name
        peer.role := role
        peer.seen := A_TickCount
        this.Peers[id] := peer

        if (type = "st") {
            fields := StrSplit(data, ",")
            if (fields.Length = 2 && this.Ranks.Has(fields[1])) {
                peer.phase := fields[1]
                peer.cycle := Integer(fields[2])
            }
            if (this.LeftNames.Has(name))
                this.LeftNames.Delete(name)
            ; Let a newly started peer learn our state straight away instead of waiting for a repeat.
            if (this.Phase != "" && (isNew || (peer.phase = "hello" && this.Phase != "hello")))
                this.Announce(this.Phase, this.PhaseCycle)
        } else if (type = "abort") {
            this.Peers.Delete(id)
            if (this.OnAbort)
                this.OnAbort.Call(name, data)
        }
    }

    static _Publish(text) {
        Loop 2 {
            try {
                http := ComObject("WinHttp.WinHttpRequest.5.1")
                http.SetTimeouts(3000, 3000, 4000, 4000)
                http.Open("POST", this.Relay "/" this.Topic, false)
                http.SetRequestHeader("Content-Type", "text/plain; charset=utf-8")
                http.Send(text)
                if (http.Status = 200)
                    return true
                this.LastError := (http.Status = 429)
                    ? "the relay rate limit was reached"
                    : "the relay answered HTTP " http.Status
            } catch as err {
                this.LastError := err.Message
            }
            Sleep(150)
        }
        return false
    }

    static _RandomHex(bytes) {
        buf := Buffer(bytes, 0)
        DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", buf, "UInt", bytes, "UInt", 2)
        return this._Hex(buf, bytes)
    }

    static _Hex(buf, size) {
        hex := ""
        Loop size
            hex .= Format("{:02x}", NumGet(buf, A_Index - 1, "UChar"))
        return hex
    }

    ; SHA-256 of data, or HMAC-SHA256 when a key is given. Returns lowercase hex.
    static _Hash(data, key := "") {
        hAlg := 0
        status := DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &hAlg, "WStr", "SHA256", "Ptr", 0, "UInt", key = "" ? 0 : 8, "UInt")
        if (status != 0)
            throw Error("BCryptOpenAlgorithmProvider failed: 0x" Format("{:X}", status))
        try {
            dataSize := StrPut(data, "UTF-8") - 1
            dataBuf := Buffer(dataSize + 1, 0)
            StrPut(data, dataBuf, "UTF-8")
            keyPtr := 0, keySize := 0
            if (key != "") {
                keySize := StrPut(key, "UTF-8") - 1
                keyBuf := Buffer(keySize + 1, 0)
                StrPut(key, keyBuf, "UTF-8")
                keyPtr := keyBuf.Ptr
            }
            out := Buffer(32, 0)
            status := DllCall("bcrypt\BCryptHash", "Ptr", hAlg, "Ptr", keyPtr, "UInt", keySize, "Ptr", dataBuf, "UInt", dataSize, "Ptr", out, "UInt", 32, "UInt")
            if (status != 0)
                throw Error("BCryptHash failed: 0x" Format("{:X}", status))
            return this._Hex(out, 32)
        } finally {
            DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hAlg, "UInt", 0)
        }
    }
}
