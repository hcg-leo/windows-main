class Media {
    static manager := 0, session := 0, task := 0, asked := "", title := ""

    static Start() {
        name := this.Text("Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager")
        DllCall("ole32\CLSIDFromString", "wstr", "{2050C4EE-11A0-57DE-AED7-C97C70338245}", "ptr", kind := Buffer(16))
        try {
            DllCall("combase\RoGetActivationFactory", "ptr", name, "ptr", kind, "ptr*", factory := ComValue(13, 0), "hresult")
            ComCall(6, factory, "ptr*", task := ComValue(13, 0))
            Loop 100 {
                if this.Ready(task)
                    break
                Sleep(10)
            }
            ComCall(8, task, "ptr*", manager := ComValue(13, 0)), this.manager := manager
        }
        DllCall("combase\WindowsDeleteString", "ptr", name)
    }

    static Check() {
        was := this.title
        try this.Read()
        catch
            this.task := 0, this.title := ""
        return this.title != was
    }

    static Read() {
        if !this.manager
            return
        ComCall(6, this.manager, "ptr*", session := ComValue(13, 0))
        if !session.Ptr
            return (this.task := 0, this.title := "")
        ComCall(9, session, "ptr*", info := ComValue(13, 0)), ComCall(7, info, "int*", &state := 0)
        if state != 4
            return (this.task := 0, this.title := "")
        if this.task && this.Ready(this.task) {
            ComCall(8, this.task, "ptr*", facts := ComValue(13, 0)), this.task := 0
            title := this.Fact(facts, 6), artist := this.Fact(facts, 9)
            this.title := StrLower(artist = "" || InStr(title, artist) ? title : artist " - " title)
        }
        if !this.task
            ComCall(7, session, "ptr*", task := ComValue(13, 0)), this.task := task
    }

    static Ready(task) {
        info := ComObjQuery(task, "{00000036-0000-0000-C000-000000000046}"), ComCall(7, info, "int*", &state := 0)
        return state = 1
    }

    static Fact(facts, number) {
        ComCall(number, facts, "ptr*", &text := 0)
        value := StrGet(DllCall("combase\WindowsGetStringRawBuffer", "ptr", text, "ptr", 0, "ptr"), "UTF-16"), DllCall("combase\WindowsDeleteString", "ptr", text)
        return Trim(value)
    }

    static Text(value) => (DllCall("combase\WindowsCreateString", "wstr", value, "uint", StrLen(value), "ptr*", &text := 0), text)
}
