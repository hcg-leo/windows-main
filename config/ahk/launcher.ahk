class Launcher {
    static apps := [], count := 0, loaded := 0, back := 0, aim := 0, guard := 0, hold := 0, fresh := 0, busy := false, found := [], picked := 1, armed := "", said := "", rows := 6, uses := "HKCU\Software\wm"
    static never := "uninstall|\bhelp\b|manual|faqs|release notes|documentation|website|^sample|getting started|user guide|^tools for|reset preferences|module docs"
    static junk := "^(7-zip|access$|altsnap|application verifier|autohotkey|character map|click to do|component services|debuggable|defragment|developer |e-book viewer|edit e-book|get |git |idle|iscsi|librewolf (private|winupdater)|live captions|lrf|magnifier|narrator|nasm|odbc|office language|on-screen|performance monitor|python|recovery|resource monitor|run$|skype|spreadsheet compare|steps recorder|system (configuration|information)|telemetry|usbip|visual studio|vlc .*(skinned|reset)|voice access|windows (app cert|back up|defender|memory|powershell|software|tools)|x64|x86)"
    static width := Px(420), row := Px(30), top := Px(40), quick := "librewolf", pins := ["librewolf", "discord", "terminal", "zed", "obsidian", "file explorer", "settings"]
    static power := Map("lock", (*) => DllCall("LockWorkStation"), "sleep", (*) => DllCall("powrprof\SetSuspendState", "int", 0, "int", 0, "int", 0),
        "sign out", (*) => Shutdown(0), "restart", (*) => Shutdown(2), "shut down", (*) => Shutdown(9))

    static Start() {
        this.canvas := Canvas(this.width, this.top), this.canvas.edge := Nord.edge
        this.canvas.gui.SetFont("s9 c" Format("{:06x}", Nord.bright), "Geist Mono")
        this.box := this.canvas.gui.AddEdit(Format("-E0x200 -Multi x{} y{} w{} r1 Background{:06x}", Px(14), Px(12), this.width - Px(28), Nord.bg))
        SendMessage(0x30, this.canvas.plain, 1, this.box), SendMessage(0xD3, 3, 0, this.box)
        this.box.Move(Px(14), (this.top - this.canvas.tall) // 2, this.width - Px(28), this.canvas.tall)
        this.box.OnEvent("Change", (*) => (this.picked := 1, this.armed := this.said := "", this.Fill()))
        OnMessage(0x06, (wide, long, number, hwnd) => hwnd = this.canvas.hwnd && !(wide & 0xffff) && SetTimer(ObjBindMethod(this, "Left"), -30))
        HotIf((*) => WinActive("ahk_id " this.canvas.hwnd))
        for keys, action in Map("Up ^k +Tab", (*) => this.Step(-1), "Down ^j Tab", (*) => this.Step(1), "Enter NumpadEnter", (*) => this.Go(this.picked), "Escape", (*) => this.Cancel())
            for key in StrSplit(keys, " ")
                Hotkey(key, action)
        Hotkey("^Backspace", (*) => Send("^+{Left}{Delete}"))
        HotIf()
        this.Load()
    }

    static Load() {
        static folder := ComObject("Shell.Application").NameSpace("shell:AppsFolder")
        list := folder.Items
        this.loaded := A_TickCount
        if list.Count = this.count
            return
        this.count := list.Count, seen := Map(), apps := []
        for item in list {
            name := StrLower(item.Name)
            uses := RegRead(this.uses, name, 0)
            if seen.Has(name) || name ~= this.never || !uses && name ~= this.junk
                continue
            seen[name] := true, apps.Push({name: name, run: "shell:AppsFolder\" item.Path, uses: uses})
        }
        for index, name in this.pins
            for app in apps
                if app.name = name
                    app.uses += (this.pins.Length - index + 1) / 10
        this.apps := apps
        if WinActive("ahk_id " this.canvas.hwnd)
            this.Fill()
    }

    static Toggle() => WinActive("ahk_id " this.canvas.hwnd) ? this.Cancel() : this.Open()

    static Cancel() {
        this.Close()
        this.aim := this.back, this.guard := A_TickCount + 600
        try (this.back ? Focus(this.back) : FocusTop())
    }

    static Open() {
        this.Shut(), this.back := this.Windows() || WinActive("ahk_id " Bar.canvas.hwnd) ? 0 : WinExist("A"), this.box.Value := "", this.picked := 1, this.armed := this.said := ""
        this.Fill()
        this.Show()
        this.aim := this.canvas.hwnd, this.guard := A_TickCount + 600
        Focus(this.aim), this.box.Focus()
    }

    static Show() => this.canvas.gui.Show(Format("NA x{} y{} w{} h{}", (A_ScreenWidth - this.width) // 2, (A_ScreenHeight - this.top - this.rows * this.row) // 2, this.canvas.w, this.canvas.h))

    static Windows() => WinActive("ahk_exe SearchHost.exe") || WinActive("ahk_exe StartMenuExperienceHost.exe")

    static Keep() => !this.busy && A_TickCount < this.guard && this.Windows() && (this.Shut(), Focus(this.aim))

    static Shut() {
        static menu := ComObject("{7E5FE3D9-985F-4908-91F9-EE19F9FD1514}", "{2246EA2D-CAEA-4444-A3C4-6DE827E44313}")
        if this.busy || !this.Windows()
            return
        this.busy := true, open := 0
        try ComCall(4, menu, "int*", &open)
        if open
            DllCall("PostMessage", "ptr", Tray(), "uint", 0x112, "ptr", 0xF130, "ptr", 0)
        else {
            while (held := (DllCall("GetAsyncKeyState", "int", 0x5B, "short") | DllCall("GetAsyncKeyState", "int", 0x5C, "short")) & 0x8000) && A_Index < 10
                Sleep(10)
            if !held
                Strike(0x1B)
        }
        while (this.Windows() || !WinExist("A")) && A_Index < 20
            Sleep(10)
        this.busy := false, this.hold := A_TickCount + 600
    }

    static Left() {
        if this.busy || WinActive("ahk_id " this.canvas.hwnd) || this.Keep()
            return
        if this.aim = this.canvas.hwnd && A_TickCount < this.hold && !GetKeyState("LButton") && DllCall("IsWindowVisible", "ptr", this.aim)
            return Focus(this.aim)
        this.Close()
    }

    static Close() => DllCall("IsWindowVisible", "ptr", this.canvas.hwnd) && this.canvas.gui.Hide()

    static Step(by) {
        if this.found.Length
            this.picked := Mod(this.picked - 1 + by + this.found.Length, this.found.Length) + 1, this.Fill()
    }

    static Score(name, query) {
        if at := InStr(name, query)
            return at = 1 ? 4 : SubStr(name, at - 1, 1) = " " ? 3 : 2
        at := 0
        Loop Parse query
            if !(at := InStr(name, A_LoopField,, at + 1))
                return 0
        return 1
    }

    static Find(query) {
        list := "", found := []
        if this.said != ""
            return [{name: this.said, said: true}]
        if query = ""
            return found
        if RegExMatch(this.box.Value, "i)^\s*t\s+(.*\S)", &task)
            return [{name: "task " task[1], task: task[1]}, {name: "search " query, web: query}]
        for index, app in this.apps
            if score := this.Score(app.name, query)
                list .= Format("{:.3f}`t{}`n", score * 100000 + Min(app.uses, 900) * 100 - StrLen(app.name) / 10, index)
        Loop Parse Sort(RTrim(list, "`n"), "N R"), "`n" {
            if A_LoopField = "" || found.Length = this.rows
                break
            part := StrSplit(A_LoopField, "`t")
            if found.Length && part[1] < 200000
                break
            found.Push(this.apps[part[2]])
        }
        if !found.Length && A_TickCount - this.loaded > 10000
            SetTimer(ObjBindMethod(this, "Load"), -300)
        extra := []
        if StrLen(query) > 2
            for name in this.power
                if InStr(name, query) = 1
                    extra.Push({name: name, power: true})
        first := extra.Length && !(found.Length && InStr(found[1].name, query) = 1)
        extra.Push({name: "search " query, web: query})
        while found.Length + extra.Length > this.rows
            found.Pop()
        first ? found.InsertAt(1, extra.RemoveAt(1)) : 0
        found.Push(extra*)
        return found
    }

    static Fill() {
        query := StrLower(Trim(this.box.Value)), this.found := this.Find(query), items := []
        for index, entry in this.found {
            on := index = this.picked, hot := entry.HasProp("power") && this.armed = entry.name
            item := Cell(entry.name (hot ? "?" : ""), hot ? Nord.red : on ? Nord.bg : Nord.text, ObjBindMethod(this, "Go", index), on ? hot ? Nord.press : Nord.frost : "")
            item.x := 1, item.y := this.top + (index - 1) * this.row, item.w := this.width - 2, item.h := this.row, item.pad := Px(14) - 1, item.align := 0
            items.Push(item)
        }
        tall := this.top + items.Length * this.row + (items.Length > 0), grown := tall != this.canvas.h
        if grown
            this.canvas.Size(this.width, tall)
        this.canvas.Set(items)
        if grown && DllCall("IsWindowVisible", "ptr", this.canvas.hwnd)
            this.Show()
    }

    static Off(name, *) {
        if name != "lock" && name != "sleep" && this.armed != name
            return (this.armed := name, this.Fill())
        this.Close(), this.power[name]()
    }

    static Renew() {
        path := RegRead("HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment", "Path") ";" RegRead("HKCU\Environment", "Path", "")
        size := DllCall("ExpandEnvironmentStrings", "str", path, "ptr", 0, "uint", 0)
        DllCall("ExpandEnvironmentStrings", "str", path, "ptr", full := Buffer(size * 2), "uint", size)
        EnvSet("Path", StrGet(full))
    }

    static Entry(index) {
        if index <= this.found.Length
            return this.found[index]
        for app in this.apps
            if app.name = this.quick
                return app
        return 0
    }

    static Task(text) {
        try added := this.Card(text)
        catch
            added := false
        this.said := added ? "added" : "could not add it", this.picked := 1, this.Fill()
        if added
            SetTimer(() => this.said != "" && WinActive("ahk_id " this.canvas.hwnd) && this.Cancel(), -700)
    }

    static Card(text) {
        lines := StrSplit(FileRead(path := this.Board(), "UTF-8-RAW"), "`n"), start := at := 0
        for index, line in lines {
            if !start
                start := at := RTrim(line, " `t`r") = "## to-do" ? index : 0
            else if line ~= "^(## |\*\*\*|%%)"
                break
            else if Trim(line, " `t`r") != ""
                at := index
        }
        if !start
            return false
        end := SubStr(lines[start], -1) = "`r" ? "`r" : ""
        lines.InsertAt(at + 1, "- [ ] " text end)
        if at = start
            lines.InsertAt(at + 1, end)
        for line in lines
            all := A_Index = 1 ? line : all "`n" line
        fresh := A_Temp "\tasks.md"
        try FileDelete(fresh)
        FileAppend(all, fresh, "UTF-8-RAW"), FileMove(fresh, path, true)
        return true
    }

    static Board() {
        vaults := FileRead(A_AppData "\obsidian\obsidian.json", "UTF-8"), at := 1, board := ""
        while at := RegExMatch(vaults, '"path":"((?:[^"\\]|\\.)*)"[^}]*', &vault, at) {
            path := StrReplace(vault[1], "\\", "\") "\kanbans\tasks.md", at += vault.Len
            if FileExist(path) && (board = "" || InStr(vault[0], '"open":true'))
                board := path
        }
        return board
    }

    static Ready(name) {
        DetectHiddenWindows true
        for index, spare in Spares()
            if spare = name
                try return SendMessage(0x8003, index,,, A_ScriptDir "\wm.ahk ahk_class AutoHotkey",,,, 500)
        return false
    }

    static Go(index, *) {
        if !(entry := this.Entry(index)) || entry.HasProp("said")
            return
        if entry.HasProp("task")
            return this.Task(entry.task)
        if entry.HasProp("power")
            return this.Off(entry.name)
        this.fresh := A_TickCount + 10000, this.Close()
        if entry.HasProp("web")
            return Run('"' A_ProgramFiles '\LibreWolf\librewolf.exe" --search "' StrReplace(entry.web, '"') '"')
        if !this.Ready(entry.name) {
            this.Renew()
            try Run(entry.run)
        }
        entry.uses += 1, RegWrite(RegRead(this.uses, entry.name, 0) + 1, "REG_DWORD", this.uses, entry.name)
    }
}
