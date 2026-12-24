$windhawkRepo = 'ramensoftware/windhawk'

function Get-Windhawk {
    $exe = Join-Path $env:ProgramFiles 'Windhawk\windhawk-cli.exe'
    if (Test-Path $exe) { $exe }
}

function Invoke-Windhawk([object[]]$list) {
    $ErrorActionPreference = 'Continue'
    $out = & $script:windhawk @script:windhawkRoot --json @list 2>$null | Select-Object -Last 1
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
}

function Install-Windhawk {
    $release = Get-Release $windhawkRepo '^windhawk_setup_offline\.exe$' -Beta
    $setup = Get-Asset $release.Asset
    Run $setup @('/S', '/STANDARD')
    $deadline = (Get-Date).AddMinutes(3)
    while (-not (Get-Windhawk)) {
        if ((Get-Date) -gt $deadline) { throw 'windhawk did not install' }
        Start-Sleep 1
    }
    "windhawk $($release.Tag)"
}

function Invoke-WindhawkSetup($names) {
    Write-Title 'windhawk'
    Step 'windhawk' 'install' {
        if (Get-Windhawk) { 'installed' } else { Install-Windhawk }
    }
    $script:windhawk = Get-Windhawk
    if (-not $Plan -and -not $script:windhawk) { return }
    $dwm = $names -contains 'dwm'
    foreach ($file in Get-ChildItem (Join-Path $config 'windhawk') -Filter *.json) {
        if ($file.BaseName -eq 'custom-corner-radius' -and -not $dwm) { continue }
        Step ($file.BaseName -replace '^windows-(11-)?|-styler$') 'install and theme' { Set-Mod $file; 'done' }
    }
    Step 'options' 'keep out of games' {
        [void](Invoke-Windhawk @('app', 'settings', 'set', '--confirm-app-restart', 'engine.injectIntoGames', 'false'))
        if ($dwm) { [void](Invoke-Windhawk @('app', 'settings', 'set', '--confirm-app-restart', 'engine.include', 'dwm.exe')) }
        $exe = Join-Path (Split-Path $script:windhawk) 'windhawk.exe'
        Run $exe @('-restart', '-tray-only')
        'done'
    }
}
