#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
SetWinDelay -1
SetKeyDelay -1
SendMode "Event"
Thread "Interrupt", 0
ProcessSetPriority "High"

#q::WinActive("ahk_class Progman") || WinClose("A")
#w::WinGetMinMax("A") = 1 ? WinRestore("A") : WinMaximize("A")
#s::SendLevel(1), Send("#+{Right}")
#Enter::Terminal()
#+t::Task()
#HotIf WinActive("ahk_exe librewolf.exe")
$^w::return
$^q::Send("^w")
#HotIf
~LWin::Interface() && Mask()
~LWin Up::(A_PriorKey = "LWin") && (hwnd := Interface()) && PostMessage(0x8002,,,, hwnd)

Loop 4 {
    Hotkey("#" A_Index, Desktop.Bind(A_Index, 9))
    Hotkey("#+" A_Index, Desktop.Bind(A_Index, 10))
}

Ready()
try Loop 4 {
    DllCall("combase\WindowsCreateString", "wstr", String(A_Index), "uint", 1, "ptr*", &name := 0)
    ComCall(16, Manager(), "ptr", Target(A_Index), "ptr", name)
    DllCall("combase\WindowsDeleteString", "ptr", name)
}
Spare.Start()

Terminal() {
    open := Map(), tries := 0
    for hwnd in WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS")
        open[hwnd] := true
    Run("wt.exe", A_Desktop)
    SetTimer(Raise, 30)

    Raise() {
        for hwnd in WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS") {
            if !open.Has(hwnd) {
                SetTimer(Raise, 0)
                try Focus(hwnd)
                return
            }
        }
        if ++tries > 300
            SetTimer(Raise, 0)
    }
}

Task() {
    Run("obsidian://task?vault=obsidian"), Spare.Give(2)
    if hwnd := WinWait("ahk_exe Obsidian.exe",, 10)
        Focus(hwnd)
}

Mask() {
    from := A_TickCount
    while !(DllCall("GetAsyncKeyState", "int", 0x5B, "short") & 0x8000) && A_TickCount - from < 30
        continue
    Strike(0xE8)
}

Interface() {
    DetectHiddenWindows true
    return WinExist(A_ScriptDir "\ui.ahk ahk_class AutoHotkey")
}

#Include desktop.ahk
#Include spare.ahk
