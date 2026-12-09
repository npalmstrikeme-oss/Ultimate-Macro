#Include "*i %A_LineFile%\..\JSON.ahk"

class TDSRobloxMemory {
    static ReadRewards() {
        result := {available: false, coins: 0, gems: 0, exp: 0, error: ""}
        localPlayer := this.OpenLocalPlayer(&processHandle, &off, &openError)
        if !localPlayer {
            result.error := openError
            return result
        }

        try {
            playerGui := this.FindChild(processHandle, localPlayer, "PlayerGui", off)
            if !playerGui {
                result.error := "PlayerGui was not found"
                return result
            }

            textNodes := this.ReadGuiTexts(processHandle, playerGui, off)
            if (!IsObject(textNodes) || textNodes.Length == 0) {
                result.error := "Could not read text from PlayerGui tree"
                return result
            }

            foundRewards := false
            for node in textNodes {
                text := node.text
                mCoin := 0, mGem := 0, mExp := 0
                if RegExMatch(text, "i)(?:(?:\+\s*)?(\d[\d,]*)[ \t]*(?:coins?|corns?|colns?)\b|(?:coins?|corns?|colns?)[ \t]*[:=]?[ \t]*(?:\+\s*)?(\d[\d,]*))", &mCoin) {
                    valStr := mCoin[1] != "" ? mCoin[1] : mCoin[2]
                    value := Integer(StrReplace(valStr, ",", ""))
                    if (value > result.coins) {
                        result.coins := value
                        foundRewards := true
                    }
                }
                if RegExMatch(text, "i)(?:(?:\+\s*)?(\d[\d,]*)[ \t]*gems?\b|gems?[ \t]*[:=]?[ \t]*(?:\+\s*)?(\d[\d,]*))", &mGem) {
                    valStr := mGem[1] != "" ? mGem[1] : mGem[2]
                    value := Integer(StrReplace(valStr, ",", ""))
                    if (value > result.gems && value <= 500) {
                        result.gems := value
                        foundRewards := true
                    }
                }
                if RegExMatch(text, "i)(?:(?:\+\s*)?(\d[\d,]*)[ \t]*(?:exp|xp)\b)", &mExp) {
                    value := Integer(StrReplace(mExp[1], ",", ""))
                    if (value > result.exp && value >= 50 && value <= 2500) {
                        result.exp := value
                        foundRewards := true
                    }
                }
            }

            for node in textNodes {
                text := node.text
                context := node.name . " " . node.parentName
                if RegExMatch(context, "i)cost|price|limit|max|cap|wave|lvl|level|hp|health|dps|dmg|damage|range|req|shop|store|quest")
                    continue
                mNum := 0
                if RegExMatch(text, "^\+?\s*([\d,]+)$", &mNum) {
                    numVal := Integer(StrReplace(mNum[1], ",", ""))
                    if (result.coins == 0 && numVal > 0 && RegExMatch(context, "i)\bcoins?\b")) {
                        result.coins := numVal
                        foundRewards := true
                    }
                    if (result.gems == 0 && numVal > 0 && RegExMatch(context, "i)\bgems?\b") && numVal <= 500) {
                        result.gems := numVal
                        foundRewards := true
                    }
                    if (result.exp == 0 && RegExMatch(context, "i)\b(?:exp|xp)\b") && numVal >= 50 && numVal <= 2500) {
                        result.exp := numVal
                        foundRewards := true
                    }
                }
            }

            if (!foundRewards && !this.HasResultHeader(textNodes)) {
                result.error := "Result screen not present in PlayerGui"
                return result
            }

            result.available := true
            return result
        } catch as err {
            result.error := err.Message . " (" . err.Extra . " at line " . err.Line . " in " . err.What . ")"
            return result
        } finally {
            DllCall("Kernel32\CloseHandle", "Ptr", processHandle)
        }
    }

    ; Returns the username of the account playing in the running Roblox client.
    static ReadLocalPlayerName(&errText := "") {
        localPlayer := this.OpenLocalPlayer(&processHandle, &off, &errText)
        if !localPlayer
            return ""
        try {
            name := this.ReadInstanceName(processHandle, localPlayer, off)
            if !RegExMatch(name, "^\w{3,20}$") {
                errText := "The Roblox username could not be read"
                return ""
            }
            return name
        } catch as err {
            errText := err.Message
            return ""
        } finally {
            DllCall("Kernel32\CloseHandle", "Ptr", processHandle)
        }
    }

    ; Opens Roblox read-only and resolves the LocalPlayer instance. On success the
    ; caller owns processHandle and must close it; on failure it is already closed.
    static OpenLocalPlayer(&processHandle, &off, &errText) {
        processHandle := 0, off := 0, errText := ""
        processId := ProcessExist("RobloxPlayerBeta.exe")
        if !processId {
            errText := "Roblox process is not running"
            return 0
        }

        offsets := this.LoadOffsets()
        if !IsObject(offsets) {
            errText := "Roblox memory offsets are unavailable"
            return 0
        }

        processHandle := DllCall("Kernel32\OpenProcess", "UInt", 0x410, "Int", false, "UInt", processId, "Ptr")
        if !processHandle {
            errText := "Unable to open Roblox for read-only memory access"
            return 0
        }

        try {
            processVersion := this.GetProcessVersion(processHandle)
            if (processVersion != "" && offsets.Has("Roblox Version") && processVersion != offsets["Roblox Version"]) {
                layoutPath := A_AppData "\Ultimate_Macro\client_layout.txt"
                if (this.UpdateOffsetsOnline(layoutPath)) {
                    newOffsets := this.LoadOffsets(true)
                    if (IsObject(newOffsets))
                        offsets := newOffsets
                }
            }

            if (offsets.Has("Roblox Version") && processVersion != "" && processVersion != offsets["Roblox Version"])
                throw Error("Roblox build mismatch (Proc: " processVersion ", Off: " offsets["Roblox Version"] ")")

            moduleBase := this.GetModuleBase(processId)
            if !moduleBase
                throw Error("Roblox module base was not found")
            if !offsets.Has("Offsets")
                throw Error("Offsets section missing in layout file")
            off := offsets["Offsets"]

            dm := this.GetDataModel(processHandle, moduleBase, off)
            if !dm
                throw Error("Roblox DataModel was not found")

            players := this.FindChild(processHandle, dm, "Players", off)
            if !players
                throw Error("Players service was not found")

            localPlayer := 0
            if (off.Has("Player") && off["Player"].Has("LocalPlayer"))
                localPlayer := this.ReadPtr(processHandle, players + off["Player"]["LocalPlayer"])
            if !this.IsUserPtr(localPlayer) {
                for pChild in this.ReadChildren(processHandle, players, off) {
                    if this.FindChild(processHandle, pChild, "PlayerGui", off) {
                        localPlayer := pChild
                        break
                    }
                }
            }
            if !this.IsUserPtr(localPlayer)
                throw Error("LocalPlayer was not found")
            return localPlayer
        } catch as err {
            errText := err.Message
            DllCall("Kernel32\CloseHandle", "Ptr", processHandle)
            processHandle := 0
            return 0
        }
    }

    static LoadOffsets(forceReload := false) {
        static cachedPath := "", cachedModified := "", cachedOffsets := 0
        appDataLayout := A_AppData "\Ultimate_Macro\client_layout.txt"
        nonameLayout := A_AppData "\TowerDefenseMacro\current\runtime\client_layout.txt"
        bundledLayout := A_WorkingDir "\Resources\client_layout.txt"

        layoutPath := FileExist(appDataLayout) ? appDataLayout : (FileExist(nonameLayout) ? nonameLayout : bundledLayout)
        if (!FileExist(layoutPath)) {
            if this.UpdateOffsetsOnline(appDataLayout)
                layoutPath := appDataLayout
            else
                return 0
        }

        modified := FileGetTime(layoutPath, "M")
        if (!forceReload && layoutPath = cachedPath && modified = cachedModified && IsObject(cachedOffsets))
            return cachedOffsets

        try parsed := JSON.parse(FileRead(layoutPath, "UTF-8"))
        catch
            return 0

        if (!parsed.Has("Roblox Version") || !parsed.Has("Offsets"))
            return 0
        cachedPath := layoutPath
        cachedModified := modified
        cachedOffsets := parsed
        return cachedOffsets
    }

    static UpdateOffsetsOnline(targetPath) {
        static lastFailTick := 0
        if (lastFailTick > 0 && A_TickCount - lastFailTick < 300000)
            return false
        try {
            whr := ComObject("WinHttp.WinHttpRequest.5.1")
            whr.Open("GET", "https://offsets.imtheo.lol/offsets.json", false)
            whr.SetTimeouts(2000, 3000, 3000, 5000)
            whr.Send()
            if (whr.Status = 200) {
                text := whr.ResponseText
                if (InStr(text, "Roblox Version") && InStr(text, "Offsets")) {
                    SplitPath(targetPath, , &outDir)
                    if (outDir != "" && !DirExist(outDir))
                        DirCreate(outDir)
                    if FileExist(targetPath)
                        FileDelete(targetPath)
                    FileAppend(text, targetPath, "UTF-8")
                    lastFailTick := 0
                    return true
                }
            }
        } catch {
        }
        lastFailTick := A_TickCount
        return false
    }

    static GetProcessVersion(processHandle) {
        pathBuffer := Buffer(2048, 0)
        charCount := 1024
        if !DllCall("Kernel32\QueryFullProcessImageNameW", "Ptr", processHandle, "UInt", 0, "Ptr", pathBuffer.Ptr, "UInt*", &charCount, "Int")
            return ""
        imagePath := StrGet(pathBuffer, charCount, "UTF-16")
        return RegExMatch(imagePath, "i)(version-[a-f0-9]{16})", &mVersion) ? StrLower(mVersion[1]) : ""
    }

    static GetModuleBase(processId) {
        snapshot := DllCall("Kernel32\CreateToolhelp32Snapshot", "UInt", 0x18, "UInt", processId, "Ptr")
        if (!snapshot || snapshot = -1)
            return 0

        try {
            entry := Buffer(1080, 0)
            NumPut("UInt", entry.Size, entry, 0)
            if !DllCall("Kernel32\Module32FirstW", "Ptr", snapshot, "Ptr", entry.Ptr, "Int")
                return 0
            loop {
                moduleName := StrGet(entry.Ptr + 48, 256, "UTF-16")
                if (StrLower(moduleName) = "robloxplayerbeta.exe")
                    return NumGet(entry, 24, "Ptr")
                NumPut("UInt", entry.Size, entry, 0)
                if !DllCall("Kernel32\Module32NextW", "Ptr", snapshot, "Ptr", entry.Ptr, "Int")
                    break
            }
            return 0
        } finally {
            DllCall("Kernel32\CloseHandle", "Ptr", snapshot)
        }
    }

    static GetDataModel(processHandle, moduleBase, offsets) {
        if offsets.Has("FakeDataModel") {
            fakeOffsets := offsets["FakeDataModel"]
            fake := this.ReadPtr(processHandle, moduleBase + fakeOffsets["Pointer"])
            if this.IsUserPtr(fake) {
                dm := this.ReadPtr(processHandle, fake + fakeOffsets["RealDataModel"])
                if this.IsUserPtr(dm)
                    return dm
            }
        }

        if offsets.Has("VisualEngine") {
            visualOffsets := offsets["VisualEngine"]
            visual := this.ReadPtr(processHandle, moduleBase + visualOffsets["Pointer"])
            if this.IsUserPtr(visual) {
                fake := this.ReadPtr(processHandle, visual + visualOffsets["FakeDataModel"])
                if this.IsUserPtr(fake) {
                    realDmOffset := offsets.Has("FakeDataModel") ? offsets["FakeDataModel"]["RealDataModel"] : 504
                    dm := this.ReadPtr(processHandle, fake + realDmOffset)
                    if this.IsUserPtr(dm)
                        return dm
                }
            }
        }
        return 0
    }

    static FindChild(processHandle, parent, targetName, offsets) {
        for child in this.ReadChildren(processHandle, parent, offsets) {
            if (StrLower(this.ReadInstanceName(processHandle, child, offsets)) = StrLower(targetName))
                return child
        }
        return 0
    }

    static ReadGuiTexts(processHandle, root, offsets) {
        this._classCache := Map()
        texts := []
        visited := Map()
        stack := [{address: root, depth: 0, parentName: ""}]
        nodesRead := 0
        guiObjOffsets := offsets.Has("GuiObject") ? offsets["GuiObject"] : Map()
        guiTextOffset := guiObjOffsets.Has("Text") ? guiObjOffsets["Text"] : 3640
        screenGuiEnabledOffset := guiObjOffsets.Has("ScreenGui_Enabled") ? guiObjOffsets["ScreenGui_Enabled"] : -1
        visibleOffset := guiObjOffsets.Has("Visible") ? guiObjOffsets["Visible"] : -1

        while (stack.Length && nodesRead < 15000) {
            item := stack.Pop()
            address := item.address
            if (item.depth > 24 || !this.IsUserPtr(address) || visited.Has(address))
                continue
            visited[address] := true
            nodesRead += 1

            nodeName := this.ReadInstanceName(processHandle, address, offsets)
            className := this.ReadClassName(processHandle, address, offsets)
            if (className = "ScreenGui" && screenGuiEnabledOffset >= 0 && !this.ReadByte(processHandle, address + screenGuiEnabledOffset))
                continue
            if (visibleOffset >= 0 && InStr(",Frame,ScrollingFrame,CanvasGroup,TextLabel,TextButton,ImageLabel,ImageButton,", "," className ",") && !this.ReadByte(processHandle, address + visibleOffset))
                continue
            if (className = "TextLabel" || className = "TextButton" || className = "TextBox" || className = "") {
                text := this.ReadRobloxString(processHandle, address + guiTextOffset)
                if (text = "") {
                    textPtr := this.ReadPtr(processHandle, address + guiTextOffset)
                    if this.IsUserPtr(textPtr)
                        text := this.ReadRobloxString(processHandle, textPtr)
                }
                if (text != "")
                    texts.Push({text: text, name: nodeName, parentName: item.parentName})
            }

            children := this.ReadChildren(processHandle, address, offsets)
            for child in children
                stack.Push({address: child, depth: item.depth + 1, parentName: nodeName})
        }
        return texts
    }

    static ReadChildren(processHandle, instance, offsets) {
        if !offsets.Has("Instance")
            return []
        instanceOffsets := offsets["Instance"]
        vectorAddress := instance + instanceOffsets["ChildrenStart"]
        endOffset := instanceOffsets["ChildrenEnd"]
        start := this.ReadPtr(processHandle, vectorAddress)
        finish := this.ReadPtr(processHandle, vectorAddress + endOffset)
        children := this.ReadChildrenSpan(processHandle, start, finish)
        if (children.Length)
            return children

        if (this.IsUserPtr(start) && finish == start)
            return []

        vector := start
        if this.IsUserPtr(vector) {
            start := this.ReadPtr(processHandle, vector)
            finish := this.ReadPtr(processHandle, vector + endOffset)
            return this.ReadChildrenSpan(processHandle, start, finish)
        }
        return []
    }

    static ReadChildrenSpan(processHandle, start, finish) {
        if (!this.IsUserPtr(start) || !this.IsUserPtr(finish) || finish <= start)
            return []
        byteCount := finish - start
        if (byteCount > 65536)
            return []

        step := (Mod(byteCount, 16) == 0 && byteCount >= 16) ? 16 : A_PtrSize
        count := byteCount // step
        if (count < 1 || count > 4096)
            return []

        memBuf := Buffer(byteCount, 0)
        bytesRead := 0
        if !DllCall("Kernel32\ReadProcessMemory", "Ptr", processHandle, "Ptr", start, "Ptr", memBuf.Ptr, "UPtr", byteCount, "UPtr*", &bytesRead, "Int") || bytesRead != byteCount
            return []

        children := []
        loop count {
            child := NumGet(memBuf, (A_Index - 1) * step, "Ptr")
            if this.IsUserPtr(child)
                children.Push(child)
        }
        return children
    }

    static ReadInstanceName(processHandle, instance, offsets) {
        if !offsets.Has("Instance")
            return ""
        instanceOffsets := offsets["Instance"]
        nameObj := instance + instanceOffsets["NameContainer"]
        name := this.ReadRobloxString(processHandle, nameObj)
        if (name != "")
            return name

        container := this.ReadPtr(processHandle, nameObj)
        if this.IsUserPtr(container) {
            nameObj := container + instanceOffsets["Name"]
            name := this.ReadRobloxString(processHandle, nameObj)
            if (name != "")
                return name
            namePtr := this.ReadPtr(processHandle, nameObj)
            if this.IsUserPtr(namePtr)
                return this.ReadRobloxString(processHandle, namePtr)
        }
        return ""
    }

    static ReadClassName(processHandle, instance, offsets) {
        if !offsets.Has("Instance")
            return ""
        instanceOffsets := offsets["Instance"]
        descriptor := this.ReadPtr(processHandle, instance + instanceOffsets["ClassDescriptor"])
        if !this.IsUserPtr(descriptor)
            return ""
        hasCache := this.HasOwnProp("_classCache") && IsObject(this._classCache)
        if (hasCache && this._classCache.Has(descriptor))
            return this._classCache[descriptor]

        classNameObj := descriptor + instanceOffsets["ClassName"]
        name := this.ReadRobloxString(processHandle, classNameObj)
        if (name = "") {
            namePtr := this.ReadPtr(processHandle, classNameObj)
            if this.IsUserPtr(namePtr)
                name := this.ReadRobloxString(processHandle, namePtr)
        }
        if (hasCache)
            this._classCache[descriptor] := name
        return name
    }

    static ReadRobloxString(processHandle, stringObject) {
        if !this.IsUserPtr(stringObject)
            return ""
        length := this.ReadInt(processHandle, stringObject + 0x10)
        if (length < 1 || length > 2048)
            return ""

        dataAddress := length > 15 ? this.ReadPtr(processHandle, stringObject) : stringObject
        if !this.IsUserPtr(dataAddress)
            return ""
        memBuf := Buffer(length + 1, 0)
        bytesRead := 0
        if !DllCall("Kernel32\ReadProcessMemory", "Ptr", processHandle, "Ptr", dataAddress, "Ptr", memBuf.Ptr, "UPtr", length, "UPtr*", &bytesRead, "Int") || bytesRead != length
            return ""
        return StrGet(memBuf, length, "UTF-8")
    }

    static ReadPtr(processHandle, address) {
        static memBuf := Buffer(A_PtrSize, 0)
        if !this.IsUserPtr(address)
            return 0
        bytesRead := 0
        if !DllCall("Kernel32\ReadProcessMemory", "Ptr", processHandle, "Ptr", address, "Ptr", memBuf.Ptr, "UPtr", A_PtrSize, "UPtr*", &bytesRead, "Int") || bytesRead != A_PtrSize
            return 0
        return NumGet(memBuf, 0, "Ptr")
    }

    static ReadByte(processHandle, address) {
        static memBuf := Buffer(1, 0)
        if !this.IsUserPtr(address)
            return 0
        bytesRead := 0
        if !DllCall("Kernel32\ReadProcessMemory", "Ptr", processHandle, "Ptr", address, "Ptr", memBuf.Ptr, "UPtr", 1, "UPtr*", &bytesRead, "Int") || bytesRead != 1
            return 0
        return NumGet(memBuf, 0, "UChar")
    }

    static ReadInt(processHandle, address) {
        static memBuf := Buffer(4, 0)
        if !this.IsUserPtr(address)
            return 0
        bytesRead := 0
        if !DllCall("Kernel32\ReadProcessMemory", "Ptr", processHandle, "Ptr", address, "Ptr", memBuf.Ptr, "UPtr", 4, "UPtr*", &bytesRead, "Int") || bytesRead != 4
            return 0
        return NumGet(memBuf, 0, "Int")
    }

    static IsUserPtr(address) => address >= 0x10000 && address <= 0x00007FFFFFFFFFFF

    static HasResultHeader(nodes) {
        for item in nodes {
            text := IsObject(item) ? item.text : item
            name := IsObject(item) ? item.name : ""
            if RegExMatch(text, "i)\btriumph\b|\byou\s+lost\b|\bdefeat(?:ed)?\b") || RegExMatch(name, "i)\btriumph\b|\bdefeat\b|\bgameover\b")
                return true
        }
        return false
    }
}
