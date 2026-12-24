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

function Backup-Registry($files) {
    $lines = @('Windows Registry Editor Version 5.00')
    foreach ($file in $files) {
        $now = @{}
        foreach ($line in [IO.File]::ReadAllLines($file.FullName)) {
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
    }
    foreach ($key in 'HKEY_CURRENT_USER\Control Panel\Cursors', 'HKEY_CURRENT_USER\AppEvents\Schemes') {
        $lines += (Export-Key $key) -split '\r\n' | Select-Object -Skip 1
    }
    $to = Join-Path (New-Folder (Join-Path $state 'backup')) "registry-$(Get-Date -Format 'yyyy-MM-dd-HHmmss').reg"
    [IO.File]::WriteAllLines($to, $lines, [Text.Encoding]::Unicode)
    "saved to $to"
}

function Invoke-Windows {
    Write-Title 'windows'
    Step 'backup' 'save the registry values this changes' { Backup-Registry (Get-ChildItem (Join-Path $config 'registry') -Filter *.reg) }
    foreach ($file in Get-ChildItem (Join-Path $config 'registry') -Filter *.reg) {
        Step $file.BaseName "import config\registry\$($file.Name)" { Import-Reg $file.FullName }
    }
    Step 'mouse' 'speed 4, no acceleration' { Invoke-SystemParameter 113 ([IntPtr]4) 3 }
    Step 'fonts' 'geist and geist mono' { Install-Fonts }
    Step 'cursors' 'square nord cursors' { Install-Cursors }
    Step 'sounds' 'none' { Disable-Sounds }
    Step 'name' "call this pc main" {
        if ($env:COMPUTERNAME -ne 'main') { Rename-Computer -NewName 'main' -Force -WarningAction SilentlyContinue; 'main after a restart' } else { 'already main' }
    }
}

function Invoke-Finish {
    Write-Title 'finish'
    Step 'explorer' 'restart it so the theme shows' {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        Start-Sleep 2
        if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer }
        'restarted, sign out once for the rest'
    }
}
