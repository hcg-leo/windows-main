param([switch]$Now)

$services = [ordered]@{
    'IntelConnectService' = 4; 'Intel Connectivity Network Service' = 4; 'Intel Analytics Service' = 4; 'IDBWM' = 4
    'dptftcs' = 4; 'WMIRegistrationService' = 4; 'InventorySvc' = 4; 'whesvc' = 4
    'lfsvc' = 4; 'MapsBroker' = 4; 'DusmSvc' = 4; 'OneSyncSvc' = 4; 'LanmanServer' = 4
    'PimIndexMaintenanceSvc' = 4; 'UnistoreSvc' = 4; 'UserDataSvc' = 4
    'SysMain' = 4; 'DiagTrack' = 4; 'dmwappushservice' = 4; 'PcaSvc' = 4; 'WerSvc' = 4; 'WSAIFabricSvc' = 4
    'RetailDemo' = 4; 'wisvc' = 4; 'WpcMonSvc' = 4; 'WalletService' = 4; 'PhoneSvc' = 4; 'SmsRouter' = 4; 'RemoteRegistry' = 4
    'XblAuthManager' = 4; 'XblGameSave' = 4; 'XboxNetApiSvc' = 4
    'jhi_service' = 3; 'StiSvc' = 3; 'ClickToRunSvc' = 3
}
$tasks = @(
    '\Microsoft\Windows\AccountHealth\*'
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser*'
    '\Microsoft\Windows\Application Experience\MareBackup'
    '\Microsoft\Windows\Application Experience\PcaPatchDbTask'
    '\Microsoft\Windows\Application Experience\StartupAppTask'
    '\Microsoft\Windows\AppListBackup\*'
    '\Microsoft\Windows\CloudRestore\*'
    '\Microsoft\Windows\ConsentUX\UnifiedConsent\*'
    '\Microsoft\Windows\Autochk\Proxy'
    '\Microsoft\Windows\Customer Experience Improvement Program\*'
    '\Microsoft\Windows\Device Information\*'
    '\Microsoft\Windows\DeviceDirectoryClient\*'
    '\Microsoft\Windows\DiskDiagnostic\*'
    '\Microsoft\Windows\Feedback\*'
    '\Microsoft\Windows\Diagnosis\RecommendedTroubleshootingScanner'
    '\Microsoft\Windows\Flighting\FeatureConfig\UsageData*'
    '\Microsoft\Windows\Flighting\FeatureConfig\GovernedFeatureUsageProcessing'
    '\Microsoft\Windows\Maps\*'
    '\Microsoft\Windows\PerformanceTrace\*'
    '\Microsoft\Windows\PI\Sqm-Tasks'
    '\Microsoft\Windows\Power Efficiency Diagnostics\*'
    '\Microsoft\Windows\Shell\FamilySafety*'
    '\Microsoft\Windows\Shell\ThemesSyncedImageDownload'
    '\Microsoft\Windows\Sustainability\*'
    '\Microsoft\Windows\Windows Error Reporting\*'
    '\Microsoft\Windows\WindowsAI\*'
    '\Microsoft\Windows\Work Folders\*'
    '\Microsoft\Windows\WwanSvc\OobeDiscovery'
    '\Microsoft\XblGameSave\*'
    '\Microsoft\Office\Office Actions Server'
    '\Microsoft\Office\Office Background Push Maintenance'
    '\Microsoft\Office\Office ClickToRun Service Monitor'
    '\Microsoft\Office\Office Feature Updates*Logon'
    '\Microsoft\Office\Office Performance Monitor'
    '\Microsoft\Office\Office Serviceability Manager'
    '\Microsoft\Office\Office Startup Maintenance'
    '\SoftLanding\*'
)

function Stop-Extras {
    foreach ($name in $services.Keys) {
        $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$name"
        $was = (Get-ItemProperty $key -ErrorAction SilentlyContinue).Start
        if ($null -eq $was -or $was -ge $services[$name]) { continue }
        try { Set-ItemProperty $key Start $services[$name] -ErrorAction Stop } catch { continue }
        "service|$name|$was"
        if ($services[$name] -eq 4) { Stop-Service $name -Force -ErrorAction SilentlyContinue }
    }
    foreach ($task in Get-ScheduledTask) {
        $path = $task.TaskPath + $task.TaskName
        if ($task.State -eq 'Disabled' -or -not ($tasks | Where-Object { $path -like $_ })) { continue }
        try { [void]($task | Disable-ScheduledTask -ErrorAction Stop); "task|$path" } catch { continue }
    }
}

function Get-Changed($file) {
    foreach ($line in [IO.File]::ReadAllLines($file)) {
        if ($line -match '^\[(.+)\]$') { $key = $matches[1]; continue }
        if ($line -notmatch '^(?:@|"((?:[^"\\]|\\.)*)")=(dword:|hex:|")(.*?)"?$') { continue }
        $name, $kind, $want = "$($matches[1])", $matches[2], $matches[3]
        if ($kind -eq 'dword:') { $want = [Convert]::ToInt32($want, 16) } elseif ($kind -eq '"') { $want = $want -replace '\\(.)', '$1' }
        $is = [Microsoft.Win32.Registry]::GetValue($key, ($name -replace '\\(.)', '$1'), $null)
        if ($is -is [byte[]]) { $is = ($is | ForEach-Object { $_.ToString('x2') }) -join ',' }
        if ($null -eq $is -or "$is" -ne "$want") { "registry|$key\$name|$is" }
    }
}

if ($Now) {
    $file = Join-Path $PSScriptRoot 'performance.reg'
    $back = @(Get-Changed $file)
    if ($back) { Start-Process "$env:SystemRoot\System32\reg.exe" "import `"$file`"" -WindowStyle Hidden -Wait }
    $back += @(Stop-Extras)
    Stop-Process -Name CrossDeviceResume -Force -ErrorAction SilentlyContinue
    if ($back) { [IO.File]::AppendAllLines((Join-Path $PSScriptRoot 'log.txt'), [string[]]($back | ForEach-Object { "$(Get-Date -Format 'yyyy-MM-dd HH:mm')|$_" })) }
}
