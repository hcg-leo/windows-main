function Get-Versions {
    $file = Join-Path $state 'versions.json'
    $versions = @{}
    if (Test-Path $file) { (Read-Json $file).PSObject.Properties | ForEach-Object { $versions[$_.Name] = $_.Value } }
    $versions
}

function Set-Version($name, $version) {
    $versions = Get-Versions
    $versions[$name] = $version
    [IO.File]::WriteAllText((Join-Path $state 'versions.json'), ($versions | ConvertTo-Json))
}

function Test-App($app) {
    [bool]($app.check | Where-Object { Test-Path ([Environment]::ExpandEnvironmentVariables($_)) })
}

function Expand-Zip($zip) {
    $to = Join-Path $state "unpacked\$([IO.Path]::GetFileNameWithoutExtension($zip))"
    if (Test-Path $to) { Remove-Item -LiteralPath $to -Recurse -Force }
    Run "$env:SystemRoot\System32\tar.exe" @('-xf', $zip, '-C', (New-Folder $to)) -log 'unzip'
    $to
}

function Install-Winget($app) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe
        Update-Path
    }
    $verb = if (Test-App $app) { 'upgrade' } else { 'install' }
    $list = @($verb, '--id', $app.winget, '--exact', '--accept-source-agreements', '--accept-package-agreements', '--disable-interactivity')
    $list += '--source', $(if ($app.store) { 'msstore' } else { 'winget' })
    if ($app.override) { $list += '--override', $app.override } else { $list += '--silent' }
    $ok = 0, 3010, -1978335189, -1978335135
    try {
        try { Run (Get-Command winget).Source $list -ok $ok -log $app.name }
        catch { Start-Sleep 5; Run (Get-Command winget).Source $list -ok $ok -log $app.name }
    } catch {
        if ($verb -eq 'upgrade' -or -not (Test-App $app)) { throw }
    }
    if ($verb -eq 'upgrade') { 'up to date' } else { 'installed' }
}

function Install-Release($app) {
    $release = Get-Release $app.repo $app.asset
    $version = if ($release.Asset.digest) { "$($release.Tag) $($release.Asset.digest)" } else { $release.Tag }
    if ((Test-App $app) -and (Get-Versions)[$app.name] -eq $version) { return "$($release.Tag) already" }
    $file = Get-Asset $release.Asset
    if ($app.bin) {
        $from = Expand-Zip $file
        foreach ($name in $app.bin) {
            Install-Binary (Get-ChildItem $from -Recurse -Filter $name | Select-Object -First 1).FullName
        }
    } elseif ($app.folder) {
        $to = New-Folder (Join-Path $programs $app.folder)
        Get-ChildItem (Expand-Zip $file) | Copy-Item -Destination $to -Recurse -Force
    } elseif ($file -like '*.msi') {
        Run "$env:SystemRoot\System32\msiexec.exe" @('/i', $file, '/qn', '/norestart') -ok @(0, 3010)
    } else {
        Run $file ($app.args -split ' ') -ok @(0, 3010)
    }
    Set-Version $app.name $version
    $release.Tag
}

function Install-Source($app) {
    $tag = if ($app.tag) { $app.tag } else { Get-LatestTag $app.source }
    $version = $tag
    if ($app.patch) { $version += ' ' + (Get-FileHash (Join-Path $config $app.patch)).Hash.Substring(0, 12) }
    if ((Test-App $app) -and (Get-Versions)[$app.name] -eq $version -and -not $Force) { return "$tag already" }
    Build-App $app $tag | Out-Null
    Set-Version $app.name $version
    "$tag built"
}

function Complete-App($name) {
    $menu = [Environment]::GetFolderPath('Programs', 'Create')
    switch ($name) {
        'mpv' {
            $mpv = Join-Path $programs 'mpv\mpv.exe'
            Run $mpv @('--register') -log 'mpv'
            New-Shortcut (Join-Path $menu 'mpv.lnk') $mpv '--player-operation-mode=pseudo-gui'
        }
        'altsnap' { New-Shortcut (Join-Path $menu 'AltSnap.lnk') (Join-Path $env:APPDATA 'AltSnap\AltSnap.exe') }
    }
}

function Install-App($app) {
    Update-Path
    $said = if ($app.source) { Install-Source $app }
    elseif ($app.repo) { Install-Release $app }
    elseif ($app.winget) { Install-Winget $app }
    elseif (Test-App $app) { 'updates itself' }
    else {
        Run "$PSHOME\powershell.exe" @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', "irm $($app.script) | iex") -log $app.name
        'installed'
    }
    Complete-App $app.name
    $said
}

function Get-Apps($names) {
    $all = Read-Json (Join-Path $config 'apps.json')
    if (-not $names) { return $all | Where-Object { -not $_.extra } }
    foreach ($name in $names) {
        $app = $all | Where-Object { $_.name -eq $name }
        if (-not $app) { throw "no app called $name, there is $($all.name -join ', ')" }
        $app
    }
}

function Invoke-Apps($names) {
    Write-Title 'apps'
    foreach ($app in Get-Apps $names) {
        $from = if ($app.source) { "build $($app.source) $($app.tag)" } elseif ($app.repo) { "release of $($app.repo)" } elseif ($app.winget) { "winget $($app.winget)" } else { $app.script }
        Step $app.name $from.Trim() { Install-App $app }
    }
    Step 'path' "add $bin" { [void](New-Folder $bin); Add-UserPath $bin; 'done' }
}
