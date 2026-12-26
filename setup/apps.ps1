function Update-Path {
    $parts = @([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'), $bin, "$env:USERPROFILE\.cargo\bin")
    $env:Path = (($parts -join ';') -split ';' | Where-Object { $_ } | Select-Object -Unique) -join ';'
}

function Add-UserPath($folder) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    $now = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    if (($now -split ';') -notcontains $folder) {
        $key.SetValue('Path', (($folder, $now | Where-Object { $_ }) -join ';'), 'ExpandString')
        [Environment]::SetEnvironmentVariable('windows-setup', $null, 'User')
    }
    $key.Close()
}

function Get-Releases($repo) {
    $cache = Join-Path (New-Folder (Join-Path $state 'releases')) (($repo -replace '/', '.') + '.json')
    if (-not (Test-Path $cache) -or (Get-Item $cache).LastWriteTime -lt (Get-Date).AddHours(-1)) {
        try {
            $reply = Invoke-WebRequest "https://api.github.com/repos/$repo/releases?per_page=10" -UseBasicParsing
        } catch {
            $reset = if ($_.Exception.Response) { $_.Exception.Response.Headers['X-RateLimit-Reset'] }
            if ($_.Exception.Response.StatusCode -eq 403 -and $reset) {
                $at = [DateTimeOffset]::FromUnixTimeSeconds([long]$reset).LocalDateTime.ToString('HH:mm')
                throw "github's hourly limit is used up, run this again after $at"
            }
            throw
        }
        $text = [Text.Encoding]::UTF8.GetString($reply.RawContentStream.ToArray())
        [IO.File]::WriteAllText($cache, $text)
    }
    Read-Json $cache
}

function Get-Release($repo, $pattern, [switch]$Beta) {
    foreach ($release in Get-Releases $repo) {
        if ($release.draft -or ($release.prerelease -and -not $Beta)) { continue }
        $asset = $release.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
        if (-not $asset) { continue }
        return [pscustomobject]@{ Tag = $release.tag_name; Asset = $asset }
    }
    throw "no recent release of $repo has a windows download"
}

function Get-LatestTag($repo) {
    $request = [Net.WebRequest]::Create("https://github.com/$repo/releases/latest")
    $request.AllowAutoRedirect = $false
    $request.UserAgent = 'windows-setup'
    $reply = $request.GetResponse()
    $to = $reply.Headers['Location']
    $reply.Close()
    if ($to -notmatch '/releases/tag/(.+)$') { throw "no release found for $repo" }
    [Uri]::UnescapeDataString($matches[1])
}

function Get-Asset($asset) {
    $file = Join-Path (New-Folder (Join-Path $state 'downloads')) $asset.name
    $want = if ($asset.digest) { ($asset.digest -split ':')[1] }
    if (-not ($want -and (Test-Path -LiteralPath $file) -and (Get-FileHash -LiteralPath $file).Hash -eq $want)) {
        (New-Object Net.WebClient).DownloadFile($asset.browser_download_url, $file)
    }
    if ($want -and (Get-FileHash -LiteralPath $file).Hash -ne $want) {
        Remove-Item -LiteralPath $file
        throw "$($asset.name) doesn't match its checksum"
    }
    $file
}

function Get-Source($app, $tag) {
    $git = (Get-Command git).Source
    $src = Join-Path (New-Folder (Join-Path $build 'src')) $app.name
    if (-not (Test-Path (Join-Path $src '.git'))) {
        Run $git @('-c', 'core.autocrlf=false', 'clone', '--depth', 1, '--branch', $tag, "https://github.com/$($app.source)", $src) -log $app.name
        Run $git @('config', 'core.autocrlf', 'false') $src -log $app.name
    } else {
        Run $git @('fetch', '--depth', 1, 'origin', 'tag', $tag) $src -log $app.name
        Run $git @('checkout', '--force', $tag) $src -log $app.name
        Run $git @('clean', '-fdq') $src -log $app.name
    }
    if ($app.patch) { Run $git @('apply', (Join-Path $config $app.patch)) $src -log $app.name }
    $src
}

function Import-BuildTools {
    if ($env:VSCMD_VER) { return }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) { throw 'needs the visual studio build tools, run setup apps buildtools' }
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'needs the visual studio build tools, run setup apps buildtools' }
    $vars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
    cmd /d /c "`"$vars`" >nul 2>&1 && set" | ForEach-Object {
        $name, $value = $_ -split '=', 2
        if ($name -and $value) { [Environment]::SetEnvironmentVariable($name, $value, 'Process') }
    }
    if (-not $env:VSCMD_VER) { throw 'the visual studio build tools did not load' }
}

function Get-Python {
    $python = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python314\python.exe'
    if (Test-Path $python) { $python } else { (Get-Command python).Source }
}

function New-Venv($name, $packages) {
    $venv = Join-Path (New-Folder (Join-Path $state 'venv')) $name
    $python = Join-Path $venv 'Scripts\python.exe'
    if (-not (Test-Path $python)) {
        Run (Get-Python) @('-m', 'venv', $venv) -log $name
    }
    if ($packages) { Run $python (@('-m', 'pip', 'install', '--quiet', '--upgrade') + $packages) -log $name }
    $venv
}

function Install-Binary($file, $folder = $bin, $name = (Split-Path $file -Leaf)) {
    $target = Join-Path (New-Folder $folder) $name
    $clean = { Get-ChildItem -LiteralPath $folder -Filter "$name.old*" | Remove-Item -Force -ErrorAction SilentlyContinue }
    & $clean
    if (Test-Path -LiteralPath $target) { Move-Item -LiteralPath $target "$target.old$(Get-Date -Format HHmmss)" }
    Copy-Item -LiteralPath $file $target
    & $clean
}

function Invoke-Cargo($app, $src, $package) {
    Import-BuildTools
    $cargo = Join-Path $env:USERPROFILE '.cargo\bin\cargo.exe'
    if (-not (Test-Path $cargo)) { throw 'needs rust, run setup apps rust' }
    $env:CARGO_NET_GIT_FETCH_WITH_CLI = 'true'
    $free = [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB)
    $env:CARGO_BUILD_JOBS = [Math]::Max(2, [Math]::Min([Environment]::ProcessorCount, $free - 2))
    Run $cargo @('build', '--release', '--locked', '-p', $package) $src -log $app.name
    Join-Path $src "target\release"
}

function Install-Flutter($version) {
    $to = Join-Path $build 'flutter'
    $have = Join-Path $to 'version'
    if ((Test-Path $have) -and [IO.File]::ReadAllText($have).Trim() -eq $version) { return $to }
    $all = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json' -UseBasicParsing
    $release = $all.releases | Where-Object { $_.version -eq $version -and $_.channel -eq 'stable' } | Select-Object -First 1
    if (-not $release) { throw "no flutter $version" }
    $zip = Get-Asset ([pscustomobject]@{ name = 'flutter.zip'; digest = "sha256:$($release.sha256)"; browser_download_url = "$($all.base_url)/$($release.archive)" })
    if (Test-Path $to) { Remove-Item -LiteralPath $to -Recurse -Force }
    Run "$env:SystemRoot\System32\tar.exe" @('-xf', $zip, '-C', (New-Folder $build)) -log 'flutter'
    [IO.File]::WriteAllText($have, $version)
    $to
}

$menu = [Environment]::GetFolderPath('Programs', 'Create')
$recipes = @{
    'ripgrep' = {
        param($app, $src)
        Install-Binary (Join-Path (Invoke-Cargo $app $src 'ripgrep') 'rg.exe')
    }
    'rtk' = {
        param($app, $src)
        Install-Binary (Join-Path (Invoke-Cargo $app $src 'rtk') 'rtk.exe')
    }
    'lightcraft' = {
        param($app, $src)
        $folder = Join-Path $programs 'LightCraft'
        Install-Binary (Join-Path (Invoke-Cargo $app $src 'lightcraft') 'lightcraft.exe') $folder
        New-Shortcut (Join-Path $menu 'LightCraft.lnk') (Join-Path $folder 'lightcraft.exe')
    }
    'yt-dlp' = {
        param($app, $src)
        $python = Join-Path (New-Venv 'yt-dlp') 'Scripts\python.exe'
        Run $python @('devscripts/install_deps.py', '--include-extra', 'curl-cffi', '--include-group', 'pyinstaller') $src -log $app.name
        Run $python @('devscripts/make_lazy_extractors.py') $src -log $app.name
        Run $python @('-m', 'bundle.pyinstaller') $src -log $app.name
        Install-Binary (Join-Path $src 'dist\yt-dlp.exe')
    }
    'altsnap' = {
        param($app, $src)
        Import-BuildTools
        Run "$env:SystemRoot\System32\cmd.exe" @('/d', '/c', '.\mkmsvc.bat') $src -log $app.name
        $folder = Join-Path $env:APPDATA 'AltSnap'
        Get-Process AltSnap -ErrorAction SilentlyContinue | Stop-Process -Force
        Install-Binary (Join-Path $src 'altsnap.exe') $folder 'AltSnap.exe'
        Install-Binary (Join-Path $src 'hooks.dll') $folder
        Start-Script 'AltSnap'
    }
    'autohotkey' = {
        param($app, $src)
        Import-BuildTools
        $msbuild = (Get-Command msbuild.exe).Source
        Run $msbuild @('AutoHotkeyx.sln', '/m', '/nologo', '/verbosity:minimal', '/p:Configuration=Release', '/p:Platform=x64') $src -log $app.name
        Get-Process AutoHotkey64 -ErrorAction SilentlyContinue | Stop-Process -Force
        Install-Binary (Join-Path $src 'bin\AutoHotkey64.exe') (Join-Path $programs 'AutoHotkey')
        Start-Script 'wm', 'ui', 'revert'
    }
    'discord' = {
        param($app, $src)
        $venv = New-Venv 'discord' @('cmake', 'libclang')
        $nasm = Join-Path $env:LOCALAPPDATA 'bin\NASM\nasm.exe'
        if (-not (Test-Path $nasm)) { $nasm = Join-Path $env:ProgramFiles 'NASM\nasm.exe' }
        if (-not (Test-Path $nasm)) { throw 'needs nasm, run setup apps nasm' }
        $env:Path = "$venv\Scripts;$(Split-Path $nasm);$env:Path"
        $env:NASM = $nasm
        $env:ASM_NASM = $nasm
        $env:LIBCLANG_PATH = "$venv\Lib\site-packages\clang\native"
        $env:CARGO_PROFILE_RELEASE_LTO = 'false'
        try {
            $exe = Join-Path (Invoke-Cargo $app $src 'rustcord') 'rustcord.exe'
        } finally {
            Remove-Item Env:CARGO_PROFILE_RELEASE_LTO
        }
        $folder = Join-Path $programs 'Discord'
        Install-Binary $exe $folder
        New-Shortcut (Join-Path $menu 'Discord.lnk') (Join-Path $folder 'rustcord.exe')
    }
    'localsend' = {
        param($app, $src)
        $words = Join-Path $src 'app\lib\gen\strings_en.g.dart'
        $lower = { param($part) if ($part.Length -eq 1) { $part.Value.ToLower() } else { $part.Value } }
        $text = [regex]::Replace([IO.File]::ReadAllText($words), "(?m)(?<!^ *///.*)'(?:\\.|\$\{[^}]*\}|[^'\\\r\n])*'", { param($line) [regex]::Replace($line.Value, '\$\{[^}]*\}|\\.|[A-Z]', $lower) })
        [IO.File]::WriteAllText($words, $text)
        $flutter = Join-Path (Install-Flutter (Read-Json (Join-Path $src '.fvmrc')).flutter) 'bin\flutter.bat'
        $env:PUB_CACHE = Join-Path $build 'pub'
        $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
        foreach ($step in 'pub get', 'build windows --release') {
            Run "$env:SystemRoot\System32\cmd.exe" (@('/d', '/c', $flutter) + ($step -split ' ')) (Join-Path $src 'app') -log $app.name
        }
        Get-Process localsend_app -ErrorAction SilentlyContinue | Stop-Process -Force
        $folder = New-Folder (Join-Path $programs 'LocalSend')
        Copy-Item (Join-Path $src 'app\build\windows\x64\runner\Release\*') $folder -Recurse -Force
        New-Shortcut (Join-Path $menu 'LocalSend.lnk') (Join-Path $folder 'localsend_app.exe')
        Remove-Item (Join-Path $build 'flutter'), (Join-Path $build 'pub'), (Join-Path $state 'downloads\flutter.zip') -Recurse -Force -ErrorAction SilentlyContinue
    }
}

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
        $from = if ($file -like '*.exe') { Split-Path $file } else { Expand-Zip $file }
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
    if ((Test-App $app) -and (Get-Versions)[$app.name] -eq $version) { return "$tag already" }
    & $recipes[$app.name] $app (Get-Source $app $tag) | Out-Null
    Set-Version $app.name $version
    "$tag built"
}

function Complete-App($name) {
    if ($name -eq 'mpv') {
        $mpv = Join-Path $programs 'mpv\mpv.exe'
        Run $mpv @('--register') -log 'mpv'
        New-Shortcut (Join-Path $menu 'mpv.lnk') $mpv '--player-operation-mode=pseudo-gui'
    } elseif ($name -eq 'altsnap') {
        New-Shortcut (Join-Path $menu 'AltSnap.lnk') (Join-Path $env:APPDATA 'AltSnap\AltSnap.exe')
    } elseif ($name -eq 'wpods') {
        $css = Join-Path $env:ProgramFiles 'WPods\web\app.css'
        $text = ([IO.File]::ReadAllText($css) -split '/\* nord \*/')[0].TrimEnd()
        [IO.File]::WriteAllText($css, "$text`n" + [IO.File]::ReadAllText((Join-Path $config 'patches\wpods.css')))
        Copy-Item (Join-Path $config 'patches\wpods.js') (Join-Path $env:ProgramFiles 'WPods\web\osd.js') -Force
        Copy-Item (Join-Path $config 'patches\wpods-popup.js') (Join-Path $env:ProgramFiles 'WPods\web\popup.js') -Force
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

function Invoke-Apps($names) {
    Write-Title 'apps'
    foreach ($app in Select-Named (Read-Json (Join-Path $config 'apps.json')) $names 'app') {
        $from = if ($app.source) { "build $($app.source) $($app.tag)" } elseif ($app.repo) { "release of $($app.repo)" } elseif ($app.winget) { "winget $($app.winget)" } else { $app.script }
        Step $app.name $from.Trim() { Install-App $app }
    }
    Step 'path' "add $bin" { [void](New-Folder $bin); Add-UserPath $bin; 'done' }
}
