#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
SetWinDelay -1

#q::WinActive("ahk_class Progman") || WinClose("A")
#w::WinGetMinMax("A") = 1 ? WinRestore("A") : WinMaximize("A")
#Enter::Run("wt.exe", A_Desktop)

Loop 5 {
    Hotkey("#" A_Index, Desktop.Bind(A_Index, 9))
    Hotkey("#+" A_Index, Desktop.Bind(A_Index, 10))
}

try Loop 5 {
    DllCall("combase\WindowsCreateString", "wstr", String(A_Index), "uint", 1, "ptr*", &name := 0)
    ComCall(16, Manager(), "ptr", Target(A_Index), "ptr", name)
    DllCall("combase\WindowsDeleteString", "ptr", name)
}

Manager() {
    static manager := ComObjQuery(ComObject("{C2F03A33-21F5-47FA-B4BB-156362A2F239}", "{6D5140C1-7436-11CE-8034-00AA006009FA}"),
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

Desktop(n, action, *) {
    try ComCall(action, Manager(), "ptr", Target(n))
    catch
        return Send("^#{Left 4}" (n > 1 ? "^#{Right " (n - 1) "}" : ""))
    if action = 9
        FocusTop()
}

FocusTop() {
    for hwnd in WinGetList(,, "Program Manager") {
        DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "int", 14, "int*", &hidden := 0, "int", 4)
        if !hidden && WinGetTitle(hwnd) != "" && WinGetMinMax(hwnd) != -1 && !(WinGetExStyle(hwnd) & 0x80)
            return DllCall("SetForegroundWindow", "ptr", hwnd)
    }
    WinActivate("ahk_class Progman")
}

active := WinExist("A")
DllCall("SetWinEventHook", "uint", 3, "uint", 6, "ptr", 0, "ptr", CallbackCreate(Front, "F"), "uint", 0, "uint", 0, "uint", 2, "ptr")
for hwnd in WinGetList()
    Frame(hwnd)

Front(hook, event, hwnd, *) {
    global active
    if event = 6
        return Frame(hwnd, 0x6a564c)
    if event != 3
        return
    last := active, active := hwnd
    Frame(last), Frame(hwnd)
    for wait in [150, 600]
        SetTimer(Frame.Bind(hwnd), -wait)
}

Frame(hwnd, border := hwnd = active ? 0x6a564c : 0x52423b) {
    colours := Map(33, 1, 34, border)
    try if WinGetClass(hwnd) != "CabinetWClass"
        colours[35] := 0x40342e, colours[36] := 0xe9ded8
    for attribute, value in colours
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", attribute, "int*", value, "int", 4)
}
