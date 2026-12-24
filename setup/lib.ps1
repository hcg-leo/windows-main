$esc = [char]27
$nord = @{
    text   = '216;222;233'
    strong = '236;239;244'
    muted  = '123;136;161'
    frost  = '136;192;208'
    green  = '163;190;140'
    yellow = '235;203;139'
    red    = '191;97;106'
}

$root = Split-Path $PSScriptRoot
$config = Join-Path $root 'config'
$state = Join-Path $env:LOCALAPPDATA 'windows-setup'
$programs = Join-Path $env:LOCALAPPDATA 'Programs'
$bin = Join-Path $programs 'bin'
$failed = New-Object System.Collections.ArrayList

function Write-Color($text, $color = 'text', [switch]$NoNewline) {
    Write-Host "${esc}[38;2;$($nord[$color])m$text${esc}[0m" -NoNewline:$NoNewline
}

function Write-Title($text) {
    Write-Host ''
    Write-Color $text frost
}

function Write-Row($name, $text, $color = 'muted') {
    Write-Color ('  ' + $name.PadRight(22)) text -NoNewline
    Write-Color $text $color
}

function Step($name, $does, [scriptblock]$work) {
    if ($Plan) {
        Write-Row $name $does
        return
    }
    Write-Color ('  ' + $name.PadRight(22)) text -NoNewline
    try {
        $said = & $work | Select-Object -Last 1
        if ($said -isnot [string]) { $said = $does }
        Write-Color $said muted
    } catch {
        Write-Color $_.Exception.Message red
        [void]$failed.Add($name)
    }
}

function Test-Admin {
    $me = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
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
        $name = Split-Path $exe -Leaf
        $where = if ($log) { ", see $(Join-Path $state "logs\$log.log")" }
        throw "$name failed with $($process.ExitCode)$where"
    }
}

function New-Folder($path) {
    if (-not (Test-Path -LiteralPath $path)) { [void](New-Item -ItemType Directory -Force -Path $path) }
    $path
}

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

function New-Shortcut($path, $target, $arguments, $folder) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $link.TargetPath = $target
    if ($arguments) { $link.Arguments = $arguments }
    if ($folder) { $link.WorkingDirectory = $folder }
    $link.Save()
}

function Read-Json($path) {
    $read = [IO.File]::ReadAllText($path) | ConvertFrom-Json
    $read
}

function Import-Reg($file) {
    Run "$env:SystemRoot\System32\reg.exe" @('import', $file) -log 'reg'
}
