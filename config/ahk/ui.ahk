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
        Square(hwnd), Bare(hwnd)
DetectHiddenWindows false
Ready(), Buds.Start(), Media.Start(), Study.Check(), Bar.Start(), Level.Start(), Launcher.Start()
Loop 9
    Hotkey("!" A_Index, ObjBindMethod(Bar, "Jump", A_Index))
DllCall("SetWinEventHook", "uint", 3, "uint", 6, "ptr", 0, "ptr", CallbackCreate(Front, "F"), "uint", 0, "uint", 0, "uint", 2, "ptr")

Front(hook, event, hwnd, *) {
    if event = 3 || event = 6
        Square(hwnd), SetTimer(Square.Bind(hwnd), -300)
    if event = 3 {
        Bar.Changed(), Launcher.Keep(), Bare(hwnd)
        if hwnd = Tray()
            SetTimer(Settle, -1)
    }
}

Settle() => DllCall("GetForegroundWindow", "ptr") = Tray() && FocusTop()

Welcome(hwnd) {
    front := DllCall("GetForegroundWindow", "ptr")
    if front = hwnd || !Bar.Shown(hwnd, 0, true)
        return
    try empty := !front || WinGetClass(front) ~= "^(Shell_TrayWnd|Progman|WorkerW)$"
    catch
        empty := true
    if empty || front = Launcher.back && A_TickCount < Launcher.fresh
        Focus(hwnd)
}

Bare(hwnd) {
    try {
        style := WinGetStyle(hwnd)
        if style & 0x40020000 != 0x20000 || (state := WinGetMinMax(hwnd)) = -1 || !Bar.Shown(hwnd, 2, true)
            return
        if style & 0xC00000 != 0xC00000
            return Mine(hwnd) && (Track(hwnd), state && Fit(hwnd))
        WinGetPos(&x, &y, &wide, &tall, hwnd), WinGetClientPos(&left, &top, &across, &down, hwnd)
        if top - y < 20
            return
        Track(hwnd), DllCall("SetProp", "ptr", hwnd, "str", "bare", "ptr", 1)
        for wait in [60, 300, 1000]
            SetTimer(Fill.Bind(hwnd, across, down), -wait)
        inner := WinGetClass(hwnd) ~= "^(Qt|GLFW)"
        WinSetStyle("-0x80C40000", hwnd), room := Area(hwnd)
        if inner && state {
            NumPut("uint", 44, plan := Buffer(44, 0)), DllCall("GetWindowPlacement", "ptr", hwnd, "ptr", plan)
            wide := Min(NumGet(plan, 36, "int") - NumGet(plan, 28, "int") + across - wide, (room[3] - room[1]) * 3 // 4)
            tall := Min(NumGet(plan, 40, "int") - NumGet(plan, 32, "int") + down - tall, (room[4] - room[2]) * 3 // 4)
            x := room[5] + (room[3] - room[1] - wide) // 2, y := room[6] + (room[4] - room[2] - tall) // 2
            for i, edge in [x, y, x + wide, y + tall]
                NumPut("int", edge, plan, 24 + 4 * i)
            DllCall("SetWindowPlacement", "ptr", hwnd, "ptr", plan)
        }
        if state
            return Fit(hwnd)
        if inner
            return Place(hwnd, left, top, left + across, top + down)
        Place(hwnd, Max(x, room[1]), Max(y, room[2]), Min(x + wide, room[3]), Min(y + tall, room[4]))
    }
}

Fill(hwnd, across, down) {
    try {
        WinGetPos(,, &wide, &tall, DllCall("GetWindow", "ptr", hwnd, "uint", 5, "ptr"))
        if wide != across || tall != down || (state := WinGetMinMax(hwnd)) = -1
            return
        WinGetClientPos(,, &wide, &tall, hwnd)
        if wide != across || tall != down
            PostMessage(5, state ? 2 : 0, wide | tall << 16,, hwnd)
    }
}

Moved(hook, event, hwnd, object, child, *) {
    if object || child
        return
    try {
        style := WinGetStyle(hwnd)
        if style & 0x40C20000 = 0xC20000
            Bare(hwnd)
        else if style & 0x41C20000 = 0x1020000 && Mine(hwnd)
            Fit(hwnd)
    }
}

Mine(hwnd) => DllCall("GetProp", "ptr", hwnd, "str", "bare", "ptr")

Track(hwnd) {
    static hooks := Map(), watch := CallbackCreate(Moved, "F")
    if !hooks.Has(pid := WinGetPID(hwnd))
        hooks[pid] := DllCall("SetWinEventHook", "uint", 0x800B, "uint", 0x800B, "ptr", 0, "ptr", watch, "uint", pid, "uint", 0, "uint", 2, "ptr")
}

Area(hwnd) {
    NumPut("uint", 40, info := Buffer(40, 0)), DllCall("GetMonitorInfo", "ptr", DllCall("MonitorFromWindow", "ptr", hwnd, "uint", 2, "ptr"), "ptr", info)
    return [NumGet(info, 20, "int"), NumGet(info, 24, "int"), NumGet(info, 28, "int"), NumGet(info, 32, "int"), NumGet(info, 4, "int"), NumGet(info, 8, "int")]
}

Fit(hwnd) {
    room := Area(hwnd), WinGetPos(&x, &y, &wide, &tall, hwnd)
    if x != room[1] || y != room[2] || x + wide != room[3] || y + tall != room[4]
        Place(hwnd, room[1], room[2], room[3], room[4])
}

Place(hwnd, x, y, right, bottom) => DllCall("SetWindowPos", "ptr", hwnd, "ptr", 0, "int", x, "int", y, "int", right - x, "int", bottom - y, "uint", 0x4034)

Square(hwnd) => DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 33, "int*", 1, "int", 4)

#Include desktop.ahk
#Include bar.ahk
#Include buds.ahk
#Include media.ahk
#Include study.ahk
#Include level.ahk
#Include launcher.ahk
