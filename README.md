### windows config

my setup for windows - thats it. nord, square and as little of it as possible

![windows](config/images/windows.png)

#### use

run `setup.bat` and pick something, or just tell it what to do

```
setup all            everything, on a fresh install
setup plan           show what that would do, changes nothing
setup apps zed mpv   install or update apps, or only some of them
setup config zed     put configs in place, old ones get backed up
setup windhawk       square nord windows, taskbar, start and explorer
setup save           copy the live configs back into here
```

for a fresh install put `config/autounattend.xml` on the windows usb, and `windows-main` on the same usb or another drive. windows installs, restarts once by itself, then setup starts on its own

#### how it works

- `config/apps.json` is the list of apps. ripgrep, rtk, yt-dlp, altsnap, autohotkey and discord get built from source, most others come straight from their own releases, and winget does the rest
- `config/files.json` says where each config goes
- `config/powershell` is the prompt, and how the window it opens in looks
- `config/windhawk` has one file per mod. the one for perfectly square corners hooks into dwm, which anticheats might not like, so it only goes on with `setup windhawk dwm`
- backups, logs and downloads go in `%LOCALAPPDATA%\windows-setup`

#### keys

| key | does |
| --- | --- |
| win + 1-9 | go to that desktop |
| win + shift + 1-9 | take the window there |
| win + q | close |
| win + w | maximise |
| win + enter | powershell |

#### files

```
.
├── config
│   ├── ahk
│   │   └── wm.ahk
│   ├── altsnap
│   │   └── AltSnap.ini
│   ├── apps.json
│   ├── autounattend.xml
│   ├── cursors
│   │   └── *.cur
│   ├── discord
│   │   ├── .gitattributes
│   │   ├── minimal.patch
│   │   ├── prefs.json
│   │   ├── rencord.json
│   │   └── themes
│   │       └── nord.css
│   ├── extensions.json
│   ├── files.json
│   ├── git
│   │   └── .gitconfig
│   ├── helium
│   │   ├── bookmarks.html
│   │   ├── flags.json
│   │   └── preferences.json
│   ├── images
│   │   ├── cat.png
│   │   ├── forest.jpg
│   │   ├── futuba.jpg
│   │   ├── mountain.jpg
│   │   ├── musashi.png
│   │   ├── oregairu.png
│   │   └── windows.png
│   ├── librewolf
│   │   ├── chrome
│   │   │   ├── userChrome.css
│   │   │   └── userContent.css
│   │   └── librewolf.overrides.cfg
│   ├── mpv
│   │   ├── input.conf
│   │   └── mpv.conf
│   ├── powershell
│   │   ├── Microsoft.PowerShell_profile.ps1
│   │   └── settings.json
│   ├── registry
│   │   └── *.reg
│   ├── rtk
│   │   ├── config.toml
│   │   └── pipeline.toml
│   ├── windhawk
│   │   └── *.json
│   ├── wpods
│   │   └── settings.json
│   └── zed
│       ├── keymap.json
│       ├── settings.json
│       └── themes
│           └── nord.json
├── setup
│   ├── apps.ps1
│   ├── browsers.ps1
│   ├── build.ps1
│   ├── config.ps1
│   ├── lib.ps1
│   ├── setup.ps1
│   ├── tools.ps1
│   ├── windhawk.ps1
│   └── windows.ps1
├── setup.bat
├── .gitignore
└── README.md
```
