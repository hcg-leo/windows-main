Spares() => ["librewolf", "obsidian"]

Manager(fresh := false) {
    static manager := 0
    if fresh || !manager
        manager := ComObjQuery(ComObject("{C2F03A33-21F5-47FA-B4BB-156362A2F239}", "{6D5140C1-7436-11CE-8034-00AA006009FA}"),
            "{C5E0CDCA-7B6E-41B2-9FC4-D93975CC467B}", "{53F5CA0B-158F-4124-900C-057158060B27}")
    return manager
}

Target(n) {
    DllCall("ole32\CLSIDFromString", "wstr", "{3F07F4BE-B107-441A-AF0F-39D82529072C}", "ptr", kind := Buffer(16))
    Loop {
        ComCall(7, Manager(), "ptr*", list := ComValue(13, 0))
        ComCall(3, list, "uint*", &count := 0)
        if count >= n
            break
        ComCall(11, Manager(), "ptr*", ComValue(13, 0))
    }
    ComCall(4, list, "uint", n - 1, "ptr", kind, "ptr*", found := ComValue(13, 0))
    return found
}

Current() {
    key := "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VirtualDesktops"
    return (InStr(RegRead(key, "VirtualDesktopIDs", ""), RegRead(key, "CurrentVirtualDesktop", "none")) - 1) // 32 + 1
}

Desktop(n, action, *) {
    static want := 0
    want := action = 9 ? n : 0
    try ComCall(action, Manager(), "ptr", Target(n))
    catch
        try Manager(true), ComCall(action, Manager(), "ptr", Target(n))
        catch
            return Send("^#{Left 3}" (n > 1 ? "^#{Right " (n - 1) "}" : ""))
    if action = 9
        FocusTop(), SetTimer(Stay, -100)

    Stay() {
        if want = n && Current() != n
            try ComCall(9, Manager(), "ptr", Target(n)), FocusTop()
    }
}

Tray() => DllCall("FindWindow", "str", "Shell_TrayWnd", "ptr", 0, "ptr")

Ready() {
    Loop 2400 {
        try if Tray() && Manager()
            return true
        Sleep(25)
    }
}

Strike(key) {
    for up in [0, 2]
        DllCall("keybd_event", "uchar", key, "uchar", 0, "uint", up, "uptr", 0xFFC3D44F)
}

Focus(hwnd) {
    if !WinExist("ahk_id " hwnd)
        return
    if WinGetMinMax(hwnd) = -1
        WinRestore(hwnd)
    Loop 4 {
        DllCall("SetForegroundWindow", "ptr", hwnd)
        if DllCall("GetForegroundWindow", "ptr") = hwnd
            return true
        Strike(0xE8), Sleep(10)
    }
}

FocusTop() {
    for hwnd in WinGetList(,, "Program Manager") {
        DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "int", 14, "int*", &hidden := 0, "int", 4)
        if !hidden && DllCall("IsWindowVisible", "ptr", hwnd) && WinGetTitle(hwnd) != "" && WinGetMinMax(hwnd) != -1 && !(WinGetExStyle(hwnd) & 0x80)
            return DllCall("SetForegroundWindow", "ptr", hwnd)
    }
    Focus(WinExist("ahk_class Progman"))
}
