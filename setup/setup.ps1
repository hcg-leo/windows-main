param(
    [string]$Command,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Names
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'

$Plan = $Names -contains 'plan'
$Force = $Names -contains 'force'
$Names = @($Names | Where-Object { $_ -and $_ -notin 'plan', 'force' })
if ($Command -eq 'plan') { $Plan = $true; $Command = 'all' }

foreach ($part in 'lib', 'build', 'apps', 'browsers', 'config', 'windows', 'windhawk', 'tools') { . (Join-Path $PSScriptRoot "$part.ps1") }

$commands = [ordered]@{
    'all'      = 'everything below, in order'
    'windows'  = 'nord theme, tweaks, fonts, cursors'
    'apps'     = 'install or update apps, or just the ones you name'
    'config'   = 'put configs in place, or just the ones you name'
    'windhawk' = 'square nord windows, taskbar, start and explorer'
    'save'     = 'copy the live configs back into this repo'
    'drivers'  = 'install config\drivers'
    'ssh'      = 'copy keys from a folder into .ssh'
    'pages'    = 'settings and helium extensions you have to click yourself'
    'music'    = 'download songs into media\music'
    'manga'    = 'download manga into media\manga'
}

function Show-Menu {
    Write-Title 'windows'
    $i = 0
    foreach ($name in $commands.Keys) {
        Write-Color ('  ' + "$i".PadRight(4)) frost -NoNewline
        Write-Color $name.PadRight(12) strong -NoNewline
        Write-Color $commands[$name] muted
        $i++
    }
    Write-Host ''
    Write-Color '  add plan to see what a command would do, like setup apps plan' muted
    Write-Host ''
    Write-Color '  > ' frost -NoNewline
    $words = (Read-Host) -split '\s+' | Where-Object { $_ }
    if (-not $words) { exit }
    $first = @($words)[0]
    if ($first -match '^\d+$' -and [int]$first -lt $commands.Count) { $first = @($commands.Keys)[[int]$first] }
    & $PSCommandPath $first @(@($words) | Select-Object -Skip 1)
    exit
}

if (-not $Command) { Show-Menu }
if (-not $commands.Contains($Command)) {
    Write-Color "no command called $Command, there is $($commands.Keys -join ', ')" red
    exit 1
}

if (-not $Plan -and $Command -in 'all', 'windows', 'apps', 'config', 'windhawk', 'drivers' -and -not (Test-Admin)) {
    $list = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, $Command) + $Names + $(if ($Force) { 'force' }) + "user=$env:USERPROFILE"
    try { Start-Process powershell -Verb RunAs -ArgumentList (Format-Args ($list | Where-Object { $_ })) } catch { Write-Color 'needs admin' red; exit 1 }
    exit
}

$asked = $Names | Where-Object { $_ -like 'user=*' }
$Names = @($Names | Where-Object { $_ -notlike 'user=*' })
if ($asked -and $asked.Substring(5) -ne $env:USERPROFILE) {
    Write-Color "admin is a different account here, sign in as an admin and run this again" red
    [void](Read-Host)
    exit 1
}

if (-not $Plan) { [void](New-Folder $state) }

try {
    switch ($Command) {
        'all' {
            if (-not $Plan) { Wait-Network }
            Invoke-Drivers
            Invoke-Windows
            Invoke-Apps
            Invoke-Config
            Invoke-WindhawkSetup
            Invoke-Finish
            if (-not $Plan) { Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'windows-setup' -ErrorAction SilentlyContinue }
        }
        'windows' { Invoke-Windows; Invoke-Finish }
        'apps' { Invoke-Apps $Names }
        'config' { Invoke-Config $Names }
        'windhawk' { Invoke-WindhawkSetup $Names }
        'save' { Invoke-Save $Names }
        'drivers' { Invoke-Drivers }
        'ssh' { Invoke-Ssh $Names }
        'pages' { Invoke-Pages }
        'music' { Invoke-Music $Names }
        'manga' { Invoke-Manga }
    }
} catch {
    Write-Color "  $($_.Exception.Message)" red
    [void]$failed.Add($Command)
}

Write-Host ''
if ($failed.Count) { Write-Color "  failed: $($failed -join ', ')" red }
elseif ($Plan) { Write-Color '  nothing was changed' muted }
else { Write-Color '  done' green }
if (-not $Plan -and $asked) { [void](Read-Host) }
if ($failed.Count) { exit 1 }
