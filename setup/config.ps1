$env:DOCUMENTS = [Environment]::GetFolderPath('MyDocuments', 'DoNotVerify')
$places = 'LOCALAPPDATA', 'APPDATA', 'DOCUMENTS', 'USERPROFILE'

function Get-Configs($names) {
    $all = Read-Json (Join-Path $config 'files.json')
    if (-not $names) { return $all }
    foreach ($name in $names) {
        $found = $all | Where-Object { $_.name -eq $name }
        if (-not $found) { throw "no config called $name, there is $($all.name -join ', ')" }
        $found
    }
}

function Get-Tree($folder, $under = '') {
    foreach ($entry in Get-ChildItem -LiteralPath $folder -Force) {
        $path = $(if ($under) { "$under\$($entry.Name)" } else { $entry.Name })
        if ($entry.PSIsContainer) { Get-Tree $entry.FullName $path }
        else { [pscustomobject]@{ Path = $path; Full = $entry.FullName } }
    }
}

function Get-ConfigFiles($item) {
    $from = Join-Path $config $item.from
    if (-not (Test-Path -LiteralPath $from)) { return }
    $to = [Environment]::ExpandEnvironmentVariables($item.to)
    foreach ($entry in Get-Tree $from) {
        $skipped = $item.skip | Where-Object { $entry.Path -like $_ }
        if ($skipped) { continue }
        [pscustomobject]@{
            Path   = $entry.Path
            Repo   = $entry.Full
            Live   = Join-Path $to $entry.Path
            Expand = [bool]($item.expand -contains $entry.Path)
        }
    }
}

function Read-Config($file, [switch]$FromRepo) {
    $path = if ($FromRepo) { $file.Repo } else { $file.Live }
    $text = [IO.File]::ReadAllText($path)
    foreach ($place in $places) {
        $real = [Environment]::GetEnvironmentVariable($place).Replace('\', '\\')
        $text = if ($FromRepo) { $text.Replace("%$place%", $real) } else { $text.Replace($real, "%$place%") }
    }
    [Text.Encoding]::UTF8.GetBytes($text)
}

function Test-Same($file) {
    if (-not (Test-Path -LiteralPath $file.Live)) { return $false }
    if ($file.Expand) {
        return [Convert]::ToBase64String((Read-Config $file -FromRepo)) -eq [Convert]::ToBase64String([IO.File]::ReadAllBytes($file.Live))
    }
    (Get-FileHash -LiteralPath $file.Repo).Hash -eq (Get-FileHash -LiteralPath $file.Live).Hash
}

function Copy-Config($item) {
    $changed = 0
    $stamp = Get-Date -Format 'yyyy-MM-dd-HHmmss'
    foreach ($file in Get-ConfigFiles $item) {
        if (Test-Same $file) { continue }
        if (Test-Path -LiteralPath $file.Live) {
            $keep = Join-Path $state "backup\$stamp\$($item.name)\$($file.Path)"
            [void](New-Folder (Split-Path $keep))
            Copy-Item -LiteralPath $file.Live $keep -Force
        }
        [void](New-Folder (Split-Path $file.Live))
        if ($file.Expand) { [IO.File]::WriteAllBytes($file.Live, (Read-Config $file -FromRepo)) }
        else { Copy-Item -LiteralPath $file.Repo $file.Live -Force; Unblock-File -LiteralPath $file.Live }
        $changed++
    }
    if ($changed) { "$changed files" } else { 'up to date' }
}

function Save-Config($item) {
    $changed = 0
    foreach ($file in Get-ConfigFiles $item) {
        if (-not (Test-Path -LiteralPath $file.Live) -or (Test-Same $file)) { continue }
        if ($file.Expand) { [IO.File]::WriteAllBytes($file.Repo, (Read-Config $file)) }
        else { Copy-Item -LiteralPath $file.Live $file.Repo -Force }
        $changed++
    }
    if ($changed) { "$changed files" } else { 'no changes' }
}

function Sync-Saves {
    $world = 'instances\26.1.2\minecraft\saves\main'
    $live = Join-Path $env:APPDATA "PrismLauncher\$world"
    $repo = Join-Path $config "prism\$world"
    if (-not (Test-Path -LiteralPath $live) -and (Test-Path -LiteralPath $repo)) {
        Run "$env:SystemRoot\System32\robocopy.exe" @($repo, $live, '/E', '/NJH', '/NJS', '/NFL', '/NDL') -ok (0..7) -log 'saves'
        return 'copied'
    }
    if ((Test-Path -LiteralPath $live) -and -not (Test-Path -LiteralPath $repo)) {
        [void](New-Folder (Split-Path $repo))
        [void](New-Item -ItemType Junction -Path $repo -Target $live)
        return 'linked into the repo'
    }
    'left alone'
}

function Set-Startup {
    $folder = [Environment]::GetFolderPath('Startup', 'Create')
    foreach ($old in 'AltSnap.exe - Shortcut.lnk', 'wm.ahk - Shortcut.lnk') {
        $path = Join-Path $folder $old
        if (Test-Path -LiteralPath $path) { Move-Item -LiteralPath $path (New-Folder (Join-Path $state 'backup\startup')) -Force }
    }
    New-Shortcut (Join-Path $folder 'AltSnap.lnk') (Join-Path $env:APPDATA 'AltSnap\AltSnap.exe')
    $ahk = Join-Path $programs 'AutoHotkey'
    New-Shortcut (Join-Path $folder 'wm.lnk') (Join-Path $ahk 'AutoHotkey64.exe') '"wm.ahk"' $ahk
    'altsnap and wm'
}

function Invoke-Config($names) {
    Write-Title 'config'
    $browsers = @('helium', 'librewolf' | Where-Object { -not $names -or $names -contains $_ })
    $configs = @($names | Where-Object { $_ -and $_ -notin 'helium', 'librewolf' })
    foreach ($item in $(if ($configs -or -not $names) { Get-Configs $configs })) {
        if ($Plan) {
            $files = @(Get-ConfigFiles $item)
            $new = @($files | Where-Object { -not (Test-Same $_) }).Count
            Step $item.name "$new of $($files.Count) files to $($item.to)" { }
        } else {
            Step $item.name $item.to { Copy-Config $item }
        }
    }
    if (-not $names -or $names -contains 'prism') { Step 'saves' 'minecraft world, only if there is none' { Sync-Saves } }
    if (-not $names) { Step 'startup' 'altsnap and wm at login' { Set-Startup } }
    Set-Browsers $browsers
}

function Invoke-Save($names) {
    Write-Title 'save'
    foreach ($item in Get-Configs $names) {
        if ($item.nosave) { continue }
        Step $item.name "copy back into config\$($item.from)" { Save-Config $item }
    }
}
