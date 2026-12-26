class Buds {
    static home := EnvGet("LOCALAPPDATA") "\WPods", log := this.home "\logs\wpods.log", settings := this.home "\settings.json"
    static exe := EnvGet("ProgramFiles") "\WPods\WPods.exe", here := FileExist(this.exe) != ""
    static modes := ["off", "noise cancelling", "transparency", "adaptive"], kinds := ["off", "noiseCancellation", "transparency", "adaptive"], order := [4, 2, 3]
    static host := 0, main := 0, hook := 0, at := 0, linked := false, power := Map(), mode := 0, aware := "", facts := "", ids := Map(), stamp := ""
    static spot := 0, shown := false, offer := "", told := false, asked := 0, front := 0, flash := 0, until := 0, trying := 0, send := 0, picked := false, tick := ObjBindMethod(this, "Watch"), wide := Px(390), row := Px(30)

    static Start() {
        if !this.here
            return
        this.canvas := Canvas(this.wide, this.row, "+E0x08000000"), this.canvas.edge := Nord.edge
        HotIf((*) => this.shown)
        Hotkey("Escape", (*) => this.Close())
        HotIf()
        SetTimer(ObjBindMethod(this, "Glance"), 300)
    }

    static Glance() => this.host && !this.linked && this.Check() && Bar.Refresh()

    static Check() {
        if !this.here
            return false
        was := this.State()
        if !DllCall("IsWindow", "ptr", this.host)
            this.Find()
        if this.host
            this.Learn(), this.Read()
        if this.State() = was
            return false
        if this.linked
            this.trying := 0
        if this.shown
            (this.linked ? this.Fill : this.Close)(this)
        return true
    }

    static State() => this.linked "," this.Level(4) "," this.Level(2) "," this.Level(8) "," this.mode "," this.aware "," this.stamp "," this.offer "," this.told

    static Level(part) => this.power.Get(part, "")

    static Find() {
        this.host := this.main := window := this.at := 0, this.linked := false
        while window := DllCall("FindWindowEx", "ptr", 0, "ptr", window, "ptr", 0, "str", "WPods", "ptr") {
            style := DllCall("GetWindowLong", "ptr", window, "int", -20)
            if style & 0x80
                this.host := window
            else if style & 0x40000
                this.main := window
        }
        DllCall("UnhookWinEvent", "ptr", this.hook), this.hook := 0
        if !this.host
            return
        DllCall("GetWindowThreadProcessId", "ptr", this.host, "uint*", &id := 0)
        static moved := CallbackCreate((hook, event, hwnd, object, *) => object = 0 && Buds.Moved(hwnd), "F", 7)
        this.hook := DllCall("SetWinEventHook", "uint", 0x8002, "uint", 0x800B, "ptr", 0, "ptr", moved, "uint", id, "uint", 0, "uint", 0, "ptr")
        this.Edges()
    }

    static Learn() {
        try stamp := FileGetTime(this.settings)
        catch
            return
        if stamp = this.stamp
            return
        try this.facts := FileRead(this.settings, "UTF-8")
        catch
            return
        this.stamp := stamp, this.ids := Map(), keys := Map(), spot := 1
        while spot := RegExMatch(this.facts, 'i)"(\w+\.\w+)":\s*\{\s*"vk":\s*(\d+),\s*"mods":\s*(\d+)', &bind, spot) {
            spot += bind.Len, key := bind[2] "," bind[3]
            if !keys.Has(key)
                keys[key] := 100 + keys.Count
            this.ids[bind[1]] := keys[key]
        }
        if !this.mode && RegExMatch(this.facts, '"listeningMode":\s*"(\w+)"', &now)
            for index, kind in this.kinds
                if kind = now[1]
                    this.mode := index
    }

    static Fact(name) => RegExMatch(this.facts, 'i)"' name '":\s*"?(\w+)', &found) ? StrLower(found[1]) : ""

    static Read() {
        try file := FileOpen(this.log, "r", "CP28591")
        catch
            return
        if file.Length < this.at
            this.at := 0
        if file.Length = this.at
            return
        first := !this.at, file.Pos := start := Max(this.at, file.Length - 0x100000), text := file.Read(), text := SubStr(text, 1, InStr(text, "`n",, -1)), this.at := start + StrLen(text), spot := 1, was := this.mode, opened := false
        while spot := RegExMatch(text, "RX aap: 04000400(?:04000[1-3]((?:\w{10})+)|0900(0D|28)0(\d))|ui: conn: .*attached=(\w+)|nearby: offer \w+ (created \(([^)]+)|removed)|popup command battery value=`"(-?\d+) (-?\d+) (-?\d+)|app: start", &line, spot) {
            spot += line.Len
            if line[5] {
                if line[6]
                    opened := true, this.told := false, this.offer := StrLower(line[6]), this.asked := A_TickCount + 15000
                else
                    this.asked := Min(this.asked, A_TickCount + 1500)
                continue
            }
            if line[7] != "" {
                this.told := true
                for index, part in [4, 2, 8]
                    this.power[part] := (level := Integer(line[6 + index])) < 0 ? "" : level
                continue
            }
            this.linked := line[4] ? line[4] != "none" : SubStr(line[0], 1, 2) = "RX"
            if line[2] = "0D" && line[3] >= 1 && line[3] <= 4
                this.mode := Integer(line[3])
            else if line[2] = "28"
                this.aware := line[3] = 1 ? "true" : "false"
            Loop StrLen(line[1]) // 10
                if SubStr(part := SubStr(line[1], A_Index * 10 - 9, 10), 7, 2) != "04" && (level := Integer("0x" SubStr(part, 5, 2))) <= 100
                    this.power[Integer(SubStr(part, 1, 2))] := level
        }
        if first || this.linked || this.trying
            this.offer := ""
        else if opened
            this.Follow()
        if !first && !this.shown && this.linked && this.mode != was
            this.flash := A_TickCount + 1800, this.Follow()
    }

    static Items() {
        return this.offer ? [Cell("connect", Nord.bg, (*) => this.Connect(), Nord.frost), this.Item()] : [this.Item()]
    }

    static Item() {
        item := Cell("", this.shown ? Nord.bright : Nord.edge, (*) => !this.linked ? this.Connect() : this.shown ? this.Close() : this.Open()), item.other := (*) => this.linked ? this.Do("noise.cycle") : this.Connect(), this.spot := item
        if this.shown
            item.back := Nord.line
        live := this.linked || this.offer && this.told, item.parts := []
        if this.trying
            item.parts.Push(["  connecting", Nord.frost])
        else if A_TickCount < this.flash
            item.parts.Push(["  " this.modes[this.mode], Nord.frost])
        for part in [["  l ", 4], ["  r ", 2], ["  c ", 8]]
            if (level := this.Level(part[2])) != ""
                item.parts.Push([part[1], live ? Nord.faint : Nord.edge], [String(level), !live ? Nord.faint : level <= 20 ? Nord.red : Nord.text])
        if !item.parts.Length
            item.parts.Push(["  l -  r -  c -", Nord.edge])
        item.parts[1][1] := LTrim(item.parts[1][1]), item.text := ""
        for part in item.parts
            item.text .= part[1]
        return item
    }

    static Do(action) {
        if !this.host || !this.ids.Has(action)
            return
        DllCall("PostMessage", "ptr", this.host, "uint", 0x312, "ptr", this.ids[action], "ptr", 0), this.Follow()
    }

    static Connect() {
        if this.trying
            return
        this.offer := ""
        if this.shown
            this.Close()
        this.trying := A_TickCount + 15000, this.send := A_TickCount
        if !DllCall("IsWindow", "ptr", this.host) {
            this.host := 0, this.trying += 5000, this.send += 2500
            try Run('"' this.exe '" --startup')
            catch
                return this.trying := 0
        }
        this.Watch(), SetTimer(this.tick, 60), Bar.Refresh()
    }

    static Follow() => (this.until := A_TickCount + 4000, SetTimer(this.tick, 60))

    static Watch() {
        if this.shown && this.Outside()
            this.Close()
        if this.offer && A_TickCount > this.asked
            this.offer := "", Bar.Refresh()
        if this.Check()
            Bar.Refresh()
        if this.trying && this.send && this.host && A_TickCount >= this.send
            this.send := 0, this.Do("connection.on")
        if this.trying && A_TickCount > this.trying
            this.trying := 0, Bar.Refresh()
        if this.flash && A_TickCount > this.flash
            this.flash := 0, Bar.Refresh()
        if !this.shown && !this.flash && !this.trying && !this.offer && A_TickCount > this.until
            SetTimer(this.tick, 0)
    }

    static Mouse(&x, &y) {
        down := 0
        for key in [1, 2, 4]
            down |= DllCall("GetAsyncKeyState", "int", key, "short")
        DllCall("GetCursorPos", "ptr", point := Buffer(8)), x := NumGet(point, "int"), y := NumGet(point, 4, "int")
        return down
    }

    static Outside() {
        down := this.Mouse(&x, &y)
        if WinExist("A") != this.front
            return true
        if this.picked
            return (this.picked := down & 0x8000, false)
        if !(down & 0x8001)
            return false
        return !(y >= 0 && y < Bar.height && x >= this.spot.x && x < this.spot.x + this.spot.w || x >= this.left && x < this.left + this.wide && y >= Bar.height && y < Bar.height + this.canvas.h)
    }

    static Open() {
        this.shown := true, this.front := WinExist("A"), this.flash := 0, this.Outside(), Bar.Refresh(), this.Fill(), SetTimer(this.tick, 60)
    }

    static Close() => (this.shown := false, this.canvas.gui.Hide(), Bar.Refresh())

    static Rows() {
        aware := this.aware = "" ? this.Fact("conversationAwareness") : this.aware, mic := Map("voiceisolation", "voice", "widespectrum", "wide").Get(this.Fact("micMode"), "standard")
        return [["conversation", aware, "conversation.on"], ["low latency", this.Fact("lowLatency"), "lowLatency.on"], ["hands free", this.Fact("disableHandsFree") = "true" ? "false" : "true", "handsFree.on"],
            ["mic", mic, "mic.cycle"], ["mic low latency", this.Fact("lowLatencyMic"), "lowLatencyMic.on"], [],
            ["all settings", ">", (*) => this.Window()], ["disconnect", "", "connection.on"]]
    }

    static Fill() {
        edge := Px(6), full := this.wide - 2 * edge, items := [], y := edge, modes := []
        for index in this.order
            modes.Push([this.modes[index], index = this.mode ? (*) => 0 : "noise." this.kinds[index], index = this.mode])
        Across(modes), Split()
        for entry in this.Rows()
            (entry.Length) ? Line(entry*) : Split()
        if this.canvas.h != y + edge
            this.canvas.Size(this.wide, y + edge)
        this.left := Max(0, Min(this.spot.x, A_ScreenWidth - this.wide)), this.canvas.Set(items)
        this.canvas.gui.Show(Format("NA x{} y{} w{} h{}", this.left, Bar.height, this.wide, this.canvas.h))

        Put(item, x, wide, align, pad) => (item.x := x, item.y := y, item.w := wide, item.h := this.row, item.align := align, item.pad := pad, items.Push(item))

        Split() {
            Put(rule := Cell("", Nord.text,, Nord.line), edge, full, 0, 0)
            rule.y += Px(6), rule.h := 1, y += Px(13)
        }

        Line(name, value, action := "") {
            value := value = "true" ? "on" : value = "false" ? "off" : value
            Put(Cell(name, Nord.text, action ? ObjBindMethod(this, "Pick", action) : ""), edge, full, 0, Px(12))
            Put(Cell(value, action = "" || value = "off" || value = ">" ? Nord.faint : Nord.frost), edge, full, 2, Px(12)), y += this.row
        }

        Across(list) {
            names := "", x := edge
            for entry in list
                names .= entry[1]
            spare := (full - this.canvas.Width(names)) // list.Length
            for entry in list {
                wide := A_Index = list.Length ? edge + full - x : this.canvas.Width(entry[1]) + spare
                Put(Cell(entry[1], entry[3] ? Nord.bg : Nord.text, ObjBindMethod(this, "Pick", entry[2]), entry[3] ? Nord.frost : ""), x, wide, 1, 0), x += wide
            }
            y += this.row
        }
    }

    static Window() {
        this.Close()
        try Run('"' this.exe '"')
    }

    static Pick(action, *) => (this.picked := true, action is String ? this.Do(action) : action())

    static Moved(hwnd) {
        if hwnd != this.main && DllCall("GetWindowLong", "ptr", hwnd, "int", -20) & 0x40000
            this.main := hwnd
        if hwnd = this.main
            this.Edges(), SetTimer(ObjBindMethod(this, "Edges"), -60)
    }

    static Edges() {
        if !DllCall("IsWindowVisible", "ptr", this.main)
            return
        DllCall("GetClientRect", "ptr", this.main, "ptr", area := Buffer(16)), wide := NumGet(area, 8, "int"), high := NumGet(area, 12, "int")
        size := Round(DllCall("GetDpiForWindow", "ptr", this.main) / 24), screen := DllCall("GetDC", "ptr", this.main, "ptr"), brush := DllCall("CreateSolidBrush", "uint", 0x40342e, "ptr")
        for top in [0, high - size]
            NumPut("int", 0, "int", top, "int", wide, "int", top + size, area), DllCall("FillRect", "ptr", screen, "ptr", area, "ptr", brush)
        DllCall("DeleteObject", "ptr", brush), DllCall("ReleaseDC", "ptr", this.main, "ptr", screen)
    }
}
