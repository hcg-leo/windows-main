#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
SetWinDelay -1
SetKeyDelay -1
SendMode "Event"
Thread "Interrupt", 0
ProcessSetPriority "High"
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")

OnMessage(0x8002, (*) => Launcher.Toggle())
DetectHiddenWindows true
for hwnd in WinGetList()
    if DllCall("IsWindowVisible", "ptr", hwnd)
        Square(hwnd)
DetectHiddenWindows false
Ready(), Buds.Start(), Bar.Start(), Launcher.Start()
Loop 9
    Hotkey("!" A_Index, ObjBindMethod(Bar, "Jump", A_Index))
DllCall("SetWinEventHook", "uint", 3, "uint", 6, "ptr", 0, "ptr", CallbackCreate(Front, "F"), "uint", 0, "uint", 0, "uint", 2, "ptr")

Front(hook, event, hwnd, *) {
    if event = 3 || event = 6
        Square(hwnd), SetTimer(Square.Bind(hwnd), -300)
    if event = 3
        Bar.Changed(), Launcher.Keep()
}

Square(hwnd) => DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 33, "int*", 1, "int", 4)

Grow(hwnd) {
    static last := 0, limit := 0
    if hwnd = last && A_TickCount > limit
        return
    try {
        name := WinGetProcessName(hwnd)
        if name = "WindowsTerminal.exe" || WinGetMinMax(hwnd) || WinGetExStyle(hwnd) & 8 || !Large(hwnd)
            return
        if !(WinGetClass(hwnd) ~= "^(CabinetWClass|ApplicationFrameWindow)$")
            for other in WinGetList("ahk_exe " name)
                if other != hwnd && Large(other)
                    return
        WinMaximize(hwnd)
        if hwnd != last
            last := hwnd, limit := A_TickCount + 400
    }
}

Large(hwnd) => WinGetStyle(hwnd) & 0x50000 = 0x50000 && Bar.Shown(hwnd, 2)

#Include desktop.ahk
#Include bar.ahk
#Include buds.ahk
#Include launcher.ahk
