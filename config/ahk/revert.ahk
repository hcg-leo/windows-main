#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
#MaxThreadsBuffer True
DetectHiddenWindows true
plain := false

#Escape:: {
    global plain := !plain
    plain ? Default() : Run('"' A_AhkPath '" ui.ahk', A_ScriptDir)
}

Tray() => DllCall("FindWindow", "str", "Shell_TrayWnd", "ptr", 0, "ptr")

Default() {
    for hwnd in WinGetList(A_ScriptDir "\ui.ahk ahk_class AutoHotkey") {
        pid := WinGetPID(hwnd)
        try PostMessage(0x10,,,, hwnd)
        if ProcessWaitClose(pid, 1)
            ProcessClose(pid), ProcessWaitClose(pid, 1)
    }
    if !Tray()
        Run("explorer.exe")
    while !Tray() && A_Index < 100
        Sleep(50)
    NumPut("uint", 48, data := Buffer(48, 0)), NumPut("ptr", Tray(), data, 8)
    DllCall("shell32\SHAppBarMessage", "uint", 10, "ptr", data)
    try WinSetExStyle("-0x20", Tray()), WinSetTransparent("Off", Tray())
    popup := 0
    while popup := DllCall("FindWindowEx", "ptr", 0, "ptr", popup, "str", "XamlExplorerHostIslandWindow", "ptr", 0, "ptr")
        if WinGetExStyle(popup) & 0x8000000
            WinSetTransparent("Off", popup)
}
