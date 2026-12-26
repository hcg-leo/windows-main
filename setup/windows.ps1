$fonts = @(
    @{ family = 'Geist'; folder = 'Geist'; prefix = 'Geist' }
    @{ family = 'Geist Mono'; folder = 'GeistMono'; prefix = 'GeistMono' }
)
$numerals = [pscustomobject]@{
    name = 'XanhMono-Italic.ttf'
    digest = 'sha256:e74ed4105efc797c05ec0631182e0a76bb5ecbf1b6adedb9e0170c79964b2f6f'
    browser_download_url = 'https://raw.githubusercontent.com/google/fonts/b2c6bf4fcbac0cf7527a8005f47b90e2afdf1a8a/ofl/xanhmono/XanhMono-Italic.ttf'
}
$weights = [ordered]@{
    'Regular' = ''; 'Italic' = ' Italic'; 'Medium' = ' Medium'; 'MediumItalic' = ' Medium Italic'
    'SemiBold' = ' SemiBold'; 'SemiBoldItalic' = ' SemiBold Italic'; 'Bold' = ' Bold'; 'BoldItalic' = ' Bold Italic'
}
$cursors = [ordered]@{
    Arrow = 'arrow'; Help = 'help'; AppStarting = 'busy'; Wait = 'wait'; Crosshair = 'cross'; IBeam = 'text'
    NWPen = 'pen'; No = 'no'; SizeNS = 'ns'; SizeWE = 'we'; SizeNWSE = 'nwse'; SizeNESW = 'nesw'
    SizeAll = 'move'; UpArrow = 'up'; Hand = 'hand'; Pin = 'hand'; Person = 'hand'
}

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
    $target = Join-Path $env:SystemRoot "Fonts\$($numerals.name)"
    if (-not (Test-Path $target)) { Copy-Item -LiteralPath (Get-Asset $numerals) $target }
    Set-ItemProperty $key 'Xanh Mono Italic (TrueType)' $numerals.name
    "geist $($release.Tag) and xanh mono"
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

function Build-PowerShell {
    Import-Module Microsoft.PowerShell.Utility, Microsoft.PowerShell.Management, Microsoft.PowerShell.Security, PSReadLine
    $ngen = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'ngen.exe'
    $files = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.Location } | ForEach-Object { $_.Location } | Select-Object -Unique
    foreach ($file in $files) { Run $ngen @('install', $file, '/nologo') -log 'ngen' }
    'compiled, starts faster'
}

function Export-Key($key) {
    $file = Join-Path $state 'export.reg'
    $ErrorActionPreference = 'Continue'
    & "$env:SystemRoot\System32\reg.exe" export $key $file /y *> $null
    if ($LASTEXITCODE -ne 0) { return }
    [IO.File]::ReadAllText($file) -replace '\\\r\n\s*', ''
}

function Backup-Registry($files) {
    $lines = @('Windows Registry Editor Version 5.00')
    $now = @{}
    foreach ($line in $files | ForEach-Object { [IO.File]::ReadAllLines($_) }) {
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

function Set-Services {
    $old = @(Stop-Extras)
    if ($old) { [IO.File]::AppendAllLines((Join-Path (New-Folder (Join-Path $state 'backup')) 'services.txt'), [string[]]$old) }
    "$($old.Count) turned off"
}

function Remove-Extras {
    $gone = foreach ($name in 'MicrosoftWindows.Client.WebExperience', 'MicrosoftWindows.CrossDevice', 'Microsoft.XboxSpeechToTextOverlay') {
        Get-AppxPackage $name | ForEach-Object { Remove-AppxPackage $_; $name }
    }
    $old = foreach ($name in 'WorkFolders-Client', 'MSRDC-Infrastructure') {
        if ((Get-WindowsOptionalFeature -Online -FeatureName $name).State -ne 'Enabled') { continue }
        [void](Disable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart -WarningAction SilentlyContinue)
        $name
    }
    "$(@($gone).Count + @($old).Count) removed"
}

function Set-Power {
    $plan = '57696e68-616e-6365-506f-776572000000'
    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
    if (-not ((& $powercfg /list) -match $plan)) { Run $powercfg @('/import', (Join-Path $config 'power.pow'), $plan) -log 'power' }
    Run $powercfg @('/setactive', $plan) -log 'power'
    Set-MpPreference -ScanAvgCPULoadFactor 20 -EnableLowCpuPriority $true -ScanOnlyIfIdleEnabled $true
    'plan on, scans kept light'
}

function Set-Keep {
    $to = New-Folder (Join-Path $env:ProgramFiles 'windows-setup')
    Copy-Item (Join-Path $PSScriptRoot 'keep.ps1') $to -Force
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $text = [IO.File]::ReadAllText((Join-Path $config 'performance.reg')).Replace('HKEY_CURRENT_USER', "HKEY_USERS\$me")
    [IO.File]::WriteAllText((Join-Path $to 'performance.reg'), $text)
    $signin = New-ScheduledTaskTrigger -AtLogOn -User $me
    $signin.Delay = 'PT1M'
    $update = New-CimInstance -ClientOnly -CimClass (Get-CimClass MSFT_TaskEventTrigger -Namespace root/Microsoft/Windows/TaskScheduler) -Property @{
        Enabled      = $true
        Delay        = 'PT5M'
        Subscription = '<QueryList><Query Path="System"><Select Path="System">*[System[Provider[@Name="Microsoft-Windows-WindowsUpdateClient"] and EventID=19]]</Select></Query></QueryList>'
    }
    $does = "-NoProfile -ExecutionPolicy Bypass -File `"$to\keep.ps1`" -Now"
    Set-Task 'keep' "$PSHOME\powershell.exe" $does $to @($signin, $update) (New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest) 7
    'after sign in and updates'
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
    if (& $pinned) { 'librewolf and discord' } else { throw 'windows did not take the pins' }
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
    $regs = 'windows.reg', 'performance.reg' | ForEach-Object { Join-Path $config $_ }
    $steps = [ordered]@{
        'backup'    = { Backup-Registry $regs }
        'registry'  = { foreach ($reg in $regs) { Run "$env:SystemRoot\System32\reg.exe" @('import', $reg) -log 'reg' }; 'done' }
        'services'  = { Set-Services }
        'extras'    = { Remove-Extras }
        'power'     = { Set-Power }
        'keep'      = { Set-Keep }
        'mouse'     = { Invoke-SystemParameter 113 ([IntPtr]4) 3; 'speed 4' }
        'displays'  = { Set-Displays }
        'fonts'     = { Install-Fonts }
        'cursors'   = { Install-Cursors }
        'sounds'    = { Disable-Sounds }
        'compile'   = { Build-PowerShell }
        'wallpaper' = { Set-Wallpaper }
        'name'      = { if ($env:COMPUTERNAME -eq 'main') { 'main' } else { Rename-Computer -NewName 'main' -Force -WarningAction SilentlyContinue; 'main after a restart' } }
        'wpods'     = { Show-WPods }
        'pins'      = { Set-Pins }
        'sidebar'   = { Set-Sidebar }
    }
    foreach ($name in $steps.Keys) {
        if (-not $names -or $names -contains $name) { Step $name 'set up' $steps[$name] }
    }
    if ($names) { return }
    Step 'explorer' 'restart it' { Restart-Explorer }
}
