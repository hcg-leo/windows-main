#Requires AutoHotkey v2.0
#SingleInstance Force

#q::WinClose("A")

#w::WinMaximize("A")

#1::MoveToMonitor(2)

#2::SnapHalf("Left")

#3::SnapHalf("Right")

#Enter::Run("powershell.exe", A_Desktop)

SnapHalf(side) {
    win := "A"
    if WinGetMinMax(win) = 1
        WinRestore(win)

    mon := MonitorGetPrimary()
    MonitorGetWorkArea(mon, &L, &T, &R, &B)

    halfW := (R - L) // 2
    h := B - T
    x := (side = "Left") ? L : L + halfW

    WinMove(x, T, halfW, h, win)
}

MoveToMonitor(idx) {
    win := "A"
    if (MonitorGetCount() < idx)
        return

    if WinGetMinMax(win) = 1
        WinRestore(win)

    MonitorGetWorkArea(idx, &L, &T, &R, &B)
    WinGetPos(&x, &y, &w, &h, win)

    newX := L + ((R - L) - w) // 2
    newY := T + ((B - T) - h) // 2

    WinMove(newX, newY, w, h, win)
}
