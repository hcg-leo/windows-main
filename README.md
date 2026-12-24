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
setup extensions     open the helium extensions to add
```

for a fresh install put `config/autounattend.xml` on the windows usb, and `windows-main` on the same usb or another drive. call the account `aran`. windows installs, restarts once by itself, then setup starts on its own

by hand after that: `setup extensions`, night light, refresh rate, bluetooth

#### how it works

- `config/apps.json` is the list of apps. the ones with a `source` get built from it, with my changes from `config/patches`
- `config/files.json` says where each config goes
- `config/windows.reg` is every registry tweak
- `config/windhawk` has one file per mod
- `config/private` is for keys and device ids, it never gets committed
- backups, logs and downloads go in `%LOCALAPPDATA%\windows-setup`

#### keys

| key | does |
| --- | --- |
| win | search |
| win + 1-9 | go to that desktop |
| win + shift + 1-9 | take the window there |
| win + q | close |
| win + w | maximise |
| win + enter | powershell |

`music <playlist>` and `manga <name> <url>` download into `media`
