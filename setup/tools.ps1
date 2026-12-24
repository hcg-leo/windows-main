function Test-Internet {
    $client = New-Object Net.Sockets.TcpClient
    try { $client.ConnectAsync('github.com', 443).Wait(5000) } catch { $false } finally { $client.Close() }
}

function Wait-Network {
    while (-not (Test-Internet)) {
        Start-Process 'ms-settings:network-wifi'
        Write-Color '  connect to the internet, then press enter ' yellow -NoNewline
        [void](Read-Host)
    }
}

function Invoke-Drivers {
    Write-Title 'drivers'
    $folder = Join-Path $config 'drivers'
    $found = @(Get-ChildItem $folder -Recurse -Filter *.inf -ErrorAction SilentlyContinue)
    if (-not $found) { Write-Row 'drivers' 'none in config\drivers'; return }
    Step 'drivers' "$($found.Count) from config\drivers" {
        Run "$env:SystemRoot\System32\pnputil.exe" @('/add-driver', "$folder\*.inf", '/subdirs', '/install') -ok @(0, 259, 3010) -log 'drivers'
        "$($found.Count) checked"
    }
}

function Invoke-Ssh($names) {
    Write-Title 'ssh'
    $from = "$($names -join ' ')".Trim('"')
    if (-not $from) { $from = (Read-Host '  folder with your keys').Trim('"') }
    if (-not (Test-Path -LiteralPath $from -PathType Container)) { throw "no folder at $from" }
    $to = Join-Path $env:USERPROFILE '.ssh'
    Step 'keys' "$from to $to" {
        [void](New-Folder $to)
        $copied = 0
        foreach ($file in Get-ChildItem -LiteralPath $from -File -Force) {
            $target = Join-Path $to $file.Name
            if (Test-Path -LiteralPath $target) { continue }
            Copy-Item -LiteralPath $file.FullName $target
            Run "$env:SystemRoot\System32\icacls.exe" @($target, '/inheritance:r', '/grant:r', "$env:USERDOMAIN\$($env:USERNAME):F") -log 'ssh'
            $copied++
        }
        "$copied new files, existing ones kept"
    }
}

function Invoke-Pages {
    Write-Title 'pages'
    $pages = [ordered]@{ 'refresh rate' = 'display-advanced'; 'night light' = 'nightlight'; 'bluetooth' = 'bluetooth'; 'default apps' = 'defaultapps' }
    foreach ($name in $pages.Keys) {
        Step $name "ms-settings:$($pages[$name])" { Start-Process "ms-settings:$($pages[$name])"; [void](Read-Host '  enter for the next one'); 'done' }
    }
    $helium = Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'
    foreach ($extension in Get-Extensions 'helium') {
        Step $extension.Name 'add it to helium' {
            Start-Process $helium "https://chromewebstore.google.com/detail/$($extension.Value)"
            [void](Read-Host '  enter for the next one')
            'done'
        }
    }
}

function Invoke-Music($names) {
    Write-Title 'music'
    $playlist = if ($names) { $names -join ' ' } else { Read-Host '  playlist' }
    $folder = Join-Path $root "media\music\$playlist"
    while ($url = Read-Host '  url') {
        yt-dlp -x --audio-format mp3 --embed-metadata --embed-thumbnail --convert-thumbnails jpg -o "$folder\%(title)s.%(ext)s" $url
    }
}

function Invoke-Manga {
    Write-Title 'manga'
    $folder = New-Folder (Join-Path $root 'media\manga')
    $exe = Join-Path $folder 'comics-downloader-win-x86-64.exe'
    if (-not (Test-Path $exe)) { Copy-Item (Get-Asset (Get-Release 'Girbons/comics-downloader' '^comics-downloader-win-x86-64\.exe$').Asset) $exe }
    $name = Read-Host '  name'
    $url = Read-Host '  url'
    & $exe '-format=epub' "-custom-comic-name=$name" "-url=$url" "-output=$folder"
}
