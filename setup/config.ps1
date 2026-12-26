$env:DOCUMENTS = [Environment]::GetFolderPath('MyDocuments', 'DoNotVerify')
$places = 'LOCALAPPDATA', 'APPDATA', 'DOCUMENTS', 'USERPROFILE'

function Test-Match($path, $patterns) {
    [bool]($patterns | Where-Object { $path -like $_ })
}

function Get-ConfigFiles($item) {
    $from = Join-Path $config $item.from
    if (-not (Test-Path -LiteralPath $from)) { return }
    $to = [Environment]::ExpandEnvironmentVariables($item.to)
    foreach ($file in Get-ChildItem -LiteralPath $from -Recurse -File -Force) {
        $path = $file.FullName.Substring($from.Length + 1)
        if (Test-Match $path $item.skip) { continue }
        [pscustomobject]@{
            Path   = $path
            Repo   = $file.FullName
            Live   = Join-Path $to $path
            Expand = Test-Match $path $item.expand
            Merge  = Test-Match $path $item.merge
            Lock   = Test-Match $path $item.lock
        }
    }
}

function Join-Json($old, $new, [switch]$Known) {
    foreach ($p in $new.PSObject.Properties) {
        $now = $old.PSObject.Properties[$p.Name]
        if ($now -and $now.Value -is [Management.Automation.PSCustomObject] -and $p.Value -is [Management.Automation.PSCustomObject]) {
            Join-Json $now.Value $p.Value -Known:$Known
        } elseif ($now) {
            $now.Value = $p.Value
        } elseif (-not $Known) {
            $old | Add-Member NoteProperty $p.Name $p.Value
        }
    }
}

function Join-Text($old, $new, $path, [switch]$Known) {
    if ($path -like '*.json') {
        $all = $old | ConvertFrom-Json
        Join-Json $all ($new | ConvertFrom-Json) -Known:$Known
        return $all | ConvertTo-Json -Depth 50
    }
    $lines = [Collections.Generic.List[string]]($old.TrimEnd() -split '\r?\n')
    $from = -1
    foreach ($line in $new.TrimEnd() -split '\r?\n') {
        if ($line -match '^\[.+\]$') {
            $from = $lines.IndexOf($line)
            if ($from -lt 0 -and -not $Known) { $lines.Add($line); $from = $lines.Count - 1 }
            continue
        }
        if ($line -notmatch '^([^=\[]+)=') { continue }
        $key = $matches[1]
        $to = $from + 1
        while ($to -lt $lines.Count -and $lines[$to] -notmatch '^\[.+\]$' -and -not $lines[$to].StartsWith("$key=")) { $to++ }
        if ($to -lt $lines.Count -and $lines[$to].StartsWith("$key=")) { $lines[$to] = $line } elseif (-not $Known) { $lines.Insert($from + 1, $line) }
    }
    ($lines -join "`n") + "`n"
}

function Convert-Places($text, [switch]$Back) {
    foreach ($place in $places) {
        $real = [Environment]::GetEnvironmentVariable($place).Replace('\', '\\')
        $text = if ($Back) { $text.Replace($real, "%$place%") } else { $text.Replace("%$place%", $real) }
    }
    $text
}

function Get-Wanted($file) {
    $text = [IO.File]::ReadAllText($file.Repo)
    if ($file.Expand) { $text = Convert-Places $text }
    if (-not $file.Merge -or -not (Test-Path -LiteralPath $file.Live)) { return $text }
    $live = [IO.File]::ReadAllText($file.Live)
    $joined = Join-Text $live $text $file.Path
    if ($joined -ceq (Join-Text $live $live $file.Path)) { $live } else { $joined }
}

function Test-Same($file) {
    if (-not (Test-Path -LiteralPath $file.Live)) { return $false }
    if ($file.Expand -or $file.Merge) { return [IO.File]::ReadAllText($file.Live) -ceq (Get-Wanted $file) }
    (Get-FileHash -LiteralPath $file.Repo).Hash -eq (Get-FileHash -LiteralPath $file.Live).Hash
}

function Lock-File($path) {
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    icacls $path /inheritance:r /grant:r "*${me}:F" '*S-1-5-18:F' '*S-1-5-32-544:F' | Out-Null
    if ($LASTEXITCODE) { throw "could not lock $path" }
}

function Copy-Config($item) {
    $changed = 0
    $stamp = Get-Date -Format 'yyyy-MM-dd-HHmmss'
    foreach ($file in Get-ConfigFiles $item) {
        if (Test-Same $file) { continue }
        $changed++
        if ($Plan) { continue }
        if (Test-Path -LiteralPath $file.Live) {
            $keep = Join-Path $state "backup\$stamp\$($item.name)\$($file.Path)"
            [void](New-Folder (Split-Path $keep))
            Copy-Item -LiteralPath $file.Live $keep -Force
        }
        [void](New-Folder (Split-Path $file.Live))
        if ($file.Expand -or $file.Merge) { [IO.File]::WriteAllText($file.Live, (Get-Wanted $file)) }
        else { Copy-Item -LiteralPath $file.Repo $file.Live -Force; Unblock-File -LiteralPath $file.Live }
        if ($file.Lock) { Lock-File $file.Live }
    }
    if ($changed) { "$changed files" } else { 'up to date' }
}

function Save-Config($item) {
    $changed = 0
    foreach ($file in Get-ConfigFiles $item) {
        if (-not (Test-Path -LiteralPath $file.Live) -or (Test-Same $file)) { continue }
        $changed++
        if (-not $file.Expand -and -not $file.Merge) { Copy-Item -LiteralPath $file.Live $file.Repo -Force; continue }
        $text = [IO.File]::ReadAllText($file.Live)
        if ($file.Merge) { $text = Join-Text ([IO.File]::ReadAllText($file.Repo)) $text $file.Path -Known }
        if ($file.Expand) { $text = Convert-Places $text -Back }
        [IO.File]::WriteAllText($file.Repo, $text)
    }
    if ($changed) { "$changed files" } else { 'no changes' }
}

function Set-Minecraft {
    $copied = foreach ($from in Get-ChildItem (Join-Path $config 'prism\instances\*\minecraft') -Directory) {
        $to = Join-Path $env:APPDATA "PrismLauncher\instances\$($from.Parent.Name)\minecraft"
        if (Test-Path -LiteralPath (Join-Path $to 'mods')) { continue }
        foreach ($name in 'mods', 'resourcepacks', 'saves') {
            $folder = Join-Path $from.FullName $name
            if (-not (Test-Path -LiteralPath $folder)) { continue }
            Run "$env:SystemRoot\System32\robocopy.exe" @($folder, (Join-Path $to $name), '/E', '/NJH', '/NJS', '/NFL', '/NDL') -ok (0..7) -log 'minecraft'
        }
        $from.Parent.Name
    }
    if ($copied) { "mods, packs and worlds for $($copied -join ' and ')" } else { 'yours are left alone' }
}

function Start-Script($names) {
    foreach ($name in $names) { Start-ScheduledTask $name '\windows-setup\' -ErrorAction SilentlyContinue }
}

function Set-Startup {
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $when = New-ScheduledTaskTrigger -AtLogOn -User $me
    $who = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Limited
    $ahk = Join-Path $programs 'AutoHotkey'
    $snap = Join-Path $env:APPDATA 'AltSnap'
    foreach ($name in 'wm', 'ui', 'revert') { Set-Task $name (Join-Path $ahk 'AutoHotkey64.exe') "$name.ahk" $ahk $when $who }
    Set-Task 'altsnap' (Join-Path $snap 'AltSnap.exe') '' $snap $when $who
    $pods = Join-Path $env:ProgramFiles 'WPods'
    if (Test-Path "$pods\WPods.exe") {
        Set-Task 'wpods' "$pods\WPods.exe" '--startup' $pods $when $who
        Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'WPods' -ErrorAction SilentlyContinue
        if (-not (Get-Process WPods -ErrorAction SilentlyContinue)) { Start-Script 'wpods' }
    }
    foreach ($name in 'wm', 'ui', 'revert', 'AltSnap') { Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup', 'Create')) "$name.lnk") -ErrorAction SilentlyContinue }
    if (-not (Get-Process AltSnap -ErrorAction SilentlyContinue)) { Start-Script 'altsnap' }
    Start-Script 'wm', 'ui', 'revert'
    'bar, keys, altsnap and wpods'
}

function Set-Policy($key, $extensions) {
    if (-not (Test-Path $key)) { [void](New-Item $key -Force) }
    Set-ItemProperty $key ExtensionSettings ($extensions | ConvertTo-Json -Depth 5 -Compress)
}

function Get-LibreWolfProfile {
    $base = Join-Path $env:APPDATA 'librewolf'
    $ini = Join-Path $base 'profiles.ini'
    if (-not (Test-Path $ini)) { return }
    $section = ''
    $default = $null
    foreach ($line in [IO.File]::ReadAllLines($ini)) {
        if ($line -match '^\[(.+)\]') { $section = $matches[1] }
        elseif ($section -like 'Install*' -and $line -match '^Default=(.+)$') { $default = $matches[1] }
    }
    if (-not $default) { return }
    if ([IO.Path]::IsPathRooted($default)) { $default } else { Join-Path $base $default.Replace('/', '\') }
}

function Stop-Spare {
    $keys = Get-CimInstance Win32_Process -Filter "Name = 'AutoHotkey64.exe'" | Where-Object CommandLine -like '*wm.ahk*'
    if (-not $keys) { return }
    foreach ($one in $keys) { taskkill /PID $one.ProcessId 2>$null | Out-Null }
    $deadline = (Get-Date).AddSeconds(6)
    while ((Get-Process librewolf -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 200 }
}

function Set-LibreWolf {
    $exe = Join-Path $env:ProgramFiles 'LibreWolf\librewolf.exe'
    if (-not (Test-Path $exe)) { throw 'librewolf is not installed' }
    Stop-Spare
    if (Get-Process librewolf -ErrorAction SilentlyContinue) { throw 'close librewolf first' }
    $settings = [ordered]@{ '*' = @{ installation_mode = 'allowed'; allowed_types = @('dictionary', 'extension', 'sitepermission', 'theme') } }
    foreach ($extension in (Read-Json (Join-Path $config 'librewolf\extensions.json')).PSObject.Properties) {
        $settings[$extension.Value] = @{
            installation_mode = 'normal_installed'
            install_url       = "https://addons.mozilla.org/firefox/downloads/latest/$($extension.Name)/latest.xpi"
            private_browsing  = $extension.Name -eq 'ublock-origin'
        }
    }
    Set-Policy 'HKLM:\SOFTWARE\Policies\Mozilla\LibreWolf' $settings
    Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Mozilla\LibreWolf' NoDefaultBookmarks 0 -Type DWord
    Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Mozilla\LibreWolf' SearchEngines ([string[]][IO.File]::ReadAllLines((Join-Path $config 'librewolf\search.json'))) -Type MultiString
    $overrides = New-Folder (Join-Path $env:USERPROFILE '.librewolf')
    Copy-Item (Join-Path $config 'librewolf\librewolf.overrides.cfg'), (Join-Path $config 'librewolf\bookmarks.html') $overrides -Force
    $folder = Get-LibreWolfProfile
    if (-not $folder) {
        $first = Start-Process $exe @('--headless', 'about:blank') -PassThru
        $deadline = (Get-Date).AddSeconds(60)
        while (-not ($folder = Get-LibreWolfProfile) -and (Get-Date) -lt $deadline) { Start-Sleep 1 }
        Start-Sleep 5
        Get-CimInstance Win32_Process -Filter "Name = 'librewolf.exe'" | Where-Object { $_.CommandLine -like '*--headless*' -or $_.ParentProcessId -eq $first.Id } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        if (-not $folder) { throw 'librewolf made no profile, open it once and run setup config again' }
    }
    Copy-Item (Join-Path $config 'librewolf\chrome'), (Join-Path $config 'librewolf\customKeys.json') $folder -Recurse -Force
    Run (Get-Python) @((Join-Path $PSScriptRoot 'addons.py'), (Join-Path $folder 'storage-sync-v2.sqlite'), (Join-Path $config 'librewolf')) -log 'addons'
    Run (Get-Python) @((Join-Path $PSScriptRoot 'bitwarden.py'), $exe, $folder, (Join-Path $config 'private\bitwarden.json')) -log 'bitwarden'
    'extensions, settings and theme'
}

function Set-Obsidian {
    $vault = Join-Path $config 'obsidian'
    if (-not (Test-Path -LiteralPath $vault)) { throw 'put the vault in config\obsidian first' }
    $file = Join-Path (New-Folder (Join-Path $env:APPDATA 'obsidian')) 'obsidian.json'
    $settings = if (Test-Path $file) { Read-Json $file } else { [pscustomobject]@{ vaults = [pscustomobject]@{}; frame = 'hidden' } }
    $vaults = $settings.vaults.PSObject.Properties
    if (@($vaults | ForEach-Object { $_.Value.path }) -contains $vault) { return 'up to date' }
    $moved = $vaults | Where-Object { (Split-Path $_.Value.path -Leaf) -eq 'obsidian' -and -not (Test-Path -LiteralPath $_.Value.path) } | Select-Object -First 1
    if ($moved) { $moved.Value.path = $vault }
    else { $vaults.Add([Management.Automation.PSNoteProperty]::new([guid]::NewGuid().ToString('n').Substring(0, 16), @{ path = $vault; ts = [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); open = $true })) }
    [IO.File]::WriteAllText($file, ($settings | ConvertTo-Json -Depth 5 -Compress))
    'config\obsidian'
}

function Invoke-Config($names) {
    Write-Title 'config'
    $special = [ordered]@{ 'librewolf' = { try { Set-LibreWolf } finally { Start-Script 'wm' } }; 'minecraft' = { Set-Minecraft }; 'obsidian' = { Set-Obsidian }; 'startup' = { Set-Startup } }
    $files = @($names | Where-Object { $_ -and -not $special.Contains($_) })
    foreach ($item in $(if ($files -or -not $names) { Select-Named (Read-Json (Join-Path $config 'files.json')) $files 'config' })) {
        Step $item.name $(if ($Plan) { "$(Copy-Config $item), $($item.to)" }) { Copy-Config $item }
    }
    foreach ($name in $special.Keys) {
        if (-not $names -or $names -contains $name) { Step $name 'set up' $special[$name] }
    }
}

function Invoke-Save($names) {
    Write-Title 'save'
    $files = @($names | Where-Object { $_ -and $_ -ne 'displays' })
    foreach ($item in $(if ($files -or -not $names) { Select-Named (Read-Json (Join-Path $config 'files.json')) $files 'config' })) {
        if (-not $item.nosave) { Step $item.name "copy back into config\$($item.from)" { Save-Config $item } }
    }
    if (-not $names -or $names -contains 'displays') { Step 'displays' 'copy back into config\displays.json' { Save-Displays } }
}
