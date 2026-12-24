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

function Sync-Saves {
    $world = 'instances\26.1.2\minecraft\saves\main'
    $live = Join-Path $env:APPDATA "PrismLauncher\$world"
    $repo = Join-Path $config "prism\$world"
    if ((Test-Path -LiteralPath $live) -or -not (Test-Path -LiteralPath $repo)) { return 'left alone' }
    Run "$env:SystemRoot\System32\robocopy.exe" @($repo, $live, '/E', '/NJH', '/NJS', '/NFL', '/NDL') -ok (0..7) -log 'saves'
    'copied'
}

function Get-Modrinth($path, $body) {
    $call = @{ Uri = "https://api.modrinth.com/v2/$path"; UserAgent = 'windows-setup' }
    if ($body) { $call += @{ Method = 'Post'; ContentType = 'application/json'; Body = $body | ConvertTo-Json } }
    Invoke-RestMethod @call
}

function Get-Hashes($folder) {
    $files = @{}
    foreach ($file in Get-ChildItem -LiteralPath $folder -File) { $files[(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA1).Hash.ToLower()] = $file }
    $files
}

function Get-Game($instance) { Join-Path $env:APPDATA "PrismLauncher\instances\$instance\minecraft" }

function Sync-Mods {
    if (Get-CimInstance Win32_Process -Filter "Name like 'java%'" | Where-Object { $_.CommandLine -like '*PrismLauncher*' }) { throw 'close minecraft first' }
    $keep = Join-Path $state "backup\$(Get-Date -Format 'yyyy-MM-dd-HHmmss')\mods"
    $new = 0
    foreach ($instance in (Read-Json (Join-Path $config 'mods.json')).PSObject.Properties) {
        $game = Get-Game $instance.Name
        foreach ($kind in 'mods', 'resourcepacks') {
            $folder = New-Folder (Join-Path $game $kind)
            $wanted = @($instance.Value.$kind.PSObject.Properties)
            $versions = Get-Modrinth "versions?ids=$([Uri]::EscapeDataString((ConvertTo-Json @($wanted.Value) -Compress)))"
            $have = Get-Hashes $folder
            $missing = foreach ($item in $wanted) {
                $version = $versions | Where-Object { $_.id -eq $item.Value }
                if (-not $version) { throw "modrinth has no $($item.Name) $($item.Value)" }
                $file = $version.files | Sort-Object primary -Descending | Select-Object -First 1
                $name = if ($kind -eq 'mods') { $file.filename } else { $item.Name }
                if ($instance.Value.off -contains $item.Name) { $name += '.disabled' }
                $live = $have[$file.hashes.sha1]
                if (-not $live) { @{ to = Join-Path $folder $name; url = $file.url; sha1 = $file.hashes.sha1 }; continue }
                if ($live.Name -cne $name) { Rename-Item -LiteralPath $live.FullName $name }
                $have.Remove($file.hashes.sha1)
            }
            if ($have.Count) {
                $known = Get-Modrinth 'version_files' @{ hashes = @($have.Keys); algorithm = 'sha1' }
                foreach ($old in $known.PSObject.Properties) {
                    if ($versions.project_id -notcontains $old.Value.project_id) { continue }
                    Move-Item -LiteralPath $have[$old.Name].FullName (New-Folder (Join-Path $keep "$($instance.Name)\$kind")) -Force
                }
            }
            $index = Join-Path $folder '.index'
            if ($missing -and (Test-Path -LiteralPath $index)) { Move-Item -LiteralPath $index (New-Folder (Join-Path $keep "$($instance.Name)\$kind")) }
            foreach ($item in $missing) {
                (New-Object Net.WebClient).DownloadFile($item.url, $item.to)
                if ((Get-FileHash -LiteralPath $item.to -Algorithm SHA1).Hash -ne $item.sha1) {
                    Remove-Item -LiteralPath $item.to
                    throw "$(Split-Path $item.to -Leaf) doesn't match its checksum"
                }
                $new++
            }
        }
    }
    if ($new) { "$new new" } else { 'up to date' }
}

function Save-Mods {
    $file = Join-Path $config 'mods.json'
    $unknown = @()
    $list = foreach ($instance in (Read-Json $file).PSObject.Properties.Name) {
        $maps = [ordered]@{ mods = @{}; off = @(); resourcepacks = @{} }
        foreach ($kind in 'mods', 'resourcepacks') {
            $have = Get-Hashes (Join-Path (Get-Game $instance) $kind)
            $known = Get-Modrinth 'version_files' @{ hashes = @($have.Keys); algorithm = 'sha1' }
            $projects = Get-Modrinth "projects?ids=$([Uri]::EscapeDataString((ConvertTo-Json @($known.PSObject.Properties.Value.project_id) -Compress)))"
            foreach ($hash in $have.Keys) {
                $name = $have[$hash].Name -replace '\.disabled$'
                $version = $known.$hash
                if (-not $version) { $unknown += $name; continue }
                if ($kind -eq 'mods') { $name = ($projects | Where-Object { $_.id -eq $version.project_id }).slug }
                $maps[$kind][$name] = $version.id
                if ($have[$hash].Extension -eq '.disabled') { $maps.off += $name }
            }
        }
        $mods, $packs = foreach ($kind in 'mods', 'resourcepacks') {
            ($maps[$kind].Keys | Sort-Object | ForEach-Object { '      "{0}": "{1}"' -f $_, $maps[$kind][$_] }) -join ",`n"
        }
        $off = ($maps.off | Sort-Object | ForEach-Object { '"{0}"' -f $_ }) -join ', '
        '  "{0}": {{{4}    "mods": {{{4}{1}{4}    }},{4}    "off": [{2}],{4}    "resourcepacks": {{{4}{3}{4}    }}{4}  }}' -f $instance, $mods, $off, $packs, "`n"
    }
    [IO.File]::WriteAllText($file, "{`n$($list -join ",`n")`n}`n")
    if ($unknown) { "saved, not on modrinth: $($unknown -join ', ')" } else { 'saved' }
}

function Set-Startup {
    $folder = [Environment]::GetFolderPath('Startup', 'Create')
    New-Shortcut (Join-Path $folder 'AltSnap.lnk') (Join-Path $env:APPDATA 'AltSnap\AltSnap.exe')
    $ahk = Join-Path $programs 'AutoHotkey'
    New-Shortcut (Join-Path $folder 'wm.lnk') (Join-Path $ahk 'AutoHotkey64.exe') '"wm.ahk"' $ahk
    'altsnap and wm'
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

function Set-LibreWolf {
    $exe = Join-Path $env:ProgramFiles 'LibreWolf\librewolf.exe'
    if (-not (Test-Path $exe)) { throw 'librewolf is not installed' }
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
    Run (Get-Python) @((Join-Path $PSScriptRoot 'darkreader.py'), (Join-Path $folder 'storage-sync-v2.sqlite'), (Join-Path $config 'librewolf\darkreader.json')) -log 'darkreader'
    'extensions, settings and theme'
}

function Set-Obsidian {
    $vault = Join-Path $root 'obsidian'
    if (-not (Test-Path -LiteralPath $vault)) {
        Run (Join-Path $env:ProgramFiles 'Git\cmd\git.exe') @('clone', '-o', 'forgejo', 'https://forgejo.hcg-leo.duckdns.org/hcg-leo/obsidian', $vault) -log 'obsidian'
    }
    $file = Join-Path (New-Folder (Join-Path $env:APPDATA 'obsidian')) 'obsidian.json'
    $settings = if (Test-Path $file) { Read-Json $file } else { [pscustomobject]@{ vaults = [pscustomobject]@{}; frame = 'hidden' } }
    $vaults = $settings.vaults.PSObject.Properties
    if (@($vaults | ForEach-Object { $_.Value.path }) -contains $vault) { return 'up to date' }
    foreach ($old in @($vaults | Where-Object { -not (Test-Path -LiteralPath $_.Value.path) })) { $vaults.Remove($old.Name) }
    $vaults.Add([Management.Automation.PSNoteProperty]::new([guid]::NewGuid().ToString('n').Substring(0, 16), @{ path = $vault; ts = [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); open = $true }))
    [IO.File]::WriteAllText($file, ($settings | ConvertTo-Json -Depth 5 -Compress))
    'vault added'
}

function Invoke-Config($names) {
    Write-Title 'config'
    $special = [ordered]@{ 'librewolf' = { Set-LibreWolf }; 'mods' = { Sync-Mods }; 'obsidian' = { Set-Obsidian }; 'saves' = { Sync-Saves }; 'startup' = { Set-Startup } }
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
    if (-not $names -or $names -contains 'mods') { Step 'mods' 'list the live mods in config\mods.json' { Save-Mods } }
    if ($names -and -not ($names = @($names | Where-Object { $_ -ne 'mods' }))) { return }
    foreach ($item in Select-Named (Read-Json (Join-Path $config 'files.json')) $names 'config') {
        if (-not $item.nosave) { Step $item.name "copy back into config\$($item.from)" { Save-Config $item } }
    }
}
