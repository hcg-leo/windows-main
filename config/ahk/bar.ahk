class Nord {
    static bg := 0x2e3440, line := 0x3b4252, press := 0x434c5e, faint := 0x7b88a1
    static edge := 0x4c566a, text := 0xd8dee9, bright := 0xeceff4, frost := 0x88c0d0, red := 0xbf616a
}

Px(size) => Round(size * A_ScreenDPI / 115.2)

Cell(text, ink, click := "", back := "", bold := false) => {x: 0, y: 0, w: 0, h: 0, pad: 0, align: 1, text: String(text), ink: ink, click: click, back: back, bold: bold, rule: false, roman: false}

Label(name, value, click, ink := Nord.text) => (item := Cell(name " " value, ink, click), item.parts := [[name " ", Nord.faint], [String(value), ink]], item)

class Canvas {
    static all := Map()
    items := [], hover := 0, mouse := -1, shown := "", edge := 0

    static __New() {
        for number, name in Map(0x0F, "Paint", 0x14, "Keep", 0x21, "Still", 0x200, "Move", 0x2A3, "Leave", 0x201, "Click", 0x203, "Click", 0x204, "Other", 0x206, "Other", 0x207, "Click", 0x209, "Click")
            OnMessage(number, ObjBindMethod(this, "Message", name), 5)
    }

    static Message(name, wide, long, number, hwnd) {
        if this.all.Has(hwnd)
            return this.all[hwnd].%name%(wide, long, number)
    }

    __New(w, h, options := "") {
        this.gui := Gui("-Caption +ToolWindow +AlwaysOnTop -DPIScale +0x02000000 " options)
        this.gui.BackColor := Format("{:06x}", Nord.bg)
        this.hwnd := this.gui.Hwnd, this.passive := InStr(options, "E0x08000000")
        font := this.plain := this.Font("Geist Mono", 13.2), this.thin := this.Font("Xanh Mono", 16.8, 400, true), this.heavy := this.Font("Xanh Mono", 16.8, 700, true)
        this.page := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        DllCall("SelectObject", "ptr", this.page, "ptr", font), DllCall("SetBkMode", "ptr", this.page, "int", 1)
        this.brush := DllCall("GetStockObject", "int", 18, "ptr")
        DllCall("GetTextExtentPoint32", "ptr", this.page, "str", "0000000000", "int", 10, "ptr", size := Buffer(8))
        this.letter := NumGet(size, "int") / 10, this.tall := NumGet(size, 4, "int")
        this.Size(w, h)
        Canvas.all[this.hwnd] := this
    }

    Font(name, size, weight := 400, slant := false) => DllCall("CreateFont", "int", -Px(size), "int", 0, "int", 0, "int", 0, "int", weight, "uint", slant, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", name, "ptr")

    Size(w, h) {
        screen := DllCall("GetDC", "ptr", 0, "ptr"), bitmap := DllCall("CreateCompatibleBitmap", "ptr", screen, "int", w, "int", h, "ptr")
        DllCall("ReleaseDC", "ptr", 0, "ptr", screen)
        DllCall("DeleteObject", "ptr", DllCall("SelectObject", "ptr", this.page, "ptr", bitmap, "ptr"))
        this.w := w, this.h := h, this.shown := "new"
    }

    Width(text) => (DllCall("GetTextExtentPoint32", "ptr", this.page, "str", text, "int", StrLen(text), "ptr", size := Buffer(8)), NumGet(size, "int"))

    Set(items) {
        look := ""
        for item in items
            look .= item.x "," item.y "," item.w "," item.text "," item.ink "," item.back "," item.bold "`n"
        this.items := items, hover := this.At(this.mouse)
        if look != this.shown || hover != this.hover
            this.shown := look, this.hover := hover, this.Draw()
    }

    Draw() {
        this.Fill(0, 0, this.w, this.h, this.edge || Nord.bg)
        if this.edge
            this.Fill(1, 1, this.w - 2, this.h - 2, Nord.bg)
        for index, item in this.items
            this.Put(index, item)
        for item in this.items
            if item.rule
                this.Fill(item.x, (item.h - Px(12)) // 2, 1, Px(12), Nord.edge)
        this.Show(0, 0, this.w, this.h)
    }

    Put(index, item) {
        back := index = this.hover && item.back = "" ? Nord.line : item.back
        if back != ""
            this.Fill(item.x, item.y, item.w, item.h, back)
        if item.HasOwnProp("parts")
            return this.Parts(item)
        if item.roman
            plain := DllCall("SelectObject", "ptr", this.page, "ptr", item.bold ? this.heavy : this.thin, "ptr")
        DllCall("SetTextColor", "ptr", this.page, "uint", this.Ink(item.ink))
        DllCall("DrawText", "ptr", this.page, "str", item.text, "int", -1, "ptr", this.Area(item.x + item.pad, item.y, item.w - 2 * item.pad, item.h), "uint", 0x8824 | item.align)
        if item.roman
            DllCall("SelectObject", "ptr", this.page, "ptr", plain)
    }

    Parts(item) {
        x := item.x + (item.w - StrLen(item.text) * this.letter) / 2
        for part in item.parts {
            DllCall("SetTextColor", "ptr", this.page, "uint", this.Ink(part[2]))
            DllCall("DrawText", "ptr", this.page, "str", part[1], "int", -1, "ptr", this.Area(Round(x), item.y, item.w, item.h), "uint", 0x824)
            x += StrLen(part[1]) * this.letter
        }
    }

    Show(x, y, w, h) {
        screen := DllCall("GetDC", "ptr", this.hwnd, "ptr"), this.Copy(screen, x, y, w, h), DllCall("ReleaseDC", "ptr", this.hwnd, "ptr", screen)
    }

    Copy(screen, x, y, w, h) => DllCall("BitBlt", "ptr", screen, "int", x, "int", y, "int", w, "int", h, "ptr", this.page, "int", x, "int", y, "uint", 0xCC0020)

    Fill(x, y, w, h, colour) => (DllCall("SetDCBrushColor", "ptr", this.page, "uint", this.Ink(colour)), DllCall("FillRect", "ptr", this.page, "ptr", this.Area(x, y, w, h), "ptr", this.brush))

    Area(x, y, w, h) => (NumPut("int", x, "int", y, "int", x + w, "int", y + h, area := Buffer(16)), area)

    Ink(colour) => (colour & 0xff) << 16 | colour & 0xff00 | colour >> 16

    At(mouse) {
        x := mouse << 48 >> 48, y := mouse << 32 >> 48
        for index, item in this.items
            if item.click && x >= item.x && x < item.x + item.w && y >= item.y && y < item.y + item.h
                return index
        return 0
    }

    Paint(*) {
        this.Copy(DllCall("BeginPaint", "ptr", this.hwnd, "ptr", paint := Buffer(72), "ptr"), 0, 0, this.w, this.h)
        DllCall("EndPaint", "ptr", this.hwnd, "ptr", paint)
        return 0
    }

    Keep(*) => 1

    Still(*) => this.passive ? 3 : ""

    Move(wide, long, *) {
        this.mouse := long
        if (hover := this.At(long)) = this.hover
            return
        this.hover := hover, this.Draw()
        NumPut("uint", 24, "uint", 2, "ptr", this.hwnd, "uint", 0, track := Buffer(24, 0))
        DllCall("TrackMouseEvent", "ptr", track)
    }

    Leave(*) => (this.mouse := -1, this.hover := 0, this.Draw())

    Click(wide, long, number) {
        if index := this.At(long)
            action := this.items[index].click, action(number > 0x206)
        return 0
    }

    Other(wide, long, *) {
        if (index := this.At(long)) && this.items[index].HasOwnProp("other")
            action := this.items[index].other, action()
        return 0
    }
}

class Bar {
    static height := Px(28), open := Map(), order := [], used := "", screen := DllCall("GetDesktopWindow", "ptr"), minute := "", reaped := "", under := false, tick := ObjBindMethod(this, "Beat")
    static numerals := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
    static wants := Map(), blinks := 0, pulse := ObjBindMethod(this, "Blink")
    static front := 0, idle := Map(), caption := "", retitle := (*) => Bar.Title() != Bar.caption && Bar.Refresh()
    static soon := Map(-1, ObjBindMethod(this, "Refresh"), -40, ObjBindMethod(this, "Refresh"), -150, ObjBindMethod(this, "Refresh", true))
    static names := Map("windowsterminal", "terminal", "rustcord", "discord", "explorer", "files", "localsend_app", "localsend", "javaw", "minecraft", "prismlauncher", "prism")

    static Start() {
        this.canvas := Canvas(A_ScreenWidth, this.height, "+E0x08000000")
        this.Dock()
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", this.canvas.hwnd, "int", 34, "uint*", 0xfffffffe, "int", 4)
        dock := () => DllCall("GetDpiForWindow", "ptr", this.canvas.hwnd) = A_ScreenDPI ? this.Dock() : Reload(), wait := (*) => SetTimer(dock, -1000)
        OnMessage(DllCall("RegisterWindowMessage", "str", "TaskbarCreated"), wait)
        OnMessage(0x7E, wait), OnMessage(0x2E0, wait)
        OnMessage(0x8001, ObjBindMethod(this, "Notice"))
        OnMessage(0x218, (*) => this.Changed())
        OnMessage(DllCall("RegisterWindowMessage", "str", "SHELLHOOK"), ObjBindMethod(this, "Shell"))
        DllCall("RegisterShellHookWindow", "ptr", A_ScriptHwnd)
        DllCall("SetWinEventHook", "uint", 0x8017, "uint", 0x8018, "ptr", 0, "ptr", CallbackCreate((*) => Bar.Changed(), "F", 7), "uint", 0, "uint", 0, "uint", 2, "ptr")
        DllCall("SetWinEventHook", "uint", 0x800C, "uint", 0x800C, "ptr", 0, "ptr", CallbackCreate((hook, event, hwnd, object, *) => object = 0 && this.Renamed(hwnd), "F", 7), "uint", 0, "uint", 0, "uint", 2, "ptr")
        OnExit(ObjBindMethod(this, "Leave"))
    }

    static Tell(message, hwnd := this.canvas.hwnd, state := 0, edge := 1, area := [0, 0, A_ScreenWidth, this.height]) {
        NumPut("uint", 48, data := Buffer(48, 0))
        NumPut("ptr", hwnd, "uint", 0x8001, "uint", edge, "int", area[1], "int", area[2], "int", area[3], "int", area[4], "ptr", state, data, 8)
        return DllCall("shell32\SHAppBarMessage", "uint", message, "ptr", data, "ptr")
    }

    static Dock() {
        this.Hide(true)
        for message in [1, 0, 2, 3]
            this.Tell(message)
        this.canvas.Size(A_ScreenWidth, this.height)
        this.canvas.gui.Show(Format("NA x0 y0 w{} h{}", A_ScreenWidth, this.height))
        this.Refresh()
    }

    static Hide(hidden) {
        this.Tell(10, Tray(), hidden)
        try WinSetTransparent(hidden ? 0 : "Off", Tray()), WinSetExStyle(hidden ? "+0x20" : "-0x20", Tray())
    }

    static Notice(wide, long, number, hwnd) {
        if wide != 2 || hwnd != this.canvas.hwnd
            return
        WinSetAlwaysOnTop(!long, this.canvas.hwnd)
        if long
            WinMoveBottom(this.canvas.hwnd)
        this.under := long, this.Refresh()
    }

    static Leave(reason, *) {
        this.Tell(1)
        if !(reason ~= "Single|Reload")
            this.Hide(false)
    }

    static Shell(event, hwnd, *) {
        if event = 1 {
            for wait in [1, 40, 250, 900]
                SetTimer(Bare.Bind(hwnd), -wait), SetTimer(Welcome.Bind(hwnd), -wait)
        }
        if event = 12
            Level.Key(hwnd >> 16 & 0xFFF)
        if event = 0x8006
            this.Want(hwnd)
        if event = 1 || event = 2 || event = 6 && !this.open.Has(hwnd)
            this.Changed()
    }

    static Want(hwnd) {
        if this.wants.Has(hwnd) || WinActive(hwnd) || !this.Shown(hwnd, 2)
            return
        this.wants[hwnd] := true, this.blinks := 6
        this.Refresh(true), SetTimer(this.pulse, 300)
    }

    static Blink() {
        if !this.wants.Count || --this.blinks <= 0
            this.blinks := 0, SetTimer(this.pulse, 0)
        this.Refresh()
    }

    static Settled() {
        gone := []
        for hwnd in this.wants
            if hwnd = this.front || !DllCall("IsWindow", "ptr", hwnd)
                gone.Push(hwnd)
        for hwnd in gone
            this.wants.Delete(hwnd)
        return gone.Length
    }

    static Lit(wanted, ink) => wanted && !Mod(this.blinks, 2) ? Nord.frost : ink

    static Renamed(hwnd) {
        if hwnd = this.screen
            this.Changed()
        else if hwnd = this.front
            SetTimer(this.retitle, -60)
    }

    static Reap() {
        if !Tray()
            return
        DetectHiddenWindows true
        shell := WinGetPID(Tray()), found := Map(), idle := Map()
        for hwnd in WinGetList("ahk_exe explorer.exe")
            try found[WinGetPID(hwnd)] := true
        DetectHiddenWindows false
        for pid in found
            if pid != shell && !WinExist("ahk_pid " pid)
                this.idle.Has(pid) ? ProcessClose(pid) : idle[pid] := true
        this.idle := idle
    }

    static Changed() {
        for wait, refresh in this.soon
            SetTimer(refresh, wait)
    }

    static Refresh(scan := false) {
        this.front := WinExist("A")
        if this.Settled() || scan || !this.used
            this.used := this.Scan()
        left := [], this.Desktops(left), this.Windows(left)
        right := this.Status(), x := 0, start := A_ScreenWidth
        for item in right
            start -= this.Place(item, 0)
        for item in left
            x := this.Place(item, x)
        while x > start
            x -= left.Pop().w
        left.Push(this.Middle(x, start)*)
        for item in right
            start := this.Place(item, start), left.Push(item)
        for index, item in left
            item.rule := index > 1 && left[index - 1].x + left[index - 1].w = item.x
        this.canvas.Set(left), this.minute := A_Min, this.Mute(), this.Next()
    }

    static Middle(x, start) {
        title := this.caption := this.Title(), song := Media.title, room := start - x, least := Px(120), row := [], wide := 0
        if StrLen(song) > 3 && InStr(title, SubStr(song, -20))
            title := ""
        if song != "" && room > least
            row.Push(item := Cell(song, Nord.frost, (skip, *) => Send(skip ? "{Media_Next}" : "{Media_Play_Pause}"))), wide := this.Fit(item, room)
        if title != "" && room - wide > least + this.height {
            row.InsertAt(1, item := Cell(title, Nord.text)), wide += this.Fit(item, Min(room - wide, Px(700)))
        }
        x := Max(x, Min((A_ScreenWidth - wide) // 2, start - wide))
        for item in row
            item.x := x, x += item.w
        return row
    }

    static Fit(item, room) => (this.Place(item, 0), item.pad := Min(Px(10), (item.w - this.canvas.Width(item.text)) // 2), item.w := Min(item.w, room))

    static Mute() {
        static popup := 0
        if DllCall("IsWindow", "ptr", popup)
            return
        popup := 0
        while popup := DllCall("FindWindowEx", "ptr", 0, "ptr", popup, "str", "XamlExplorerHostIslandWindow", "ptr", 0, "ptr")
            if WinGetExStyle(popup) & 0x8000000
                return WinSetTransparent(0, popup)
    }

    static Beat() {
        Level.Settle()
        if A_Min != this.reaped
            this.reaped := A_Min, this.Reap()
        if !this.under && Media.Check() | Buds.Check() | Study.Check() || A_Min != this.minute
            return this.Refresh(true)
        if !this.under
            this.clock.text := this.Time(), this.canvas.Set(this.canvas.items)
        this.Next()
    }

    static Next() => SetTimer(this.tick, this.under ? -2000 : A_MSec - 1005)

    static Time() => FormatTime(, "HH:mm:ss")

    static Place(item, x) {
        item.x := x, item.h := this.height, item.w := Max(this.canvas.Width(item.text) + Px(20), this.height)
        return x + item.w
    }

    static Desktops(row) {
        key := "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VirtualDesktops"
        ids := RegRead(key, "VirtualDesktopIDs", ""), now := RegRead(key, "CurrentVirtualDesktop", "")
        Loop Min(StrLen(ids) // 32, 9) {
            id := SubStr(ids, A_Index * 32 - 31, 32), go := ObjBindMethod(this, "Go", A_Index), busy := this.used.Has(id), ink := this.Lit(this.used.Get(id, 0) = 2, busy ? Nord.text : Nord.faint)
            row.Push(item := id = now ? Cell(this.numerals[A_Index], Nord.bg, go, Nord.frost, busy) : Cell(this.numerals[A_Index], ink, go,, busy)), item.roman := true
        }
    }

    static Go(n, *) => (Desktop(n, 9), this.Changed())

    static Scan() {
        static desktops := ComObject("{AA509086-5CA9-4C25-8F95-589D3C07B48A}", "{A5CD92FF-29BE-454C-8D04-D82879FB3F1B}")
        DetectHiddenWindows true
        used := Map()
        for hwnd in WinGetList() {
            if !this.Shown(hwnd, 2)
                continue
            try {
                ComCall(4, desktops, "ptr", hwnd, "ptr", id := Buffer(16, 0)), text := ""
                Loop 16
                    text .= Format("{:02X}", NumGet(id, A_Index - 1, "uchar"))
                used[text] := this.wants.Has(hwnd) ? 2 : used.Get(text, 1)
            }
        }
        DetectHiddenWindows false
        return used
    }

    static Shown(hwnd, cloak := 0, bare := false) {
        if DllCall("GetProp", "ptr", hwnd, "str", "spare", "ptr")
            return false
        try {
            if !DllCall("IsWindowVisible", "ptr", hwnd) || (style := WinGetExStyle(hwnd)) & 0x80 || !bare && WinGetTitle(hwnd) = "" || WinGetClass(hwnd) = "Progman"
                return false
            if DllCall("GetWindow", "ptr", hwnd, "uint", 4, "ptr") && !(style & 0x40000)
                return false
            DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "int", 14, "int*", &hidden := 0, "int", 4)
            return !hidden || hidden = cloak
        }
        return false
    }

    static Windows(row) {
        open := Map(), order := [], count := Map(), now := WinExist("A")
        for hwnd in WinGetList()
            if this.Shown(hwnd)
                open[hwnd] := this.Name(hwnd)
        for hwnd in this.order
            if open.Has(hwnd)
                order.Push(hwnd)
        for hwnd in open
            if !this.open.Has(hwnd)
                order.Push(hwnd)
        this.open := open, this.order := order
        for hwnd in order {
            name := open[hwnd], number := count[name] := count.Get(name, 0) + 1, pick := ObjBindMethod(this, "Pick", hwnd)
            if number > 1
                name .= " " number
            row.Push(hwnd = now ? Cell(name, Nord.bright, pick, Nord.line) : Cell(name, this.Lit(this.wants.Has(hwnd), Nord.faint), pick))
        }
    }

    static Name(hwnd) {
        try {
            name := RegExReplace(StrLower(WinGetProcessName(hwnd)), "\.exe$")
            return name = "applicationframehost" ? StrLower(SubStr(WinGetTitle(hwnd), 1, 20)) : this.names.Get(name, name)
        }
        return "?"
    }

    static Title() {
        try {
            title := RegExReplace(WinGetTitle(this.front), "^[^\p{L}\p{N}(\[{'`"#.~/]+"), app := this.Name(this.front), exe := RegExReplace(StrLower(WinGetProcessName(this.front)), "\.exe$")
            while at := RegExMatch(title, "\s+[-|\x{2013}\x{2014}]\s+(?!.*\s[-|\x{2013}\x{2014}]\s)", &gap) {
                tail := SubStr(title, at + gap.Len)
                if !InStr(tail, app) && !InStr(tail, exe)
                    break
                title := SubStr(title, 1, at - 1)
            }
            title := StrReplace(StrLower(Trim(title)), StrLower(EnvGet("USERPROFILE")), "~")
            return title = app || title = exe || WinGetClass(this.front) ~= "^(Progman|WorkerW|AutoHotkeyGUI)$" ? "" : title
        }
        return ""
    }

    static Jump(n, *) {
        if n <= this.order.Length
            Launcher.Close(), Strike(0xE8), Focus(this.order[n])
    }

    static Pick(hwnd, close, *) {
        try close ? WinClose(hwnd) : WinActive(hwnd) ? WinMinimize(hwnd) : Focus(hwnd)
        this.Changed()
    }

    static Status() {
        row := [], settings := (*) => Send("#a")
        if !DllCall("wininet\InternetGetConnectedState", "uint*", 0, "uint", 0)
            row.Push(Cell("offline", Nord.red, settings))
        if Buds.here
            row.Push(Buds.Item())
        DllCall("GetSystemPowerStatus", "ptr", power := Buffer(12, 0))
        charge := NumGet(power, 2, "uchar")
        if NumGet(power, 0, "uchar") != 1 && !(NumGet(power, 1, "uchar") & 128) && charge <= 20
            row.Push(Label("bat", charge, settings, Nord.red))
        row.Push(Study.Item())
        row.Push(Cell(StrLower(FormatTime(, "ddd d MMM")), Nord.text, panel := (*) => Send("#n")))
        row.Push(this.clock := Cell(this.Time(), Nord.bright, panel))
        return row
    }
}
