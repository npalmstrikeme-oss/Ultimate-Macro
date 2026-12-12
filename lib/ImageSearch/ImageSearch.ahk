#Requires AutoHotkey v2.0

#Include %A_LineFile%/../../Gdip_All.ahk
#Include %A_LineFile%/../../Gdip_ImageSearch.ahk
#Include %A_LineFile%/../../Roblox.ahk

AdvImageSearch(templatePath, ax := 0, ay := 0, aw := 0, ah := 0, minScale := 0.0, maxScale := 0.0, scaleStep := 0.05) {
    static hOpenCV := 0
    static hModule := 0
    static isInitialized := false
    static useFallback := false

    if (!isInitialized) {
        SplitPath(A_LineFile, , &dir)
        opencvPath := dir "\opencv_world500.dll"
        dllPath := dir "\image_search.dll"

        if (!FileExist(opencvPath) || !FileExist(dllPath)) {
            useFallback := true
        } else {
            DllCall("Kernel32.dll\SetDllDirectory", "Str", dir)
            
            hOpenCV := DllCall("LoadLibrary", "Str", opencvPath, "Ptr")
            hModule := DllCall("LoadLibrary", "Str", dllPath, "Ptr")
            
            DllCall("Kernel32.dll\SetDllDirectory", "Ptr", 0)
            
            if (!hOpenCV || !hModule) {
                useFallback := true
                if (hOpenCV) {
                    DllCall("FreeLibrary", "Ptr", hOpenCV)
                    hOpenCV := 0
                }
                if (hModule) {
                    DllCall("FreeLibrary", "Ptr", hModule)
                    hModule := 0
                }
            }
        }
        isInitialized := true
    }

    rbxHwnd := GetRobloxHWND()
    if (!rbxHwnd)
        return {status: "error", message: "Roblox window not found", score: 0}

    try {
        WinGetClientPos(&xC, &yC, &widthC, &heightC, "ahk_id " rbxHwnd)
    } catch {
        return {status: "error", message: "Roblox window not accessible", score: 0}
    }
    if (widthC <= 0 || heightC <= 0)
        return {status: "error", message: "Roblox window minimized or invalid size", score: 0}

    baseScale := heightC / 1009

    if (minScale > 0.0 && maxScale > minScale) {
        if (maxScale < baseScale) {
            shift := baseScale + 0.1 - maxScale
            minScale += shift
            maxScale += shift
        } else if (minScale > baseScale) {
            shift := minScale - Max(0.25, baseScale - 0.1)
            minScale -= shift
            maxScale -= shift
        }
    }

    if (maxScale == 0.0) {
        maxScale := baseScale + 0.1
    }

    if (minScale == 0.0) {
        minScale := Max(0.25, baseScale - 0.1)
    }
    
    if (maxScale <= 1.0) {
        maxScale := 1.05
    }

    static structResult := Buffer(28, 0)
    static fallbackToken := 0

    if (!useFallback) {
        DllCall("ntdll\RtlZeroMemory", "Ptr", structResult, "UPtr", 28)

        try {
            DllCall("image_search.dll\AdvancedImageSearch", 
                "AStr", templatePath, 
                "Int", xC, "Int", yC, "Int", widthC, "Int", heightC,
                "Int", ax, "Int", ay, "Int", aw, "Int", ah,
                "Float", Float(minScale), "Float", Float(maxScale), "Float", Float(scaleStep),
                "Ptr", structResult,
                "Cdecl")
                
            status := NumGet(structResult, 0, "Int")
            score  := NumGet(structResult, 4, "Float")
            x      := NumGet(structResult, 8, "Int")
            y      := NumGet(structResult, 12, "Int")
            w      := NumGet(structResult, 16, "Int")
            h      := NumGet(structResult, 20, "Int")
            scale  := NumGet(structResult, 24, "Float")
            
            if ((status == 1 || status == 2) && score >= 0.0) {
                return {
                    status: "success", 
                    score: Round(Float(score), 4), 
                    x: Integer(x), 
                    y: Integer(y), 
                    w: Integer(w), 
                    h: Integer(h), 
                    scale: Round(Float(scale), 4), 
                    message: "success"
                }
            } else if (status == 3 || status == 4) {
                return {
                    status: "success", 
                    score: Round(Float(score), 4), 
                    x: Integer(x), 
                    y: Integer(y), 
                    w: Integer(w), 
                    h: Integer(h), 
                    scale: Round(Float(scale), 4), 
                    message: "success"
                }
            } else {
                errMsg := "error! code: " status
                return {status: "error", code: status, message: errMsg, score: score}
            }
            
        } catch Error as err {
            useFallback := true
            if (hOpenCV) {
                DllCall("FreeLibrary", "Ptr", hOpenCV)
                hOpenCV := 0
            }
            if (hModule) {
                DllCall("FreeLibrary", "Ptr", hModule)
                hModule := 0
            }
        }
    }
    
    if (useFallback) {
        if (!fallbackToken)
            fallbackToken := Gdip_Startup()
        if (!fallbackToken)
            return {status: "error", message: "GDI+ failed to start", score: 0}

        pBitmapHaystack := Gdip_BitmapFromScreen(xC "|" yC "|" widthC "|" heightC)
        pBitmapTemplate := Gdip_CreateBitmapFromFile(templatePath)
        
        if (!pBitmapHaystack || pBitmapHaystack <= 0 || !pBitmapTemplate || pBitmapTemplate <= 0) {
            if (pBitmapHaystack > 0)
                Gdip_DisposeImage(pBitmapHaystack)
            if (pBitmapTemplate > 0)
                Gdip_DisposeImage(pBitmapTemplate)
            return {status: "error", message: "GDI+ failed to load images", score: 0}
        }
        
        Gdip_GetImageDimensions(pBitmapTemplate, &tW, &tH)
        
        searchX1 := Max(0, Integer(ax))
        searchY1 := Max(0, Integer(ay))
        searchX2 := Min(widthC, (aw == 0) ? widthC : Integer(ax + aw))
        searchY2 := Min(heightC, (ah == 0) ? heightC : Integer(ay + ah))
        
        bestResult := {
            status: "error", 
            message: "image not found via gdip (gdip used as dll call fallback)", 
            score: 0
        }
        outputList := ""
        
        if (searchX2 > searchX1 && searchY2 > searchY1) {
            result := Gdip_ImageSearch(
                pBitmapHaystack, 
                pBitmapTemplate, 
                &outputList, 
                searchX1, 
                searchY1, 
                searchX2, 
                searchY2,
                40
            )
            
            if (result > 0 && outputList != "") {
                firstMatch := StrSplit(StrSplit(outputList, "`n")[1], ",")
                sX := Integer(firstMatch[1])
                sY := Integer(firstMatch[2])
                
                centerX := sX + Integer(tW / 2)
                centerY := sY + Integer(tH / 2)
                
                bestResult := {
                    status: "success",
                    score: 1.0,
                    x: Integer(centerX),
                    y: Integer(centerY),
                    w: Integer(tW),
                    h: Integer(tH),
                    scale: 1.0,
                    message: "success (Gdip fallback)"
                }
            }
        }
        
        Gdip_DisposeImage(pBitmapHaystack)
        Gdip_DisposeImage(pBitmapTemplate)
        
        return bestResult
    }
    
    return {status: "error", message: "Unknown error occurred", score: 0}
}