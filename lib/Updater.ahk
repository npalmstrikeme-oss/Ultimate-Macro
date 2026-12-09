; Updates the macro from its public GitHub repository.
;  - version.json on the main branch says which version is current.
;  - The repository file list (with git blob hashes) is compared with the local files, so
;    only changed files are downloaded. Every download is verified against its hash.
;  - Verified files are staged in %TEMP%. submacros\apply_update.ps1 copies them in after
;    the macro exits (running scripts lock their files), rolls back on any failure, and
;    restarts the macro.
;  - Settings live in %APPDATA%, and Strategies that already exist are never overwritten.

class Updater {
    static Repo := "npalmstrikeme-oss/Ultimate-Macro"
    static Branch := "main"
    static Latest := ""
    static Ref := ""
    static Notes := ""
    static Available := false
    static Busy := false
    static Label := ""
    static Progress := ""
    static ProgressText := ""
    static Stage := A_Temp "\UM_update"
    static ResultFile := A_AppData "\Ultimate_Macro\update_result.txt"

    static Init(labelCtrl) {
        this.Label := labelCtrl
        this._ShowState()
    }

    ; Startup check: asks once per new version and never interrupts a running macro.
    static AutoCheck() {
        global RunningStrategy, g_StartingStrategy, g_ModalDepth, SettingsFile
        if (this.Busy || RunningStrategy || g_StartingStrategy)
            return
        if (g_ModalDepth > 0) {
            SetTimer(() => Updater.AutoCheck(), -5000)
            return
        }
        if (!this.Check(true))
            return
        if (IniRead(SettingsFile, "Options", "UpdateSkipVersion", "") = this.Latest)
            return
        this.Prompt()
    }

    static OnClick(*) {
        global RunningStrategy
        if (this.Busy)
            return
        if (RunningStrategy) {
            ToolTip("Stop the macro before updating.")
            SetTimer(ToolTip, -2000)
            return
        }
        if (!this.Available && !this.Check(false))
            return
        this.Prompt()
    }

    ; Reports the outcome of the last update once, on the first start after it.
    static ShowResult() {
        global ver
        if (!FileExist(this.ResultFile))
            return
        try {
            text := Trim(FileRead(this.ResultFile, "UTF-8"), " `t`r`n")
            FileDelete(this.ResultFile)
        } catch {
            return
        }
        if (SubStr(text, 1, 2) = "ok")
            ModernMsgBox("Update Complete", "Ultimate Macro was updated and is now running v" ver ".", "OK")
        else
            ModernMsgBox("Update Failed", "The update could not be applied and your previous files were restored.`n`n" RegExReplace(text, "^failed:?\s*"), "OK", "WARNING")
    }

    ; Returns true when a newer version exists. Only reports problems or "up to date" when not silent.
    static Check(silent) {
        global ver
        if (this.Busy)
            return false
        this.Busy := true
        this._ShowState("Checking...")
        error := ""
        try {
            this.Ref := this._CommitSha()
            info := JSON.parse(this._Fetch(this._RawUrl("version.json")))
            latest := Trim(info["version"])
            if (!RegExMatch(latest, "^\d+(\.\d+){1,3}$"))
                throw Error("version.json does not contain a valid version.")
            this.Latest := latest
            this.Notes := info.Has("notes") ? info["notes"] : ""
            this.Available := (VerCompare(latest, ver) > 0)
        } catch as e {
            error := e.Message
        }
        this.Busy := false
        this._ShowState()
        if (error != "") {
            if (!silent)
                ModernMsgBox("Update Check Failed", "Could not check GitHub for updates.`n`n" error, "OK", "WARNING")
            return false
        }
        if (!silent && !this.Available)
            ModernMsgBox("Up to Date", "You are running the latest version (v" ver ").", "OK")
        return this.Available
    }

    static Prompt() {
        global ver, SettingsFile
        text := "Version " this.Latest " is available. You have " ver ".`n`n" this._NotesPreview()
            . "`n`nDownload and install it now? The macro will restart."
        if (ModernMsgBox("Update Available", text, "YESNO") = "YES")
            this.Install()
        else
            try IniWrite(this.Latest, SettingsFile, "Options", "UpdateSkipVersion")
    }

    static Install() {
        global RunningStrategy
        if (this.Busy || RunningStrategy)
            return
        this.Busy := true
        this._OpenProgress()
        error := ""
        try {
            this._Status("Comparing files with GitHub...")
            this.Ref := this._CommitSha()
            files := this._Plan()
            if (files.Length = 0)
                throw Error("Every file is already up to date.")

            try DirDelete(this.Stage, true)
            filesDir := this.Stage "\files"
            DirCreate(filesDir)
            manifest := ""
            for index, file in files {
                this._Status("Downloading " index " of " files.Length ": " file.path)
                rel := StrReplace(file.path, "/", "\")
                dest := filesDir "\" rel
                SplitPath(dest, , &dir)
                DirCreate(dir)
                this._Curl(this._RawUrl(file.path), dest, 900)
                if (this._BlobSha(dest) != file.sha)
                    throw Error(String(file.path) . " failed its integrity check.")
                manifest .= rel "`n"
            }
            FileAppend(manifest, this.Stage "\manifest.txt", "UTF-8-RAW")

            this._Status("Restarting to apply the update...")
            script := A_Temp "\UM_apply_update.ps1"
            FileCopy(A_ScriptDir "\submacros\apply_update.ps1", script, true)
            Run('powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' script '"'
                . ' -InstallDir "' A_ScriptDir '" -StageDir "' this.Stage '" -ParentPid ' DllCall("GetCurrentProcessId")
                . ' -ResultFile "' this.ResultFile '"', , "Hide")
        } catch as e {
            error := e.Message
        }
        this._CloseProgress()
        if (error != "") {
            this.Busy := false
            try DirDelete(this.Stage, true)
            ModernMsgBox("Update Failed", "The update was not installed and nothing was changed.`n`n" error, "OK", "WARNING")
            return
        }
        ExitApp()
    }

    ; Files that differ from the repository, as [{path, sha}].
    static _Plan() {
        text := this._Fetch("https://api.github.com/repos/" this.Repo "/git/trees/" this.Ref "?recursive=1")
        if (RegExMatch(text, '"truncated"\s*:\s*true'))
            throw Error("The file list from GitHub is incomplete.")
        files := []
        pos := 1
        while (RegExMatch(text, '"path"\s*:\s*"([^"]+)"\s*,\s*"mode"\s*:\s*"\d+"\s*,\s*"type"\s*:\s*"blob"\s*,\s*"sha"\s*:\s*"([0-9a-f]{40})"\s*,\s*"size"\s*:\s*(\d+)', &m, pos)) {
            pos := m.Pos + m.Len
            path := m[1], sha := m[2], size := Integer(m[3])
            if (!this._SafePath(path))
                continue
            localPath := A_ScriptDir "\" StrReplace(path, "/", "\")
            exists := FileExist(localPath)
            if (exists && SubStr(path, 1, 11) = "Strategies/")
                continue
            if (exists && FileGetSize(localPath) = size && this._BlobSha(localPath) = sha)
                continue
            files.Push({ path: path, sha: sha })
        }
        if (files.Length = 0 && !InStr(text, '"tree"'))
            throw Error("GitHub returned an unexpected file list.")
        return files
    }

    ; Rejects anything that could escape the install folder, and hidden files.
    static _SafePath(path) {
        if (path = "" || RegExMatch(path, '[\\:*?"<>|]') || SubStr(path, 1, 1) = "/")
            return false
        for part in StrSplit(path, "/") {
            if (part = "" || SubStr(part, 1, 1) = ".")
                return false
        }
        return true
    }

    ; The raw file host caches by path for minutes, so everything is read at one exact commit instead of the branch.
    static _CommitSha() {
        sha := Trim(this._Fetch("https://api.github.com/repos/" this.Repo "/commits/" this.Branch, "application/vnd.github.sha"))
        if (!RegExMatch(sha, "^[0-9a-f]{40}$"))
            throw Error("GitHub returned an unexpected commit id.")
        return sha
    }

    static _RawUrl(path) {
        url := "https://raw.githubusercontent.com/" this.Repo "/" this.Ref "/"
        parts := []
        for part in StrSplit(path, "/")
            parts.Push(this._Encode(part))
        return url Join(parts, "/")
    }

    static _Encode(text) {
        size := StrPut(text, "UTF-8") - 1
        buf := Buffer(size + 1)
        StrPut(text, buf, "UTF-8")
        out := ""
        Loop size {
            byte := NumGet(buf, A_Index - 1, "UChar")
            char := Chr(byte)
            out .= (byte < 128 && RegExMatch(char, "^[A-Za-z0-9._~-]$")) ? char : Format("%{:02X}", byte)
        }
        return out
    }

    static _Fetch(url, accept := "") {
        tmp := A_Temp "\UM_fetch_" A_TickCount ".tmp"
        try {
            this._Curl(url, tmp, 30, accept)
            return FileRead(tmp, "UTF-8")
        } finally {
            try FileDelete(tmp)
        }
    }

    static _Curl(url, dest, maxSeconds, accept := "") {
        cmd := '"' A_WinDir '\System32\curl.exe" -fsSL --retry 2 --connect-timeout 10 --max-time ' maxSeconds
            . ' -H "User-Agent: UltimateMacro-Updater" -H "Cache-Control: no-cache"'
            . (accept != "" ? ' -H "Accept: ' accept '"' : "") ' -o "' dest '" "' url '"'
        code := RunWait(cmd, , "Hide")
        if (code != 0 || !FileExist(dest))
            throw Error("Download failed (curl exit code " code "). Check your internet connection.")
    }

    ; Git blob id of a file: SHA-1 of "blob <size>\0" followed by the content.
    static _BlobSha(path) {
        hAlg := 0, hHash := 0
        file := ""
        try {
            ; -RAW stops FileOpen from skipping a UTF-8 BOM, which would change the hash.
            file := FileOpen(path, "r", "UTF-8-RAW")
            file.Pos := 0
            if (DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &hAlg, "WStr", "SHA1", "Ptr", 0, "UInt", 0, "UInt") != 0)
                return ""
            if (DllCall("bcrypt\BCryptCreateHash", "Ptr", hAlg, "Ptr*", &hHash, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt", 0, "UInt", 0, "UInt") != 0)
                return ""
            header := "blob " file.Length
            headerBuf := Buffer(StrPut(header, "UTF-8"))
            StrPut(header, headerBuf, "UTF-8")
            DllCall("bcrypt\BCryptHashData", "Ptr", hHash, "Ptr", headerBuf, "UInt", headerBuf.Size, "UInt", 0, "UInt")
            chunk := Buffer(1048576)
            while (!file.AtEOF) {
                read := file.RawRead(chunk, chunk.Size)
                if (read > 0)
                    DllCall("bcrypt\BCryptHashData", "Ptr", hHash, "Ptr", chunk, "UInt", read, "UInt", 0, "UInt")
            }
            out := Buffer(20)
            DllCall("bcrypt\BCryptFinishHash", "Ptr", hHash, "Ptr", out, "UInt", 20, "UInt", 0, "UInt")
            hex := ""
            Loop 20
                hex .= Format("{:02x}", NumGet(out, A_Index - 1, "UChar"))
            return hex
        } catch {
            return ""
        } finally {
            if (IsObject(file))
                file.Close()
            if (hHash)
                DllCall("bcrypt\BCryptDestroyHash", "Ptr", hHash, "UInt")
            if (hAlg)
                DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hAlg, "UInt", 0, "UInt")
        }
    }

    static _NotesPreview() {
        lines := []
        Loop Parse, this.Notes, "`n", "`r" {
            line := Trim(A_LoopField)
            if (line = "")
                continue
            lines.Push(StrLen(line) > 95 ? SubStr(line, 1, 92) "..." : line)
            if (lines.Length >= 7)
                break
        }
        return Join(lines, "`n")
    }

    static _ShowState(busyText := "") {
        label := this.Label
        if (!IsObject(label))
            return
        global HoverMeta
        if (busyText != "") {
            label.Text := busyText
            return
        }
        if (this.Available) {
            label.Text := "Update available: v" this.Latest
            label.SetFont("c3A86FF")
            if (HoverMeta.Has(label.Hwnd))
                HoverMeta[label.Hwnd].fg := "3A86FF"
        } else {
            label.Text := "Check for updates"
        }
    }

    static _OpenProgress() {
        g := Gui("-Caption +Border +AlwaysOnTop +ToolWindow", "Updating")
        g.BackColor := "16161A"
        g.MarginX := 0, g.MarginY := 0
        g.SetFont("s9 Bold c3A86FF", "Segoe UI")
        g.Add("Text", "x16 y14 w348 h18 Background16161A", "UPDATING ULTIMATE MACRO")
        g.SetFont("s8.5 w400 cA1A1AA", "Segoe UI")
        this.ProgressText := g.Add("Text", "x16 y42 w348 h34 Background16161A", "Preparing...")
        g.Show("w380 h92")
        this.Progress := g
    }

    static _Status(text) {
        try this.ProgressText.Text := text
        Sleep(1)
    }

    static _CloseProgress() {
        try this.Progress.Destroy()
        this.Progress := ""
    }
}
