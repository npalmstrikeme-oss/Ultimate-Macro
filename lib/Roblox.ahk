getRobloxPos(&x := "", &y := "", &width := "", &height := "", hwnd := "") {
    static buf := Buffer(16, 0)
    if (!hwnd)
        hwnd := GetRobloxHWND()
    x := 0, y := 0, width := 0, height := 0
    if (!hwnd)
        return
    if !DllCall("GetClientRect", "UPtr", hwnd, "Ptr", buf)
        return
    width := NumGet(buf, 8, "Int")
    height := NumGet(buf, 12, "Int")
}

GetRobloxClientOrigin(&ox := 0, &oy := 0, hwnd := 0) {
    static pt := Buffer(8, 0)
    ox := 0, oy := 0
    if (!hwnd)
        hwnd := GetRobloxHWND()
    if (!hwnd)
        return false
    NumPut("Int", 0, "Int", 0, pt)
    if (!DllCall("User32\ClientToScreen", "Ptr", hwnd, "Ptr", pt))
        return false
    ox := NumGet(pt, 0, "Int")
    oy := NumGet(pt, 4, "Int")
    return true
}

GetRobloxHWND()
{
	if (hwnd := WinExist("Roblox ahk_exe RobloxPlayerBeta.exe"))
		return hwnd
	else if (WinExist("Roblox ahk_exe ApplicationFrameHost.exe"))
    {
        try
            hwnd := ControlGetHwnd("ApplicationFrameInputSinkWindow1")
        catch TargetError
		    hwnd := 0
        return hwnd
    }
	else
		return 0
}

ActivateRoblox()
{
    hwnd := WinExist("Roblox ahk_exe RobloxPlayerBeta.exe")
    if (!hwnd)
        hwnd := WinExist("Roblox ahk_exe ApplicationFrameHost.exe")
    if (!hwnd)
        return 0
    try {
        if (WinGetMinMax("ahk_id " hwnd) = -1)
            WinRestore("ahk_id " hwnd)
        if (WinActive("ahk_id " hwnd))
            return 1

        DllCall("User32\AllowSetForegroundWindow", "Int", -1)
        fgHwnd := DllCall("User32\GetForegroundWindow", "Ptr")
        fgTid := fgHwnd ? DllCall("User32\GetWindowThreadProcessId", "Ptr", fgHwnd, "Ptr", 0, "UInt") : 0
        curTid := DllCall("Kernel32\GetCurrentThreadId", "UInt")
        rbxTid := DllCall("User32\GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")

        attachedFg := (fgTid && fgTid != curTid) ? DllCall("User32\AttachThreadInput", "UInt", curTid, "UInt", fgTid, "Int", 1) : 0
        attachedRbx := (rbxTid && rbxTid != curTid) ? DllCall("User32\AttachThreadInput", "UInt", curTid, "UInt", rbxTid, "Int", 1) : 0
        try {
            DllCall("User32\BringWindowToTop", "Ptr", hwnd)
            DllCall("User32\SetForegroundWindow", "Ptr", hwnd)
            WinActivate("ahk_id " hwnd)
        } finally {
            if (attachedRbx)
                DllCall("User32\AttachThreadInput", "UInt", curTid, "UInt", rbxTid, "Int", 0)
            if (attachedFg)
                DllCall("User32\AttachThreadInput", "UInt", curTid, "UInt", fgTid, "Int", 0)
        }

        if (!WinActive("ahk_id " hwnd)) {
            SendEvent("{LAlt down}{LAlt up}")
            WinActivate("ahk_id " hwnd)
            WinWaitActive("ahk_id " hwnd,, 0.4)
        }
        return WinActive("ahk_id " hwnd) ? 1 : 0
    } catch {
        return 0
    }
}
