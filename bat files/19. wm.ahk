#Requires AutoHotkey v2.0
#SingleInstance Force

#q::WinClose("A")

#w:: {
    if WinGetMinMax("A") = 1
        WinRestore("A")
    else
        WinMaximize("A")
}

#f::WinSetAlwaysOnTop(-1, "A")

#1::SnapToMainHalf(0)

#2::SnapToMainHalf(1)

SnapToMainHalf(side) {
    primary := MonitorGetPrimary()
    MonitorGetWorkArea(primary, &L, &T, &R, &B)
    w := (R - L) // 2
    h := B - T
    x := L + side * w
    WinRestore("A")
    WinMove(x, T, w, h, "A")
}