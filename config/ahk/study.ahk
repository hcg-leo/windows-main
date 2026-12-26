class Study {
    static text := "", ask := (*) => Run("obsidian://focus?vault=obsidian")

    static Check() {
        was := this.text
        try if (text := FileRead(A_Temp "\study.txt")) ~= "^\S+ \d+ \d+ \d$"
            this.text := text
        return this.text != was
    }

    static Item() {
        part := StrSplit(this.text || "- 0 0 0", " ")
        min := part[1] = FormatTime(, "yyyy-MM-dd") ? Integer(part[2]) : 0, on := part[3] / 1000 > DateDiff(A_NowUTC, "19700101", "s")
        time := min < 60 ? min "m" : min // 60 "h" (Mod(min, 60) ? Format("{:02}m", Mod(min, 60)) : "")
        return Label("study", time, this.ask, !on ? Nord.text : part[4] ? Nord.red : Nord.frost)
    }
}
