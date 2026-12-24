function Get-Source($app, $tag) {
    $git = (Get-Command git).Source
    $src = Join-Path (New-Folder (Join-Path $state 'src')) $app.name
    if (-not (Test-Path (Join-Path $src '.git'))) {
        Run $git @('-c', 'core.autocrlf=false', 'clone', '--depth', 1, '--branch', $tag, "https://github.com/$($app.source)", $src) -log $app.name
        Run $git @('config', 'core.autocrlf', 'false') $src -log $app.name
    } else {
        Run $git @('fetch', '--depth', 1, 'origin', 'tag', $tag) $src -log $app.name
        Run $git @('checkout', '--force', $tag) $src -log $app.name
        Run $git @('clean', '-fdq') $src -log $app.name
    }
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

function New-Venv($name, $packages) {
    $venv = Join-Path (New-Folder (Join-Path $state 'venv')) $name
    $python = Join-Path $venv 'Scripts\python.exe'
    if (-not (Test-Path $python)) {
        $system = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python314\python.exe'
        if (-not (Test-Path $system)) { $system = (Get-Command python).Source }
        Run $system @('-m', 'venv', $venv) -log $name
    }
    if ($packages) { Run $python (@('-m', 'pip', 'install', '--quiet', '--upgrade') + $packages) -log $name }
    $venv
}

function Install-Binary($file, $folder = $bin, $name = (Split-Path $file -Leaf)) {
    $target = Join-Path (New-Folder $folder) $name
    if (Test-Path -LiteralPath $target) {
        Remove-Item -LiteralPath "$target.old" -ErrorAction SilentlyContinue
        Move-Item -LiteralPath $target "$target.old" -Force
    }
    Copy-Item -LiteralPath $file $target
    Remove-Item -LiteralPath "$target.old" -ErrorAction SilentlyContinue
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
        New-Shortcut (Join-Path ([Environment]::GetFolderPath('Programs', 'Create')) 'LightCraft.lnk') (Join-Path $folder 'lightcraft.exe')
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
    }
    'autohotkey' = {
        param($app, $src)
        Import-BuildTools
        $msbuild = (Get-Command msbuild.exe).Source
        Run $msbuild @('AutoHotkeyx.sln', '/m', '/nologo', '/verbosity:minimal', '/p:Configuration=Release', '/p:Platform=x64') $src -log $app.name
        Get-Process AutoHotkey64 -ErrorAction SilentlyContinue | Stop-Process -Force
        Install-Binary (Join-Path $src 'bin\AutoHotkey64.exe') (Join-Path $programs 'AutoHotkey')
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
            Run (Get-Command git).Source @('apply', (Join-Path $config 'discord\minimal.patch')) $src -log $app.name
            $exe = Join-Path (Invoke-Cargo $app $src 'rustcord') 'rustcord.exe'
        } finally {
            Remove-Item Env:CARGO_PROFILE_RELEASE_LTO
        }
        $folder = Join-Path $programs 'Discord'
        Install-Binary $exe $folder
        New-Shortcut (Join-Path ([Environment]::GetFolderPath('Programs', 'Create')) 'Discord.lnk') (Join-Path $folder 'rustcord.exe')
    }
}

function Build-App($app, $tag) {
    $src = Get-Source $app $tag
    & $recipes[$app.name] $app $src
}
