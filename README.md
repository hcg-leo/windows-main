### windows config

my setup for windows - thats it. nord, square and as little of it as possible

![windows](config/images/windows.png)

#### use

```
setup all            everything, on a fresh install
setup plan           show what that would do, changes nothing
setup windows        theme, tweaks, fonts, cursors, windhawk
setup apps zed mpv   install or update apps, or only some of them
setup config zed     put configs in place, old ones get backed up
setup save           copy the live configs back into here
setup save mods      write down the minecraft mods and versions i have now
```

for a fresh install put `config/autounattend.xml` on the windows usb, and this repo as `windows` on the same usb or another drive. call the account `aran`. windows installs, restarts once by itself, then setup starts on its own

by hand after that: night light, refresh rate, bluetooth

#### how it works

- `config/apps.json` is the list of apps. the ones with a `source` get built from it, with my changes from `config/patches`
- `config/files.json` says where each config goes
- `config/windows.reg` is every registry tweak
- `config/windhawk` has one file per mod, and windhawk only touches the windows shell
- `config/mods.json` is every minecraft mod and its version, they download from modrinth
- `config/minecraft` is the nord resource pack for both instances
- `config/librewolf` makes every website nord, square and geist mono. the ones i use most have their own colours in `chrome/sites.css`, dark reader does the rest
- the obsidian vault and its settings get cloned into `obsidian`
- `config/private` is for keys and device ids, it never gets committed
- backups, logs and downloads go in `%LOCALAPPDATA%\windows-setup`

#### keys

| key | does |
| --- | --- |
| win | search |
| win + 1-3 | go to that desktop |
| win + shift + 1-3 | take the window there |
| win + q | close |
| win + w | maximise |
| win + enter | powershell |

in the terminal `g` opens lazygit and `g <command>` is git. `music <playlist>` and `manga <name> <url>` download into `media`
