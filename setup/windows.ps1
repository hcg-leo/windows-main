$fonts = @(
    @{ family = 'Geist'; folder = 'Geist'; prefix = 'Geist' }
    @{ family = 'Geist Mono'; folder = 'GeistMono'; prefix = 'GeistMono' }
)
$weights = [ordered]@{
    'Regular' = ''; 'Italic' = ' Italic'; 'Medium' = ' Medium'; 'MediumItalic' = ' Medium Italic'
    'SemiBold' = ' SemiBold'; 'SemiBoldItalic' = ' SemiBold Italic'; 'Bold' = ' Bold'; 'BoldItalic' = ' Bold Italic'
}
$cursors = [ordered]@{
    Arrow = 'arrow'; Help = 'help'; AppStarting = 'busy'; Wait = 'wait'; Crosshair = 'cross'; IBeam = 'text'
    NWPen = 'pen'; No = 'no'; SizeNS = 'ns'; SizeWE = 'we'; SizeNWSE = 'nwse'; SizeNESW = 'nesw'
    SizeAll = 'move'; UpArrow = 'up'; Hand = 'hand'; Pin = 'hand'; Person = 'hand'
}

$shell = 'explorer.exe,StartMenuExperienceHost.exe,SearchHost.exe,ShellExperienceHost.exe,ShellHost.exe'

function Invoke-SystemParameter([uint32]$action, [IntPtr]$value, [uint32]$flags) {
    if (-not ('Native.Spi' -as [type])) {
        Add-Type -Namespace Native -Name Spi -MemberDefinition '[DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] public static extern bool Set(uint action, uint number, IntPtr value, uint flags);'
    }
    if (-not [Native.Spi]::Set($action, 0, $value, $flags)) { throw "windows refused setting $action" }
}

function Install-Fonts {
    $release = Get-Release 'vercel/geist-font' '^geist-font-.*\.zip$'
    $from = Expand-Zip (Get-Asset $release.Asset)
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
    foreach ($font in $fonts) {
        foreach ($weight in $weights.Keys) {
            $name = "$($font.prefix)-$weight.ttf"
            $file = Get-ChildItem $from -Recurse -Filter $name | Select-Object -First 1
            if (-not $file) { throw "no $name in $($release.Asset.name)" }
            $target = Join-Path $env:SystemRoot "Fonts\$name"
            if (-not (Test-Path $target)) { Copy-Item -LiteralPath $file.FullName $target }
            Set-ItemProperty $key "$($font.family)$($weights[$weight]) (TrueType)" $name
        }
    }
    "geist $($release.Tag)"
}

function Install-Cursors {
    $to = New-Folder (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Cursors\nord')
    Copy-Item (Join-Path $config 'cursors\*.cur') $to -Force
    $key = 'HKCU:\Control Panel\Cursors'
    Set-ItemProperty $key '(default)' 'nord'
    foreach ($name in $cursors.Keys) { Set-ItemProperty $key $name (Join-Path $to "$($cursors[$name]).cur") }
    Set-ItemProperty $key 'Scheme Source' 1 -Type DWord
    Invoke-SystemParameter 0x57 ([IntPtr]::Zero) 2
    "$($cursors.Count) cursors"
}

function Disable-Sounds {
    Set-ItemProperty 'HKCU:\AppEvents\Schemes' '(default)' '.None'
    Get-ChildItem 'HKCU:\AppEvents\Schemes\Apps' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -eq '.Current' } |
        ForEach-Object { Set-ItemProperty $_.PSPath '(default)' '' }
    'silent'
}

function Export-Key($key) {
    $file = Join-Path $state 'export.reg'
    cmd /d /c "reg export `"$key`" `"$file`" /y >nul 2>&1"
    if ($LASTEXITCODE -ne 0) { return }
    [IO.File]::ReadAllText($file) -replace '\\\r\n\s*', ''
}

function Backup-Registry($file) {
    $lines = @('Windows Registry Editor Version 5.00')
    $now = @{}
    foreach ($line in [IO.File]::ReadAllLines($file)) {
        if ($line -match '^\[(.+)\]$') {
            $lines += '', $line
            $now = @{}
            $inside = $false
            foreach ($old in (Export-Key $matches[1]) -split '\r\n') {
                if ($old -like '`[*') { $inside = $old -eq $line }
                elseif ($inside -and $old -match '^(@|"(?:[^"\\]|\\.)*")=') { $now[$matches[1]] = $old }
            }
        } elseif ($line -match '^(@|"(?:[^"\\]|\\.)*")=') {
            $lines += if ($now[$matches[1]]) { $now[$matches[1]] } else { "$($matches[1])=-" }
        }
    }
    foreach ($key in 'HKEY_CURRENT_USER\Control Panel\Cursors', 'HKEY_CURRENT_USER\AppEvents\Schemes') {
        $lines += (Export-Key $key) -split '\r\n' | Select-Object -Skip 1
    }
    $to = Join-Path (New-Folder (Join-Path $state 'backup')) "registry-$(Get-Date -Format 'yyyy-MM-dd-HHmmss').reg"
    [IO.File]::WriteAllLines($to, $lines, [Text.Encoding]::Unicode)
    "saved to $to"
}

function Get-Windhawk {
    $exe = Join-Path $env:ProgramFiles 'Windhawk\windhawk-cli.exe'
    if (Test-Path $exe) { $exe }
}

function Invoke-Windhawk([object[]]$list) {
    $ErrorActionPreference = 'Continue'
    $out = & $script:windhawk --json @list 2>$null | Select-Object -Last 1
    $reply = if ($out) { $out | ConvertFrom-Json }
    if (-not $reply) { throw "windhawk gave no answer to $($list -join ' ')" }
    if (-not $reply.success) { throw $reply.error.message }
    $reply.data
}

function Expand-Setting($value, $name, $into) {
    if ($value -is [Management.Automation.PSCustomObject]) {
        foreach ($p in $value.PSObject.Properties) {
            Expand-Setting $p.Value $(if ($name) { "$name.$($p.Name)" } else { $p.Name }) $into
        }
    } elseif ($value -is [array]) {
        for ($i = 0; $i -lt $value.Count; $i++) { Expand-Setting $value[$i] "$name[$i]" $into }
    } else {
        $into[$name] = $value
    }
}

function Set-Mod($file) {
    $id = $file.BaseName
    [void](Invoke-Windhawk @('mod', 'install', $id))
    $settings = @{}
    Expand-Setting (Invoke-Windhawk @('mod', 'settings', 'defaults', $id)).settings '' $settings
    Expand-Setting (Read-Json $file.FullName) '' $settings
    $flat = Join-Path (New-Folder (Join-Path $state 'windhawk')) "$id.json"
    [IO.File]::WriteAllText($flat, ($settings | ConvertTo-Json))
    [void](Invoke-Windhawk @('mod', 'settings', 'write', $id, $flat))
    [void](Invoke-Windhawk @('mod', 'enable', $id))
}

function Install-Windhawk {
    $release = Get-Release 'ramensoftware/windhawk' '^windhawk_setup_offline\.exe$' -Beta
    $setup = Get-Asset $release.Asset
    Run $setup @('/S', '/STANDARD')
    $deadline = (Get-Date).AddMinutes(3)
    while (-not (Get-Windhawk)) {
        if ((Get-Date) -gt $deadline) { throw 'windhawk did not install' }
        Start-Sleep 1
    }
    "windhawk $($release.Tag)"
}

function Copy-Icons {
    $to = New-Folder (Join-Path $build 'icons')
    Copy-Item (Join-Path $config 'icons\*.ico') $to -Force
    $names = 'Desktop', 'Documents', 'Downloads', 'Music', 'Pictures', 'Videos'
    foreach ($file in $env:USERPROFILE, $env:PUBLIC | ForEach-Object { foreach ($name in $names) { Get-Item "$_\$name\desktop.ini" -Force -ErrorAction SilentlyContinue } }) {
        $text = [IO.File]::ReadAllText($file.FullName) -replace '(?m)^IconResource=[^\r\n]*', "IconResource=$to\folder.ico,0"
        $file.Attributes = 'Normal'
        [IO.File]::WriteAllText($file.FullName, $text, [Text.Encoding]::Unicode)
        $file.Attributes = 'Hidden, System'
    }
    'flat'
}

function Set-Wallpaper {
    $to = Join-Path (New-Folder (Join-Path $state 'images')) 'forest.jpg'
    Copy-Item (Join-Path $config 'images\forest.jpg') $to -Force
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' WallpaperStyle '10'
    $text = [Runtime.InteropServices.Marshal]::StringToHGlobalUni($to)
    Invoke-SystemParameter 20 $text 3
    [void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    [void][Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime]
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $extensions = [WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
    $read = ($extensions | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' }).MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($to)))
    $image = $read.GetAwaiter().GetResult()
    $set = ($extensions | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' }).Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($image)))
    [void]$set.GetAwaiter().GetResult()
    'forest, on the lock screen too'
}

function Wait-For([scriptblock]$test, $seconds = 20) {
    $deadline = (Get-Date).AddSeconds($seconds)
    while (-not (& $test) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 500 }
}

function Show-WPods {
    $exe = Join-Path $env:ProgramFiles 'WPods\WPods.exe'
    if (-not (Test-Path $exe)) { return 'not installed' }
    $icon = { Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' -ErrorAction SilentlyContinue | Where-Object { $_.GetValue('ExecutablePath') -like '*\WPods.exe' } }
    if (-not (& $icon)) { Start-Process explorer.exe $exe; Wait-For $icon }
    if (-not (& $icon)) { throw 'wpods has no tray icon yet, open it and run this again' }
    & $icon | ForEach-Object { Set-ItemProperty $_.PSPath IsPromoted 1 -Type DWord }
    'on the taskbar'
}

function Set-Pins {
    $pinned = { Get-ChildItem "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\*.lnk" -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -notin 'Microsoft Edge', 'File Explorer' } }
    if (& $pinned) { return 'yours are left alone' }
    $policy = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'
    if (-not (Test-Path $policy)) { [void](New-Item $policy -Force) }
    $file = Join-Path (New-Folder $build) 'taskbar.xml'
    Copy-Item (Join-Path $config 'taskbar.xml') $file -Force
    Set-ItemProperty $policy StartLayoutFile $file -Type ExpandString
    Set-ItemProperty $policy LockedStartLayout 1 -Type DWord
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Wait-For $pinned
    Start-Sleep 2
    Remove-ItemProperty $policy StartLayoutFile, LockedStartLayout
    if (& $pinned) { 'helium, librewolf and discord' } else { throw 'windows did not take the pins' }
}

function Set-Sidebar {
    $app = New-Object -ComObject Shell.Application
    $pinned = { @($app.Namespace('shell:::{679f85cb-0220-4080-b29b-5540cc05aab6}').Items() | Where-Object { $_.ExtendedProperty('System.Home.IsPinned') }) }
    $places = @{}
    foreach ($name in 'Desktop', 'MyDocuments', 'MyMusic', 'MyPictures', 'MyVideos') { $places[$name] = [Environment]::GetFolderPath($name, 'DoNotVerify') }
    & $pinned | Where-Object { $_.Path -in $places.MyDocuments, $places.MyMusic } | ForEach-Object { $_.InvokeVerb('unpinfromhome') }
    foreach ($path in $places.Desktop, (Join-Path $env:USERPROFILE 'Downloads'), $places.MyPictures, $places.MyVideos) {
        if ((& $pinned).Path -notcontains $path) { $app.Namespace($path).Self.InvokeVerb('pintohome') }
    }
    'desktop, downloads, pictures and videos'
}

function Restart-Explorer {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep 1
    Remove-Item "$env:LOCALAPPDATA\Microsoft\Windows\Explorer\iconcache_*.db" -ErrorAction SilentlyContinue
    Start-Sleep 1
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer }
    'restarted, sign out once for the rest'
}

function Invoke-Drivers {
    $folder = Join-Path $config 'drivers'
    $found = @(Get-ChildItem $folder -Recurse -Filter *.inf -ErrorAction SilentlyContinue)
    if (-not $found) { return }
    Write-Title 'drivers'
    Step 'drivers' "$($found.Count) from config\drivers" {
        Run "$env:SystemRoot\System32\pnputil.exe" @('/add-driver', "$folder\*.inf", '/subdirs', '/install') -ok @(0, 259, 3010) -log 'drivers'
    }
}

function Invoke-Windows($names) {
    Write-Title 'windows'
    $reg = Join-Path $config 'windows.reg'
    $steps = [ordered]@{
        'backup'    = { Backup-Registry $reg }
        'registry'  = { Run "$env:SystemRoot\System32\reg.exe" @('import', $reg) -log 'reg'; 'done' }
        'mouse'     = { Invoke-SystemParameter 113 ([IntPtr]4) 3; 'speed 4' }
        'fonts'     = { Install-Fonts }
        'cursors'   = { Install-Cursors }
        'sounds'    = { Disable-Sounds }
        'wallpaper' = { Set-Wallpaper }
        'name'      = { if ($env:COMPUTERNAME -eq 'main') { 'main' } else { Rename-Computer -NewName 'main' -Force -WarningAction SilentlyContinue; 'main after a restart' } }
        'icons'     = { Copy-Icons }
        'wpods'     = { Show-WPods }
        'pins'      = { Set-Pins }
        'sidebar'   = { Set-Sidebar }
        'windhawk'  = { if (Get-Windhawk) { 'installed' } else { Install-Windhawk } }
    }
    foreach ($name in $steps.Keys) {
        if (-not $names -or $names -contains $name) { Step $name 'set up' $steps[$name] }
    }
    if ($names -and $names -notcontains 'windhawk') { return }
    $script:windhawk = Get-Windhawk
    if ($Plan -or $script:windhawk) {
        foreach ($file in Get-ChildItem (Join-Path $config 'windhawk') -Filter *.json) {
            Step ($file.BaseName -replace '^windows-(11-)?|-styler$') 'mod' { Set-Mod $file; 'done' }
        }
        Step 'shell' 'keep windhawk out of everything else' {
            foreach ($setting in @('exclude', '*'), @('include', $shell)) {
                [void](Invoke-Windhawk @('app', 'settings', 'set', '--confirm-app-restart', "engine.$($setting[0])", $setting[1]))
            }
            Run (Join-Path (Split-Path $script:windhawk) 'windhawk.exe') @('-restart', '-tray-only')
        }
    }
    Step 'explorer' 'restart it' { Restart-Explorer }
}
