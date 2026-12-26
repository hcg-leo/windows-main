param([string]$Command, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Names)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'

$root = Split-Path $PSScriptRoot
$config = Join-Path $root 'config'
$state = Join-Path $env:LOCALAPPDATA 'windows-setup'
$build = Join-Path $env:ProgramData 'windows-setup'
$programs = Join-Path $env:LOCALAPPDATA 'Programs'
$bin = Join-Path $programs 'bin'
$failed = New-Object System.Collections.ArrayList
$nord = @{ text = '216;222;233'; muted = '123;136;161'; frost = '136;192;208'; red = '191;97;106' }

function Write-Color($text, $color = 'text', [switch]$NoNewline) {
    $esc = [char]27
    Write-Host "${esc}[38;2;$($nord[$color])m$text${esc}[0m" -NoNewline:$NoNewline
}

function Write-Title($text) {
    Write-Host ''
    Write-Color $text frost
}

function Step($name, $does, [scriptblock]$work) {
    Write-Color ('  ' + $name.PadRight(32)) text -NoNewline
    if ($Plan) { return Write-Color $does muted }
    try {
        $said = & $work | Select-Object -Last 1
        Write-Color $(if ($said -is [string]) { $said } else { $does }) muted
    } catch {
        Write-Color $_.Exception.Message red
        [void]$failed.Add($name)
    }
}

function Format-Args([object[]]$list) {
    ($list | ForEach-Object { if ("$_" -match '\s' -and "$_" -notmatch '"') { "`"$_`"" } else { "$_" } }) -join ' '
}

function Run($exe, [object[]]$list = @(), $dir = $state, $ok = @(0), $log) {
    $start = @{ FilePath = $exe; WorkingDirectory = $dir; PassThru = $true }
    if ($list) { $start.ArgumentList = Format-Args $list }
    if ($log) {
        $logs = New-Folder (Join-Path $state 'logs')
        $start.NoNewWindow = $true
        $start.RedirectStandardOutput = Join-Path $logs "$log.out.log"
        $start.RedirectStandardError = Join-Path $logs "$log.log"
    }
    $process = Start-Process @start
    $null = $process.Handle
    $process.WaitForExit()
    if ($ok -notcontains $process.ExitCode) {
        $where = if ($log) { ", see $(Join-Path $state "logs\$log.log")" }
        throw "$(Split-Path $exe -Leaf) failed with $($process.ExitCode)$where"
    }
}

function New-Folder($path) {
    if (-not (Test-Path -LiteralPath $path)) { [void](New-Item -ItemType Directory -Force -Path $path) }
    $path
}

function New-Shortcut($path, $target, $arguments, $folder) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $link.TargetPath = $target
    if ($arguments) { $link.Arguments = $arguments }
    if ($folder) { $link.WorkingDirectory = $folder }
    $link.Save()
}

function Set-Task($name, $exe, $does, $folder, $when, $who, $priority = 4) {
    $action = @{ Execute = $exe; WorkingDirectory = $folder }
    if ($does) { $action.Argument = $does }
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances Parallel -Priority $priority
    [void](Register-ScheduledTask $name '\windows-setup\' -Action (New-ScheduledTaskAction @action) -Trigger $when -Principal $who -Settings $settings -Force)
}

function Read-Json($path) {
    $read = [IO.File]::ReadAllText($path) | ConvertFrom-Json
    $read
}

function Select-Named($list, $names, $what) {
    if (-not $names) { return $list | Where-Object { -not $_.extra } }
    foreach ($name in $names) {
        $found = $list | Where-Object { $_.name -eq $name }
        if (-not $found) { throw "no $what called $name, there is $(($list.name | Select-Object -Unique) -join ', ')" }
        $found
    }
}

function Wait-Network {
    while ($true) {
        $client = New-Object Net.Sockets.TcpClient
        try { if ($client.ConnectAsync('github.com', 443).Wait(5000)) { return } } catch { } finally { $client.Close() }
        Start-Process 'ms-settings:network-wifi'
        [void](Read-Host '  connect to the internet, then press enter')
    }
}

foreach ($part in 'keep', 'apps', 'config', 'displays', 'windows') { . (Join-Path $PSScriptRoot "$part.ps1") }

$commands = [ordered]@{
    'all'        = 'everything'
    'plan'       = 'show what all would do'
    'windows'    = 'theme, tweaks, fonts, cursors'
    'apps'       = 'install or update apps'
    'config'     = 'put configs in place'
    'save'       = 'copy the live configs back into here'
}

$Plan = $Command -eq 'plan' -or $Names -contains 'plan'
if ($Command -eq 'plan') { $Command = 'all' }
$user = $Names | Where-Object { $_ -like 'user=*' }
$Names = @($Names | Where-Object { $_ -and $_ -ne 'plan' -and $_ -notlike 'user=*' })

if (-not $commands.Contains($Command)) {
    Write-Host ''
    foreach ($name in $commands.Keys) {
        Write-Color "  setup $($name.PadRight(12))" text -NoNewline
        Write-Color $commands[$name] muted
    }
    exit 1
}

$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $Plan -and $Command -ne 'save' -and -not $me.IsInRole('Administrators')) {
    $list = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, $Command) + $Names + "user=$env:USERPROFILE"
    try { Start-Process powershell -Verb RunAs -ArgumentList (Format-Args ($list | Where-Object { $_ })) } catch { Write-Color 'needs admin' red; exit 1 }
    exit
}
if ($user -and $user.Substring(5) -ne $env:USERPROFILE) {
    Write-Color 'admin is a different account here, sign in as an admin and run this again' red
    [void](Read-Host)
    exit 1
}
if (-not $Plan) { [void](New-Folder $state) }

try {
    switch ($Command) {
        'all' {
            if (-not $Plan) { Wait-Network }
            Invoke-Drivers
            Invoke-Apps
            Invoke-Config
            Invoke-Windows
            if (-not $Plan) { Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'windows-setup' -ErrorAction SilentlyContinue }
        }
        'windows' { Invoke-Windows $Names }
        'apps' { Invoke-Apps $Names }
        'config' { Invoke-Config $Names }
        'save' { Invoke-Save $Names }
    }
} catch {
    Write-Color "  $($_.Exception.Message)" red
    [void]$failed.Add($Command)
}

Write-Host ''
if ($failed.Count) { Write-Color "  failed: $($failed -join ', ')" red } else { Write-Color $(if ($Plan) { '  nothing was changed' } else { '  done' }) muted }
if ($user) { [void](Read-Host) }
if ($failed.Count) { exit 1 }
