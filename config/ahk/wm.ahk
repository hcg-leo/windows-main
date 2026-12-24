#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
SendMode "Input"
SetWinDelay -1

#q::WinClose("A")
#w::WinGetMinMax("A") = 1 ? WinRestore("A") : WinMaximize("A")
#Enter::Run("wt.exe", A_Desktop)

Loop 9 {
    Hotkey("#" A_Index, GoDesktop.Bind(A_Index))
    Hotkey("#+" A_Index, MoveWindow.Bind(A_Index))
}

GoDesktop(n, *) => Send("^#{Left 10}" (n > 1 ? "^#{Right " (n - 1) "}" : ""))

MoveWindow(n, *) {
    if !(hwnd := WinExist("A"))
        return
    WinSetExStyle("+0x80", hwnd)
    GoDesktop(n)
    Sleep(250)
    WinSetExStyle("-0x80", hwnd)
    WinActivate(hwnd)
}

DllCall("RegisterShellHookWindow", "ptr", A_ScriptHwnd)
OnMessage(DllCall("RegisterWindowMessage", "str", "SHELLHOOK", "uint"), FocusChanged)
PaintExplorer()

FocusChanged(event, *) {
    if event = 1 || event = 4 || event = 0x8004 {
        SetTimer(PaintExplorer, -40)
        SetTimer(PaintExplorerAgain, -400)
    }
}

PaintExplorer() {
    for hwnd in WinGetList("ahk_class CabinetWClass")
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 35, "int*", 0x40342e, "int", 4)
}

PaintExplorerAgain() => PaintExplorer()
